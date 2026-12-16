# Changelog: fix/glm-gaussian-path-control

**Branch:** `fix/glm-gaussian-path-control`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Follow-up to #556 (the gaussian least-squares path for replicate GLM
refits).

The test "gaussian replicate fit with maxit = 1 keeps the glm.fit() path"
failed on `macos-latest (release)` and `ubuntu-latest (devel)` on develop
(run 49899200085). It asserted `all(vcov(fit) == 0)`. With
`mse = FALSE`, the centre is `colMeans()` of replicate rows that all equal
the full-sample coefficients. Where `colMeans()` sums in double precision
and not in long double, the mean can differ from those coefficients by one
unit in the last place. The variance is then about 1e-29, not 0. The test
now asserts the path that ran: it replaces `.glm_wls_refit()` with a mock
that stops, and checks that `maxit = 1` never calls it.

`glm.control()` in R-devel has two new settings, `tol` and `wtol`. The
gaussian path now follows them:

- `tol`: the rank tolerance of the least-squares solve is `control$tol`
  where the control list has one, else `min(1e-7, epsilon / 1000)` as
  before.
- `wtol > 0`: `glm.fit()` treats weights at or below `wtol * sum(w)` as 0.
  The least-squares solve does not, so such a fit stays on `glm.fit()`.

R 4.6 `glm.control()` has neither setting, so on R 4.6 nothing changes.

A new test covers the one line that `codecov/patch` flagged on #556: a
replicate with weight 0 on every domain row (a JK1 domain of one PSU) gets
zero deviation on both paths.

## Files Modified

- `R/glm.R`: `.glm_replicate_vcov()` reads `control$tol` and
  `control$wtol`
- `tests/testthat/test-glm-numerical.R`: the `maxit = 1` test asserts the
  path, not an exact zero variance; tests for `wtol`, `tol` and a replicate
  with weight 0 on every domain row

## Changes

- fix: the gaussian replicate path follows `glm.control()` `tol` and
  `wtol`
- test: the `maxit = 1` test passes on macOS and R-devel
