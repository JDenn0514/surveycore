# Changelog: docs/nonprob-warn-once-docs

**Branch:** `docs/nonprob-warn-once-docs`
**Status:** Complete
**Date:** 2026-12-07
**Issue:** #388

## Summary

Refs #388. This is PR 4 of 5. It arms the last nine count-0 blocks that
assert the absence of `surveycore_warning_nonprob_srs_fallback`, and writes
the documentation for the once-per-session rule.

A sweep of every test file with a parser found no other block that asserts
the warning, or its absence, without arming first. The two blocks in
`test-nonprob-warn-once.R` that do not arm are exempt by design.

## Files Modified

- `tests/testthat/test-glm.R` — two blocks arm.
- `tests/testthat/test-nonprob-bootstrap-variance.R` — seven blocks arm; the construction block names the class in `expect_no_warning()`.
- `plans/error-messages.md` — row NB-2 says the warning is raised once per R session, lists the sixteen raising functions and adds the third bullet.
- `.claude/rules/testing-surveycore.md` — a section, "The SRS-fallback warning is once per session", and a Quick Reference row.

## Changes

- Arm the remaining count-0 blocks and sweep the suite for unarmed blocks.
- Document the once-per-session rule in the error catalogue and for test
  authors.

## Release note for #388

`NEWS.md` is written from the changelog at release, so this PR does not
edit it. The text below is the spec's bullet for `## Bug fixes`:

* `surveycore_warning_nonprob_srs_fallback` is now raised once per R
  session. On a `survey_nonprob` design with no replicate weights, one
  analysis call could raise it many times: once per cell in most functions,
  and once per inner call when one function ran another, such as
  `get_pairwise()` running `get_t_test()`. Now the first call that uses the
  SRS approximation raises it, and later calls in the same session raise
  nothing, also on a different design. `print()` on a design still shows
  which variance method it uses. The warning gains one line that says it is
  shown once per session. To silence it, wrap the call in
  `suppressWarnings(classes = "surveycore_warning_nonprob_srs_fallback")`;
  a silenced copy counts as the session's one copy. (#388)

## Verification

Full suite under covr (`NOT_CRAN=true`): 0 failures, 222 warnings, 16,963
passing, coverage 96.34%, equal to the base.
