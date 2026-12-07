# Implementation — PR 4: docs/nonprob-warn-once-docs

**Issue**: #388
**Base**: branch `docs/nonprob-warn-once-docs` at `d81a2f6f40cb46d6d2e2ba2e3a6eafab66afc44d`, checked before the first edit. Worked in the main checkout, as the leader asked. Nothing committed.
**HOLDs raised**: none. One erratum (E-1) is a conflict between the spec text and a fact found in PR 3; the text was copied verbatim as instructed.

## Write surface

- `tests/testthat/test-glm.R` — 2 lines added (two arms)
- `tests/testthat/test-nonprob-bootstrap-variance.R` — 8 lines added (seven arms and the `class =` line of the construction block), 1 line changed (a comma after the constructor call)
- `plans/error-messages.md` — row NB-2 replaced (1 line)
- `NEWS.md` — one bullet added at the end of `## Bug fixes` under the development version (12 lines)
- `.claude/rules/testing-surveycore.md` — one Quick Reference row and one section (22 lines)

The task 4 sweep found no further file. No `R/` change. No `_snaps/` change. Line endings stay CRLF in all five files (line count equals CR count in each).

## Summary

- Armed the last nine count-0 blocks in `test-glm.R` and `test-nonprob-bootstrap-variance.R`; the construction block now names `surveycore_warning_nonprob_srs_fallback` in its `expect_no_warning()`.
- A parser sweep of every `test-*.R` file found no unarmed block that asserts the warning or its absence, other than the two exempt blocks.
- Copied the three documentation texts from `spec.md` §Documentation contracts verbatim.

## Tasks

- [x] 1. `test-glm.R`: `local_nonprob_srs_armed()` on its own line before the counted call in `survey_glm() nonprob with repweights: no surveycore_warning_nonprob_srs_fallback emitted` (after `fx <- ...`, before `expect_no_warning(`) and in `get_means() on survey_nonprob with repweights: finite mean and se, no SRS fallback warning` (after the two design builds, before `result <- expect_no_warning(`).
- [x] 2. `test-nonprob-bootstrap-variance.R`: arm before the `expect_no_warning(` in each of the six named blocks. Their untyped `expect_no_warning()` calls are not changed; the plan asks for an arm only.
- [x] 3. Construction block: arm after `df <- make_survey_data(...)` and before the constructor call; `expect_no_warning(as_survey_nonprob(df, weights = wt), class = "surveycore_warning_nonprob_srs_fallback")`.
- [x] 4. Sweep: see the table below. None found.
- [x] 5. Row NB-2 replaced with the spec text, verbatim. The CN-3 row and the CN-3 note are unchanged.
- [x] 6. NEWS bullet appended as the last bullet of `## Bug fixes` under `# surveycore (development version)`, after the #377 bullet, verbatim.
- [x] 7. Section "The SRS-fallback warning is once per session" inserted after the both-modes section (after "Measured 2026-08-27 on `develop` at `e7493f0`.") and before "The oracle rule"; Quick Reference row inserted after the "Both input modes" row, which puts it in the same order as the sections. Both verbatim.
- [x] 8. Full suite run (below). `R CMD check` not run: the leader runs the gates.

## Sweep (task 4)

Method: two R scripts over every file in `tests/testthat/`, both using `parse(keep.source = TRUE)`, not `grep`.

1. Every top-level `test_that()` call whose body (title excluded) holds a `STR_CONST` token containing `surveycore_warning_nonprob_srs_fallback`, with the line of the first `local_nonprob_srs_armed()` call and the lines of the class tokens.
2. Every `test_that()` block whose body mentions a nonprob design or the golden helpers and holds an untyped `expect_warning()`/`expect_no_warning()`, `expect_silent()`, `expect_snapshot()`, `suppressWarnings()` or a call to `expect_quiet_golden()`, `expect_noisy_golden()`, `expect_na_marker_matches()` or `expect_warning_count()`. Each hit outside the class-naming list was read in context.

