# Decisions: refuse non-finite replicate weights at analysis time (#403)

Workflow: direct work plus one review pass (user choice, 2026-12-12).

## D1. Refuse, do not accept (user, 2026-12-12)

A design saved before #401 can hold an `NA`, `NaN`, `Inf` or `-Inf`
replicate weight. `readRDS()` does not run the S7 validators, so the design
loads. Each analysis call now refuses that design with the existing class
`surveycore_error_repweights_nonfinite`. `survey::svrepdesign()` also
refuses these values.

The rejected option was to accept it: subset sums keep replicates that the
old code dropped, and the `get_freqs()` standard error changes with no
signal.

## D2. Where the check runs

`.check_unsupported_class()` in `R/analysis-helpers.R`. Every exported
analysis function and `survey_glm()` calls it first. It calls
`.validate_repweights_finite()` from `R/core-classes.R`, so the message and
class are the same as the validator's.

## D3. What is removed

- The `else` branch of `.freq_rep_total()` and its `rep_finite` argument.
- The `rep_finite` field and the `check_rep_finite` argument of
  `.cell_context()`.
- The non-finite column filter in `.degf()` and its comment.
