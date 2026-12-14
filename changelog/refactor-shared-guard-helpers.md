# Changelog: refactor/shared-guard-helpers

**Branch:** `refactor/shared-guard-helpers`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Issue #246. Three families of guard that were copied in place across `R/`
now go through shared helpers in `R/utils.R`. **No behaviour changes:** no
snapshot changes, and the suite's warning count is unchanged.

Family 1, the nonprob replicate-weights test. `.nonprob_has_repweights()`
replaces 12 inline copies of `!is.null(design@variables$repweights)` inside
a `survey_nonprob` branch: six of the seven estimator dispatchers in the
issue, the `as_svydesign()` branch, `.cell_context()`, the polychoric refusal in
`R/analysis-corr-latent.R`, and three sites in `print()` and `summary()`
for `survey_nonprob`. The seventh dispatcher, `.freq_cell()`, lost its copy
in #430: it now routes on `ctx$replicate`, which `.cell_context()` computes
with the helper.

The fallback warning text was already shared by
`.warn_nonprob_srs_fallback()` (#388). The `as_svydesign()` conversion
warning had its own copy of the same first bullet. Decision: share the
first bullet only. `.nonprob_srs_bullet()` returns it, and both warnings use
it. The other bullets of the conversion warning are worded for the
conversion case and stay at that site, as does its class,
`surveycore_warning_nonprob_srs_conversion`.

Family 2, `surveycore_error_not_survey_object`. `.check_survey_object()`
raises it, with `call = rlang::caller_env()` so the error still names the
exported function. Four sites: `as_svydesign()`, `as_tbl_svy()`,
`survey_data()` and `survey_weighting_history()`. The CN-1 row is in
`plans/error-messages.md`, as the issue asked to confirm.

Family 3, `surveycore_error_non_numeric_variable`.
`.check_numeric_variable()` raises it for five sites: `get_means()`,
`get_quantiles()`, `get_ratios()` (numerator and denominator) and
`get_variance()`. Three sites keep their own guard, because a shared helper
would change what they print:

- `get_diffs()` and `get_t_test()` print one bullet with different wording,
  and their snapshots pin it.
- `get_totals()` also accepts a factor or a character column (#199 shipped
  first), and its message names all three types.

So the class is raised from four places, not one. Folding the last three
into the helper changes their messages; that is a separate decision.

## Files Modified

- `R/utils.R`: `.nonprob_has_repweights()`, `.nonprob_srs_bullet()`,
  `.check_survey_object()`, `.check_numeric_variable()`;
  `.warn_nonprob_srs_fallback()`, `survey_data()` and
  `survey_weighting_history()` call them
- `R/methods-conversion.R`: `as_svydesign()` and `as_tbl_svy()`
- `R/analysis-corr-helpers.R`, `R/analysis-covariance-helpers.R`,
  `R/analysis-means-helpers.R`,
  `R/analysis-totals-helpers.R`, `R/analysis-variance-helpers.R`,
  `R/glm.R`, `R/analysis-helpers.R`, `R/analysis-corr-latent.R`,
  `R/methods-print.R`: family 1 predicate
- `R/analysis-means.R`, `R/analysis-quantiles.R`, `R/analysis-ratios.R`,
  `R/analysis-variance.R`: family 3 guard
- `plans/error-messages.md`: the CN-1 row names `.check_survey_object()`

## Changes

- refactor: extract the nonprob replicate-weights test, the shared SRS
  bullet, the survey-object guard and the numeric-variable guard into
  `R/utils.R`
