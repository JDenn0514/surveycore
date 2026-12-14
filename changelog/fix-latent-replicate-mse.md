# Changelog: fix/latent-replicate-mse

**Branch:** `fix/latent-replicate-mse`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #464

## Summary

Closes #464. On a `survey_replicate` design built with `mse = FALSE`, the
polychoric and polyserial SEs from `get_corr()` used `mse = TRUE`: they
centred the replicate estimates on the full-sample estimate and not on the
replicate mean. `.corr_replicate_variance_latent()` now passes the design's
`mse` to `.svy_rep_var()`, as every other replicate variance in the package
does.

This changes published numbers, on replicate designs with `mse = FALSE`
only. The polychoric and polyserial SE falls a little, and the `var`, `cv`,
`moe`, `deff`, interval, `statistic` and `p_value` columns move with it. The
estimate does not change. Designs with `mse = TRUE` do not change. On the
JK1 fixture in the new test (300 rows, 30 PSUs), the polychoric SE moves
from 0.022404 to 0.022320 (0.4%) and the polyserial SE from 0.032723 to
0.032687 (0.1%). The size depends on how far the replicate mean is from the
full-sample estimate.

## Decision

Match `survey` and the rest of the package: a replicate variance honours the
design's `mse`. `survey` has no polychoric function. The oracle is
`polycor::polychor()` on each replicate's weighted contingency table, which
is the same two-step estimator, combined with the JK1 formula by hand.

The SRS reference variance for `deff` on this path also took `mse = TRUE`.
It now takes the design's `mse` too, so the design variance and its
reference are built the same way.

## Files Modified

- `R/analysis-corr-latent.R` — `.corr_replicate_variance_latent()` reads
  `isTRUE(vars$mse)` and passes it to both `.svy_rep_var()` calls.
- `tests/testthat/test-analysis-corr-latent-variance.R` — a polychoric oracle
  block against `polycor::polychor()` per replicate, for `mse = TRUE` and
  `mse = FALSE`, on the whole sample, a domain and `group =`; and a
  polyserial block that asserts the `mse = FALSE` SE is below the
  `mse = TRUE` one. On the old code the first block fails for every
  `mse = FALSE` case and the second fails.

## Changes

- Honour the design's `mse` in the polychoric and polyserial replicate
  variance (issue #464)

## Release note

On a replicate design built with `mse = FALSE`, `get_corr(method =
"polychoric")` and `method = "polyserial"` now centre the replicate
estimates on their mean, as every other function does. Their SEs were
slightly too large; the estimates do not change (#464).

## Review

One review pass found no defect. It checked the polychoric SE against
`polycor::polychor()` per replicate on JK1, BRR, bootstrap and Fay designs
for both `mse` values, the polyserial SE against hand-centred replicate
fits, `as_survey_nonprob(repweights = , mse = FALSE)`, a design converted
with `from_svydesign()`, JKn with a zero `rscales` entry, a failed replicate,
an empty domain, a single-level group and a three-variable matrix.
