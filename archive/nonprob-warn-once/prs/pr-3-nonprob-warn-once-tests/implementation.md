# Implementation — PR 3: test/nonprob-warn-once

**Issue**: #388
**Base**: branch `test/nonprob-warn-once` at `9c106a06115293fee6c5570b9425fb70e5003733`, checked before the first edit. `HEAD:R` = `1eb6ef4b54a2d504adcd57ab64daad9656baa1cf` at the start and at the end. Nothing committed.
**HOLDs raised**: none. One plan call could not run as written (erratum E-1, the `update()` block); read it before review.

## Write surface

- `tests/testthat/test-nonprob-warn-once.R` (new, 833 lines, 46 blocks, CRLF in the working tree like the other test files)
- `tests/testthat/_snaps/nonprob-warn-once.md` (new, 36 lines, LF)

No other file changed. `git diff --stat -- R` is empty, and `git hash-object R/utils.R` equals `HEAD:R/utils.R` (`78bf1ee`) after the D3 break was reverted.

## Summary

- One new file holds every PR 3 block: the fixtures of task 1, the invariants block, 11 one-copy blocks (task 3), 12 nested-call blocks (task 6), 12 session-rule blocks (tasks 9 to 20), the U4 `options(warn = 2)` block, 4 no-copy blocks (task 22), 3 snapshot blocks and 2 edge-case blocks.
- The U4 block is the only block in the file that turns red when the flag is set after the signal (spec D3).
- 23 of the 46 blocks fail at the PR 1 merge commit `d60aec9`, before the switch; with the snapshot file present, the 3 snapshot blocks fail there too.
- Two plan calls could not run: `update(fit, . ~ . - grp)` (a defect in `update.survey_glm_fit()`, E-1) and `get_anova(d_np_rep, ...)` (stops in `stats::uniroot()`, task 22 rule).

## Tasks

- [x] 1. File created with the task 1 fixture code verbatim and a header comment that names #388 and says every block arms first, except the two that say why.
- [x] 2. `the fixture designs pass the design invariants`: `test_invariants()` on `d_np`, `d_tay`, `d_rep`, `d_tph`. No other block calls it.
- [x] 3. 11 blocks, names and calls as the table gives. Each arms, then `r <- expect_warning_count(<call>, "surveycore_warning_nonprob_srs_fallback", 1L)`. The domain block builds `d_dom` before the arm.
- [x] 4. Failing-first: see the table below.
- [x] 5, 6. 12 blocks, names, calls, class vectors and `n` as the table gives. The four "needs fit" blocks arm, build `fit` with `expect_warning_count(..., 1L)`, arm again, then count. The `update()` block uses `update(fit, family = stats::gaussian())`, not the plan's call (E-1).
- [x] 7. Failing-first: see the table below.
- [x] 8 to 20. 12 blocks in the plan's order, as written. Task 9 carries the muffled-copy comment. Tasks 17 and 18 carry the no-arm comments. Task 19 carries "A helper that always restored "raised" would give 0 here."
- [x] U4. `a first copy stopped by options(warn = 2) keeps the session copy used`, after the task 20 block and before the task 22 blocks. See §U4.
- [x] 21. File and full-suite runs: see §Test results.
- [x] 22. 4 blocks, one arm each at the top, every call wrapped in `expect_no_warning(<call>, class = "surveycore_warning_nonprob_srs_fallback")`. The `d_np_rep` block drops `get_anova()` (see §Recorded under tasks 15 and 22). 14 calls on `d_tay`, `d_rep`, `d_tph`; 13 on `d_np_rep`.
- [x] 23 to 25. Three `expect_snapshot()` blocks. Task 25 arms, builds `fit`, arms again, then snapshots.
- [x] 26, 27. The all-NA and the `min_cell_n = 10000L` blocks, as written.
- [x] 28. Snapshot text checked against tasks 23 to 25 (see §Snapshot text).
- [x] 29. `_snaps/conversion.md` byte-identical (see §Test results).

Block order in the file: invariants; task 3 (11); task 6 (12); tasks 9 to 20 (12); U4; task 22 (4); tasks 23 to 25 (3); tasks 26 and 27 (2). Total 46.

AC 16: two blocks have no block-level arm, `the test run starts with the SRS-fallback warning marked as raised` and `local_nonprob_srs_armed() restores the raised state when its frame exits`, and each says why in a comment. The U4 block arms. Every other block arms before its first counted call.

## Failing-first (tasks 4 and 7)

Worktree `../surveycore-pr3-prefail` at `d60aec94bb4274c4ca9bfdd429824a9057b18679` (PR 1 merge, before the switch), the new test file copied in, `NOT_CRAN=true`, `devtools::load_all()` + `testthat::test_file()`, Windows, R 4.6.1. The worktree was removed with `git worktree remove --force` and `git worktree prune`.

Copies measured with a script (not a test) that re-arms, runs the call under a calling handler, and counts this class. The same script on this branch gives 1 for every row.

