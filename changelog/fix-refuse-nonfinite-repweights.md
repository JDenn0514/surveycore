# Changelog: fix/refuse-nonfinite-repweights

**Branch:** `fix/refuse-nonfinite-repweights`
**Status:** Complete
**Date:** 2026-12-12
**Issue:** #403

## Summary

Closes #403. Since #401 the class validators refuse an `NA`, `NaN`, `Inf` or
`-Inf` replicate weight. `readRDS()` does not run the validators, so a design
saved before #401 can still hold one. Two code paths kept old behaviour for
that design: a full-product fallback in the `get_freqs()` replicate totals,
and a filter in the degrees-of-freedom rank that left out non-finite
replicate columns.

By the maintainer's decision, every analysis function now refuses that
design. `get_freqs()`, `get_means()`, `get_totals()`, `get_ratios()`,
`get_quantiles()`, `get_variance()`, `get_corr()`, `get_covariance()`,
`get_effective_n()`, `get_t_test()`, `get_pairwise()`, `get_diffs()` and
`survey_glm()` raise `surveycore_error_repweights_nonfinite`, the class the
validators use, with the same message. The fallback and the filter are
removed. `survey::svrepdesign()` also refuses these values.

### Behaviour change

A `survey_replicate` design, or a `survey_nonprob` design with replicate
weights, that was saved before #401 with a non-finite replicate weight no
longer gives results. It raises `surveycore_error_repweights_nonfinite`.
Before, `get_freqs()` dropped each replicate that had a non-finite weight in
any row. Results for every design that the current package can build do not change.

## Files Modified

- `R/analysis-helpers.R` — `.check_unsupported_class()` runs `.validate_repweights_finite()` on replicate and nonprob designs; `.cell_context()` loses `check_rep_finite` and `rep_finite`; `.degf()` loses the non-finite column filter.
- `R/analysis-freqs-helpers.R`, `R/analysis-freqs.R` — `.freq_rep_total()` keeps only the subset sum; `rep_finite` is removed from its callers.
- `R/core-classes.R` — `.validate_repweights_finite()` takes a `call` argument, so the analysis-time error names the analysis function.
- `plans/error-messages.md` — row NF-1 lists the analysis functions as a second source.
- `tests/testthat/test-analysis-helpers.R`, `tests/testthat/_snaps/analysis-helpers.md` — the `.degf()` block from #400 is replaced by four blocks: all 13 functions refuse the design, the four values, the nonprob route, and one snapshot of the message.

## Changes

- Refuse a design with a non-finite replicate weight at the start of every analysis function.
- Remove the non-finite fallback in `get_freqs()` replicate totals and the non-finite filter in the degrees-of-freedom rank.