Pass 1 — the 59 blocks that name the class:

| File | Block | Arms before first counted call |
|---|---|---|
| `test-analysis-cell-equivalence.R` | `every golden scenario is asserted by at least one block` | n/a: compares fixture data only, runs no analysis call |
| `test-analysis-cell-equivalence.R` | `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` | yes, inside `expect_na_marker_matches()` before each of `ca[[fn]]()` and `cb[[fn]]()` (PR 2) |
| `test-analysis-methods-coef-vcov.R` | `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals` | yes (PR 2) |
| `test-analysis-totals.R` | `get_totals() factor level totals sum to the population size on every design class` | yes, before the nonprob call (PR 2) |
| `test-conversion.R` | the five blocks of PR 1 task 9 | yes (PR 1) |
| `test-glm.R` | `survey_glm() nonprob with repweights: no ... emitted` | yes (this PR) |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: emits ...` | yes (PR 1) |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: warning emitted exactly once` | yes (PR 1) |
| `test-glm.R` | `get_means() on survey_nonprob with repweights: finite mean and se, no SRS fallback warning` | yes (this PR) |
| `test-nonprob-bootstrap-variance.R` | `as_survey_nonprob() does not emit nonprob_srs_fallback at construction` | yes (this PR) |
| `test-nonprob-bootstrap-variance.R` | `get_means() on no-repweights survey_nonprob emits nonprob_srs_fallback` | yes (PR 1) |
| `test-nonprob-bootstrap-variance.R` | `SRS fallback warning still fires for JK1 nonprob without replicates` | yes (PR 1) |
| `test-nonprob-warn-once.R` | 45 blocks | yes; each arms on its first body line or after fixture builds, before its first counted call |
| `test-nonprob-warn-once.R` | `the test run starts with the SRS-fallback warning marked as raised` | exempt by design (no arm) |
| `test-nonprob-warn-once.R` | `local_nonprob_srs_armed() restores the raised state when its frame exits` | exempt by design (its only arm is inside the inner function `arm_and_leave()`) |

Pass 2 — blocks that do not name the class but assert on warnings near a nonprob design:

