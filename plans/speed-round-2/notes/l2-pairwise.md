# L2: pairwise functions on the shared helpers

PR: https://github.com/JDenn0514/surveycore/pull/592 (branch `refactor/pairwise-shared-helpers`, base `develop` at 62d67e04). Auto-merge (squash) is set.

## Helper placement (approved by the leader)

Five new helpers at the end of `R/analysis-helpers.R`, each with two callers:

- `.score_cell_early()`: the 4 variance cells and the 4 covariance pairs (A6).
- `.drop_non_numeric()`, `.var_display_names()`, `.pair_plan()`: `get_corr()` and `get_covariance()` (A11, A12).
- `.taylor_se_buffer()`: `.variance_cells()` and `.covariance_cells()`.

No existing function in that file changed.

## Facts for the next worker

- The 0-cell case (groups, no cell left) gives `.survey_result$group_cols = NULL` in long `get_corr()` and `get_covariance()`. `.run_cells()` gives `character(0)`, so both functions set `groups_df` to NULL explicitly. Two tests pin it.
- Wide `get_corr()` with 0 cells still fails with a base "subscript out of bounds" error. This is unchanged and not fixed.
- The Taylor SE buffer flushes every 32 columns, as before. A lonely-PSU abort from the flush keeps its `call`.
- Old-vs-new harness: 1,077 calls, 1,156 conditions, 0 differ. The harness scripts were in the worker's scratch folder and are not kept.
