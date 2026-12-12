# Changelog: fix/twophase-weight-check

**Branch:** `fix/twophase-weight-check`
**Status:** Complete
**Date:** 2026-12-12

## Summary

Fixes #414. The `survey_twophase` class validator checked no weight, and
`as_survey_twophase()` checked no `probs2` value. An `Inf` or a non-positive
phase 1 weight written into a two-phase design gave `NaN` estimates. A
`probs2` of 0 gave a phase 2 weight of `Inf` and `NaN` estimates. A negative
`probs2` gave a finite, wrong estimate with no condition.

The `survey_twophase` validator now checks the phase 1 weight column with the
same checks as the `survey_taylor` validator. A non-numeric column raises
`surveycore_error_weights_not_numeric`, a value of 0 or less (including
`-Inf`) raises `surveycore_error_weights_nonpositive`, and `Inf` raises
`surveycore_error_weights_nonfinite`. An `NA` or `NaN` phase 1 weight is still
accepted as a missing weight.

`as_survey_twophase()` and the `survey_twophase` validator now refuse a bad
`probs2` column with the new class `surveycore_error_probs2_invalid`. The
message names the `probs2` column. The column must be numeric, and in phase 2
rows every value must be finite and greater than 0. `NA`, `NaN`, `Inf`, 0 and
negative values are refused. A value above 1 is still accepted, because
`survey` 4.5 `twophase()` and `as_survey(probs = )` accept it. Phase 1-only
rows are not checked, because the variance code sets them to 1.

### Behaviour change

A two-phase design with an `NA` `probs2` in a phase 2 row used to build, and
then `get_means()` and `get_totals()` stopped with the unclassed base R error
"missing value where TRUE/FALSE needed". `as_survey_twophase()` now refuses
it with `surveycore_error_probs2_invalid`. `survey` 4.5 also stops on it.

A design saved with a bad phase 1 weight or `probs2` before this change and
read back with `readRDS()` is not checked, because `readRDS()` does not run
the validators.

Builds on #402 (PR #415), which adds `.validate_weights_finite()`.

## Files Modified

- `R/utils.R` — adds `.validate_probs2()`.
- `R/core-classes.R` — the `survey_twophase` validator checks the phase 1 weight (rows 32, 33, IW-1) and calls `.validate_probs2()`.
- `R/core-constructors.R` — `as_survey_twophase()` calls `.validate_probs2()` after `probs2` is resolved.
- `plans/error-messages.md` — adds row TP-4.
- `tests/testthat/test-s7-classes.R` — the validator refuses an `Inf`, negative, `-Inf` or non-numeric phase 1 weight and each bad `probs2` value, including writes to `@data` and `@variables`; `NA` and `NaN` weights, a `probs2` above 1 and bad values in phase 1-only rows pass.
- `tests/testthat/test-constructors.R`, `tests/testthat/_snaps/constructors.md` — `as_survey_twophase()` refuses each bad `probs2` value; a `probs2` above 1 and a 0 in a phase 1-only row build, and the second gives a finite mean.

## Changes

- Check the phase 1 weight in the `survey_twophase` validator.
- Refuse a non-numeric `probs2` column, and an `NA`, `NaN`, `Inf`, 0 or negative `probs2` in a phase 2 row, with `surveycore_error_probs2_invalid`.
