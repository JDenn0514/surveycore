# Changelog: fix/pearson-ci-fisher-z

**Branch:** `fix/pearson-ci-fisher-z`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #450

## Summary

Closes #450. The Pearson confidence interval from `get_corr()` is built on
Fisher's z, but it used the SE of `r` as if it were the SE of `atanh(r)`.
It now uses `se / (1 - r^2)`, the delta-method SE of `atanh(r)`. The
interval now matches the reference built from `survey::svyvar()` and
`svycontrast()` on Fisher's z.

This changes published numbers. Every Pearson `ci_low`, `ci_high` and `moe`
from `get_corr()` widens, on every design class. The old interval was too
narrow by the factor `1 - r^2`: 1% at r = 0.1, 36% at r = 0.6, 50% at
r = 0.71 and 74% at r = 0.86. On the issue's reproduction (r = 0.857) the
interval moves from (0.84991, 0.86462) to (0.82705, 0.88284). `r`, `se`,
`var`, `cv`, `deff`, `statistic` and `p_value` do not change. The
polychoric and polyserial intervals do not change: they already carry the
SE on the z scale.

## Decision

Match the reference, as the issue states. The Fisher-z interval needs the SE
on the z scale. `survey` has no correlation function, so the reference is
`svycontrast()` on Fisher's z written out from the 2 x 2 `svyvar()` result.

## Files Modified

- `R/analysis-corr.R` — the Pearson branch of the interval divides the SE
  by `1 - r^2` before it builds the bounds on Fisher's z. Where `|r| = 1`
  (the diagonal rows of `diagonal = TRUE`) that ratio is `0 / 0`, so the
  bounds are set to `r`, as they were before. A pair within 1e-12 of
  `|r| = 1` with an SE present counts as the same case: a variable and a
  rescaled copy land a few ulps below 1, and the ratio would otherwise widen
  the interval to `(-1, 1)`. A missing SE keeps missing bounds, as before.
  The `@param variance` text states the formula.
- `R/analysis-corr-helpers.R` — the comment that gave the old formula now
  gives the new one.
- `man/get_corr.Rd` — regenerated from the `@param variance` change.
- `tests/testthat/test-analysis-corr.R` — `.corr_oracle()` takes the z-scale
  SE from `svycontrast()` on Fisher's z, so `survey` computes it and not the
  test. Every block that uses it (non-probability domains and groups, the
  #449 calibrated blocks) now asserts the new bounds. The `|r| > 0.9`
  oracle block builds its bounds with the z-scale SE. New blocks: the
  interval and `moe` against `survey` on a Taylor design at r = 0.71, on
  the whole sample, a domain and a group; the diagonal rows keep the
  interval `[1, 1]` and `moe = 0`; a near-collinear pair keeps the interval
  at `r`; and an exact pair with an `NA` SE keeps `NA` bounds.

## Changes

- Build the Pearson Fisher-z interval from the SE of `atanh(r)`, matching
  `survey` (issue #450)
- Keep the interval `[r, r]` where `|r| = 1`

## Release note

`get_corr()` Pearson confidence intervals were too narrow by the factor
`1 - r^2`: 36% too narrow at r = 0.6. The interval is built on Fisher's z,
and it now uses the SE of `atanh(r)`, `se / (1 - r^2)`. Every Pearson
`ci_low`, `ci_high` and `moe` widens; `r`, `se` and the test statistic do not
change (#450).

## Review

One review pass ran on the first commit. It confirmed agreement with
`survey` on Taylor and replicate designs, domains, groups and
`conf_level = 0.9`. It found one defect, now fixed and tested: a variable
and a rescaled copy gave `r = 1 - 1.1e-16` with an SE of about 1e-9, and
`se / (1 - r^2)` widened the interval to `(-1, 1)`. It also found that an
exact pair with an `NA` SE now reported bounds; the bounds are `NA` again.
