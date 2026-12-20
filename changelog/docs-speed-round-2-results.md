# Changelog: docs/speed-round-2-results

**Branch:** `docs/speed-round-2-results`
**Status:** Complete
**Date:** 2026-12-19

## Summary

The final bench rerun of round 2 of the speed work. No package code or test
changes.

`bench/01-real-data.R` and `bench/02-scaling.R` ran 25 times per case on two
builds: `eaab325b` (the end of round 1) and `develop` at `ef30c286` (all 23
PRs of round 2). On the 1e5-row design, grouped Taylor `get_means()` with 24
groups went from 467 to 65 ms, `get_quantiles()` from 160 to 51 ms, and
replicate `survey_glm()` from 3,210 to 1,230 ms. The constructors, the
two-phase `get_means()` and the ungrouped replicate `get_means()` did not
change. Replicate `get_means()` with 4 groups uses 22 to 23% more memory.

## Files Modified

- `bench/results/round2-final-real-data.csv`,
  `bench/results/round2-final-scaling.csv`: one row per case, with the time
  and the memory of both builds.
- `plans/speed-round-2.md`: a new "Final results" section with the method,
  the tables, the cases that did not get faster, and the complexity scores
  before and after.

## Changes

- No user-facing change.
