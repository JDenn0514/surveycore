# Changelog: refactor/variance-shared-helpers

**Branch:** `refactor/variance-shared-helpers`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health round 2, step CH-7: the variance engines share their pair and
two-phase helpers, and six variance helpers that no code in `R/` called are
removed. No output changes. Only `R/variance-taylor.R`,
`R/variance-replicate.R`, `R/variance-twophase.R` and `R/utils.R` change in
`R/`. No function that a file outside these four calls changes its name,
arguments or return value.

No release note: users see no change.

## Files Modified

- `R/utils.R` — the pair variance helpers; the two inline copies of
  `.is_one_string()`; `.validate_phase2_fpc_strata()` split by column
- `R/variance-taylor.R` — `.svy_onestage()` calls the loop through one local
  closure; `.vcov_pair_taylor()` uses the shared pair helpers;
  `.taylor_build_inputs()`, `.taylor_mean()` and `.taylor_total()` removed
- `R/variance-replicate.R` — `.vcov_pair_replicate()` uses the shared pair
  helpers and has one all-NA return where it had two;
  `.replicate_estimate()`, `.replicate_mean()` and `.replicate_total()`
  removed
- `R/variance-twophase.R` — `.phase_columns()` and `.phase_units()` hold the
  stratum and PSU defaults; `.vcov_pair_twophase()` uses the shared pair
  helpers
- `tests/testthat/test-variance-taylor.R`,
  `tests/testthat/test-variance-taylor-onestage.R`,
  `tests/testthat/test-variance-replicate.R` — the tests of the removed
  helpers call the public functions

## Changes

B3, the pair-moment block. PR #573 put `.pair_moments()` and
`.pair_influence()` in `R/variance-taylor.R`; `.vcov_pair_replicate()` also
called `.pair_moments()`. Both move to `R/utils.R` with two new helpers:

- `.pair_domain()` — the pair mask, its row count and weight total (3
  copies before);
- `.pair_result()` — the list every `.vcov_pair_*()` returns, with an
  all-NA `sigma` by default (5 all-NA literals and 3 final lists before).

`.vcov_pair_twophase()` now computes its moments and influence with
`.pair_moments()` and `.pair_influence()`. The arithmetic is the same
expressions in the same order, on the calibrated phase 2 weights.

B16, the two-phase stratum and PSU defaults (4 copies of the stratum
default, 2 of the PSU default, plus the 2 raw-column copies in
`.twophase_phase2_var()`): `.phase_columns(data, vars)` returns the columns
as stored, with `1L` and `seq_len(n)` defaults; `.phase_units(data, vars)`
returns the character keys. `.phase2_units()` stays as a one-line wrapper.

C14: `.match_arg_typed()` and `.check_dataset_key_value()` call
`.is_one_string()`.

`.svy_onestage()`: the two identical `.svy_onestage_loop()` calls are one
local closure.

`.validate_phase2_fpc_strata()` checks each column in its own helper:
`.validate_phase2_ids()`, `.validate_phase2_strata()` and
`.validate_phase2_fpc()`. Each abort passes the caller's `call`, so the
condition call is unchanged. Every check, class and message is kept.

B15, six helpers with no caller in `R/` (checked on `develop` at `87e2a7be`
and in the cell-engine worktree, which calls only `.svy_onestage()`,
`.svy_recvar()`, `.svy_rep_var()`, `.svy_rep_vcov()` and
`.build_cluster_matrices()`). The 19 test calls move:

| Test | Old call | New call |
|---|---|---|
| `test-variance-taylor.R` Block 14, 4 blocks | `.taylor_mean()`, `.taylor_total()` | `get_means()`, `get_totals()` |
| `test-variance-taylor.R` FPC fraction, nest, ids-only, strata-only | `.taylor_mean()`, `.taylor_total()` | `get_means()`, `get_totals()` |
| `test-variance-taylor.R` 3 `[shape]`/`[semantics]` blocks | `.taylor_build_inputs()` | `.build_cluster_matrices()`, the function they tested through it |
| `test-variance-taylor-onestage.R` NA-empties-a-PSU oracle | `.taylor_mean()` | `get_means()`, same `svymean()` oracle and `tolerance = 1e-8` |
| `test-variance-replicate.R` Block 22, 4 blocks | `.replicate_mean()`, `.replicate_total()` | `get_means()`, `get_totals()`; both `expect_error(class = "surveycore_error_all_replicates_na")` kept |

