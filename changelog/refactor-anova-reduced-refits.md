# Changelog: refactor/anova-reduced-refits

**Branch:** `refactor/anova-reduced-refits`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Speed round 2, step G2: `get_anova()` runs faster in plain R. Only
`R/glm-anova.R` and `R/glm.R` change. Nothing new is stored on the design
and nothing is kept between calls.

## Changes

- `get_anova()` fits each reduced model from the full model's matrix and
  frame, where `.refit_drop_route()` covers the call, and reuses the full
  model's design df for it.
- The gaussian LRT deviance comes from one weighted QR; each LRT deviance
  is computed once per call; the LRT's `cov.unscaled` comes from
  `.glm_bread()`.
- The steps of `survey_glm()` after the fit move into `.glm_finish()`.

## Decision

Written before the code, from the speed report
(`bench/prototypes/round-2-report.md` on `chore/speed-round-2-prototypes`,
section "get_anova()") and the leader's brief.

The rule: the Wald test does not change. The LRT statistic and p-value move
by rounding only (the prototype measured 2.2e-11 relative), inside the
oracle tolerances. Every warning and error stays as it is today. Where a
faster route does not cover an input, that input keeps today's route, with
a test.

1. The gaussian identity-link LRT deviance is the residual sum of squares
   of one weighted least-squares QR (`.lm.fit()`, with the rank tolerance
   `glm.fit()` uses, `min(1e-7, epsilon / 1000)`). Other families, and
   weights, responses or columns that are not finite, or a negative weight,
   keep `glm.fit()`.
2. In the sequential LRT the reduced model of step i is the full model of
   step i - 1, so its rescaled deviance is computed once and passed to the
   next test as an argument. Nothing is kept after the `get_anova()` call.
3. `cov.unscaled` in `.reg_term_test()` comes from `.glm_bread()` (G1):
   `chol2inv()` of the fit's QR, the lines `summary.glm()` runs.
4. A reduced model is fitted from the full fit: the kept columns of the full
   model matrix, the full model frame without the dropped columns, and
   `glm.fit()` on them with the default control the refit uses today. The
   `glm` object is put together as `stats::glm()` does. Then the steps of
   `survey_glm()` after the fit run on it: the convergence, singular and
   separation checks, the variance, the degrees of freedom and the
   constructor. Those steps move out of `survey_glm()` into one helper that
   both routes call. The route runs only when all of these hold, else
   today's refit runs:
   - the design is `survey_taylor` or `survey_replicate`, with no groups;
   - the refit resolves `na.action` to `na.omit` and the full fit dropped
     its `NA` rows with `na.omit`;
   - the response is a bare column name that is not a design variable;
   - every term is a main effect named by a data column, with no
     `contrasts` attribute on the column, and no offset;
   - no row that the full fit dropped for `NA` is complete on the variables
     of the reduced model, so both models use the same rows. A dropped term
     with `NA` rows of its own takes today's refit, and the LRT still aborts
     with `surveycore_error_n_mismatch`.
5. The last reduced model of the LRT (no variance) is built by the same
   route. It runs the same checks, so the insufficient-df warning is raised
   where today raises it.
6. The design degrees of freedom of a reduced model fitted by this route
   are the full model's, passed as an argument: the rows are the same, so
   `.degf()` would return the same value. The insufficient-df check still
   runs on that value. `.degf()` does not change.

Not built: the LRT deviances of every nested model from one QR in term
order. The prototype measured it slower (508 to 787 ms).

## What changed in the build

- Idea 5 (the last reduced model "light") is not a separate route. The
  last reduced model goes through the same route with no variance and the
  full model's df. So it runs the same convergence, singular and separation
  checks, and it raises the insufficient-df warning where `develop` raises
  it. No exception for that warning is needed.
- The reduced model's df (idea 6) is reused for every refit by the route,
  in the Wald chain too, not only in the LRT.
- `survey_glm()` refits on a grouped design and on a design-variable
  response warn on every call. Both keep today's refit, so the warnings
  repeat as on `develop`.
- `.refit_from_full()` runs `.check_unsupported_class()` as `survey_glm()`
  does, so a design with a non-finite replicate weight still aborts in the
  refit.

## Output that changes

