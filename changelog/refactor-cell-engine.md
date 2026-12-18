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
  `.cell_engine_psu_frame()`, `.cell_engine_sums()`,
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
