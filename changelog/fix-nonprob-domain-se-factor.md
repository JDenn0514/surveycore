# Changelog: fix/nonprob-domain-se-factor

**Branch:** `fix/nonprob-domain-se-factor`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Closes #437. On a `survey_nonprob` design without replicate weights, five
analysis paths took the `n/(n-1)` factor of a domain standard error from the
domain row count. `survey` takes it from the full sample. Every domain and
group SE was therefore too high, by
`sqrt((n_d/(n_d-1)) / (n/(n-1)))`. Point estimates were correct.

This is the defect #263 fixed in `get_means()`. The decision is the same:
match `survey`, and take the count from `nrow()` of the stored data. The
argument is in `changelog/fix-nonprob-domain-se.md`: rows outside the domain
have influence 0, but they are still terms of the sum of squares, and a sum
over `n` terms takes `n/(n-1)`. `survey:::onestrat` reads the count from
`design$fpc$sampsize`, which `[.survey.design2` keeps from the full sample.

**Published standard errors move.** Every domain or group SE from these
functions on such a design gets smaller, and so does its confidence interval:

| Function | Cell |
|---|---|
| `get_freqs()` | `.calibrated_freq_cell()` |
| `get_variance()` | `.nonprob_variance_cell()` |
| `get_covariance()` | `.covariance_pair_nonprob()` |
| `get_corr()` | `.vcov_pair_calibrated()` |
| `survey_glm()` | `.glm_calibrated_vcov()` |

`get_t_test()`, `get_diffs()`, `get_pairwise()` and `get_anova()` fit
`survey_glm()`, so their SEs, test statistics and p-values on a domain move
with it.

`get_ratios()` and `get_totals()` are not in this change. Their SE comes from
`.calibrated_total_cell()`, which issue #438 fixes.

### Details

- `survey_glm()`: the meat was `n_fit * var(scores)`, which is
  `n_fit/(n_fit-1)` times a sum centred on the fitted rows. It is now
  `n/(n-1)` times the sum of squares centred over all `n` rows, with score 0
  outside the fit. This is what `survey::svyglm()` computes on a subset
  design. The scores sum to about 0 at the solution, so the centring changes
  the result only at the level of the convergence tolerance.
- `get_freqs()`: a one-row group or domain now gives `se = 0`, as
  `survey::svymean()` does, where it gave `NA`. Its `deff` stays `NA`: one
  row has no sample variance. This matches `get_means()` after #265.
- `get_variance()`, `get_covariance()` and `get_corr()` still give `NaN` or
  `NA` for a one-row domain. `survey::svyvar()` needs two rows too.
- `se_srs`, used for the design effect, keeps the domain count. It is a
  different estimand.
- The count includes rows that `na.rm = TRUE` drops, as `survey` does. So a
  whole-sample call with `NA` outcomes also moves, by
  `sqrt((n/(n-1)) / (n_c/(n_c-1)))` with `n_c` complete rows. A whole-sample
  call with no `NA` does not move.
- Zero-weight rows count in the factor too, as `survey` counts them when they
  stay in the design. The constructor rejects zero weights, so they reach
  `@data` only by a direct write. `get_means()`, `get_freqs()` and
  `survey_glm()` already counted them; `get_variance()` and
  `get_covariance()` did not, and now do. The reported `n` still excludes
  them. The `get_variance()` zero-weight block in
  `test-analysis-variance-twophase-nonprob.R` built its oracle from a design
  with those rows removed; it now keeps them, which is the subset oracle
  #263 calls for.

## Release note

