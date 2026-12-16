# Changelog: refactor/onestage-vectorise

**Branch:** `refactor/onestage-vectorise`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 6 of "Recommended order of work" in `plans/speed-profile.md`
(hotspot 1). `.svy_onestage()` (vendored from `survey:::onestage`) looped
over strata in R: `tapply()` on `factor(strata)`, one `.svy_onestrat()`
call per stratum, and a second `tapply()` for `lonely.psu = "adjust"`. It
now sums every stratum term in one pass: one `rowsum()` for the PSU totals,
one `rowsum()` for the stratum sums, and one `crossprod()`. It uses the
integer codes that `.build_cluster_matrices()` makes (step 1, #549) as bin
indexes, so no code is made twice.

Each stratum term is computed in closed form. A stratum with fewer observed
PSUs than its `sampsize` (a PSU emptied by `na.rm`) adds one row for the
zero PSU totals that the loop padded in. Under `"adjust"`, a stratum with
one observed PSU is centred on the stage mean, as before. The `"fail"`
error names the same stratum as before, and certainty strata (f = 0) still
give a zero term before the PSU count is checked.

## Decision

The issue text is step 6 of the plan. The loop stays as
`.svy_onestage_loop()`, unchanged, and `.svy_onestage()` calls it for the
inputs that the closed form does not cover exactly:

- a non-finite value in the influence matrix: the loop drops a stratum
  element by element, which `.taylor_cell_se()` depends on;
- strata or `nPSU` that are not whole numbers or hold `NA`: `factor()`
  merges near-equal doubles such as `0.3` and `0.1 + 0.2`, and the loop
  pads a fractional PSU count down. Every caller passes whole-number codes
  and counts;
- a `lonely.psu` value outside the five known ones (the loop errors only
  when it reaches a stratum with one PSU);
- `NA` in the finite population correction, or a correction that
  is not constant within a stratum. The loop pairs per-PSU scales in
  first-appearance order with `rowsum()` totals in sorted order; the
  constructors refuse such a correction, but two-phase phase 2 does not.

The FPC branches, the later-stage recursion in `.svy_multistage()` and
every `lonely.psu` value go through the new code. surveycore does not read
`survey.adjust.domain.lonely`, before or after.

## Files Modified

- `R/variance-taylor.R`: new `.svy_onestage()` and `.onestage_bins()`; the
  old `.svy_onestage()` renamed `.svy_onestage_loop()`
- `VENDORED.md`: rows for `.svy_onestage()` and `.svy_onestage_loop()`
- `tests/testthat/test-variance-taylor-onestage.R`: new

## Changes

- refactor: `.svy_onestage()` has no loop over strata
- test: `survey::svyrecvar()` oracles for `"remove"`, `"adjust"`,
  `"certainty"` and `"average"` with single-PSU strata; sampling fractions;
  a census stratum; FPC at two stages; one stratum; an all-zero column; a
  PSU emptied by `NA` (against `svymean()`); the `"fail"` message; strata
  with fewer observed PSUs than `sampsize` under each value; clusters that
  repeat across strata; character and sparse codes; each loop fallback;
  300 random designs against the loop under every `lonely.psu` value;
  `survey.adjust.domain.lonely` has no effect

## Benchmarks

Medians in ms. Before is `origin/develop` at `1eadb8a2` (step 1
included), after is this branch, each installed into its own library.

`bench/02-scaling.R`, Taylor cases (300 strata, 3,000 PSUs):

| call | rows | before | after | speed-up |
| --- | ---: | ---: | ---: | ---: |
| `get_means()` | 1e6 | 2,753 | 520 | 5.3x |
| `get_means()` by g1 (4) | 1e6 | 3,410 | 1,065 | 3.2x |
| `get_totals()` | 1e6 | 2,160 | 279 | 7.7x |
| `get_freqs()` cat5 | 1e6 | 2,927 | 957 | 3.1x |
| `get_quantiles()` | 1e6 | 7,588 | 1,880 | 4.0x |
| `get_corr()` 3 vars | 1e6 | 7,519 | 1,629 | 4.6x |
| `survey_glm()` gaussian | 1e6 | 4,788 | 2,659 | 1.8x |
| `get_means()` | 1e5 | 295 | 36 | 8.2x |

The plan estimated a 1e6-row mean near 0.3 s; this branch gives 0.52 s.

`bench/01-real-data.R`, Taylor rows:

| call | before | after | speed-up |
| --- | ---: | ---: | ---: |
| `get_means()` gss 1 var | 17.9 | 3.2 | 5.6x |
| `get_means()` nhanes 1 var | 22.9 | 8.1 | 2.8x |
| `get_means()` nhanes by race x gender (12) | 86.8 | 49.2 | 1.8x |
| `get_freqs()` nhanes race | 32.8 | 13.2 | 2.5x |
| `get_quantiles()` nhanes 3 probs | 78.6 | 26.3 | 3.0x |
| `get_ratios()` nhanes | 88.6 | 17.5 | 5.1x |
| `get_corr()` nhanes 3 vars | 93.6 | 23.3 | 4.0x |
| `survey_glm()` gaussian | 49.5 | 20.3 | 2.4x |

Replicate rows do not change. The kernel alone (`.svy_recvar()`, 2
columns, 1e6 rows, 300 strata): 1,990 to 110 ms under `"adjust"`, 290 to
90 ms under `"remove"`. A two-stage design with an FPC at each stage (1e5
rows), where the recursion in `.svy_multistage()` runs, goes from 1,590 to
1,220 ms.

## Release note

* Taylor-series standard errors are faster to compute. The variance step no
  longer loops over strata in R. Every estimate, standard error and message
  is the same.
