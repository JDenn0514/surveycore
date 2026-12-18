# Changelog: refactor/group-cells-degf-no-copies

**Branch:** `refactor/group-cells-degf-no-copies`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Step S2 of the speed and code-health round 2 (ideas 5 and 15 of the round-2
speed report). Two shared helpers in `R/analysis-helpers.R` no longer copy
rows of the design data frame. No output changes. No exported API changes.

- `.build_group_cells()` finds the cells on the group columns sliced one by
  one. It no longer takes a row subset of the data frame for the domain
  rows, which built row names for every domain row and checked them with
  `anyDuplicated()`. `combos`, one row per cell, still comes from a row
  subset of `data` and the same `order()` call, so its class and column
  attributes are unchanged: a design built from a tibble keeps tibble
  combos, and a tibble keeps column attributes that `[` drops.
- `.degf()` slices only the columns a df formula reads: the first `ids`
  column and the `strata` column (Taylor), the phase-2 `ids` and `strata`
  columns (two-phase). It no longer copies every column of the estimate
  rows. The new helper `.degf_rows()` does the slice.
- `.degf_repweights()` makes the replicate matrix from all rows and then
  takes the rows. A row subset of the data frame first gave the matrix one
  row name per row.
- New helper `.slice_cols()` slices a list of columns as `[.data.frame`
  slices them.

## Equivalence

The old (installed `develop`, `32ce56a6`) and new helpers were compared
with `identical()` on 24,062 cases, with no mismatch:

- `.degf()`, 286 cases: 32 designs (Taylor with each structure, multi-stage,
  probabilities, lonely PSU, calibrated on four structures, replicate,
  nonprob with and without replicate weights, two-phase `full`, `approx`
  and `simple` with and without `ids2` and `strata2`, GSS, a tibble design,
  and the domain variants), each with the default domain, all rows, no
  rows, one row, one PSU, two PSUs, one stratum and random masks.
- `.build_group_cells()`, 23,776 cases: factor (with unused levels),
  ordered factor, character, integer, double with `NaN`, logical, Date,
  POSIXct, `haven_labelled` double and integer, an attribute-bearing
  integer, a named vector, a matrix column, a data-frame column, all-`NA`
  and constant columns; data.frame, data.frame with row names and tibble
  data; the `@data` of the 32 designs; 1, 2 and 3 group columns; all, half,
  no and one row and the design's domain; `na.rm` TRUE and FALSE. Errors
  were compared by class and message: a matrix group column still raises
  "subscript out of bounds".

## Measurements

`make_big(1e5, n_rep = 80)` from `bench/setup.R`, Taylor design.
`bench::mark()`, 25 iterations, `filter_gc = FALSE`. Both builds installed
into scratch libraries through `SURVEYCORE_BENCH_LIB` and timed back to
back in the order before, after, after, before. Times are the mean of the
two medians.

| case | before ms | after ms | before MB | after MB |
|---|---:|---:|---:|---:|
| `get_corr()`, 3 variables | 169 | 103 | 267 | 135 |
| `get_corr()`, 3 variables, 4 groups | 473 | 399 | 637 | 501 |
| `survey_glm(y2 ~ y3 + g1 + g2)` | 219 | 175 | 285 | 153 |
| `get_anova()`, LRT | 1,350 | 1,183 | 1,226 | 828 |
| `get_means()`, 24 groups | 256 | 242 | 433 | 430 |

Cyclomatic complexity (`cyclocomp::cyclocomp()`): `.build_group_cells()`
2 to 2, `.degf()` 10 to 10, `.degf_repweights()` 1 to 2. New:
`.slice_cols()` 2, `.degf_rows()` 1.

## Files Modified

- `R/analysis-helpers.R`: `.build_group_cells()`, `.degf()`,
  `.degf_repweights()`; new `.slice_cols()`, `.degf_rows()`
- `tests/testthat/test-analysis-helpers.R`: five `.degf()` blocks (empty
  domain on Taylor, nonprob and two-phase; multi-stage; calibrated; tibble
  data; nonprob rows) and six `.build_group_cells()` blocks (logical, Date
  and POSIXct; labelled; row names; a column attribute; tibble data; zero
  rows)

## Changes

- refactor: build group cells and degrees of freedom without copies
