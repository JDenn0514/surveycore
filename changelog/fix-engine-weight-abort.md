# Changelog: fix/engine-weight-abort

**Branch:** `fix/engine-weight-abort`
**Status:** Complete
**Date:** 2026-12-18

## Summary

The cell engine of #585 lost the `surveycore_error_weights_nonpositive`
abort on a design whose main weight holds a zero or negative value. Such a
design can only come from a file saved before the weight check. Before
#585, `get_totals()` on a factor or character x aborted on it, and so did
`get_ratios()` on a Taylor design: the per-cell path writes columns to the
design, and the write runs the class validator. After #585 the engine
wrote no column and returned a result. The rule for this round is to
remove no input check, warning or error class, so the abort comes back.

A design whose main weight column fails `.validate_class_weights()` (not
numeric, a non-NA value of 0 or below, an infinite value) now takes the
per-cell path for every statistic. The whole column counts, also rows
outside every cell, because the per-cell path's write validates the whole
column.

## Behaviour on such a design

Checked against `develop` before #585 (`4c6b46b6`): 80 calls, Taylor and
bootstrap designs, a weight of 0, -1, `Inf` or `NA` in 20 rows, ungrouped
and grouped, five statistics. All 80 give the same class, message, call,
warnings and values as `4c6b46b6`.

| Call, weight 0 or -1 | Taylor | Replicate |
|---|---|---|
| `get_means()` | result | result |
| `get_totals()`, numeric x | result | result |
| `get_totals()`, factor or character x | abort | abort |
| `get_ratios()` | abort | result |

The abort class is `surveycore_error_weights_nonpositive` for 0 and -1,
and `surveycore_error_weights_nonfinite` for `Inf`. An `NA` weight aborts
every call with `surveycore_error_na_weights`, before and after. With an
`Inf` weight, grouped means, numeric totals and ratios stop with a
plain `simpleError`, before and after; this PR does not change that.

## Measurements

`bench::mark()`, 25 runs, median ms, `develop` (`0d87b4e1`) then this
branch, back to back, four rounds. Memory is the same on both (37.7, 86.4
and 96.9 MB).

| Case | Round | develop | branch |
|---|---|---|---|
| means_tay | 1 | 30.1 | 31.8 |
| means_tay | 2 | 33.3 | 31.1 |
| means_tay | 3 | 33.5 | 33.0 |
| means_tay | 4 | 32.6 | 32.9 |
| means_tay_g24 | 1 | 65.7 | 69.6 |
| means_tay_g24 | 2 | 67.6 | 67.0 |
| means_tay_g24 | 3 | 71.4 | 66.1 |
| means_tay_g24 | 4 | 76.2 | 59.2 |
| ratios_tay_g24 | 1 | 71.0 | 69.5 |
| ratios_tay_g24 | 2 | 76.4 | 80.8 |
| ratios_tay_g24 | 3 | 77.8 | 83.2 |
| ratios_tay_g24 | 4 | 80.9 | 76.8 |

The sign of the difference changes from round to round. The check alone
takes 0.37 ms and allocates nothing on a 1e5-row weight column without
`NA` (1.0 ms and 2.3 MB with `NA`, where it subsets first).

## Changes

- fix(analysis): keep the non-positive weight abort on the cell engine
  route
- perf(analysis): check the weight column without a copy

## Files Modified

- `R/analysis-helpers.R`: `.cell_engine_weights_valid()`, called by
  `.cell_engine_route()`.
- `tests/testthat/test-analysis-cell-engine.R`: the route test, and the
  Taylor and replicate tests that assert the abort with
  `expect_error(class = )`.
- `changelog/refactor-cell-engine.md`: a note that this fix takes the
  output change back.