| File | Block(s) | Result |
|---|---|---|
| `test-nonprob-bootstrap-variance.R` | the six repweight blocks (untyped `expect_no_warning()`) | armed in this PR (task 2) |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text` | armed (PR 1) |
| `test-analysis-cell-equivalence.R` | the 7 quiet and 6 noisy golden blocks | armed inside `expect_quiet_golden()` / `expect_noisy_golden()` before each scenario call (PR 1) |
| `test-analysis-cell-equivalence.R` | NA-marker blocks on Taylor, replicate, two-phase | armed inside `expect_na_marker_matches()` (PR 2) |
| `test-analysis-cell-equivalence.R` | `a call that errors under lonely.psu fail raises no small-cell warning`; `get_variance() and get_covariance() results carry no stored covariance matrix`; `get_means() keeps a stored variance ...`; the error snapshot blocks | Taylor or replicate designs only (`lonely`, `tay`, `blk65` are `as_survey()` designs); about other warnings; left |
| `test-conversion.R` | `as_svydesign() converts an unfiltered plain nonprob unrestricted`; `... an all-FALSE marker on a plain nonprob to zero rows`; `as_svydesign() raises the SRS warning once on a filtered plain nonprob` | assert `surveycore_warning_nonprob_srs_conversion` (CN-3), a different class; `as_svydesign()` does not reach a dispatcher; left |
| `test-analysis-corr.R` | `get_corr() polychoric raises PC-7 ...`, `get_corr() polyserial raises PC-7 ...` | error snapshots; the call aborts before any dispatcher; left (the PR 3 polychoric block covers the flag) |
| `test-analysis-means.R`, `test-analysis-covariance.R`, `test-nonprob-bootstrap-variance.R`, `test-glm.R` | blocks that wrap nonprob calls in `suppressWarnings()` | assert no warning, only values; left |
| `test-constructors.R`, `test-methods-print.R`, `test-validators.R`, `test-labelled-storage.R`, `test-analysis-helpers.R`, `test-nonprob-bootstrap-variance.R` (`bootstrap SE is unchanged ...`) | snapshot blocks on nonprob constructors, `print()`, `summary()`, or replicate-weighted designs | reach no dispatcher's SRS branch; left |

Result: **none found**. No file beyond the five in the write surface changed.

## Test results

- The two edited files with `testthat::test_file()` after `devtools::load_all()` (without `NOT_CRAN`): `test-glm.R` 0 failures, 578 passing, 16 skipped, 2 warnings; `test-nonprob-bootstrap-variance.R` 0 failures, 81 passing, 1 skipped, 3 warnings. These warnings are pre-existing and are inside the 222 below.
- One final full run, `NOT_CRAN=true Rscript -e "devtools::test()"` (Windows, no locale variables): **`[ FAIL 0 | WARN 222 | SKIP 4 | PASS 16963 ]`**. This equals the base figure from PR 3's tree, 222 warnings and 16,963 passing (AC 7). The pass count does not move, because an arm adds no expectation and the `class =` argument adds none.
- The log names `nonprob_srs_fallback` 0 times.
- `git status` shows no file under `tests/testthat/_snaps/` as modified after the run, so no restore was needed.

## Errata

| Id | Erratum | Cause | Split between documents? |
|---|---|---|---|
| E-1 | `spec.md` §Documentation contracts row NB-2 (and plan AC 3, test-spec row 7.1) lists `update()` on a `survey_glm_fit` as a raising function. PR 3 found that `update()` with a new formula cannot run on any design (`R/glm-methods.R` line 500 writes the formula into position 2 of the stored call, which is the design); `update()` with `family =` refits and raises one copy. The row's claim holds for `update()` calls that run, so the copied text is not false, but a reader may expect a formula update to work. Copied verbatim as instructed. The leader may add a note to NB-2 once the `update()` issue exists. | A pre-existing package defect that no planning document ran into (PR 3 E-1). | No. |
| E-2 | The spec's testing-surveycore.md section holds one line of 99 characters ("calls `local_nonprob_srs_armed()` before its first counted call. The helper re-arms the warning for"), where every other line in the section wraps near 80. Copied verbatim; a reflow would change no word. | A wrapping slip in the spec text. | No. |
| E-3 | Plan task 7 and spec say "add one row to the Quick Reference table" but give no position. I put it after the "Both input modes" row, so the table follows the section order. | The documents leave the position open. | No. |
| E-4 | Plan task 8 says "`R CMD check` passes"; the leader's brief says not to run it. Not run. | The brief overrides the plan for the slim-pipeline trial (T1–T3). | No. |

## Lines not asked for by the plan

None. Every added line is an arm, the `class =` argument of task 3, or verbatim spec text.

## Notes for the leader

- PR 3's review suggested (optional, "PR 4 or later") adding `get_anova(d_np_rep, y1 ~ y2 + grp, method = "Wald")` to the replicate-weighted nonprob no-copy block. It is not in this PR's tasks or write surface, so it is not done.
- The six repweight blocks in `test-nonprob-bootstrap-variance.R` keep their untyped `expect_no_warning()`. After the arm they now catch an SRS-fallback copy and any other warning. The plan asked for an arm only.
- `air format --check` passes on `test-glm.R`. It fails on `test-nonprob-bootstrap-variance.R` at the same places as on `d81a2f6` (the helper `.make_nonprob_rep()`, the `.nonprob_rep_na_warn()` blocks and the JK1 `for` loops). Proof: `air format` applied to a copy of the base file and to a copy of the branch file gives outputs that differ only in this PR's 8 added lines and 1 changed line. So this PR's lines are air-clean, and the rest was not reformatted.
