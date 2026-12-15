# Changelog: fix/nonprob-quantile-df

**Branch:** `fix/nonprob-quantile-df`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Fixes #451. `get_quantiles()` on a `survey_nonprob` design gave a different
SE and CI from the same weights on `survey_taylor` or `survey_replicate`.
The point estimates agreed. The cause was one value: `.degf()` returned
`Inf` for the nonprob class, so the Woodruff interval used the normal
critical value where the Taylor and replicate routes use `qt()` at the
design df. The interval is read off the weighted CDF, which is a step
function, so the SE moved up for some quantiles and down for others.

Decision (approved by the user): make the nonprob quantile SE and CI follow
the #443 fix (PR #446), which gave `survey_glm()` a finite df for nonprob.
`.degf()` now returns that df for `survey_nonprob`: the replicate rank over
the estimate's rows minus 1 with replicate weights, and the rows with a
nonzero weight minus 1 without. `.glm_degf()` in `R/glm.R`, which held the
same rule for GLMs only, is removed, and `survey_glm()` calls `.degf()`.
GLM results do not change.

`.degf()` has three callers: `get_quantiles()`, `survey_glm()`, and
`get_corr()` for Taylor and two-phase designs only. `get_means()`,
`get_totals()` and the other Phase 1 functions do not call it and keep the
normal approximation on every class.

`survey` has no nonprob class, so it is not the oracle. The reference is
the `survey_replicate` or `survey_taylor` design on the same data and
weights, whose quantiles the existing oracle blocks check against
`survey::svyquantile()`. The new blocks also pin golden values.

Values before and after (issue #451 fixture: 400 rows, 40 JK1 replicates,
`make_survey_data(seed = 1)`):

| Design | Output | Before | After | Reference |
|---|---|---|---|---|
| JK1 replicate weights | se p25 | 0.585929 | 0.567759 | 0.567759 |
| JK1 replicate weights | se p50 | 0.407101 | 0.418789 | 0.418789 |
| JK1 replicate weights | ci_high p50 | 50.0491 | 50.1474 | 50.1474 |
| no replicate weights | se p50 | 0.643304 | 0.641352 | 0.641352 |

The reference column is `survey_replicate` (JK1 rows) or `survey_taylor`
(last row), and `svyquantile()` on the equivalent `survey` design gives the
same numbers.

## Release note

- `get_quantiles()` on a `survey_nonprob` design now takes its Woodruff
  critical value from `qt()` at the design df, as on a `survey_taylor` or
  `survey_replicate` design with the same weights, in place of the normal
  value. The SE and CI now agree with those designs; point estimates do not
  change (#451).

## Changes

- fix(analysis): nonprob quantile SE and CI use the design df
- test(analysis): `.degf()` returns a finite df for survey_nonprob
- test(analysis): bootstrap nonprob tests expect the finite design df
- test, docs: the GLM df oracle block and the vignette follow the new df

## Files Modified

- `R/analysis-helpers.R`: `.degf()` returns the finite nonprob df; roxygen
  and the `.degf_repweights()` comment
- `R/glm.R`: `.glm_degf()` removed; `.glm_degrees_of_freedom()` calls
  `.degf()`
- `R/analysis-quantiles.R`: `@param variance` says which df a nonprob
  design takes
- `man/get_quantiles.Rd`: regenerated
- `tests/testthat/test-analysis-quantiles.R`: four blocks comparing nonprob
  quantiles with the replicate or Taylor design on the same weights (JK1,
  no replicate weights, by group, on a domain), two with golden values
- `tests/testthat/test-analysis-helpers.R`,
  `tests/testthat/test-nonprob-bootstrap-variance.R` and
  `tests/testthat/test-glm-numerical.R`: five blocks asserted the old `Inf`
  df for nonprob; they now assert n - 1 or the replicate rank - 1, and the
  `test-glm-numerical.R` block checks it against `survey::degf()`
- `vignettes/surveycore-vs-survey.Rmd`: the degrees-of-freedom paragraph
  names `get_quantiles()` beside `survey_glm()`

## Verification

- The new blocks fail on `develop` (nine failures) and pass with the fix
- `test-glm.R`, `test-glm-anova-numerical.R` and `test-nonprob-warn-once.R` pass unchanged
- The review pass reran every nonprob GLM, ANOVA, diffs, t-test, means,
  totals, freqs and corr result on the parent and this branch: identical.
  It also compared nonprob quantiles with a domain and `na.rm = TRUE`
  directly with `svyquantile()` on `subset()` of the equivalent `survey`
  design: equal SE and CI bounds. It found the five stale test blocks and
  the vignette sentence, fixed here
