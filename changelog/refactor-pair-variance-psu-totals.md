# Changelog: refactor/pair-variance-psu-totals

**Branch:** `refactor/pair-variance-psu-totals`
**Status:** In progress
**Date:** 2026-12-17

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
     a PSU, and a non-finite influence value;
   - replicate: a non-finite moment or a non-finite cross-product, which
     covers `NA` with `na.rm = FALSE`, `Inf` values and non-finite
     replicate weights.
4. No input check, warning or error class is removed. Nothing is stored on
   the design and nothing is cached between calls.
