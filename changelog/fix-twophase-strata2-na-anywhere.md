# Changelog: fix/twophase-strata2-na-anywhere

**Branch:** `fix/twophase-strata2-na-anywhere`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #515

## Summary

`as_survey_twophase()` and the `survey_twophase` validator now refuse an
`NA` `strata2` on any row, phase 1-only rows included, with
`surveycore_error_strata_na` (row TP-6). `survey::twophase()` refuses the
same design: "Some phase-2 strata have zero sampling fraction". Before, only
phase 2 rows were checked.

This is a behaviour change. A design with `NA` `strata2` on a phase 1-only
row built before; it now stops.

One exception: `from_svydesign()` on a `twophase2` object with no stored
phase 2 call. That route rebuilds `strata2` from the values `survey` keeps on
the phase 2 rows, in the generated column `..surveycore_strata2..`, and
`survey` keeps no `strata2` for the other rows. `survey` built the object,
and the `NA` values come from the conversion, so the conversion still builds
and gives the same standard error. The validator checks that column on phase
2 rows only. `as_survey_twophase()` refuses an `NA` in it on any row, as for
any other column name. The validator tells this route apart by the generated
column name; no new field was added.

## Release note

`as_survey_twophase()` refuses an `NA` `strata2` on any row, phase 1-only
rows included, as `survey::twophase()` does (#515). Such a design built
before; it now stops. Give every row a phase 2 stratum. `from_svydesign()`
still converts a `twophase2` object with no stored phase 2 call, whose
phase 1-only rows have no `strata2`.

## Changes

- `fix(constructors)`: `.validate_phase2_fpc_strata()` counts `NA` `strata2`
  on every row. Its new argument `strata2_na_phase1_ok` limits the count to
  phase 2 rows; the `survey_twophase` validator sets it when `strata2` is
  `..surveycore_strata2..`. The empty-stratum check (row CR-7) leaves `NA`
  out of the strata it compares.
- `docs`: row TP-6 and the CR notes in `plans/error-messages.md`.
- `docs`: the `"full"` entry of the variance methods in
  `as_survey_twophase()` no longer says a bare phase 2 raises an error.
  Since #527 it computes a bare phase 2 as a simple random sample of the
  phase 1 rows.

## Files Modified

- `R/utils.R`
- `R/core-classes.R`
- `R/core-constructors.R` (documentation only)
- `man/as_survey_twophase.Rd`
- `plans/error-messages.md`
- `tests/testthat/test-constructors.R`
- `tests/testthat/test-s7-classes.R`
- `tests/testthat/test-conversion.R`
- `tests/testthat/_snaps/constructors.md`
- `changelog/fix-twophase-strata2-na-anywhere.md`

## Decision

Maintainer decision on issue #515 (2026-12-15): refuse `NA` in `strata2` on
any row, phase 1-only rows included, with `surveycore_error_strata_na`. The
coordinating session decided the `from_svydesign()` exception: `survey`
built that object, the `NA` values come from the conversion, and refusing it
would break code that converts today.

## Existing tests changed

- `test-constructors.R`: "as_survey_twophase() leaves NA strata2 in phase
  1-only rows alone" became "as_survey_twophase() refuses NA strata2 in a
  phase 1-only row", with a snapshot. The row TP-6 snapshot shows the new
  message.
- `test-s7-classes.R`: "survey_twophase validator skips phase 1-only strata2
  and fpc2" became "skips phase 1-only fpc2", with a `strata2` value on every
  row. "survey_twophase() creates valid object with phase2 strata col" gives
  its phase 1-only rows a `strata2` value in place of `NA`.
- `test-conversion.R`: "from_svydesign() rebuilds a twophase2 phase 2 with no
  stored call [numerical]" is unchanged and still passes.
