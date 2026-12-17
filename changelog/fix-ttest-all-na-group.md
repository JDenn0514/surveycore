# Changelog: fix/all-na-group-cells

**Branch:** `fix/all-na-group-cells`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Fixes a regression from #559. When no domain row had a complete
combination of the `group` columns (for example a group column that is all
`NA` in the domain), `get_t_test()` failed with "subscript out of bounds".
`get_pairwise()` calls `get_t_test()` and failed the same way. #559 builds
the group cells with `vctrs::vec_group_loc()`. That gives 0 cells, but the
`get_t_test()` loop still runs once and read the row list of cell 1.

Before #559 (`43cd1a42`) that one pass matched the rows whose group
columns are all `NA`. The fix builds that one cell again when there are 0
cells: one test on the domain rows with all group columns `NA`, reported
with `NA` group values. The output is the same as at `43cd1a42`.

The other functions with `group =` loop over the cells only, so 0 cells
give 0 rows. `get_means()`, `get_freqs()`, `get_quantiles()`,
`get_ratios()`, `get_totals()`, `get_corr()`, `get_covariance()`,
`get_variance()`, `get_effective_n()` and `get_diffs()` give the same
output on `develop` as at `43cd1a42` for an all-`NA` group column and for
an all-`NA` group inside a domain, on a Taylor and a replicate design, with
`na.rm = TRUE` and `FALSE`.

## Release note

None. The regression is not in a release.

## Files Modified

- `R/analysis-t-test.R`: `get_t_test()` builds the one all-`NA` cell when
  `.build_group_cells()` returns 0 cells
- `tests/testthat/test-analysis-t-test.R`: two regression tests, an
  all-`NA` group column on a Taylor design and an all-`NA` group inside a
  domain on a replicate design

## Changes

- fix(analysis): run get_t_test() on the all-NA group cell when no domain
  row has a complete group

## Verification

- The two new tests fail on `develop` at `d1e323e4` with "subscript out of
  bounds" and pass on this branch.
- A script ran `get_t_test()`, `get_pairwise()` and the ten functions above
  on `43cd1a42`, `develop` and this branch: 104 cases (13 calls x Taylor or
  replicate x all-`NA` or domain x `na.rm`). `all.equal()` against
  `43cd1a42` gave 16 differences on `develop` (`get_t_test()` and
  `get_pairwise()`) and 0 on this branch. Two `get_t_test()` cases with two
  group columns also match `43cd1a42`.
