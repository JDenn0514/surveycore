# Changelog: fix/macos-degenerate-tests

**Branch:** `fix/macos-degenerate-tests`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Two tests failed only on the `macos-latest (release)` job of R-CMD-check on
`develop`, from `b5c3d464` on. Both came from a value that is 0 in exact
arithmetic and lands a few ulps either side of 0 by platform. One was a code
defect, one a test defect.

**`get_corr()`, code fix.** The delta-method variance of r is a quadratic
form, `t(g) %*% sigma %*% g`. On a collinear pair (a variable and a rescaled
copy) it is 0 in exact arithmetic. Its sign then depends on the BLAS. A
negative result gave `se = NA`, and the Fisher-z bounds and `moe` stayed
`NA`. On Linux and Windows the `y1 * 0.1` test pair landed above 0 and the
`-3 * y1 + 0.1` pair below; on macOS (Accelerate) the `y1 * 0.1` pair landed
below. `.corr_pair_result()` now counts a negative variance within
`sqrt(.Machine$double.eps)` of the size of its terms as 0. A larger negative
variance still gives `NA`.

**Calibrated deff oracle, test fix.** In
`calibrated deff matches survey on whole, domain, group [oracle]`, the
`group_v` subset is `g2 == "v"`, which is `y3 == 1`, so the `y3` factor is
constant there. Both variances are 0 and the design effect is 0 / 0.
surveycore's base-R sums give exact zeros on every platform, so its deff is
`NA`. survey's matrix arithmetic gives rounding noise: `NaN` and about 4.5e30
on macOS. The oracle now compares frequencies of `group`, which varies in
every subset. A new block pins `NA` for the constant cell.

## Release note

`get_corr()` gives a standard error of 0, not `NA`, for a pair whose
correlation is 1 or -1 up to rounding, such as a variable and a rescaled copy.
The confidence interval of such a pair is then `[r, r]` on every platform.
Before, the result depended on the platform's linear algebra library.

## Changes

- `fix(analysis)`: `.corr_pair_result()` in `R/analysis-corr-helpers.R`
  counts a rounding-sized negative variance of r as 0.
- `test(analysis)`: the calibrated deff oracle compares a factor that is not
  constant in any subset; a new block pins `NA` deff for a constant level.

## Files Modified

- `R/analysis-corr-helpers.R`
- `tests/testthat/test-analysis-corr.R`
- `tests/testthat/test-analysis-deff.R`
- `changelog/fix-macos-degenerate-tests.md`

## Existing tests changed

- `test-analysis-corr.R`, "get_corr() exact pair with a missing SE keeps
  missing bounds": with the fix its pair has a finite SE on every platform,
  so the block skipped everywhere. It became "get_corr() exact negative pair
  has a finite SE and bounds at r". The rule it held (a missing SE keeps
  missing bounds) moved to a direct block on `.corr_fisher_interval()`,
  because no fixture reaches a missing SE with a non-missing r through
  `get_corr()`.
- `test-analysis-deff.R`, the calibrated deff oracle: `y3f` replaced by
  `groupf` in the frequency comparison. Tolerances are unchanged.
