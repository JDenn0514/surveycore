# Changelog: fix/glm-pearson-residuals

**Branch:** `fix/glm-pearson-residuals`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #490

## Summary

`residuals(fit, type = "pearson")` on a `survey_glm()` fit returned the
Pearson residual of the inner `glm()` fit, which carries the factor
`sqrt(w / mean(w))`. `residuals.svyglm()` returns a Pearson residual with no
weight. The default `type` was `"response"`; `residuals.svyglm()` defaults to
`"deviance"`. Both now follow `survey`.

## Decision

The issue and the user's choice (recorded on #490, 2026-12-15): match
`survey`.

- `type = "pearson"` returns `(y - mu) / sqrt(V(mu))`. This is
  `survey:::residuals.svyglm()`'s `(y - mu) * sqrt(prior.weights / pweights)
  / sqrt(V(mu))`, where the two weights are the same survey weights over the
  same mean and cancel.
- The default `type` becomes `"deviance"`. This changes `residuals(fit)` for
  every caller who gives no `type`.

One difference from `survey` stays, for the reason #456 gave for the
`summary()` dispersion. With `NA` rows in the model, `svyglm()` takes the
mean of its prior weights before it drops those rows and the mean of its
sampling weights after, so its Pearson residual is ours times the constant
`sqrt(mean after / mean before)`. On a calibrated design it also returns
every design row, with 0 at the dropped rows. surveycore copies neither, so
`residuals()` and the `summary()` dispersion use the same residual. The
oracle tests compute the constant from the design weights and assert it.

## Review pass

One opus review agent compared every type with `residuals(svyglm(...))` on
Taylor (gaussian, binomial, quasibinomial, Gamma, quasipoisson), JK1, BRR,
two-phase (`approx`, `full`) and non-probability designs, with domains, `NA`
rows, a 3-row domain, complete separation and a fit read back from
`saveRDS()`. It found no defect in the change. It reported three older
differences, not fixed here:

- On a domain of a calibrated or `method = "full"` two-phase design,
  `survey` returns every row of the subset for every type (a `NaN` Pearson
  residual outside the domain); surveycore returns the domain rows. Measured
  here: 204 rows against 400, equal to 0 on the 204. The roxygen now says so.
- `survey_glm(na.action = na.exclude)` fails to build when the model has
  `NA` rows (`.glm_score()` gets the padded working residuals).
- `residuals(fit, type = "response")` with a factor response returns `NA`
  with a warning. Before, it was the default.

## Changes

- `residuals()` on a `survey_glm_fit`: `type` is
  `c("deviance", "pearson", "working", "response", "partial")` with
  `match.arg()`, so the default is `"deviance"`; `"pearson"` no longer
  carries the weight.
- New internal helper `.glm_pearson_residuals()`, shared by `residuals()` and
  the `summary()` dispersion helper `.glm_dispersion()`.

## Files Modified

- `R/glm-methods.R` — `.glm_pearson_residuals()`; `residuals.survey_glm_fit()`;
  `.glm_dispersion()` calls the new helper.
- `R/glm.R`, `man/survey_glm.Rd` — a "Residuals" paragraph in the
  `survey_glm()` details: the default type, the Pearson change, the `NA`-row
  constant.
- `tests/testthat/test-glm-methods.R` — the Pearson formula, the default
  type, `NA` padding under an `"exclude"` `na.action`.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against
  `residuals(svyglm(...))` for the deviance, Pearson, working, response and
  partial types and the default, for gaussian, quasibinomial and
  quasipoisson, on a Taylor, a BRR and a post-stratified design, each with
  and without `NA` rows.

## Published numbers

Measured on the fixtures of the new oracle blocks, `survey` 4.5, before and
after, as the range of surveycore / `survey` per row:

| Type | Taylor before | BRR before | Calibrated before | After (all) |
|---|---|---|---|---|
| pearson | 0.6804 to 1.3627 | 0.6776 to 1.4102 | 0.6143 to 1.4690 | 1 to 1 |
| deviance | 1 | 1 | 1 | 1 |
| working | 1 | 1 | 1 | 1 |
| response | 1 | 1 | 1 | 1 |

The default `residuals(fit)` moves from the response residual to the
deviance residual, which equals `residuals(svyglm(...))`. With `NA` rows the
Pearson ratio after the fix is one constant per fit: 1/1.00089 (Taylor),
1/0.99935 (BRR), 1/0.99625 (calibrated) on these fixtures.

## Release note

- `residuals()` on a `survey_glm()` fit now matches `residuals()` on a
  `survey::svyglm()` fit. The default `type` is `"deviance"`, not
  `"response"`, so `residuals(fit)` with no `type` returns other values; use
  `type = "response"` for the old result. The Pearson residual is
  `(y - mu) / sqrt(V(mu))` and no longer carries the factor
  `sqrt(w / mean(w))` (#490).
