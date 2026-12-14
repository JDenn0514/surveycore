# Changelog: fix/glm-calibration

**Branch:** `fix/glm-calibration`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #453

## Summary

On a calibrated, post-stratified or raked `survey_taylor` design, the
`survey_glm()` standard errors skipped the calibration projection, so they
differed from `survey::svyglm()` on the same `survey::calibrate()` design.
The coefficients already agreed. The GLM variance now projects the score
matrix with `.maybe_apply_calibration()` before the design variance, as the
descriptive path (`get_means()`, `get_totals()`, `get_freqs()`) does.

## Decision

The issue and the user's choice: call `.maybe_apply_calibration()` in the
GLM path, as the descriptive path does. Touch only the GLM path; #449 is the
same gap in `get_variance()`, `get_covariance()` and `get_corr()`, fixed
separately.

- The projection runs on the Taylor branch of `.glm_vcov_dispatch()` only.
  A replicate design ignores `@calibration` in every analysis: its
  replicate weights carry the calibration. A `survey_nonprob` design stores
  `@calibration` as provenance only, and its descriptive path does not
  project either.
- The score matrix has one row per design row, with zeros outside the
  domain and for rows that `na.action` drops, so the projection uses the
  full-sample calibration data, as `svyrecvar()` does on a subset of a
  calibrated `survey` design.
- The design df does not change. The descriptive means subtract the
  calibration rank from the df; `svyglm()` does not, and the oracle tests
  confirm the GLM df already equals `svyglm()`'s.

## Review pass

One opus review agent compared the SEs with `svyglm()` on linear,
post-stratified and raked designs, for Gaussian, quasibinomial and
quasipoisson fits, on the whole sample, a domain column, `filter()`, a
lonely-PSU domain, a domain that drops a stratum, and `NA` rows. All
matched (6e-15 Gaussian, 5e-9 quasibinomial). `get_t_test()` and
`get_diffs()` matched `svyttest()` and `svyglm()`. It found no numerical
defect and one change in behaviour:

- A calibrated design that lost rows through `subset()` or
  `surveytidy::slice()` keeps `@calibration` at its full length. Before,
  `survey_glm()` returned an unprojected SE for it without a word; now it
  raises `surveycore_error_caldata_projection_dimension_mismatch`, as
  `get_means()` already did. The error is kept, because the old SE was
  wrong, and it gains a "v" bullet that names the two ways out. A new test
  asserts the GLM error. The cause, `subset()` and `slice()` keeping a
  full-length `@calibration`, is in surveytidy and is not changed here.

## Changes

- `survey_glm()` applies the calibration projection to the score matrix on
  a calibrated `survey_taylor` design.
- The `survey_glm()` help page says so under "Calibrated designs".
- `surveycore_error_caldata_projection_dimension_mismatch` gains a "v"
  bullet: use `surveytidy::filter()` for a domain, or clear `@calibration`
  after removing rows.

## Files Modified

- `R/glm.R` — `.glm_vcov_dispatch()` and the `survey_glm()` roxygen.
- `R/calibration.R` — the "v" bullet on the dimension-mismatch error.
- `plans/error-messages.md` — row CAL-11 carries the full message.
- `tests/testthat/_snaps/calibration.md` — the new bullet.
- `man/survey_glm.Rd` — regenerated.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against `svyglm()`
  on linear, post-stratified and raked calibrations, whole sample and a
  domain (Gaussian), a quasibinomial fit, and `get_t_test()` against
  `svyttest()`. Removing the projection turns 10 expectations red. One
  block asserts the error on a calibrated design with rows removed.

## Published numbers

The SE of every coefficient of a `survey_glm()` fit on a calibrated Taylor
design, and the variance-covariance matrix, CI, test statistic and p-value
built from it. The parity inventory measured SE changes of 0.07% to 17%
(median 0.5%) over linear, post-stratified and raked designs and every
subset. On the parity design `CAL_post`, the SE of `y2` in `y1 ~ g1 + y2`
moves from 0.4752 to 0.4575, equal to `svyglm()`.

`get_diffs()`, `get_t_test()`, `get_pairwise()` and `get_anova()` fit
through `survey_glm()`, so their SE, CI, statistic and p-value move by the
same amount on a calibrated design. Coefficients, point estimates and the
design df do not move. Uncalibrated designs do not move.

## Release note

- `survey_glm()` on a calibrated, post-stratified or raked design (built
  with `as_survey(calibration = )`) now applies the calibration projection
  to its standard errors, as `survey::svyglm()` does on a
  `survey::calibrate()` design. The SEs move by 0.07% to 17% (median 0.5%),
  and so do the SEs, CIs and p-values of `get_diffs()`, `get_t_test()`,
  `get_pairwise()` and `get_anova()` on such a design (#453).
- `survey_glm()` on a calibrated design that lost rows (for example through
  `subset()`) now raises `surveycore_error_caldata_projection_dimension_mismatch`,
  as `get_means()` does. Before, it returned standard errors without the
  calibration projection.
