# Changelog: refactor/anova-lrt-dead-code

**Branch:** `refactor/anova-lrt-dead-code`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Removes code that no caller reaches after #552, and older dead code in the
same functions. **No behaviour changes.** The results, warnings, errors,
the #462 weight divisor, the #412 error call and the #552 refit counts do
not change.

## Changes

- `refactor(analysis): remove dead code from the get_anova() LRT`

## Files Modified

- `R/glm-anova.R`: `.reg_term_test()` no longer refits the reduced model
  when `reduced` is `NULL`. Since #552 both LRT callers pass it:
  `.anova_sequential()` refits it once, and `.anova_compare()` passes the
  smaller model. Also removes the empty replicate-failure placeholder
  block, which read `reduced@fit_$rep_failures` and did nothing with it
  (older than #552).
- `R/glm.R`: `survey_glm()` reads the coefficient names once, before the
  variance step. #552 added a second `stats::coef(fit)` call for the size
  of the `NA` vcov.
- `tests/testthat/helper-test-data.R`: removes
  `.testhelper_clobber_domain()`, which no test calls (older than #552).
