# Changelog: fix/weights-probs-both

**Branch:** `fix/weights-probs-both`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #519

## Summary

`as_survey()` now refuses `weights` and `probs` given together, whatever
their values, with `surveycore_error_weights_probs_both` (row 56).
`survey::svydesign()` refuses the same call: "Can't specify both sampling
weights and probabilities".

This is a behaviour change. Before, a pair with `weights == 1 / probs` built
the design, with the message `surveycore_inform_probs_weights_consistent`. A
pair that disagreed was refused with
`surveycore_error_probs_weights_conflict`. Both classes are retired (rows 5
and 6). The check runs before any column is read, so `na_weights` no longer
acts on such a call.

## Release note

`as_survey()` refuses `weights` and `probs` given together, as
`survey::svydesign()` does, with `surveycore_error_weights_probs_both`
(#519). A call that gave both with consistent values built a design before;
it now stops. Supply one of the two. The classes
`surveycore_error_probs_weights_conflict` and
`surveycore_inform_probs_weights_consistent` are no longer raised.

## Changes

- `fix(constructors)`: `as_survey()` refuses the pair at the start and loses
  the consistency branch.
- `docs`: `@param probs` and the `na_weights` section of `as_survey()` (also
  inherited by `as_survey_replicate()` and `as_survey_nonprob()`); rows 5
  and 6 retired and row 56 moved to `as_survey()` in
  `plans/error-messages.md`.

## Files Modified

- `R/core-constructors.R`
- `man/as_survey.Rd`
- `man/as_survey_replicate.Rd`
- `man/as_survey_nonprob.Rd`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-weights-probs-both.md`

## Decision

Maintainer decision on issue #519 (2026-12-15): option 1, refuse both
arguments together, as `survey` does, reuse
`surveycore_error_weights_probs_both`, and retire
`surveycore_error_probs_weights_conflict`.

## Existing tests changed

All three in `tests/testthat/test-constructors.R`:

- "as_survey() uses weights when both probs and weights are consistent": the
  pair it built is now refused. It became "as_survey() refuses weights and
  probs that agree [row 56]", with a snapshot.
- "as_survey() errors when probs and weights are inconsistent [row 5]": it
  now asserts `surveycore_error_weights_probs_both`. Its snapshot was removed;
  the row 56 block above holds the message.
- "na_weights drops a missing weight before the probs check": the pair is now
  refused before `na_weights` reads a row. It became "as_survey() refuses
  weights and probs before na_weights acts", for all three `na_weights`
  values.
