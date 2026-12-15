# Changelog: fix/confint-result-intervals

**Branch:** `fix/confint-result-intervals`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #458. `confint()` on the results of `get_diffs()`, `get_corr()` and
`get_quantiles()` gave intervals that differed from the result's own
`ci_low` and `ci_high` columns. It built a symmetric t interval from the SE
and the stored df for every result type.

## Decision

`confint()` returns the same interval as the result's own CI columns. The
columns match `survey`, so `confint()` now does too. Recorded before the
change, from the issue and the task brief:

- `get_diffs()`: the columns and p-values use the residual df,
  `degf - p + 1` for `p` model coefficients, as `svyglm()` does. The result
  stored `fit@degf`. It now stores `df.residual(fit)`, and the t interval
  `confint()` builds is the column interval.
- `get_corr()`: the columns are the Fisher-z interval,
  `tanh(atanh(r) +/- z * se / (1 - r^2))` with `z` from the standard normal
  (#450, #480). `confint()` now builds that interval through the same helper,
  `.corr_fisher_interval()` in `R/utils.R`. It does not read the stored df.
  The polychoric and polyserial columns use the same formula, so they match
  too.
- `get_quantiles()`: the columns are the Woodruff interval, which cannot be
  rebuilt from the SE. `confint()` on a `svyquantile()` result returns the
  stored interval. `get_quantiles()` now stores its interval and
  `conf_level` in the `.survey_result` attribute, whether or not `variance`
  shows them, and `confint()` returns it. With no `level`, `confint()` uses
  the stored `conf_level`. Another `level` raises the new error
  `surveycore_error_confint_level_unavailable` (SCR-5).

The other result types were checked and already agree: `get_means()`,
`get_totals()`, `get_freqs()`, `get_ratios()` and `get_covariance()`. On the
parity frame, across designs `T_sc`, `R_JK1_mse`, `TP_approx`, `NP_wt` and
`CAL_lin`, every type now gives the column interval to within 2.3e-13.

## Output that moves

- `confint()` on a `get_diffs()` result: the critical value uses `df - p + 1`
  in place of `df`. Parity frame, design `T_sc`, row `b - a`: `-2.306989`
  before, `-2.311090` after, the `ci_low` column.
- `attr(get_diffs(...), ".survey_result")$df`: the residual df, 34 in place
  of 36 on that design.
- `confint()` on a `get_corr()` result: the Fisher-z interval in place of a
  Wald interval on `r`. It no longer raises `surveycore_error_invalid_df` on
  a latent correlation from a replicate design, which stores no df.
- `confint()` on a `get_quantiles()` result: the Woodruff interval in place
  of a Wald interval. `confint(result, level = l)` with `l` other than the
  result's `conf_level` now raises an error.
- No result column moves.

## Review

One fresh opus review agent ran on the first commit with the brief in
`.claude/rules/github-strategy.md`. It reported four defects. Each was run
again here, and three are fixed in the second commit:

1. `confint()` on a filtered or reordered `get_quantiles()` result gave
   another row's interval: the stored bounds were read by position. They are
   now a matrix keyed by coefficient name. Test: "keeps each row's CI".
2. A `get_quantiles()` result saved before this change made `confint()`
   raise an error. It now returns the symmetric t interval on the SE it gave
   before, with the new warning
   `surveycore_warning_confint_no_stored_interval` (SCR-W5).
3. `confint()` on a `get_corr()` result at the default `variance = "ci"`
   returned `NA`: the Fisher-z branch read the `se` column, which that call
   does not show. `get_corr()` now stores the unrounded `r` and SE by name in
   `.survey_result`, and `confint()` reads them.
4. `confint()` on `get_corr(decimals = 2)` built the interval from the
   rounded `r` and SE, about 0.004 off. Fixed by the same stored values. The
   same rounding effect on `get_means()` and the other t-interval types
   predates this change and is not changed here.

Not changed: an out-of-range numeric `parm` on a quantile or correlation
result returns an `NA` row; on other types it raises
`surveycore_error_invalid_df`, as before.

## Not changed

`confint()` builds the `get_diffs()` and other t intervals from the `se`
column. A result computed with `variance = "ci"` alone has no `se` column,
and `confint()` returns `NA` for it, as it did before. `get_corr()` and
`get_quantiles()` results do not depend on the `se` column.

## Release note

- `confint()` on the results of `get_diffs()`, `get_corr()` and
  `get_quantiles()` returns the same interval as the `ci_low` and `ci_high`
  columns: the model's residual df for `get_diffs()`, the Fisher-z interval
  for `get_corr()`, and the stored Woodruff interval for `get_quantiles()`.
  On a `get_quantiles()` result, a `level` other than the call's
  `conf_level` raises `surveycore_error_confint_level_unavailable` (#458).

## Files Modified

- `R/analysis-methods-coef-vcov.R`: `confint.survey_result()` branches for
  quantiles and correlations; roxygen `@details`
- `R/analysis-diffs.R`: step 23 stores `stats::df.residual(fit)`
- `R/analysis-corr.R`: the Pearson interval calls `.corr_fisher_interval()`;
  stores `r` and `se` by name in `.survey_result`
- `R/analysis-quantiles.R`: stores the interval, keyed by coefficient name,
  and `conf_level` in `.survey_result`
- `R/utils.R`: `.corr_fisher_interval()`
- `plans/error-messages.md`: SCR-5 and SCR-W5
- `man/confint.survey_result.Rd`
- `tests/testthat/helper-cell-golden.R`: `cell_golden_strip()` drops the two
  new quantile fields, `ci` and `conf_level`, which the golden fixture
  predates. The fixture still checks the same interval through the
  `ci_low` and `ci_high` columns.
- `tests/testthat/test-analysis-methods-coef-vcov.R`: section 14, sixteen
  blocks; one snapshot

## Verification

- Oracles: `confint()` on `get_diffs()` against `confint()` on `svyglm()`;
  `confint()` on `get_quantiles()` against `confint()` on `svyquantile()`.
- Break-it: with the three changed R files reverted, all twelve new blocks
  fail.
