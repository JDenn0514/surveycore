# Changelog: fix/t-test-all-na-group

**Branch:** `fix/t-test-all-na-group`
**Status:** Complete
**Date:** 2026-12-16
**Follows:** PR #565 (its two TODOs)

## Summary

`get_t_test()` and `get_pairwise()` now read `na.rm` for `group` columns, as
`get_means()`, `get_freqs()` and the other functions that build group cells
with `.build_group_cells()` do. Before, `get_t_test()` passed `TRUE` to the
cell builder whatever `na.rm` said, and #565 kept the pre-#559 fallback for
the case with no cell.

| Call | Before | Now |
|---|---|---|
| all-`NA` group, `na.rm = TRUE` | 1 row, tested on the `NA` rows | 0 rows |
| all-`NA` group, `na.rm = FALSE` | 1 row, tested on the `NA` rows | the same row |
| partly-`NA` group, `na.rm = TRUE` | `NA` rows left out | unchanged |
| partly-`NA` group, `na.rm = FALSE` | `NA` rows left out | an extra `NA`-group row, last |
| `get_pairwise()`, all-`NA` group, `by` with 3+ levels | base error "NAs are not allowed in subscripted assignments" | as `get_t_test()` above |

The `get_pairwise()` error came from its p-value step. It found the rows of
each group stratum with `result[[gv]] == combo[[gv]]`, which is `NA` when
the group value is `NA`, and a logical index with `NA` cannot take an
assignment of more than one value. With 2 `by` levels there is one row, so
the assignment worked and hid the defect. The step now splits the rows with
`vctrs::vec_group_loc()`, which treats `NA` as equal to `NA`. No new error
class.

An empty domain with a `group` still stops with
`surveycore_error_by_one_level`. Its message no longer names a group
stratum "`gender = NA`" that the data does not have; it is now the message
of the ungrouped call.

## Release note

`get_t_test()` and `get_pairwise()` now apply `na.rm` to `group` variables,
as `get_means()` does. With `na.rm = TRUE` (the default), a group variable
that is `NA` in every row gives a 0-row result; before, it gave one row
tested on those rows. With `na.rm = FALSE`, rows with an `NA` group value
form their own group row, after the others; before, they were left out.
`get_pairwise()` no longer stops with "NAs are not allowed in subscripted
assignments" when a group value is `NA` and `by` has 3 or more levels.

## Changes

- `fix(analysis)`: `get_t_test()` passes `na.rm` to `.build_group_cells()`
  and returns a 0-row result, with the same columns and types, when there is
  no cell. The #565 fallback cell is removed.
- `fix(analysis)`: `get_pairwise()` adjusts p-values within each group
  stratum found by `vctrs::vec_group_loc()`.
- `refactor(analysis)`: new internal helpers `.t_test_row()` (one row, or
  the 0-row template) and `.abort_by_one_level()` (the #461 message, used
  by the loop and the no-cell check).
- `docs`: `@param na.rm` of both functions.

## Files Modified

- `R/analysis-t-test.R`
- `man/get_t_test.Rd`
- `man/get_pairwise.Rd`
- `tests/testthat/test-analysis-t-test.R`
- `tests/testthat/_snaps/analysis-t-test.md`
- `changelog/fix-t-test-all-na-group.md`

## Decision

The task asked to make `get_t_test()` consistent with the other `group =`
functions, and to ask first if the right answer was not clear. The `@param
na.rm` text of `get_means()`, `get_freqs()`, `get_corr()` and
`get_covariance()` is the same: `TRUE` leaves `NA` group rows out of the
output, `FALSE` keeps them as their own group row. `get_t_test()` described
its own `na.rm` as "accepted for API uniformity". This change follows that
rule. `get_diffs()` differs (`na.rm = FALSE` stops on any `NA`, through
`stats::na.fail`), but it does not build group cells with
`.build_group_cells()`, and its rule covers `x` as well.

## Existing tests changed

Both #565 blocks in `tests/testthat/test-analysis-t-test.R` pinned one
`NA`-group row under the default `na.rm = TRUE`. Each became two blocks: 0
rows under `na.rm = TRUE`, and the same `NA`-group row under
`na.rm = FALSE`.
