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
- `tests/testthat/test-glm.R` — one new block covers the two-phase message.
  `.check_unsupported_class()` also refuses an NA phase-1 weight, so the
  block writes an NA into the phase-2 probability column after
  construction. The calibrated weight `w1 / pi2` is then NA for that row.
- `tests/testthat/_snaps/glm.md` — the new block's snapshot.

## Changes

- Remove the unreachable NA-weight message for designs that are not
  two-phase. No behaviour changes.
- Cover the two-phase NA-weight message, which no test reached before.

## Release note

None. No user-visible behaviour changes.

## Verification

- `test-glm.R` P2-11 still passes with its stored snapshot unchanged. The
  snapshot shows the error from `.check_unsupported_class()`
  (`Column wt has 1 missing weight`), not the removed message, so the user
  never saw the removed message.
- The new two-phase block passes with `expect_error(class = )` and a stored
  snapshot that shows `Calibrated weights contain 1 NA value(s).`
- `devtools::test(filter = "^glm$")`: 0 failures, 2 warnings, the same as
  before the new block.
- Full suite (`devtools::test()`, R 4.6.1, Windows, before the new block):
  0 failures, 106 warnings.
