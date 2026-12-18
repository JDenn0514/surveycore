# Changelog: refactor/s3-cell-engine

**Branch:** `refactor/s3-cell-engine`
**Status:** Complete
**Date:** 2026-12-18

## Decision

Step S3 of the speed and code-health round 2 (idea 1 of the round-2 speed
report, "the vectorized cell engine"). Written before the code.

- `get_means()`, `get_totals()` and `get_ratios()` on a `survey_taylor` or
  `survey_replicate` design compute every cell in one pass over the rows.
  The estimate, the influence values and the SRS variance come from sums by
  cell (`rowsum()`). The Taylor variance is one `.svy_onestage()` call on
  the matrix of PSU x cell totals of the influence values. The replicate
  totals of every cell come from one keyed `rowsum()` of the replicate
  matrix.
- Plain R only. No C code, nothing stored on the design, nothing cached
  between calls.
- The estimator does not change. Only the order of the sums changes, so a
  result moves in the last bits only. The tolerances of the tests do not
  change.
- These inputs keep today's per-cell path, unchanged:
  - a design that is not `survey_taylor` or `survey_replicate`
    (two-phase, nonprob);
  - a design with calibration;
  - a multistage design with a population size (the variance recurses
    into later stages);
  - `na.rm = FALSE`;
  - a non-finite value or influence value in a cell that has rows;
  - a population size that is `NA` or not constant within a stratum, and
    a `survey.lonely.psu` value outside the five known ones. Today these go
    to the vendored per-stratum loop, whose result for a non-constant
    population size depends on the row order.
- Conditions keep their class, text, call and order: the single-level and
  small-cell warnings, the lonely-PSU rules, the ratio zero-denominator
  abort (after the Taylor variance step, as today), the all-NA replicate
  abort.

## Summary

`get_means()`, `get_totals()` and `get_ratios()` on an uncalibrated Taylor
or replicate design now compute every group cell in one pass. A call with
24 groups on 1e5 rows takes 3.5 to 21 times less time and 2 to 20 times
less memory. The results are the per-cell path's to the last bit on 14 of
15 bench cases. Other inputs keep the per-cell path, unchanged.

- New in `R/analysis-helpers.R`, section "The cell engine":
  `.cell_engine_setup()` (the route decision and the shared work: the cell
  of each row, the weights, the row count and weight total of each cell),
  `.cell_engine_route()`, `.cell_engine_psu_frame()`,
  `.cell_engine_lonely_known()`, `.cell_engine_f_ok()`, `.cell_engine_sums()`,
  `.cell_engine_psu_totals()`, `.cell_engine_taylor_se()`,
  `.cell_engine_rep_sums()`, `.cell_engine_rep_se()`,
  `.cell_engine_srs_var()`, `.cell_engine_ids()`, `.cell_engine_small()`,
  and the constant `ENGINE_PSU_BLOCK`.
- `.mean_cells()`, `.total_cells()` and `.ratio_cells()` try the engine
  first (`.mean_cells_engine()`, `.total_cells_engine()`,
  `.ratio_cells_engine()`) and otherwise run the old body, now named
  `.mean_cells_by_cell()`, `.total_cells_by_cell()` and
  `.ratio_cells_by_cell()`. No `get_*()` function changed.
- `.expand_level_indicators()` now raises its conditions and finds the
  levels only. The new `.add_level_columns()` writes the indicator columns
  for the per-cell path; the engine writes none.
- The PSU x cell totals come from an n x cells matrix (zero outside a row's
  cell) summed by PSU, in blocks of at most 32 columns, not from a
  `rowsum()` keyed by (cell, PSU). The keyed form hashes P x cells keys:
  36 ms against 16 ms at 24 cells, 1e5 rows and 3,000 PSUs. Adding zeros
  does not change a sum, so each PSU total has the per-cell path's bits.
- With one cell the sums use `colSums()`, not `rowsum()`. The prototype's
  engine was slower than the package on ungrouped means and totals because
  it ran five `rowsum()` hash passes where the per-cell path runs plain
  sums. With the `colSums()` path the ungrouped results are bit-identical
  to `develop` and take the same time, so a call with one cell also uses
  the engine.

## Output changes

- Results are bit-identical to `develop` on 14 of the 15 bench cases.
  Grouped Taylor ratios move by at most 1.8e-16 relative. The golden file
  `test-analysis-cell-equivalence.R` (tolerance 1e-12) passes unchanged.
- A design that holds a zero main weight can only come from a file saved
  before the weight check (the constructors and the validators refuse
  one). On such a design, `get_totals()` on a factor or character x and
  `get_ratios()` on a Taylor design used to abort with
  `surveycore_error_weights_nonpositive`: the per-cell path writes columns
  to the design, and the write runs the weight validator. The engine writes
  no column and returns the result, as `get_means()` and numeric
  `get_totals()` already did. The per-cell path still aborts there.
  `fix/engine-weight-abort` takes this change back: such a design now uses
  the per-cell path and aborts as before.

## Measurements

`bench::mark()`, 25 runs, `filter_gc = FALSE`, median time and
`mem_alloc`. `develop` (`4c6b46b6`) and this branch were installed into
scratch libraries and run back to back on one Windows 11 laptop (Ryzen 7
8840U, R 4.6.1). `make_big(1e5, n_rep = 80)`: 1e5 rows, 3,000 PSUs, 80
bootstrap replicates; `_g24` is 24 cells (`group = c(g1, g2)`). The
`small_` cases are 1,000 rows, 30 strata, 20 replicates.

