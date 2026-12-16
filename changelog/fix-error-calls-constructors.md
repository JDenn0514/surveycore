# Changelog: fix/error-calls-constructors

**Branch:** `fix/error-calls-constructors`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** Part of #501

## Summary

Errors from the constructor validators and the replicate and two-phase
conversion routes now name the exported function the user called. Before,
they named the internal helper, for example ``Error in `.validate_weights()` ``.

Each helper gains `call = rlang::caller_env()` and passes it to
`cli::cli_abort()`. A helper that another helper calls receives the call
from its caller, so the error names the exported function and not the
helper in between. The message text and the condition class do not change.

## Release note

Errors from `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()`,
`as_svydesign()` and `from_svydesign()` name that function as the call, not
an internal helper (part of #501).

## Changes

- `fix(validators)`: `.validate_weights()`, `.validate_fpc()`,
  `.validate_repweights()` and `.validate_rscales()` take `call`.
  `.validate_weights()` passes it to `.validate_weights_finite()`.
- `fix(validators)`: the default `call` of `.validate_calibration_arg()` is
  the caller's frame, not its own.
- `fix(utils)`: `.as_svydesign_replicate()`, `.from_svydesign_replicate()`,
  `.from_svydesign_twophase()` and `.from_svydesign_phase2()` take `call`.
- `fix(metadata)`: `.format_list_result()` takes `call`.

## Files Modified

- `R/calibration.R`
- `R/core-metadata.R`
- `R/core-validators.R`
- `R/methods-conversion.R`
- `tests/testthat/_snaps/calibration.md`
- `tests/testthat/_snaps/constructors.md`
- `tests/testthat/_snaps/conversion.md`
- `tests/testthat/_snaps/labelled-storage.md`
- `tests/testthat/_snaps/metadata-system.md`
- `tests/testthat/_snaps/validators.md`
- `changelog/fix-error-calls-constructors.md`

## Snapshots changed

54 snapshots, the call line only. 47 now name the exported function. Seven
call an internal helper directly through `surveycore:::` and now show
`Error:` with no call: six in `calibration.md` and one in
`metadata-system.md`.
