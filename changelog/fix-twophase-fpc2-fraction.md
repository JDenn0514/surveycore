# Changelog: fix/twophase-fpc2-fraction

**Branch:** `fix/twophase-fpc2-fraction`
**Status:** Complete
**Date:** 2026-12-14
**Issue:** #466

## Summary

On a two-phase design with `method = "approx"` or `"simple"`, an `fpc2` given
as sampling fractions now gives the same SE as the same `fpc2` given as
population sizes, as in `survey`. The phase 2 variance read the column with
`as.integer()`, so every fraction became a population size of 0. The phase 2
population size is now sample size / fraction for a fraction column, as in
`survey::as.fpc()`. The test for the column's form moved into one helper,
`.fpc2_is_fraction()`, which `.compute_phase2_probs()` also uses, so the
weights and the variance cannot read the column differently. A non-integer
population size is no longer truncated, and `fpc2 = Inf` no longer gives an
error with no class.

`method = "full"` is not affected: its phase 2 probabilities are unchanged.

The `fpc2` help in `as_survey_twophase()` now says that it takes population
sizes or sampling fractions.

## Changes

- `fix(variance)`: `.twophase_phase2_var()` reads `fpc2` as population sizes
  or sampling fractions, through the new helper `.fpc2_is_fraction()`.
- `refactor(variance)`: `.compute_phase2_probs()` uses `.fpc2_is_fraction()`.
- `docs(constructors)`: the `fpc2` parameter documents both forms.
- `test(variance)`: five blocks in `tests/testthat/test-variance-twophase.R`.

## Files Modified

- `R/variance-twophase.R`
- `R/core-constructors.R`
- `man/as_survey_twophase.Rd`
- `tests/testthat/test-variance-twophase.R`
- `changelog/fix-twophase-fpc2-fraction.md`

## Published numbers that move

SEs only, and only for an approx or simple design with `fpc2` given as
fractions. Point estimates do not move. Issue #466 fixture
(`parity_frame()`, `strata2 = g1`), survey 4.5, R 4.6.1:

| `fpc2` | Mean SE before → after | Total SE before → after | survey mean / total |
|---|---|---|---|
| `n2` (population sizes) | 0.7997194 → 0.7997194 | 21403.0 → 21403.0 | 0.7906195 / 21196.74 |
| `n2f` (fractions) | 0.7819359 → 0.7997194 (+2.3%) | 21377.6 → 21403.0 (+0.1%) | 0.7906195 / 21196.74 |

The two forms now agree. Both still differ from `survey` on this fixture,
because `g1` cuts across the phase 1 PSUs: that is the issue #341 difference,
kept by design. With `strata2 = strata`, the test fixture, the fraction form
moved from 1.9% low (mean SE) and 0.2% low (total SE) to agreement with
`survey` to 1e-15.

## Tests

`tests/testthat/test-variance-twophase.R` gains five blocks. Three are oracle
blocks against `survey::twophase()`: `fpc2` as population sizes and as
fractions under `"approx"`, and as fractions under `"simple"`. Each compares
`get_means()` and `get_totals()` on the whole sample and on a domain
(estimate 1e-10, SE 1e-8, CI 1e-6). The fourth pins that the two forms give
the same SE. The fifth pins the fraction column as the phase 2 probability,
also on a row whose `strata2` is `NA`. The two fraction oracle blocks and the agreement block fail on
the old source.

## Decision

Match `survey::twophase()`: an `fpc2` given as sampling fractions and the
same `fpc2` given as population sizes give the same SE. Read the column as
`survey::as.fpc()` does: a column whose phase 2 values are all at most 1 is
sampling fractions, and its population size is the stratum's phase 2 sample
size divided by the fraction. Any other column is population sizes. Keep the
issue #341 rule for the phase 1 PSU fraction.

## Review

One fresh review pass (opus) checked ids2, domains, `"simple"`, `probs2`,
a census stratum, `survey_glm()`, `get_freqs()`, a zero fraction,
`fpc2 = Inf`, a non-integer population size and `method = "full"`. All agree
with `survey`. It found one defect the first commit caused: on a phase 2 row
whose `strata2` is `NA`, the probability was computed as `0 / (0 / f)`,
which is `NaN`, and `get_means()` stopped with an error that has no class.
The probability is the fraction again, as before the change, and a test pins
it. `survey` refuses an `NA` stratum.

It also found older defects that this change does not cause:

- `fpc2` that mixes fractions and population sizes is accepted with no
  message; `survey` refuses it.
- `NA` in `fpc2` on a phase 2 row gives an error with no class; `survey`
  refuses it with its own message.
- `as_survey_twophase()` accepts `NA` in `strata2`; `survey` refuses it.
