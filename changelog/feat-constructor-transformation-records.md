# Changelog: feat/constructor-transformation-records

**Branch:** `feature/constructor-transformation-records`
**Issues:** #386
**Status:** Complete
**Date:** 2026-12-13

## Summary

Closes #386. `as_survey()`, `as_survey_replicate()` and
`as_survey_nonprob()` copy each column's `surveytidy_recode` attribute into
`@metadata@transformations`, then remove the attribute from the column.
Before, a design built from a tibble recoded with surveytidy had an empty
`@transformations`. `as_survey_twophase()` and `as_survey_collection()` take
built designs, so they keep the records those designs hold.

## Release note

- `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` now copy
  the transformation record that a surveytidy recode function leaves on a
  data frame column (the `surveytidy_recode` attribute) into the design's
  metadata, and remove the attribute from the column. A malformed record is
  not copied and raises `surveycore_warning_transformation_dropped` (#386).

## Decisions confirmed before code

| # | Question | Decision |
|---|---|---|
| a | Which attribute to read | `surveytidy_recode`, the name surveytidy 0.6.2 writes. surveycore documents the format (under `transformations` in `survey_metadata()`): `fn`, `source_cols`, `expr`, `output_type`, `description`. Only `fn` is required. A missing `source_cols` is read from the older field `var`, a missing `expr` is the column name, and a missing `output_type` comes from the column. |
| b | A malformed record | Not copied. One warning, `surveycore_warning_transformation_dropped` (TR-1), names every refused column. The attribute is still removed. |
| c | Remove the attribute after the copy | Yes, as the issue proposes. Other column attributes stay. |

The issue said `as_survey_nonprob()` does not call
`.promote_weighting_history()`. That was fixed before 1.2.0. The three
constructors now call one helper, `.metadata_from_data()`, so they read the
same attributes.

**Known limit:** surveytidy 0.6.2 does not write `expr`, so a record built
on a tibble holds the column name in `expr`, not the call. When surveytidy
writes `expr`, the constructor copies it.

## Files Modified

| File | Change |
|---|---|
| `R/utils.R` | `.metadata_from_data()`, `.promote_transformations()`, `.as_transformation_record()`, `.is_one_string()`, `.remove_transformation_attrs()` |
| `R/core-constructors.R` | the three constructors call `.metadata_from_data()` and `.remove_transformation_attrs()`; `@return` text |
| `R/core-classes.R` | `transformations` documents the record format and the attribute |
| `man/` | regenerated |
| `plans/error-messages.md` | TR-1 and its coverage row |
| `tests/testthat/test-constructor-transformations.R` | new |
| `tests/testthat/_snaps/constructor-transformations.md` | new |

## Changes

- Copy each column's `surveytidy_recode` record into `@transformations` in
  `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()`, through
  one shared helper, `.metadata_from_data()`
- Remove the attribute from the column after the copy
- Drop a malformed record with the warning
  `surveycore_warning_transformation_dropped` (TR-1)
- Document the record format under `transformations` in `survey_metadata()`
