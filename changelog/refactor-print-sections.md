# Changelog: refactor/print-sections

**Branch:** `refactor/print-sections`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Code-health step CH-2 (`plans/code-health-round-2.md` on
`chore/code-health-review`, findings C10 and one copy of C16). The print
and summary methods in `R/methods-print.R` repeated the same sections 2 to
8 times. Each repeated section is now one helper in that file, and each
method calls the helpers.

The Taylor print method now reads the auto-weight column name from the
constant `.SURVEYCORE_WT_COL` in `R/utils.R`, not from a literal (C16).

**No output changes.** Every existing `_snaps/` line is unchanged. The new
snapshot blocks were recorded on the code before the refactor and pass
unchanged after it. Print methods still return `invisible(x)`.

Cyclomatic complexity (`cyclocomp::cyclocomp()`) of each changed method:

| Function | Before | After |
|---|---|---|
| `print(survey_taylor)` | 19 | 12 |
| `print(survey_replicate)` | 10 | 5 |
| `print(survey_twophase)` | 22 | 8 |
| `print(survey_nonprob)` | 11 | 7 |
| `print(survey_collection)` | 9 | 8 |
| `summary(survey_taylor)` | 7 | 2 |
| `summary(survey_replicate)` | 4 | 1 |
| `summary(survey_twophase)` | 15 | 2 |
| `summary(survey_nonprob)` | 4 | 2 |
| `.print_replicate_fpc()` | 9 | 8 |

The largest new helper is `.print_sample_size()` at 6.

## Files Modified

- `R/methods-print.R`: 18 new internal helpers; the four print methods,
  the four summary methods and the collection print method call them
- `tests/testthat/test-methods-print.R`: 9 new snapshot blocks for print
  branches no snapshot reached
- `tests/testthat/_snaps/methods-print.md`: the 9 new snapshots

## Changes

- test: snapshot the print sections no snapshot covered
- refactor: share the repeated print and summary sections
