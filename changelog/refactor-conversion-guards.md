# Changelog: refactor/conversion-guards

**Branch:** `refactor/conversion-guards`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Code-health step CH-3 (`plans/code-health-round-2.md` on
`chore/code-health-review`, findings C12, C15 and two copies of C16). All
changes are in `R/methods-conversion.R`.

- C12. The four exported conversions repeated the same
  `surveycore_error_pkg_not_installed` abort six times. The new helper
  `.require_pkgs(pkgs, fn, call)` holds the one abort. It checks the
  packages in the order given and stops at the first one that is missing.
  It passes `call`, so each error still names its exported function. It
  calls `.pkg_available()`, so the tests that stub that binding still
  reach every guard.
- C15. `.from_svydesign_replicate()` wrote out the nine accepted replicate
  types. It now reads them from the `type` formal of
  `as_survey_replicate()`, so the two lists cannot drift apart.
  `R/core-constructors.R` is not changed.
- C16. `.from_svydesign_taylor()` and `.from_svydesign_replicate()` wrote
  `"..surveycore_wt.."` as a literal. They now use `.SURVEYCORE_WT_COL`
  from `R/utils.R`.

No function is split. The report names one conversion function in its
triage, `.find_col_by_value()`, with the verdict "the metric misleads".

**No output changes.** Every error and warning keeps its class, its text
and its `call`. No `_snaps/` file changes. The outputs of 26 conversions
(`from_svydesign()` on Taylor, replicate and two-phase designs,
`as_svydesign()`, `as_tbl_svy()` and `from_tbl_svy()`) are equal on the
code before and after the change. The only difference is the environment
of the stored formulas, which differs between any two R sessions.

Cyclomatic complexity (`cyclocomp::cyclocomp()`) of each changed function:

| Function | Before | After |
|---|---|---|
| `as_svydesign()` | 7 | 6 |
| `as_tbl_svy()` | 3 | 1 |
| `from_svydesign()` | 7 | 6 |
| `from_tbl_svy()` | 4 | 2 |
| `.from_svydesign_taylor()` | 5 | 5 |
| `.from_svydesign_replicate()` | 15 | 15 |

The new helper `.require_pkgs()` is at 5. `cyclocomp` counts the `for`
loop as 3.

## Verification

`run-gates.sh --tests` on this tree: `[ FAIL 0 | WARN 0 | SKIP 2 |
PASS 19347 ]`. No `_snaps/` file changes. The condition assertion count
(`count-assertions.sh`) goes from 2013 to 2019.

## Files Modified

- `R/methods-conversion.R`: new `.require_pkgs()`; the four exported
  conversions call it; the replicate types come from the formals of
  `as_survey_replicate()`; the two weight-column literals use
  `.SURVEYCORE_WT_COL`
- `tests/testthat/test-conversion.R`: two new blocks. One asserts that each
  missing-package error names its exported function as `call`. One asserts
  the message text for the survey and srvyr cases. Both pass on the code
  before the refactor.

## Changes

- test: pin the call and text of the missing-package errors
- refactor: share the missing-package abort in one helper
- refactor: read the accepted replicate types from `as_survey_replicate()`
- refactor: use `.SURVEYCORE_WT_COL` for the manufactured weight column

## Release note

None. This is an internal change with no change in behaviour.
