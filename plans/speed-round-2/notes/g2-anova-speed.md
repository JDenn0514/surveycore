# G2: get_anova() speed

PR: https://github.com/JDenn0514/surveycore/pull/579 (branch `refactor/anova-reduced-refits`, auto-merge squash).

- Only `R/glm-anova.R` and `R/glm.R` changed in `R/`. Details, bench, review
  and complexity: `changelog/refactor-anova-reduced-refits.md`.
- For other workers: the steps of `survey_glm()` after the fit now live in
  `.glm_finish()` (`R/glm.R`). A change to the convergence, singular or
  separation checks, the variance, the df or the constructor of
  `survey_glm()` goes there. `get_anova()` calls it too.
- `.glm_degrees_of_freedom()` takes `degf_raw = NULL`; `get_anova()` passes
  the full model's df for a reduced model on the same rows, so `.degf()` is
  not called on that route. A test counts `.degf()` calls (expects 0 in a
  3-term LRT).
- Pre-existing on develop, not fixed:
  - A sequential LRT on a no-intercept model (`y ~ 0 + x + g`) aborts with
    an untyped `S7_error_validation_failed` when the last reduced model is
    empty.
  - `.pFsum_sad(0, ...)` and `.pchisqsum_sad(0, ...)` fail at 0 (the
    known p-value failure after `surveycore_warning_negative_deviance_diff`).
  - `tests/testthat/test-glm-anova-numerical.R` block "BRR replicate
    Wald/F" always skips: it greps `^prwgtp`, but `acs_pums_wy` names its
    replicate columns `pwgtp1`..`pwgtp80`.

## Follow-up: PR #580 and the assertion-count check

- After #579 merged, `ubuntu-latest (devel)` failed: R-devel's `glm.fit()` no longer warns "NaNs produced" for a negative weight.
- PR #580 replaced the two `expect_warning("NaNs produced")` calls in test-glm-anova.R with `expect_false(.lrt_one_qr_ok(...))` checks and a poisson case. It merged by auto-merge at 2026-12-18T07:06:07Z.
- Its `assertion-count` check failed (run 50244185125). The check counts condition assertions only: 2029 -> 2027, test-glm-anova.R 53 -> 51. The total expectation count stayed at 263.
- I did not add the label `removes-assertions` and did not work around it. The leader decides.
