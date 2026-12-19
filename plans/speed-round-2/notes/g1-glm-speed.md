# G1: survey_glm() speed

PR: https://github.com/JDenn0514/surveycore/pull/574 (branch `refactor/glm-speed`, auto-merge squash).

- Only `R/glm.R` changed in `R/`. Details, bench and review: `changelog/refactor-glm-speed.md`.
- For other workers: `survey_glm()` now muffles and re-raises warnings in
  `.glm_fit_checked()` and `.glm_run()`. A change that adds a warning inside the
  glm fit must keep the order of held warnings.
- Pre-existing, not fixed: a domain with no positive weight ends in the untyped
  error "object 'fit' not found" from `glm.fit()`. A typed
  `surveycore_error_empty_domain` (or a weights error) belongs there. Needs a new
  check in `survey_glm()` before the fit.
