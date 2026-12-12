# Changelog: fix/missing-main-weight

**Branch:** `fix/missing-main-weight`
**Status:** Complete
**Date:** 2026-12-12
**Issue:** #413

## Summary

Closes #413. A design whose main weight column held `NA` or `NaN` built
without an error. Analysis then failed with an untyped base R error on
Taylor, replicate and two-phase designs, and returned `NA` or `NaN` on
`survey_nonprob`.

By the maintainer's decision, surveycore now matches `survey::svydesign()`.
`as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` gain
`na_weights = c("fail", "warn", "allow")`, the argument and values of
`svydesign()` in `survey` 4.5:

- `"fail"` (default) refuses a missing weight with
  `surveycore_error_na_weights`.
- `"warn"` drops those rows before every other check, with
  `surveycore_warning_na_weights_dropped`.
- `"allow"` drops them with no condition.

A missing value in `probs` is a missing weight, and the message names the
`probs` column. When both `probs` and `weights` are given, a missing
`weights` value is handled first and the consistency check reads the rows
that remain.
A weight column with no non-missing value keeps its old
error, `surveycore_error_weights_all_zero`, in every mode. Column labels
survive the drop.

Every analysis function also refuses a design that still holds a missing
main weight, with the same class and message. Such a design was saved
before this change, or had its data written after construction. The class
validators are unchanged. `surveycore_error_na_weights` already existed for
`survey_glm()` (row 74); this change reuses it.

### Behaviour change

- A frame with an `NA` or `NaN` main weight is now refused by default. Before,
  it built. Pass `na_weights = "warn"` or `"allow"` to drop those rows.
- A design that holds a missing main weight now raises
  `surveycore_error_na_weights` in every analysis function. Before, it raised
  a base R error, or returned `NA` on `survey_nonprob`. One case gave a
  finite result before: on a Taylor design, a grouped `get_variance()` or
  `get_covariance()` whose `NA` weight sat in a row outside every analysed
  cell (golden scenarios `variance/nawt_out` and `covariance/nawt_out`).
  That call is refused now too.
- Results for designs with no missing weight do not change.

## Release note

- `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` refuse an
  `NA` or `NaN` weight by default, as `survey::svydesign()` does. The new
  argument `na_weights` takes the same values as in `svydesign()`: `"fail"`
  (default), `"warn"` or `"allow"`. `"warn"` and `"allow"` drop those rows
  from the design. Before, the design built and analysis failed with an
  unclear error or returned `NA` (#413). The `anes_2024` examples pass
  `na_weights = "warn"`, because 2,416 ANES cases have no pre-election weight.

## Files Modified

- `R/core-validators.R` — new helpers `.validate_weights_not_na()`,
  `.apply_na_weights()` and `.drop_rows_keep_attributes()`.
- `R/core-constructors.R` — `na_weights` on the three constructors; roxygen
  for it on `as_survey()`, inherited by the other two.
- `R/analysis-helpers.R` — `.check_unsupported_class()` runs
  `.validate_weights_not_na()` on every design class.
- `man/as_survey.Rd`, `man/as_survey_replicate.Rd`,
  `man/as_survey_nonprob.Rd` — regenerated.
- `plans/error-messages.md` — rows NW-1 and NW-2, and the #402 sentence on `NA` and `NaN`.
- `R/utils.R` — the comment on `.validate_weights_finite()` points to this change.
- `R/data.R`, `vignettes/creating-survey-objects.Rmd`, `man/anes_2024.Rd` —
  the `anes_2024` designs pass `na_weights = "warn"`: 2,416 cases have no
  pre-election weight and 2,827 no post-election weight.
- `tests/testthat/test-constructors.R` — 16 blocks for `na_weights`; the two
  blocks that pinned an `NA` weight as valid are rewritten; the formals block
  for `as_survey_replicate()` gains `na_weights`.
- `tests/testthat/test-variance-taylor.R` — oracle against
  `survey::svydesign(na_weights = "warn")`: mean, total, SE and bounds.
- `tests/testthat/test-variance-replicate.R` — BRR oracle against
  `survey::svrepdesign()` on the frame with the rows removed by hand.
- `tests/testthat/test-analysis-helpers.R` — all 13 analysis functions
  refuse a design holding a missing main weight; all five design classes,
  `NA` and `NaN`; one snapshot.
- `tests/testthat/test-s7-classes.R`, `tests/testthat/test-labelled-storage.R`,
  `tests/testthat/test-effective-n.R`, `tests/testthat/test-glm.R`,
  `tests/testthat/test-analysis-corr-latent-primitives.R` — blocks
  that built a design with an `NA` weight now use `na_weights` or write the
  value after construction.
- `tests/testthat/helper-cell-golden.R`,
  `tests/testthat/test-analysis-cell-equivalence.R`,
  `tests/testthat/fixtures/analysis-cell-golden.rds` — the `nawt_out` and
  `nawt_in` designs, the two scenarios that used `nawt_out`, and the two
  blocks that pinned a base R error on `nawt_in` are removed. The fixture
  goes from 244 to 242 scenarios.
- `tests/testthat/_snaps/constructors.md`,
  `tests/testthat/_snaps/analysis-helpers.md`, `tests/testthat/_snaps/glm.md`
  — three new snapshots, and the new message in the `survey_glm()` P2-11
  snapshot.

## Changes

- Add `na_weights` to `as_survey()`, `as_survey_replicate()` and
  `as_survey_nonprob()`.
- Refuse a missing main weight at the start of every analysis function.

## Interaction with #402

This branch is rebased on #402 (PR #415), which refuses an `Inf` main
weight. Three places from #402 change here:

- The golden fixture: #402 dropped its two `infwt` scenarios and this change
  drops the two `nawt_out` scenarios, so it goes from 244 to 242.
- The sentence that `NA` and `NaN` stay valid as a missing weight, in the
  #402 section of `plans/error-messages.md` and in the comment on
  `.validate_weights_finite()` in `R/utils.R`, now points to this change.
- `as_survey() accepts a NaN weight as a missing weight` in
  `tests/testthat/test-constructors.R` is removed; the block that refuses a
  `NaN` weight replaces it.

The #402 block `survey_taylor validator accepts NA and NaN weights` stays:
the class validators are unchanged.
