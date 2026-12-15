# Changelog: fix/anova-lrt-binomial-warning

**Branch:** `fix/anova-lrt-binomial-warning`
**Status:** Complete
**Date:** 2026-12-14

## Summary

Fixes #445. Part of #374. `get_anova(method = "LRT")` refits the full and
the reduced model with `stats::glm.fit()` on rescaled survey weights, to get
the Rao-Scott deviances. On a binomial fit each refit raised base R's
"non-integer #successes in a binomial glm!" warning. `survey_glm()`
suppresses that warning for the same weights. The two refits now go through
a new internal helper, `.glm_fit_weighted()`, which muffles that one warning
and lets every other warning through. It compares the message in the
session's language, from `gettext()` in the `R-stats` domain. The deviances
do not change.

The same PR asserts the other warnings that `test-glm-anova.R`,
`test-glm.R` and `test-edge-conditions.R` raised without an assertion:

- `test-glm-anova.R`, A-9: the 3-PSU, 1-stratum fixture raises
  `surveycore_warning_single_stratum` at `as_survey()` and
  `surveycore_warning_insufficient_df` at `survey_glm()`. The block needs
  that design to reach the ANOVA error, so both calls now assert their
  warning.
- `test-glm.R`, P2-8: perfect separation also stops IRLS short of
  convergence, so `surveycore_warning_glm_convergence` fires beside the
  asserted `surveycore_warning_perfect_separation`. Both are asserted.
- `test-glm.R`, P2-6, and `test-edge-conditions.R`, RE3.1: with
  `quiet = FALSE`, `stats::glm()`'s own "glm.fit: algorithm did not
  converge" warning passes through beside the typed warning, as
  `survey_glm()` documents. Base R gives it no class, so it is asserted by
  its message.
- `test-edge-conditions.R`, G5.3 for `get_means()`: the block read
  `result$se`, a column that `get_means(d, y1)` does not return, so
  `all(is.finite(NULL))` passed and checked nothing, and testthat warned
  "Unknown or uninitialised column". The call now passes
  `variance = "se"`, so the assertion checks the standard errors.

`test-edge-conditions.R` was not `air`-clean before this branch. Its
reformat is a separate commit with no other change. The reformat made lintr
read one older line as changed, so `existsMethod` in the RE6.0 block is
renamed to `exists_method`; nothing reads it.

## Release note

- `get_anova(method = "LRT")` on a binomial `survey_glm()` fit no longer
  warns "non-integer #successes in a binomial glm!". `survey_glm()` already
  suppressed this warning, because survey weights are not integers (#445).

## Files Modified

- `R/glm-anova.R`: new internal `.glm_fit_weighted()`; the two LRT
  deviance refits call it in place of `stats::glm.fit()`
- `tests/testthat/test-glm-anova.R`: the binomial block asserts that each
  `get_anova()` call raises no warning; a new block tests that
  `.glm_fit_weighted()` muffles only the one warning; A-9 asserts its two
  warnings
- `tests/testthat/test-glm.R`: P2-8 and P2-6 assert their second warning
- `tests/testthat/test-edge-conditions.R`: RE3.1 asserts its second
  warning; G5.3 requests `variance = "se"`; then `air format`
- `.claude/scripts/warning-baseline`: 27 → 13

## Changes

- fix(analysis): muffle the binomial "non-integer #successes" warning in
  the `get_anova()` LRT refits
- test: assert the second warnings in the GLM and edge-condition tests
- style: `air format` on `test-edge-conditions.R`

## Verification

- The binomial block with the new `expect_no_warning()` failed before the
  fix (8 "non-integer #successes" warnings) and passes after
- The three files alone, serial, `NOT_CRAN=true`: 14 warnings before, 0
  after; 477 passes, 0 failures
- Serial full suite count: 27 before (after the variance-test PR), 13
  after
