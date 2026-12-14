# Changelog: docs/survey-parity-inventory

**Branch:** `docs/survey-parity-inventory`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Phase 1 of the survey parity work: an inventory of every analysis
function's output against the `survey` package, and the plan for the tests
that phase 2 writes. No package code or test changes.

The inventory measured 10,439 cells (function × design × subset × option or
edge case) on `develop` at `14938c1` with `survey` 4.5. 4,825 agree with no
test, 3,302 differ, 1,304 have no `survey` equivalent. The 19 root causes
behind the differences are filed as #447 to #451 and #453 to #466.

The test plan follows the code paths, not the cells: 262 tests (36 on the
shared variance engines, 71 function-route tests, 43 option tests, 107 edge
tests, 5 result-method tests). They assert 1,936 cells directly and cover
8,021 more through shared code.

## Files Modified

- `plans/survey-parity.md`: goals, summary, route map, test plan, golden
  combinations, root causes, weak spots in existing tests, and one status
  table per function.
- `plans/survey-parity/routes.md`: the code each analysis function runs per
  design class, with `file:line`.
- `plans/survey-parity/scripts/`: one measurement script per function
  family, the shared harness, `build-summary.R`, `build-plan.R` and
  `repro.R`.
- `plans/survey-parity/cells.csv`, `test-plan.csv`, `causes.csv`,
  `existing-oracle-tests.tsv`, `results/models-findings.md`.

## Changes

- No user-facing change. The measured result files
  (`plans/survey-parity/results/*.csv`) are not committed; the scripts
  rebuild them.
