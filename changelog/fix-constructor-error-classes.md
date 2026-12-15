# Changelog: fix/constructor-error-classes

**Branch:** `fix/constructor-error-classes`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #523, #524

## Summary

Two groups of constructor errors had no surveycore class. Each now has one.

- A tidy-select argument that names a column not in the data raised
  tidyselect's `vctrs_error_subscript_oob`. Now the four constructors raise
  `surveycore_error_variable_not_found`, with tidyselect's error as `parent`,
  so the message still names the missing column. This covers every
  tidy-select argument: `ids`, `probs`, `weights`, `strata` and `fpc` in
  `as_survey()`; `weights` and `repweights` in `as_survey_replicate()` and
  `as_survey_nonprob()`; `subset`, `ids2`, `strata2`, `probs2` and `fpc2` in
  `as_survey_twophase()`.
- An unknown `type` (`as_survey_replicate()`), `method`
  (`as_survey_twophase()`) or `na_weights` (`as_survey()`,
  `as_survey_replicate()`, `as_survey_nonprob()`) raised `match.arg()`'s
  untyped error. Now they raise `surveycore_error_type_invalid`,
  `surveycore_error_method_invalid` (new) and
  `surveycore_error_na_weights_invalid` (new). The message lists the valid
  values.

## Release note

The constructors raise a surveycore error class for a column name that is
not in the data (`surveycore_error_variable_not_found`), and for an unknown
`type`, `method` or `na_weights` value (`surveycore_error_type_invalid`,
`surveycore_error_method_invalid`, `surveycore_error_na_weights_invalid`)
(#523, #524). The inputs were refused before too; only the error class and
the message change. Code that caught `vctrs_error_subscript_oob` from a
constructor still can, through the error's `parent`.

## Changes

- `fix(utils)`: new helpers `.eval_select_typed()` and `.match_arg_typed()`
  in `R/utils.R`. `.resolve_single_col()` calls the first.
- `fix(constructors)`: the four constructors call the two helpers in place
  of `tidyselect::eval_select()` and `match.arg()`. Each reads its choices
  from its own formals, so the valid values stay in one place.
- `docs`: rows CR-11 to CR-14 in `plans/error-messages.md`; row 18 now names
  its class.
- `test`: nineteen blocks in `tests/testthat/test-constructors.R` (fourteen
  with snapshots).

## Files Modified

- `R/utils.R`
- `R/core-constructors.R`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-constructor-error-classes.md`

## Decision

The classes are the ones the issues propose. `type` reuses
`surveycore_error_type_invalid`, which `as_survey_nonprob()` raises for a
`type` it does not support. The zero-match classes
(`surveycore_error_weights_not_found` and the others) stay for a selection
such as `starts_with("zzz")` that names no missing column.

`.match_arg_typed()` keeps `match.arg()`'s rules: the default vector or
`NULL` gives the first choice, and a unique prefix matches, so
`type = "boot"` still gives `"bootstrap"`.

## Existing tests changed

- `tests/testthat/test-constructors.R`, "as_survey_replicate() errors when
  type is not a valid replicate method [row 18]": it matched `match.arg()`'s
  text, `regexp = "should be one of"`. It now asserts
  `class = "surveycore_error_type_invalid"`.

## Not changed

- `update_design()` and `as_survey_collection()` still let tidyselect's
  error through for a missing column. The sweep covered the four
  constructors only.
- `.resolve_tidy_select()`, which surveytidy calls, keeps its own message.
