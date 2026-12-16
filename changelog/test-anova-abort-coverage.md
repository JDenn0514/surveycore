# Changelog: test/anova-abort-coverage

**Branch:** `test/anova-abort-coverage`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** Part of #501

## Summary

PR #543 gave two aborts in `.reg_term_test()` the `call` of `get_anova()`.
No test reached either abort, so `codecov/patch` on #543 read 92.3% against
a target of 96.75%: the two `call = call,` lines were its two misses. This
PR adds a test for each. No code changes.

## Release note

None. Tests only.

## Changes

- `test(analysis)`: `get_anova(fit, method = "LRT")` on a model whose last
  term has 20 `NA` rows raises `surveycore_error_n_mismatch` from the
  sequential path, with a snapshot that shows ``Error in `get_anova()` ``.
  The existing A-12 block covers the comparison path only.
- `test(analysis)`: a direct `.reg_term_test()` call with a term the model
  does not have raises `surveycore_error_term_not_in_model`. `get_anova()`
  takes its terms from the model, so no public call reaches this check.

## Files Modified

- `tests/testthat/test-glm-anova.R`
- `tests/testthat/_snaps/glm-anova.md`
- `changelog/test-anova-abort-coverage.md`
