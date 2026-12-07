# Review — PR 4: docs/nonprob-warn-once-docs

**Verdict**: PASS
**Issue**: #388
**Reviewer**: reviewer (opus), slim-pipeline trial. No tester ran, so this review also checks each row and criterion against the files and the test output.
**Tree reviewed**: HEAD `d81a2f6` plus the uncommitted diff of `tests/testthat/test-glm.R`, `tests/testthat/test-nonprob-bootstrap-variance.R`, `plans/error-messages.md`, `NEWS.md` and `.claude/rules/testing-surveycore.md`. The other `plans/` changes are leader bookkeeping and are out of scope.

## Summary

- The diff is the nine arms, the one `class =` argument, and three texts that match `spec.md` §Documentation contracts line for line. Nothing else.
- A parser sweep of all of `tests/testthat/` finds no unarmed block that asserts the warning or its absence, other than the two exempt blocks and one block that runs no analysis call.
- Gates: FAIL 0, WARN 222 (equal to the base, 222), PASS 16963 (equal to the base), coverage 96.34%, `R CMD check` Status: 1 NOTE (CRAN incoming feasibility, pre-approved), `check_pkgdown()` passes, `document()` wrote nothing.
- Break-it: removing the construction arm leaves the file green, as the plan says. With a constructor that raises the warning, the armed block turns red and the unarmed block stays green. So the arm is what lets the block fail.

## Step 1 — Convergence

| Row / AC | Check | Result |
|---|---|---|
| 6.15, 6.16 / AC 1 | `test-glm.R` lines 1279 and 1409: arm on its own line, before the `expect_no_warning()` at 1280 and 1410 | Pass |
| 6.24 / AC 1 | `test-nonprob-bootstrap-variance.R`: six blocks; each arms on the line before its `expect_no_warning()` (87/88, 101/102, 114/115, 127/128, 140/141, 272/273), after the design build | Pass |
| 6.25 / AC 1 | Construction block (line 56): arm at 58, before the constructor call; `expect_no_warning(..., class = "surveycore_warning_nonprob_srs_fallback")` | Pass |
| §6 completeness / AC 2 | See the sweep below | Pass |
| 7.1 / AC 3, AC 4 | NB-2 at `plans/error-messages.md` line 307 equals the spec's fenced row exactly. The function column has the sixteen entries. The condition says once per R session. Class unchanged. Template: two old bullets unchanged, third bullet added. The file differs from `HEAD` on line 307 only, so the CN-3 note is unchanged | Pass |
| 7.2 / AC 5 | `NEWS.md` lines 41–51 equal the spec's bullet exactly. It is the third and last bullet of `## Bug fixes` (line 22) under `# surveycore (development version)`; the next heading is `# surveycore 1.2.1` at line 53. It has each AC 5 element: the class and `survey_nonprob`; "once per R session"; once per cell and once per inner call; nothing later, also on a different design; `print()`; the new line; the `suppressWarnings(classes = ...)` form; a silenced copy counts; ends `(#388)` | Pass |
| 7.5 / AC 6 | `.claude/rules/testing-surveycore.md` lines 166–185 equal the spec's section exactly. Headings in order: both-modes rule (94), this section (166), oracle rule (187). It names `tests/testthat/setup-nonprob-srs.R` and `local_nonprob_srs_armed()`, says the quiet state holds under a test runner and not for a block run on its own, and says count-0 blocks arm too. Quick Reference row at line 13, text exactly as the spec gives it | Pass |
| AC 7 | Gate log: FAIL 0, WARN 222 = base 222. Check: 1 NOTE, pre-approved. `air`: see below | Pass |

**Write surface.** Five files, as plan PR 4 Files touched lists. Task 4 found no further file. No `R/` or `_snaps/` change.

### The sweep (AC 2), measured independently

Method: `parse(keep.source = TRUE)` and `utils::getParseData()` over every `.R` file in `tests/testthat/`. For each top-level `test_that()` call I took (a) whether a body `STR_CONST` names `surveycore_warning_nonprob_srs_fallback`, (b) the line of the first `local_nonprob_srs_armed()` call, (c) the line of the first assertion call, and (d) whether the body names a nonprob design and holds an assertion. I read each hit that did not arm first in context.

