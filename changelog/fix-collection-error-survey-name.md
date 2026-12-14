# Changelog: fix/collection-error-survey-name

**Branch:** `fix/collection-error-survey-name`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #411

## Summary

Fixes #411. When an analysis function ran on a `survey_collection`, an error
from one member survey did not say which survey raised it. Its call was the
internal `fn(collection@surveys[[nm]], ...)` from
`.dispatch_over_collection()`.

`.dispatch_over_collection()` now raises every error from a member's call
again, with these properties. The user chose each one:

- Every error is wrapped, not only `surveycore_error_*` classes.
- The new condition keeps the original classes, so `expect_error(class = )`
  still matches. No collection class is added.
- The original condition is the `parent`. Its internal call is removed, so
  the message reads "Caused by error:".
- The message adds `"i" = "In survey {.val {nm}}."`.
- The call is the user's `get_*()` function.

`surveycore_error_variable_not_found` keeps its own handling with
`.if_missing_var`, as before. Warnings from a member pass through and are not
caught.

`conditionMessage()` of the new condition includes the parent's message, so a
test that matches the original text with `regexp` still passes.

## Files Modified

- `R/survey-collection.R` — `.dispatch_over_collection()` wraps each member
  call in `withCallingHandlers()`. Its error handler skips
  `surveycore_error_variable_not_found` and raises any other error again. A
  calling handler is used because a second `tryCatch()` handler would also
  catch the `surveycore_error_collection_missing_var` error that the missing
  variable handler raises.
- `tests/testthat/test-survey-collection-dispatch.R` — six blocks: the class
  and survey name, the call, the parent, a base R error, a warning that is not
  caught, and a snapshot.
- `tests/testthat/_snaps/analysis-corr-latent.md` — the PC-7 collection
  snapshot now reads `Error in get_corr()`, `In survey "w2"` and
  `Caused by error:`, in place of `Error in .corr_latent_pair()`. The message
  body is unchanged. Reviewed and accepted.

## Changes

- An error from one survey in a `survey_collection` now names that survey and
  the analysis function the user called. The error keeps its class.
