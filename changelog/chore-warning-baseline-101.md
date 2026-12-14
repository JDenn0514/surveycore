# Changelog: chore/warning-baseline-101

**Branch:** `chore/warning-baseline-101`
**Status:** Complete
**Date:** 2026-12-14

## Summary

PR #440 removed one unasserted warning from the test suite: the calibrated
one-row totals block now passes `min_cell_n = 1L`, so it raises no
small-cell warning. The suite raises 101 warnings, and the `test-coverage`
job requires the exact count in `.claude/scripts/warning-baseline`. This sets
the file to 101. No user-facing change.

## Files Modified

- `.claude/scripts/warning-baseline` — 102 to 101.

## Changes

- Lower the test warning baseline to 101 after #440
