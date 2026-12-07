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
- `NEWS.md` — a bullet under `## Bug fixes` for #388.
- `.claude/rules/testing-surveycore.md` — a section, "The SRS-fallback warning is once per session", and a Quick Reference row.

## Changes

- Arm the remaining count-0 blocks and sweep the suite for unarmed blocks.
- Document the once-per-session rule for users, for the error catalogue and for test authors.

## Verification

Full suite under covr (`NOT_CRAN=true`): 0 failures, 222 warnings, 16,963
passing, coverage 96.34%, equal to the base.
