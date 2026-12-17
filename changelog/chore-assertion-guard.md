# Changelog: chore/assertion-guard

**Branch:** `chore/assertion-guard`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Two guards stop a change from removing an input check, a warning, an error
class or a test assertion without notice. Round 2 of the speed work
(`plans/speed-profile.md`) changes the analysis code in `R/`, and these
guards must be in place first.

1. `tests/testthat/test-source-conventions.R` rule h: every class in
   `plans/error-messages.md` is a string literal in `R/`, and is the
   `class =` of an `expect_error()`, `expect_warning()` or
   `expect_condition()` call in `tests/testthat/`. There is no allowlist.
2. The `assertion-count` job in `.github/workflows/lint.yaml` fails a PR
   that lowers the number of lines in `tests/testthat/` that hold
   `expect_error(`, `expect_warning(`, `expect_condition(` or
   `expect_snapshot(` with `error = TRUE`. The PR passes only with the label
   `removes-assertions`. `.claude/scripts/count-assertions.sh` does the
   count, and a person can run it locally.

The first run of rule h found 22 listed classes that `R/` never raises and
5 raised classes with no test. One of the five,
`surveycore_error_plot_no_coef`, sat in a branch that could never run, so
its branch and row went too. The other four now have tests.

No user-visible change. No error or warning message text changed.

## Files Modified

- `tests/testthat/test-source-conventions.R` — rule h, two blocks.
- `.claude/scripts/count-assertions.sh` — new; counts at two commits and
  fails on a drop.
- `.github/workflows/lint.yaml` — the `assertion-count` job.
- `plans/error-messages.md` — 23 rows removed for the 22 classes that no
  code raises, and for `surveycore_error_plot_no_coef`: rows 5, 24, 26, 27, 28, 39, 59, 62, 63, A-19, SCR-W2, SC-7, the
  eight `pool_pvals()` rows (PP-1 to PP-8, a function that is not in `R/`),
  and rows 40, 41 and 42. surveytidy raises the classes of rows 40 to 42
  (`surveycore_warning_empty_domain`, `surveycore_warning_weight_modified`,
  `surveycore_warning_physical_subset`); surveycore does not. Row 35 no
  longer names its retired warning class.
- `R/methods-conversion.R` — the six `requireNamespace()` checks go through
  a new helper, `.pkg_available()`, so a test can stub it and reach
  `surveycore_error_pkg_not_installed`. The `# nocov` markers are gone.
- `R/glm.R` — the `surveycore_warning_nonpositive_weights` branch lost its
  `# nocov` markers and its comment that called it unreachable: a
  `survey_nonprob` design accepts a zero weight written into `@data` after
  construction, as surveywts's `adjust_nonresponse()` does.
- `R/glm-methods.R` — `plot.survey_glm_fit()` loses the
  `surveycore_error_plot_no_coef` branch, which could never run: the
  `survey_glm_fit` validator refuses an empty coefficient vector, and the
  intercept is dropped only when another coefficient remains.
- `tests/testthat/test-conversion.R`, `test-glm.R`, `test-glm-anova.R`,
  `test-collection-groups.R` — one or two blocks each for the 4 raised
  classes that had no `class =` assertion.
- `tests/testthat/test-metadata-system.R` — the header comment named rows
  27 and 28; it now names M-2/M-7.

## Found, not fixed

When `get_anova()` raises `surveycore_warning_negative_deviance_diff`, it
sets the deviance difference to 0. `.pFsum_sad()` and `.pchisqsum_sad()`
then call `uniroot()` at 0 and fail, as `survey::pFsum()` does, so the
call errors right after the warning. The new test stubs `.pFsum_sad()` and
says why.