- 59 blocks name the class. 56 arm before their first assertion. The builder's count is also 59.
- The three that do not arm:
  - `every golden scenario is asserted by at least one block` (`test-analysis-cell-equivalence.R` line 66). It compares fixture data and runs no analysis call.
  - `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` (line 237). It counts through `expect_na_marker_matches()`, which arms before each of its two counted calls.
  - `the test run starts with the SRS-fallback warning marked as raised`. This block is exempt.
- The second exempt block, `local_nonprob_srs_armed() restores the raised state when its frame exits`, shows as "arm-first" only because of the nested arm in `arm_and_leave()`. By hand, it has no block-level arm, as PR 3's review found.
- `expect_quiet_golden()` and `expect_noisy_golden()` arm before each scenario call in their loops.
- 81 nonprob blocks with an assertion do not name the class and do not arm. I read each group:
  - Constructor, print and summary snapshots, and validator snapshots. None reaches a dispatcher.
  - `test-conversion.R` blocks. They assert `surveycore_warning_nonprob_srs_conversion`. A probe shows `as_svydesign()` on a plain nonprob raises only that class and leaves the flag `FALSE`.
  - Replicate-weighted nonprob blocks that assert `surveycore_warning_domain_replicates_na`.
  - PC-7 error snapshots.
  - Three `test-glm-anova.R` blocks on `designs$calibrated`, a nonprob design with no replicate weights. They reach the SRS branch but assert only `surveycore_warning_nonprob_inference`, which is typed. Under the setup flag the SRS copy is silent. Before the switch, these blocks added SRS copies to the warning count. They neither assert the warning nor assert its absence, so AC 2 does not reach them.
- Result: none found beyond the builder's list. This agrees with the builder.

## Step 2 — Tolerance integrity

No `expect_equal()` was added or changed. No violation.

## Step 3 — Scope discipline

The write surface equals the plan. No test outside this PR changed state: FAIL 0, and PASS equals the base at 16963. Arms add no expectations, and neither does the `class =` argument. `git diff --stat` at the end of this review equals the start.

## Step 4 — CRAN and gates

- `document()` wrote nothing.
- `R CMD check` Status: 1 NOTE. I read the log: "checking CRAN incoming feasibility", "Version contains large components". This NOTE is pre-approved.
- `check_pkgdown()` passes.

`air format --check`:

- `test-glm.R` exits 0.
- `test-nonprob-bootstrap-variance.R` would be reformatted.
- I ran `air format` on copies of the `HEAD` version and the branch version of `test-nonprob-bootstrap-variance.R`. The two outputs differ by 9 insertions and 1 deletion. These are exactly this PR's lines, so the PR's own lines are air-clean. The rest of the file failed on `develop` before this PR. T1 recorded the same case for PR 1, and `archive/svydesign-replicate-bridge/` D16 reads the gate the same way.

## Step 5 — Coverage

96.34%, the same as the base. The PR adds no `R/` code.

## Step 6 — Comprehension

There is no `comprehension.md` [no such file] for this arc. This step does not apply.

## Break-it check

| Break | Construction block | File result |
|---|---|---|
| A: remove the arm (line 58), code unchanged | green | 81 pass, 0 fail |
| B: arm present; `as_survey_nonprob()` calls `.warn_nonprob_srs_fallback()` after `match.call()` | **red** | 80 pass, 1 fail (this block only) |
| C: as B, arm removed | green | 81 pass, 0 fail |

Break A confirms the plan's statement that these count-0 arms cannot fail first. Breaks B and C show why the arm matters. Without it, a regression that raised the warning at construction would pass silently, because the setup file has already used the session copy.

Method note: the Edit tool was not available to me. I copied both files to the scratchpad and made each break with a line-addressed `sed`. I then restored both files from the copies. Their md5 hashes match the start (`d3e3d48f…` for the test file, `e889ff68…` for `R/core-constructors.R`), and `git status` matches the start. No `_snaps/` file changed.

