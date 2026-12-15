# Changelog: fix/twophase-refuse-fpc2-strata2-na

**Branch:** `fix/twophase-refuse-fpc2-strata2-na`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #486

## Summary

`as_survey_twophase()` now refuses three `strata2` and `fpc2` inputs that
`survey::twophase()` refuses when it builds the phase 2 design. Before, each
built a design that failed later or gave a wrong SE:

- `NA` in `strata2` on a phase 2 row: `surveycore_error_strata_na` (new).
- `NA` in `fpc2` on a phase 2 row: `surveycore_error_fpc_na`. Analysis
  stopped with `missing value where TRUE/FALSE needed`, an error with no
  class.
- An `fpc2` whose phase 2 rows hold a value above 1 and a value below 1:
  `surveycore_error_fpc_ambiguous`. The column was read as population sizes,
  so its fraction rows became populations smaller than 1.

The `survey_twophase` validator runs the same check, so a write to `@data`
cannot bring the values back. Rows outside phase 2 are not checked, because
`survey` builds the phase 2 design from the phase 2 rows only.

## Release note

`as_survey_twophase()` refuses an `NA` in `strata2` or `fpc2` on a phase 2
row, and an `fpc2` that mixes population sizes and sampling fractions, as
`survey::twophase()` does (#486). A design that held one of these no longer
builds.

## Changes

- `fix(constructors)`: `as_survey_twophase()` calls the new helper
  `.validate_phase2_fpc_strata()` (`R/utils.R`) before it builds the design.
- `fix(classes)`: the `survey_twophase` validator calls the same helper.
- `docs`: rows TP-6 to TP-8 in `plans/error-messages.md`.
- `docs(analysis)`: the `na.rm` help of `get_effective_n()` says that only
  a design saved by an older version can hold an `NA` `fpc2`.
- `test`: seven blocks in `tests/testthat/test-constructors.R` (three with
  snapshots) and five in `tests/testthat/test-s7-classes.R`.

## Files Modified

- `R/utils.R`
- `R/core-constructors.R`
- `R/core-classes.R`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/test-s7-classes.R`
- `tests/testthat/test-variance-twophase.R`
- `tests/testthat/test-effective-n.R`
- `R/analysis-effective-n.R`
- `man/get_effective_n.Rd`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-twophase-refuse-fpc2-strata2-na.md`

## Decision

Match `survey::twophase()`, as the issue proposes. Measured on survey 4.5:

| Input | survey |
|---|---|
| `fpc2` mixes sizes and fractions in phase 2 rows | "Must have all fpc>=1 or all fpc<=1" |
| `NA` `fpc2` on a phase 2 row | "missing values in `fpc'" |
| `NA` `strata2` on a phase 2 row | "missing values in `strata'" |
| Any of these on a phase 1-only row | builds (the `strata2` case aside, below) |

"Mixed" is the `survey::as.fpc()` rule: a value above 1 and a value below 1.
A column of 1s and population sizes is read as population sizes, as in
`survey` and in `.fpc_is_fraction()`. The new class for `strata2` is named
`surveycore_error_strata_na`, not after phase 2, so a later check on the
phase 1 `strata` can reuse it.

## Existing tests changed

- Warning 26 (`surveycore_warning_phase2_all_na`) had one constructor block and
  one validator block built on an all-`NA` `strata2`. That design is now
  refused, so both blocks use an all-`NA` `ids2`, which still builds with the
  warning.
- `tests/testthat/test-variance-twophase.R`: the #476 block "fpc2 fractions
  are the phase 2 probabilities with an NA strata2" built the design this
  change refuses. It keeps its claim, that the fraction is the phase 2
  probability, on a design with no `NA`.
- `tests/testthat/test-effective-n.R`: the #419 block that pins `na.rm` on an
  `NA` two-phase weight built it from an `NA` `fpc2`, now refused. A design
  saved before this change can still hold one, so the block builds that
  design: it writes the `NA` with `S7::prop(check = FALSE)`, which skips the
  validator. `get_effective_n()` refuses an `NA` phase 1 weight, so no other
  input reaches the branch.

## Not changed

- `NA` in `strata2` on a phase 1-only row still builds. `survey` refuses that
  design with "Some phase-2 strata have zero sampling fraction", a different
  rule, outside this issue.
- `as_survey()` accepts an `NA` in the phase 1 `strata`, with no message.
  `survey::svydesign()` refuses it. Outside this issue.
