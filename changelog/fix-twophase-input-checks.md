# Changelog: fix/twophase-input-checks

**Branch:** `fix/twophase-input-checks`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #516 (the `ids2` part), #520, #521, #522 (the `fpc2` part)

## Summary

`as_survey_twophase()` now refuses six inputs that `survey::twophase()`
refuses. Before, it built every one of them:

- `NA` in `ids2` on a phase 2 row: `surveycore_error_ids_na`.
- A `strata2` value that phase 1 rows hold and no phase 2 row holds:
  `surveycore_error_phase2_stratum_empty` (new). The phase 1 rows in that
  stratum had no phase 2 row to represent them.
- A zero or negative `fpc2` on a phase 2 row:
  `surveycore_error_fpc_nonpositive`. Before #511, both built, and a zero gave
  an `NaN` SE. Since #511 a mix with population sizes gave
  `surveycore_error_fpc_ambiguous`, which names the wrong cause.
- An `fpc2` population size below its stratum's count of phase 2 units
  (`ids2` clusters, or rows when there is no `ids2`):
  `surveycore_error_fpc_smaller_than_n`.
- An `fpc2` column that is not numeric: `surveycore_error_fpc_not_numeric`.

The `survey_twophase` validator runs the same checks, and it now also runs
the `as_survey()` checks for `NA` in the phase 1 `ids` and `strata`, so a
write to `@data` cannot bring any of these values back.

The warning `surveycore_warning_phase2_all_na` (rows 26 and 39) is retired.
An `NA` in any phase 2 design column on a phase 2 row is now refused, so no
such column can be all `NA` in phase 2.

## Release note

`as_survey_twophase()` refuses an `NA` in `ids2` on a phase 2 row, a
`strata2` stratum with no phase 2 row, an `fpc2` that is zero, negative,
below the stratum's phase 2 count, or not numeric, as `survey::twophase()`
does (#516, #520, #521, #522). A design that held one of these no longer
builds. The warning for a phase 2 design column that is all `NA` in phase 2
is gone: such a column is now refused.

## Changes

- `fix(constructors)`: `.validate_phase2_fpc_strata()` (`R/utils.R`) gains
  the six checks. `as_survey_twophase()` and the `survey_twophase` validator
  already call it.
- `fix(classes)`: the `survey_twophase` validator calls
  `.validate_ids_strata_not_na()` on the phase 1 `ids` and `strata`, and
  loses warning 26.
- `docs`: rows CR-6 to CR-10 in `plans/error-messages.md`; rows 26 and 39
  marked retired.
- `test`: ten new blocks in `tests/testthat/test-constructors.R` (five with
  snapshots) and six in `tests/testthat/test-s7-classes.R`, plus the two
  changed blocks below.

## Files Modified

- `R/utils.R`
- `R/core-classes.R`
- `R/core-constructors.R`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/test-s7-classes.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-twophase-input-checks.md`

## Decision

Match `survey::twophase()`, measured on survey 4.5 (sweep rows W06, W15 to
W19):

| Input | survey |
|---|---|
| `NA` `ids2` on a phase 2 row | "missing values in `id'" |
| A `strata2` stratum with no phase 2 row | "Some phase-2 strata have zero sampling fraction" |
| `fpc2` below the phase 2 count | "FPC implies >100% sampling in some strata" |
| `fpc2` zero or negative | "Must have all fpc>=1 or all fpc<=1" |
| Character `fpc2` | "Weights not supplied and can't be computed from fpc." |

The empty-stratum check counts non-`NA` `strata2` values only. An `NA`
`strata2` on a phase 1-only row is issue #515, which waits for a decision:
`survey` refuses it, and this change leaves it building.

## Existing tests changed

- `tests/testthat/test-constructors.R`, "as_survey_twophase() warns when a
  phase-2 design column is all NA in the subset": the design it built, an
  all-`NA` `ids2`, is now refused. The block now asserts the refusal,
  `surveycore_error_ids_na`.
- `tests/testthat/test-s7-classes.R`, "survey_twophase validator: warning
  26": the same change at the validator.

## Not changed

- `R/variance-twophase.R`: no variance helper needed a change.
- `NA` `strata2` on a phase 1-only row (#515).
