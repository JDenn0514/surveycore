# Changelog: test/glm-negative-weights-rdevel

**Branch:** `test/glm-negative-weights-rdevel`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Two tests from #551 and #556 failed on R-devel (`ubuntu-latest (devel)`,
FAIL 3). Both asserted the "NaNs produced" warning that `glm.fit()` raises
for a negative prior weight. The warning comes from `gaussian()$aic`,
which takes `log()` of the weights. R-devel's `glm.fit()` computes the AIC
on the rows with a positive weight only (PR#16008, "glm() with zero
weights now provides correct AIC"), so it no longer warns. R-devel still
leaves the negative-weight rows out of the fit, as R 4.6 does, so the
coefficients do not change.

The reference side of both tests now fits the gaussian model as
`quasi(link = "identity", variance = "constant")`: the same coefficients
and replicate SEs, and an `aic()` that reads no weights. No R version
warns, and the coefficient and SE comparisons keep their tolerances.

**No behaviour changes.** Only tests change.

## Files Modified

- `tests/testthat/test-glm-numerical.R`: "replicate fit with negative
  replicate weights matches svyglm()" and ".glm_wls_refit() drops
  negative-weight rows as glm.fit() does" use the quasi reference and
  assert no warning

## Changes

- test: the negative-weight GLM tests pass on R 4.6 and R-devel
