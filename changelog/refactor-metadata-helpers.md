# Changelog: refactor/metadata-helpers

**Branch:** `refactor/metadata-helpers`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Step CH-1 of code-health round 2 (`plans/code-health-round-2.md` on
`chore/code-health-review`). The per-variable metadata setters and
extractors in `R/core-metadata.R` now share helpers in that file in place of
copied blocks. The file goes from 4,123 to 3,839 lines.

**No behaviour changes.** No exported API changed, every `_snaps/` file is
byte-identical, and every condition keeps its class, text and call. A
side-by-side run of the old and the new file on 102 calls (both input modes,
every convention, repeated names, missing variables, bad selections, every
error path) gave identical results, conditions and condition calls.

Findings done:

- C1: `.get_var_meta()` and `.set_var_meta()` read and write one slot
  entry for a survey object or one column attribute for a data frame. The
  slot-to-attribute pairs are in `.metadata_attr_names`. All the copies in
  `R/core-metadata.R` use them; `R/metadata-infer.R` is not changed.
- C2: `.select_var_names()` is the extractor variable selection. It passes
  the exported function's frame to `tidyselect::eval_select()` as
  `error_call`, so a bad selection still names the exported function.
  `.extract_scalar_meta()` is the body of `extract_var_label()`,
  `extract_question_preface()`, `extract_var_note()` and
  `extract_universe()`.
- C3: `.apply_setter_pairs()` is the write loop of `set_var_label()`,
  `set_val_labels()`, `set_question_preface()`, `set_var_note()`,
  `set_universe()` and `set_missing_codes()`. It loops by name, so a name
  repeated in one call keeps its first value, as before.
  `set_var_extra()` keeps its own loop and its last-value rule. Two new
  tests pin the first-value rule.
- C4: `.resolve_flag_vars()` resolves `...` or `variable` for
  `set_sata()`, `set_reverse_coded()`, `extract_higher_is()`,
  `extract_reverse_coded()` and `classify_question_type()`. Each caller
  passes its condition classes as string literals.
- C5: `.format_list_result()` takes the two column names, and
  `extract_missing_codes()` uses it. Its format check calls
  `.check_extractor_format()`, which has the same text and class.
- C14: `.dataset_key_from_expr()` calls `.is_one_string()`.
- Named predicates `.is_old_positional_call()` (`set_var_label()`) and
  `.is_unwrapped_extra()` (`set_var_extra()`).
- `classify_question_type()` numbers its groups with `match()`. An empty
  preface `""` keeps its own group, as the old name-keyed lookup gave it.
  Two new tests pin the numbering and the `""` rule.

Left as they are (each would change output): C3's repeated-name rule, C6,
and C7.

## Files Modified

- `R/core-metadata.R`: the shared helpers and their callers
- `tests/testthat/test-metadata-system.R`: 2 blocks for the first-value
  rule of a repeated name
- `tests/testthat/test-sata-detection.R`: 2 blocks for the group numbering
  of `classify_question_type()`

## Changes

- refactor: share the metadata setter and extractor helpers
- test: pin the repeated-name rule and the group numbering
