# Review — PR 3: test/nonprob-warn-once

**Verdict**: PASS
**Issue**: #388
**Reviewer**: reviewer (opus), slim-pipeline trial; no tester ran, so this review also checks every row and criterion against the test file and its output.
**Tree reviewed**: HEAD `9c106a0` plus two untracked files, `tests/testthat/test-nonprob-warn-once.R` and `tests/testthat/_snaps/nonprob-warn-once.md`. The `plans/` changes are leader bookkeeping and are out of scope.

## Summary

- The new file has 46 blocks. The plan gives 1 + 11 + 12 + 12 + 4 + 5 = 45, and U4 adds one. Confirmed by count.
- All 46 blocks pass on my own `test_file()` run. The gate run gives FAIL 0, WARN 222 (equal to the base 222), PASS 16712 → 16963, coverage 96.31% → 96.34%, `R CMD check` Status: 1 NOTE (CRAN incoming feasibility, pre-approved).
- The three builder deviations are correct. None needs a HOLD. One needs a GitHub issue (the `update()` defect).
- Three break-it runs each turn a different, expected block red. No break went undetected.

## Step 1 — Convergence

**Row coverage.** Every row the plan assigns to PR 3 has a block, except row 5.3, which is an existing snapshot with no new block:

| Test-spec rows | Blocks |
|---|---|
| §Invariants | `the fixture designs pass the design invariants` (4 calls, one per constructor; no other block calls `test_invariants()`) |
| 1.1–1.9, E1, E2 | 11 blocks of task 3 |
| 2.1–2.11, E6 | 12 blocks of task 6 |
| 3.1–3.11, E3 | 12 blocks of tasks 9–20 |
| U4 | `a first copy stopped by options(warn = 2) keeps the session copy used` |
| 4.1–4.4 | 4 blocks of task 22 |
| 5.1, 5.5, 5.6 | 3 snapshot blocks |
| 5.3 | existing block; `_snaps/conversion.md` blob `64f3176` equals `HEAD`; passes in the gate run (FAIL 0) |
| E4, E5 | 2 edge-case blocks |

Rows 46 → 47 with U4; blocks 45 → 46. The one-number difference is row 5.3.

**Calls and class vectors.** Each block's call, class vector and `n` match plan tasks 3, 6 and 9–27, with two recorded exceptions (deviations 1 and 3 below).

**Rule A.** A scan for the first assertion of each block finds an arm before it in 44 of 45 assertion-bearing blocks. The scan also reads the nested arm in `local_nonprob_srs_armed() restores the raised state when its frame exits` as a block-level arm; by hand, that block has none. So exactly two blocks have no block-level arm (AC 16), the task 17 and task 18 blocks, and each carries a comment that says why. Every "needs fit" block arms a second time after the fit (AC 10).

**Snapshot text.** `_snaps/nonprob-warn-once.md` matches tasks 23–25 line for line inside the 4-space indent: one `Warning:` block with three bullets; then fallback before small-cell; then the three inference bullets (`!`, `i`, `v`) before the fallback. The file is LF, as `.gitattributes` requires for `_snaps/*.md`.

**Failing-first table.** The builder's "Measured at `d60aec9`" column equals the plan's "Copies before" column on every measured row (tasks 3 and 6). I did not re-measure at `d60aec9`; the plan's figures (at `6316319`) and the builder's are two separate measurements that agree.

**Write surface.** Two new files, as the plan's Files touched lists. `git diff --stat -- R` is empty at the end of this review, and `R/utils.R` hashes to `HEAD` (`78bf1ee`).

**Forbidden constructs.** No `withCallingHandlers()`, `tryCatch()` or `suppressWarnings()` in the file. `air format --check` exits 0.

## Step 2 — Tolerance integrity

The file has no `expect_equal()`. The test-spec asserts counts and text, not numbers. No violation.

## Step 3 — Scope discipline

Write surface equals the plan. No test outside this PR changed state: the gate suite has FAIL 0, and PASS grows by exactly the new file's 251 expectations.

## Step 4 — CRAN and gates

`document()` wrote nothing. `R CMD check` Status: 1 NOTE, CRAN incoming feasibility ("Version contains large components"), pre-approved. `check_pkgdown()` passes. Warnings 222 = base 222 (AC 23).

