# Changelog: fix/twophase-na-emptied-psu

**Branch:** `fix/twophase-na-emptied-psu`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #485

## Summary

On a two-phase design with `method = "approx"` or `"simple"`, a phase 1
unit whose phase 2 rows all have an `NA` outcome now leaves the design, as
`survey`'s `na.rm = TRUE` does. `survey` subsets the design to the rows with
an outcome; `survey:::onestrat.phase1()` then pads the missing unit with a
zero total and a phase 2 fraction of 1. surveycore kept the unit's zero
total with its own fraction. The SE now matches `survey` for `get_means()`,
`get_totals()`, `get_freqs()`, `get_ratios()`, `get_variance()`,
`get_covariance()` and `survey_glm()`, each checked against `survey`.
`get_corr()` drops the same rows; it has no `survey` oracle here.

A stratum whose phase 2 rows all have an `NA` outcome leaves the design too,
at phase 1 and at phase 2. Its influence is zero, so this changes the result
only through the lonely-PSU rules: under `"average"` it leaves the count of
strata, and under `"fail"` a lonely stratum emptied by `NA` no longer stops.

Rows outside a domain or a group cell keep their zero-influence form. The
rule is: drop the rows with an `NA` outcome from the design, then estimate
the domain with zero influence outside it. A unit that has a phase 2 row
with an outcome stays in the design with its own fraction, in or out of the
domain. Only rows dropped as `NA` outcomes change. All the functions above,
`survey_glm()` included, drop the same rows, so a domain mean has one SE.

`method = "full"` already matched `survey` here and does not change.

## Changes

- `fix(variance)`: `.twophasevar()` takes `dropped`, the rows the analysis
  drops as `NA` outcomes. The phase 1 term gives an emptied unit a fraction
  of 1 at each stage (`.twophase_usu_dropped()`) and leaves out an emptied
  stratum. The phase 2 term leaves out an emptied phase 2 stratum.
- `fix(analysis)`: the two-phase cells of `get_means()`, `get_totals()`,
  `get_variance()`, `get_covariance()`, `get_corr()` and `get_freqs()` pass
  the rows with an `NA` in the analysis variables. `get_ratios()` marks them
  in the linearized column. `survey_glm()` passes the rows with an `NA` in
  a model variable: in the domain, the rows `na.action` dropped; outside
  it, the rows with an incomplete model frame.
- `test(variance)`: oracle tests against `svymean()`, `svytotal()`,
  `svyratio()`, `svyvar()` (variance and covariance) and `svyglm()` with
  `na.rm = TRUE`; a group cell; an emptied stratum under `"fail"`; an
  emptied SSU at stage 2 of a two-stage phase 1 with an fpc.

## Files Modified

- `R/variance-twophase.R`
- `R/analysis-means-helpers.R`
- `R/analysis-totals-helpers.R`
- `R/analysis-variance-helpers.R`
- `R/analysis-covariance-helpers.R`
- `R/analysis-freqs-helpers.R`
- `R/analysis-freqs.R`
- `R/analysis-ratios-helpers.R`
- `R/glm.R`
- `tests/testthat/test-variance-twophase.R`
- `changelog/fix-twophase-na-emptied-psu.md`

## Published numbers that move

SEs only, on approx and simple designs where `NA` outcomes empty a phase 1
unit or a stratum. Point estimates do not move. `survey` 4.5.

`make_survey_data(design = "twophase", n = 300, n_psu = 30, n_strata = 3,
seed = 485)`, with one PSU per stratum outside phase 2 and `y1` `NA` in both
phase 2 rows of one PSU:

| Estimate | Before | After | `survey`, `na.rm = TRUE` |
|---|---|---|---|
| mean of `y1` | 0.982151072 | 0.981597552 | 0.981597552 |
| total of `y1` | 12245.6982 | 12159.81837 | 12159.81837 |
| `survey_glm(y1 ~ y2)`, slope | 0.8798848676 | 0.8798064481 | 0.8798064481 |

The issue #473 test of a lonely stratum with every `y1` `NA`, under
`"average"` (`tests/testthat/test-variance-twophase.R`): SE of the total
19862.10165 before, 18586.70687 after, which is `survey`'s
`svytotal(na.rm = TRUE)`. That test asserted `survey`'s zero-filled form
before; it now asserts the `na.rm = TRUE` form.

## Where survey differs

- `survey` warns "Stratum has only one PSU" when `NA` leaves one unit of a
  stratum in its subset; surveycore does not.
- Under `"average"` with `options(survey.adjust.domain.lonely = TRUE)`,
  `survey` gives `NA` for such a stratum. surveycore does not read that
  option.

## Decision

Option 1 of #485, the maintainer's choice (comment on the issue,
2026-12-15): match `survey`'s `na.rm = TRUE` result, where a phase 2 unit
emptied by `NA` outcomes leaves the design. Domains keep the zero-influence
form.

## Review

One review pass (opus, fresh context). It found one defect: `survey_glm()`
dropped only the `NA` rows inside the domain, while `get_means()` dropped
them in every row, so one domain mean had two SEs (0.982151072 against
0.981597552). `survey_glm()` now drops the same rows, with a test. The
review found the rest matching `survey`'s `na.rm = TRUE` to about 1e-15:
approx and simple, `ids2`, `strata2 = strata`, phase 1 and phase 2 strata
emptied under all five `lonely.psu` options, a two-stage phase 1 with an
`fpc`, `get_ratios()` with an `NA` denominator, `survey_glm()` with an `NA`
predictor, `NaN` outcomes, and `method = "full"` (unchanged). Outputs with
`NA` as a level or in a group variable are unchanged. It also listed older
differences that do not involve `NA` (`strata2` that crosses the phase 1
strata, and the #526 two-stage fraction).