| Block | Plan's copies before | Measured at `d60aec9` | Red at `d60aec9` |
|---|---|---|---|
| `get_means()` grouped | 3 | 3 | yes |
| `get_totals()` grouped | 3 | 3 | yes |
| `get_freqs()` grouped | 6 | 6 | yes |
| `get_corr()` three-variable | 3 | 3 | yes |
| `get_ratios()` grouped | 9 | 9 | yes |
| `get_quantiles()` grouped | 9 | 9 | yes |
| `get_variance()` grouped two-variable | 6 | 6 | yes |
| `get_covariance()` three-variable | 3 | 3 | yes |
| `survey_glm()` | 1 | 1 | no |
| `get_means()` one-cell | 1 | 1 | no |
| `get_means()` domain-filtered | unmeasured | 3 | yes |
| `get_diffs()` | 1 | 1 | no |
| `get_t_test()` grouped | 3 | 3 | yes |
| `get_pairwise()` | 3 | 3 | yes |
| `get_effective_n(method = "deff")` | 3 | 3 | yes |
| `get_anova()` on a fit | 3 | 3 (+1 inference) | yes |
| `get_anova(method = "Wald")` two-term | 1 | 1 (+1 inference) | no |
| `anova()` on a fit | 3 | 3 (+1 inference) | yes |
| `get_anova()` on a design | 4 | 4 (+1 inference) | yes |
| collection of two plain nonprob designs | 2 | 2 | yes |
| `update()` on a fit | unmeasured | 1 with `family = stats::gaussian()`; the plan's `. ~ . - grp` errors (E-1) | no |
| collection with one replicate-weighted member | unmeasured | 1 | no |
| `survey_glm(quiet = TRUE)` | unmeasured | 1 | no |

Every measured value equals the plan's. The other blocks that are red at `d60aec9`: `a second get_means() call in the session raises no SRS-fallback warning` (2 failures), `a call on a second nonprob design ...`, `a call that stops after the SRS-fallback warning ...`, `the test run starts with ... marked as raised`, `local_nonprob_srs_armed() restores the raised state ...`, the U4 block, and `get_means() with min_cell_n above every cell ...`. Total red: 23 of 46 blocks. A second run with the snapshot file copied in also turns the 3 snapshot blocks red (the third bullet is missing before the switch).

## U4 — `options(warn = 2)` block

**Class probe.** Under `withr::with_options(list(warn = 2), get_means(d_np, y1, min_cell_n = 0L))` with the flag clear, the error has class `c("simpleError", "error", "condition")` and no parent. R builds a new error from the message, `(converted from warning) ! <survey_nonprob> object has no bootstrap replicate weights. ...`. The warning's class does not carry over, so `expect_error(class = "surveycore_warning_nonprob_srs_fallback")` cannot match. The flag reads `TRUE` after the error.

**The block** therefore matches the message: `expect_error(withr::with_options(list(warn = 2), get_means(d_np, y1, min_cell_n = 0L)), regexp = "object has no bootstrap replicate weights", fixed = TRUE)`, then `expect_no_warning(<same call>, class = "surveycore_warning_nonprob_srs_fallback")`. The phrase sits inside the first 61 characters of the `!` bullet, so cli's line wrap cannot split it. A comment in the block says why it matches the message.

**Break-it.** With the Edit tool I moved `.surveycore_session$nonprob_srs_warned <- TRUE` in `.warn_nonprob_srs_fallback()` (`R/utils.R`) to after `cli::cli_warn()`. Ran the whole new file: 1 block of 46 red, the U4 block (1 failure). Every other block stayed green. Reverted with the Edit tool. `git diff R/utils.R` is empty (0 bytes), and the blob hash equals `HEAD:R/utils.R`.

## Snapshot text

`tests/testthat/_snaps/nonprob-warn-once.md` was written by testthat on the first run, as a new file, not as a `.new.md` [no such file]. I printed it and compared it with tasks 23 to 25: each matches line for line, inside the file's standard 4-space indent. No `snapshot_accept()` was needed, because a new snapshot file is not a pending change. A second run passed against it. No other `_snaps/` file changed in content.

```
# the SRS-fallback warning text has three bullets

    Code
      r <- get_means(d_np, y1, group = grp, min_cell_n = 0L)
    Condition
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.

# the SRS-fallback warning comes before the small-cell warning

    Code
      r <- get_means(d_np, y1, group = grp, min_cell_n = 10000L)
    Condition
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.
      Warning:
      ! 3 cells have fewer than 10000 unweighted observations. Estimates in these cells may be unreliable for public reporting (AAPOR guidance).

# the inference warning comes before the SRS-fallback warning on a fit

    Code
      r <- get_anova(fit)
    Condition
      Warning:
      ! Variance for nonprob designs is model-based; inference assumes the fitted model is correctly specified.
      i ANOVA p-values do not account for selection bias.
      v Treat results as model-based inference; for design-based ANOVA use a probability-sample design.
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.
```

