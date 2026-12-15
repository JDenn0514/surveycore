# Changelog: test/constructor-refusal-sweep

**Branch:** `test/constructor-refusal-sweep`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** filed #516-#524; known before the sweep: #486, #514, #515

## Summary

A sweep of the inputs that `survey` refuses when it builds a design, run
against `as_survey()`, `as_survey_replicate()`, `as_survey_twophase()` and
`as_survey_nonprob()`. The phase 1 parity inventory (PR #468) compared
numbers on valid designs only, so these input checks were never compared.

115 inputs. On the 104 with a `survey` counterpart, both packages refuse with
a typed surveycore class on 34. surveycore builds the design or refuses
without a class on 27, the gaps: 22 are new and filed as #516 to #524, and 5
were already open (#486, #514, #515). surveycore is stricter than `survey` on
27. The 11 `as_survey_nonprob()` inputs match `as_survey()` on every row.

**No behaviour changes.** Test files and planning documents only. No gap is
fixed here.

## Files Modified

- `plans/survey-parity/scripts/sweep-refusals.R` — new. Builds each input in
  both packages and records the outcome on each side, what `get_means()` does
  on a design surveycore builds, and what `from_svydesign()` does on a design
  `survey` builds. The two-phase inputs run under `method = "full"` and
  `"approx"`.
- `plans/survey-parity/constructor-refusals.md` — new. The result table, the
  issues filed, and the rows that are not gaps.
- `tests/testthat/test-constructors.R` — eight blocks at the end, one for
  each agreeing input that had no test: a factor weight column in
  `as_survey()` and `as_survey_nonprob()`, an all-zero weight column in
  `as_survey_nonprob()`, a character replicate weight column, and four
  stage-1 `fpc` inputs (below the PSU count, sizes mixed with fractions,
  zero, negative). Each asserts the class and snapshots the message.
- `tests/testthat/_snaps/constructors.md` — the eight new snapshots.

## Findings outside the gap rule

Not filed, because `survey` accepts the input too:

- A replicate `scale` of `NA`, `Inf`, a character or length 2 is accepted by
  both packages. surveycore then returns an `NA` or infinite SE, or
  `get_means()` stops with an untyped error.
- `from_svydesign()` on a `svrepdesign()` object with an `NA` main weight
  stops with an untyped error ("replacement has 119 rows, data has 120").
- `from_svydesign()` keeps a Fay `rho` and an `rscales` that
  `as_survey_replicate()` refuses.
