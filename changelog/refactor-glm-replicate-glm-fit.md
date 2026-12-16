# Changelog: refactor/glm-replicate-glm-fit

**Branch:** `refactor/glm-replicate-glm-fit`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 3 of `plans/speed-profile.md` (hotspot 3). `.glm_replicate_vcov()`
builds the model matrix, response and offset of the full-sample fit once.
It then calls `stats::glm.fit()` per replicate, as `survey::svyglm()` does,
in place of `stats::glm()`. `stats::glm()` built a new model frame and
model matrix for each replicate.

The refits get the same arguments as before: the replicate weights divided
by their sum, the full-sample coefficients as `start`, the full fit's
`control`, the offset and the intercept flag. The response comes from the
model frame, so a factor response reaches `glm.fit()` as `stats::glm()`
passes it.

One behaviour changes: negative replicate weights. Some ACS replicate
weights are negative. `stats::glm()` rejected them, so the old code gave
that replicate zero deviation, with no warning. `glm.fit()` leaves the
rows with a negative weight out of the refit, as `survey::svyglm()` does.
The SEs now match `svyglm()` on such a design; before, they were smaller.
On every other input the replicate coefficients are the ones
`stats::glm()` gave.

Median time, `nhanes_2017` complete cases (6302 rows), 80 bootstrap
replicates, before (`b5c3d464`) and after:

| call | before (ms) | after (ms) |
|---|---|---|
| `survey_glm()` gaussian | 1169 | 556 |
| `survey_glm()` quasibinomial | 1867 | 1351 |
| `get_anova()` gaussian, LRT | 3913 | 2276 |
| `get_anova()` quasibinomial, LRT | 7077 | 5538 |
| `get_anova()` gaussian, Wald | 1502 | 811 |
| `get_anova()` quasibinomial, Wald | 2812 | 2095 |

## Files Modified

- `R/glm.R`: `.glm_replicate_vcov()` refits with `stats::glm.fit()`
- `tests/testthat/test-glm-numerical.R`: three `survey::svyglm()` oracle
  blocks for replicate fits: an offset and NA rows (poisson and
  gaussian), and negative replicate weights. No test covered these before

## Changes

- fix: negative replicate weights give the `svyglm()` SEs
- refactor: replicate GLM refits call `stats::glm.fit()` on a model
  matrix built once
