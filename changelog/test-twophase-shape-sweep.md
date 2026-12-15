# Changelog: test/twophase-shape-sweep

**Branch:** `test/twophase-shape-sweep`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** files #526 and #527; comments on #489 and #513

## Summary

A sweep of two-phase design shapes against `survey::twophase()` and
`survey::twophase2()`: 381 shapes and 2,346 cells. A cell is one shape, one
function and one subset (whole sample, domain or group). Every cell that
differs has a cause:

| Class | Cells | Causes |
|---|---|---|
| match | 1,058 | |
| surveycore defect | 338 | #526 (new), #527 (new), #513, #512 |
| `survey` defect | 662 | `subset()` of an approx design, the full-method stratum count (recorded in PR #332), #341, #484 |
| no reference | 288 | `survey::twophase2()` stops on a two-stage phase 1 |

The shapes that match now have oracle tests. A shape with a known
surveycore defect has no test until the defect is fixed.

One finding changes how to write a two-phase domain test.
`survey`'s `[.twophase` removes out-of-domain rows from phase 2, so
`subset()` and `svyby()` on an approx design give another SE. surveycore
equals `survey`'s whole-design form (the total of `y * 1(domain)`) in all
233 such cells. The new tests use that form.

#489 is explained by #341 and can close. #513 shares its cells with #526.

**No behaviour changes.** Test files, a test helper and planning files only.

## Files added

- `plans/survey-parity/scripts/sweep-twophase.R` — the sweep. It reruns in
  about 3 minutes. With the argument `evidence` it prints the checks behind
  four of the causes.
- `plans/survey-parity/twophase-sweep.md` — the shapes, the causes with
  their evidence, the issues, and the whole-sample mean of every shape.
- `tests/testthat/helper-oracle-twophase.R` — the sweep's frame with
  zero-padded PSU labels, the paired-design builder, and the cell
  assertions (estimate 1e-10, SE 1e-8, CI bounds 1e-6).
- `tests/testthat/test-oracle-twophase.R` — 6 blocks, 68 expectations, no
  `skip_on_cran()`.
- `tests/testthat/test-oracle-twophase-shapes.R` — 21 blocks, 2,490
  expectations, file-level `skip_on_cran()`, about 45 s. It covers phase 1
  and phase 2 shapes, `fpc` and `fpc2` forms, `probs`, `nest`, the
  `simple` method, lonely PSUs under four options, domains and groups,
  and five other analysis functions.

## Break-it check

Scaling `.twophase_phase1_var()`, `.twophase_phase2_var()` or
`.twophase_full_var()` by `1 + 1e-6` turns 22, 22 and 14 of the 27 new
blocks red.