## Step 5 — Coverage

96.34%, above the 95% floor, up 0.03 points. The PR adds no `R/` code, so no new line can be uncovered.

## Step 6 — Comprehension

No `comprehension.md` [no such file] for this arc. Not applicable.

## The three deviations

### 1. `update()`: ship the substitute, open an issue

Probe (Taylor design, so nothing nonprob is involved): `update(fit_t, . ~ . - grp)` and `update(fit_t, formula. = . ~ . - grp)` both stop with `surveycore_error_unsupported_class`, "Got <formula>". The cause is `R/glm-methods.R` line 500:

```r
call[[2L]] <- stats::update.formula(stats::formula(object), formula.)
```

Position 2 of the call is always the design, because `design` is the first formal of `survey_glm()`. I also set a positional stored call, `survey_glm(d_tay, y1 ~ y2 + grp)`, and it fails the same way. So the builder's note that the cause is "the stored call is named" is not the whole cause: every formula update fails, on every design class. `stats::update.default()` writes `call$formula`; that is the fix. The suite has no test of `update()` with a formula (`test-glm-methods.R` tests only `family =` and `@call = NULL`).

The substitute `update(fit, family = stats::gaussian())` raises 1 copy and gives the same coefficients (probe). It goes through the same `eval(call, parent.frame())` line, which is the behaviour row 2.10 tests: `update()` re-evaluates the stored `survey_glm()` call and that raises one copy. A formula update would also run `survey_glm()` once, so the plan's call shows nothing the substitute does not. Before #388 both forms give 1 copy, so neither form shows the change.

**Judgment: not a HOLD.** The defect predates this arc, is outside the write surface, and changes no fact this arc asserts. Ship with the substitute and open an issue for `update.survey_glm_fit()` with a formula, with a test that `update(fit, . ~ . - x)` refits.

### 2. U4: message match is correct; D3 break confirmed

Probe: under `withr::with_options(list(warn = 2), ...)` with the flag clear, the error has class `c("simpleError", "error", "condition")` and message `(converted from warning) ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors\n  use ...`. The flag reads `TRUE` after. The class does not carry over, so `regexp =` with `fixed = TRUE` is the only way to match. The phrase sits before the first wrap point. The missing `class =` is a property of base R's conversion, the same case as the oracle rule's note on `survey`'s untyped conditions.

Break A (D3), repeated: I moved `.surveycore_session$nonprob_srs_warned <- TRUE` after `cli::cli_warn()`. Result: 1 of 46 blocks red, the U4 block (1 failure). Reverted; `git diff --stat -- R` empty; hash `78bf1ee` equals `HEAD`.

Method note: the Edit tool was not available to me. I backed up `R/utils.R` to the scratchpad, made each break with a line-addressed `sed`, and restored with `git checkout -- R/utils.R` (the file was clean at `HEAD` before each break).

### 3. `get_anova(d_np_rep, ...)`: a property of the fixture, no issue

The three replicate columns are exact multiples of `wt` (1.02, 0.98, 1.01). Scaling the weights does not move GLM coefficients, so every replicate fit equals the full fit. Probe: the replicate standard errors are 1e-14 to 1e-15, that is, zero. The LRT saddlepoint step then has no root and `stats::uniroot()` stops. `survey::regTermTest(method = "LRT")` on the same `svrepdesign()` also stops ("invalid 'xmin' value"). On 20 non-proportional replicate columns `get_anova()` runs, and on the fixture `method = "Wald"` runs. So the cause is a degenerate fixture. No issue is needed.

The builder's comment in the block says the call stops "on this three-replicate design". The cause is the proportional columns, not the count of three. This is a wording error in a comment; it does not block. A one-line correction before commit is optional.

The drop leaves one gap: no block checks that `get_anova()` on a replicate-weighted nonprob design raises no copy. Its refits go through the same dispatcher as `survey_glm(d_np_rep, ...)`, which the block does check. `get_anova(d_np_rep, y1 ~ y2 + grp, method = "Wald")` runs on this fixture and could fill the gap in a later PR. The plan's rule (drop the call) was followed, so this is not a BLOCK.

## Break-it checks

