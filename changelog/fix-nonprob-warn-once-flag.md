# Changelog: fix/nonprob-warn-once-flag

**Branch:** `fix/nonprob-warn-once-flag`
**Status:** Complete
**Date:** 2026-12-07
**Issue:** #388

## Summary

Refs #388. This is PR 1 of 5. It adds the session state that a later PR
uses to raise `surveycore_warning_nonprob_srs_fallback` once per R session,
and the test helpers that re-arm the warning. No behaviour changes: nothing
reads the flag until PR 2.

The test run now starts with the warning marked as raised
(`tests/testthat/setup-nonprob-srs.R`). Each existing block that asserts one
copy of the warning calls `local_nonprob_srs_armed()` before its first
counted call. Until PR 2 the arm has no effect.

Arc base commit: `1c726d309971b4fa6b13c6c4f095c3ed5be0d919`.

## Files Modified

- `R/utils.R` — adds the `.surveycore_session` environment and `.reset_nonprob_srs_fallback()`.
- `tests/testthat/helper-nonprob-srs.R` — new; defines `local_nonprob_srs_armed()`.
- `tests/testthat/setup-nonprob-srs.R` — new; marks the warning as raised for the whole test run.
- `tests/testthat/test-analysis-cell-equivalence.R` — the two golden loop helpers arm before each scenario call.
- `tests/testthat/test-glm.R` — three blocks arm; the "exactly once" block counts with `expect_warning_count()`.
- `tests/testthat/test-conversion.R` — five blocks arm.
- `tests/testthat/test-nonprob-bootstrap-variance.R` — two blocks arm.

## Changes

- Add the session flag and its reset function, with no reader yet.
- Add the test helper and setup file, and arm the existing count-1 blocks.

## Verification

Full suite under covr (`NOT_CRAN=true`): 0 failures, 326 warnings, 16,720
passing, coverage 96.32%. The base gives 326 warnings, 16,719 passing and
96.32%.
