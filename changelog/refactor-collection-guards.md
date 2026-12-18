# Changelog: refactor/collection-guards

**Branch:** `refactor/collection-guards`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Step CH-6 of `plans/code-health-round-2.md` (branch
`chore/code-health-review`): collections and calibration. A code-health
change with no change in output and no change in exported API.

- B11 (the 4-copy part): `add_survey()`, `remove_survey()`,
  `set_collection_id()` and `set_collection_if_missing_var()` each carried
  the same 10-line `surveycore_error_not_survey_collection` guard. They now
  call `.check_collection_arg(x, arg)`. The helper passes
  `call = rlang::caller_env()`, so each error still names its exported
  function. The 2-copy part in `R/glm.R` and `R/glm-anova-dispatch.R` is
  left for a later step.
- B12: the ungrouped branch of `add_survey()` repeated the abort in
  `.propagate_or_match()` word for word. The two branches are now one loop
  over `.propagate_or_match()`. The helper gains a `call` argument, so the
  error for an ungrouped collection still names `add_survey()` and the error
  for a grouped collection still names `.propagate_or_match()`.
- B13: `.dispatch_over_collection()` had two identical `bind_rows()`
  handlers. `vctrs_error_incompatible_type` inherits from `vctrs_error`, so
  the `vctrs_error` handler alone catches both.
- The `.id` collision block in `.dispatch_over_collection()` is now
  `.abort_collection_id_collision()`.
- `.warn_on_meta_divergence()` asks "do all values equal the first" with
  `.values_diverge()` in place of a hand loop with `break`.
- `.validate_calibration_arg()` uses `.caldata_keys` in place of a second
  copy of the four key names.

## Files Modified

- `R/survey-collection.R`: new `.check_collection_arg()`,
  `.abort_collection_id_collision()` and `.values_diverge()`;
  `.propagate_or_match()` gains `call`; `add_survey()`, `remove_survey()`,
  `set_collection_id()`, `set_collection_if_missing_var()`,
  `.dispatch_over_collection()` and `.warn_on_meta_divergence()` use them
- `R/calibration.R`: `.validate_calibration_arg()` uses `.caldata_keys`
- `tests/testthat/test-survey-collection.R`: for each of the four mutators,
  the not-a-collection error names the exported function and the argument

## Changes

- refactor: share the not-a-collection guard across the four mutators
- refactor: one `add_survey()` loop over `.propagate_or_match()`
- refactor: one `bind_rows()` error handler in the dispatcher
- refactor: `.abort_collection_id_collision()` and `.values_diverge()`
- test: the guard error's call and argument name for each mutator

## Release note

None. Internal change only: every result, error, warning and message is the
same.

## Verification

Each error path touched was recorded before and after the change (class,
message, `conditionCall()`, and the printed condition). All are identical,
apart from one detail: `conditionCall()` of the grouped-collection
`add_survey()` error now shows the extra `call = conflict_call` argument.
Its printed header is unchanged (`Error in .propagate_or_match()`).

Cyclomatic complexity (`cyclocomp::cyclocomp()`), before and after:

| Function | Before | After |
| --- | ---: | ---: |
| `add_survey` | 12 | 7 |
| `remove_survey` | 4 | 3 |
| `set_collection_id` | 2 | 1 |
| `set_collection_if_missing_var` | 2 | 1 |
| `.propagate_or_match` | 5 | 5 |
| `.dispatch_over_collection` | 14 | 13 |
| `.warn_on_meta_divergence` | 24 | 13 |
| `.validate_calibration_arg` | 24 | 24 |
| `.check_collection_arg` (new) | | 3 |
| `.abort_collection_id_collision` (new) | | 2 |
| `.values_diverge` (new) | | 1 |
