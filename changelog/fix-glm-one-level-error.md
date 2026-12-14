# Changelog: fix/glm-one-level-error

**Branch:** `fix/glm-one-level-error`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #461

## Summary

`survey_glm()`, `get_diffs()`, `get_t_test()` and `get_anova()` let the base
R error "contrasts can be applied only to factors with 2 or more levels"
escape, with no `surveycore_error_*` class. It happened on a single-level
group and on a one-row domain. Each now refuses with a typed error.

- `survey_glm()` checks every factor and character predictor in the model
  frame before it calls `stats::glm()`. A predictor with fewer than 2 levels
  in the rows used in the fit (after the domain and `na.action`) raises the
  new `surveycore_error_predictor_one_level`. `get_diffs()` and `get_anova()`
  reach this check through `survey_glm()`; `get_anova()` names itself in the
  error header (#412).
- `get_t_test()` refuses a `by` with fewer than 2 active levels in the
  domain, or in a group stratum, with `surveycore_error_by_one_level`, the
  class `get_pairwise()` already raises for the same condition. The message
  names the `by` argument, so it is the better fit there.

## Decision

The issue asks for a typed error, not a result: `survey` refuses these cells
too. `surveycore_error_by_one_level` names the `by` argument, so it fits
`get_t_test()` and not `survey_glm()`, which has no `by` argument. The GLM
check gets its own class.

The check mirrors `stats::model.matrix()`: it skips the response, a column
that already carries a `contrasts` attribute, and a logical column. A
one-value logical is not affected, because `contrasts()` gives a logical the
levels `FALSE` and `TRUE`; it reaches the existing
`surveycore_error_singular_model_matrix`.

## Files Modified

- `R/glm.R` — new helper `.glm_check_predictor_levels()`, called by
  `survey_glm()` before the fit.
- `R/analysis-t-test.R` — `get_t_test()` checks the active `by` levels
  before the fit.
- `plans/error-messages.md` — rows 87a and T-4.
- `tests/testthat/test-glm.R`, `test-analysis-t-test.R`,
  `test-analysis-diffs.R`, `test-glm-anova-dispatch.R` — new blocks for each
  route, with snapshots for the two user-facing messages.

## Changes

- Refuse a one-level factor predictor in `survey_glm()` with a typed error.
- Refuse a one-level `by` in `get_t_test()` with
  `surveycore_error_by_one_level`.

## Published numbers

None move. Each changed call raised an error before and raises an error now;
only the class and message change.

## Release note

- `survey_glm()`, `get_diffs()` and `get_anova()` refuse a factor predictor
  with one level in the rows used in the fit with
  `surveycore_error_predictor_one_level`, and `get_t_test()` refuses a `by`
  with one active level (for example a one-row domain) with
  `surveycore_error_by_one_level`. Before, these calls raised the untyped
  base R error "contrasts can be applied only to factors with 2 or more
  levels" (#461).