- `get_freqs()`, `get_variance()`, `get_covariance()`, `get_corr()` and
  `survey_glm()` on a `survey_nonprob` design without replicate weights now
  take the `n/(n-1)` factor of a domain or group standard error from the full
  sample, matching `survey` (#437). Domain and group SEs and confidence
  intervals get smaller: by 10.1% on a domain of 5 of 100 rows, 2.0% at 20
  rows and 0.6% at 45. `get_t_test()`, `get_diffs()`, `get_pairwise()` and
  `get_anova()` move with `survey_glm()`. A one-row group in `get_freqs()`
  now has `se = 0`, as in `get_means()`. Point estimates do not change.

## Files Modified

- `R/analysis-freqs-helpers.R`: `.calibrated_freq_group()` records
  `n_full`; `.calibrated_freq_cell()` uses it and computes a one-row SE
- `R/analysis-variance-helpers.R`: `.nonprob_variance_cell()` uses
  `nrow(data)`
- `R/analysis-covariance-helpers.R`: `.covariance_pair_nonprob()` uses
  `nrow(data)`
- `R/analysis-corr-helpers.R`: `.vcov_pair_calibrated()` uses `nrow(data)`
- `R/glm.R`: `.glm_calibrated_vcov()` uses `n/(n-1)` and centres over all
  `n` rows
- `tests/testthat/helper-nonprob-domain.R` (new): the 100-row frame and the
  oracle pair, a `survey_nonprob` design with a domain and
  `subset(svydesign(ids = ~1))` of the same frame
- `tests/testthat/test-analysis-{freqs,variance,covariance,corr}.R`,
  `tests/testthat/test-glm-numerical.R`: oracle blocks against `survey`
- `tests/testthat/test-analysis-variance-twophase-nonprob.R`: the
  zero-weight block keeps the zero-weight rows in its `survey` oracle
- `tests/testthat/test-analysis-variance.R`: also reformatted with `air`
- `tests/testthat/fixtures/nonprob-freqs-develop.rds`: re-recorded with
  `data-raw/nonprob-freqs-golden.R`; `helper-nonprob-freqs.R` and the
  generator's header say so

## Changes

- fix: take the `n/(n-1)` factor of a `survey_nonprob` domain SE from the
  full sample in five more cells
- test: oracle blocks at domains of 5 and 45 of 100 rows, per group on a
  grouped call with groups of 5, 40 and 55, on the whole sample, with `NA`
  rows for `get_variance()` and `survey_glm()`, a one-row domain for
  `get_freqs()`, and one block for the four `survey_glm()` callers

## Verification

Measured against `survey` 4.5 on
`make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 706)`, domain =
the first k rows, oracle `subset(svydesign(ids = ~1, weights = ~wt), dom)`.
SE ratio surveycore / `survey`:

| Function | k = 5 before | k = 45 before | k = 100 before | after, all k |
|---|---|---|---|---|
| `get_freqs()` | 1.11243 | 1.00623 | 1 | 1 |
| `get_variance()` | 1.11243 | 1.00623 | 1 | 1 |
| `get_covariance()` | 1.11243 | 1.00623 | 1 | 1 |
| `get_corr()` | 1.11243 | 1.00623 | 1 | 1 |
| `survey_glm()` slope | 1.11243 | 1.00623 | 1 | 1 |

After the change the SE, estimate and CI bounds agree with `survey` within
the tolerances of `.claude/rules/testing-surveycore.md`. `get_t_test()`'s
t statistic, `get_diffs()` and `get_pairwise()` SEs and `get_anova()`'s Wald
F agree too.

The `get_freqs()` golden fixture was re-recorded. Its ungrouped,
single-level and `na.rm = FALSE` scenarios did not move. In the grouped and
domain scenarios only the SE and the columns built from it moved, each SE by
the factor above to within 1.2e-16, and no `pct` moved.

### Also seen, not changed

`survey_glm()` uses `df = Inf` on a `survey_nonprob` design (documented in
`?survey_glm`); `survey::svyglm()` uses a t quantile. So the GLM and
`get_t_test()` CI bounds differ from `survey`'s on the whole sample too
(ratio 0.992 at 100 rows). That is not the `n/(n-1)` defect.
