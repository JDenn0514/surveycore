# Changelog: refactor/glm-replicate-gaussian-wls

**Branch:** `refactor/glm-replicate-gaussian-wls`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 8 of `plans/speed-profile.md` (hotspot 3, part 2). For the gaussian
family with the identity link, `.glm_replicate_vcov()` solves each
replicate as one weighted least-squares fit, in place of
`stats::glm.fit()`. Every other family stays on `glm.fit()`.

For this family `glm.fit()` reaches the least-squares solution in its first
IRLS step: the working response is `y - offset` and the working weights are
the prior weights. The new helper `.glm_wls_refit()` runs that step once,
with the QR routine and rank tolerance that `glm.fit()` uses
(`stats::.lm.fit()`, tolerance `min(1e-7, epsilon / 1000)`). It matches
`glm.fit()` on these inputs:

- rows with weight 0, and rows with a negative weight: both are left out
- an aliased column in one replicate: its coefficient is `NA`
- a weight that is not finite: `glm.fit()` raises an error, and the
  replicate gets zero deviation, as before

With `control = list(maxit = 1)`, `glm.fit()` stops before its convergence
check passes, so that case stays on `glm.fit()`.

**No behaviour changes.** The tests compare each gaussian fit with the same
model fitted as `quasi(link = "identity", variance = "constant")`, which
stays on `glm.fit()`. Coefficients agree to 1e-10 and the variance to 1e-8.
One review pass (`github-strategy.md`) ran the `develop` code and this
change on the same calls and found bit-identical `vcov()` in every case,
including domains, a 6-row domain, JK1 zero weights and an ill-conditioned
predictor.

Median time, `nhanes_2017` complete cases (6302 rows), 80 bootstrap
replicates, before (`develop` at `a23b3c6d`, with step 3) and after:

| call | before (ms) | after (ms) |
|---|---|---|
| `survey_glm()` gaussian | 742 | 249 |
| `survey_glm()` quasibinomial | 1633 | 1601 |
| `get_anova()` gaussian, LRT | 1578 | 541 |
| `get_anova()` quasibinomial, LRT | 3034 | 2952 |
| `get_anova()` gaussian, Wald | 1248 | 378 |
| `get_anova()` quasibinomial, Wald | 2537 | 2709 |

Quasibinomial does not use the new path; its rows show the run-to-run
noise.

## Files Modified

- `R/glm.R`: `.glm_replicate_vcov()` takes the least-squares path for a
  gaussian identity-link fit; new helper `.glm_wls_refit()`
- `tests/testthat/test-glm-numerical.R`: the gaussian path against the
  `glm.fit()` path (BRR with an offset and NA rows, a domain, JK1-style zero
  weights, negative weights, `maxit = 1`), a JK1 `svyglm()` oracle, and the
  helper against `glm.fit()` on an aliased column, negative weights and
  weights that are not finite

## Changes

- refactor: gaussian identity-link replicate refits are one weighted
  least-squares solve
