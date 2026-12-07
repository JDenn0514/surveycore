# Changelog: test/nonprob-warn-once

**Branch:** `test/nonprob-warn-once`
**Status:** Complete
**Date:** 2026-12-07
**Issue:** #388

## Summary

Refs #388. This is PR 3 of 5. It adds `tests/testthat/test-nonprob-warn-once.R`,
which proves the once-per-session rule for
`surveycore_warning_nonprob_srs_fallback`. Every multi-cell analysis function,
and every call that runs other functions inside it, raises one copy. A second
call in the session raises none, also on a different design. A call that
stops before any variance leaves the warning armed. Taylor, replicate,
two-phase and replicate-weighted nonprob designs raise none. Snapshots fix
the three-bullet text and the order against the small-cell and inference
warnings.

One block goes beyond the plan, by decision U4. Under `options(warn = 2)`
the first copy becomes an error, and the next call still raises nothing. That
block is the only test that turns red when the flag is set after the signal
and not before it.

`update(fit, . ~ . - grp)` cannot run: `update()` on a `survey_glm_fit`
writes a new formula over the design argument of the stored call. The block
uses `update(fit, family = stats::gaussian())`, which re-evaluates the stored
call the same way.

## Files Modified

- `tests/testthat/test-nonprob-warn-once.R` — new; 46 blocks.
- `tests/testthat/_snaps/nonprob-warn-once.md` — new; three snapshots.

## Changes

- Add the test file for the once-per-session rule, with the U4 block for
  `options(warn = 2)`.

## Verification

Full suite under covr (`NOT_CRAN=true`): 0 failures, 222 warnings, 16,963
passing, coverage 96.34%. The base gives 222 warnings and 16,712 passing.
Before the switch (`d60aec9`), 23 blocks fail, plus the 3 snapshot blocks.
