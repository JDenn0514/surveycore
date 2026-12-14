# Changelog: fix/get-anova-error-call

**Branch:** `fix/get-anova-error-call`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #412

## Summary

Fixes #412. `get_anova()` fits models through `survey_glm()`: once for a
design input, and again for each sub-model refit in the LRT and sequential
Wald tests. An error from one of those fits named `survey_glm()` as its call,
with internal argument names such as `model@design` and `new_formula`. The
user did not call `survey_glm()`.

Every error from an internal fit now names the user's `get_anova()` call. The
user chose this over a check at the start of `get_anova()`, which would fix
only the non-finite replicate weight case. The error's class, message, parent
and backtrace do not change; only `conditionCall()` does. Warnings from the
fits are not caught.

## Files Modified

- `R/utils.R` — new internal helper `.with_error_call()`. It evaluates an
  expression, sets the call on any error, and raises the same condition again.
- `R/glm-anova-dispatch.R` — `.anova_dispatch_design()` wraps its
  `survey_glm()` fit in `.with_error_call()`.
- `R/glm-anova.R` — `.refit_drop_terms()` wraps its `survey_glm()` refit in
  `.with_error_call()`. The `get_anova()` call passes down to it through new
  `call` arguments on `.anova_sequential()`, `.anova_compare()` and
  `.reg_term_test()`.
- `tests/testthat/test-glm-anova.R` — four blocks with a design that holds an
  `NA` replicate weight written past the validator: the design path, the LRT
  refit, the Wald refit, and a snapshot of the refit error.

## Changes

- An error from a model fit inside `get_anova()` now names `get_anova()`, not
  `survey_glm()`.
