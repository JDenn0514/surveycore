# Changelog: refactor/vctrs-group-codes

**Branch:** `refactor/vctrs-group-codes`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 1 of "Recommended order of work" in `plans/speed-profile.md`
(hotspot 1). `.build_cluster_matrices()` and `.degf_taylor()` made their
stratum and PSU codes with `interaction()`, `tapply()`, `factor()` and
`paste()`. Each of these calls `as.character()` on every row, on every
analysis call. They now use `vctrs`: `vec_group_id()` and
`vec_unique_loc()` for the codes and the PSU counts, and
`vec_unique_count()` for the degrees of freedom.

The new helper `.group_codes()` (`R/utils.R`) numbers the groups in the
order that `as.integer(interaction(..., drop = TRUE))` gave. It sorts only
the distinct keys, so the cost is small. The order matters:
`.svy_onestage()` adds the strata in code order and names a lonely stratum
by its code in the `survey.lonely.psu = "fail"` error. With the same codes,
every variance and every message is the same as before.

The columns of `clusters_mat` and `strata_mat` are dense codes 1..G, so step
6 (`.svy_onestage()`) can use them as group indexes without recoding them.
`.svy_onestage()` is not changed here.

`vctrs` is a new entry in Imports (`>= 0.5.0`). dplyr and tibble already
import it.

## Files Modified

- `R/utils.R`: new `.group_codes()`; `.build_cluster_matrices()` uses it,
  and counts the units in each parent with `vec_unique_loc()` and
  `tabulate()`
- `R/analysis-helpers.R`: `.degf_taylor()` counts distinct PSUs and strata
  with `vec_unique_count()`
- `DESCRIPTION`: `vctrs (>= 0.5.0)` in Imports
- `tests/testthat/test-variance-taylor.R`: the codes equal the
  `interaction()` codes for character, factor and double columns, with
  `nest` on and off; 0-row data
- `tests/testthat/test-analysis-helpers.R`: `.degf_taylor()` counts PSUs
  within strata when PSU ids repeat across strata

## Changes

- refactor: `.group_codes()` makes interaction-ordered codes with `vctrs`
- refactor: `.build_cluster_matrices()` and `.degf_taylor()` use `vctrs`
  in place of `interaction()`, `tapply()` and `paste()`
- test: code equality with `interaction()`, 0-row data, and the
  `.degf_taylor()` count when PSU ids repeat across strata

## Release note

* Taylor-series analysis functions are faster. surveycore now makes the
  stratum and PSU codes for the variance and the design degrees of freedom
  with `vctrs`. On `nhanes_2017`, `get_means()`, `get_freqs()`,
  `get_quantiles()`, `get_ratios()` and `get_corr()` are several times
  faster. Every estimate, standard error and message is the same.

## Verification

`run-gates.sh --tests` on this tree: `[ FAIL 0 | WARN 0 | SKIP 2 |
PASS 17441 ]`, `R CMD check` with the 2 known NOTEs. The oracle tests and
the golden cell tests pass with the tolerances unchanged.

`bench/01-real-data.R` medians (ms), base `b5c3d464` against this branch,
each installed byte-compiled into its own library, run under the job lock:

| function | case | before | after | speed-up |
| --- | --- | ---: | ---: | ---: |
| `get_means()` | nhanes 1 var | 77.8 | 23.4 | 3.3x |
| `get_means()` | nhanes by race x gender (12) | 124.5 | 80.6 | 1.5x |
| `get_freqs()` | nhanes race (6 levels) | 77.1 | 29.3 | 2.6x |
| `get_quantiles()` | nhanes 3 probs | 281.4 | 72.0 | 3.9x |
| `get_ratios()` | nhanes | 118.5 | 79.0 | 1.5x |
| `get_corr()` | nhanes 3 vars | 240.7 | 74.0 | 3.3x |
| `survey_glm()` | nhanes gaussian 3 terms | 98.6 | 33.6 | 2.9x |
| `survey_glm()` | nhanes quasibinomial 3 terms | 103.2 | 58.6 | 1.8x |

The replicate rows do not use these helpers and stay within 10%. The
agreement check against `survey` gives the same differences as before.
