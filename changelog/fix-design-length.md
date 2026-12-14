# Changelog: fix/design-length

**Branch:** `fix/design-length`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #235

## Summary

Closes #235. `length()` on a survey design returned `1`, the length of any
S7 object, while `names()` returned every column of the stored frame. On a
design with 8 columns, `length(design)` was 1 and `length(names(design))`
was 8. A plain `data.frame`, a `survey_collection` and a `survey.design2`
from the survey package all report the same number for the two calls.

`length()` now returns the column count of the stored frame, so it agrees
with `names()` and `ncol()`. One `S7::method(length, survey_base)` in
`R/methods-compat.R` does it, beside the `names()` and `dim()` methods. The
decision was locked in the issue: the column count matches `data.frame`,
`names()` and the survey package, where the row count and an error do not.

**This is a user-visible behaviour change.** Code that relied on
`length(design)` being `1` now gets the column count. `seq_along()` and
`lengths()` dispatch to the same method, so `seq_along(design)` now walks the
columns and `lengths(list_of_designs)` returns their column counts.

The count is the same as `ncol()` and has the same meaning: the width of the
stored frame, including the weight, cluster, stratum and `fpc` columns, the
domain flag when present, and every replicate-weight column. It ignores
`@variables$visible_vars`.

`survey_collection` keeps its own `length()` method in `R/methods-print.R`,
which returns the member count. It is not a child of `survey_base`, so the
new method does not reach it.

### Release note

- `length()` on a survey design now returns the number of columns in the
  stored data, as it does on a data frame, so it agrees with `names()` and
  `ncol()`. It returned `1` before. `seq_along()` and `lengths()` follow
  (#235).

## Files Modified

- `R/methods-compat.R` — new `length()` method for `survey_base`, with a
  comment block in the style of the `dim()` method
- `tests/testthat/test-methods-compat.R` — row R7 now asserts the column
  count in place of `1L`; one new block covers all four design classes; four
  edge blocks (column selection, an added column, the SRS weight column,
  `visible_vars`) gain a `length()` assertion
- `changelog/fix-design-length.md` — this file

## Changes

- Register `S7::method(length, survey_base)`, returning `ncol(x@data)`
- Test that `length()` equals `ncol()`, `length(names())` and `length()` of
  the stored frame on `survey_taylor`, `survey_replicate`, `survey_twophase`
  and `survey_nonprob`, and that it follows a column selection and an added
  column

## Verification

- No code in `R/` calls `length()` on a design. A temporary logging copy of
  the method recorded every call during one full test run
  (`NOT_CRAN=true`, `testthat::test_local()`): all 26 calls came from the
  new test rows, none from package code or from surveytidy. A search of
  `R/` for `length`, `seq_along` and `lengths` passed as a function value
  found none either
- The new rows failed before the method existed, with `actual: 1`
