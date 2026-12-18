# Changelog: refactor/latent-corr-confint-helpers

**Branch:** `refactor/latent-corr-confint-helpers`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health round 2, step CH-9: the latent correlation code and
`confint()` for survey results are split into helpers. No output changes.
Only `R/analysis-corr-latent.R` and `R/analysis-methods-coef-vcov.R` change
in `R/`. Each new helper stays in the file that uses it.

No release note: users see no change.

## Files Modified

- `R/analysis-corr-latent.R` — eleven helpers split out of
  `.corr_latent_pair()` and `.corr_replicate_variance_latent()`
- `R/analysis-methods-coef-vcov.R` — `.confint_resolve_parm()` and
  `.confint_est_se()` split out of `confint.survey_result()`
- `tests/testthat/test-analysis-methods-coef-vcov.R` — four blocks for the
  empty-matrix exit and the `parm` warnings
- `tests/testthat/test-analysis-corr-latent-variance.R` — three blocks for
  the PC-10 warnings and `.corr_latent_rho_z()`

## Changes

`R/analysis-corr-latent.R`:

- A18: `.corr_latent_rho_z()` holds the replicate-loop latent fit in
  `tryCatch`, written three times in `.corr_replicate_variance_latent()`
  before. It returns `atanh(rho)`, or `NA` when the fit fails. The SRS loop
  reads the full weight once, not once per replicate.
- A19: `.corr_warn_unordered_factor()` (2 copies before) and
  `.corr_warn_zero_count_levels()` (3 copies before). Each keeps its class
  and text.
- `.corr_latent_pair()` is split by step: `.corr_latent_check_design()`
  (PC-7), `.corr_latent_check_ordinal()` (PC-1),
  `.corr_latent_check_finite()` (PC-15), `.corr_latent_variance()` (the
  design-class dispatch), `.corr_latent_sqrt_var()` and
  `.corr_warn_boundary_rho()` (PC-9, PC-14). Every abort passes the
  caller's `call`.

`R/analysis-methods-coef-vcov.R`:

- `.confint_resolve_parm()` resolves a supplied `parm`. With A23, the three
  empty-matrix returns are now one return in `confint.survey_result()`.
- `.confint_est_se()` picks the stored or the recomputed estimate and SE.
- The two `level` checks with the same message are one check.

## Left as it was

- The df check loop in `confint.survey_result()` stays inline. As a helper,
  its abort needs `call = call`, and that changes the text of the base R
  error that `parm = 0` or a negative `parm` raises today
  (`Error in if (is.na(dfi) || ...)`). That error is a defect, not fixed
  here.
- The polyserial fit in `.corr_numerical_influence()` is not moved into
  `.corr_latent_rho_z()`: it aborts on failure where the replicate loops
  record `NA`.

## Proof of no output change

A scratch harness ran 1,133 cases on `origin/develop` and on this branch,
and compared each with `identical()`: the returned value, and for every
condition its class vector, message and `conditionCall()`, in order. All
1,133 are identical. The cases:

- `get_corr()` polychoric and polyserial on Taylor and JK1 replicate
  designs, with and without `group`, with unordered factors and zero-weight
  levels (both sides), the PC-1, PC-7 and PC-15 aborts, and
  `make_all_designs()`.
- `.corr_replicate_variance_latent()` and `get_corr()` with one failed
  replicate (PC-12 warning) and with all but one failed (PC-8 abort).
- `coef()`, `vcov()`, `SE()` and `confint()` on `get_means()`,
  `get_totals()`, `get_freqs()`, `get_corr()`, `get_quantiles()`,
  `get_ratios()`, `get_diffs()` and an empty `get_means()` result, with 17
  `parm` forms (missing, `NULL`, names, `NA`, unmatched, logical of both
  lengths, all-`FALSE`, 0, 99, -1, `integer(0)`) and 8 `level` values.

## Tests

Seven new blocks pin the moved paths: the one empty-matrix exit (by
`level`, by an all-`FALSE` logical, by an all-`NA` name), both `parm`
warnings together, one PC-10 warning per polychoric side, and the two
results of `.corr_latent_rho_z()`.

## Complexity (cyclocomp)

| Function | Before | After |
|---|---|---|
| `confint.survey_result` | 54 | 36 |
| `.corr_latent_pair` | 51 | 16 |
| `.corr_replicate_variance_latent` | 27 | 12 |

New helpers: `.confint_est_se` 13, `.confint_resolve_parm` 8,
`.corr_latent_variance` 7, `.corr_latent_rho_z` 6,
`.corr_latent_check_design` 5, `.corr_warn_unordered_factor` 5,
`.corr_latent_sqrt_var` 4, `.corr_warn_boundary_rho` 4,
`.corr_latent_check_finite` 3, `.corr_latent_check_ordinal` 3,
`.corr_warn_zero_count_levels` 3.
