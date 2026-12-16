# Changelog: fix/error-calls-analysis

**Branch:** `fix/error-calls-analysis`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** Part of #501

## Summary

Errors from the analysis functions' class check, the result methods
(`coef()`, `vcov()`, `SE()`, `confint()`), the `survey_glm()` fit methods
and `get_anova()` now name the function the user called. Before, they
named an internal helper, for example ``Error in `.glm_check_fit_()` ``.

Each helper gains `call = rlang::caller_env()` and passes it to
`cli::cli_abort()`. The `get_anova()` helpers already took `call`, the
user's `get_anova()` call; their remaining aborts now pass it too.
`confint()` and `SE()` run the result check themselves before they call
`coef()` and `vcov()`, so their errors name `confint()` and `SE()`. The
message text and the condition class do not change.

## Release note

Errors from the analysis functions, from `coef()`, `vcov()`, `SE()` and
`confint()` on a result, from the `survey_glm()` fit methods and from
`get_anova()` name that function as the call, not an internal helper (part
of #501).

## Changes

- `fix(analysis)`: `.check_unsupported_class()`, `.build_meta()`,
  `.extract_clean_estimates()` and `.check_result_preconditions()` take
  `call`. `confint.survey_result()` and `SE.survey_result()` call
  `.check_result_preconditions()` first.
- `fix(analysis)`: `.glm_check_fit_()` takes `call`; `.glm_design_aic()`
  passes its `call` to it, so the error names `AIC()`.
- `fix(analysis)`: every abort in `.anova_compare()`, `.anova_sequential()`,
  `.reg_term_test()`, `.anova_dispatch_list()` and `.anova_dispatch_design()`
  passes `call`.

## Files Modified

- `R/analysis-diffs-helpers.R`
- `R/analysis-helpers.R`
- `R/analysis-methods-coef-vcov.R`
- `R/glm-anova-dispatch.R`
- `R/glm-anova.R`
- `R/glm-methods.R`
- 15 files in `tests/testthat/_snaps/`
- `changelog/fix-error-calls-analysis.md`

## Snapshots changed

43 snapshots, the call line only. 40 now name the exported function. Three
call an internal helper directly and now show `Error:` with no call:
`.build_meta()` and `.check_unsupported_class()` in `analysis-helpers.md`,
and `.extract_clean_estimates()` in `analysis-diffs-helpers.md`.
