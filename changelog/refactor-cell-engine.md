# Changelog: refactor/s3-cell-engine

**Branch:** `refactor/s3-cell-engine`
**Status:** In progress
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

- Results move in the last bits only: at most 1e-14 relative on the bench
  cases, 1.5e-13 on grouped replicate totals. Ungrouped Taylor results are
  bit-identical.
- A design that holds a zero main weight can only come from a file saved
  before the weight check (the constructors and the validators refuse
  one). On such a design, `get_totals()` on a factor or character x and
  `get_ratios()` on a Taylor design used to abort with
  `surveycore_error_weights_nonpositive`: the per-cell path writes columns
  to the design, and the write runs the weight validator. The engine writes
  no column and returns the result, as `get_means()` and numeric
  `get_totals()` already did. The per-cell path still aborts there.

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

## Files modified

- `R/analysis-helpers.R`: the cell engine section and `ENGINE_PSU_BLOCK`.
- `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`,
  `R/analysis-ratios-helpers.R`: the engine step of each statistic and the
  split of the old bodies.
- `tests/testthat/test-analysis-cell-engine.R` (new): the routes, the
  engine against the per-cell path, and grouped oracles against
  `survey::svyby()`.
