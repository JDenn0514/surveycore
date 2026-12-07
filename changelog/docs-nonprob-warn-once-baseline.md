# Changelog: docs/nonprob-warn-once-baseline

**Branch:** `docs/nonprob-warn-once-baseline`
**Status:** Complete
**Date:** 2026-12-07
**Issue:** #388

## Summary

Refs #388. This is PR 5 of 5. It measures the test warning baseline after
the once-per-session change and rewrites the baseline paragraph in
`CLAUDE.md`. The baseline falls from 326 to 222 on this machine: the
`survey_nonprob` SRS-approximation warning goes from 104 copies to 0. The
other three sources do not change.

The old paragraph gave 369 (120 + 104 + 84 + 61), measured on 2026-10-29 at
`46c2b4d`. At the arc base `1c726d3` the same command gives 326
(120 + 104 + 80 + 22). The fall in small-cell and "others" warnings predates
this arc. It probably comes from commits since `46c2b4d`, such as #351; that
cause is not measured.

## Files Modified

- `CLAUDE.md` — the "Test warning baseline" paragraph: 222 = 120 + 0 + 80 + 22, measured 2026-12-07 at `34b8382` on Windows 11, R 4.6.1, with `surveytidy` and `srr` installed, and a sentence on `setup-nonprob-srs.R` and `local_nonprob_srs_armed()`.

## Changes

- Measure the warning baseline by source before and after the arc, and
  record the new figure.

## Verification

| Run | Commit | glm | SRS fallback | small-cell | others | total |
|---|---|---|---|---|---|---|
| 1 | `1c726d3` | 120 | 104 | 80 | 22 | 326 |
| 2 | `34b8382` | 120 | 0 | 80 | 22 | 222 |

Both runs: `devtools::test()`, Windows 11, R 4.6.1, no `LANG` or `LC_ALL`,
0 failures. The non-SRS warnings are identical, message for message.
