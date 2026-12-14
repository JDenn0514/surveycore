# Changelog: test/warnings-domain-tests

**Branch:** `test/warnings-domain-tests`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Part of #374. Seven analysis test files raised 29 warnings that no test
asserted. 26 were AAPOR small-cell warnings
(`surveycore_warning_small_cell`) from small fixtures: the two-group NA
blocks that every analysis file shares, the one-row domain blocks, and a
few blocks on 3- to 10-row data frames. Each call is now wrapped in
`expect_warning(r <- fn(...), class = "surveycore_warning_small_cell")`.

The other three:

- `test-analysis-means.R`, "domain SE is not smaller than physical subset
  SE": the physical subset holds one stratum, so `as_survey()` raises
  `surveycore_warning_single_stratum`. The block needs that subset, so the
  constructor call now asserts the warning.
- `test-analysis-covariance.R`, "diagonal=TRUE with all-NA variable":
  `get_covariance()` warns once for each all-NA pair, and the block asserted
  only the first. It now asserts both.
- `test-analysis-variance.R`, "fires variance_all_na under listwise":
  `get_variance()` warns once for each all-NA variable, and the block
  asserted only the first. It now asserts both.

Two blocks already asserted an insufficient-n warning and let a small-cell
warning escape beside it. They now assert both.

The fixtures are unchanged, so every block asserts what it asserted before.

**No behaviour changes.** Seven test files. Nothing under `R/` changed.

## Files Modified

- `tests/testthat/test-analysis-means.R`: 11 calls
- `tests/testthat/test-analysis-totals.R`: 6 calls
- `tests/testthat/test-analysis-ratios.R`: 3 calls
- `tests/testthat/test-analysis-corr.R`: 3 calls
- `tests/testthat/test-analysis-quantiles.R`: 2 calls
- `tests/testthat/test-analysis-covariance.R`: 2 calls
- `tests/testthat/test-analysis-variance.R`: 2 calls
- `.claude/scripts/warning-baseline`: 73 → 44

## Changes

- test: assert the small-cell, single-stratum and all-NA warnings in seven
  analysis test files

## Verification

- The seven files alone, serial, `NOT_CRAN=true`: 29 warnings before, 0
  after; 1645 passes, 0 failures
- Serial full suite count: 73 before (after #444), 44 after
