# Changelog: refactor/s4-freqs-engine

**Branch:** `refactor/s4-freqs-engine`
**Status:** Complete
**Date:** 2026-12-18

## Decision

Step S4 of the speed and code-health round 2 (the `get_freqs()` section of
the round-2 speed report). It follows the S3 decision in
`changelog/refactor-cell-engine.md`.

- `get_freqs()` on a `survey_taylor` or `survey_replicate` design computes
  every (variable, cell, level) proportion in one pass over the rows, on the
  S3 cell engine. The engine helpers are extended, not copied.
- The estimator does not change. Each sum is added in the order and
  precision of the per-cell path: the weight totals with `colSums()` on each
  cell's rows, the PSU totals of the influence values and the replicate
  totals with `rowsum()` or `crossprod()` in row order. So the results are
  the per-cell path's to the last bit on every case measured, and no
  tolerance changes.
- The Taylor variance is one `.svy_onestage()` call on the PSU totals of
  every column. The replicate estimates of every column come from one
  `rowsum()` of the replicate matrix keyed by (cell, level), over one
  keyed by cell (one `crossprod()` when there is one cell).
- Plain R only. No C code, nothing stored on the design, nothing cached.
- These inputs keep the per-cell path, unchanged: a design that is not
  `survey_taylor` or `survey_replicate`; a calibrated design; a multistage
  design with a population size; `na.rm = FALSE`; a non-finite weight; a
  population size that is `NA` or varies within a stratum; an unknown
  `survey.lonely.psu` value; a main weight the class validator refuses; a
  call in which no variable has a non-`NA` value; a variable column that is
  not atomic; a factor with an explicit `NA` level; a live column whose
  replicate estimates are `NA` in every replicate (the per-cell path aborts
  on it inside its loop, before the all-NA warning of a later variable).
- The engine covers every other option: one or several variables,
  `names_to`, `values_to`, `label_vars`, `label_values`, `n_weighted`,
  `variance`, `conf_level`, `decimals`, `name_style`, levels with no row in
  a cell, unused factor levels, `NA` values, `NA` group values, empty and
  partial domains, single-level groups (the warning comes from
  `.run_cells()` before the cell step) and single-PSU strata.
- Conditions keep their class, text, call and order: the single-level
  warning (the `get_freqs()` wording), the mixed-preface warning, the
  all-NA warning of each variable with no level (in variable order), the
  lonely-PSU rules, the all-NA replicate abort, the small-cell warning.

## Summary

`get_freqs()` on an uncalibrated Taylor or replicate design now computes
every cell and level in one pass. On 1e5 rows it takes 1.4 to 3.3 times less
time and 1.8 to 2.5 times less memory. Other inputs keep the per-cell path,
unchanged.

- `R/analysis-freqs-helpers.R`: `.freq_cells()` tries the engine
  (`.freq_cells_engine()`) and otherwise runs the old body, now named
  `.freq_cells_by_cell()`. New: `.freq_var_engine()` (the proportions,
  SRS variance, Taylor PSU totals or replicate estimates of one variable),
  `.freq_engine_combine()` (one variance step over every variable),
  `.freq_level_display()`, and two helpers both paths share,
  `.warn_all_na_freqs()` and `.freq_var_display()`. `get_freqs()` did not
  change.
- `R/analysis-helpers.R`: `.cell_engine_keep()` restricts an engine setup to
  some rows, so `get_freqs()` builds the PSU frame and the replicate matrix
  once for all its variables. `.cell_engine_counts()` computes the counts of
  each cell for `.cell_engine_setup()` and `.cell_engine_keep()`.
  `.cell_engine_psu_totals()` sums the influence matrix of a call with one
  cell by PSU as it is, with no zero-padded copy; the sums have the same
  bits.
- The test fixtures of `test-analysis-cell-engine.R` moved to
  `helper-cell-engine.R`, so the new `test-analysis-freqs-engine.R` uses
  them too.

## Output changes

None measured. On 25 scratch scenarios, on every block of the new test
file and on 49 of the reviewer's 51 scenarios, the engine result is
`identical()` to the per-cell result, warnings included; the other two are
the review findings below, fixed. The golden file `test-analysis-cell-equivalence.R` (tolerance
1e-12) passes unchanged.

## Measurements

`bench::mark()`, 25 runs, `filter_gc = FALSE`, median time and
`mem_alloc`. `develop` (`105ea44f`) and this branch were installed into
scratch libraries and run back to back on one Windows 11 laptop (R 4.6.1).
`make_big(1e5, n_rep = 80)`: 1e5 rows, 3,000 PSUs, 80 bootstrap
replicates, `cat5` with 5 levels; `_g4` is `group = g1` (4 cells). The `_1k`
cases are `make_big(1000, n_strata = 20, psu_per_stratum = 5, n_rep = 20)`.

