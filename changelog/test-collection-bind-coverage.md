# Changelog: test/collection-bind-coverage

**Branch:** `test/collection-bind-coverage`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #501 (follow-up)

## Summary

PR #546 gave every abort in `.dispatch_over_collection()` the `get_*()`
call. `codecov/patch` on #546 read 93.75% against a target of 96.75%: its
one miss was the `call = user_call,` line in the fallback `vctrs_error`
handler around `dplyr::bind_rows()`. No test reached that handler, because
`bind_rows()` on real results raises only the incompatible-type error, which
the first handler takes. This PR adds a test. No code changes.

## Release note

None. Tests only.

## Changes

- `test(utils)`: block C14b in `test-survey-collection-dispatch.R` mocks
  `dplyr::bind_rows()` to raise a `vctrs_error` of another class.
  `get_means()` on a collection then raises
  `surveycore_error_collection_bind_type_mismatch`; the snapshot shows
  ``Error in `get_means()` `` with the mocked error as its parent.

## Files Modified

- `tests/testthat/test-survey-collection-dispatch.R`
- `tests/testthat/_snaps/survey-collection-dispatch.md`
- `changelog/test-collection-bind-coverage.md`
