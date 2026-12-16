# Changelog: refactor/dead-code-559

**Branch:** `refactor/dead-code-559`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Removes code that #559 left dead, and some older dead code in the same
functions. No result moves.

- `.vcov_pair_taylor()` built the cluster matrices when the caller passed
  `NULL`. Its only caller is `.corr_vcov_pair()`, and the only package
  caller of that is `get_corr()`, which builds the matrices on every Taylor
  call since #559. No test calls either helper on a Taylor design without
  them. The fallback is removed, and `mats` is now a required argument.
- The `na.rm = TRUE` default of `.vcov_pair_taylor()` was never used: its
  one caller always passes `na.rm`. It was there before #559 and is
  removed, so the required arguments come before `call`.
- `.corr_taylor_variance_latent()` took a weight vector `w` that it never
  read; it reads the weights from the design. It was there before #559 and
  is removed.
- `.build_group_cells()` returned early when no cell had a row. The steps
  after it give the same result on 0 rows. The guard was there before #559,
  in `.build_group_combos()`, and is removed.
- The comment above `.corr_taylor_variance_latent()` named the wrong file
  for `.vcov_pair_taylor()`.

The `mats = NULL` fallback in `.corr_taylor_variance_latent()` stays.
`get_corr()` always passes the matrices, but about 13 tests call
`.corr_latent_pair()` directly on a Taylor design without them. One of
those calls is in a snapshot (`_snaps/analysis-corr-latent-variance.md`),
so removing the fallback would change it.

**No behaviour changes.**

## Files Modified

- `R/variance-taylor.R`: the `.vcov_pair_taylor()` fallback and default
- `R/analysis-corr-latent.R`: the unused `w` argument and the comment
- `R/analysis-helpers.R`: the early return in `.build_group_cells()`
- `tests/testthat/test-analysis-corr-latent-variance.R`: the three direct
  calls of `.corr_taylor_variance_latent()` drop `w`

## Changes

- refactor: remove the dead cluster-matrix fallback in the Taylor
  correlation pair, and unused arguments in the correlation helpers
