# Changelog: refactor/shared-cell-loop

**Branch:** `refactor/shared-cell-loop`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Step S1 of the speed and code-health round 2 (finding I5 of
`plans/code-health-round-2.md`, with I1 to I4). `get_means()`,
`get_totals()`, `get_freqs()`, `get_ratios()` and `get_quantiles()` each
held a copy of the loop over group cells and of the four blocks beside it.
They now call one shared skeleton, `.run_cells()` in
`R/analysis-helpers.R`:

1. `.warn_single_level_groups()`: the single-level group warning (I1). The
   `style` argument keeps the three wordings: the default, "per quantile"
   for `get_quantiles()`, and `get_freqs()`'s own two messages.
2. `.group_cells_or_all()`: the group cells, or one cell for the whole
   domain (I2).
3. `compute(cells, call)`: the statistic's own step, one function per
   statistic in its `-helpers.R` file (`.mean_cells()`, `.total_cells()`,
   `.freq_cells()`, `.ratio_cells()`, `.quantile_cells()`). Each runs
   `.cell_loop()` (I5) and then its SE step.
4. `.warn_small_cells()`: the AAPOR small-cell warning (I4).
5. `.cell_groups_df()`: the group columns of the result (I3).

`.cell_loop()` calls a per-cell function with the cell's row mask and
collects one record per result row. `.cell_col()` reads a result column
from the records with the type a `c()` accumulator gave before. The loop no
longer grows a dozen vectors with `c()` in every cell.

`get_totals()`'s step 5b (the 0/1 indicator columns of a categorical `x`)
moved to `.expand_level_indicators()`, and `get_freqs()`'s mixed-preface
warning to `.warn_mixed_prefaces()`.

Every function that can abort inside a cell gets the `get_*()` frame as
`call`, so an error names the same function as before.

No output changes. No exported API changes.

## Files Modified

- `R/analysis-helpers.R`: new `.run_cells()`, `.warn_single_level_groups()`,
  `.warn_single_level_freqs()`, `.group_cells_or_all()`, `.cell_loop()`,
  `.cell_col()`, `.warn_small_cells()`, `.cell_groups_df()`
- `R/analysis-means.R`, `R/analysis-means-helpers.R`: `.mean_cells()`
- `R/analysis-totals.R`, `R/analysis-totals-helpers.R`: `.total_cells()`,
  `.expand_level_indicators()`
- `R/analysis-freqs.R`, `R/analysis-freqs-helpers.R`: `.freq_cells()`,
  `.warn_mixed_prefaces()`
- `R/analysis-ratios.R`, `R/analysis-ratios-helpers.R`: `.ratio_cells()`
- `R/analysis-quantiles.R`, `R/analysis-quantiles-helpers.R`:
  `.quantile_cells()`
- `tests/testthat/test-analysis-helpers.R`: Category 18, four blocks for
  `.cell_loop()` and `.cell_col()`

## Changes

- refactor: one cell loop and one skeleton for the five cell functions
- test: row-to-cell mapping, the small-cell rule, `acc` appending, and the
  types of empty columns

## Release note

None: internal change, no change in output.

## Verification

- 422 scenarios (every cell-golden scenario, quantiles on seven designs,
  nine group column types, single-level, small-cell, all-NA,
  zero-denominator and lonely-PSU cases) run on `develop` and on this
  branch: results, warnings in order, and error classes, messages and calls
  are `identical()`.
- No `_snaps/` file changes.
- Medians, `make_big(1e5, n_rep = 80)`, 25 runs, `filter_gc = FALSE`, each
  build installed into its own library:

| case | before (ms) | after (ms) |
| --- | ---: | ---: |
| `get_means()` Taylor, 24 groups | 296.4 | 292.8 |
| `get_quantiles()` replicate, 4 groups | 1174.5 | 1173.2 |

- `cyclocomp::cyclocomp()` before and after: `get_means` 35 → 12,
  `get_totals` 61 → 18, `get_freqs` 62 → 11, `get_ratios` 43 → 7,
  `get_quantiles` 53 → 27. New: `.run_cells` 1, `.cell_loop` 15,
  `.cell_col` 3, `.warn_single_level_groups` 9, `.group_cells_or_all` 2,
  `.warn_small_cells` 2, `.cell_groups_df` 5, `.mean_cells` 1,
  `.total_cells` 9, `.freq_cells` 23, `.ratio_cells` 17, `.quantile_cells`
  6, `.expand_level_indicators` 9, `.warn_mixed_prefaces` 2.
