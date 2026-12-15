# Changelog: fix/twophase-phase1-fpc-fraction

**Branch:** `fix/twophase-phase1-fpc-fraction`
**Status:** Complete
**Date:** 2026-12-15
**Issue:** #484

## Summary

On a two-phase design with `method = "approx"` or `"simple"`, a phase 1 `fpc`
given as sampling fractions now gives the same SE as the same `fpc` given as
population sizes, and both match `survey`'s population-size form. `survey`'s
own fraction form matches too where every phase 1 PSU has a phase 2 row; see
"Where survey differs" below. The phase 1 variance read the column as
population sizes only, so a fraction became a population smaller than the
sample. The FPC factor `(N - n) / N` went negative, the phase 1 variance went
negative, and the SE showed as 0. The phase 1 population size is now the
stratum's phase 1 PSU count divided by the fraction, as in
`survey::as.fpc()`. The test for a column's form is one helper,
`.fpc_is_fraction()` (renamed from `.fpc2_is_fraction()`), for both phases.

A two-phase variance below zero now gives an `NA` standard error with the
warning `surveycore_warning_twophase_negative_variance`, for every method.
The analysis functions take `sqrt(max(0, v))`, so a negative variance showed
as an SE of 0. `survey` reports `NaN` for the same design. A variance that is
negative only by rounding is kept.

`method = "full"` reads the phase 1 `fpc` only to know that one is present,
so its SE does not move.

## Changes

- `fix(variance)`: `.twophase_phase1_var()` reads the phase 1 `fpc` as
  population sizes or sampling fractions.
- `fix(variance)`: `.twophasevar()` returns `NA` with a typed warning for a
  negative variance, through the new helper `.twophase_negative_to_na()`.
- `refactor(variance)`: `.fpc2_is_fraction()` is renamed
  `.fpc_is_fraction()`, because both phases use it.
- `docs`: row TP-5 in `plans/error-messages.md`.
- `test(variance)`: seven blocks in `tests/testthat/test-variance-twophase.R`.

## Files Modified

- `R/variance-twophase.R`
- `plans/error-messages.md`
- `tests/testthat/test-variance-twophase.R`
- `changelog/fix-twophase-phase1-fpc-fraction.md`

## Published numbers that move

SEs only. Point estimates do not move.

1. An approx or simple design whose phase 1 `fpc` is given as fractions. The
   issue's fixture was not attached, so it was rebuilt:
   `make_survey_data(n = 400, n_psu = 40, n_strata = 8, design = "twophase",
   seed = 7)`, phase 1 `fpc` as population sizes (`fpc`) and as fractions
   (PSU count / `fpc`), `strata2 = strata`, survey 4.5:

   | Phase 1 `fpc` | Mean SE before → after | Total SE before → after | survey mean / total |
   |---|---|---|---|
   | population sizes | 0.8843414 → 0.8843414 | 14382.54 → 14382.54 | 0.8843414 / 14382.54 |
   | fractions | 0 → 0.8843414 | 0 → 14382.54 | 0.8843414 / 14382.54 |

   The issue measured 0 against 0.859 on another fixture.

2. Any two-phase design whose variance is negative: the SE moves from 0 to
   `NA`, with a warning. On the same fixture with `method = "full"` and
   `probs2 = 0.4` in every stratum, the variance of the total is -5214526 on
   both sides; `survey` reports `NaN`.

## Where survey differs

`survey` 4.5's fraction form disagrees with its own population-size form when
phase 2 leaves out some phase 1 PSUs in a stratum: an unclustered phase 1, or
`ids2` cluster subsampling. `survey:::twophasevar()` reads the population size
from the phase 1 design rebuilt on the phase 2 rows, so `as.fpc()` divides the
phase 2 count by the fraction, while the phase 1 term keeps the phase 1 PSU
count. surveycore divides the phase 1 PSU count by the fraction, so its two
forms agree, and it matches `survey`'s population-size form. Mean of `y1`,
approx, on the fixture above:

| Phase 1 design | surveycore, both forms | survey, sizes | survey, fractions |
|---|---|---|---|
| unclustered, fraction 0.6 | 0.68108624 | 0.68108624 | 0.50234299 (phase 1 variance -0.11) |
| `ids2 = psu`, 3 of 5 PSUs kept | 0.66284715 | 0.66284715 | 0.60193196 |

The negative phase 1 variance on the `survey` side is the issue #484 symptom.
surveycore keeps its reading by design.

## Tests

`tests/testthat/test-variance-twophase.R` gains seven blocks. The seventh
compares both forms on an unclustered phase 1 with `survey`'s
population-size form. Three are oracle
blocks against `survey::twophase()`: the phase 1 `fpc` as population sizes and
as fractions under `"approx"`, and as fractions under `"simple"`. Each
compares `get_means()` and `get_totals()` on the whole sample and on a domain
(estimate 1e-10, SE 1e-8, CI 1e-6). The phase 1 population is two or three
times the stratum's PSU count, so the fpc moves the SE. The fourth pins that
the two forms give the same, non-zero SE. The fifth pins the `NA` SE and the
warning on the negative-variance fixture above. The sixth pins that a
variance negative only by rounding is kept with no warning.

The two fraction oracle blocks and the agreement block fail on the old
source: the SE is 0.

## Decision

Match `survey::twophase()`: a phase 1 `fpc` given as sampling fractions and
the same `fpc` given as population sizes give the same SE. Read the column as
`survey::as.fpc()` does, through the helper that already reads `fpc2`.

For a negative variance, report `NA` and warn, as the issue's "done means"
asks. `survey` reports `NaN` with a base R warning from `sqrt()`. The guard
sits in `.twophasevar()`, so it covers every analysis function and
`survey_glm()` without an edit to the analysis files. The tolerance is the
rounding error of a quadratic form in the influence with matrix entries of at
most 1, so a variance that is zero up to rounding is not turned into `NA`.

## Review

One fresh review pass (opus) checked approx, simple and full, census strata,
weights derived from the `fpc`, lonely PSU options, a domain, `get_freqs()`,
`survey_glm()`, `NA` responses outside phase 2, and whether the negative
variance guard can fire on a true variance of zero or more. It cannot under
approx and simple, and its tolerance stays above the rounding error under
full. The review found the `survey` difference above; the seventh test block
pins it. It also found two older defects that this change does not cause:

- A phase 1 `fpc` on two stages (`as_survey(ids = c(psu, ssu), fpc = c(N1,
  N2))`) makes the approx variance stop with `subscript out of bounds`:
  `ph1_data[[ph1_vars$fpc]]` indexes with two names. `survey` gives 0.7999912.
- A two-stage phase 1 with an `fpc` on stage 1 only gives 0.7320710 against
  `survey`'s 0.81984161: the approx phase 1 term uses stage 1 only, and
  `survey` recurses through the stages.
