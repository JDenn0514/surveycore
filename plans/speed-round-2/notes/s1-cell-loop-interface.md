# S1 hand-over: the shared cell loop (branch refactor/shared-cell-loop)

For the workers of S3, S4 and S5 (the vectorized engine).

## Call chain

get_means() and the other four call `.run_cells()` (R/analysis-helpers.R):

```
.run_cells(design, group_vars, domain_mask, na.rm, min_cell_n,
           label_values, compute, single_level = "row",
           call = rlang::caller_env())
  1 .warn_single_level_groups(design, group_vars, domain_mask, style)
  2 cells <- .group_cells_or_all(design, group_vars, domain_mask, na.rm,
                                 min_cell_n)
  3 out <- compute(cells, call)        # statistic's step, in its -helpers.R
  4 .warn_small_cells(out$small_ns, min_cell_n)
  5 out$groups_df <- .cell_groups_df(cells, out$cell, design, label_values)
```

`cells`: group_vars, grouped, combos (one row per cell), rows (per-cell
row indexes from .build_group_cells(), NULL when ungrouped), n (cell count),
n_data, domain_mask, min_cell_n.

## The contract of compute

compute returns a named list with:

- `cell`: integer, the cell (1..cells$n) of each result row, in row order.
  .cell_groups_df() indexes cells$combos with it.
- `small_ns`: the counts that met the small-cell rule (not NA, > 0,
  < min_cell_n). Only its length is used.
- every other element is the statistic's own column; .run_cells() passes
  it through, and get_*() reads it by name (run$mean, run$se, run$joint,
  run$v, ...).

The compute functions: `.mean_cells()`, `.total_cells()`, `.freq_cells()`,
`.ratio_cells()`, `.quantile_cells()`. Each builds `ctx <- .cell_context()`
itself (after any pre-loop condition, so error order is kept), runs
`.cell_loop()` and then its SE step. get_*() passes them through a
closure `function(cells, call) .mean_cells(cells, design, ..., call = call)`.

## How an engine fits

Replace the body of e.g. `.mean_cells()` (analysis-means-helpers.R) with
an engine call in analysis-helpers.R that returns the same named columns
(mean, se, se_srs, n, n_weighted, df, joint, v) plus `cell` (= seq_len of
the cells for one row per cell) and `small_ns`. get_means() does not need
to change. Per-row cell ids can be built from cells$rows.

## Rules the move kept

- Every helper that can abort gets `call = call` (the get_*() frame), so
  errors still name get_*(). A new engine helper that aborts must too.
- Order: single-level warnings, compute's conditions (freqs: mixed-preface
  warning first; totals: the all-NA abort/warning first), SE step, then
  the small-cell warning.
- `.cell_loop()` records are combined with `.cell_col(loop, field, proto)`;
  `proto` gives the type of an empty column (numeric(0), integer(0),
  character(0), list()).
- `.ratio_cells()` drops the loop records (`rm(loop)`) before its Taylor
  SE step, so each block still frees its unscaled influence columns.
