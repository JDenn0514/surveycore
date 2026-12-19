# CH-5: GLM and anova code health

PR: https://github.com/JDenn0514/surveycore/pull/584 (branch `refactor/glm-anova-health`, auto-merge squash). CI was pending when this note was written.

- `R/` files changed: `R/glm.R`, `R/glm-anova.R`, `R/glm-clean.R`. Not changed: `R/glm-anova-dispatch.R`, `R/glm-methods.R`.
- Details, timing, complexity: `changelog/refactor-glm-anova-health.md`.
- For other workers:
  - The anova guards are `.check_same_fit_rows(full, reduced, hint, call)` and `.abort_lrt_needs_fit(hint, fix, call)` in `R/glm-anova.R`.
  - `.anova_fit_summary(fit)` is the `.meta` model summary. B8's third copy in `.anova_dispatch_list()` (`R/glm-anova-dispatch.R`) can call it once it moves to `R/utils.R`.
  - `survey_glm()` input checks now live in helpers at the end of `R/glm.R`. Each takes `call` = `survey_glm()`'s frame. `match.fun(na.action)` stays in `survey_glm()` on purpose: it looks names up from its caller's caller.
  - `.validate_decimals_namestyle()` and `match.arg()` stay in `.get_anova_single()`: both read the caller's frame.
- Found, not fixed (pre-existing on develop): `survey_glm(d, strata ~ y2)` and `survey_glm(d, psu ~ y2)` on a Taylor design stop with the untyped base error "non-numeric argument to binary operator". Same on develop and the branch.
- Old-against-new harness (724 calls) and bench script: scratchpad of this session, `cmp/harness.R`, `cmp/compare.R`, `cmp/bench.R`.
