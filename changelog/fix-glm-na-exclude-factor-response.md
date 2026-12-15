# Changelog: fix/glm-na-exclude-factor-response

**Branch:** `fix/glm-na-exclude-factor-response`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #536, #537

## Summary

Two `survey_glm()` defects that the review pass of #490 (PR #531) found.

#536: `survey_glm(..., na.action = na.exclude)` stopped with an S7
validation error when a model variable had an `NA`. With `na.exclude`,
`stats::fitted()` and `stats::residuals()` on the inner `glm` pad the dropped
rows back in as `NA`. `.glm_score()`, the perfect-separation check and the
`survey_glm_fit()` call read those padded vectors. They now read
`fit$fitted.values` and `fit$residuals`, which hold the rows the fit used.
The fit now equals the `na.omit` fit, as `survey::svyglm()` does.

After the fit, `fitted()` and `residuals()` of every type pad the dropped rows
with `NA`, as `stats` and `svyglm()` do. `predict()` with no new data pads
them too, as `stats::predict.glm()` does. `predict.survey_glm_fit()` passed
`newdata = NULL` to `predict.glm()`, and `predict.lm()` pads only when
`newdata` is missing. The new helper `.glm_predict_glm()` leaves it missing.

#537: `residuals(fit, type = "response")` on a fit with a factor response
returned all `NA` with the warning "'-' not meaningful for factors". It
computed `model.response() - fitted`, and `model.response()` returns the
factor. The response type now goes to `stats::residuals.glm()`, which
computes `fit$y - mu` on the 0/1 coding, as `residuals.svyglm()` does.

## What `svyglm()` returns (survey 4.5)

- `na.exclude`: it fits on Taylor, BRR and calibrated designs. Its
  coefficients and SEs equal the `na.omit` fit. It pads `fitted()` and
  `residuals()`. surveycore matches all of these.
- Not matched, by choice: `predict.svyglm()` with no new data returns the
  kept rows only. surveycore follows `stats::predict.glm()` and pads.
- Not matched, a survey defect: on a calibrated design
  `residuals.svyglm(type = "pearson")` pads twice (202 values for 200 rows),
  and `summary()` of that fit stops with "incorrect length for 'group'".
  surveycore returns one value per row.
- Factor response: `svyglm()` returns `y - mu` on the 0/1 coding.
  surveycore matches it.

## Files Modified

- `R/glm.R` — `.glm_score()`, the separation check and the
  `survey_glm_fit()` call read the unpadded vectors; the `na.action` roxygen
  describes `na.exclude`.
- `R/glm-methods.R` — new `.glm_predict_glm()`; `predict()`, `fitted()`
  and `residuals()` pad for `na.exclude`; the response type delegates to
  `residuals.glm()`.
- `man/survey_glm.Rd` — regenerated.
- `tests/testthat/test-glm-numerical.R` — the three #490 residual oracles
  share a new `.resid_pair()` builder; new oracle blocks for `na.exclude` and
  for a factor response on Taylor, BRR and calibrated designs.
- `tests/testthat/test-glm-methods.R` — the block that set `na.action` by
  hand is replaced by a real `na.exclude` fit; new blocks for a binomial
  factor response and for `fitted()` with no `fit_`.
- `tests/testthat/test-glm.R` — `na.exclude` equals `na.omit` on a two-phase
  and an SRS nonprob design.

## Release note

- `survey_glm()` with `na.action = na.exclude` now fits when the model has
  rows with `NA`, and gives the same estimates as `na.omit`. `fitted()`,
  `residuals()` and `predict()` with no new data then return `NA` at the
  dropped rows, as for a `stats::glm()` fit (#536).
- `residuals(fit, type = "response")` on a `survey_glm()` fit with a factor
  response now returns the response coded 0/1 minus the fitted mean, as
  `survey::svyglm()` does. It returned `NA` with a warning (#537).
- `residuals(fit, type = "response")` now returns a named vector, as the
  other residual types do.
