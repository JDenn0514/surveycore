# Changelog: fix/deff-svyvar-448

**Branch:** `fix/deff-svyvar-448`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #448

## Summary

Closes #448. The design effect (`deff`) of `get_means()`, `get_totals()`,
`get_ratios()`, `get_freqs()` and `get_effective_n(method = "deff")` now
divides the design variance by the variance under a simple random sample
drawn with replacement. That SRS variance is the weighted variance estimate
of the variable (`survey::svyvar()`) divided by n. It was the unweighted
sample variance divided by n. The new value is the design effect of
`survey::svymean(deff = "replace")`, `svytotal()`, `svyratio()` and
`svyby()` with `deff = "replace"`.

This changes published numbers. Every `deff` value moves, and every
`get_effective_n(method = "deff")` value moves with it. Estimates, SEs and
intervals do not change. On the reproduction in the issue (stratified
cluster design, 400 rows):

| Value | deff |
|---|---|
| surveycore before | 1.5577 |
| surveycore after | 1.5254 |
| `svymean(deff = "replace")` | 1.5254 |
| `svymean(deff = TRUE)` | 1.6780 |

The new `deff` agrees with `survey` to about 1e-14 on Taylor, replicate (BRR)
and calibrated designs, on the whole sample, a domain and groups, for means,
totals, proportions, Taylor and calibrated ratios, and effective n. It also
agrees on two-phase `method = "full"` means and proportions on the whole
sample, when the variable has no `NA` in phase 2.

## Decision

The maintainer chose `deff = "replace"` over `deff = TRUE` (the coordinating
session, 2026-12-15). `deff = TRUE` also multiplies the SRS variance by
`1 - n / N`. On weights that sum to the sample size that factor is 0 or close
to 0. Three bundled datasets have such weights: `gss_2024` (3309 rows, weights
sum to 3309), `pew_npors_2025` and `ns_wave1`. On `gss_2024`, mean age by
degree, `deff = TRUE` is 21.3, 69.1 and three `NA`; `deff = "replace"` is
2.07, 2.40, 1.86, 2.31 and 2.53. On weights that sum to a large population
the two differ by less than n / N (NHANES: 3e-5).

## Files Modified

- `R/utils.R` — new `.srs_mean_var()`: the weighted variance over n, or `NA`
  for fewer than 2 rows. A linearization design counts the rows with a
  nonzero weight, a replicate design counts every row, as `survey` does.
- `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`,
  `R/analysis-ratios-helpers.R`, `R/analysis-freqs-helpers.R` — every
  Taylor, replicate, two-phase and nonprob cell takes its SRS SE from
  `.srs_mean_var()`. A total multiplies it by N, a ratio by N over the
  denominator total, and a proportion uses the 0/1 indicator of the level.
- `R/analysis-means.R`, `R/analysis-totals.R`, `R/analysis-ratios.R`,
  `R/analysis-freqs.R` — a "Design effect" section in the roxygen.
- `R/analysis-effective-n.R` — the details name the SRS variance.
- `man/` — regenerated for the five functions.
- `tests/testthat/test-analysis-deff.R` — new. Oracle blocks against
  `deff = "replace"` (with the SE) for Taylor, BRR and calibrated designs on
  the whole sample, a domain and groups; `gss_2024`, whose weights sum to n;
  scale invariance of the weights; a one-row group; two-phase `"full"`
  means. Golden values for the cells with no `survey` reference (below).
- `tests/testthat/fixtures/analysis-cell-golden.rds` — the `deff` column of
  142 freqs, means, totals and ratios entries, and `n_eff` and `deff` of
  `effn/tay`, copied from a recording on this branch. No other column and no
  warning changed.
- `tests/testthat/fixtures/nonprob-freqs-develop.rds` — re-recorded on this
  branch; only the `deff` column of the six entries moved.
- `tests/testthat/helper-cell-golden.R`, `tests/testthat/test-analysis-freqs.R`,
  `data-raw/nonprob-freqs-golden.R` — comments record the re-recordings.
- `plans/survey-parity.md` — the `DEFF` and `DEFFN` rows say what changed
  and what still differs.
- `tests/testthat/_snaps/effective-n.md` — the two `method = "deff"` print
  snapshots, re-recorded; only the `n_eff` and `deff` values moved.
- `vignettes/surveycore-vs-survey.Rmd` — the `survey` and `srvyr` calls in
  the uncertainty section use `deff = "replace"`, so they compare like with
  like.

## Changes

- Compute the `deff` SRS variance from the weighted variance, as
  `survey`'s `deff = "replace"` (issue #448)
- A cell with one row has `deff` `NA`, as `svyvar()` gives. Before, a Taylor,
  replicate or two-phase cell gave `Inf` next to other cells.

## Release note

The `deff` column of `get_means()`, `get_totals()`, `get_ratios()` and
`get_freqs()`, and `get_effective_n(method = "deff")`, now use the weighted
variance of the variable for the simple-random-sample variance, and match
`survey`'s `deff = "replace"`. Before, they used the unweighted variance.
Most design effects move by a few percent; estimates and standard errors do
not change (#448).

## Not matched

- **Replicate ratios.** `svyratio()` on a replicate design puts the replicate
  variance of the linearized total `y - R x` in the `deff` numerator.
  surveycore puts the ratio's own replicate variance there, the variance it
  reports as the SE. The SRS variances agree. The difference is the ratio's
  non-linearity across replicates: 1.3% on the BRR test frame. `survey` 4.5's
  replicate `svyratio(deff = "replace")` stops with an error, so these cells
  have golden values and an oracle block that builds the same quotient from
  `survey`'s parts.
- **Two-phase other than `"full"` means.** `survey`'s two-phase totals give
  0.0116 and its `approx` `deff` gives 0 on `pbc`, so neither is a usable
  reference. These cells have golden values.
- **Two-phase domains, groups and `NA`.** `svymean()` on a two-phase design
  takes n as every phase-2 row, also for a domain, a group, or a variable
  with `NA` in phase 2. surveycore takes the cell's rows, as `survey` does on
  a one-phase design. The SEs agree; `survey`'s `deff` is surveycore's times
  n_phase2 / n_cell (2.01 against 0.99 on a `pbc` domain of 140 of 284 rows).
  A test pins that ratio and the golden values.
- **`survey_nonprob`.** `survey` has no such class. These cells have golden
  values. The SRS path gives the same `deff` as
  `svydesign(ids = ~1, weights = ~wt)`.

## Review

One review pass ran on the first two commits. It confirmed the match with
`survey` on Taylor, BRR, JK1 (`mse = TRUE`), linear, post-stratified and
raked calibration, the nonprob SRS path, `NA` values with `na.rm = TRUE` and
`FALSE`, an empty domain, a one-row cell and a single-level group. It found
two defects, both confirmed and fixed: the two `get_effective_n()` print
snapshots were not re-recorded, and the two-phase domain, group and `NA`
difference above was not documented. It also found the vignette comparison
with `deff = TRUE`.
