# Changelog: fix/nonprob-domain-totals

**Branch:** `fix/nonprob-domain-totals`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Closes #438. On a `survey_nonprob` design with no replicate weights,
`get_totals()` and `get_ratios()` now compute the standard error of a domain
or group with the full-sample domain estimator that `survey` uses. Before,
they treated the domain as a separate sample. The domain SE from
`get_totals()` was far too low: 3.6 times too low on a domain of 5 of 100
rows.

This changes published numbers. Every domain and group SE on this route
moves, and the `var`, `cv`, `moe` and confidence interval columns move with
it. The estimate does not change. A call with no domain, no group and no
`NA` values in the variables does not change. A call where `na.rm = TRUE`
drops rows does change, because the dropped rows make the rest a domain:
`get_totals()` on 97 of 100 rows rose by 9% in one fixture.

- `get_totals()` domain SEs rise, by a large amount for small domains.
- `get_ratios()` domain SEs fall a little: 10% on 5 of 100 rows, 2% on 20 of
  100 rows. Only the `n/(n-1)` factor changed for ratios, because the
  linearized values already sum to zero over the domain.
- A one-row domain now has a finite SE in place of `NA`. For a total it
  equals the absolute value of the total, as `survey::svytotal()` reports.
  For a ratio it is `0`.

## Decision

Match `survey`'s domain estimator, as issue #438 proposes. `survey` keeps all
`n` rows of the sample: `z_i = w_i * y_i` inside the domain and `0` outside,
centred on the mean over all `n` rows, with the factor `n/(n-1)`. This is
the estimator `.taylor_total_cell()` already uses on an SRS design.

## Files Modified

- `R/analysis-totals-helpers.R` — `.calibrated_total_cell()` builds `z` over
  all rows, with zeros outside the domain, and takes the mean and the
  factor from the full sample. The one-row early return is gone. `se_srs`
  stays on the domain count, and is `NA` for one row, so the design effect
  is `NA` there and not `Inf`.
- `tests/testthat/test-analysis-totals.R` — the block that pinned
  `se = NA` for one row now pins `se = |total|` and `deff = NA`. New oracle
  blocks against `svytotal()` and `svyby()`: domains of 1, 5, 20 and 45 of
  100 rows, the population-size path, a grouped call with groups of 5, 20,
  45 and 30 rows, a domain with `NA` values and `na.rm = TRUE`, the whole
  sample, and the whole sample with `NA` values and `na.rm = TRUE`. The
  empty-domain block now also asserts `NA` for the SE and the interval.
- `tests/testthat/fixtures/analysis-cell-golden.rds` — the `totals/np_srs`
  entry is re-recorded on this branch. It is a grouped nonprob
  `get_totals()` call, so its variance columns move; its total, `n` and
  `n_weighted` do not. No other entry changed.
- `tests/testthat/helper-cell-golden.R` — a comment at that scenario says
  why its entry was re-recorded.
- `tests/testthat/test-analysis-ratios.R` — new oracle blocks against
  `svyratio()` and `svyby()`: domains of 5, 20 and 45 of 100 rows, the same
  grouped call, and a one-row domain.

## Changes

- Use the full-sample domain estimator for calibrated domain totals and
  ratios, matching `survey` (issue #438)
- Return a finite SE for a one-row calibrated domain total, as `survey`
  does
- Pin estimate, SE and both interval bounds against `survey` for domains,
  groups and the population-size path

## Verification

Measured against `survey` 4.5 on
`make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 706)`, domain =
first k rows, oracle `subset(svydesign(ids = ~1, weights = ~wt), dom)`.

| k | `get_totals()` SE before | after | `svytotal()` |
|---|---|---|---|
| 1 | `NA` | 964.5969 | 964.5969 |
| 5 | 542.558 | 1957.544 | 1957.544 |
| 20 | 781.607 | 3016.362 | 3016.362 |
| 45 | — | 4038.378 | 4038.378 |
| 100 | 2408.637 | 2408.637 | 2408.637 |

`get_ratios()` agrees with `svyratio()` to the SE tolerance of 1e-8 at every
k above.

## Release note

On a non-probability design without replicate weights, `get_totals()` and
`get_ratios()` now compute domain and group standard errors with the same
full-sample domain estimator as `survey`. Domain SEs from `get_totals()` were
too low, by a factor of 3.6 on a domain of 5 of 100 rows; they now rise.
Domain SEs from `get_ratios()` fall slightly. A one-row domain total now has
a finite SE. Whole-sample results change only where `na.rm = TRUE` drops
rows with `NA` values (#438).

## Not changed

The design effect for a domain total still disagrees with
`svytotal(deff = TRUE)`, and it disagrees on the whole sample too (5.53
against 6.00 at k = 100). `se_srs` uses a different SRS variance from
`survey`'s. That is a separate defect.
