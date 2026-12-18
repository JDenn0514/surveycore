# Changelog: refactor/s5-quantiles-engine

**Branch:** `refactor/s5-quantiles-engine`
**Status:** Complete
**Date:** 2026-12-18

## Summary

`get_quantiles()` on a `survey_taylor` or `survey_replicate` design now
computes every cell and probability in one pass on the cell engine, in place
of one sort and one variance call per cell and probability. The results do
not change: the quantile, its SE, both Woodruff bounds, n, n_weighted and df
are bit-identical to the per-cell path on every case tested here.

How it works (`.quantile_cells_engine()` in `R/analysis-quantiles-helpers.R`):

- One stable `order(cell, value)` and a `cumsum()` of each cell's weights.
  Inside a cell the order and the cumulative weights are those of
  `.wtd_qs()`, so the quantiles have the same bits. `findInterval()` gives
  the quantile positions.
- The CDF indicator of every probability is one column of a matrix. Its cell
  means come from `.cell_engine_sums()`. The Taylor SE is one
  `.cell_engine_taylor_se()` call on the PSU totals of the influence values;
  the replicate SE uses `.cell_engine_rep_sums()` and
  `.cell_engine_rep_se()`, the helpers of the means engine.
- Replicate df: `.repweights_rank_cells()` (`R/analysis-helpers.R`) gives the
  replicate rank of each cell. A cell of at least 40 R rows is settled on its
  20 R spread rows, with column norms read one column at a time, so the
  cell's rows of the replicate matrix are not copied. Any cell it cannot
  settle calls `.repweights_rank()` on its own rows, as before. The keep and
  drop decisions of `.gram_rank()` moved to `.gram_decide()`, shared by both.

These inputs keep the per-cell path: every input `.cell_engine_setup()`
refuses (another design class, a calibrated design, `na.rm = FALSE`, a
multistage design with a population size, an FPC that is `NA` or varies in a
stratum, an unknown `survey.lonely.psu` value, a main weight the class
validator refuses, no cells) and an infinite value of `x`.
`get_quantiles()` has no quantile-rule or interval-type option; `probs` of 0
and 1 and several variables abort before the cells.

No user-facing change. `get_quantiles()` itself is unchanged.

## Changes

- Compute `get_quantiles()` for all cells and probabilities in one pass on
  the cell engine (Taylor and replicate designs)
- Compute each cell's replicate rank without a copy of a large cell's rows
  of the replicate matrix (`.repweights_rank_cells()`,
  `.repweights_rank_spread()`), and split `.gram_decide()` out of
  `.gram_rank()`
- Add route, engine-against-per-cell, rank and oracle tests

Measured with `make_big(1e5, n_rep = 80)` (`bench::mark()`, 25 runs,
`filter_gc = FALSE`, both builds back to back), median ms before -> after:
Taylor 148 -> 62, Taylor with 4 groups 382 -> 89, replicate 540 -> 374,
replicate with 4 groups 914 -> 371; on a 1,000-row design, Taylor 8.0 -> 3.9
and replicate 19.7 -> 16.9.

## Files Modified

- `R/analysis-quantiles-helpers.R` — `.quantile_cells()` tries the engine
  first; the old body is `.quantile_cells_by_cell()`; new engine helpers
- `R/analysis-helpers.R` — `.repweights_rank_cells()`, `.gram_decide()`
- `tests/testthat/test-analysis-quantiles-engine.R` — routes, engine against
  per-cell, the per-cell rank, and two oracle blocks against
  `survey::svyby(svyquantile)` (grouped Taylor and grouped BRR)
- `changelog/refactor-s5-quantiles-engine.md` — this file
