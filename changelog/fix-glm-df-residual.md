# Changelog: fix/glm-df-residual

**Branch:** `fix/glm-df-residual`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #455

## Summary

`df.residual()` on a `survey_glm_fit` returned `n - p`, the residual df of
the inner `stats::glm()` fit. `survey::svyglm()` returns the design residual
df, `degf - p + 1`, and surveycore's own `summary()` and `confint()` already
use that value. `df.residual()` now returns it too. Packages that read
`df.residual()` for t intervals (broom, emmeans, lmtest) get the design df
and no longer intervals that are too narrow.

## Decision

The issue and the user's choice: return the design df `degf - p + 1`, as
`svyglm()`, `summary()` and `confint()` do.

One detail follows `summary()` and `confint()` and not `svyglm()`: the value
is clamped at 1. `svyglm()` stores `degf - p + 1` without a floor, so it can
be 0 or negative. surveycore's `summary()` and `confint()` use
`max(1, degf - p + 1)`, and `survey_glm()` warns
`surveycore_warning_insufficient_df` at fit time when the value is 0 or less.
`df.residual()` agrees with the two functions in the same package. The two
packages differ only on a fit that already warned.

The `@df_residual` property keeps the classical `n - p`. The printed summary
uses it for the "Residual deviance ... on n - p degrees of freedom" line,
and its documentation says it is not the design df.

## Changes

- `df.residual()` on a `survey_glm_fit` returns `max(1, degf - p + 1)`.

## Files Modified

- `R/glm-methods.R` — `df.residual.survey_glm_fit()`.
- `R/glm.R` — the `@param df_residual` documentation says what
  `df.residual()` returns.
- `man/survey_glm_fit.Rd` — regenerated.
- `tests/testthat/test-glm-methods.R` — the old block asserted the old
  value; it now asserts the design df, its agreement with `summary()` and
  `confint()`, and the clamp.
- `tests/testthat/test-glm-numerical.R` — `.glm_oracle_check()` asserts
  `df.residual()` against `svyglm()` on every oracle that uses it, and one
  new oracle block covers a Taylor design, a Taylor domain and a BRR design.

## Published numbers

`df.residual()` on every `survey_glm_fit` where `degf` is not `n - 1`, which
is every clustered, stratified or replicate design. On the parity design
`T_sc` (400 rows, 40 PSUs, 4 strata, 4 coefficients) it moves from 396 to
33. No other surveycore output reads `df.residual()`: the coefficients, SEs,
CIs and p-values from `summary()`, `confint()`, `get_diffs()`,
`get_t_test()` and `get_anova()` do not move.

## Release note

- `df.residual()` on a `survey_glm()` fit now returns the design residual
  df, `degf - p + 1` (at least 1), as `survey::svyglm()` and the fit's own
  `summary()` and `confint()` do. Before, it returned `n - p`, so packages
  that read it, such as broom, emmeans and lmtest, built intervals that were
  too narrow (#455).
