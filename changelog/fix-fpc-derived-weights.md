# Changelog: fix/fpc-derived-weights

**Branch:** `fix/fpc-derived-weights`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Fixes #447. `as_survey()` with `fpc` and no `weights` or `probs` gave every
row weight 1, so every total was a sample total and a stratified or
multi-stage mean was wrong. `survey::svydesign()` derives the weights from
`fpc` in this case. `as_survey()` now does the same.

The review pass found three defects, each fixed here with a test:

- An infinite `fpc` with no weights gave infinite weights, and the error
  named the internal column `..surveycore_wt..`. Weights now come from
  `fpc` only when every value is finite; otherwise the weight stays 1, as
  before. `survey` refuses this design.
- `update_design()` kept the old fpc-derived weights after a change to
  `fpc`, `ids` or `strata`. It now rebuilds the internal weight column as
  `as_survey()` would, and warns when the values change. Supplied weights
  are never touched.
- The stage-2 fpc checks grouped rows by the raw stage-1 id, not by the
  stage-1 cluster. With PSU ids reused across strata and `nest = TRUE`, a
  population smaller than the sample passed the check and, after this
  change, gave a weight below 1. The checks now group by the same parent
  cluster the variance uses, and raise `surveycore_error_fpc_smaller_than_n`
  as `survey` refuses the design. This check was already wrong before
  #447, but it did not reach the weights.

Decision (approved by the user): derive the weights from `fpc`, as
`survey::svydesign()` does. Supplied `weights` or `probs` keep their existing
behaviour. The constructor warns with the new class
`surveycore_warning_weights_from_fpc`, because the design rules require a
warning when the weight column is set or changed for the user.

The weight is the product over stages of population size / sample size.
The sample size at stage 1 is the number of distinct PSUs in the stratum,
and at a later stage the number of distinct units in the parent cluster. A
fraction `f` gives the stage weight `1 / f`. The new internal helper
`.weights_from_fpc()` reads these sizes from `.build_cluster_matrices()`,
the same matrices the Taylor variance uses, so the weight and the variance
read one definition of the sample size.

With `fpc` on fewer stages than `ids`, the weights stay at 1 with the
existing `surveycore_warning_srs_no_weights`. `survey::svydesign()` refuses
this case ("Weights not supplied and can't be computed from fpc"), so there
is no reference weight to match.

Values before and after, against `survey` 4.5 (issue #447 fixture):

| Design | Output | Before | After | survey |
|---|---|---|---|---|
| SRS, `fpc = pop` (N = 60, n = 6) | total | 27 | 270 | 270 |
| stratified, `fpc = popst` (30, 90) | mean | 4.5 | 5.583 | 5.583 |
| stratified, `fpc = popst` | SE of mean | — | 0.6831 | 0.6831 |
| stratified, `fpc = popst` | total | 27 | 670 | 670 |

## Release note

- `as_survey()` with `fpc` and no `weights` or `probs` now derives the
  weights from `fpc` (population size / sample size at each stage), as
  `survey::svydesign()` does, and warns with class
  `surveycore_warning_weights_from_fpc`. Before, every weight was 1, so
  totals were sample totals and stratified or multi-stage means were wrong.
  Estimates on such a design change (#447).

## Files Modified

- `R/utils.R`: new internal `.fpc_gives_weights()`, `.weights_from_fpc()`
  and `.warn_weights_from_fpc()`, shared by `as_survey()` and
  `update_design()`
- `R/core-constructors.R`: `as_survey()` derives the weights from `fpc`
  after the fpc checks and warns; the stage-j fpc checks group by the
  parent cluster; roxygen for `fpc` and the "Simple random sample" section
- `R/update-design.R`: rebuilds the internal weight column on a change to
  `ids`, `strata` or `fpc`; roxygen for `fpc`
- `man/update_design.Rd`: regenerated
- `tests/testthat/test-update-design.R`: four blocks for the rebuilt
  weights, one an oracle against `survey::svytotal()`
- `man/as_survey.Rd`: regenerated
- `vignettes/creating-survey-objects.Rmd`: §2.3 says the weights come
  from `fpc` when no weights are given
- `plans/error-messages.md`: row 91b, `surveycore_warning_weights_from_fpc`
- `tests/testthat/test-constructors.R`: eight blocks for the derived weight
  (population size, fraction, stratified, two-stage, partial stages, and
  supplied weights or probs, infinite fpc, stage-2 population below n)
- `tests/testthat/test-variance-taylor.R`: five oracle blocks against
  `survey::svydesign()` with no weights on either side (SRS population and
  fraction fpc, stratified, two-stage, two-stage by group)

## Changes

- fix(constructors): derive as_survey() weights from fpc when none are given
- fix(constructors): fpc-derived weights in update_design(), infinite fpc, stage-2 checks
- test: shorten fpc-weight test titles to 80 characters

## Verification

- The new constructor and oracle blocks fail on `develop` and pass with the
  fix
- The review pass defects each have a block that fails before its fix
- Gates: `devtools::test()` 0 failures and 0 warnings (13840 passes);
  R CMD check 0 errors, 0 warnings, the two known notes; lintr clean
