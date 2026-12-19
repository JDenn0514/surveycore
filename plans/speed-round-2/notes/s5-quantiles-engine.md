# S5 hand-over: the quantiles engine (branch refactor/s5-quantiles-engine)

For the workers of the last code-health pass. Read `s3-cell-engine.md` and
`s4-freqs-engine.md` first. This note adds what S5 changed and learned.

PR #589 (auto-merge set). Bench, median ms before -> after (1e5 x 80):
Taylor 148 -> 62, Taylor g4 382 -> 89, replicate 540 -> 374, replicate g4
914 -> 371; 1,000 rows: Taylor 8.0 -> 3.9, replicate 19.7 -> 16.9.

## What S5 added

`R/analysis-quantiles-helpers.R`:

- `.quantile_cells()` -> `.quantile_cells_engine()` %||%
  `.quantile_cells_by_cell()` (the old body, unchanged).
- `.quantile_engine_sort()`: one `order(g, y)`, then `cumsum()` of each
  cell's weights in a loop over cells. Do not take one global cumsum and
  subtract offsets: that changes the bits of the cumulative weights, and a
  quantile is a step function of them.
- `.wtd_qs_sorted()`: `.wtd_qs()` on sorted values. `findInterval(p * sw,
  cw)` is `.last(cw <= p * sw)` because the weights are positive (0 -> 1).
- `.quantile_engine_qs()`, `.quantile_engine_rep_theta()`,
  `.quantile_engine_degf_taylor()` (still `.degf()` per cell; cheap),
  `.quantile_engine_woodruff()`.
- The CDF indicator is an n x P matrix `y <= qhat[g, ]`, one column per
  probability. It goes through the means-engine helpers with k = P. The
  prototype's bucket trick (one keyed sum, then cumulative sums over the
  buckets) is not bit-identical; S5 did not use it.

`R/analysis-helpers.R`:

- `.gram_decide()`: the keep/drop loop of `.gram_rank()`, split out.
  `.gram_rank()` keeps its result (13 -> 7 cyclocomp).
- `.repweights_rank_cells()` and `.repweights_rank_spread()`: the replicate
  rank of each cell. A cell of 40 R rows or more is settled on its 20 R
  spread rows, with norms read one column at a time from the full matrix
  (no n_c x R copy). Anything not settled (small cell, zero or out-of-range
  norm, a candidate drop, an unproved decision) calls `.repweights_rank()` on
  the cell's rows, so the rank is always the per-cell one. A single cell
  holding every row calls `.repweights_rank()` on the matrix directly.

## Things learned

- Bit identity is reachable here and the review confirmed it at tolerance 0
  on 287 random cases on this machine (reference BLAS). Keep it: the CI
  bounds are `.wtd_qs()` at p_hat -/+ t * se, so a last-bit change in se can
  in principle move a bound by one data value.
- The one place the bits depend on the BLAS: on a multi-cell replicate
  design, the engine's replicate totals come from `rowsum()` and the
  per-cell path's from `crossprod()`. Same bits under reference BLAS; under
  an FMA BLAS (arm64) the SE can differ in the last bit. A bound flip needs
  p_low within one ulp of a cumulative-weight step: not seen, not tested on
  arm64. The engine-vs-per-cell blocks compare at 1e-12, which covers the SE.
- Memory, not flops, set the replicate time: bench medians were bimodal
  (about 230 vs 410 ms) by whether a level-2 GC ran. Copies of the 1e5 x 80
  replicate matrix are what to cut next: `.validate_repweights_finite()`
  (an `unlist()` of every column, in `.check_unsupported_class()`) and
  `.cell_engine_setup()`'s `as.matrix()` each cost 64 MB per call.
- An NA FPC: the per-cell path fails with a base R "missing value where
  TRUE/FALSE needed" (old defect in `.svy_onestrat()`, not fixed).
- `get_quantiles()` has no qrule or interval.type option; probs 0 and 1 and
  several variables abort before the cells. So the only extra per-cell route
  is an infinite value of x.
