# refuse-inf-main-weight

The constructors and the `survey_taylor`, `survey_replicate` and
`survey_nonprob` validators refuse an `Inf` main weight with
`surveycore_error_weights_nonfinite`. Issue #402, PR #415.

- Workflow: direct work plus one review pass (user choice). The review found
  no defects in the change.
- `NA` and `NaN` main weights stay valid as a missing weight. `-Inf` keeps
  its old class, because the sign checks run first.
- The check is `.validate_weights_finite()` in `R/utils.R`.
- `as_survey(probs = )` with a probability of 0 is now refused. The message
  names the internal column `..surveycore_wt..`, not the `probs` column.
- A design saved with an `Inf` main weight and read back with `readRDS()` is
  not checked. No analysis-time check was added.
- Follow-ups from the review: #413 (`NA` main weights break `get_means()` and
  `get_totals()`) and a missing weight check in the `survey_twophase`
  validator.
