# Changelog: fix/error-calls-variance

**Branch:** `fix/error-calls-variance`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** Part of #501

## Summary

Errors raised inside the variance code and the latent correlation code now
name the analysis function the user called. Before, they named an internal
helper, for example ``Error in `.svy_onestrat()` `` for a single-PSU
stratum under `lonely.psu = "fail"`, or ``Error in `.corr_latent_pair()` ``
for a column that `get_corr(method = "polychoric")` cannot use.

These errors are raised several calls below the analysis function: on a
two-phase design, seven functions lie between `get_means()` and
`.svy_onestrat()`. Each of
the 60 functions on a path from an exported function to one of the ten
helpers that raise these errors gains `call = rlang::caller_env()`. Each
call between two of them passes `call = call`, and every `cli::cli_abort()`
in them passes `call`. The first function below the exported one takes the
default, which is the exported function's frame. The message text and the
condition class do not change.

The function set and the call sites came from R's parser
(`utils::getParseData()`): every dot-function that calls, or passes by name,
one of the ten helpers or a function already in the set. No member is passed
by name, and none is called from an anonymous function inside an exported
function, so the default `call` is right at every first step.

## Release note

Errors raised by the variance code, such as a single-PSU stratum under
`lonely.psu = "fail"` or a replicate weight that is zero in a whole cell,
and errors from `get_corr(method = "polychoric")` and `"polyserial"`, name
the analysis function as the call, not an internal helper (part of #501).

## Changes

- `fix(variance)`: `.svy_onestrat()`, `.svy_onestage()`,
  `.svy_multistage()`, `.svy_recvar()`, `.svy_rep_var()`, the two-phase
  variance functions, the calibration projection and the cell helpers of
  `get_means()`, `get_totals()`, `get_ratios()`, `get_freqs()`,
  `get_variance()`, `get_covariance()`, `get_quantiles()` and
  `survey_glm()` take and pass `call`.
- `fix(analysis)`: the latent correlation helpers take and pass `call`.
- `style`: air put 12 formals on lines of their own, and lintr then flags the
  older names on them (`na.rm`, `lonely.psu`, `one.stage`, `rep_N_d`, and
  the 32-character `.corr_polychoric_influence_setup`). Each line has a
  `# nolint next:` comment, the form `test-dataset-metadata-read.R` uses.
  The names are `survey`'s own and stay.
- `docs`: `VENDORED.md` notes the `call` argument on the eight vendored
  functions it changes.

## Files Modified

- `R/analysis-corr-helpers.R`
- `R/analysis-corr-latent.R`
- `R/analysis-covariance-helpers.R`
- `R/analysis-freqs-helpers.R`
- `R/analysis-helpers.R`
- `R/analysis-means-helpers.R`
- `R/analysis-quantiles-helpers.R`
- `R/analysis-ratios-helpers.R`
- `R/analysis-totals-helpers.R`
- `R/analysis-variance-helpers.R`
- `R/calibration.R`
- `R/glm.R`
- `R/variance-replicate.R`
- `R/variance-taylor.R`
- `R/variance-twophase.R`
- `VENDORED.md`
- `tests/testthat/test-analysis-corr-latent.R`
- snapshot files in `tests/testthat/_snaps/`
- `changelog/fix-error-calls-variance.md`

## Existing tests changed

- `tests/testthat/test-analysis-corr-latent.R`: the PC-6 block mocks
  `.corr_polychoric_mle()`; the mock now takes and passes `call` as the
  real function does.

## Snapshots changed

63 snapshots, the call line only. 51 now name the analysis function: 28
`get_corr()`, 5 `get_covariance()`, 5 `get_variance()`, 4 `get_means()`,
3 each `get_freqs()`, `get_ratios()` and `get_totals()`. Twelve call an
internal helper directly (nine in the latent correlation files, three
`surveycore:::.apply_caldata_projection()` in `calibration.md`) and now
show `Error:` with no call.
