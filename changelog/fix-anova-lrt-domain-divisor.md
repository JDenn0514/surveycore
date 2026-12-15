# Changelog: fix/anova-lrt-domain-divisor

**Branch:** `fix/anova-lrt-domain-divisor`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #462 (decision: option (a), in the second comment on the issue)

## Summary

Before the working (Rao-Scott) LRT, `get_anova(method = "LRT")` divides the
weights by a number. That number is now the mean weight of the domain rows,
on every design class. Before, it was the mean of all positive weights in the
full design. On two-phase designs it was the mean of the weights the fit
used, through a fallback: the domain rows after the rows with an NA in a
model variable were dropped.

- On a domain, `statistic` and `deff` change on Taylor, replicate,
  calibrated and non-probability designs.
- On a two-phase design whose model drops rows for NA values, `statistic`
  and `deff` change, with or without a domain, because those rows now count.
  `survey::svyglm()` counts them too: it rescales the weights before
  `glm()` drops the rows. On the review fixture (30 of 167 phase 2
  responses set to NA) the statistic moved by 0.99623 and now equals
  `survey`.
- Otherwise, results without a domain and on two-phase designs do not
  change.
- The p-value, the coefficients and the standard errors do not change.

## Why the p-value does not move

Dividing the weights by `c` divides the deviance difference (the statistic)
by `c`. It multiplies the naive covariance by `c` and leaves the design-based
covariance as it is, so the eigenvalues (the generalized design effects) are
divided by `c` too. The p-value compares the statistic with a sum of
chi-squares weighted by those eigenvalues, so it does not change. `deff` is
the mean eigenvalue, so it changes.

## Measured ratios

NHANES 2017 (`wtmec2yr > 0`, 8,704 rows), domain `ridageyr >= 40`
(3,676 rows), model `bpxsy1 ~ ridageyr + riagendr`. Measured on `develop`
at `5b68d003`, which has #478 and #482. The ratio is the statistic
ratio; `deff` moves by the same ratio except where the next paragraph says.

| Design | `survey` reference | Before: surveycore / `survey` | After |
|---|---|---|---|
| Taylor | `subset()` of `svydesign()` | 1.12522 | 1 |
| Post-stratified, `@calibration` set | `as_svydesign()`, then `subset()` | 1.12497 | 1 (statistic only) |
| Post-stratified, `@calibration` set | `subset()` of `postStratify()` | 0.47511 | 0.42233 = 3,676 / 8,704 |
| Two-phase `"full"` (synthetic, 167 phase 2 rows, 97 in the domain) | `subset()` of `twophase(method = "full")` | 0.58084 | 0.58084 = 97 / 167 |
| Two-phase `"simple"` (same frame) | `subset()` of `twophase(method = "simple")` | 1 | 1 |

The change moves the statistic and `deff` by the same ratio. The largest
p-value change on any design is 5e-13. On the replicate (JKn from
`as.svrepdesign()`) and non-probability designs, the domain statistic moves
by the same 0.88871 as the Taylor design, and no-domain results are
unchanged.

On the `postStratify()` route, `deff` and the p-value agree with `survey`
to 1e-14 and 4e-13. On the `as_svydesign()` route only the statistic is
equal. `survey_glm()` applies the calibration projection (#453, PR #478),
and `survey` sees no calibration after `as_svydesign()`, so `deff` differs
by 0.02% and 0.13% and the p-value by 8.7e-5. That difference is not the
divisor.

## Files Modified

- `R/glm-anova.R` — new `.lrt_weight_divisor()`, which computes the divisor
  from `.apply_domain()` and `.get_glm_weights()`. It drops the old filter
  on non-positive and non-finite weights and its fallback divisor of 1:
  the design validator and `survey_glm()` refuse those weights, so neither
  could run. For two-phase designs it
  restricts the domain to the phase 2 rows, as an explicit rule. The naive
  covariance V0 stays on the same divisor. Comments that said "full design"
  are updated.
- `R/glm-anova-dispatch.R`, `man/get_anova.Rd` — new section "Weights in the
  working LRT": the rule, and the factor by which `statistic` and `deff`
  differ from `survey` on calibrated and `method = "full"` two-phase designs.
- `tests/testthat/test-glm-anova-numerical.R` — section 5, ten blocks:
  `survey` oracles for a Taylor domain and the whole sample, a calibrated
  domain on both `survey` routes, two-phase `"full"` (domain and no
  domain) and `"simple"` domains, and a two-phase design with NA responses;
  and a check without `survey` that the
  statistic is the deviance drop at weights over the domain-row mean on
  Taylor, SRS, replicate and non-probability designs, with and without a
  domain.

## Changes

- `get_anova(method = "LRT")` divides the weights by the mean weight of the
  domain rows on every design class.

## Release note

- `get_anova(method = "LRT")` on a domain now divides the weights by the mean
  weight of the domain rows before the working LRT, on every design class.
  On Taylor, replicate, calibrated and non-probability designs, `statistic`
  and `deff` change on a domain by (mean weight of all rows) / (mean weight
  of the domain rows), and now match `anova(svyglm())` on `subset()` of a
  plain `survey` design. The p-value, coefficients and standard errors do not
  change. On a two-phase design whose model drops rows for NA values,
  `statistic` and `deff` change with or without a domain, because those rows
  now count in the mean, as in `survey`. Other results without a domain or
  on two-phase designs do not change (#462).

## Verification

- Before the change, the new domain blocks fail (9 failures), and the
  two-phase NA block fails (2 failures). The other no-domain and two-phase
  blocks pass, because those results do not move.
- One opus review pass found the two-phase NA case, which the first draft
  of this entry said did not change. The code was right; this entry and a
  new test were corrected.
- The branch is rebased on `develop` with #478 and #482. The test file
  passes there with the `postStratify()` assertions at 1e-8 and 1e-6.