## Test results

Windows, R 4.6.1, no locale variables, `NOT_CRAN=true`.

| Run | FAIL | WARN | SKIP | PASS |
|---|---|---|---|---|
| `test-nonprob-warn-once.R`, `devtools::load_all()` + `testthat::test_file()` | 0 | 0 | 0 | 251 |
| Full suite, one run, `devtools::test()` | 0 | 222 | 4 | 16963 |

- WARN 222 equals the base figure 222 (AC 23). The new file adds no warning. The full log holds no copy of the fallback text.
- PASS 16712 → 16963: +251, exactly the new file's count.
- `_snaps/conversion.md`: blob `64f3176` in the working tree and at `HEAD`, so byte-identical; its snapshot passed in the full run (AC 22, task 29).
- No tracked `_snaps/` file showed as modified after the runs, so no line-ending restore was needed.
- `air format --check tests/testthat/test-nonprob-warn-once.R`: exit 0.
- `R CMD check`: not run; the leader runs the gates. No roxygen changed, so `devtools::document()` is not needed.

## Recorded under tasks 15 and 22

- **Task 15**: the polychoric call raised no copy. The block passes as written.
- **Task 22, `d_np_rep`**: `get_anova(d_np_rep, y1 ~ y2 + grp)` errors with class `simpleError` from `stats::uniroot()` ("f() values at end points not of opposite sign"), reached through `.reg_term_test()` → `.pFsum_sad()` → `.pchisqsum_sad()` in `R/variance-vendored-saddlepoint.R`. The fixture has three near-identical replicate columns (`wt` × 1.02, 0.98, 1.01). Dropped from that block only, with a comment; the inference-warning wrapper went with it. The other 13 calls pass.
- **Task 22, other designs**: all 14 calls pass on `d_tay`, `d_rep` and `d_tph`, and no call raised a warning of another class, so no `expect_warning(class = )` was added.
- No block raised a warning class the plan does not name.
- `get_effective_n(method = "kish")` prints the message `x is ignored when method = 'kish'` (a message, not a warning). It does not touch any count.

## Errata

| Id | Erratum | Cause | Split between documents? |
|---|---|---|---|
| E-1 | Plan task 6 and test-spec row 2.10 give `update(fit, . ~ . - grp)`. It errors with `surveycore_error_unsupported_class` ("Got <formula>"), before and after the switch. `update.survey_glm_fit()` (`R/glm-methods.R:500`) writes the new formula to `call[[2L]]`, but the stored call is `survey_glm(design = d_np, formula = ...)`, so position 2 is the design. `update(fit, formula = y1 ~ y2)` fails the same way, because `formula` partially matches `formula.`. The block uses `update(fit, family = stats::gaussian())`, which refits the stored call through the same `eval()` line and raises 1 copy. This is a package defect outside this PR's write surface; the suite has no test of `update()` with a formula. The leader may prefer a HOLD and an issue. | A defect in `R/glm-methods.R` the planner did not run into; the "unmeasured" mark shows the call was never run. | No. |
| E-2 | Test-spec rows 2.10 and 2.11 give 1 copy before #388; the plan marks both "unmeasured". Measured: 2.11 is 1; 2.10 cannot run as written (E-1), and the substitute gives 1. | The plan and the test-spec disagree on the same column. | Yes. |
| E-3 | Plan task 22 and row 4.1 expect `get_anova(d_np_rep, ...)` to raise one inference warning. On this fixture it errors in `stats::uniroot()`. The plan's own rule covers it (dropped, recorded). | The fixture's three replicate columns are too close together for the saddlepoint step; not measured in planning. | No. |
| E-4 | Plan task 28 says review with `testthat::snapshot_review()`. That is interactive, and testthat wrote the new file directly, with no `.new.md` [no such file] to review. I printed and compared the text. | A process limit (same as PR 2 R-4). | No. |
| E-5 | Test-spec §Not tested says `options(warn = 2)` needs no test. Decision U4 adds the block; the break-it above shows it is the only block that sees D3. | A reasoning error in the test-spec (PR 2 review R-2). | No. |
| E-6 | Plan task 4 says the grouped blocks fail first. The domain-filtered block, marked unmeasured, also fails first (3 copies). | The column was not measured; no conflict. | No. |

## Lines not asked for by the plan

- Section banner comments: `# ---- One copy on a multi-cell call`, `# ---- One copy on a nested call`, `# ---- The session rule`, `# ---- No copy on other designs`, `# ---- Text and order`, `# ---- Edge cases`.
- A 4-line comment in the `update()` block that says why it does not use `. ~ . - grp` (E-1).
- A 3-line comment in the `d_np_rep` no-copy block that says why `get_anova()` is left out.
- A 2-line comment in the U4 block that says why it matches the message, not the class.
- The task 22 blocks were generated by a throwaway script in the scratchpad, then formatted by `air`; the script is not in the repository.
