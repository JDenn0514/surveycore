# Changelog: refactor/anova-reduced-refits

**Branch:** `refactor/anova-reduced-refits`
**Status:** In progress
**Date:** 2026-12-17

## Summary

Speed round 2, step G2: `get_anova()` runs faster in plain R. Only
`R/glm-anova.R` and `R/glm.R` change. Nothing new is stored on the design
and nothing is kept between calls.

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
