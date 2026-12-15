# Changelog: fix/twophase-approx-two-stage-phase1

**Branch:** `fix/twophase-approx-two-stage-phase1`
**Status:** Complete
**Date:** 2026-12-15
**Issues:** #512, #513 (and #526, closed as not planned)

## Summary

On a two-phase design with `method = "approx"` or `"simple"` whose phase 1
has two stages (`ids = c(psu, ssu)`), a phase 1 `fpc` now adds the stage 2
variance term, as `survey:::multistage.phase1()` does:

- #512: a phase 1 `fpc` on both stages stopped with `subscript out of
  bounds`.
- #513: a phase 1 `fpc` on stage 1 only left out the stage 2 term.

With a phase 1 `fpc`, each PSU adds a stage 2 term for its SSUs, times the
stratum's PSU sampling fraction. A stage with no `fpc` column of its own is
sampled with replacement, as `.svy_multistage()` does on the Taylor path.
Without a phase 1 `fpc`, phase 1 stays one stage of ultimate clusters. The
stage matrices come from `.build_cluster_matrices()`, the helper the Taylor
path uses, so the two paths read the `fpc` forms and the `nest` keys the same
way. The `fpc` read as fractions keeps the #484 rule: the population is the
phase 1 unit count over the fraction, at each stage.

Each stage weights its units by their own phase 2 fraction: the stage 1 term
uses the fraction of PSUs with a phase 2 row, and the stage 2 term the
fraction of SSUs. `survey::twophase()` uses the SSU fraction at both stages.
That is recorded as a `survey` defect (#526, below). surveycore matches
`survey` directly only where phase 2 takes whole PSUs within `strata2` equal
to the phase 1 strata, and every PSU has the same number of SSUs. The per-PSU fraction
is still the mean over the PSU's rows (#341), not `survey`'s first row.

## Changes

- `fix(variance)`: `.twophase_phase1_var()` builds the stage matrices and
  calls two new helpers, `.twophase_phase1_stages()` (the recursion over
  stages) and `.twophase_phase1_onestage()` (one stage, by stratum).
- `fix(variance)`: the new `.twophase_usu()` gives each phase 2 row the phase
  2 fraction of its unit at each stage, within its stratum (`strata2` when
  given).
- `fix(variance)`: the lonely-PSU error names the stage it occurs at.
- `docs`: `plans/survey-parity/twophase-sweep.md` and the sweep script's
  rules record the rerun and the `TPUSU2` evidence;
  `scripts/sweep-twophase-table.R` is new.
- `test(variance)`: `tests/testthat/test-variance-twophase.R` checks the
  invariance of #526, direct oracles where phase 2 takes whole PSUs, and
  `survey`'s own stage terms where phase 2 takes some SSUs, under each
  `lonely.psu` option.
- `test(variance)`: `tests/testthat/test-oracle-twophase-shapes.R` gains the
  two-stage approx and simple shapes with whole PSUs in phase 2, and their
  domain and group cells. `tests/testthat/helper-oracle-twophase.R` builds an
  `fpc` on both stages and expects the stage-1-only warning.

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

SEs only, on approx and simple designs with a two-stage phase 1 and a phase 1
`fpc`. Point estimates do not move. Designs with no phase 1 `fpc`, one-stage
phase 1 designs and `method = "full"` do not move.

Mean of `y1`, `make_survey_data(n = 240, n_psu = 24, n_ssu = 4, n_strata = 3,
design = "twophase", seed = 513)`, sorted by PSU and SSU, approx, `survey`
4.5. "survey, PSU fraction" is `survey`'s own stage terms with the PSU
fraction at stage 1.

Phase 2 takes rows (`subset`):

| Phase 1 `fpc` | Before | After | survey | survey, PSU fraction |
|---|---|---|---|---|
| none | 1.219867228 | 1.219867228 | 1.209049585 | 1.219867228 |
| stage 1 only (#513) | 1.214338497 | 1.216724720 | 1.206016728 | 1.216724720 |
| both stages, sizes (#512) | error | 1.215532194 | 1.204813604 | 1.215532194 |
| both stages, fractions (#512) | error | 1.215532194 | 1.204598523 | 1.215319010 |

Phase 2 takes whole PSUs, `strata2 = strata`:

| Phase 1 `fpc` | Before | After | survey |
|---|---|---|---|
| none | 0.4811024134 | 0.4811024134 | 0.4811024134 |
| stage 1 only (#513) | 0.4792976963 | 0.4831951161 | 0.4831951161 |
| both stages, sizes (#512) | error | 0.4812503516 | 0.4812503516 |
| both stages, fractions (#512) | error | 0.4812503516 | 0.4813982444 |

The fraction rows differ by #484: `survey` reads a fraction against the
phase 2 unit count.

Two behaviours follow `survey` and are new here:

- A PSU with one phase 2 SSU is a lonely unit at stage 2 when phase 1 has an
  `fpc`. Under `options(survey.lonely.psu = "fail")`, which `survey` sets
  when it loads, the variance stops, as `survey` does.
- Under `"average"`, such a PSU makes the SE `NaN` on both sides: `survey`
  scales the PSU's stage 2 sum by 1 / 0.

## Where survey differs

- The stage 1 phase 2 fraction (#526, a `survey` defect): `survey` counts it
  in last-stage units. It differs from the PSU fraction wherever phase 2
  keeps some SSUs of a PSU, wherever PSUs have different SSU counts, and
  where phase 2 has no `strata2`: `survey` then counts SSUs within each PSU,
  so a PSU that phase 2 takes whole gets a fraction of 1 (SE 0.130363
  against `survey`'s 0.202890 on the review's example). With no phase 1
  `fpc` its phase 1 term changes with the
  stage declaration alone. On the #526 reproduction,
  `svydesign()` gives 0.2743743 for both `ids = ~psu` and `~psu + ssu`, and
  `twophase()` gives 0.2757077 and 0.2727513. surveycore gives 0.2757077 for
  both. Given the PSU fraction at stage 1, `survey`'s own stage terms give
  surveycore's SE to 10 digits on seven sweep shapes (`sweep-twophase.R
  evidence`). The two declarations still differ, on both sides, when each
  SSU is one row: `survey`'s `samescale` rule then changes the phase 2 term
  (0.2902376 against 0.2757077 on the review's example, as on `develop`).
- Fractions at either stage, where phase 2 leaves out units of that stage
  (#484). surveycore's two forms give one SE.
- A phase 1 of three or more stages with an `fpc`: the stage 2 term uses the
  SSU fraction, where `survey` uses the last-stage fraction (0.246917
  against 0.248385 on the review's example). This follows #526; no test
  covers it.

## Two-phase shape sweep

`plans/survey-parity/scripts/sweep-twophase.R`, rerun with this change and
PR #529 (#527) on `develop`: match 1,058 → 1,098, surveycore defect 338 → 0,
`survey` defect 662 → 960, no reference 288 → 288, unexplained 0. No cell
outside the four first-run surveycore-defect causes changed class or moved
its surveycore SE. Of those 338 cells, 40 match and 298 differ only by a
recorded `survey` defect: 236 `TPUSU2`, 24 `TPFRAC`, 18 `TPFULLNH`, 16
`TPSUBSET` and 4 `TP341`. The 188 first-run `TPUSU2` cells (no phase 1
`fpc`) keep their surveycore SEs. The script's rules for `TPFPC12`,
`TPFPC1ONLY` and `TPFULLREQ` are gone, so a regression shows as
unexplained; `TPUSU2` is now a `survey`-defect rule, with its evidence in
`sweep-twophase.R evidence`.

## Review

One review pass (opus, fresh context) found no numerical defect. On every
two-stage shape it tried, the SE equals `survey`'s own stage terms with the
PSU fraction at stage 1. It checked `nest = TRUE` with repeated PSU and SSU
labels, rows, SSUs and PSUs in phase 2, `strata2` given or not, `fpc` on one
or both stages as sizes or fractions, approx and simple, each
`survey.lonely.psu` option at both stages, `NA` in y, domains, groups, a
single-level group, an empty domain and `probs`. It found two claims that
were too broad (whole PSUs, and the one-stage equality), now narrowed
above, and a three-stage case the decision does not cover. It also found
that a lonely SSU under `"fail"` named the PSU by an internal code; the
error now gives the PSU's label, with a test.

## Decision

#512 and #513: match `survey::twophase()`. A phase 1 `fpc` adds the lower
stages' terms, and the stage 2 term weights SSUs by the SSU phase 2
fraction.

#526: the user chose to keep the PSU fraction at stage 1 ("Keep PSU
fraction") and to record `survey`'s value as a `survey` defect. Keep the
#341 per-PSU mean.
