# Changelog: test/pair-variance-tolerance

**Branch:** `test/pair-variance-tolerance`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Five tests in `tests/testthat/test-variance-taylor.R` compared the PSU-total
route of the pair variance with the row route by `expect_identical()`. The
`macos-latest (release)` job failed on `develop` from PR #573 on (run
50245314422). With `lonely.psu = "adjust"`, one covariance entry differed in
the last bit: -0.0038421925514538816 against -0.0038421925514538833, a
relative gap of 4e-16. The two routes sum in a different order, so a gap of
that size is not a defect.

The five assertions now use `expect_equal()` with `tolerance = 1e-10`. The
rule file gives 1e-8 for a variance. The rounding gap is 4e-16, so 1e-10
still fails on any change that moves a value by more than rounding.

No assertion was removed. Four other `expect_identical()` calls in the same
file stay. They compare the row route with itself, because the PSU route
declines those designs and calls the row route.

Test files only. No file in `R/` changed.

## Files changed

- `tests/testthat/test-variance-taylor.R`: five assertions, one comment.