The oracle assertion against `survey::svymean()` passes through
`get_means()`; its SE differs from the removed helper's in the last bits
(0.40471537002327806 against 0.40471537002327790; survey gives
0.40471537002327801). The third `[semantics]` block now asserts the
claim directly: each row's sampsize is its stratum's PSU count over all
rows, NA outcomes included.

I12 needs nothing more: the two unused copies of the calibration
df-reduction warning went with `.taylor_mean()` and `.taylor_total()`.

## Left as it was

- B4 (the two-phase 3x3 covariance), B5 (NA replicate drops), B11 and B17:
  out of scope for this step.
- `.vcov_pair_calibrated()` in `R/analysis-corr-helpers.R`, a related
  fourth pair form: outside the four files.
- `x_safe` and `y_safe` stay inline (one line each): the replicate loop
  route needs them beside the moments.

## Proof of no output change

A scratch harness ran 2,698 cases on `origin/develop` (`87e2a7be`) and on
this branch, each package installed into its own library, and compared
each with `identical()`: the value, every warning's class and message, and
for an error its class vector, message and `conditionCall()`. All 2,698 are
identical. The cases:

- `get_means()`, `get_totals()` (each with `na.rm = FALSE`), `get_corr()`,
  `get_covariance()` and `get_variance()`, ungrouped and grouped, with and
  without a domain;
- 12 Taylor designs (FPC counts and fractions, no FPC, ids only, strata
  only, weights only, `nest = FALSE`, an FPC that varies within a stratum,
  two-stage with and without FPC, a lonely-PSU stratum with and without
  FPC), five of them under all five `survey.lonely.psu` rules;
- three calibrated designs (linear, post-stratified, raking);
- all nine replicate types with `mse = TRUE` and `FALSE`, plus a design
  with an infinite outcome;
- 54 two-phase designs: three phase 1 designs, six phase 2 forms (none,
  `strata2`, `ids2`, `probs2`, `fpc2` sizes and fractions) and three
  methods, plus three lonely-PSU rules;
- direct `.svy_onestage()` calls on five inputs under six rules, 31
  `.validate_phase2_fpc_strata()` calls covering every abort, and the
  `.match_arg_typed()` and `.check_dataset_key_value()` inputs that reach
  the C14 copies.

## Timing

`make_big(1e5, n_rep = 80)` from `bench/setup.R`, each package installed
into a scratch library through `SURVEYCORE_BENCH_LIB`, 25 runs,
`filter_gc = FALSE`. Medians in ms, run base, new, base, new:

| Call | base | new | base | new |
|---|---|---|---|---|
| `get_corr()` Taylor, 3 variables | 73.1 | 78.9 | 73.1 | 75.1 |
| same, 4 groups | 151.1 | 148.9 | 162.7 | 155.7 |
| `get_corr()` replicate, 3 variables | 905.8 | 907.4 | 931.9 | 897.7 |
| same, 4 groups | 518.7 | 519.7 | 527.5 | 523.6 |
| `get_means()` Taylor, 24 groups | 235.9 | 240.4 | 233.0 | 229.9 |

A second check of ungrouped Taylor `get_corr()` with 80 runs gave base
76.5 and 72.7, new 75.7 and 77.6: no consistent difference.

## Complexity (`cyclocomp::cyclocomp()`)

| Function | Before | After |
|---|---|---|
| `.svy_onestage()` | 39 | 39 |
| `.vcov_pair_taylor()` | 10 | 9 |
| `.vcov_pair_replicate()` | 13 | 12 |
| `.vcov_pair_twophase()` | 7 | 6 |
| `.twophase_phase1_var()` | 3 | 2 |
| `.twophase_same_scale()` | 3 | 2 |
| `.twophase_full_var()` | 5 | 3 |
| `.twophase_phase2_var()` | 14 | 10 |
| `.phase2_units()` | 3 | 1 |
| `.validate_phase2_fpc_strata()` | 27 | 5 |
| `.match_arg_typed()` | 13 | 8 |
| `.check_dataset_key_value()` | 19 | 14 |
| `.pair_moments()`, `.pair_influence()` (moved) | 1, 1 | 1, 1 |
| New: `.pair_domain()`, `.pair_result()` | — | 2, 1 |
| New: `.phase_columns()`, `.phase_units()` | — | 3, 1 |
| New: `.validate_phase2_ids()`, `_strata()`, `_fpc()` | — | 6, 8, 14 |
| Removed: the six B15 helpers | 3, 2, 2, 3, 1, 1 | — |
