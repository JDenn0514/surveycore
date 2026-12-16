# Changelog: test/degf-taylor-stale-test

**Branch:** `test/degf-taylor-stale-test`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Cleanup after #549. The test ".degf_taylor() stratified cluster with
nest=TRUE uses interaction for unique PSUs" named code that #549 removed,
and it asserted only that both results were 0 or more. The test that #549
added next to it, ".degf_taylor() counts PSUs within strata when PSU ids
repeat", checks the exact count with `nest` on and off, so the old test
goes.

The header comment of `.build_cluster_matrices()` named
`variance-srs.R`, which does not exist. It now names the files that call
the helper.

## Files Modified

- `tests/testthat/test-analysis-helpers.R`: removes the stale
  `.degf_taylor()` test
- `R/utils.R`: corrects the header comment of `.build_cluster_matrices()`

## Changes

- test: remove the `.degf_taylor()` test that #549 made stale
- docs: name the real callers in the `.build_cluster_matrices()` comment

## Release note

None. No user-visible behaviour changes.
