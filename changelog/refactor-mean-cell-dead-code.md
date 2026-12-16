# Changelog: refactor/mean-cell-dead-code

**Branch:** `refactor/mean-cell-dead-code`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Removes code that #550 left dead or redundant in
`R/analysis-means-helpers.R`. No result moves.

- `.taylor_mean_cell()` and `.replicate_mean_cell()` built the cluster
  matrices or the replicate matrix when the caller passed `NULL`. Since
  #550 both callers of `.mean_cell()` pass them, so the two fallback
  branches could not run. They are removed, and `mats` and `rep_mat` are
  now required arguments.
- `.mean_cell()` takes the call context `ctx` in place of separate `mats`
  and `rep_mat` arguments, as `.freq_cell()` does.
- `.mean_cell()` takes the values as a required `y_all` argument.
  `get_means()` passes `x_col`, the same column it read before. The
  `is.null(y)` read and its `survey_base` guard, which only the
  fake-list test reached, are removed.
- The `y_all <- y` aliases are gone: the cell functions name the argument
  `y_all`.
- `n_full` in `.taylor_mean_cell()` was never read. It was there before
  #550 and is removed here.

**No behaviour changes.**

## Files Modified

- `R/analysis-means-helpers.R`: the removals above
- `R/analysis-means.R`, `R/analysis-quantiles-helpers.R`: the two
  `.mean_cell()` calls pass the values and `ctx`
- `tests/testthat/test-analysis-means.R`: the unsupported-class test
  passes the new arguments

## Changes

- refactor: remove the dead fallbacks and the redundant `y` handling in
  the mean cell helpers
