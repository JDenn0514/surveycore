# Changelog: chore/test-warning-guard

**Branch:** `chore/test-warning-guard`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Follow-up to #374, at the user's request: a check, not prose, that stops
the test suite from emitting warnings again. Since #481 the suite raises
none, and CI's test-coverage job already fails when the count differs from
`.claude/scripts/warning-baseline`, which is 0. That check runs only after
a push. This PR adds two earlier checks.

1. **testthat's `stop_on_warning = TRUE`** in the fast loop
   (`.claude/scripts/test-fast.R`) and in gate 2 of
   `.claude/scripts/run-gates.sh`. A warning that no `expect_warning()`
   catches ends the run with "Tests generated warnings." Gate 2 also reads
   the WARN count from testthat's summary line and fails when it is above
   0. A probe package showed that the argument works in serial and
   parallel runs, and that a warning an `expect_warning()` catches does not
   trip it.
2. **lintr's `undesirable_function_linter`** in a new `tests/.lintr`,
   which flags `suppressWarnings()`, `withCallingHandlers()` and
   `tryCatch()`. Without it, the easy way past the first check is to hide
   the warning, which is what #374 removed. lintr reads the nearest
   `.lintr`, so the rule reaches files under `tests/` only, and
   `lint-changed.R` (the lint CI job and gate 0) reports lints on changed
   lines only. The 444 calls already in the tests do not fail; a new one
   does. The file repeats the linters of the root `.lintr`, because a
   nested config replaces the root one.

`.claude/scripts/covr-report.R` keeps `stop_on_warning = FALSE`. An error
there would stop it before it writes the counts, and the baseline check in
CI already fails on any warning and lists each one.

`.Rbuildignore` lists `tests/.lintr`, so `R CMD check` does not report it
as a hidden file. `.claude/rules/testing-standards.md` names the two
checks in place of the prose rule against `withCallingHandlers()` and
`tryCatch()`, and `.claude/rules/testing-surveycore.md` says the fast loop
and gate 2 fail on a warning. The second file also rewraps one line that
#481 left over 80 characters.

**No package code changes.** Nothing under `R/` or in the test files
changed.

## Files Modified

- `.claude/scripts/test-fast.R`: `stop_on_warning = TRUE`
- `.claude/scripts/run-gates.sh`: gate 2 passes `stop_on_warning = TRUE`
  and fails on a WARN count above 0
- `tests/.lintr` (new): the root linters plus
  `undesirable_function_linter()` for the three functions
- `.Rbuildignore`: `^tests/\.lintr$`
- `.claude/rules/testing-standards.md`, `.claude/rules/testing-surveycore.md`

## Changes

- chore(ci): fail local test runs on an unasserted warning, and lint
  warning suppression in tests

## Verification

- `test-fast.R` on `develop` before #481 (13 warnings): exits 1 with
  "Tests generated warnings."; `[ FAIL 0 | WARN 14 | SKIP 598 | PASS 10499 ]`
- A probe block appended to `test-utils.R` with `suppressWarnings()` and
  `tryCatch()`: `lint-changed.R` reports both lines and exits 1; the same
  call on `R/utils.R` reports nothing
- A probe package: `test_local(stop_on_warning = TRUE)` errors when a
  block lets a warning escape (serial and parallel), and does not error
  when the only warning is caught by `expect_warning()`
