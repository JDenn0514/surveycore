# Changelog: fix/twophase-approx-two-stage-phase1

**Branch:** `fix/twophase-approx-two-stage-phase1`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #512, #513, #526

## Summary

On a two-phase design with `method = "approx"` or `"simple"` whose phase 1
has two stages (`ids = c(psu, ssu)`), the phase 1 variance term now matches
`survey::twophase()`. Three faults shared that term:

- #512: a phase 1 `fpc` on both stages stopped with `subscript out of
  bounds`.
- #513: a phase 1 `fpc` on stage 1 only left out the stage 2 term.
- #526: each PSU's phase 2 fraction counted phase 2 PSUs. `survey` counts the
  last-stage units, the SSUs here.

The phase 1 term now follows `survey:::multistage.phase1()`. With a phase 1
`fpc`, each PSU adds a stage 2 term for its SSUs, times the stratum's PSU
sampling fraction. A stage with no `fpc` column of its own is sampled with
replacement, as `.svy_multistage()` does on the Taylor path. Without a phase 1
`fpc`, phase 1 stays one stage of ultimate clusters. The stage matrices come
from `.build_cluster_matrices()`, the helper the Taylor path uses, so the two
paths read the `fpc` forms and the `nest` keys the same way. The `fpc` read as
fractions keeps the #484 rule: the population is the phase 1 unit count over
the fraction, at each stage.

The per-PSU fraction is still the mean over the PSU's rows (#341), not
`survey`'s first row.

## Changes

- `fix(variance)`: `.twophase_phase1_var()` builds the stage matrices and
  calls two new helpers, `.twophase_phase1_stages()` (the recursion over
  stages) and `.twophase_phase1_onestage()` (one stage, by stratum).
- `fix(variance)`: the new `.twophase_usu()` gives each phase 2 row the phase
  2 fraction of the last-stage units of its stratum (`strata2` when given).
- `fix(variance)`: the lonely-PSU error names the stage it occurs at.
- `docs`: `plans/survey-parity/twophase-sweep.md` and the sweep script's
  rules record the rerun; `scripts/sweep-twophase-table.R` is new.
- `test(variance)`: five blocks in `tests/testthat/test-variance-twophase.R`.
- `test(variance)`: `tests/testthat/test-oracle-twophase-shapes.R` gains the
  two-stage approx and simple shapes, stage 2 lonely units under each
  `lonely.psu` option, and two-stage domain and group cells.
  `tests/testthat/helper-oracle-twophase.R` builds an `fpc` on both stages and
  expects the stage-1-only warning.

## Files Modified

- `R/variance-twophase.R`
- `tests/testthat/test-variance-twophase.R`
- `tests/testthat/test-oracle-twophase-shapes.R`
- `tests/testthat/helper-oracle-twophase.R`
- `plans/survey-parity/twophase-sweep.md`
- `plans/survey-parity/scripts/sweep-twophase.R`
- `plans/survey-parity/scripts/sweep-twophase-table.R`
- `changelog/fix-twophase-approx-two-stage-phase1.md`

## Published numbers that move

SEs only, on approx and simple designs with a two-stage phase 1. Point
estimates do not move. One-stage phase 1 designs and `method = "full"` do not
move.

Mean of `y1`, `make_survey_data(n = 240, n_psu = 24, n_ssu = 4, n_strata = 3,
design = "twophase", seed = 513)`, sorted by PSU and SSU, approx, `survey`
4.5:

| Phase 1 `fpc` | Before | After | survey |
|---|---|---|---|
| none (#526) | 1.219867228 | 1.209049585 | 1.209049585 |
| stage 1 only (#513) | 1.214338497 | 1.206016728 | 1.206016728 |
| both stages, sizes (#512) | error | 1.204813604 | 1.204813604 |
| both stages, fractions (#512) | error | 1.204813604 | 1.204598523 |

The issue #526 reproduction gives 0.27275135 on both sides (0.27570768
before). The two-phase shape sweep moves 0.5% to 17% on the 188 cells of
`TPUSU2`.

Two behaviours follow `survey` and are new here:

- A PSU with one phase 2 SSU is a lonely unit at stage 2 when phase 1 has an
  `fpc`. Under `options(survey.lonely.psu = "fail")`, which `survey` sets
  when it loads, the variance stops, as `survey` does.
- Under `"average"`, such a PSU makes the SE `NaN` on both sides: `survey`
  scales the PSU's stage 2 sum by 1 / 0.

## Where survey differs

- Fractions at either stage, where phase 2 leaves out units of that stage:
  `survey` reads the fraction against the phase 2 unit count (#484).
  surveycore's two forms give one SE, which is `survey`'s population-size SE.
- `strata2` that cuts across SSUs: `survey` takes each PSU's fraction from its
  first row (#341); surveycore takes the mean. Given the per-PSU mean of its
  own `usu`, `survey` returns surveycore's SE (0.526263465 on the sweep's
  `clus2/none/.../rX` shape).
- A phase 1 of three or more stages: the last-stage fraction varies inside a
  PSU at every SSU, so the same #341 rule applies to every shape. On the
  fixture above with `ids = c(psu, ssu, row)`, the SE of the total is
  19970.70 against `survey`'s 23001.29 (-13%), with no `fpc`. Switching
  surveycore to the first-row rule gives `survey`'s value for all four `fpc`
  forms, so the whole gap is that rule. The old code differed here too.

## Two-phase shape sweep

`plans/survey-parity/scripts/sweep-twophase.R`, rerun with this change and
PR #529 (#527) on `develop`: match 1,058 → 1,098, surveycore defect 338 → 0,
`survey` defect 662 → 960, no reference 288 → 288, unexplained 0. No cell
outside the four fixed causes changed class. Of the 338 fixed cells, 40
match and 298 differ only by a recorded `survey` defect: 154 `TP341`, 90
`TPSUBSET`, 36 `TPFRAC` and 18 `TPFULLNH`. The script's rules for the four
fixed causes are gone, so a regression shows as unexplained.
`plans/survey-parity/twophase-sweep.md` has the new counts and shape table;
`scripts/sweep-twophase-table.R` writes the table.

## Review

One review pass (opus, fresh context) found no numerical defect. It
checked the three `fpc` forms, SSU labels that repeat across PSUs, an
unstratified phase 1, stage 2 lonely units under every option, a stage 1
`fpc` of `Inf`, domains, groups, a single-level group, an empty domain,
`NA` in y, `get_freqs()` and `get_ratios()`. It found one defect in the
tests: the shape helper let `survey`'s "stages without fpc were treated as
with replacement" warning through unasserted, 60 times. The helper now
asserts it. It also measured the three-stage difference above.

## Decision

Match `survey::twophase()`: the phase 2 fraction counts last-stage units, and
a phase 1 `fpc` adds the lower stages' terms. Keep the #341 per-PSU mean.
