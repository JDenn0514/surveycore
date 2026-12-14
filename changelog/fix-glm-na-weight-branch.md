# Changelog: fix/glm-na-weight-branch

**Branch:** `fix/glm-na-weight-branch`
**Status:** Complete
**Date:** 2026-12-13
**Issue:** #418 (follow-up from #417 and issue #413)

## Summary

`survey_glm()` no longer carries the NA-weight message for a design that is
not two-phase. Since #417, that case cannot reach the "Check for NA weights"
block in Step 3 of the fit:

- `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` refuse an
  `NA` main weight, or drop its rows, through `na_weights`.
- `.check_unsupported_class()` refuses an `NA` main weight that was written
  into `@data` after construction. It runs before Step 3.

The block now has one message, for the calibrated weights of a two-phase
design, and a comment that says why.

## Files Modified

- `R/glm.R` — the `else` branch of `msg_na_x` and the `msg_na_x` variable
  are removed. The `wt_var` lookup stays: the non-positive-weight warning
  in the next block still uses it.

## Changes

- Remove the unreachable NA-weight message for designs that are not
  two-phase. No behaviour changes.

## Release note

None. No user-visible behaviour changes.

## Verification

- `test-glm.R` P2-11 still passes with its stored snapshot unchanged. The
  snapshot shows the error from `.check_unsupported_class()`
  (`Column wt has 1 missing weight`), not the removed message, so the user
  never saw the removed message.
