# Changelog: fix/update-no-call-header

**Branch:** `fix/update-no-call-header`
**Status:** Complete
**Date:** 2026-12-13
**Issue:** none (found on the `ubuntu-latest (devel)` job of PR #420)

## Summary

`update()` on a `survey_glm_fit` whose `@call` is `NULL` raises
`surveycore_error_update_no_call`. On R-devel the error header lost its call:
`Error in `update()`:` became `Error:`. The error now passes
`call = rlang::call2("update")` to `cli::cli_abort()`, so the header is
`Error in `update()`:` on every R version and on every route to the method.

## Why R-devel lost the call

Three facts combine.

1. Four blocks in `tests/testthat/test-glm-anova-numerical.R` run
   `library(survey)`. `survey` lists `Matrix` in `Depends`, so `Matrix` is
   attached too. `Matrix` holds an S4 generic for `update()`, and from then
   on that generic masks `stats::update()` in the test process. The tests run
   in two parallel processes, so the snapshot failed only when
   `test-glm-methods.R` ran after that file in the same process.
2. With the S4 generic in place, the call stack is: the S4 generic's frame,
   then the frame of the default method (`stats::update()`), then the frame
   of `update.survey_glm_fit()`. `cli::cli_abort()` takes its default call
   from rlang's `error_call()`. That function sees `.Generic` in the method's
   frame, walks up the stack, skips every frame whose `.Generic` is also
   `"update"`, and uses the call of the first frame that has none. On R 4.6
   the default method's frame has `.Generic` and the S4 generic's frame does
   not, so rlang stops there and gets `update(fit_no_call)`.
3. R-devel r91071 (2026-12-12, "set '.Generic' in 'R_loadMethod' and
   simplify 'R_execMethod'", `src/library/methods/src/methods_list_dispatch.c`)
   makes `R_loadMethod()` define `.Generic` in the S4 generic's frame as well.
   rlang now skips that frame too and lands on a testthat frame whose call it
   does not print, so the header is a bare `Error:`. The failing CI job ran
   R-devel r91071. The job that passed on `develop` on 2026-12-12 (run
   49042579697) ran r91059. The release jobs on the same run had the same `rlang`
   (1.3.0) and `S7` (1.0.1), so neither package is the cause.

On R 4.6.1, setting `.Generic` in the S4 generic's frame by hand reproduces
the `NULL` call, and the explicit `call =` gives `update()` with or without
it.

## Other methods checked

After `library(survey)`, three generics with a surveycore S3 or S7 method are
S4 generics: `print`, `summary` and `update`. None of the `print` or
`summary` methods (the eight S3 methods in `NAMESPACE` and the S7 methods in
`R/methods-print.R`) raises a cli condition. `update.survey_glm_fit()` is the
only method affected.

## Files Modified

- `R/glm-methods.R` — `update.survey_glm_fit()` passes an explicit `call =`
  to the `surveycore_error_update_no_call` abort, with a comment that says
  why.
- `tests/testthat/test-glm-methods.R` — one new block. It binds `Matrix`'s S4
  generic for `update()` locally, so it reaches the same route as the CI
  failure in every test process, and asserts that the condition's call is
  `update()`.

## Changes

- Fix the error header of `surveycore_error_update_no_call` so that it does
  not depend on the R version or on how `update()` was dispatched.

The stored snapshot in `tests/testthat/_snaps/glm-methods.md` is unchanged.

## Release note

- `update()` on a `survey_glm_fit` with no stored call now names `update()`
  in its error header on every R version. On R-devel, with an S4 generic for
  `update()` attached (for example by `library(survey)`), the header read
  `Error:`.

## Verification

- Before the fix, the new block fails on R 4.6.1: the condition's call is
  `update(fit_no_call)`, not `update()`.
- After the fix, `devtools::test(filter = "glm-methods")` passes, including
  the existing snapshot.
- Full suite (`devtools::test()`, R 4.6.1, Windows): 0 failures,
  12,384 expectations, 106 warnings. The new block raises no warning.
- Not run on R-devel locally. The `ubuntu-latest (devel)` CI job on this PR
  is the check.
