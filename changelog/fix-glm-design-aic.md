# Changelog: fix/glm-design-aic

**Branch:** `fix/glm-design-aic`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #457

## Summary

`AIC()` and `BIC()` on a `survey_glm_fit` returned the AIC and BIC of the
inner `stats::glm()` fit. Those count `p` parameters and use a likelihood
that is not the likelihood of the survey fit; for a quasi family `AIC()`
returned `NA`. `AIC()` now returns the design-based AIC of Lumley and Scott
(2015), as `survey:::AIC.svyglm()` does. `BIC()` now raises an error.

## Decision

The issue and the user's choice: `AIC()` returns the design-based AIC,
matching `AIC.svyglm()` (`eff.p`, `deltabar`); `BIC()` refuses with a typed
error that explains the design-based BIC needs a maximal model.

- The result is a named vector `c(eff.p, AIC, deltabar)`, or a matrix with
  one row per model when several are passed, as `AIC.svyglm()` returns.
- `k` and `null_has_intercept` work as in `AIC.svyglm()`, with the two
  exceptions listed below.
- A gaussian identity fit uses `survey:::extractAIC_svylm()`: -2 log L at
  the weighted ML variance, plus `k` times the design effects of the
  coefficients and of the variance.
- Every other family uses `survey:::extractAIC.svyglm()`: the deviance plus
  `k` times the sum of the eigenvalues of `solve(V0) %*% V` over the
  coefficients that the null model leaves out. `V0` is the
  `cov.unscaled` of the inner fit (on the weights divided by their mean,
  #456) and `V` is `vcov()`. These are the design effects of
  `survey::regTermTest(method = "LRT")`; no refit is needed.
- `summary()` prints this AIC. It is `NA` when `AIC()` refuses the model.
- `BIC()` raises `surveycore_error_glm_bic_needs_maximal`. Its message
  names `AIC()` and `survey::svyglm()` with `BIC(fit, maximal = )`.

Five differences from `AIC.svyglm()`, all on input where `survey` gives an
error or a wrong value:

- A model with no intercept and `null_has_intercept = TRUE` raises
  `surveycore_error_glm_aic_no_intercept` for every family. `survey` raises
  an error for non-gaussian families. For a gaussian fit it drops the first
  coefficient as if it were the intercept.
- An intercept-only gaussian fit returns the variance term alone
  (`eff.p = deltabar`). `survey` fails with `'a' is 0-diml`.
- A model in `...` that is not a `survey_glm_fit` raises
  `surveycore_error_glm_aic_not_glm_fit`.
- On a gaussian identity fit, `k` is used. `survey:::extractAIC.svyglm()`
  does not pass `k` to `extractAIC_svylm()`, so `survey` always uses
  `k = 2` there.
- On an intercept-only fit of another family with
  `null_has_intercept = FALSE`, `eff.p` counts the design effect of the
  intercept. `survey` sets `eff.p` to 0 whenever the model has no terms.

## Review pass

One opus review agent compared `AIC()` with `AIC.svyglm()` for seven
families (with an interaction and an offset), with both
`null_has_intercept` values, on Taylor, replicate (`mse = TRUE`),
calibrated (linear and raking) and non-probability designs, whole sample
and a domain, with `NA` rows, an empty factor level and weights times 1000.
All matched to 1e-13. It found no defects. It found the last two
differences above, which are now listed. A one-row gaussian domain gives
`NaN`, or an error from `solve()` with `null_has_intercept = FALSE`; the AIC
has no meaning there.

## Changes

- `AIC()` on a `survey_glm_fit` returns the design-based AIC.
- `BIC()` on a `survey_glm_fit` raises an error.
- `summary()` shows the design-based AIC.
- New error classes `surveycore_error_glm_aic_no_intercept`,
  `surveycore_error_glm_aic_not_glm_fit` and
  `surveycore_error_glm_bic_needs_maximal`.
- Coverage for #456: the `get_anova()` LRT fallback when the refit fails,
  and the `NA` dispersion of a one-row domain.

## Files Modified

- `R/glm-methods.R` — `AIC.survey_glm_fit()`, new helper
  `.glm_design_aic()`, `BIC.survey_glm_fit()`, the AIC in `summary()`.
- `R/glm.R`, `man/survey_glm.Rd` — a "Model comparison" paragraph and the
  Lumley and Scott (2015) reference.
- `plans/error-messages.md` — rows GW-2 to GW-4.
- `tests/testthat/test-glm-methods.R` — the two formulas, `k`,
  `null_has_intercept`, several models, intercept-only fits, the three
  errors, `summary()`; the summary print snapshot.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against
  `AIC.svyglm()`: a Taylor design (whole sample and a domain, gaussian and
  quasibinomial, two models at once), a calibrated design and a BRR design.
- `tests/testthat/test-glm-anova.R` — the LRT fallback.

## Published numbers

`AIC()` changes shape: it returns three numbers in place of one. On the
parity design `T_sc` (`y ~ g1 + y2`):

- gaussian: 2986.923 → `AIC` 2975.079, `eff.p` 4.248, `deltabar` 1.062.
- binomial: 521.915 → `AIC` 501.252, `eff.p` 3.004, `deltabar` 1.001.
- quasibinomial: `NA` → the same values as binomial.

`summary()` shows the new `AIC` value (the snapshot moves from 1492 to
1486). `BIC()` returned a number and now raises an error. The values equal
`AIC.svyglm()` to about 1e-15 on Taylor, calibrated, replicate and
non-probability designs without replicate weights. On two-phase designs and
non-probability designs with replicate weights they differ by up to 4%,
because `vcov()` differs there.

## Release note

- `AIC()` on a `survey_glm()` fit now returns the design-based AIC of
  Lumley and Scott (2015), as `survey::svyglm()` does: `eff.p`, `AIC` and
  `deltabar`. Before, it returned the AIC of the inner `glm()` fit, or `NA`
  for a quasi family. `BIC()` now raises an error, because the design-based
  BIC needs a maximal model (#457).
