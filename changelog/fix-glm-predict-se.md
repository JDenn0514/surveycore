# Changelog: fix/glm-predict-se

**Branch:** `fix/glm-predict-se`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #454

## Summary

`predict(fit, se_fit = TRUE)` on a `survey_glm_fit` returned the
model-based standard error of the inner `stats::glm()` fit. It now returns
the design-based standard error from `vcov(fit)`, as
`survey::predict.svyglm()` does. The fitted values do not change.

## Decision

The issue and the user's choice: return the design-based SE,
`sqrt(diag(X %*% vcov(fit) %*% t(X)))`, on the link and the response scale.

- Link scale: `sqrt(diag(X V X'))`.
- Response scale: the link SE times `|d mu / d eta|` at the prediction (the
  delta method), as `predict.svyglm()` and `predict.glm()` both do.
- `type = "terms"`: each term's SE is `sqrt(diag(Xc V Xc'))` over that term's
  columns, where `Xc` is the model matrix centred at the column means of the
  fit's model matrix. This is how `stats::predict.lm()` and
  `survey:::predterms()` centre it. The issue names only the link and the
  response scale; leaving `terms` on the model-based SE would keep the same
  defect on the third type.
- `X` is built as `stats::predict.lm()` builds it (the same `xlev`,
  contrasts and `na_action`), so `se_fit` has the length, names and `NA`
  positions of `fit`.
- `residual_scale` is unchanged. It is the inner glm's `sqrt(dispersion)`;
  removing it would change the shape of the result.

Two differences from `predict.svyglm()` stay, and neither is in the SE
formula:

- With no `new_data`, surveycore predicts for the rows used in the fit.
  `predict.svyglm()` predicts for `model.frame()` of the whole design.
- On a replicate design `predict.svyrepglm()` returns a bare vector with a
  `var` attribute and no `svystat` class, so `survey::SE()` on it does not
  return the SE. The oracle tests compare against `sqrt(attr(, "var"))`.

## Review pass

One opus review agent compared the SE with `predict.svyglm()` on 27 design
keys, whole sample and a domain, for three families (456 cells, all below
1e-10 relative), and `type = "terms"` with `survey:::predterms()` on seven
formulas. It found two defects, both fixed here with a test each:

- With `new_data` and `na_action = na.exclude`, `se_fit` was padded with
  `NA` while `fit` was not, so the two were misaligned, and `type = "terms"`
  raised an error. `stats::predict.lm()` pads only when `newdata` is
  missing; the SE now follows it.
- A partial `type` such as `"resp"` gave a response-scale fit with a
  link-scale SE. `predict()` now completes `type` with `match.arg()`, as
  `predict.glm()` does.

## Changes

- `predict()` on a `survey_glm_fit` with `se_fit = TRUE` returns the
  design-based SE on the link, response and terms scales.

## Files Modified

- `R/glm-methods.R` — new helper `.glm_predict_se()`;
  `predict.survey_glm_fit()` replaces `se_fit` with its result.
- `tests/testthat/test-glm-methods.R` — the SE formula on each scale, the
  rows used with no `new_data`, `NA` rows under `na.pass` and `na.omit`, and
  the `terms` centring.
- `tests/testthat/test-glm-numerical.R` — oracle blocks against
  `predict.svyglm()`: a Taylor design (whole sample and a domain, Gaussian),
  quasibinomial, a BRR design, and `type = "terms"`.

## Published numbers

`se_fit` from `predict(se_fit = TRUE)` moves on every design and subset, on
every scale. The parity inventory measured a median change of 11% and up to
420%. On the parity design `T_sc`, the link SE of the first row moves from
0.904 to 0.925, equal to `predict.svyglm()`. The fitted values and every
other output do not move.

On a calibrated design the new SE still differs from `predict.svyglm()`,
because `vcov(fit)` there skips the calibration projection (#453).

## Release note

- `predict()` on a `survey_glm()` fit with `se_fit = TRUE` now returns the
  design-based standard error, from the fit's design-based covariance
  matrix, on the link, response and terms scales, as
  `survey::predict.svyglm()` does. Before, it returned the model-based
  standard error of the inner `glm()` fit, which was off by a median of 11%
  (#454).
