# S2 hand-over: group cells and degf without copies (PR #578)

Branch `refactor/group-cells-degf-no-copies`. Only `R/analysis-helpers.R` changed in `R/`.

For later workers:

- `@data` can be a tibble. A design built from a tibble keeps one
  (`class(d@data)` is `tbl_df tbl data.frame`). A tibble row subset slices
  columns with vctrs and keeps column attributes that `[` drops. So a helper
  that swaps a data-frame row subset for per-column `[` changes the output
  on tibble designs. `.build_group_cells()` therefore still builds `combos`
  (one row per cell) as a row subset of `data`. Only the cell search runs
  on sliced vectors.
- New helpers: `.slice_cols(cols, i)` slices a list of columns the way
  `[.data.frame` does: `x[i, , drop = FALSE]` for 2-d columns, `x[i]` for
  any other. `.degf_rows(data, cols, rows)` gives the df columns of the
  estimate rows only.
- `.degf_repweights()` now makes `as.matrix()` of all rows first and then
  takes the rows. Idea 13 (replicate rank, memo) still applies on top.
- The old-vs-new identity script (24,062 `identical()` cases on 32 designs
  from `helper-cell-golden.R`) was a scratch file and is not committed. It
  loaded develop from a scratch library, ran `sys.source()` on the new
  `R/analysis-helpers.R` into an env whose parent is the namespace, and
  sourced `tests/testthat/helper-*.R` into another env with the same parent.
