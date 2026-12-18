# Changelog: refactor/l1-cell-skeleton

**Branch:** `refactor/l1-cell-skeleton`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code health only: no change in output, in conditions or in the exported
API. The five cell functions (`get_means()`, `get_totals()`, `get_freqs()`,
`get_ratios()`, `get_quantiles()`) and their cell helpers now share the
blocks they had copied word for word. Step L1 of the last code-health pass
(findings I6, I8, I9, I10 and I11 of `plans/code-health-round-2.md`, plus
what was left of the shared `get_*()` skeleton).

New helpers in `R/analysis-helpers.R`:

- `.require_one_var(x_names, fn, call)`: the "requires exactly one
  variable" abort of `get_means()`, `get_totals()` and `get_quantiles()`
  (I6). The other wordings, in `get_ratios()` and elsewhere, stay.
- `.twophase_cal_weights(design, subset)` and
  `.twophase_scalar_se(influence, design, dropped, call)`: the two-phase
  weight `w_ph1 / pi2` and the scalar two-phase SE of the means, totals,
  freqs and quantiles cells (I8).
- `.rep_rscales(vars, n_rep)` and `.design_rep_se(design, thetas, coef, call)`:
  the replicate SE from the design's scale, rscales and mse (I9), in the
  means, totals, freqs and ratios cells, plus the two `rscales` defaults of
  the joint vcov and the cell engine.
- `.nonprob_rep_all_na(design, thetas)`: the survey_nonprob replicate NA
  gate of the means, totals and freqs cells (I10). The ratios cell never had
  the gate and still has none.
- `.check_all_na_levels(x_domain, name, na.rm, warn_class, call)` and
  `.warn_all_na_levels(name, warn_class)`: the categorical all-NA abort and
  the "Returning 0 rows" warning of `get_totals()` and `get_freqs()` (I11).
  Each function keeps its own warning class. `.warn_all_na_freqs()` is gone.
- `.cv_col(se, estimate)`: the cv column and its warning, shared by
  `.add_variance_cols()` and `get_quantiles()`.
- `.add_count_cols()`, `.attach_cell_inference()` and `.apply_display()`:
  the n / n_weighted columns, the vcov and confint inputs, and the decimals
  and name-style step at the end of the `get_*()` functions.

New helpers in the function files: `.resolve_totals_x()` (totals),
`.check_probs()`, `.quantile_variance_cols()` and
`.store_quantile_inference()` (quantiles).

Every abort keeps its class, its text and its `call` (the `get_*()` frame).
`get_freqs()` read the two-phase variance with `[1L, 1L]` and the others with
`[1L]`; `.twophasevar()` returns a plain number, so both read the same value,
and the shared helper uses `[1L]`.

I12 needed nothing: PR #586 removed the two unused copies, and the one left
(`.taylor_mean_cell()`) has no copy in these files.

## Files Modified

- `R/analysis-helpers.R`
- `R/analysis-means.R`, `R/analysis-means-helpers.R`
- `R/analysis-totals.R`, `R/analysis-totals-helpers.R`
- `R/analysis-freqs.R`, `R/analysis-freqs-helpers.R`
- `R/analysis-ratios.R`, `R/analysis-ratios-helpers.R`
- `R/analysis-quantiles.R`, `R/analysis-quantiles-helpers.R`
- `tests/testthat/test-analysis-helpers.R`

## Changes

- refactor(analysis): share the two-phase and replicate variance helpers of
  the cell functions

## Checks

- Old against new on 9,207 calls of the five functions (Taylor, replicate,
  two-phase approx and full, nonprob with and without replicates,
  calibrated, lonely-PSU options, domains, groups, `na.rm` both ways, all-NA
  and categorical inputs, display options, error paths): results and every
  condition (class, message, call) identical.
- No `_snaps/` change. New tests in `tests/testthat/test-analysis-helpers.R`
  pin the text and `call` of the moved aborts and warnings.
- Timing (`make_big(1e5, n_rep = 80)`, Taylor `get_means()` ungrouped and
  with 24 groups, replicate `get_ratios()` with 24 groups, Taylor
  `get_freqs()` with 4 groups, replicate `get_quantiles()` with 4 groups,
  and Taylor `get_means()` on 1,000 rows): no case slower. In one process
  with old and new calls alternating, the new code was faster in 151 to 158
  of 300 pairs on the three 1e5 cases checked, and in 1,598 of 3,000 runs on
  the 1,000-row case. Separate processes (6 rounds of 25) differ by up to
  6% in either direction, about the spread between two old rounds.

Cyclomatic complexity (`cyclocomp::cyclocomp()`), before and after:

| Function | Before | After |
|---|---|---|
| `get_quantiles` | 27 | 4 |
| `get_totals` | 18 | 10 |
| `get_means` | 12 | 9 |
| `get_freqs` | 11 | 6 |
| `get_ratios` | 7 | 5 |
| `.add_variance_cols` | 16 | 15 |
| `.freq_cells_by_cell` | 20 | 16 |
| `.replicate_total_cell` | 12 | 11 |
| `.twophase_total_cell` | 10 | 9 |
| `.replicate_mean_cell` | 8 | 7 |
| `.replicate_freq_cell` | 8 | 7 |
| `.twophase_mean_cell` | 6 | 5 |
| `.twophase_freq_cell` | 6 | 5 |
| `.replicate_ratio_cell` | 6 | 5 |
| `.expand_level_indicators` | 5 | 1 |
| `.joint_vcov` | 8 | 7 |
| `.cell_engine_rep_se` | 5 | 4 |
| `.get_quantile_weights` | 2 | 2 |

The largest new helpers are `.check_probs()` (11), `.quantile_variance_cols()`
(9) and `.resolve_totals_x()` (7); the others score 1 or 2, and
`.check_all_na_levels()` 5.
