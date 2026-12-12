# refuse-nonfinite-repweights

Every analysis function refuses a design with an `NA`, `NaN`, `Inf` or `-Inf`
replicate weight. Issue #403, PR #410.

- Workflow: direct work plus one review pass (user choice). The review found
  no defects.
- The check is in `.check_unsupported_class()` and reuses
  `.validate_repweights_finite()` from `R/core-classes.R`. Only a design saved
  before #401 and read back with `readRDS()` can reach it, because `readRDS()`
  does not run the S7 validators.
- Removed: the full-product fallback of `.freq_rep_total()`, the `rep_finite`
  field of `.cell_context()`, and the non-finite column filter in `.degf()`.
- Results on finite designs did not change. The review compared 72 results
  (BRR, JK1 and bootstrap; replicate and nonprob) with `develop` at
  tolerance 0.
- Follow-ups from the review: #411 (a collection error does not name the
  member survey) and #412 (`get_anova()` errors name `survey_glm()`).
- `.degf()` returns `Inf` for every `survey_nonprob` design on purpose. That
  is a settled decision in
  `archive/nonprob-bootstrap-variance/decisions-nonprob-bootstrap-variance.md`
  (Issue 9), not a gap.
