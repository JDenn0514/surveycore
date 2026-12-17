# Changelog: docs/speed-profile-after

**Branch:** `docs/speed-profile-after`
**Status:** Complete
**Date:** 2026-12-16

## Summary

`plans/speed-profile.md` now records the result of the eight speed steps
(#549 to #563). Each timing table has an "after ms" column for `develop` at
`eaab325b`, and a new section gives the outcome. Taylor analysis calls on
`nhanes_2017` and `gss_2024` are 3 to 16 times faster, and each analysis
function in the real-data table now takes 0.1 to 0.7 of `survey`'s time.
The replicate `get_anova()` LRT went from 4,477 ms to 401 ms.

The "after" column uses 25 runs per case. The first profile's columns used
3 to 20 runs, so the speed-ups come from a like-for-like rerun of
`b5c3d464` and `eaab325b`, both with 25 runs, stored in two new CSVs.

## Files Modified

- `plans/speed-profile.md` — new status, a "Results after the speed work"
  section, an "after ms" column in the real-data and scaling tables, and the
  new run time of `02-scaling.R`
- `bench/results/final-real-data.csv` — before and after medians for the
  real-data cases, with the three replicate GLM and anova cases of
  `06-anova-replicate.R`
- `bench/results/final-scaling.csv` — before and after medians for the
  scaling cases

## Changes

- Add an "after ms" column to the three timing tables in the plan
- Add a section with the outcome and how it was measured
- Store the like-for-like before/after rerun as two CSVs
- Correct the run time of `02-scaling.R` for 25 runs per case
