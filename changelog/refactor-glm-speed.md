# Changelog: refactor/glm-speed

**Branch:** `refactor/glm-speed`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Speed round 2, step G1: `survey_glm()` runs faster in plain R. Only
`R/glm.R` changes. Nothing new is stored on the design and nothing is cached
between calls.

## Decision

Written before the code, from the speed report
(`bench/prototypes/round-2-report.md` on `chore/speed-round-2-prototypes`,
section "survey_glm() and get_diffs()") and the leader's brief.

The rule: every coefficient, standard error, warning and error stays as it
is today, to the oracle tolerances (point 1e-10, SE 1e-8). Where a faster
route does not cover an input, that input keeps today's route, with a test.

1. Fit on the formula columns of the domain rows, not on every column.
2. The bread `cov.unscaled` comes from `chol2inv()` of the fit's own QR, the
   same lines `summary.glm()` runs. A fit of rank 0 keeps `summary()`.
3. A gaussian identity-link fit runs `glm()` with `maxit = 1`, one weighted
   QR. The fit object gets back the `control`, `call$control`, `iter` and
   `converged` that today's 2-iteration fit has. Only the "algorithm did not
   converge" warning of that call is muffled. The route needs default-like
   control: `maxit >= 2`, `epsilon >= 1e-8`, `trace = FALSE`, and no
   `start`, `etastart` or `mustart`. Any other input keeps today's fit.
4. The Taylor meat sums the score matrix to stage-1 PSU totals before
   `.svy_recvar()`. Only for one effective stage, finite scores, each PSU
   in one stratum, and an FPC constant in each stratum. Otherwise today's
   route.
5. A gaussian identity-link replicate design solves each replicate from the
   normal equations of one cross product of the replicate weights with the
   column products. The columns are first multiplied by the inverse of the
   full-sample R factor, so each replicate's system is near the identity
   and its rounding error stays small. A replicate with a negative weight,
   a weight that is not finite, a zero weight total, a failed `chol()` or a
   small `chol()` pivot uses today's per-replicate QR.
6. The predictor-level check reads the model frame `glm()` built. The fit's
   warnings are held until the check is done. When a predictor fails the
   check, or a factor with a `contrasts` attribute lost a level, or
   `glm()` raised an error, today's check runs on its own frame. So the
   abort comes with today's class, message and warnings before it, and no
   warning of the fit comes before it.
7. `term_assign` comes from the one model matrix that the variance step
   also uses, so the matrix is built once and not twice.

## What changed in the build

Idea 4 did not ship. On the bench data the variance on PSU totals took
16.8 ms and the variance on rows 17.5 ms, with more memory for the PSU
totals. `.svy_onestage()` has summed its input by PSU before anything else
since it was vectorised, so the prototype's gain was already in `develop`.

Three other points of the decision moved when they were measured against
`develop` on 107 cases (every design class, gaussian, binomial and poisson,
domains, `NA` rows with `na.omit` and `na.exclude`, offsets, zero and
negative weights, rank-deficient fits, one-level factors, the four lonely-PSU
rules, an FPC, two stages):

- Idea 3: with an offset and an intercept, `glm()` fits the null model again
  for the null deviance, with the same `maxit = 1`. That call warned "did not
  converge". Its message is muffled too; its one QR is exact as well.
- Idea 6: `glm()` builds its frame with unused levels dropped, so a factor
  with a `contrasts` attribute loses the attribute there with a "contrasts
  dropped" warning, and a `log()` of a negative value warns "NaNs produced".
  `develop` raised each such warning twice: once from the level check's
  frame and once from `glm()`'s. The full check now also runs whenever the
  fit warns inside `model.frame.default()`, so each warning still comes
  twice. Only a fit whose frame raises no warning skips the second frame.
- Idea 2: `summary.glm()` warns "observations with zero weight not used for
  calculating dispersion" when a prior weight is 0, which a `survey_nonprob`
  design allows. Such a fit keeps `summary()` for the bread, so the
  warnings stay as they are.

## Output that changes

- `model@fit_$data` and `model@fit_$call$data` hold the formula's columns of
  the domain rows, not every column. No surveycore function reads either.
  `stats::update()` on the inner fit with a new variable would not find it.
- A gaussian replicate standard error can move in its last digits: the
  largest relative difference on the 107 cases was 9e-12, and the oracle
  tolerance is 1e-8. Taylor, two-phase, calibrated and nonprob fits were
  bit-identical in every field compared.

## Files Modified

- `R/glm.R`: new helpers `.glm_bread()`, `.glm_qr_r()`,
  `.glm_wls_refit_all()`, `.glm_frame_levels_ok()`, `.glm_fit_data()`,
  `.glm_run()`, `.glm_one_qr_ok()`, `.glm_fit_checked()`,
  `.glm_in_model_frame()`; an `mm` argument on `.glm_score()`,
  `.glm_vcov_dispatch()`, `.glm_replicate_vcov()` and
  `.glm_calibrated_vcov()`
- `tests/testthat/test-glm.R`: 14 blocks for the routes and their fallbacks
- `tests/testthat/test-glm-numerical.R`: two `svyglm()` oracle blocks; the
  mocks that detect the least-squares route also mock
  `.glm_wls_refit_all()`

## Review

One fresh review agent ran the brief of `.claude/rules/github-strategy.md`.
It found one defect and no numerical difference.

- When no domain row has a positive weight, `glm.fit()` stops at iteration
  1, and `develop` warns "glm.fit: algorithm did not converge" before the
  error. The one-QR route muffled that warning. Fix: `.glm_run()` holds the
  muffled warnings and raises them again when the call ends in an error. A
  test in `test-glm.R` covers it.
- Not changed here, because `develop` has it too: that same input ends in
  the untyped error "object 'fit' not found" from `glm.fit()`.

## Verification

Bench: `make_big(1e5, n_rep = 80)`, model `y2 ~ y3 + g1 + g2`,
`get_diffs(y1, treats = g2)`, `bench::mark()` with 25 runs and
`filter_gc = FALSE`, the two builds run back to back on one laptop.

| Case | `develop` median | branch median | `develop` memory | branch memory |
|---|---|---|---|---|
| `glm_tay` | 424.9 ms | 257.8 ms | 504.3 MB | 285.2 MB |
| `glm_rep` | 3565.0 ms | 1484.6 ms | 2528.3 MB | 676.9 MB |
| `diffs_tay` | 411.6 ms | 272.5 ms | 493.5 MB | 292.0 MB |
| `diffs_rep` | 2414.7 ms | 1063.3 ms | 2008.7 MB | 594.6 MB |

Cyclomatic complexity (`cyclocomp::cyclocomp()`), `develop` to branch:
`survey_glm()` 65 to 63, `.glm_replicate_vcov()` 29 to 31, `.glm_score()`
3 to 4. New helpers: `.glm_bread()` 8, `.glm_fit_checked()` 7,
`.glm_fit_data()` 2, `.glm_frame_levels_ok()` 16, `.glm_in_model_frame()`
6, `.glm_one_qr_ok()` 13, `.glm_qr_r()` 8, `.glm_run()` 7,
`.glm_wls_refit_all()` 16.

The 107-case comparison with `develop` gives the same warnings and errors
on every case, including the review case.
