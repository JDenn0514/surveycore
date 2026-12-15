# Changelog: test/warnings-remaining

**Branch:** `test/warnings-remaining`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Closes #374. The last 13 warnings that the suite raised without an
assertion are asserted, and the warning baseline is 0.

- `test-analysis-diffs-helpers.R` (2): the small-cell block has three
  treatment levels under 30 rows (Control 3, A 2, B 1). Each raises a
  `surveycore_warning_small_cell`, and the block asserted only the first.
  It now asserts all three, each matched by its level and count.
- `test-analysis-diffs.R` (1): the two-phase block builds its phase-1
  design with no weights, so `as_survey()` raises
  `surveycore_warning_srs_no_weights`. The constructor call now asserts it.
- `test-analysis-helpers.R` (2), `test-effective-n.R` (4) and
  `test-nonprob-bootstrap-variance.R` (3): small fixtures raise
  `surveycore_warning_small_cell` and `surveycore_warning_single_level`
  beside, or in place of, the warning the block asserts. Each is now
  asserted; a call with two warnings has two nested `expect_warning()`
  calls.
- `test-survey-collection-dispatch.R` (1): marginaleffects warns once per
  session that it could not extract the training data from a
  `survey_glm_fit`, through its `warn_once()`, keyed on the option
  `marginaleffects_modeldata_from_environment`. The warning landed on
  whichever `get_diffs()` covariate call ran first, and each parallel
  worker raised it again. The new `tests/testthat/setup-marginaleffects.R`
  sets the option to `FALSE` for the run, as `setup-nonprob-srs.R` does for
  the SRS fallback. A new block in `test-analysis-diffs.R` sets it back to
  `TRUE` with `withr::local_options()` and asserts the warning by its
  message, since marginaleffects gives it no class.

The fixtures are unchanged, so every block asserts what it asserted before.

`.claude/rules/testing-surveycore.md` records the 0 baseline, how to
assert an unclassed warning and a second warning, and the marginaleffects
setup. Its note that a parallel run counts 3 to 5 more warnings than a
serial run is removed: the setup file makes the two counts equal.

`test-nonprob-bootstrap-variance.R` was not `air`-clean before this branch.
Its reformat is a separate commit with no other change.

**No behaviour changes.** Test files and one rule file. Nothing under `R/`
changed.

## Files Modified

- `tests/testthat/setup-marginaleffects.R` (new)
- `tests/testthat/test-analysis-diffs.R`: the two-phase block asserts its
  warning; a new block asserts the marginaleffects warning
- `tests/testthat/test-analysis-diffs-helpers.R`: 1 block
- `tests/testthat/test-analysis-helpers.R`: 2 blocks
- `tests/testthat/test-effective-n.R`: 2 blocks
- `tests/testthat/test-nonprob-bootstrap-variance.R`: 3 blocks, then
  `air format`
- `.claude/rules/testing-surveycore.md`: the baseline text and a section
  on the marginaleffects warning
- `.claude/scripts/warning-baseline`: 13 → 0

## Changes

- test: assert the last unasserted warnings and mark marginaleffects'
  once-per-session warning as raised for the test run
- docs: record the 0 warning baseline in the testing rule
- style: `air format` on `test-nonprob-bootstrap-variance.R`

## Verification

- The six files alone, serial, `NOT_CRAN=true`: 13 warnings before, 0
  after; 1021 passes, 0 failures
- Serial full suite count: 13 before (`develop` at `5867138`, after
  #470), 0 after
- Parallel full suite (`run-gates.sh --tests`, 8 workers): 0 warnings,
  0 failures, 13280 passes, so the parallel and serial counts now agree
