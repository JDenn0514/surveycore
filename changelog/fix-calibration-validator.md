# Changelog: fix/calibration-validator-491

**Branch:** `fix/calibration-validator-491`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #491

## Summary

A direct write to `@calibration` on a `survey_taylor` or `survey_replicate`
design now runs the same shape checks that `as_survey()` and
`as_survey_replicate()` run on the `calibration` argument. A bad value fails
at the assignment with `surveycore_error_calibration_not_list` or
`surveycore_error_caldata_invalid_element`. Before this change the write was
accepted, and the value failed later at variance time with an error that did
not name the cause.

## Which fix, and why

The issue offered two routes. This PR uses route 1: both class validators
call `.validate_calibration_arg()`. Route 2, a property validator, would
work as well, because the row-count check is skipped on either route (see
below). Route 1 keeps every write-time check of the class in one validator,
next to the row-count and design-column checks that already raise classed
cli errors, and leaves the property definitions unchanged.

## The row-count check stays in the constructors

The class validators pass `nrow_data = NULL`, which skips the check that
each element's `w` has one value per row of `@data`. These paths remove
rows from `@data` and keep `@calibration`:

- surveytidy `subset.survey_base()` (`R/filter.R`)
- surveytidy `distinct.survey_base()` (`R/distinct.R`)
- surveytidy `slice_*()` (`R/slice.R`)
- surveytidy physical joins (`R/joins.R`, the `x@data <- result` writes)
- a direct `design@data <- design@data[rows, ]` in surveycore's own tests
  (`tests/testthat/test-glm-numerical.R`, "survey_glm() refuses a calibrated
  design with rows removed")

With the row-count check on every write, each of these would fail at the
write. The variance code already reports that mismatch with
`surveycore_error_caldata_projection_dimension_mismatch`.

## Effect on surveywts

surveywts (JDenn0514/surveywts#156) writes its 12-field calibration
provenance list into `@calibration` on a `survey_taylor` design. After this
change that write fails at once with
`surveycore_error_caldata_invalid_element`. surveywts must stop writing the
provenance list into `@calibration` on `survey_taylor` and
`survey_replicate` designs. It can write a list of `as_caldata()` objects
there, or keep the provenance elsewhere. `survey_nonprob` is unchanged: its
`@calibration` still holds the provenance object by design.

## Files Modified

- `R/calibration.R` — `.validate_calibration_arg()` gains `nrow_data = NULL`
  (skips the length check) and `call` (the class validators pass `NULL`).
  The default `call` keeps the existing error header, so the stored
  snapshots do not change.
- `R/core-classes.R` — the `survey_taylor` and `survey_replicate` validators
  call `.validate_calibration_arg(self@calibration, call = NULL)`.
- `tests/testthat/test-s7-classes.R` — eleven blocks: the provenance-like
  list, a bare `as_caldata()` value, a non-list and a list with a `NULL`
  element are refused; `NULL`, `list()` and `list(as_caldata())` are
  accepted; a refused write leaves the stored value unchanged; a write that
  leaves `w` longer than `@data` is accepted; `survey_nonprob` still
  accepts the provenance-like list.

## Release note

- Writing an invalid value to `@calibration` on a `survey_taylor` or
  `survey_replicate` design now fails at the assignment with
  `surveycore_error_calibration_not_list` or
  `surveycore_error_caldata_invalid_element`. Before, the value was accepted
  and the analysis functions failed later. Code that stores other data in
  `@calibration` on these classes, such as the surveywts calibration
  provenance list, must change (#491).

## Verification

- With `.validate_calibration_arg()` stubbed out, the seven rejection blocks
  fail and the four acceptance blocks pass.
- Full suite through `run-gates.sh --tests` (R 4.6.1, Windows): 0 failures,
  13,896 expectations. No stored snapshot changed.
