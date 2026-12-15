# Changelog: fix/diffs-n-fit-rows

**Branch:** `fix/diffs-n-fit-rows`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #459. The `n` column of `get_diffs()` counted every in-domain row
with the treatment (and group) observed. The model drops more rows than
that: rows with an `NA` outcome or covariate, and the phase-1-only rows of
a two-phase design. `n` now counts the rows the `survey_glm()` fit uses, as
`get_means()` counts the rows with the outcome observed. `n_weighted` sums
the weights over the same rows.

A new helper, `.glm_used_rows()` in `R/utils.R`, reads these rows off the
fit: the rows `survey_glm()` passes to `stats::glm()` (now one helper,
`.glm_fit_domain()`, which `survey_glm()` also calls) less the rows in the
model frame's `na.action`.

## Output that moves

- `get_diffs()` `n` and `n_weighted`, on any data with an `NA` in the
  outcome, a covariate or a group, and on every two-phase design. On the
  parity frame (`plans/survey-parity/scripts/_harness.R`), design `T_sc`
  with outcome `yna`: `216 121 63` before, `199 107 54` after. Two-phase
  designs `TP_full` and `TP_approx`: `n` now matches the phase-2 rows that
  `svyglm()` fits.
- The small-cell warning reads the same `n`, so it can now fire on a cell
  it passed before.
- Estimates, SEs, CIs and p-values do not move.

## Release note

- `get_diffs()`: the `n` and `n_weighted` columns count the rows the model
  uses. Rows with a missing outcome, treatment, group or covariate, and the
  phase-1-only rows of a two-phase design, are no longer counted (#459).

## Files Modified

- `R/utils.R`: `.glm_fit_domain()` and `.glm_used_rows()`
- `R/glm.R`: `survey_glm()` step 2 calls `.glm_fit_domain()`
- `R/analysis-diffs.R`: pass the fit's rows to `.build_diffs_output()`;
  roxygen for `n` and `n_weighted`
- `R/analysis-diffs-helpers.R`: `.build_diffs_output()` argument
  `domain_mask` renamed `used_rows`
- `man/get_diffs.Rd`
- `tests/testthat/test-analysis-diffs.R`: four blocks; the two-phase block
  sets `min_cell_n = 0L`, because its phase-2 cells are under 30
- `tests/testthat/test-analysis-diffs-helpers.R`: argument rename

## Verification

- Oracle: `n` equals the per-level counts of the `svyglm()` model frame on
  a Taylor design with an `NA` outcome and on a two-phase design.
- Break-it: with the old mask (`.apply_domain(design)`) the four new blocks
  fail on all seven assertions.
