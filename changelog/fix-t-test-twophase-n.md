# Changelog: fix/t-test-twophase-n

**Branch:** `fix/t-test-twophase-n`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #460. On a two-phase design, the `n_a` and `n_b` columns of
`get_t_test()` counted every phase-1 row in each group. The estimate, SE and
t use the phase-2 rows only. `get_pairwise()` returns the same columns
through `get_t_test()`.

`get_t_test()` now builds its row mask from `.glm_fit_domain()` (added in
#459), the rows `survey_glm()` can fit: the domain, and for a two-phase
design the phase-2 rows only. Three things read that mask, and all three now
count phase-2 rows:

- `n_a` and `n_b`
- the small-cell warning
- the empty-cell and one-level checks. A `by` level with phase-1 rows and no
  phase-2 rows now raises `surveycore_error_by_one_level` before the fit.

Other design classes do not change: there `.glm_fit_domain()` is the
domain.

## Output that moves

- `get_t_test()` and `get_pairwise()` `n_a` and `n_b` on every two-phase
  design. Parity frame (`plans/survey-parity/scripts/_harness.R`), design
  `TP_full`, `y1` by `g2`: `205 195` before, `86 88` after, which is the
  `svyglm()` model frame.
- The small-cell warning on a two-phase design reads the phase-2 count, so
  it can fire on a cell it passed before.
- Estimates, SEs, CIs, t, df and p-values do not move.

## Release note

- `get_t_test()` and `get_pairwise()`: on a two-phase design, `n_a` and
  `n_b` count the phase-2 rows the estimate uses, not all phase-1 rows
  (#460).

## Files Modified

- `R/analysis-t-test.R`: step 8 uses `.glm_fit_domain()`; roxygen for
  `n_a` and `n_b`
- `man/get_t_test.Rd`, `man/get_pairwise.Rd`
- `tests/testthat/test-analysis-t-test.R`: four blocks; the two-phase
  `get_pairwise()` block sets `min_cell_n = 0L`, because its phase-2 cells
  are under 30

## Verification

- Oracle: `n_a` and `n_b` equal the per-level counts of the `svyglm()` model
  frame on a `survey::twophase()` design with `NA` outcomes.
- Break-it: with the old mask (`.apply_domain(design)`) the four new blocks
  fail on all eight assertions.
