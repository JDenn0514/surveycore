# Changelog: refactor/glm-anova-health

**Branch:** `refactor/glm-anova-health`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health step CH-5 of `plans/code-health-round-2.md` (on branch
`chore/code-health-review`). The GLM and anova code shares its repeated
guards and splits its five longest functions into helpers. **No behaviour
changes:** no output, error, warning, `call` or `_snaps/` file changes, and
no change to the exported API. No release note.

`R/` files changed: `R/glm.R`, `R/glm-anova.R`, `R/glm-clean.R`. Every new
helper is in the one file that uses it.

## Changes

- `refactor(glm): share the anova guards and split the long GLM functions`
- `style(glm): wrap long strings, snake-case names, move survey_glm() helpers`
- `test(glm): pin the comparison-path hints of the shared anova guards`

## Files Modified

- `R/glm.R`
- `R/glm-anova.R`
- `R/glm-clean.R`
- `tests/testthat/test-glm-anova.R`
- `changelog/refactor-glm-anova-health.md`

## Findings done

- **B10, the anova guards.** `.check_same_fit_rows()` holds the
  `surveycore_error_n_mismatch` check of the sequential LRT and of the
  comparison path. `.abort_lrt_needs_fit()` holds the
  `surveycore_error_lrt_requires_fit_object` abort of both paths. Each
  caller passes its own "i" bullet (and "v" bullet for the fit-object
  abort), so each keeps its wording. Both checks of the comparison LRT path
  still run; none was removed.
- **B8, the fit summary.** `.anova_fit_summary()` builds the `.meta` entry of
  `model` and of `model2`. The `inherits(@family, "family")` branches are
  gone: both returned `@family$family`. The family rebuild part of B8 was
  already one helper, `.glm_family_object()`, after #579.
- **B9, the LRT scaled deviance.** Already done by #579: both copies became
  `.lrt_deviance()`. Nothing left to do.
- **B18, the GLM fit rows.** `.glm_fit_rows()` replaces the three copies in
  `.glm_score()`, `.glm_replicate_vcov()` and `.glm_calibrated_vcov()`.
  `.glm_score()` passes no domain mask, because it zeroes the domain rows
  after.

## Functions split

- `survey_glm()`: `.glm_warn_groups()`, `.glm_resolve_formula()`,
  `.glm_check_model_vars()` (with `.glm_warn_design_var_response()`),
  `.glm_check_fit_weights()` and `.glm_check_na_fail()`. Each takes
  `survey_glm()`'s own frame as `call`, so errors still name
  `survey_glm()`. `match.fun(na.action)` stays in `survey_glm()`: it looks
  a name up from the caller of the function that calls it.
- `.get_anova_single()`: `.anova_check_fits()`, `.anova_check_mode()`,
  `.anova_check_tolerance()`, `.anova_result_table()`,
  `.anova_attach_row_labels()`, `.anova_design_type()` and
  `.anova_meta_args()`. `match.arg()` and `.validate_decimals_namestyle()`
  stay in `.get_anova_single()`: both read their caller's frame.
- `clean()`: `.clean_check_args()`, `.glm_reference_rows()`,
  `.glm_coef_labels()` (the six-way `term_type` chain) and
  `.glm_tidy_table()`. `match.call()` stays in `clean()`.
- `.reg_term_test()`: `.anova_test_labels()`, `.anova_test_columns()`,
  `.wald_term_stat()`, `.lrt_term_stat()` and `.lrt_design_effects()`. The
  internal `stopifnot()` stays in `.reg_term_test()`.
- `.glm_replicate_vcov()`: the refit loop body is `.glm_refit_one()`; the
  one-QR test is `.glm_rep_wls_ok()`; the variance sum is
  `.glm_rep_sigma()`. The fast routes of #574 and #579 and their fallbacks
  are unchanged, and no copy, model frame or `summary.glm()` call was added.

## Left out

- B8's third copy, in `R/glm-anova-dispatch.R`: a later step, with the
  helper in `R/utils.R`.
- B4, B5, B17 and the two-copy part of B11: out of this step's scope.
- The three known defects on `develop` (no-intercept sequential LRT, the
  LRT p-value at a statistic of 0, a domain with no positive weight): not
  fixed here.

## Verification

- Old against new: a harness ran 724 calls on `develop` (`c918bf2`) and on
  the branch, both installed into scratch libraries: `survey_glm()` on
  Taylor, SRS, FPC, replicate (BRR, bootstrap with `mse`), two-phase
  (`approx`, `full`), nonprob (with and without replicate weights) and
  calibrated designs, with and without a domain, for gaussian, binomial,
  poisson and quasibinomial; the input errors and warnings; the
  `survey_glm_fit` methods; `clean()` and `tidy()`; `get_anova()` LRT and
  Wald with F and Chisq, sequential, comparison, a list chain, design
  input, a collection, and every guard; and `get_diffs()`. Values, and the
  class, message and call of every condition, in order, compared with
  `waldo::compare(tolerance = NULL)`: 0 differences. A 1e-15 relative change
  in one p-value and one changed call were both caught.
- Two new tests pin the comparison-path hints of B10, which no snapshot
  covered. With the comparison hint swapped for the sequential one, the
  first goes red.
- Timing, `make_big(1e5, n_rep = 80)`, `y2 ~ y3 + g1 + g2`, `bench::mark()`
  with 25 runs and `filter_gc = FALSE`, back to back:

  | Case | `develop` median | branch median | memory (both) |
  |---|---|---|---|
  | `survey_glm()` Taylor | 152.1 ms | 154.0 ms | 153.4 MB |
  | `survey_glm()` replicate | 1398.7 ms | 1394.8 ms | 553.0 MB |
  | `get_anova()` LRT, Taylor | 614.8 ms | 609.6 ms | 329.8 MB |
  | `get_anova()` LRT, replicate | 1536.1 ms | 1346.0 ms | 646.5 MB |

  No case is slower. The branch does the same work on every route, so the
  12% gap on the replicate LRT is not attributed to this change.

## Complexity

`cyclocomp::cyclocomp()`, `develop` to branch:

| Function | Before | After |
|---|---|---|
| `.get_anova_single()` | 64 | 3 |
| `survey_glm()` | 47 | 6 |
| `clean()` | 41 | 11 |
| `.glm_replicate_vcov()` | 31 | 10 |
| `.reg_term_test()` | 19 | 8 |
| `.anova_compare()` | 12 | 11 |
| `.glm_score()` | 4 | 3 |
| `.glm_calibrated_vcov()` | 3 | 1 |

New helpers: `.glm_resolve_formula()` 26 (a run of guard clauses),
`.clean_check_args()` 19, `.anova_check_mode()` 16,
`.anova_check_tolerance()` 11, `.anova_result_table()` 11, and 8 or less
for the rest.
