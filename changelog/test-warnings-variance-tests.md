# Changelog: test/warnings-variance-tests

**Branch:** `test/warnings-variance-tests`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Part of #374. Five test files raised 17 AAPOR small-cell warnings
(`surveycore_warning_small_cell`) that no test asserted:

- `test-constructors.R` (7): the `survey_nonprob` blocks that call
  `get_means()` and `get_totals()` on 3- to 10-row data frames
- `test-variance-srs.R` (4): the SRS structure and `na.rm` blocks on
  small data frames
- `test-variance-taylor.R` (3): two `survey` oracle blocks and the census
  FPC block, on small data frames
- `test-variance-twophase.R` (2) and `test-variance-replicate.R` (1): the
  `get_corr()` blocks with a small domain

Each call is now wrapped in
`expect_warning(r <- fn(...), class = "surveycore_warning_small_cell")`.
The fixtures are unchanged, so every block asserts what it asserted before.
The warning is surveycore's own, so the oracle rule's ban on hiding
`survey`'s conditions does not reach the two oracle blocks.

`test-variance-srs.R` was not `air`-clean before this branch. Its reformat
is a separate commit with no other change. The reformat split lines such as
`N <- 500L; n <- 50L`, so lintr then read the `N <- ...` lines as changed
and flagged the name. A third commit renames that local variable to
`pop_n` in the five blocks; the comments keep `N` as math notation.

**No behaviour changes.** Five test files. Nothing under `R/` changed.

## Files Modified

- `tests/testthat/test-constructors.R`: 7 calls
- `tests/testthat/test-variance-srs.R`: 4 calls, then `air format`, then
  `N` renamed to `pop_n` in five blocks
- `tests/testthat/test-variance-taylor.R`: 3 calls
- `tests/testthat/test-variance-twophase.R`: 2 calls
- `tests/testthat/test-variance-replicate.R`: 1 call
- `.claude/scripts/warning-baseline`: 44 → 27

## Changes

- test: assert the small-cell warnings in the constructor and variance
  test files
- style: `air format` on `test-variance-srs.R`
- test: rename `N` to `pop_n` in `test-variance-srs.R` for lintr

## Verification

- The five files alone, serial, `NOT_CRAN=true`: 17 warnings before, 0
  after; 1977 passes, 0 failures
- Serial full suite count: 44 before (after the seven-file PR), 27 after
