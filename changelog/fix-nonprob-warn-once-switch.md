# Changelog: fix/nonprob-warn-once-switch

**Branch:** `fix/nonprob-warn-once-switch`
**Status:** Complete
**Date:** 2026-12-07
**Issue:** #388

## Summary

Refs #388. This is PR 2 of 5. `surveycore_warning_nonprob_srs_fallback` is
now raised once per R session, not once per cell and once per inner call.
The first analysis call that reaches the SRS approximation on a
`survey_nonprob` design with no replicate weights raises it; later calls in
the session raise nothing, also on a different design.

The seven dispatchers that raised the warning inline now call one helper,
`.warn_nonprob_srs_fallback()`. The helper checks the session flag first and
sets the flag before it signals, so a muffled copy, or one that
`options(warn = 2)` turns into an error, uses up the session's copy. The
message gains a third bullet: "This warning is displayed once per session."

## Files Modified

- `R/utils.R` — adds `.warn_nonprob_srs_fallback()`.
- `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`, `R/analysis-freqs-helpers.R`, `R/analysis-variance-helpers.R`, `R/analysis-covariance-helpers.R`, `R/analysis-corr-helpers.R`, `R/glm.R` — each inline `cli::cli_warn()` becomes one call to the helper.
- `tests/testthat/helper-cell-golden.R` — five `np_srs` golden pins hold one copy.
- `tests/testthat/test-analysis-cell-equivalence.R` — the golden-coverage block checks the fixture counts and the one-copy pins; the NA-marker helper arms.
- `tests/testthat/test-analysis-methods-coef-vcov.R`, `tests/testthat/test-analysis-totals.R` — pin one copy with `expect_warning_count()`.
- `tests/testthat/_snaps/glm.md` — one added line, the new bullet.

## Changes

- Raise the SRS-fallback warning once per session through one helper.
- Move every test pin that held more than one copy to one.

## Verification

Full suite under covr (`NOT_CRAN=true`): 0 failures, 222 warnings, 16,712
passing, coverage 96.31%. The base gives 326 warnings, so the change removes
104 copies.
