# Changelog: refactor/replicate-rank-crossprod

**Branch:** `refactor/replicate-rank-crossprod`
**Status:** Complete
**Date:** 2026-12-16

## Summary

Step 2 of `plans/speed-profile.md` (hotspot 2). The degrees of freedom of a
replicate design are the rank of the replicate weights minus 1, as
`survey::degf()` takes them: `qr(weights, tol = 1e-5)$rank`. surveycore ran
`qr()` on the n x R matrix for each cell. It now makes the same decisions
as LINPACK `dqrdc2`, the code behind `qr()`, from a Gram matrix, and proves
each one:

- A keep is proved on the Gram matrix, where the squared residual must
  pass the tolerance by more than its rounding-error bound.
- A drop is proved over all rows: the residual with the Gram coefficients
  is an upper bound for the least-squares residual.

Three routes; the first that proves every decision gives the rank:

1. With at least 40 R rows, the Gram matrix of 20 R rows spread over the
   data. More rows never lower a residual, so a keep on these rows is a
   keep on all rows.
2. The R x R `crossprod()` of all rows.
3. `qr()` itself: when n <= R, when a squared column norm is outside
   1e-200 to 1e200, or when a decision cannot be proved, as for
   a column within rounding error of the tolerance.

R on Windows uses the reference BLAS, where a full `crossprod()` costs
about as much as `qr()` at 9,254 x 80. Route 1 is where the time goes down.

Rank time on this machine (R 4.6.1, reference BLAS, 80 columns):

| matrix | `qr()` | new |
|---|---|---|
| 9,254 rows, rank 80 | 60 ms | 10 ms |
| 100,000 rows, rank 80 | 560 ms | 40 ms |
| NHANES bootstrap, 6,302 rows, rank 16 | 55 ms | 33 ms |

**No behaviour changes.** The df equals `qr()` on every case in
`test-degf-replicate.R`, and on prototype cases with a relative residual
from 1e-7 to 1e-4 around the tolerance.

## Files Modified

- `R/analysis-helpers.R`: `.degf_repweights()` calls the new
  `.repweights_rank()` and `.gram_rank()`
- `tests/testthat/test-degf-replicate.R`: 5 blocks against `svyttest()`:
  a replicate whose residual is 1e-6, 1e-4 and 1e-5 (the tolerance) of
  its norm, integer replicates above 46340 (their squares overflow as
  integers), and replicates near 1e-170 (their squares underflow)

## Changes

- refactor: the replicate df rank from a Gram matrix in place of `qr()`
- test: near-rank-deficient replicate weights against `survey`
