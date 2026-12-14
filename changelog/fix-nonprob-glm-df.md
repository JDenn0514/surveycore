# Changelog: fix/nonprob-glm-df

**Branch:** `fix/nonprob-glm-df`
**Status:** Complete
**Date:** 2026-12-14

## Decision

Issue #443, option 1, chosen by the user: match `survey`. A `survey_glm()`
fit on a `survey_nonprob` design stores a finite design df, as
`survey::svyglm()` computes it on the equivalent `survey` design. The change
is in the GLM path only. `.degf()` still returns `Inf` for a
`survey_nonprob` design, so `get_means()` and the other estimators keep
agreeing with `confint.svystat()`, which uses `df = Inf`.

## Summary

Closes #443. On a `survey_nonprob` design, `survey_glm()` stored
`degf = Inf`, so its confidence intervals used the normal quantile and its
p-values the normal or chi-squared distribution. `survey::svyglm()` uses a t
quantile with `df.residual = degf - (p - 1)`. The standard errors already
agreed.

**Published CI bounds and p-values move.** Every CI from these functions on a
`survey_nonprob` design gets wider, and every p-value gets larger:

- `survey_glm()`: `confint()`, the `summary()` p-values, the `clean()`
  columns and the printed `Degrees of freedom` line.
- `get_anova()`: the F tests now use `degf - (p - 1)` denominator df.
- `get_t_test()`, `get_pairwise()` and `get_diffs()`: the `ci_low`,
  `ci_high`, `df` and `p_value` columns.

The width ratio new/old is `qt(0.975, df) / qnorm(0.975)` at 95%:

| Case | Residual df | Width ratio |
|---|---|---|
| 100 rows, `y1 ~ y2` (the issue's case) | 98 | 1.0125 |
| 100 rows, `y1 ~ y2 + g3` | 96 | 1.0128 |
| 45-row domain, `get_t_test()` | 43 | 1.0289 |
| 50 JK1 replicates, `y1 ~ y2` | 48 | 1.0259 |
| 5-row domain, `y1 ~ y2` | 3 | 1.6237 |

Point estimates and standard errors do not move.

## Details

- No replicate weights: the match is `svydesign(ids = ~1, weights = ~wt)`.
  `degf` is the rows used in the fit with a non-zero weight, minus 1. That is
  the rows in the domain, after `na.action` drops rows with `NA`, as
  `svyglm.survey.design()` takes `degf()` after it drops them. A row with an
  `NA` weight (`na_weights = "allow"`) never reaches the fit, so it does not
  count. The constructor refuses a weight of 0.
- Replicate weights: the match is `svrepdesign()`. `degf` is the rank of
  the replicate weights over the domain rows, minus 1, before the `NA` drop,
  as for a `survey_replicate` design (#399). The mismatch was the same here:
  measured on 25 bootstrap replicates, surveycore stored `Inf` and `svyglm()`
  used 23. The rank count moved into `.degf_repweights()`, which `.degf()`
  and the new `.glm_degf()` share.
- A small nonprob domain can now raise
  `surveycore_warning_insufficient_df`, as it already did on the other design
  classes: a 2-row domain with 2 coefficients leaves 0 residual df, which is
  clamped to 1.
- `get_anova()` now stops with `surveycore_error_insufficient_df_for_anova`
  on a nonprob fit whose residual df is below 1, as it already did on the
  other classes. Before, the df was `Inf` and it returned a table with
  `ddf = Inf`. `survey::regTermTest()` gives `p = NA` in this case. The case
  arises from a tiny domain, or from replicate columns of low rank, such as
  columns that are all multiples of the weight column (rank 1, `degf` 1).
- `tests/testthat/test-nonprob-warn-once.R` built its replicate-weighted
  nonprob fixture from three multiples of `wt`, which have rank 1. The GLM
  callers in that file then raised 8 new `insufficient_df` warnings. The
  fixture now has 20 replicate columns of full rank, and the file raises no
  warnings, as before.
- `get_pairwise()` fits each pair on that pair's rows, so its df is the pair's
  row count minus 2. Its oracle is `svyttest()` on the subset holding the two
  levels.
- Bootstrap SEs on a nonprob design with replicate weights still differ from
  `svrepdesign(type = "bootstrap")`, by `sqrt(R / (R - 1))`, because
  `as_survey_nonprob()` keeps the `1 / R` scale on purpose (#253). The new
  replicate oracle uses JK1, where both sides default to `(R - 1) / R`.

## Changes

- `fix(analysis)`: use `svyglm()`'s df for `survey_glm()` on a nonprob
  design.
- `test(analysis)`: pin the nonprob `get_anova()` df refusal and use a
  full-rank replicate fixture.
- `style(analysis)`: name the nonprob replicate test in `survey_glm()`.

## Files Modified

- `R/glm.R`: `.glm_degf()`; `survey_glm()` takes the replicate rows for a
  nonprob design with replicate weights; `@param degf` and a
  "Non-probability designs" paragraph in `?survey_glm`.
- `R/analysis-helpers.R`: `.degf_repweights()` split out of `.degf()`.
- `R/methods-conversion.R`, `vignettes/surveycore-vs-survey.Rmd`: the df
  paragraph now says `survey_glm()` counts what `svyglm()` counts.
- `tests/testthat/test-glm-numerical.R`: the nonprob oracle check now
  compares CI bounds and p-values with `svyglm()`'s own; new blocks for four
  coefficients, replicate weights (JK1, whole sample and domain with `NA`),
  an `NA` weight, a 2-row domain, and the CIs and p-values of the four
  callers.
- `tests/testthat/test-nonprob-warn-once.R`: a full-rank replicate fixture.
- `tests/testthat/_snaps/glm.md`: the printed df is 199, not `Inf`.
- `man/survey_glm.Rd`, `man/survey_glm_fit.Rd`, `man/as_svydesign.Rd`:
  regenerated.

## Release note

`survey_glm()` on a `survey_nonprob` design now uses the degrees of freedom
`survey::svyglm()` uses: the rows in the fit minus 1, or the replicate count
when the design has replicate weights. Confidence intervals and p-values from
`survey_glm()`, `get_anova()`, `get_t_test()`, `get_pairwise()` and
`get_diffs()` on such a design are wider than before and now match `survey`.
Estimates and standard errors do not change (#443).
