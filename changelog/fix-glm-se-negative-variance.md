# Changelog: fix/diffs-flaky-warning

**Branch:** `fix/diffs-flaky-warning`
**Status:** Complete
**Date:** 2026-12-11

## Summary

The test-coverage CI job compares the number of test warnings with
`.claude/scripts/warning-baseline`. On ubuntu the count changed between runs
of one commit: `develop` gave 224 at `145270e` and 223 at `c921c89`, and PR
#407 gave 104 and 103. The changing warning was base R's "NaNs produced",
raised by `sqrt()` in `clean()` for a `survey_glm_fit`.

The cause is rounding. In `dv ~ treats` with every reference-level `dv` equal
to 0, the intercept's sandwich variance is exactly 0 in theory. On Windows it
comes out as +8.9e-18. On ubuntu it sometimes comes out negative, and
`sqrt(diag(vcov))` then returns `NaN` with the warning. The sign depends on
the BLAS build and the runner hardware, so it changed between runs. Two tests
reach this state: `get_diffs() warns when ref mean is 0 with show_pct_change`
in `test-analysis-diffs.R` (it changed between runs) and `.build_diffs_output()
pct_change zero-ref warning fires once per group combo` in
`test-analysis-diffs-helpers.R` (ubuntu raised it on every run seen).

A new internal helper, `.glm_se()`, sets a negative diagonal entry to 0 before
the square root. `clean()`, `summary()` and `confint()` for `survey_glm_fit`
use it. `.taylor_cell_se()` in `R/analysis-helpers.R` already clamped the same
way.

`covr-report.R` now prints one `WARN_TEXT` line per test warning, with the
file, the line of the test call, the test name and the message. The
diagnosis came from those lines in the CI log.

## Release note

- `clean()`, `summary()` and `confint()` on a `survey_glm()` fit no longer
  return a `NaN` standard error, with a "NaNs produced" warning, when a
  coefficient's variance is 0 in theory and rounds to a small negative number.
  The standard error is now 0.

## Files Modified

- `R/utils.R` — new helper `.glm_se()`
- `R/glm-clean.R` — `clean()` uses `.glm_se()`
- `R/glm-methods.R` — `summary()` and `confint()` for `survey_glm_fit` use
  `.glm_se()`; one blank line removed by `air format` in its own commit
- `tests/testthat/test-glm-methods.R` — one block: a vcov diagonal set to
  -1e-18 gives SE 0 and no warning from all three functions. With the clamp
  removed, 6 of its 7 expectations fail
- `.claude/scripts/covr-report.R` — prints `WARN_TEXT` lines
- `.claude/scripts/warning-baseline` — 224 to 222

## Changes

- Clamp a negative vcov diagonal to 0 before the square root in the three
  `survey_glm_fit` SE computations
- Print each test warning's text in the CI coverage report
- Set the warning baseline to the stable ubuntu count
