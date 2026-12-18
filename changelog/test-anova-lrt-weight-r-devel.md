# Changelog: test/anova-lrt-weight-r-devel

**Branch:** `test/anova-lrt-weight-r-devel`
**Status:** Complete
**Date:** 2026-12-18

## Summary

PR #579 added a test that expected `glm.fit()` to warn "NaNs produced" on a
negative LRT weight. R-devel no longer raises that warning, so the
`ubuntu-latest (devel)` check failed on two expectations after the merge.
The test now checks the route choice for a negative and a NaN weight
without calling `glm.fit()` on them, and a second block checks that a
non-gaussian family keeps `glm.fit()`. The assertion count stays at four.

## Changes

- Replace the negative-weight block in `test-glm-anova.R` with two blocks
  that do not depend on the R version.

## Files Modified

- `tests/testthat/test-glm-anova.R`
