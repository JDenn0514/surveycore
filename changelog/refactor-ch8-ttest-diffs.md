# Changelog: refactor/ch8-ttest-diffs

**Branch:** `refactor/ch8-ttest-diffs`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health step CH-8 of round 2 (`plans/code-health-round-2.md` on
`chore/code-health-review`). `get_t_test()`, `get_pairwise()` and the
`get_diffs()` output builder are split into small helpers. No result,
column, attribute, condition class, message text or condition `call`
changes.

Findings done:

- A13: `get_t_test()` and `get_pairwise()` share `.resolve_by_factor()`
  and `.check_col_found()` in place of two copies of the `by` coercion and
  the column-not-found abort.
- A14: the two copies of the t-test column labels are one
  `.t_test_col_labels()`, which takes the `p_value` label.
- A16: the two inline rounding loops call `.apply_decimals()`.
- A21: the treatment-level row mask is `.diffs_level_mask()` and the
  reference-mean lookup in `preds_df` is `.diffs_pred_match()`, one copy
  each.
- `.build_diffs_output()` keeps its signature, because its caller is in
  `R/analysis-diffs.R`. It puts its data inputs in one list and its
  display options in another, and passes the lists to 21 new helpers.
- `get_pairwise()` raises its one-level error through
  `.abort_by_one_level()`, which gains a `call` argument.

Cyclomatic complexity (`cyclocomp`), before and after:

| Function | Before | After |
|---|---|---|
| `.build_diffs_output()` | 122 | 7 |
| `get_t_test()` | 52 | 17 |
| `get_pairwise()` | 31 | 12 |

The highest new helper scores 14 (`.t_test_check_cell()`).

The column-not-found check carried `# nocov` and a comment that called it
unreachable. `rlang::ensym()` does not evaluate the name, so
`get_t_test(d, no_such_col, by = grp2)` reaches it. The marker is gone and
four new tests pin its class and its `call`.

**No behaviour changes.** A comparison of 79 calls on `origin/develop`
and on this branch gave equal values, warnings, errors and print output.
The calls cover Taylor, replicate, two-phase, nonprob and collection
designs, `group`, `by` of four types, `na.rm` both ways, labelled columns,
both `get_diffs()` paths, and the error paths.

## Files Modified

- `R/analysis-t-test.R`: new helpers `.check_col_found()`,
  `.resolve_by_factor()`, `.t_test_check_cell()`, `.t_test_fit_cell()`,
  `.t_test_cell()`, `.t_test_empty_row()`, `.t_test_col_labels()`;
  `.abort_by_one_level()` takes `call`
- `R/analysis-diffs-helpers.R`: `.build_diffs_output()` split into the
  `.diffs_*()` helpers
- `tests/testthat/test-analysis-t-test.R`: 4 blocks for the
  column-not-found error

## Changes

- refactor: split the t-test and diffs output builders
- test: pin the class and call of the column-not-found error
