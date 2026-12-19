# Changelog: refactor/l3-cross-file-helpers

**Branch:** `refactor/l3-cross-file-helpers`
**Status:** Complete
**Date:** 2026-12-18

## Summary

Code-health step L3 of round 2 (`plans/code-health-round-2.md` on branch
`chore/code-health-review`, "Deferred to the last pass"). The GLM, two-phase
and diffs code shares the helpers that span files. **No behaviour changes:**
no output, error, warning, `call` or `_snaps/` file changes, and no change to
the exported API. No release note.

`R/` files changed: `R/utils.R`, `R/glm.R`, `R/glm-anova-dispatch.R`,
`R/glm-clean.R`, `R/glm-methods.R`, `R/variance-twophase.R`,
`R/analysis-diffs.R`, `R/analysis-diffs-helpers.R`.

## Changes

- `refactor(glm): share the cross-file GLM, two-phase and diffs helpers`

## Files Modified

- `R/utils.R`
- `R/glm.R`
- `R/glm-anova-dispatch.R`
- `R/glm-clean.R`
- `R/glm-methods.R`
- `R/variance-twophase.R`
- `R/analysis-diffs.R`
- `R/analysis-diffs-helpers.R`
- `tests/testthat/test-analysis-diffs-helpers.R`
- `tests/testthat/test-glm-methods.R`
- `changelog/refactor-l3-cross-file-helpers.md`

## Findings done

- **B4, the two-phase 3 × 3 covariance.** `.vcov_pair_twophase()` builds a
  full-length n × 3 influence matrix and calls `.twophase_var_score_matrix()`
  in place of six written-out `.twophasevar()` calls. The helper moves from
  `R/glm.R` to `R/utils.R`, unchanged. It calls `.twophasevar()` in the same
  order as the old code: the three variances, then the pairs (a, b), (a, c),
  (b, c).
- **B11, the 2-copy part.** `.check_not_collection(x, fn_name, call)` in
  `R/utils.R` holds the `surveycore_error_collection_not_supported_by_fn`
  abort of `survey_glm()` and `get_anova()`. `call` defaults to the caller's
  frame, so each error still names its exported function. It is the
  opposite of `.check_collection_arg()` (`R/survey-collection.R`), which
  aborts unless `x` is a collection, so that file did not change.
- **B17, the clamped residual df.** `.glm_resid_df(degf, n_coef)` in
  `R/utils.R` is `max(1, degf - (n_coef - 1L))`. It replaces the five
  copies: `.glm_confint()`, `clean()`, `summary.survey_glm_fit()`,
  `df.residual.survey_glm_fit()` and `.extract_me_estimates()`.
- **The PR #590 helpers.** `.get_glm_weights()` and `.vcov_pair_twophase()`
  call `.twophase_cal_weights()`; `.get_glm_weights()` still sets the
  weight of every row outside phase 2 to 0. `.glm_replicate_vcov()` calls
  `.rep_rscales()`. Its default is `rep(1L, n_rep)` where the old line wrote
  `rep(1.0, n_rep)`; the vector is read only by `rscales > 0` and
  `rscales[r] * outer(d_r, d_r)`, and `1L * x` equals `1.0 * x` exactly, so
  the covariance is identical. Both helpers stay in `R/analysis-helpers.R`,
  which already has callers in several files.
- **`.build_diffs_output()`** takes `(result, ctx, opts)`. `get_diffs()`
  builds the two lists, as the helper did before. The 23 direct calls in
  `tests/testthat/test-analysis-diffs-helpers.R` pass the same values as
  lists.

## Finding left out

- **B8, the third copy of the fit summary** in `.anova_dispatch_list()`. It
  is not the same as `.anova_fit_summary()`: for a fit whose `@family` has
  class `"family"` it returns `@family$family` with no `NA` fallback. A
  hand-built fit with a family-classed `@family` that has no `family`
  element gets `NULL` in `.meta$models` on `develop` and would get `NA`
  through the helper. The comparison below shows that input reaches the
  `$models` build, so moving the copy changes output. `.anova_fit_summary()`
  stays in `R/glm-anova.R`.

## Verification

- Old against new, `develop` at `62d67e04` against the branch, both
  installed into scratch libraries: every value, and the class, message and
  `call` of every condition in order.
  - The CH-5 GLM and anova harness plus 238 new cases (JKn with stored
    `rscales`, a JKn `rscales` of 0, JK1; anova chains of 3 and 4 fits on
    ten designs and three families; fits with a plain-list, bare or partial
    `@family`; both collection guards; a fit with clamped df through
    `summary()`, `confint()`, `df.residual()`, `clean()` and `get_diffs()`;
    six two-phase designs through `survey_glm()`, `get_anova()`,
    `get_diffs()` and `.get_glm_weights()`; `get_diffs()` with every option
    on six designs): 962 cases, 0 differ.
  - The CH-7 pair-variance harness (`get_corr()`, `get_covariance()` and the
    `.vcov_pair_*()` helpers on every two-phase shape): 2,698 cases, 0
    differ.
  - The CH-8 diffs harness: 79 cases, 0 differ once calls are compared by
    `deparse()` (3 differ in srcref attributes only, two of them
    `get_t_test()` cases this change does not reach).
- New test in `tests/testthat/test-glm-methods.R`: `summary()`, `confint()`
  and `clean()` use the clamped df of 1 on a fit with degf - p + 1 = -1.

## Cyclomatic complexity (`cyclocomp::cyclocomp()`)

| Function | Before | After |
|---|---|---|
| `survey_glm()` | 6 | 5 |
| `.get_glm_weights()` | 2 | 2 |
| `.glm_replicate_vcov()` | 10 | 9 |
| `get_anova()` | 20 | 19 |
| `.vcov_pair_twophase()` | 6 | 6 |
| `.twophase_var_score_matrix()` (moved) | 9 | 9 |
| `.glm_confint()` | 2 | 2 |
| `clean()` | 11 | 11 |
| `summary.survey_glm_fit()` | 1 | 1 |
| `df.residual.survey_glm_fit()` | 1 | 1 |
| `.extract_me_estimates()` | 12 | 12 |
| `.build_diffs_output()` | 7 | 7 |
| `get_diffs()` | 67 | 67 |
| `.check_not_collection()` (new) | – | 2 |
| `.glm_resid_df()` (new) | – | 1 |

## Timing

`make_big(1e5, n_rep = 80)` from `bench/setup.R`, 25 runs per case,
`filter_gc = FALSE`, both builds installed into scratch libraries through
`SURVEYCORE_BENCH_LIB`, run back to back as base, branch, base, branch.
Median ms, round 1 / round 2:

| Case | Base | Branch |
|---|---|---|
| `survey_glm(y2 ~ y3 + g1 + g2)` Taylor | 195.7 / 172.5 | 181.1 / 177.5 |
| `survey_glm(y2 ~ y3 + g1 + g2)` replicate | 1456.6 / 1414.1 | 1425.5 / 1392.9 |
| `get_anova()` LRT, Taylor | 757.2 / 758.5 | 715.8 / 705.1 |
| `get_diffs(y1, treats = g2)` Taylor | 187.6 / 196.7 | 187.9 / 182.7 |

No case is slower in both rounds; the differences are machine noise. Memory
allocated is identical in every case (153.4, 553.3, 329.8 and 163.3 MB).
None of the changed lines is on a hot path.
