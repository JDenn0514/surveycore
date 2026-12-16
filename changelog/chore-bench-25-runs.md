# Changelog: chore/bench-25-runs

**Branch:** `chore/bench-25-runs`
**Status:** Complete
**Date:** 2026-12-16

## Summary

The bench scripts now time every case exactly 25 times. Before, `time_it()`
in `bench/setup.R` ran each case for 0.5 s, with 3 runs at least and 20 at
most, and `02-scaling.R`, `06-anova-replicate.R` and
`prototypes/07-patched-end-to-end.R` lowered the cap to 3 or 5 for the slow
cases. Every call slower than about 170 ms got 3 runs. The step 5 PR (#552)
showed about 13% run-to-run change on a `get_anova()` Wald case whose code
did not change, so 3 runs cannot separate a 1.2x gain from noise.

`02-scaling.R` now takes about 1.5 to 2 hours, against about 15 minutes
before. That figure is an estimate from the medians in
`bench/results/scaling.csv`, not a measured run. No package code changed.

## Files Modified

- `bench/setup.R` — `time_it()` calls `bench::mark(iterations = n_iter)`
  with `n_iter = 25L`, in place of `min_time`, `min_iterations` and
  `max_iterations`
- `bench/02-scaling.R` — removes the per-size run caps and gives the new run
  time in the header
- `bench/06-anova-replicate.R` — removes the `max_iter = 5L` caps
- `bench/prototypes/07-patched-end-to-end.R` — removes the per-case run caps

## Changes

- Time every bench case with exactly 25 runs, fast and slow cases alike
- Remove the lower run caps that the scaling, anova and prototype scripts
  passed for slow cases

## Verification

Each changed script parses. The scripts were not run end to end in this PR;
the speed-profile workers and the final rerun use them.
