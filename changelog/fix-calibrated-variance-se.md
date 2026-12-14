# Changelog: fix/calibrated-variance-se

**Branch:** `fix/calibrated-variance-se`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #449

## Summary

Closes #449. On a calibrated Taylor design (`as_survey(calibration = )`),
`get_variance()`, `get_covariance()` and `get_corr()` now project the
influence of their estimate on the calibration variables before the variance
step. `get_means()`, `get_totals()` and `get_freqs()` already did this. The
three functions now match `survey::svyvar()` on a `calibrate()` or
`postStratify()` design to about 1e-16.

This changes published numbers. On a calibrated Taylor design, every SE from
the three functions moves, and the `var`, `cv`, `moe`, `deff` and confidence
interval columns move with it. The estimates do not change. The parity
inventory measured the old gap as:

| Function | SE relative difference before |
|---|---|
| `get_variance()` | 0.2% to 1.2% |
| `get_covariance()` | 0.1% to 4.7% |
| `get_corr()` (Pearson) | 0.04% to 4.5% |

On the reproduction in the issue, the `get_variance()` SE moves from 7.4537
to 7.5587, the `svyvar()` value. Designs without calibration, replicate
designs, two-phase designs and non-probability designs do not change.

## Decision

Match `survey`. `svyvar()` is `svymean()` of the score
`(y - ybar)^2 * n / (n - 1)` with `ybar` fixed, so on a calibrated design its
SE projects the influence of that mean on the calibration variables. The
three surveycore paths already build that influence; they now call the same
projection as the mean path (`.maybe_apply_calibration()`).

## Files Modified

- `R/calibration.R` — new `.project_finite_influence()`. It calls
  `.maybe_apply_calibration()` when every influence value is finite and
  returns the matrix unchanged otherwise, because `qr.resid()` aborts on a
  non-finite value. Without the guard, `get_corr(na.rm = FALSE)` with an
  `NA` aborted on a calibrated design.
- `R/analysis-variance-helpers.R` — `.taylor_variance_cell()` projects its
  influence column.
- `R/analysis-covariance-helpers.R` — `.covariance_pair_taylor()` projects
  its influence column.
- `R/variance-taylor.R` — `.vcov_pair_taylor()` projects its three influence
  columns, so the Pearson SE in `get_corr()` moves too.
- `tests/testthat/helper-calibrated-pair.R` — new. Builds a paired
  surveycore and `survey` design for linear calibration, post-stratification
  and raking, and the whole-sample, domain and group subsets.
- `tests/testthat/test-analysis-variance.R`,
  `tests/testthat/test-analysis-covariance.R`,
  `tests/testthat/test-analysis-corr.R` — one oracle block each against
  `svyvar()`: three calibrations by three subsets, asserting the estimate,
  the SE and both interval bounds. Raking runs in its own block with
  `skip_if_not_installed("MASS")`, because `survey`'s raking needs MASS and
  the CI library lacks it. `test-analysis-corr.R` also pins that
  `na.rm = FALSE` with an `NA` returns `NA` on a calibrated design.
- `tests/testthat/fixtures/analysis-cell-golden.rds` — the entries
  `variance/cal`, `variance/cal_dom`, `covariance/cal` and
  `covariance/cal_dom` are re-recorded on this branch. Their se, var, cv,
  moe, deff and interval columns moved; their estimate, `n` and
  `n_weighted` did not. No other entry changed.
- `tests/testthat/helper-cell-golden.R` — a comment says why those entries
  were re-recorded.

## Changes

- Project the variance, covariance and Pearson correlation influence on the
  calibration variables on a calibrated Taylor design (issue #449)
- Pin estimate, SE and both bounds against `svyvar()` for three calibrations
  on the whole sample, a domain and a group

## Release note

On a calibrated, post-stratified or raked Taylor design, `get_variance()`,
`get_covariance()` and `get_corr()` now compute standard errors that account
for the calibration, as `get_means()` and `get_totals()` already did. They
now match `survey::svyvar()`. The SEs move by up to about 5%; the estimates do
not change (#449).

## Not changed

`survey_glm()` has the same gap (#453). It is fixed separately.

A calibrated design whose rows were physically removed (`subset()`,
`dplyr::slice()`) keeps a full-length `@calibration`. `get_means()` and
`get_totals()` already refused it with
`surveycore_error_caldata_projection_dimension_mismatch`. The three
functions here now refuse it with the same error. Before, they returned the
unprojected SE, which this change shows is wrong. `survey` keeps every row
on `subset()` and gives the domain answer. Making a physical subset of a
calibrated design work is a separate change.

## Review

One review pass ran on the first commit. It found no SE that differs from
`svyvar()` across `NA` and `Inf` values, `na.rm = FALSE`, domains of 0, 1
and 2 rows, single-level groups, two calibration elements, an FPC, every
`survey.lonely.psu` option and 40 grouped variables. It reported the
row-drop refusal above, which is accepted as recorded.
