# Changelog: fix/diffs-contrasts-warning

**Branch:** `fix/diffs-contrasts-warning`
**Status:** Complete
**Date:** 2026-12-11

## Summary

Refs #374. `get_diffs()` raised the base-R warning "contrasts dropped from
factor <treats>" on its marginaleffects path: with covariates, with a
group, or with a non-gaussian family on the `"ame"` scale. Users saw it, and
it was the largest group of unasserted warnings in the test suite.

Cause: step 7 of `get_diffs()` set a `contr.treatment` matrix as a
`contrasts` attribute on the treatment column. `marginaleffects::avg_slopes()`
and `avg_predictions()` call `predict.glm()`, which rebuilds the factor
through `model.frame.default(xlev = )`. That drops the attribute and warns
once per prediction.

Fix: step 7 no longer sets the attribute. It sets
`options(contrasts = c("contr.treatment", "contr.poly"))` for the rest of the
call and restores the old value with `on.exit()`. The option covers the fit,
`clean()` on the coefficient path, and marginaleffects. Predictions use the
contrasts stored in the fit, so they need no attribute.

The attribute also kept treatment coding when a user had set a global
`options(contrasts = )`, for example `contr.sum`. The option keeps that
guarantee, and it now also covers the group factor, which the attribute did
not reach. Before this change, the grouped path under `contr.sum` gave
confidence bounds and p-values about 1e-6 (relative) away from the default.
Now the results are the same under both options.

**No change to results at default options.** Estimates, standard errors,
confidence bounds, p-values and the `.meta` attributes match the old code to
1e-10 on taylor, replicate and twophase designs (see Verification).

## Files Modified

- `R/analysis-diffs.R` — step 7 sets the contrasts option in place of the
  column attribute
- `tests/testthat/test-analysis-diffs.R` — one block: the coefficient path
  under a global `contr.sum` option gives the default result
- `tests/testthat/test-analysis-diffs-marginaleffects.R` — two blocks: the
  grouped marginaleffects path under `contr.sum` gives the default result,
  and the path raises no "contrasts dropped" warning
- `tests/testthat/test-analysis-diffs-helpers.R` — eight fixtures copied the
  old step 7 by hand; they no longer set the attribute
- `tests/testthat/test-survey-collection-dispatch.R` — removes a comment
  that said the grouped path raises the warning
- `.claude/scripts/warning-baseline` — 224 → 104

## Verification

- A script ran `get_diffs()` six ways (coefficient, coefficient with
  `ref_level`, covariates, group, quasibinomial `"ame"`, quasibinomial
  `"link"`) on a taylor, a replicate (BRR) and a twophase design: 18 calls.
  Old code: 48 "contrasts dropped" warnings. New code: 0. All 18 results
  match the old ones with `all.equal(tolerance = 1e-10)` and identical
  attributes, under default options and under `contr.sum`.
- Break-it check: with the `options()` call removed, both new `contr.sum`
  blocks fail; with it, they pass.
- Full suite, serial, `NOT_CRAN=true`, Windows, R 4.6.1, marginaleffects
  1.0.0, insight 1.7.0: 0 failures, 102 warnings. The run before the
  helper-test fixtures changed had 127; `test-analysis-diffs-helpers.R` went
  from 28 warnings to 3.
- CI (ubuntu, test-coverage job) counted 103 on the first run and 104 on
  the second, with identical package versions. The difference is one
  warning in `test-analysis-diffs.R` (1 against 2). The flip is older than
  this change: on `develop` at `c921c89` the same file gave 19 (run
  48864680125, total 223), and on `145270e` it gave 20 (run 48862292905,
  total 224). That is why `develop`'s job failed at 223. Windows gives 1
  every time, so the flaky warning is ubuntu-only and its source is not
  known. The baseline takes the high state, 104, as `develop` took 224.
- `test-analysis-diffs-helpers.R` gives 4 on CI and 3 on Windows. It had
  the same +1 gap before this change (29 against 28), so that gap does not
  come from the contrasts warning either.

## Out of scope

An ordered-factor treatment still errors in `stats::relevel()` ("'relevel'
only for unordered factors"). This change does not touch that behaviour.
