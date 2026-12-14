# Changelog: fix/twophase-lonely-psu

**Branch:** `fix/twophase-lonely-psu`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #465

## Summary

On a two-phase design with `method = "approx"` or `"simple"`, the variance
now follows `options(survey.lonely.psu)` as `survey::twophase()` does. Two
defects are fixed.

1. Phase 1: `.twophase_phase1_var()` skipped a phase 1 stratum that holds one
   phase 2 PSU, so the stratum added zero under every option. It now applies
   `survey:::onestrat.phase1()`'s rule, in `.twophase_lonely_phase1()`.
2. Phase 2: `.twophase_phase2_var()` passed the `strata2` labels to
   `.svy_recvar()` as a character matrix. Under `"adjust"`, `.svy_onestage()`
   counts PSUs by `as.numeric(strata)`, which gave `NA` with the warning "NAs
   introduced by coercion", and a lonely phase 2 stratum then gave an `Inf`
   SE. Phase 2 now passes integer codes, as the Taylor path does. Under
   `"fail"`, the phase 2 error now names the stratum by its code, as the
   Taylor error does.

`method = "full"` is not affected: its variance has no lonely-PSU rule.

## Changes

- `fix(variance)`: a phase 1 stratum with one phase 2 PSU follows
  `options(survey.lonely.psu)` as `survey:::onestrat.phase1()` does, through
  the new helper `.twophase_lonely_phase1()`.
- `fix(variance)`: the phase 2 term passes integer `strata2` codes to
  `.svy_recvar()`, so `"adjust"` no longer gives an `Inf` SE.
- `test(variance)`: ten blocks in `tests/testthat/test-variance-twophase.R`.

## Files Modified

- `R/variance-twophase.R`
- `tests/testthat/test-variance-twophase.R`
- `changelog/fix-twophase-lonely-psu.md`

## Published numbers that move

An SE moves only when a design has a phase 1 stratum with one phase 2 PSU, or
a phase 2 stratum with one phase 2 unit under `"adjust"`. Point estimates do
not move. Measured on the issue #465 fixture (`parity_lonely_frame()`, one
phase 1 stratum with one PSU), survey 4.5, R 4.6.1:

| Design | Option | Mean SE before → after | Total SE before → after |
|---|---|---|---|
| no `strata2` | `"remove"` | 0.8031 → 0.8031 | 19431 → 19431 |
| no `strata2` | `"adjust"` | 0.8031 → 0.8811 (+9.7%) | 19431 → 24440 (+25.8%) |
| no `strata2` | `"average"` | 0.8031 → 0.8941 (+11.3%) | 19431 → 21719 (+11.8%) |
| `strata2 = g1`, `fpc2 = n2` | `"remove"` | 0.7296 → 0.7351 (+0.8%) | 20023 → 20338 (+1.6%) |
| `strata2 = g1`, `fpc2 = n2` | `"adjust"` | 0.7296 → 0.8009 (+9.8%) | 20023 → 23917 (+19.4%) |
| `strata2 = g1`, `fpc2 = n2` | `"average"` | 0.7296 → 0.8113 (+11.2%) | 20023 → 22381 (+11.8%) |

`"certainty"` gives the `"remove"` result. With no `strata2`, every row now
agrees with `survey` to 1e-15. With `strata2 = g1`, `g1` cuts across the
phase 1 PSUs, so the #341 difference stays (0.5% to 1.1% on the mean SE).
Under `"fail"`, a design with a lonely stratum now raises
`surveycore_error_lonely_psu`; before, it returned an SE.

## Tests

`tests/testthat/test-variance-twophase.R` gains ten blocks. Five are oracle
blocks against `survey::twophase()` on a fixture where `strata2` is constant
within each PSU and the lonely PSU's phase 2 fraction is 6/10: one each for
`"remove"`, `"certainty"`, `"adjust"` and `"average"`, and one for
`method = "simple"`. Each compares `get_means()` and `get_totals()` on the
whole sample and on a domain (estimate 1e-10, SE 1e-8, CI 1e-6). Two blocks
pin the `"fail"` and unknown-option errors. One oracle block pins a fully
sampled lonely stratum (`f = 0`) under `"fail"`, and one pins a lonely phase 2
stratum under `"adjust"`. All of them except the `f = 0` block fail on the
old source.

## Decision

Match `survey::twophase(method = "approx")` for a phase 1 stratum that holds
one phase 2 PSU, for every value of `options(survey.lonely.psu)`. Keep the
issue #341 rule: each PSU's phase 2 fraction is the mean over its own rows.

`survey:::onestrat.phase1()` (survey 4.5) treats such a stratum as follows.
`x` is the PSU's influence total, `pi2` its phase 2 fraction, `N1` the
stratum's phase 1 PSU count and `f` the phase 1 FPC factor.

| Option | Stratum term |
|---|---|
| `"remove"`, `"certainty"` | `f * (x * pi2 - x / N1)^2 / pi2` |
| `"adjust"` | `f * (x * pi2)^2 / pi2` |
| `"average"` | none; the other strata's sum is scaled by `nstrat / nokstrat` |
| `"fail"` | error |
| any option, `f < 1e-7` | `0` |

The `"remove"` term is not always zero. It is zero when `pi2 = 1 / N1`, which
holds with no `strata2` or with `strata2` equal to the phase 1 strata. It is
not zero when the PSU's `strata2` stratum is not its phase 1 stratum. Before
this change surveycore added zero for every option. So matching `survey`
moves the `"remove"` and `"certainty"` results in that one case too, and this
change takes that move. It does not undo #341: the PSU fraction stays the
mean over the PSU's rows.

`"fail"` and an unknown option raise the same classes as the Taylor path:
`surveycore_error_lonely_psu` and `surveycore_error_lonely_psu_unknown_option`.

## Review

One fresh review pass (opus) reported one defect. It was checked again and
kept as designed. A lonely stratum with no analysis rows (every `y` is `NA`,
or the domain excludes it) still counts under `"average"` and still stops
under `"fail"`. survey's `svytotal(na.rm = TRUE)` and `subset()` drop the
rows from its design, so the stratum leaves its count. surveycore takes a row
outside the analysis as zero influence, which is survey's zero-filled form,
the form this test file already uses for domains. Against that form the
branch agrees: total SE 16232.85 on both sides under `"average"`, and both
stop under `"fail"`. A tenth test block pins this.

The review also found two older defects that this change does not cause
(the same output on `develop`): a phase 1 `fpc` given as a proportion gives a
negative phase 1 variance on the approx path, and `NA` values that empty one
of a stratum's phase 2 PSUs give a different SE from survey's `na.rm = TRUE`.