| Case | develop ms | branch ms | Speed-up | develop MB | branch MB |
|---|---|---|---|---|---|
| freqs_tay | 70.0 | 48.5 | 1.4 | 108 | 59.1 |
| freqs_tay_g4 | 211 | 82.1 | 2.6 | 285 | 121 |
| freqs_rep | 358 | 108 | 3.3 | 244 | 96.1 |
| freqs_rep_g4 | 359 | 121 | 3.0 | 355 | 127 |
| freqs_tay_1k | 3.78 | 3.44 | 1.1 | 1.09 | 0.61 |
| freqs_tay_1k_g4 | 6.54 | 4.60 | 1.4 | 2.95 | 1.34 |
| freqs_rep_1k | 3.40 | 2.92 | 1.2 | 1.10 | 0.53 |
| freqs_rep_1k_g4 | 7.47 | 5.76 | 1.3 | 2.28 | 0.91 |

`freqs_tay_1k` moves within noise at 25 runs. Three alternating runs of
1,000 iterations each gave develop 3.94, 3.20 and 3.87 ms against the
branch 3.66, 2.93 and 3.64 ms.

## Review

One review pass (a fresh agent, the brief in `github-strategy.md`) compared
the two paths on 51 scenarios. 49 were bit-identical. It found:

- A factor with an explicit `NA` level (`addNA()`, `factor(exclude =
  NULL)`). The per-cell path compares with `==`, which never matches `NA`,
  so it gives that level a proportion of 0, n 0 and SE 0 and keeps its rows
  in the denominator. The engine matched the level with `match()` and gave
  its real share, as `survey::svymean()` does. Fixed by keeping today's
  output: `match(incomparables = NA)` sends that input to the per-cell
  path. The old result is wrong against `survey` (the levels sum to less
  than 1); that is a separate fix.
- A non-atomic variable column after an all-NA variable: the engine's level
  search raised the column's error before the all-NA warning of the earlier
  variable. Fixed: a non-atomic column sends the call to the per-cell path
  before the level search.

Both have a test in `test-analysis-freqs-engine.R`.

## macOS test fix

`develop` failed on arm64 macOS (run 50331104024, R 4.6.2) in the
`test-analysis-cell-engine.R` block "a replicate group of one repeated
value gets the per-cell deff": the deff of group "a" only, 11,873 against
11,311 and two more pairs. That deff is rounding noise over rounding noise.
The cause is the replicate SE, not `long double`. The per-cell replicate
path adds replicate weight times value in a BLAS product (`crossprod()` for
means, `%*%` for ratios); the engine multiplies first and adds with
`rowsum()`. A BLAS that fuses each multiply and add rounds differently, so
the two noise SEs differ. The SRS variance is noise there too, but the same
noise on both paths: `sum()` and `colSums()` add plain doubles in the same
order without `long double`. The Taylor block on the same data, which has no
BLAS step, passed on macOS.

The block now compares group "a"'s deff only when
`engine_rep_products_agree()` (in `helper-cell-engine.R`) finds that the
BLAS products give `rowsum()`'s bits on the block's own data. Every other
value, and the deff of the other groups, is compared on every platform.
`expect_engine_matches()` gained `unset`, a function that sets the left-out
values to `NA` on both results. The freqs engine has no such step: its
replicate totals multiply by 1 or 0, which every BLAS gives exactly, so no
freqs test needs the guard.

The same split could in principle move a replicate ratio whose
denominator total cancels to exactly 0 in a replicate (`NA` on one path, a
large value on the other). No such case is known; it needs mixed-sign x
values that cancel exactly in a replicate but not in the full sample.

## Cyclomatic complexity

`cyclocomp::cyclocomp()`, before and after. A dash is a function that did
not exist.

| Function | Before | After |
|---|---|---|
| `.freq_cells()` | 23 | 1 |
| `.freq_cells_by_cell()` (old `.freq_cells()` body) | - | 20 |
| `.freq_cells_engine()` | - | 13 |
| `.freq_var_engine()` | - | 10 |
| `.freq_engine_combine()` | - | 2 |
| `.freq_level_display()` | - | 3 |
| `.freq_var_display()` | - | 4 |
| `.warn_all_na_freqs()` | - | 1 |
| `.cell_engine_setup()` | 12 | 12 |
| `.cell_engine_counts()` | - | 1 |
| `.cell_engine_keep()` | - | 4 |
| `.cell_engine_psu_totals()` | 9 | 11 |

## Changes

- refactor(analysis): compute frequencies for all cells in one pass
- fix(analysis): keep the per-cell result for an explicit NA factor level
  (the review findings)
- test(analysis): compare a noise deff only where the BLAS rounds as
  rowsum() does (the macOS failure on develop)

## Files Modified

- `R/analysis-freqs-helpers.R`, `R/analysis-helpers.R`.
- `tests/testthat/helper-cell-engine.R` (new: the fixtures moved out of
  `test-analysis-cell-engine.R`), `tests/testthat/test-analysis-cell-engine.R`,
  `tests/testthat/test-analysis-freqs-engine.R` (new: routes, engine against
  the per-cell path, grouped oracles against `survey::svyby()`).
