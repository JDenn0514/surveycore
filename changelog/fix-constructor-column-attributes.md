# Changelog: fix/constructor-column-attributes

**Branch:** `fix/constructor-column-attributes`
**Issues:** #425
**Status:** Complete
**Date:** 2026-12-14

## Summary

Closes #425. `as_survey()`, `as_survey_replicate()` and
`as_survey_nonprob()` copy each column's `higher_is`, `reverse_coded` and
`sata` attribute into the metadata property of the same name, then remove
the attribute from the column. Before, a design built from a data frame
marked with `set_higher_is()`, `set_reverse_coded()` or `set_sata()` had no
direction, no reverse-coded flag and no SATA flag, and the attribute stayed
on the column. `as_survey_twophase()` and `as_survey_collection()` take
built designs, so they keep the flags those designs hold.

## Release note

- `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` now copy
  the `higher_is`, `reverse_coded` and `sata` column attributes, which
  `set_higher_is()`, `set_reverse_coded()` and `set_sata()` write on a data
  frame, into the design's metadata, and remove them from the column. An
  invalid value is not copied and raises
  `surveycore_warning_column_attr_dropped` (#425).

## Decisions confirmed before code

The issue's open questions take the answer of #386 (the `surveytidy_recode`
attribute), so the two paths behave the same.

| # | Question | Decision |
|---|---|---|
| a | An invalid value | Not copied. One warning, `surveycore_warning_column_attr_dropped` (CA-1), names every refused attribute as `column (attribute)`. No existing class fits: `surveycore_warning_transformation_dropped` names the `surveytidy_recode` record in its message. |
| b | Remove the attribute after the copy | Yes, as #386 does. An invalid value is removed too. Other column attributes, such as `label`, stay. |
| c | What is valid | `higher_is`: `"better"`, `"worse"` or `"neutral"` (#387). `reverse_coded` and `sata`: a single `TRUE` or `FALSE`. |
| d | A `FALSE` flag | Valid, not copied, no warning. An absent key already means "not reverse-coded" or "not SATA", and the setters store no `FALSE`. |

## Files Modified

| File | Change |
|---|---|
| `R/utils.R` | `.promote_column_flags()`, called by `.metadata_from_data()`; `.remove_transformation_attrs()` becomes `.remove_promoted_attrs()` and removes the three flags too |
| `R/core-constructors.R` | the three constructors call `.remove_promoted_attrs()`; `@return` text |
| `man/` | regenerated |
| `plans/error-messages.md` | CA-1 and its coverage row |
| `tests/testthat/test-constructor-column-flags.R` | new |
| `tests/testthat/_snaps/constructor-column-flags.md` | new |

## Changes

- Copy each column's `higher_is`, `reverse_coded` and `sata` attribute into
  the metadata in `as_survey()`, `as_survey_replicate()` and
  `as_survey_nonprob()`, through `.metadata_from_data()`
- Remove the three attributes from the column after the copy
- Drop an invalid value with the warning
  `surveycore_warning_column_attr_dropped` (CA-1)
