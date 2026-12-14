# Changelog: fix/one-row-domain-se

**Branch:** `fix/one-row-domain-se`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Closes #265. On a `survey_nonprob` design with no replicate weights,
`get_means()` now returns a standard error of `0` for a domain or group that
holds one row. It returned `NA`. `survey::svymean()` returns `0` for the same
domain, and surveycore now agrees with it.

This changes a published number. A one-row cell now shows `se = 0`,
`var = 0`, `cv = 0`, `moe = 0`, and a confidence interval whose two bounds
both equal the mean. The design effect stays `NA`, as `survey` reports it.
`get_quantiles()` reads the same cell for its Woodruff interval, so a one-row
nonprob domain there now gives `se = 0` and an interval that collapses to the
estimate, in place of `NA`. That is the result the Taylor route already gave.

## Decision

Issue #265 offered three options: keep `NA`, return `0`, or keep `NA` and
warn. The user chose to match `survey` and return the computed value, `0`.

The value is computable since #263, which took the `n/(n-1)` factor from the
full sample in place of the domain. With one row, the weighted mean equals
that row's value, so its influence value `w_1 * (y_1 - ybar) / N_hat` is `0`.
The variance is a finite factor times `0`, which is `0`.

## Files Modified

- `R/analysis-means-helpers.R` — `.calibrated_mean_cell()` loses its
  one-row early return. `se_srs` is `NA` for one row, so the design effect is
  `NA` and not `0 / 0 = NaN`.
- `tests/testthat/test-analysis-means.R` — the block that pinned `se = NA`
  now pins `se = 0` and `deff = NA`. Two new oracle blocks: a one-row domain
  against `svymean()` (estimate, SE, both CI bounds, deff), and a grouped call
  with a one-row group beside a 99-row group.
- `tests/testthat/test-analysis-quantiles.R` — a one-row nonprob domain gives
  `se = 0` and a collapsed interval.

## Changes

- Return `se = 0` for a one-row calibrated domain, matching
  `survey::svymean()` (issue #265)
- Keep the one-row design effect `NA`, as `survey` reports it
- Pin both with oracle blocks against `survey`, and pin the collapsed
  `get_quantiles()` interval on a one-row nonprob domain

## Verification

Measured against `survey` 4.5 on `make_survey_data(n = 100, seed = 706)`,
domain of row 1, using `svymean()` on `subset(svydesign(ids = ~1, ...))`.

| Column | surveycore before | surveycore after | `survey` |
|---|---|---|---|
| mean | 56.97455 | 56.97455 | 56.97455 |
| se | `NA` | 0 | 0 |
| ci_low, ci_high | `NA` | 56.97455 | 56.97455 |
| deff | `NA` | `NA` | `NA` |

The SE is `0` to within floating-point rounding: `w * y / w` need not equal
`y` exactly, and one fixture gives 2.3e-16. The tests assert it with the
1e-8 SE tolerance.

`survey::svyquantile()` returns `NaN` for the same one-row domain. Its
interval takes the degrees of freedom from `degf()` of the subset design,
which is `0` there, and `qt(df = 0)` is `NaN`. surveycore does not copy that.

## Not changed

The other calibrated cell functions keep their one-row behaviour. Each one
disagrees with `survey` on every domain, not only on one row, so a one-row
fix alone would not reach `survey`'s number:

- `.calibrated_freq_cell()` and `.nonprob_variance_cell()` still take the
  `n/(n-1)` factor from the domain count, the defect #263 fixed for means.
  With one row the factor is `1/0`.
- `.calibrated_total_cell()` uses a variance for a physical subset, centred
  on the domain mean. `survey` centres on the full sample, with zeros outside
  the domain.
- The variance of a variance needs two rows; `survey::svyvar()` also returns
  `NA` for one row.
