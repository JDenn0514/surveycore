# Changelog: fix/confint-decimals-unrounded

**Branch:** `fix/confint-decimals-unrounded`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #499. `confint()` on a result made with `decimals =` built the
interval from the rounded estimate column. On the issue's example,
`confint(get_means(d, y1, decimals = 1))` gave 48.96753 to 51.63247 in
place of the unrounded 48.98610 to 51.65104. `decimals =` must change only
how the columns print.

`confint()` on a `get_covariance()` or `get_diffs()` result also returned
`NA` at the default `variance`, which shows no `se` column. Neither type
stores a joint covariance matrix, so `vcov()` had no SE to give.

## Change

`get_means()`, `get_totals()`, `get_freqs()`, `get_ratios()`,
`get_covariance()` and `get_diffs()` now store the unrounded estimate and
SE in the `.survey_result` attribute, named by coefficient, before
`decimals` rounds the columns. `confint()` reads them by name. This is the
pattern #458 (PR #495) used for `get_corr()`. One helper,
`.store_confint_inputs()` in `R/analysis-helpers.R`, does the storing for
all seven types. `get_corr()` now uses it too, so its stored estimate moved
from the field `r` to the field `estimate`. No released version stored `r`.

A result built before this change has no stored pair. `confint()` then uses
the estimate column and `SE()`, as before.

## Measured per result type

`decimals = 1`, largest change in a `confint()` bound before the fix, on a
200-row Taylor design (seed 1):

| Type | Before | After |
|---|---|---|
| `get_means()` | 0.0186 | 0 |
| `get_means()`, grouped | 0.0499 | 0 |
| `get_means()`, BRR replicate | 0.0124 | 0 |
| `get_totals()` | 0.0442 | 0 |
| `get_freqs()` | 0.046 | 0 |
| `get_ratios()` | 0.0285 | 0 |
| `get_quantiles()` | 0 (fixed in #458) | 0 |
| `get_corr()` | 0 (fixed in #458) | 0 |
| `get_covariance()` | `NA` interval | 0 |
| `get_diffs()` | `NA` interval | 0 |

At `variance = "ci"` (no `se` column), `get_means()`, `get_totals()`,
`get_freqs()` and `get_ratios()` already returned the right interval, from
the stored joint covariance. `get_covariance()` and `get_diffs()` returned
`NA`; they now return the `ci_low` and `ci_high` columns.

## Output that moves

- `confint()` on any of the six types made with `decimals =`: the unrounded
  interval.
- `confint()` on `get_covariance()` and `get_diffs()` with no `se` column:
  the interval in place of `NA`.
- `attr(result, ".survey_result")` gains `estimate` and `se` on the six
  types; on `get_corr()`, `estimate` replaces `r`.
- No result column moves.

## Left as is

`coef()`, `vcov()` and `SE()` still read the result's columns, so under
`decimals =` they return rounded values. The issue covers `confint()` only.

## Tests

`tests/testthat/test-analysis-methods-coef-vcov.R` §15: the issue's
example, each of the six types with and without `decimals` (1e-10), each
type with no `se` column against its `ci_low` and `ci_high` columns, a
replicate design, reordered rounded rows, and the fallback for a result with
no stored pair. `tests/testthat/helper-cell-golden.R` drops the two new
fields, because the golden fixture predates them.