## Judgments the leader asked for

### 1. Erratum E-1: `update()` in NB-2

**The text is true as written. No change is needed.**

- NB-2's condition column says the warning is raised when "a call reaches the SRS approximation". `update(fit, family = stats::gaussian())` re-evaluates the stored call and reaches the branch. PR 3 measured one copy.
- `update(fit, . ~ . + y3)` stops with `surveycore_error_unsupported_class` before any refit (probe on a nonprob design). It never reaches the branch, so the row says nothing false about it. The spec's behaviour rule 3 already covers this case: "any call that errors in validation before its first cell" leaves the flag unchanged.
- The NEWS bullet does not name `update()`.

The formula defect is in `R/glm-methods.R` line 500, not in this documentation. No GitHub issue exists for it yet: I searched open and closed issues. PR 3's review routed it to the leader, and it is still open.

If the leader wants the row to warn readers before the defect is fixed, the smallest edit is one function-column entry:

```
`update()` on a `survey_glm_fit` (a call that refits; see #NNN)
```

I do not recommend it. AC 3 and row 7.1 fix the function column as exactly sixteen entries in the spec's form. The edit would also go stale when the defect is fixed.

### 2. Erratum E-2: the 99-character line

This is a wrapping slip in the spec text, and the builder was right to copy it verbatim. It does not block. The 80-column rule in `code-style.md` governs R code, not rule prose. A reflow changes no word. If the leader reflows the paragraph at commit, this wording keeps every line under 80:

```
A block that asserts the warning, or asserts that a call does not raise it,
calls `local_nonprob_srs_armed()` before its first counted call. The helper
re-arms the warning for the rest of the block and restores the old state when
the block ends. A helper function that loops over several calls arms before
each call, because the first call that raises the warning uses it up.
```

### 3. Erratum E-3: Quick Reference row position

The row sits after "Both input modes" and before "Oracle tests against `survey`". This is the same order as the sections (both-modes, this one, oracle). The choice is correct.

## Errata, for the trial record

| Id | Erratum | Split between documents? |
|---|---|---|
| E-1 (builder) | NB-2 names `update()`; a formula `update()` cannot run (`R/glm-methods.R` line 500) | No. A package defect. The row stays true (judgment 1). |
| E-2 (builder) | The spec section has one 99-character line | No. A wrap slip in one document. |
| E-3 (builder) | The Quick Reference row position is not given | No. Both documents leave it open. |
| E-4 (builder) | Plan task 8 says to run `R CMD check`; the trial brief says the leader runs it | Yes, between the plan and the trial rules (T1–T3). This is a process split. The plan has no error. |
| R-1 (reviewer) | AC 7's "the PR's own R files pass `air format --check`" cannot hold for `test-nonprob-bootstrap-variance.R`, which fails on `develop` | No. Same as T1 and the archived D16. Read the gate as "the PR's own lines". |

## Lines not asked for by the plan

None. Every added or changed line is an arm, the task 3 `class =` argument (with the comma it needs), or verbatim spec text. The six repweight blocks keep their untyped `expect_no_warning()`. This is correct: the plan and row 6.24 ask for an arm only, and the untyped form already catches the class.

## What a separate tester working from the test-spec alone would have caught

- Rows 6.15, 6.16, 6.24 and 6.25 pass with or without the arm. A tester running them would see green either way, so a tester could only check them by reading the diff, as I did. A tester working from the test-spec alone would not run break B. Break B is the only check that shows the arms work.
- A tester would run the full suite itself. I used the leader's gate log for the suite figures and ran only the one test file (81 pass).
- I found nothing on rows 7.1, 7.2 and 7.5 that a tester would catch and this review missed. Each element was checked by an exact line match against the spec.

## Routed actions

- **Leader**: open the GitHub issue for `update.survey_glm_fit()` with a new formula. This item is carried over from PR 3 and is still open.
- **Leader, optional**: reflow the E-2 paragraph at commit, using the text above.
- **PR 5**: no input from this PR. The SRS-fallback count is 0 in the gate log, which is the PR 5 precondition.
