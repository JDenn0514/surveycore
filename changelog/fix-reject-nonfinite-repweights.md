# Changelog: fix/reject-nonfinite-repweights

**Branch:** `fix/reject-nonfinite-repweights`
**Status:** Complete
**Date:** 2026-12-10

## Summary

Refs #399. A `survey_replicate` or `survey_nonprob` design accepted `NA`,
`NaN`, `Inf` and `-Inf` replicate weights. Every later function then had to
defend against them, and `get_quantiles()` and `survey_glm()` stopped with an
unclassed base R error. `survey::svrepdesign()` refuses all four values.

The `survey_replicate` and `survey_nonprob` class validators now refuse a
non-finite replicate weight with `surveycore_error_repweights_nonfinite`. The
error names each bad column and gives the count of bad values. Because the
check is in the class validator, it runs on every route that builds or
changes a design: `as_survey_replicate()`, `as_survey_nonprob()`,
`from_svydesign()`, and a direct write to the design data.

A zero replicate weight is still valid, because a jackknife replicate sets the
dropped unit's weight to 0. An `NA` in the main weight column or in a
non-design column is still accepted, as before.

### Behaviour change

`from_svydesign()` used to copy an `NA` in a `survey` design's replicate
weight matrix into the new design. It now raises
`surveycore_error_repweights_nonfinite`.

## Files Modified

- `R/core-classes.R` — adds `.validate_repweights_finite()` and calls it from the `survey_replicate` and `survey_nonprob` validators.
- `R/core-constructors.R`, `man/as_survey_nonprob.Rd` — `@param repweights` of `as_survey_nonprob()` says the columns must be finite.
- `plans/error-messages.md` — adds row NF-1.
- `tests/testthat/test-s7-classes.R` — 14 blocks for the new check: the four values, the three routes, the message, and the values that stay valid.
- `tests/testthat/helper-cell-golden.R`, `tests/testthat/fixtures/analysis-cell-golden.rds` — remove the seven golden designs with `NA` or `Inf` replicate weights and their 15 scenarios; the other 246 stored results are unchanged.
- `tests/testthat/test-analysis-cell-equivalence.R`, `tests/testthat/_snaps/analysis-cell-equivalence.md` — the four all-replicates-`NA` error blocks reach the error through a cell whose replicate weights are all 0, or an `NA` analysis value with `na.rm = FALSE`.
- `tests/testthat/test-analysis-methods-coef-vcov.R` — the nonprob all-`NA` cell block uses an `NA` analysis value with `na.rm = FALSE`.
- `R/analysis-helpers.R`, `tests/testthat/test-analysis-helpers.R` — the `.degf()` filter for non-finite replicate columns (#400) stays, for a design saved before this check and read back with `readRDS()`. Its test writes the bad values past the validator with `attr<-`.
- `tests/testthat/test-conversion.R` — R-15 asserts that `from_svydesign()` refuses an `NA` replicate weight.

## Changes

- Refuse `NA`, `NaN`, `Inf` and `-Inf` replicate weights in the `survey_replicate` and `survey_nonprob` validators.
- Move the tests that used non-finite replicate weights to finite routes, or remove them.
