# Changelog: fix/diffs-me-modeldata

**Branch:** `fix/diffs-me-modeldata`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #452. The first `get_diffs()` call in a session that took the
marginaleffects path (covariates, a group, or a non-Gaussian family on the
AME scale) raised marginaleffects' warning "The training data could not be
extracted reliably from the model object". marginaleffects calls
`insight::get_data()`, which cannot find the data of a `survey_glm_fit`, and
falls back to the model frame.

`.extract_me_estimates()` now attaches the training data with
`marginaleffects::set_modeldata()` before it calls `avg_slopes()` and
`avg_predictions()`. The data is the design rows the fit used
(`.glm_used_rows()`, from #459), in fit order, so it lines up row for row
with `fit@weights`. It holds the raw columns the formula names
(`all.vars()`), so a covariate written as `log(x)` keeps its `x` column.

## Output that moves

- The warning no longer appears on a `get_diffs()` call.
- Estimates, SEs, CIs and p-values do not move: on a domain with `NA`
  outcome and covariate rows, the attached data gives the same AMEs and SEs
  as the model frame (test block "get_diffs() model data gives the
  model-frame estimates").

## Release note

- `get_diffs()` with covariates, a group or a non-Gaussian family no longer
  shows marginaleffects' "training data could not be extracted reliably"
  warning. It attaches the rows the model used (#452).

## Files Modified

- `R/analysis-diffs-helpers.R`: `.extract_me_estimates()` attaches the
  model data
- `tests/testthat/test-analysis-diffs.R`: the block that asserted the
  warning now asserts no warning with the warning re-armed; a new block
  checks the estimates against the model-frame route
- `tests/testthat/setup-marginaleffects.R`: comment. The file stays:
  `test-glm-marginaleffects.R` calls `avg_slopes()` on a fit directly, and
  without the setup it raises the warning once (measured).

## Not changed

A user who calls `marginaleffects::avg_slopes()` on a `survey_glm()` fit
directly still sees the warning. The fix is inside `get_diffs()` only.

## Verification

- Break-it: without the `set_modeldata()` call, the no-warning block fails.
- The model-frame block passes with and without the call: the attached data
  and the model frame give the same AMEs (1e-10) and SEs (1e-8).
