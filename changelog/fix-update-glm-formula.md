# Changelog: fix/update-glm-formula

**Branch:** `fix/update-glm-formula`
**Status:** Complete
**Date:** 2026-12-13
**Issue:** #396

## Summary

Fixes #396. `update()` on a `survey_glm_fit` with a new formula stopped with
`surveycore_error_unsupported_class` ("Got <formula>"). It wrote the new
formula to position 2 of the stored call, and position 2 is the design. The
refit then got a formula as its design. `update(fit, formula = ...)` failed the
same way, because `formula` partly matches the `formula.` argument.

`update()` now writes the formula by name, as `stats::update.default()` does.
When the model was fit with `response` and `predictors`, `update()` also removes
those two arguments from the call, because `survey_glm()` refuses them next to a
formula. An update without a new formula keeps them. An update that gives a new
formula and `predictors =` stops with `surveycore_error_formula_conflict`.

## Files Modified

- `R/glm-methods.R` — `update.survey_glm_fit()` sets `call$formula` and removes
  `call$response` and `call$predictors`.
- `tests/testthat/test-glm-methods.R` — five blocks: `. ~ . - x`, `formula =`,
  a fit made with `response`/`predictors`, a non-formula update that keeps them,
  and the formula conflict.

## Changes

- Fix `update()` on a `survey_glm_fit` with a new formula. It no longer
  overwrites the design, and it works on a model fit with `response` and
  `predictors`.
