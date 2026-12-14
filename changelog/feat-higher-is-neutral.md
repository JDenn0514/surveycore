# Changelog: feat/higher-is-neutral

**Branch:** `feature/higher-is-neutral`
**Issues:** #387
**Status:** Complete
**Date:** 2026-12-13

## Summary

Closes #387. `set_higher_is()` accepts a third value, `"neutral"`, for an
ordinal item whose higher values are neither better nor worse (age bands,
party ID, frequency of attendance). An absent `higher_is` entry now means
only "not set". The `survey_metadata` class validator now checks every
stored `higher_is` value.

## Release note

- `set_higher_is()` accepts `"neutral"` as well as `"better"` and
  `"worse"`. Use it for an ordinal item whose higher values have no valence.
  `get_diffs(show_favorability = TRUE)` sets `favorable` and `backlash` to
  `FALSE` for a `"neutral"` variable. The `survey_metadata` validator now
  rejects a stored `higher_is` value other than these three strings, with
  `surveycore_error_direction_invalid` (#387).

## Decisions confirmed before code

| # | Question | Decision |
|---|---|---|
| a | Add a class validator for `@higher_is` (the issue names one; none existed) | Yes. Layer 1 check in the `survey_metadata` validator: each entry is a non-`NA` `character(1)` in `"better"`, `"worse"`, `"neutral"`. It reuses `surveycore_error_direction_invalid` (HI-4), as DM-5a and DM-5b share one class across layers. |
| b | What `get_diffs()` does with `"neutral"` | Both favorability columns are `FALSE`, the same as an unset direction. The issue asks for "do not color". |

The validator runs on construction and on every `@higher_is` assignment.
Objects saved before this change load without a check, because `readRDS()`
does not run S7 validators. Only `set_higher_is()` wrote `@higher_is`, and
it allowed only `"better"` and `"worse"`.

The HI-3 message now reads `must be "better", "worse", or "neutral"`. The
old message showed doubled quotes (`"\"better\""`).

**Known limit:** the constructors do not copy a `higher_is` column
attribute from a data frame into `@metadata@higher_is`. This was true
before this change. Issue #425 tracks it.

## Files Modified

| File | Change |
|---|---|
| `R/utils.R` | `.higher_is_values`, read by the validator and the setter |
| `R/core-classes.R` | validator check 1 for `@higher_is`; `higher_is` docs |
| `R/core-metadata.R` | `set_higher_is()` accepts `"neutral"`; new HI-3 message; docs |
| `R/analysis-diffs.R` | `show_favorability` docs and a comment for `"neutral"` |
| `man/` | regenerated |
| `plans/error-messages.md` | HI-3 updated, HI-4 added, coverage row |
| `tests/testthat/test-metadata-system.R` | `"neutral"` round trips in both modes, validator rows; the invalid-direction tests use `"up"` |
| `tests/testthat/_snaps/metadata-system.md` | HI-3 message |
| `tests/testthat/test-analysis-diffs.R` | `"neutral"` with a significant difference |

## Changes

- Accept `"neutral"` in `set_higher_is()` (all three calling conventions)
- Check stored `higher_is` values in the `survey_metadata` validator
- Document `"neutral"` in `set_higher_is()`, `extract_higher_is()`,
  `survey_metadata()` and `get_diffs()`
