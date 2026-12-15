# Changelog: fix/twophase-full-bare-phase2

**Branch:** `fix/twophase-full-bare-phase2`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #527

## Summary

A two-phase design with `method = "full"` and no `ids2`, `strata2` or
`probs2` now gives a standard error. Before, every estimate stopped with
`surveycore_error_full_requires_phase2`, with or without `fpc2`.
`survey::twophase(method = "full")` computes this design: it reads the bare
phase 2 as a simple random sample of the phase 1 rows, drawn at `n2 / n1`, or
at the `fpc2` rate when `fpc2` is given. surveycore's full-method variance
already did the same once the check was out of the way, so the fix removes
the check and changes no formula.

## Changes

- `fix(variance)`: `.twophasevar()` no longer refuses `method = "full"` with a
  bare phase 2.
- `docs`: row 63 in `plans/error-messages.md` is retired, and the error class
  `surveycore_error_full_requires_phase2` with it.
- `test(variance)`: the error block and its snapshot in
  `tests/testthat/test-variance-twophase.R` become an oracle block against
  `survey::twophase()`, with and without `fpc2`.
- `test(variance)`: `tests/testthat/test-oracle-twophase-shapes.R` gains the
  six bare-phase-2 full shapes of the two-phase shape sweep (`srs` and
  `sclus1` phase 1, `fpc2` none, sizes and fractions).

## Files Modified

- `R/variance-twophase.R`
- `plans/error-messages.md`
- `tests/testthat/test-variance-twophase.R`
- `tests/testthat/_snaps/variance-twophase.md` (deleted: its one entry was
  the retired error)
- `tests/testthat/test-oracle-twophase-shapes.R`
- `changelog/fix-twophase-full-bare-phase2.md`

## Published numbers that move

None. A design that stopped with an error now gives a value. On the issue's
reproduction (`survey` 4.5), the SE of the mean is 0.08791227326 on both
sides, with and without `fpc2`.

## Not changed here

The `@param method` text in `R/core-constructors.R` still says that
`"full"` with none of `probs2`, `ids2` or `strata2` raises an error. Another
session owns that file at the time of this change, so the line is left for a
follow-up.

## Decision

Issue #527 offered two choices: remove the check, or accept `fpc2` as phase 2
information and keep the refusal for a phase 2 with no column. The check is
removed, because `survey` computes both forms and the request is to match
`survey` wherever it has an equivalent.
