# Changelog: refactor/ch4-constructors-classes

**Branch:** `refactor/ch4-constructors-classes`
**Status:** Complete
**Date:** 2026-12-17

## Summary

Code-health step CH-4 of `plans/code-health-round-2.md` (branch
`chore/code-health-review`): the constructors, the class validators and
`update_design()`. No output changes. Every error and warning keeps its
class, its text, its call and its order, and every `_snaps/` file is
unchanged.

- C8: the survey_taylor, survey_replicate and survey_twophase validators
  share `.validate_class_weights()` (errors 32 and 33, then row IW-1), and
  the survey_taylor and survey_replicate validators share
  `.validate_class_design_vars()` (errors 31 and 34). Both helpers keep the
  validators' own message text, so `.validate_design_vars()` is not reused.
  The survey_nonprob weight check stays separate: it allows a zero weight.
- C9: `update_design()` raises the calibration warning and writes
  `@variables` once, after the class step.
- C11: `as_survey_nonprob()` checks `reference_sample` with one helper,
  `.check_reference_sample()`, called at the two places where the inline
  copies ran.
- `update_design()` is split by class: `.update_taylor_vars()` (with
  `.rebuild_auto_weights()`) and `.update_replicate_vars()`.
- Functions extracted from the long constructors: `.warn_srs_no_weights()`,
  `.validate_single_psu()`, `.validate_multistage_fpc()` (with
  `.validate_fpc_stage()`) and `.warn_single_stratum()` from `as_survey()`;
  `.resolve_fay_rho()` from `as_survey_replicate()`;
  `.resolve_nonprob_repweights()` (with `.check_nonprob_provenance()`) from
  `as_survey_nonprob()`; and `.resolve_collection_groups()` (with
  `.apply_collection_group()` and `.check_collection_groups_agree()`) from
  `as_survey_collection()`.

Each helper that raises an error takes `call = rlang::caller_env()` and
passes it to every `cli_abort()` and to each Layer 2 validator it calls, so
the error still names the exported function, or `validator(object)` for a
class validator.

## Files Modified

- `R/core-classes.R`: `.validate_class_design_vars()` and
  `.validate_class_weights()`; three validators call them
- `R/core-constructors.R`: the extracted helpers listed above
- `R/update-design.R`: `update_design()` split by class; one calibration
  warning and one `@variables` write

## Changes

- refactor: share the class validator weight and design-variable checks
- refactor: extract one-job helpers from `as_survey()`,
  `as_survey_replicate()`, `as_survey_nonprob()` and
  `as_survey_collection()`
- refactor: split `update_design()` by class

## Release note

None. Internal restructuring with no change in behaviour.

## Verification

- `run-gates.sh --tests` on this tree: `[ FAIL 0 | WARN 0 | SKIP 2 |
  PASS 19333 ]`, air and lintr clean, no `_snaps/` change.
- A script ran 59 cases against `origin/develop` and this branch and
  recorded every condition each one raises: class, message, call, the
  parent's call, and the order. The two records are identical. The cases
  cover every moved error and warning, the three validators through a write
  to `@data` or `@variables`, and the values the passing cases return.

Cyclomatic complexity (`cyclocomp`), before and after:

| function | before | after |
| --- | ---: | ---: |
| `as_survey` | 59 | 24 |
| `as_survey_replicate` | 31 | 26 |
| `as_survey_nonprob` | 39 | 3 |
| `as_survey_collection` | 22 | 3 |
| `update_design` | 31 | 10 |
| `survey_taylor` validator | 9 | 2 |
| `survey_replicate` validator | 30 | 23 |
| `survey_twophase` validator | 18 | 16 |

The largest new helpers are `.resolve_nonprob_repweights()` (26) and
`.validate_fpc_stage()` (17).
