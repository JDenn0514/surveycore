# Changelog: refactor/group-ids-corr-matrices

**Branch:** `refactor/group-ids-corr-matrices`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 7 of "Recommended order of work" in `plans/speed-profile.md`
(hotspot 5, last two bullets).

Grouped estimates: `.build_group_combos()` found the cells with
`unique.data.frame()`, and `.match_group_combo()` then compared every group
column over all rows, once per cell. The new `.build_group_cells()` finds
the cells and the row index of each cell in one pass with
`vctrs::vec_group_loc()`. Each cell's mask is now `.cell_mask()`, a logical
vector set at the cell's rows. The ten analysis functions with `group =`
use it: `get_means()`, `get_totals()`, `get_freqs()`, `get_ratios()`,
`get_quantiles()`, `get_corr()`, `get_covariance()`, `get_variance()`,
`get_effective_n()` and `get_t_test()`.

The cells come in the same order as before. `.build_group_cells()` takes the
first row of each group, which is the row `unique()` kept, and sorts the
cells with the same `order()` call. Factor levels, `NA` cells, single-level
groups and empty domains do not change.

`get_corr()`: `.vcov_pair_taylor()` and `.corr_taylor_variance_latent()`
built the cluster matrices once for each pair of variables in each cell.
`get_corr()` now builds them once per call and passes them down through a
new `mats = NULL` argument. A `NULL` builds them as before, so direct
callers do not change.

One output changes. A double group column that holds both `NA` and `NaN`,
with `na.rm = FALSE`, gives two cells, as before. The old compare used
`is.na()`, so each of the two cells held the rows of both values, and those
rows were counted twice. Each cell now holds only its own rows.

## Files Modified

- `R/analysis-helpers.R`: `.build_group_cells()` and `.cell_mask()` in
  place of `.build_group_combos()` and `.match_group_combo()`
- `R/analysis-{means,totals,freqs,ratios,quantiles,corr,covariance,
  variance,effective-n,t-test}.R`: use the new helpers
- `R/analysis-corr.R`, `R/analysis-corr-helpers.R`,
  `R/analysis-corr-latent.R`, `R/variance-taylor.R`: `mats` argument
- `tests/testthat/test-analysis-helpers.R`: tests for the new helpers,
  with a check against the old `unique()` and per-cell compare on random
  data (factor with an unused level, double, character, integer, `NA`,
  a domain, both `na.rm` values)
- `tests/testthat/test-analysis-corr.R`,
  `tests/testthat/test-analysis-corr-latent.R`: `get_corr()` builds the
  cluster matrices once (Pearson and polychoric)

## Changes

- Grouped estimates find their cells and cell rows once with
  `vctrs::vec_group_loc()`, in place of `unique.data.frame()` and a
  compare over all rows for each cell
- `get_corr()` builds the Taylor cluster matrices once per call, not once
  per pair of variables in each cell
- A double group column with both `NA` and `NaN` (`na.rm = FALSE`) no
  longer counts those rows in both cells

## Verification

The same grouped calls ran on the base and on this branch: 420 cases over
the ten functions above, Taylor, replicate and a Taylor domain, seven group
choices (factor with an unused level, double with `NA` and `NaN`,
character, single-level, haven-labelled, two two-column choices), and both
`na.rm` values. 372 outputs and warnings are identical. The 48 that differ
are the double column with `NA` and `NaN` under `na.rm = FALSE`, as
described above.

Timings: medians in ms, 25 runs per case (`time_it()` after #555). Base
`1eadb8a2` against this branch, each installed byte-compiled into its own
library, run under the job lock.

`bench/01-real-data.R`, one run of the whole script on each side:

| function | case | before | after | speed-up |
| --- | --- | ---: | ---: | ---: |
| `get_means()` | nhanes by race (6) | 42.5 | 34.6 | 1.23x |
| `get_means()` | nhanes by race x gender (12) | 68.2 | 49.2 | 1.39x |
| `get_means()` | nhanes 80 reps by race | 39.5 | 34.4 | 1.15x |
| `get_freqs()` | nhanes race by gender | 43.0 | 53.4 | 0.81x |
| `get_corr()` | nhanes 3 vars | 73.6 | 68.7 | 1.07x |

In that run, calls this change does not touch moved by up to 20% in both
directions, so the table is mostly noise. A second script runs only these
five cases, twice on each side, alternating base and branch. Each pair of
runs agrees within 2%:

| function | case | before (2 runs) | after (2 runs) | speed-up |
| --- | --- | ---: | ---: | ---: |
| `get_means()` | nhanes by race (6) | 33.4, 33.2 | 29.5, 30.6 | 1.11x |
| `get_means()` | nhanes by race x gender (12) | 57.7, 57.9 | 39.2, 39.5 | 1.47x |
| `get_means()` | nhanes 80 reps by race | 37.9, 37.7 | 34.4, 35.1 | 1.09x |
| `get_freqs()` | nhanes race by gender | 37.5, 37.1 | 34.9, 34.5 | 1.08x |
| `get_corr()` | nhanes 3 vars | 67.0, 68.1 | 64.0, 63.9 | 1.06x |

The gain grows with the number of cells. It is below the plan's estimate
of 1.5 to 2x except at 12 cells. The agreement check against `survey` in
`bench/01-real-data.R` is identical on both sides.
