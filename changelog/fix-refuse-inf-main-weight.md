# Changelog: fix/refuse-inf-main-weight

**Branch:** `fix/refuse-inf-main-weight`
**Status:** Complete
**Date:** 2026-12-12

## Summary

Fixes #402. `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()`
accepted an `Inf` in the main weight column, and so did the `survey_taylor`,
`survey_replicate` and `survey_nonprob` class validators. An `Inf` weight
makes every weighted total infinite, so estimates came out `NaN` or stopped
with an unclassed base R error.

The constructors and the three class validators now refuse an `Inf` main
weight with `surveycore_error_weights_nonfinite`. The error names the column
and gives the count of `Inf` values. Because the validators run the check,
it also covers a direct write to the design data.

An `NA` or `NaN` main weight is still accepted as a missing weight, as
before. A `-Inf` weight keeps its old class:
`surveycore_error_weights_nonpositive`, or
`surveycore_error_weights_negative` in the `survey_nonprob` validator.

### Behaviour change

`as_survey(probs = )` with a probability of 0 used to build a design with an
`Inf` weight. It now raises `surveycore_error_weights_nonfinite`. The message
names the internal weight column `..surveycore_wt..`, not the `probs`
column, as the non-positive error already does for `probs = Inf`.

A design saved with an `Inf` main weight before this change and read back
with `readRDS()` is not checked, because `readRDS()` does not run the
validators.

## Files Modified

- `R/utils.R` — adds `.validate_weights_finite()`.
- `R/core-validators.R` — `.validate_weights()` calls it after the non-positive check.
- `R/core-classes.R` — the `survey_taylor`, `survey_replicate` and `survey_nonprob` validators call it after their sign checks.
- `plans/error-messages.md` — adds row IW-1.
- `tests/testthat/test-constructors.R`, `tests/testthat/_snaps/constructors.md` — the three constructors refuse `Inf`; `-Inf` keeps its class; `NaN` builds.
- `tests/testthat/test-s7-classes.R` — the three validators refuse `Inf`, including a write to the design data; `NA` and `NaN` pass.
- `tests/testthat/helper-cell-golden.R`, `tests/testthat/fixtures/analysis-cell-golden.rds` — remove the `infwt` golden design and its two scenarios; the other 244 stored results are unchanged.
- `tests/testthat/test-analysis-cell-equivalence.R` — remove the four blocks that built the `infwt` design to assert a base R error. That design can no longer be built.

## Changes

- Refuse an `Inf` main weight in `.validate_weights()` and in the `survey_taylor`, `survey_replicate` and `survey_nonprob` validators, with `surveycore_error_weights_nonfinite`.
- Remove the `infwt` golden design, its two scenarios and the four blocks that built it.
- Pin that `as_survey(probs = )` with a probability of 0 is refused as an `Inf` weight.