| Case | develop ms | branch ms | Speed-up | develop MB | branch MB |
|---|---|---|---|---|---|
| means_tay | 33.9 | 33.7 | 1.0 | 43.9 | 37.7 |
| means_tay_g24 | 277.4 | 61.0 | 4.5 | 429.4 | 86.4 |
| means_rep | 92.7 | 92.7 | 1.0 | 78.2 | 75.4 |
| means_rep_g24 | 1122.6 | 130.2 | 8.6 | 392.1 | 165.5 |
| totals_tay | 35.4 | 31.8 | 1.1 | 43.9 | 34.4 |
| totals_tay_g24 | 230.5 | 66.8 | 3.5 | 429.4 | 83.1 |
| totals_rep_g24 | 850.7 | 121.6 | 7.0 | 355.2 | 161.4 |
| ratios_tay | 92.7 | 38.6 | 2.4 | 127.6 | 46.7 |
| ratios_tay_g24 | 1452.9 | 69.8 | 20.8 | 1978.0 | 96.9 |
| ratios_rep_g24 | 2624.9 | 157.0 | 16.7 | 985.6 | 239.7 |
| small_means_tay | 3.26 | 3.19 | 1.0 | 0.49 | 0.48 |
| small_means_tay_g24 | 21.7 | 15.2 | 1.4 | 4.63 | 1.34 |
| small_means_rep | 2.36 | 2.47 | 0.95 | 0.34 | 0.31 |
| small_totals_tay | 2.64 | 2.38 | 1.1 | 0.49 | 0.45 |
| small_ratios_tay | 5.11 | 2.78 | 1.8 | 1.46 | 0.58 |

`small_means_rep` was re-measured three times with 200 runs each, base and
branch in turn: base 2.76, 2.83 and 3.25 ms, branch 2.51, 3.15 and 2.70 ms.
The 25-run difference is noise; both routes do the same `crossprod()`.

## Review

One review pass (a fresh agent, the brief in `github-strategy.md`) found
two defects with one cause. The first engine added the sums by cell with
`rowsum()`, in double precision. The per-cell path adds with `sum()`, in
extended precision.

- A group whose values were all one number got a mean off by rounding
  noise, and a deff of noise over noise: 1.87 where the per-cell path and
  `survey::svyby()` give NaN, 5.9e31 or 15,503 where they give Inf.
- A ratio denominator that cancels to exactly 0 in a group came out as
  5.6e-17, so `get_ratios()` returned 4.3e17 in place of the
  `surveycore_error_ratio_zero_denominator` abort.

`.cell_engine_sums()` now runs `colSums()` on each cell's rows, in row
order, so each sum has the per-cell path's bits. Three new blocks in
`test-analysis-cell-engine.R` fail with the old sums and pass now. The
reviewer's 258 old-against-new scenarios give no difference.

## Cyclomatic complexity

`cyclocomp::cyclocomp()`, before and after. A dash is a function that did
not exist.

| Function | Before | After |
|---|---|---|
| `.mean_cells()` | 1 | 2 |
| `.total_cells()` | 9 | 8 |
| `.ratio_cells()` | 17 | 2 |
| `.expand_level_indicators()` | 9 | 5 |
| `.mean_cells_by_cell()` (old `.mean_cells()` body) | - | 1 |
| `.total_cells_by_cell()` | - | 8 |
| `.ratio_cells_by_cell()` (old `.ratio_cells()` body) | - | 17 |
| `.add_level_columns()` | - | 5 |
| `.mean_cells_engine()` | - | 6 |
| `.total_cells_engine()` | - | 12 |
| `.ratio_cells_engine()` | - | 10 |
| `.cell_engine_setup()` | - | 12 |
| `.cell_engine_route()` | - | 10 |
| `.cell_engine_psu_frame()` | - | 12 |
| `.cell_engine_lonely_known()` | - | 4 |
| `.cell_engine_f_ok()` | - | 5 |
| `.cell_engine_psu_totals()` | - | 9 |
| `.cell_engine_rep_sums()` | - | 7 |
| `.cell_engine_rep_se()` | - | 5 |
| `.cell_engine_sums()` | - | 4 |
| `.cell_engine_ids()` | - | 3 |
| `.cell_engine_srs_var()` | - | 2 |
| `.cell_engine_taylor_se()` | - | 2 |
| `.cell_engine_small()` | - | 1 |

## Changes

- refactor(analysis): compute means, totals and ratios for all cells in one
  pass
- fix(analysis): add cell sums in extended precision, as the per-cell path
  does (the review finding)
- docs(analysis): wrap two long engine comment lines; add the measurements

## Files Modified

- `R/analysis-helpers.R`: the cell engine section and `ENGINE_PSU_BLOCK`.
- `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`,
  `R/analysis-ratios-helpers.R`: the engine step of each statistic and the
  split of the old bodies.
- `tests/testthat/test-analysis-cell-engine.R` (new): the routes, the
  engine against the per-cell path, and grouped oracles against
  `survey::svyby()`.
