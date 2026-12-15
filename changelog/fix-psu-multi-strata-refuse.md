# Changelog: fix/psu-multi-strata-refuse

**Branch:** `fix/psu-multi-strata-refuse`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #518

## Summary

`as_survey()` and the `survey_taylor` validator now refuse a first-stage
PSU id that appears in more than one stratum when `nest = FALSE`, with the
new class `surveycore_error_psu_multi_strata` (row 35).
`survey::svydesign()` refuses the same design: "Clusters not nested in
strata at top level; you may want nest=TRUE."

This is a behaviour change. Before, such a design built with the warning
`surveycore_warning_psu_multi_strata`. That warning is no longer raised.

The check in `as_survey()` runs after the one-PSU check (row CR-3), as in
`survey::svydesign()`. A design with one PSU that crosses strata gets the
one-PSU error, as `survey` gives.

## Release note

`as_survey()` refuses PSU ids that repeat across strata when
`nest = FALSE`, as `survey::svydesign()` does, with
`surveycore_error_psu_multi_strata` (#518). Such a design built with a
warning before; it now stops. Set `nest = TRUE` when PSU ids restart within
each stratum. The warning `surveycore_warning_psu_multi_strata` is no longer
raised.

## Changes

- `fix(constructors)`: `.validate_psu_strata()` aborts in place of the
  warning and takes `nest`. `as_survey()` calls it after the one-PSU check;
  the `survey_taylor` validator calls it in place of its inline warning.
- `docs`: row 35 of `plans/error-messages.md` is now the error. The
  `gss_2024` example in `survey_data()` (`R/utils.R`) and the two GSS and
  two ANES designs in the "Creating survey objects" vignette add
  `nest = TRUE`. GSS and ANES number their PSUs again in each stratum, so
  these designs stopped without it.

## Files Modified

- `R/core-validators.R`
- `R/core-classes.R`
- `R/core-constructors.R`
- `R/utils.R` (a comment and an example)
- `man/survey_data.Rd`
- `vignettes/creating-survey-objects.Rmd`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/test-validators.R`
- `tests/testthat/test-s7-classes.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-psu-multi-strata-refuse.md`

## Decision

Maintainer decision on issue #518 (2026-12-15): option 1, refuse as
`survey` does, with the new class `surveycore_error_psu_multi_strata`, and
remove the warning.

## Existing tests changed

- `test-constructors.R`: "as_survey() warns for PSU appearing in multiple
  strata (not nest)" became "as_survey() refuses a PSU in two strata with
  nest = FALSE (#518)", with a snapshot. "as_survey() does NOT warn for PSU
  in multiple strata when nest = TRUE" became "as_survey() accepts a PSU in
  two strata with nest = TRUE".
- `test-validators.R`: the five `.validate_psu_strata()` blocks pass the new
  `nest` argument. "warns when PSU appears in multiple strata" became
  "errors when a PSU is in two strata". "still returns TRUE after warning"
  became "returns TRUE with nest = TRUE".
- `test-s7-classes.R`: "survey_taylor validator: warning 35" became
  "error 35" and asserts the error class.