- The LRT statistic and p-value move in the last digits. On the bench data
  the largest relative difference was 2.2e-11 (statistic) and 1.1e-11
  (p-value). `deff`, `ddf` and the whole Wald table are bit-identical.
- A reduced model that the route builds keeps its model matrix in
  `@fit_$x`. Reduced models are internal to `get_anova()`; none is
  returned.

## Files Modified

- `R/glm.R`: the steps of `survey_glm()` after the fit move into
  `.glm_finish()`; `.glm_degrees_of_freedom()` takes an optional
  precomputed df
- `R/glm-anova.R`: `.refit_from_full()`, `.glm_drop_fit()`, the route
  predicates `.refit_drop_route()`, `.refit_route_fit_ok()`,
  `.refit_route_positions()`, `.refit_route_rows()`,
  `.refit_rows_come_back()`, `.glm_plain_column()`; `.lrt_deviance()`,
  `.lrt_one_qr_ok()`, `.glm_family_object()`; a `dev_full` argument on
  `.reg_term_test()`
- `tests/testthat/test-glm-anova.R`: 28 blocks for the route, its results
  against `survey_glm()` and against today's refit, and each case that
  keeps today's refit
- `tests/testthat/test-glm-anova-numerical.R`: two three-term LRT oracle
  blocks against `survey::regTermTest()` (SDR replicate, Taylor
  quasibinomial)

## Review

One fresh review agent ran the brief of `.claude/rules/github-strategy.md`
on the first commit. It found no defect. It compared `develop` with the
branch on Taylor, replicate (bootstrap, JK1, BRR), two-phase, nonprob, SRS,
FPC and domain designs; gaussian, binomial, quasibinomial, poisson, Gamma
and quasipoisson; NA, NaN and Inf in the response and predictors;
`na.exclude`, `na.fail`; interactions; comparison mode. The Wald results
moved by 0; the LRT by 3.2e-12 relative at most; every warning and error
was the same.

Not changed here, because `develop` has it too:
- A sequential LRT on a no-intercept model (`y ~ 0 + x + g`) aborts with
  an untyped `S7_error_validation_failed` ("coefficients must be
  non-empty") when the last reduced model has no column.
- After `surveycore_warning_negative_deviance_diff`, the p-value fails at a
  difference of 0: `.pFsum_sad(0, df = 1L, a = 1, ddf = 10, mean.deff =
  1, lower.tail = FALSE)` gives "f.lower = f(lower) is NA", and
  `.pchisqsum_sad(0, df = 1L, a = 1, lower.tail = FALSE)` gives "invalid
  'xmin' value".

## Verification

Bench: `make_big(1e5, n_rep = 80)`, model `y2 ~ y3 + g1 + g2`,
`bench::mark()` with 25 runs and `filter_gc = FALSE`, the two builds
installed in a scratch library and run back to back on one laptop.

| Case | `develop` median | branch median | `develop` memory | branch memory |
|---|---|---|---|---|
| `anova_tay` LRT | 1265.8 ms | 740.1 ms | 1223.8 MB | 328.3 MB |
| `anova_rep` LRT | 2431.3 ms | 1536.5 ms | 1876.6 MB | 646.5 MB |
| `anova_tay` Wald | 358.5 ms | 230.4 ms | 483.0 MB | 185.3 MB |
| `anova_rep` Wald | 1389.3 ms | 1086.3 ms | 1026.0 MB | 505.2 MB |

Cyclomatic complexity (`cyclocomp::cyclocomp()`), `develop` to branch:
`survey_glm()` 63 to 47, `.reg_term_test()` 21 to 19,
`.glm_fit_weighted()` 2 to 4, `.refit_drop_terms()` 4 to 5,
`.glm_degrees_of_freedom()` 2 to 3; `.anova_sequential()` 9 and
`.get_anova_single()` 64 unchanged. New: `.glm_finish()` 18,
`.refit_route_rows()` 9, `.glm_drop_fit()` 8,
`.refit_route_positions()` 7, `.refit_drop_route()` 5,
`.refit_route_fit_ok()` 4, `.lrt_one_qr_ok()` 4, `.refit_from_full()` 3,
`.refit_rows_come_back()` 3, `.glm_family_object()` 2,
`.glm_plain_column()` 2, `.lrt_deviance()` 1.