| Break | Red blocks |
|---|---|
| A (builder's and mine): flag set after the signal | U4 block only |
| C (mine): `.reset_nonprob_srs_fallback()` ignores `warned` and always clears the flag | `the test run starts with the SRS-fallback warning marked as raised`; `local_nonprob_srs_armed() restores the raised state when its frame exits` |
| D (mine): `.reset_nonprob_srs_fallback()` returns `TRUE`, not the old value, so the helper always restores "raised" | `local_nonprob_srs_armed() restores an armed state when its frame exits` |

Break D is the case row 3.11 names ("a helper that always restored raised would give 0"), and only that block catches it. Each break was reverted; `R/utils.R` equals `HEAD` at the end.

## Acceptance criteria

| AC | Result |
|---|---|
| 1 | Pass. Fixtures verbatim; header names #388 and the arm rule. |
| 2 | Pass. Four `test_invariants()` calls in the first block only. |
| 3, 4, 5 | Pass. 11 blocks, each armed, each count 1. |
| 6, 7, 9, 10 | Pass. |
| 8 | Pass with the `update()` substitute (deviation 1). |
| 11, 12, 13, 14, 15 | Pass. |
| 16 | Pass. Exactly two unarmed blocks, each with a comment. |
| 17 | Pass. 14 calls on three designs, 13 on `d_np_rep` (deviation 3), one arm each. |
| 18, 19, 20 | Pass. Snapshot text checked line for line. |
| 21 | Pass. |
| 22 | Pass. `_snaps/conversion.md` blob equals `HEAD`. |
| 23 | Pass. FAIL 0; WARN 222 = base; check 1 pre-approved NOTE; `air` clean. |

## Errata, for the trial record

| Id | Erratum | Split between documents? |
|---|---|---|
| E-1 (builder) | Plan task 6 and row 2.10 give `update(fit, . ~ . - grp)`, which cannot run (package defect). | No. The call was never run in planning ("unmeasured"). |
| E-1a (reviewer) | The builder's cause for E-1, "the stored call is named", is incomplete: a positional call fails too. The test comment is correct. | No. |
| E-2 (builder) | Rows 2.10 and 2.11 give 1 copy before; the plan marks both "unmeasured". | Yes. The test-spec and the plan disagree on the same column. |
| E-3 (builder) | Row 4.1 and task 22 expect `get_anova(d_np_rep, ...)` to run; it cannot on proportional replicate columns. | No. The fixture is in both documents; nobody ran the call. |
| E-3a (reviewer) | The block comment names the replicate count as the cause; the cause is that the columns are proportional to `wt`. | No. |
| E-4 (builder) | `snapshot_review()` is interactive; a new snapshot file has no `.new.md` [no such file] to review. | No. A process limit. |
| E-5 (builder) | Test-spec §Not tested is wrong on `options(warn = 2)`; U4 fixes it. | No. A reasoning error (PR 2 R-2). |
| E-6 (builder) | The domain-filtered block, marked unmeasured, also fails first (3 copies). | No. |

## Lines not asked for by the plan

Six section banners; a 4-line comment in the `update()` block; a 3-line comment in the `d_np_rep` block; a 2-line comment in the U4 block; and the `r <-` assignment is kept on every counted call, as the plan's template shows. All accepted. The U4 block itself is asked for by decision U4, not by the plan text.

## What a separate tester working from the test-spec alone would have caught

- The same two calls that cannot run (`update()` with a formula, `get_anova()` on `d_np_rep`). A tester would have hit them in the same way.
- Possibly the lost count-0 check for `get_anova()` on a replicate-weighted nonprob design: a tester reads row 4.1 as a list of 14 calls and might ask for a substitute call. I found it by reading the row against the block.
- A tester would run the full suite itself. I did not; I used the leader's gate log for the suite figures.
- I found nothing a tester would catch that this review missed on the rows themselves. The three break-it runs go beyond what a test-spec-only tester would run.

## Routed actions

- **Leader**: open a GitHub issue for `update.survey_glm_fit()` with a new formula (`R/glm-methods.R` line 500 writes the formula into the design position; `stats::update.default()` uses `call$formula`).
- **Leader, optional**: correct the `d_np_rep` block comment to name the proportional replicate columns as the cause.
- **PR 4 or later, optional**: add `get_anova(d_np_rep, y1 ~ y2 + grp, method = "Wald")` to the replicate-weighted nonprob no-copy block.
