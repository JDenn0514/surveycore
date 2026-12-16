# Changelog: refactor/quantile-woodruff-speed

**Branch:** `refactor/quantile-woodruff-speed`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 4 of "Recommended order of work" in `plans/speed-profile.md`
(hotspot 5, first two bullets). Three changes, no result moves:

- `.quantile_woodruff_cell()` gives the Woodruff indicator to `.mean_cell()`
  as a vector. It no longer writes a temporary column to `design@data`
  once per probability. Each S7 property write runs the class validators
  and copies the data.
- `get_quantiles()` builds the cell context (`.cell_context()`) once per
  call and passes `ctx$mats` and `ctx$rep_mat` to `.mean_cell()`. Before,
  each probability built the cluster matrices or the replicate matrix
  again.
- `.validate_repweights_finite()` first adds up every replicate weight in
  one pass. A finite sum ends the check. A sum that is not finite runs the
  count per column, as before, so the error text is unchanged. NA, NaN,
  Inf and -Inf each make the sum not finite, and Inf + -Inf is NaN. The
  full check stays: `readRDS()` does not run the S7 validators, so an old
  saved design can hold a non-finite weight (#403). The pre-check is in the
  function itself, so the constructor validators get it too.

`.mean_cell()` takes a new `y` argument: the values to average, or `NULL`
to read the `y_col` column. The four cell functions take the values from
it.

Medians from `bench/01-real-data.R` (nhanes, 9254 rows), base `b5c3d464`
against this branch, each installed byte-compiled into its own library:

| call | before (ms) | after (ms) | `survey` before / after (ms) |
|---|---|---|---|
| `get_quantiles()`, Taylor, 3 probs | 260.2 | 139.4 | 131 / 111 |
| `get_quantiles()`, 80 replicates, 3 probs | 140.7 | 85.9 | 108 / 107 |
| `get_means()`, 80 replicates, by race | 50.5 | 40.9 | 252 / 232 |

The `survey` column is the same call in `survey` 4.5 in the same run. It
shows the load on the machine for each run. The script's accuracy table
against `survey` is the same before and after.

**No behaviour changes.**

## Files Modified

- `R/analysis-quantiles-helpers.R`: `.quantile_woodruff_cell()` takes
  `ctx` and passes the indicator as a vector
- `R/analysis-quantiles.R`: `get_quantiles()` builds `ctx` once
- `R/analysis-means-helpers.R`: `.mean_cell()` takes `y`; the cell
  functions read the values from it
- `R/core-classes.R`: the one-pass pre-check in
  `.validate_repweights_finite()`
- `tests/testthat/test-analysis-helpers.R`: an Inf and a -Inf in one
  replicate column and in two columns still raise the error
- `tests/testthat/test-s7-classes.R`: finite weights whose sum overflows,
  and integer weights past the integer limit, raise no error and no
  warning

## Changes

- refactor: no `@data` write in the Woodruff cell; `ctx` passed down
- refactor: one-pass pre-check before the per-column finite count
