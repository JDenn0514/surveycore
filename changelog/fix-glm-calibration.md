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

## Changes

- `survey_glm()` applies the calibration projection to the score matrix on
  a calibrated `survey_taylor` design.
- The `survey_glm()` help page says so under "Calibrated designs".

## Files Modified

- `R/glm.R` — `.glm_vcov_dispatch()` and the `survey_glm()` roxygen.
- `man/survey_glm.Rd` — regenerated.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against `svyglm()`
  on linear, post-stratified and raked calibrations, whole sample and a
  domain (Gaussian), a quasibinomial fit, and `get_t_test()` against
  `svyttest()`. Removing the projection turns 10 expectations red.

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
