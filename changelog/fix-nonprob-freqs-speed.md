# Changelog: fix/nonprob-freqs-speed

**Branch:** `fix/nonprob-freqs-speed`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #389

## Summary

`get_freqs()` on a `survey_nonprob` design with no replicate weights is
31% faster on the issue's grouped call (5 x 5 cells, n = 2,000). Every
result is `identical()` to `develop` at `6034ebb`, on the nonprob, Taylor,
replicate and nonprob-with-replicates routes.

The 30x gap in the issue is gone on `develop` before this change. It was
the SRS-fallback warning, formatted once per cell. #398 raises it once per
session, and the nonprob grouped call now takes less time than the Taylor
call on the same data.

The 90% cut asked for is not reachable through the nonprob path. With the
cell function replaced by a constant, `develop`'s grouped call still takes
55% of its run time. That time is shared by every design class: tidyselect,
group combinations, the numerator build, the `rbind()` of group rows and
the result tibble. The new code is within about 1.3 ms of that floor.

## Why the performance work did not reach this path

`archive/analysis-cell-performance/measurements.md` lists `survey_nonprob`
designs under "Not run". The arc's benchmarks left them out, and at that
time the per-cell warning was 98% of the nonprob run time, so it hid any
gain in the cell code.

## Release note

- `get_freqs()` is faster on a `survey_nonprob` design with no replicate
  weights: the work that is the same for every level of a group runs once
  per group, not once per cell (#389). No estimate, SE or interval changes.

## Files Modified

- `R/analysis-freqs-helpers.R`: new `.calibrated_freq_group()` computes the
  group's rows, weights, count and weighted total once per group.
  `.calibrated_freq_cell()` takes that list and sums over the group's rows
  only. `.freq_cell()` picks the route from the call context's `taylor`
  and `replicate` flags, so a cell runs no `S7::S7_inherits()` test on the
  Taylor, replicate and nonprob routes.
- `R/analysis-freqs.R`: `get_freqs()` reads the nonprob weights once per
  call and builds the group list once per group combination.
- `tests/testthat/test-analysis-freqs.R`: one block compares six scenarios
  with the values recorded on `develop` (estimate 1e-10, SE 1e-8, CI bounds
  1e-6, other numeric columns 1e-8, attributes identical). The
  unsupported-class block passes a context to `.freq_cell()`.
- `tests/testthat/helper-nonprob-freqs.R`: the six scenarios and their
  expected warnings: ungrouped, grouped with an empty cell, a single-level
  group, a one-row group (SE `NA`), two variables with `NA` kept, and a
  domain.
- `tests/testthat/fixtures/nonprob-freqs-develop.rds`: the values, recorded
  at `6034ebb` before the change.
- `data-raw/nonprob-freqs-golden.R`: the fixture generator.

The SRS-fallback warning, its class, its text and its test are unchanged.
It is still raised from inside the cell loop, so its order relative to the
other warnings is the same.

## Changes

- perf: the calibrated cell's group work runs once per group combination,
  and its sums run over the group's rows only
- perf: `.freq_cell()` routes on the call context's flags, not on two to
  four `S7::S7_inherits()` tests per cell
- test: an equivalence block against values recorded on `develop`, with its
  fixture and generator

## Why the sums are exact

`get_freqs()` builds the cell numerator inside the denominator: a level is
`NA` only when `na.rm = FALSE`, and then the denominator is the whole group.
So every row outside the group has numerator 0, and its term in each sum is
an exact zero. `sum()` adds in order, so dropping those terms gives the same
value to the last bit.

## Timings

Measured on Windows 11 x64 (build 26300), R 4.6.1, 16 cores, with
`pkgload::load_all()`, on `develop` at `6034ebb`. `bench` is not installed.
`develop`'s two changed files were loaded into a side environment, and the
old and new `get_freqs()` ran in alternating batches of 20 calls in one
process; each figure is the median of 41 batches, in ms per call. Two other
sessions ran tests at the same time, so absolute figures move by about 10%
between runs; the cut stayed between 28% and 32% over five runs.

Data: n = 2,000, `q1` and `race` uniform on 1 to 5, lognormal weights; no
cell has fewer than 30 rows.

| Call | `develop` | This branch | Cut |
|---|---|---|---|
| nonprob, `get_freqs(d, q1, group = race)` | 9.74 | 6.72 | 31% |
| nonprob, `get_freqs(d, q1)` | 2.76 | 2.35 | 15% |
| Taylor, `get_freqs(d, q1, group = race)` | 14.85 | 13.99 | 6% |
| nonprob grouped, `develop` with a constant cell function (floor) | 5.40 | | |

The issue's figure for the nonprob grouped call, 0.42 s, was measured
before #398.
