# Changelog: docs/speed-profile

**Branch:** `docs/speed-profile`
**Status:** Complete
**Date:** 2026-12-15

## Summary

A speed profile of the exported functions, measured against `survey` 4.5 on
`gss_2024`, `nhanes_2017` and synthetic designs of up to 1e6 rows. No package
code or test changes.

Most analysis time goes to building factors from numeric strata and PSU ids:
`interaction()`, `tapply()` and `paste()` in `.build_cluster_matrices()`,
`.svy_onestage()` and `.degf_taylor()`. A plain-R prototype that makes integer
codes and drops the loop over strata makes the Taylor analysis functions 4 to
11 times faster on `nhanes_2017`, with every estimate and SE unchanged to
4e-14. The other four hotspots are the replicate df (`qr()` on the full
replicate matrix per call), replicate `survey_glm()` refits through
`stats::glm()`, duplicate refits in the `get_anova()` LRT, and repeated work
in the per-cell loops. All five have a plain-R fix. A C++ kernel was only 1.2
times faster than plain R, so the report recommends against C++, Rust and
polars for now.

## Files Modified

- `plans/speed-profile.md`: function timings against `survey`, scaling,
  ranked hotspots, the option table and the recommended order of work.
- `bench/`: the benchmark, profile and prototype scripts, and their results
  in `bench/results/`.
- `.Rbuildignore`: excludes `bench/`.

## Changes

- No user-facing change.
