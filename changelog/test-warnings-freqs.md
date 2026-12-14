# Changelog: test/warnings-freqs

**Branch:** `test/warnings-freqs`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Part of #374. `tests/testthat/test-analysis-freqs.R` raised 28 AAPOR
small-cell warnings (`surveycore_warning_small_cell`) that no test asserted.
Each came from a `get_freqs()` call on a small fixture: the haven-label
blocks, the NA-group blocks, the four NA-group oracle blocks, the
two-phase, FPC and nest blocks, and two nonprob blocks.

Each call is now wrapped in
`expect_warning(r <- get_freqs(...), class = "surveycore_warning_small_cell")`.
The fixtures are unchanged, so every block asserts what it asserted before,
and each block now also asserts the small-cell warning.

**No behaviour changes.** One test file. Nothing under `R/` changed.

## Files Modified

- `tests/testthat/test-analysis-freqs.R`: 28 `get_freqs()` calls in 25
  blocks wrapped in `expect_warning(class = )`
- `.claude/scripts/warning-baseline`: 101 → 73

## Changes

- test: assert the small-cell warnings in the `get_freqs()` tests

## Verification

- Serial full suite (`TESTTHAT_PARALLEL=false`, `NOT_CRAN=true`) on
  Windows 11, R 4.6.1, at `14938c1`: 101 warnings before
- `test-analysis-freqs.R` alone: 28 warnings before, 0 after; 447 passes,
  0 failures
