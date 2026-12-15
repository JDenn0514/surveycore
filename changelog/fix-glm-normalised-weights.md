# Changelog: fix/glm-normalised-weights

**Branch:** `fix/glm-normalised-weights`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #456

## Summary

`survey_glm()` passed the raw survey weights to `stats::glm()`.
`survey::svyglm()` passes the weights divided by their mean. The
coefficients and the design-based variance do not depend on that scale, but
the deviance, the null deviance, the dispersion and `logLik()` do, and so
does the IRLS stop rule. `survey_glm()` now divides the weights by their
mean, and these outputs match `svyglm()`.

## Decision

The issue and the user's choice: pass `weights / mean(weights)` to
`stats::glm()`, as `svyglm()` does, and check the deviance, the dispersion,
`logLik()` and binomial convergence with large weights against `svyglm()`.
Leave the weights of the `get_anova()` likelihood-ratio test on a domain as
they are (#462 waits for the user's decision).

- The divisor is the mean weight over the domain rows, rows with `NA`
  included, because `svyglm()` rescales before it drops `NA` rows. On a
  calibrated Taylor design it is the domain weight total divided by the row
  count of the full design, because a `subset()` of a calibrated `survey`
  design keeps the rows outside the domain at weight 0. On a two-phase
  design with `method = "full"` it is the domain weight total divided by the
  phase-2 row count, for the same reason.
- The replicate refits pass `wr / sum(wr)`, `start = coef(fit)` and the
  fit's `control`, as `survey:::svyglm.svyrep.design()` does.
- The dispersion in `summary()` is the one `summary.svyglm()` gives:
  - Taylor, two-phase and non-probability designs with no replicate
    weights: `svyvar()` of the Pearson residuals `(y - mu) / sqrt(V(mu))`,
    that is `n / (n - 1) * sum(w (r - rbar)^2) / sum(w)`.
  - Replicate designs, and non-probability designs with replicate weights:
    `sum(w r^2) / sum(w)`, as `summary.svrepglm()` gives.
- `logLik()` returns `-deviance / 2` and warns with
  `surveycore_warning_glm_loglik_not_ml`, as `logLik.svyglm()` does. Before,
  it returned the log-likelihood of the inner `glm()` fit, which is not a
  likelihood of the survey fit. `logLik.svrepglm()` raises an error; the
  warning is used on every design.
- The `get_anova()` LRT statistic does not move. Its fallback deviances and
  its `cov.unscaled` are put back on the scale they used before.

Two differences from `svyglm()` stay:

- `residuals(fit, type = "pearson")` is the residual of the inner `glm()`
  fit, on the normalised weights. `residuals.svyglm()` gives a residual that
  does not use the weights.
- With `NA` rows in the domain, `svyglm()` divides its dispersion by a ratio
  of two means. That ratio comes from the rows it drops, so it is not
  copied.

## Review pass

One opus review agent compared the deviance, the null deviance, the
dispersion, the coefficients and the SEs with `svyglm()` on Taylor,
calibrated, two-phase, replicate and non-probability designs, whole sample
and a domain, with `NA` rows, zero weights and weights times 50. It found
one defect, fixed here with a test:

- On a domain of a two-phase design with `method = "full"`, the deviance was
  off by the domain share of the phase-2 rows (97 / 166 in its example).
  `as_svydesign()` makes such a design a `twophase2` object, and its
  `subset()` keeps the phase-2 rows outside the domain at weight 0, as a
  calibrated design does. The divisor is now the domain weight total over
  the phase-2 row count.

It also measured that on quasibinomial fits the `get_anova()` `deff` and
p-value move by up to 7e-5 relative, through the vcov change. The new
p-value on a Taylor fit equals `survey::regTermTest()`.

## Changes

- `survey_glm()` fits `stats::glm()` on the weights divided by their mean.
- `summary()` on a `survey_glm_fit` reports the dispersion of
  `summary.svyglm()`.
- `logLik()` on a `survey_glm_fit` returns `-deviance / 2` with a warning.
- New warning class `surveycore_warning_glm_loglik_not_ml`.

## Files Modified

- `R/glm.R` — new helper `.glm_weight_scale()`; the `glm()` weights and the
  replicate refits; docs for `weights`, `deviance`, `null_deviance` and a
  new "Weights" paragraph in `survey_glm()`.
- `R/glm-methods.R` — new helper `.glm_dispersion()`, used by `summary()`;
  `logLik()` warns and returns `-deviance / 2`.
- `R/glm-anova.R` — the fallback deviances and `cov.unscaled` use the
  scale of the fit, so `get_anova()` numbers do not move.
- `plans/error-messages.md` — row GW-1.
- `man/survey_glm.Rd`, `man/survey_glm_fit.Rd`.
- `tests/testthat/test-glm-methods.R` — `logLik()`, the weight divisor and
  the dispersion formula; the `summary()` print snapshot.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against `svyglm()`:
  deviance, null deviance, dispersion and `logLik()` on a Taylor design
  (whole sample, quasibinomial, a domain), a BRR design and a domain of a
  `method = "full"` two-phase design; convergence of a
  quasibinomial fit with weights times 10.

## Published numbers

Measured on the designs of the survey parity inventory (#468) (gaussian `y1 ~ g1 + y2` and
quasibinomial `y3 ~ g1 + y2`, whole sample and a domain):

- `deviance()` and the null deviance are divided by the mean weight. On
  `T_sc` the gaussian deviance moves from 526376.6 to 38950.4, equal to
  `svyglm()`.
- The `summary()` dispersion moves from the weighted Pearson sum to the
  `svyglm()` value: on `T_sc` gaussian from 1329.2 to 97.62, quasibinomial
  from 13.65 to 1.003.
- `logLik()` moves from the inner `glm()` log-likelihood to
  `-deviance / 2`, and now warns.
- The `summary()` AIC moves, because the inner fit is on the new weights.
  #457 replaces it with the design-based AIC.
- Coefficients move by less than 1e-8 relative and SEs by less than 5e-6
  relative on quasibinomial fits, because the IRLS stop rule now sees the
  normalised deviance. They now match `svyglm()` to 1e-10 and 1e-8. Gaussian
  fits do not move.
- A binomial or quasibinomial fit with large weights that diverged before
  (coefficients near 5e15, `converged = FALSE`) now converges to the
  `svyglm()` result.
- The `get_anova()` LRT statistic does not move. On quasibinomial fits its
  `deff` and p-value move by up to 7e-5 relative, to the
  `survey::regTermTest()` values.

## Release note

- `survey_glm()` now fits `glm()` on the weights divided by their mean, as
  `survey::svyglm()` does. The deviance, the null deviance and the
  `summary()` dispersion now match `svyglm()`, and binomial fits with large
  weights converge. `logLik()` returns `-deviance / 2` with a warning,
  because the fit is not maximum likelihood. Coefficients and standard
  errors do not change beyond the IRLS tolerance (#456).
