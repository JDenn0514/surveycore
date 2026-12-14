# Changelog: fix/polychoric-taylor-weight-scale

**Branch:** `fix/polychoric-taylor-weight-scale`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #463

## Summary

Closes #463. On a `survey_taylor` design, the polychoric and polyserial SEs
from `get_corr()` scaled with the weights: weights times 1000 gave an SE
1000 times larger. The SE is now invariant to a constant rescale of the
weights, and it agrees with JKn replicate weights built from the same PSUs
to 0.5%.

The cause: `.corr_taylor_variance_latent()` multiplied the numerical
influence by `w` before the variance step. The influence is a relative
perturbation, `(zeta(w_i (1 + eps)) - zeta) / eps`, which equals
`w_i * d zeta / d w_i`. It already carries the weight, so the second factor
counted it twice.

This changes published numbers. Every polychoric and polyserial SE on a
Taylor design moves, and the `var`, `cv`, `moe`, `deff`, confidence interval,
`statistic` and `p_value` columns move with it. The estimate does not
change. The old SE was wrong by roughly the size of a typical weight: on
`make_survey_data(n = 400, n_psu = 40, n_strata = 4, seed = 1)` (mean weight
11), the polychoric SE falls from 0.7848 to 0.0636 and the polyserial SE
from 0.6726 to 0.0534. `deff` falls from 152 to 0.89. Replicate designs do
not change.

## Decision

The issue's choice: weight-scale invariance. `survey` has no polychoric
function, so there is no oracle. The checks are:

- Invariance. Weights times a constant describe the same design, so every
  output must stay the same.
- A closed-form check of the variance step. The same perturbation applied
  to Pearson's `atanh(r)` must give `se / (1 - r^2)`, the delta-method SE
  that `get_corr()` computes in closed form. It does, to 1e-5.
- A cross-check by another route. JKn replicates from `as.svrepdesign()` on
  the same PSUs and strata agree to 0.5%.

The SRS reference variance for `deff` used the same influence with "unit
weights". With the fix, that reference would equal the design variance, so
`deff` would always be 1. It now takes the weight out of the influence and
puts the mean domain weight in, `IF_i * mean(w) / w_i`, on the same
clusters. It keeps the old convention, equals the design variance when the
weights are equal, and is invariant to a weight rescale.

## Files Modified

- `R/analysis-corr-latent.R` — `.corr_taylor_variance_latent()` runs the
  influence through `.svy_recvar()` without multiplying by `w`, and builds
  the SRS reference from `IF_i * mean(w) / w_i`. The header comment says
  why.
- `tests/testthat/test-analysis-corr-latent-variance.R` — the block that
  asserted `var_z` equal to the variance of `w * IF` (the defect) now
  asserts the variance of `IF`, and pins `var_z_srs`. New blocks: the
  Pearson closed-form check; invariance of `r`, `se`, both bounds and `deff`
  under weights times 1000 for polychoric and polyserial, on the whole
  sample, a domain and `group =`; and agreement with JKn replicates within
  2%.

## Changes

- Stop multiplying the polychoric and polyserial Taylor influence by the
  weights a second time (issue #463)
- Build the `deff` reference variance from the influence with the mean
  weight in place of each weight

## Release note

On a Taylor design, `get_corr(method = "polychoric")` and
`method = "polyserial"` counted the weights twice in the standard error, so
the SE scaled with the weights. An SE on weights with a mean of 11 was about
12 times too large. The SE, interval, test statistic and design effect now
do not depend on the scale of the weights; the estimates do not change
(#463).

## Not changed

The analytic influence function (#182) is a separate change. The numerical
influence and its per-row refits are unchanged.

The latent `deff` keeps the clusters in its reference variance, so it shows
the effect of unequal weights only: on equal weights it is 1 whatever the
clustering. The replicate route does the same. The Pearson `deff` from the
same function uses `(1 - r^2) / sqrt(n - 3)` and counts clustering. Making
the two agree is a separate decision.

## Review

One review pass found no defect. It checked the theory, the Pearson
closed form on a domain (exact), JKn replicates on the same PSUs (ratio
0.994 to 0.997 on the whole sample, 0.96 to 0.97 on a 107-row domain), a
weight rescale by 1e-3 and 1e6 on a domain, zero and `NA` weights (refused
before this code), an empty domain, lonely PSUs under four options, and
designs without strata.
