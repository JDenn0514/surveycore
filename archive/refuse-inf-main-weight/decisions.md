# Decisions: refuse an Inf main weight (#402)

Workflow: direct work plus one review pass (user choice, 2026-12-12).

## D1. NaN stays a missing weight (user, 2026-12-12)

`is.na(NaN)` is `TRUE`, so a `NaN` main weight behaves like `NA`, as it did
before. Only `Inf` is newly refused. `NA` main weights stay valid.

## D2. A new class (user, 2026-12-12)

`surveycore_error_weights_nonfinite` (row IW-1). `-Inf` keeps
`surveycore_error_weights_nonpositive` (constructors, `survey_taylor`,
`survey_replicate`) or `surveycore_error_weights_negative`
(`survey_nonprob`), because those checks run first.

## D3. Where the check runs

One helper, `.validate_weights_finite()` in `R/utils.R`. `.validate_weights()`
calls it after the non-positive check; the three class validators call it
after their sign checks.

## D4. Test impact

The `infwt` golden design and its two scenarios (`means/infwt`,
`totals/infwt`) are removed. Every other stored golden result stays
byte-identical. The four "still errors when a base weight is Inf" blocks in
`test-analysis-cell-equivalence.R` are removed: their condition can no longer
be built.

## Not in scope

An analysis-time check, like #403 did for replicate weights, for a design
saved before this change. `readRDS()` does not run the validators.
