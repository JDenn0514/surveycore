# Changelog: fix/as-survey-input-checks

**Branch:** `fix/as-survey-input-checks`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #514, #516 (the `ids` part), #517, #522 (the `probs` and `fpc` part)

## Summary

`as_survey()` now refuses five inputs that `survey::svydesign()` refuses.
Before, it built three of them and refused two with an untyped error or a
class that named the wrong cause:

- `NA` in an `ids` column, at any stage: `surveycore_error_ids_na` (new).
  Before, the design built and `get_means()` returned a finite SE.
- `NA` in the `strata` column: `surveycore_error_strata_na` (the class #486
  added for `strata2`). Before, the design built with the warning
  `surveycore_warning_psu_multi_strata`.
- One distinct value in the first `ids` stage: `surveycore_error_single_psu`
  (new). Before, the design built and `get_means()` stopped with
  `surveycore_error_lonely_psu`.
- A `probs` column that is not numeric: `surveycore_error_probs_not_numeric`
  (new). Before: "non-numeric argument to binary operator", with no class.
- An `fpc` column that is not numeric: `surveycore_error_fpc_not_numeric`
  (new). Before: `surveycore_error_fpc_smaller_than_n`, which says the
  population is too small.

The `survey_taylor` validator runs the `NA` checks too, so a write to `@data`
cannot bring an `NA` `ids` or `strata` back.

## Release note

`as_survey()` refuses an `NA` in `ids` or `strata`, a design with one primary
sampling unit, and a `probs` or `fpc` column that is not numeric, as
`survey::svydesign()` does (#514, #516, #517, #522). A design that held one
of these no longer builds. The one-PSU rule is `survey`'s: a first `ids`
stage with one distinct value is refused unless `nest = TRUE` and `strata`
is given.

## Changes

- `fix(validators)`: new helpers `.validate_ids_strata_not_na()` and
  `.validate_design_col_numeric()` in `R/core-validators.R`.
- `fix(constructors)`: `as_survey()` calls both helpers and refuses one PSU.
  The numeric checks run before the probs and weights reconciliation, which
  divides by `probs` and derives weights from `fpc`.
- `fix(classes)`: the `survey_taylor` validator calls
  `.validate_ids_strata_not_na()`.
- `docs`: rows CR-1 to CR-5 in `plans/error-messages.md`.
- `test`: ten blocks in `tests/testthat/test-constructors.R` (five with
  snapshots) and three in `tests/testthat/test-s7-classes.R`.

## Files Modified

- `R/core-validators.R`
- `R/core-constructors.R`
- `R/core-classes.R`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/test-s7-classes.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-as-survey-input-checks.md`

## Decision

Match `survey::svydesign()`, measured on survey 4.5:

| Input | survey |
|---|---|
| `NA` in `ids` | "missing values in `id'" |
| `NA` in `strata` | "missing values in `strata'" |
| One distinct first-stage cluster | "Design has only one primary sampling unit" |
| Character `probs` | "invalid 'type' (character) of argument" |
| Character `fpc` | "FPC implies >100% sampling in some strata" |

The one-PSU condition is the one in `survey:::svydesign.default`:
`length(unique(ids[, 1])) == 1 && !(nest && has.strata)`. It is wider than
issue #517 proposed ("no strata"): a single cluster with strata and
`nest = FALSE` is refused too, as `survey` does. With `nest = TRUE` and
strata, the design builds, as in `survey`.

`as_survey_replicate()` and `as_survey_nonprob()` take no `ids` or `strata`,
so #514's question about them needs no change.

## Existing tests changed

None. The fast suite and the full suite pass with no edit to an existing
test.

## Not changed

- `NA` in `ids2` on a phase 2 row, and `fpc2` that is not numeric: the
  two-phase half of #516 and #522, in the next PR.
- The `survey_taylor` validator does not refuse one PSU: the rule is about
  the design as built, not about one write.
