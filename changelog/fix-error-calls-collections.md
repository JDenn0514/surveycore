# Changelog: fix/error-calls-collections

**Branch:** `fix/error-calls-collections`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #501

## Summary

Errors from survey collections now name the function the user called:
`as_survey_collection()`, `add_survey()`, `set_collection_id()`,
`set_collection_if_missing_var()`, or the `get_*()` function that ran over
the collection. Before, they named `.dispatch_over_collection()`,
`.validate_collection_id()`, `.validate_collection_if_missing_var()` or
`.resolve_caller_names()`.

This is the last PR for #501. A new block in
`tests/testthat/test-source-conventions.R` fails when any snapshot in
`tests/testthat/_snaps/` records an error, warning or message whose call is
an internal helper: a name that starts with `.`, alone or after
`surveycore:::`. The issue's grep missed two forms that the block catches:
a name with a digit (`.from_svydesign_phase2()`) and the `surveycore:::`
prefix. On `develop` before the four PRs the block found 175 such lines;
it finds none now.

## Release note

Errors from survey collections name the function the user called, not an
internal helper (#501). With the earlier PRs for #501, no recorded error in
the test suite names an internal helper as its call.

## Changes

- `fix(utils)`: `.validate_collection_id()`,
  `.validate_collection_if_missing_var()` and `.resolve_caller_names()` take
  `call = rlang::caller_env()`. The `survey_collection` class validator
  passes `call = NULL`, as the calibration check in the other class
  validators does.
- `fix(utils)`: every abort in `.dispatch_over_collection()` passes the
  `get_*()` frame it already held as `user_call` (#411), and so do its two
  argument checks. The dispatcher keeps the local name: a `call` formal
  after `...` would catch an argument named `call` meant for the
  `get_*()` function.
- `style`: air put `.validate_collection_if_missing_var <- function(` on a
  changed line, and lintr flags its 35-character name there. The line has a
  `# nolint next:` comment, as in #544.
- `test(utils)`: block g in `tests/testthat/test-source-conventions.R`.

## Files Modified

- `R/core-classes.R`
- `R/survey-collection.R`
- `tests/testthat/test-source-conventions.R`
- `tests/testthat/_snaps/analysis-covariance.md`
- `tests/testthat/_snaps/analysis-variance-collection.md`
- `tests/testthat/_snaps/survey-collection-dispatch.md`
- `tests/testthat/_snaps/survey-collection.md`
- `changelog/fix-error-calls-collections.md`

## Snapshots changed

15 snapshots, the call line only: 5 `get_means()`, 4 `get_variance()`,
3 `get_covariance()` and 3 `as_survey_collection()`.
