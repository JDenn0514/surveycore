# Implementation — PR 1: fix/nonprob-warn-once-flag

**Issue**: #388
**Arc base commit**: `1c726d309971b4fa6b13c6c4f095c3ed5be0d919` (tree `d5de7e887dbfe49046256f8d2c729d8ac55e32ea`), branch `fix/nonprob-warn-once-flag`, checked before the first edit.
**HOLDs raised**: none.

## Summary

- `R/utils.R` gains the session environment `.surveycore_session` (flag `nonprob_srs_warned = FALSE`) and `.reset_nonprob_srs_fallback(warned = FALSE)`, which sets the flag and returns the old value invisibly.
- `.warn_nonprob_srs_fallback()` is not added. No code under `R/` reads the flag yet, so behaviour does not change.
- New test helper `local_nonprob_srs_armed()` and setup file `setup-nonprob-srs.R`, both verbatim from `spec.md`.
- Every existing count-1 block named in the plan arms before its first counted call. The glm "exactly once" block counts with `expect_warning_count()`.

## Tasks

- [x] 1. Arc base SHA recorded above.
- [x] 2. `R/utils.R`: added `.surveycore_session` (the two lines from `spec.md`, verbatim) and `.reset_nonprob_srs_fallback()`, placed after the file header and before `.glm_confint()`. No `.warn_nonprob_srs_fallback()`.
- [x] 3. `tests/testthat/helper-nonprob-srs.R` created, comment and body verbatim.
- [x] 4. `tests/testthat/setup-nonprob-srs.R` created, comment and body verbatim.
- [~] 5. Full suite before the arms: not run separately. The leader asked for one full run at the end, and the agent file limits full runs per PR. The four edited files were compared against the base commit instead (see Test results).
- [x] 6. `test-analysis-cell-equivalence.R`: `local_nonprob_srs_armed()` on its own line immediately before each `scenarios[[id]]()` call inside the `for` loop of `expect_quiet_golden()` and `expect_noisy_golden()`. `expect_na_marker_matches()` not touched.
- [x] 7. `test-glm.R`: armed the three `survey_glm() nonprob NULL repweights` blocks (emits, snapshot, exactly once), after `fx <- .glm_nonprob_fixtures()` and before the counted call.
- [x] 8. The "exactly once" block: `withCallingHandlers()` count and `expect_equal(count, 1L)` replaced by `expect_warning_count(survey_glm(fx$nonprob_no_rep, y1 ~ y2), "surveycore_warning_nonprob_srs_fallback", 1L)`. No other warning class appeared.
- [x] 9. `test-conversion.R`: armed the five blocks, each on its own line directly before the first counted `get_means()` call (after the design build).
- [x] 10. `test-nonprob-bootstrap-variance.R`: armed the two blocks before `expect_warning(get_means(d, y1), ...)`.
- [x] 11. Nothing else changed in these blocks.
- [x] 12. Verified; see Test results.

## Files changed

- `R/utils.R` (modified, +23 lines)
- `tests/testthat/helper-nonprob-srs.R` (new)
- `tests/testthat/setup-nonprob-srs.R` (new)
- `tests/testthat/test-analysis-cell-equivalence.R` (+2)
- `tests/testthat/test-glm.R` (+6 / -7)
- `tests/testthat/test-conversion.R` (+5)
- `tests/testthat/test-nonprob-bootstrap-variance.R` (+2)

No file under `tests/testthat/_snaps/` changed (`git status` clean there after the full run). No `_snaps` file needed a line-ending revert.

## Test results

File-level, `NOT_CRAN=true`, `devtools::load_all()` then `testthat::test_file()`, Windows, no locale variables. Base = arc base commit in a temporary worktree (removed afterwards).

| File | Branch | Base |
|---|---|---|
| `test-glm.R` | 101 blocks, FAIL 0, WARN 2, PASS 594 | FAIL 0, WARN 2, PASS 593 |
| `test-conversion.R` | 227 blocks, FAIL 0, WARN 0, PASS 1178 | FAIL 0, WARN 0, PASS 1178 |
| `test-nonprob-bootstrap-variance.R` | 27 blocks, FAIL 0, WARN 3, PASS 82 | FAIL 0, WARN 3, PASS 82 |
| `test-analysis-cell-equivalence.R` | 65 blocks, FAIL 0, WARN 0, PASS 2951 | FAIL 0, WARN 0, PASS 2951 |

The +1 PASS in `test-glm.R` is the "exactly once" block: `expect_warning_count()` records one more expectation than the old `expect_equal(count, 1L)`.

Full suite, `NOT_CRAN=true Rscript -e "devtools::test()"`, one run on the branch:

`[ FAIL 0 | WARN 326 | SKIP 4 | PASS 16720 ]`

WARN 326 equals the leader's base gate figure. PASS is 16720 against 16719, the same +1 as above.

`air format --check` on the seven files: six pass. `test-nonprob-bootstrap-variance.R` fails, and it fails identically at the arc base commit (air would rewrite 60+ lines the PR does not touch). The two added lines are air-clean.

`R CMD check` and `devtools::document()`: not run. No roxygen changed (the new functions carry plain comments only). The leader runs the gates.

## Errata and observations

- **E-a — AC 8, `air format --check` on the PR's own files.** `tests/testthat/test-nonprob-bootstrap-variance.R` is not air-clean at the arc base commit. Cause: pre-existing formatting in lines this PR does not touch. Same situation as `archive/svydesign-replicate-bridge/` D16; read the gate as "the PR's added lines are air-clean". The file was not reformatted, because a reformat-only change must stay separate (`code-style.md`).
- **E-b — Task 5 not run as a separate full run.** Cause: the leader's instruction (one full run at the end) and the agent file's two-run budget. The file-level base comparison and the final full run cover what task 5 checks, because nothing reads the flag.
- **Observation, not reproduced.** One file-level run of the four files on the branch reported WARN 24 in `test-analysis-cell-equivalence.R`. Two later runs of the same files on the branch, and the full suite, reported 0 there and no change in the total. Nothing under `R/` reads the flag in this PR, so the arm cannot change a result. I could not reproduce or explain the 24; the leader's gate run is the check.
- No disagreement found between `spec.md`, `test-spec.md`, the plan and `decisions-nonprob-warn-once.md` for PR 1's scope.

## Lines not asked for by the plan

- `R/utils.R`: a section-banner comment block above `.surveycore_session` (5 comment lines) and one above `.reset_nonprob_srs_fallback()` (5 comment lines). They follow the banner convention of the file. `spec.md` says the reset function has "no roxygen block beyond a comment", so a comment is expected; its wording is mine.
- `.reset_nonprob_srs_fallback()` body: three lines (`old <- ...`, assignment, `invisible(old)`). The spec gives the contract, not the body text.
