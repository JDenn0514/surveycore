# Changelog: refactor/anova-single-refit

**Branch:** `refactor/anova-single-refit`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 5 of `plans/speed-profile.md` (hotspot 4). The sequential LRT of
`get_anova()` now fits each reduced model once. Before, `.reg_term_test()`
refitted the reduced model with `survey_glm()`, and `.anova_sequential()`
then refitted the same model a second time to carry the chain on. Now
`.anova_sequential()` refits once and passes the fit to `.reg_term_test()`
through its `reduced` argument.

The last reduced model (the drop of the first term) feeds only the LRT. The
LRT reads its rows, weights, family, deviance and inner `glm` fit, never its
variance. Its refit now skips the design-based variance and stores an `NA`
vcov. The fit is internal and never returned.

Refit counts for one sequential call on a model with 3 terms:

| Method | `survey_glm()` refits before | after | variance computations before | after |
|---|---|---|---|---|
| LRT | 5 | 3 | 5 | 2 |
| Wald | 2 | 2 | 2 | 2 |

**No behaviour changes.** The results, warnings and errors do not change.
The #462 weight divisor and the #412 error call are unchanged. The
variance step that the last refit skips can raise only conditions that the
full fit or an earlier refit on the same design raises first.

## Changes

- `refactor(analysis): refit each reduced model once in the sequential LRT`

Bench medians on nhanes_2017 complete cases (6,302 rows), base `b5c3d464`
against this branch, both installed byte-compiled:

| Case | Before (ms) | After (ms) |
|---|---|---|
| LRT, Taylor, 3 terms | 620 | 267 |
| Wald, Taylor, 3 terms | 199 | 173 |
| LRT, 80 reps, 3 terms | 4,782 | 1,762 |
| Wald, 80 reps, 3 terms | 1,938 | 1,765 |

## Files Modified

- `R/glm-anova.R`: `.anova_sequential()` refits each reduced model once;
  `.refit_drop_terms()` takes `variance = FALSE` to skip the variance
- `R/glm.R`: `survey_glm()` stores an `NA` vcov while the session flag
  `glm_skip_variance` is set
- `R/utils.R`: the `glm_skip_variance` key of `.surveycore_session`
- `tests/testthat/test-glm-anova.R`: refit and variance counts for the LRT
  and Wald paths, and the flag after a normal call and after a failed refit
