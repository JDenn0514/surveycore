# Changelog: refactor/pair-variance-psu-totals

**Branch:** `refactor/pair-variance-psu-totals`
**Status:** Complete
**Date:** 2026-12-17

## Summary

`get_corr()` with `method = "pearson"` computes its pair variance faster.
The Taylor route sums the influence values to PSU totals before the
variance step. The replicate route takes every replicate from one matrix
product. Results are unchanged: on 63 `get_corr()` calls across design
types, `lonely.psu` rules, domains, groups and edge cases, the Taylor route
is bit-identical to `develop` and the replicate route agrees to 1.3e-13
relative. Warnings and errors are the same.

## Decision

Speed round 2, step V (`bench/prototypes/round-2-report.md` on
`chore/speed-round-2-prototypes`, section "get_corr()", ideas 6 and 7). The
change sums the same variance in another order. It is a statistical change,
so it follows "Direct work plus one review pass".

1. `.vcov_pair_taylor()` computes the three moments and their influence
   values on the pair rows only, sums the influence values to stage-1 PSU
   totals (a PSU with no pair row gets a zero total), and calls
   `.svy_onestage()` on one row per PSU. Today it builds n-length
   influence vectors and calls `.svy_recvar()`, whose first step is the same
   sum by PSU. The sums by PSU are equal bit for bit. Only
   `lonely.psu = "adjust"` reads the column totals, which now add P values
   in place of n, so that rule moves at the level of rounding.
2. `.vcov_pair_replicate()` computes every replicate's moments from one
   `crossprod()` of the pair rows' replicate weights with
   `(dx, dy, dx^2, dx dy, dy^2)`, where `dx` and `dy` are centred on the
   full-sample means. Today it loops over the replicates with n-length
   vectors. The replicate weight sum comes from `colSums()`, which adds in
   the order today's `sum()` adds, so the same replicates have a sum
   `<= 0` and are set to `NA`. The tail that drops `NA` replicates and
   raises the nonprob warning is shared and unchanged.
3. Today's route stays, unchanged, for every case the new sums do not
   cover:
   - Taylor: calibration (the projection needs the n-length influence),
     a later stage with a population size (`.svy_multistage()` recurses),
     a PSU code found in more than one stratum (`nest = FALSE` with
     repeated ids), a population size that is `NA` or not constant within
     a stratum, and a non-finite influence value;
   - replicate: a non-finite moment or a non-finite cross-product, which
     covers `NA` with `na.rm = FALSE`, `Inf` values and non-finite
     replicate weights.
4. No input check, warning or error class is removed. Nothing is stored on
   the design and nothing is cached between calls.

## Changes

- `refactor(variance)`: sum the pair variance on PSU totals, and take
  every replicate from one product
- `perf(variance)`: build the pair rows' replicate matrix with `cbind()`
- `fix(variance)`: keep the row route for an FPC that varies in a stratum
  (review finding)
- `test(variance)`, `docs(changelog)`: test titles and the case count

## Measurements

`get_corr()` on `y1, y2, y3`, data `make_big(1e5, n_rep = 80)` from
`bench/setup.R`: Taylor design with strata and PSUs, bootstrap replicate
design with 80 replicates, `lonely.psu = "adjust"`. `bench::mark()`, 25
runs, `filter_gc = FALSE`, package installed into a scratch library. The
before and after rows come from two runs on the same laptop, which moves
medians by up to 30% between runs.

| case | before ms / MB | after ms / MB |
|---|---|---|
| Taylor | 181 / 266 | 143 / 241 |
| Taylor, 4 groups | 533 / 637 | 279 / 341 |
| replicate | 1,542 / 1,980 | 966 / 417 |
| replicate, 4 groups | 5,869 / 7,943 | 577 / 472 |

Ungrouped replicate time is now mostly the copy of the pair rows'
replicate weights into a matrix, once per pair (about 50 ms each).

Cyclomatic complexity (`cyclocomp::cyclocomp()`): `.vcov_pair_taylor()`
6 to 10, `.vcov_pair_replicate()` 16 to 13. New helpers: `.pair_moments()`
1, `.pair_influence()` 1, `.pair_psu_frame()` 10, `.psu_totals()` 1,
`.pair_rep_moments_product()` 7, `.pair_rep_moments_loop()` 5 (the loop
moved out of `.vcov_pair_replicate()`).

## Review pass

One fresh review agent ran on the first commit. It reported one defect:
a population-size FPC that varies within a stratum (accepted by
`as_survey()`) gave a different SE on the PSU route. The row route sends
that input to `.svy_onestage_loop()`, which pairs per-PSU scales in row
order with PSU totals in code order, so its result depends on the row
order. The PSU route paired them in code order. Confirmed (`sigma[3, 3]`
0.002827 against 0.002807 on shuffled rows). Fixed: `.pair_psu_frame()`
now refuses a population size that is not constant within a stratum, so
that input keeps the row route. A test on shuffled rows pins it.

## Not done

- `.pair_moments()` is used in two files, so `code-style.md` places it in
  `R/utils.R`. That file belongs to another step of speed round 2, so the
  helper stays in `R/variance-taylor.R` with a comment.
- The pair rows' replicate matrix is built once per pair. Building it once
  per call needs a change in `R/analysis-corr.R`, which another step owns.

## Files Modified

- `R/variance-taylor.R`: `.vcov_pair_taylor()` PSU-total route; new
  `.pair_moments()`, `.pair_influence()`, `.pair_psu_frame()`,
  `.psu_totals()`
- `R/variance-replicate.R`: `.vcov_pair_replicate()` product route; new
  `.pair_rep_moments_product()`, `.pair_rep_moments_loop()`
- `tests/testthat/test-variance-taylor.R`: PSU route against the row route
  under each `lonely.psu` rule, with an FPC, with no ids or strata, for a
  PSU with no pair row, an empty or all-NA domain, `na.rm = FALSE`, `Inf`,
  and the cases `.pair_psu_frame()` refuses
- `tests/testthat/test-variance-replicate.R`: product route against the
  loop for BRR, bootstrap, JK1, JKn and Fay, zero replicate weights,
  replicates with a zero weight sum, `Inf`, `na.rm = FALSE`, empty and
  all-NA domains
- `tests/testthat/test-analysis-corr.R`: oracle against `survey::svyvar()`
  on `subset()` domains, Taylor under three `lonely.psu` rules and
  bootstrap replicate
