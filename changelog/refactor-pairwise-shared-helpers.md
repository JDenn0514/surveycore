# Changelog: refactor/pairwise-shared-helpers

**Branch:** `refactor/pairwise-shared-helpers`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health round 2, step L2: `get_variance()`, `get_covariance()`,
`get_corr()` and `get_effective_n()` use the shared skeleton helpers of the
five cell functions, and `get_corr()` is split into its wide and long
builders. No output changes: every result, condition class, message,
`call` and condition order is the same. No exported API changes.

No release note: users see no change.

## Files Modified

- `R/analysis-variance.R` — `get_variance()` runs `.run_cells()` with the
  new compute step `.variance_cells()`
- `R/analysis-variance-helpers.R` — `.variance_cells()`, `.variance_row()`,
  `.warn_variance_vars()` and `.score_se_srs()`; the four cells use the shared two-phase and
  replicate helpers
- `R/analysis-covariance.R` — `get_covariance()` runs `.run_cells()` with
  `.covariance_cells()` and uses the shared pair plan
- `R/analysis-covariance-helpers.R` — `.covariance_cells()` and
  `.warn_pairs_once()`; the four pair
  functions use the shared two-phase and replicate helpers
- `R/analysis-corr.R` — `get_corr()` runs `.run_cells()` with
  `.corr_cells()`, then one of two builders
- `R/analysis-corr-helpers.R` — `.corr_cells()`, `.corr_wide_result()`,
  `.corr_long_cols()`, `.corr_row_inference()` and `.corr_var_cols()`
- `R/analysis-helpers.R` — five new helpers at the end of the file, each
  with two callers: `.score_cell_early()` (the variance and covariance
  cells), `.drop_non_numeric()`, `.var_display_names()` and `.pair_plan()`
  (`get_corr()` and `get_covariance()`), and `.taylor_se_buffer()`
  (`.variance_cells()` and `.covariance_cells()`)
- `R/analysis-effective-n.R` — the Kish branch moves to
  `.effective_n_kish()` on `.cell_loop()`; the single-level warning, the
  group cells and the small-cell warning use the shared helpers
- `tests/testthat/test-analysis-corr.R`,
  `tests/testthat/test-analysis-covariance.R` — one test each pins the
  result when no group cell is left

## Changes

From `plans/code-health-round-2.md` (branch `chore/code-health-review`):

- I1 to I5 (single-level warning, group cells, `groups_df`, small-cell
  warning, cell-loop header): `get_variance()`, `get_covariance()` and
  `get_corr()` call `.run_cells()`; `get_effective_n()` calls the helpers
  one by one, because its deff branch hands the cells to `get_means()`.
- I8: `.twophase_cal_weights()` and `.twophase_scalar_se()` in the variance
  and covariance two-phase cells and in `.get_analysis_weights()`.
- I9 and I10: `.design_rep_se()` and `.nonprob_rep_all_na()` in the
  variance and covariance replicate cells.
- A6: `.score_cell_early()`, in place of two blocks in each of eight cell
  functions.
- A7: `.score_se_srs()`. Its `n_d >= 2` test was dead and is gone.
- A11: `.var_display_names()` and `.pair_plan()`, shared by `get_corr()`
  and `get_covariance()`. The wide builder reads the pair results by cell.
- A12: `.drop_non_numeric()`, each caller with its own message and class.
- A22: `.warn_pairs_once()`.
- The Taylor SE buffer of `get_variance()` and `get_covariance()` is one
  closure, `.taylor_se_buffer()`. It flushes at the same points as before,
  so a lonely-PSU abort from the variance step still names the `get_*()`
  call.

### The 0-cell case

With groups and no cell left (every group value `NA` with `na.rm = TRUE`,
or an empty domain), the long `get_corr()` and `get_covariance()` results
have `NULL` group columns, so `.survey_result$group_cols` is `NULL`.
`get_variance()` gives `character(0)` in the same case. Both functions keep
their old value through an explicit `NULL`. Two new tests pin it.

The wide `get_corr()` result still fails in this case with base R's
"subscript out of bounds" from `wide_col_vecs_list[[1L]]`. That defect is
left as it was.

### Left out

- A8 (a variance cell is a covariance pair with x = y), A17, A20, I7, I13
  and I14: not in this step.
- `.cv_col()` in `get_corr()`: its warning says "correlation", not
  "estimate".
- `.require_one_var()` in `get_variance()`: its message says "at least one
  variable".
- `.apply_display()` in `get_effective_n()`: that function applies no name
  style.

## Verification

- 1,077 calls compared old against new, results and 1,156 conditions
  (class, message, `call`, order) identical: 26 designs (Taylor, replicate,
  two-phase, nonprob with and without replicates, calibrated, domains, an
  empty domain) by 37 calls, 19 error calls on 4 designs, groups with 0, 1 and 65
  cells, wide and long, polychoric and polyserial, and lonely PSUs under
  `"fail"`, `"adjust"` and `"average"`.
- Cyclomatic complexity: `get_corr()` 113 to 19, `get_covariance()` 87 to
  13, `get_variance()` 63 to 6, `get_effective_n()` 33 to 13.
