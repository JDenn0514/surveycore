# Speed round 2: floors and prototypes

Status: exploration only. No file in `R/` changed. The prototypes are in
`bench/prototypes/11-*.R` to `28-*.R` and `round2-*.R`, with the C kernels in
`round2_kernels.c`. The raw results are in `bench/results/round2-*.csv` and
`round2-*profile*.txt`. Branch `chore/speed-round-2-prototypes`, cut from
`develop` at `77e77ccf`.

## Summary

- The vectorized cell engine is the largest gain, and it is plain R. Every
  cell function computes its sums with one keyed pass over the rows, and
  runs one `.svy_onestage()` call on the PSU x cell matrix. Measured in
  plain R: 2.4 to 17 times faster on grouped cases, 2 to 30 times less
  memory. It is the body of the shared cell-loop helper.
- The C kernels give a further 1.5 to 3 times on replicate designs and on
  grouped Taylor designs. The key (cell, PSU) is dense, so a C pass needs no
  hash. With 24 cells, `rowsum()` takes 41.7 ms for the PSU x cell totals
  and the C pass takes 2.1 ms, with identical results.
- Replicate-pattern compression is the largest replicate gain. Bootstrap and
  jackknife replicate weights are the base weight times one multiplier per
  PSU. Then a replicate total is a sum by pattern and a small product.
  Replicate `survey_glm()` goes from 3,704 ms to 559 ms, `get_corr()` from
  1,076 ms to 71 ms. The pattern must be stored on the design. It costs 69
  ms per design build (C check) or 167 ms (plain R check).
- Stored strata and PSU codes save 8 to 14 ms per Taylor call. They cost
  9.3 ms and 12 MB per `as_survey()` build.
- Every prototype result matches the package. The max relative difference is
  0 to 2e-14 for the cell functions, 1.5e-13 for grouped replicate totals,
  up to 5.6e-12 for the GLM-based functions, and 2.2e-11 for the one-QR LRT
  deviance in `get_anova()`.
- No function is within 2x of its floor. The cell functions are 2.3 to 6
  times above the floor. `get_corr()` is 4.7 to 12 times above it, and
  `survey_glm()`, `get_diffs()` and `get_anova()` are 9 to 13 times.
- The stop rule is met by condition 2 (3 ideas on each of the top 3
  hotspots) for `get_means()`, `get_totals()`,
  `get_ratios()`, `get_freqs()` and `get_quantiles()`. It is not met for
  `get_corr()`, `survey_glm()`, `get_diffs()` and `get_anova()`: the
  ideas not tried are listed under each function.

## Method

- Data: `make_big(1e5, n_rep = 80)` from `bench/setup.R`: 300 strata, 10 PSUs
  per stratum (3,000 PSUs), `wt` log-normal, `y1` with 2% `NA`. The Taylor
  design is `as_survey(ids = psu, strata = strata, nest = TRUE)`. The
  replicate design is `as_survey_replicate(type = "bootstrap", mse = TRUE)`
  with 80 replicates.
- The Taylor design is built from the same data frame, so it carries all 89
  columns, the 80 replicate columns included. Any copy of the whole data
  frame (`design@data[rows, ]`) costs more here than on a narrow design. The
  baseline profile shows this in `.degf()` and `survey_glm()`.
- `bench::mark()` with exactly 25 runs, `filter_gc = FALSE`, `memory = TRUE`
  (`mark25()` in `round2-setup.R`). The package is installed into a scratch
  library through `SURVEYCORE_BENCH_LIB`. Every job ran through
  `.claude/scripts/r-job-lock.sh`.
- `check_and_time()` runs the package call and the prototype call, stops on
  a max relative difference above 1e-10 (1e-8 for GLM and ANOVA), then
  times both in the same `bench::mark()` call. Compare a prototype with the
  package time in the same row. Package medians move up to 30% between
  runs on this laptop (grouped Taylor means: 250 to 470 ms).
- `round2-timing-check.csv`: `memory = TRUE` does not change the medians
  (41.3 against 39.3 ms). The Rprof sampling timer on Windows is coarse, so
  the profile files give valid shares but not valid seconds.
- Machine: Windows 11, R 4.6.1, reference BLAS, Rtools 4.5 (gcc 14.3).

## Floors

A floor is the time and memory of the passes over the data that no method
can skip, plus the fixed cost of one call. The constants come from
`round2-floor.csv`:

| quantity | measured |
|---|---|
| one read-and-write pass, 1e5 doubles (`x * 2`) | 0.16 ms, 0.8 MB |
| `order()` of 1e5 doubles | 4.9 ms |
| one pass over the replicate matrix, 1e5 x 80 (64 MB) | 6.4 ms at the `x * 2` rate; 23 ms with `colSums()` |
| fixed cost: the same call on a 1,000-row design | 2.5 ms (means) to 10 ms (GLM) |
| `crossprod()` rate, reference BLAS | about 0.75 GFlop/s |

The fixed cost holds the input checks, tidy-select, metadata and the result
tibble. The rules forbid dropping checks, so it stays in every floor.

The passes per function:

- Means and totals, Taylor: NA mask, weights, weighted values, sums by cell,
  influence values, PSU x cell totals, SRS variance (3 passes). About 12
  passes ungrouped, 16 grouped (cell ids from the group columns). The codes
  cost 0 when stored on the design; otherwise at least one hash pass per id
  column.
- Ratios: 4 more passes for the second variable.
- Freqs: one key (cell, level, PSU) and one weighted sum: about 10 passes.
- Quantiles: one sort plus about 12 passes. The Woodruff CDF totals come
  from the same keyed sum.
- Replicate cell functions: one pass over the replicate matrix for the
  totals, the finite check and (quantiles) the column norms, all in the same
  pass, plus the n-length passes. With the replicate pattern the totals no
  longer need that pass, but the per-call finite check still reads every
  replicate value once. So the floor does not change.
- `get_corr()`, 3 variables: about 10 passes per pair, 3 pairs. Replicate,
  general weights: about 10 product columns x 80 replicates x 1e5 rows =
  8e7 multiply-adds, about 40 ms in C. With the pattern: one pass over the
  replicate matrix (the finite check) plus n-length passes.
- `survey_glm()`, `y2 ~ y3 + g1 + g2` (p = 10): model frame and matrix, one
  QR (n p^2 = 1e7 flops, about 13 ms), score matrix, PSU totals of 10
  columns. Replicate, general weights: the normal equations of every
  replicate, n (p(p+1)/2 + p) R = 5.2e8 multiply-adds, about 260 ms in C at
  2 GFlop/s. With the pattern: 65 product columns summed by pattern (about
  10 ms) plus a 3,001 x 80 x 65 product.
- `get_diffs(y1, treats = g2)`: one GLM with a 6-level factor.
- `get_anova()`, 3 terms, LRT: about 4 fits of the GLM size plus the full
  model's variance.

Memory floors count the n-length vectors that must exist at once (an
influence vector, a key, a mask): about 3 to 5 MB for the cell functions, 24
MB for the GLM (model matrix, QR, scores).

## Results by case

Today is `round2-baseline.csv` (develop at `77e77ccf`). Best is the fastest
prototype route that keeps every check, with its own package time from the
same run in the result file named. "General" is the best route that does not
need the replicate pattern. Gap is best time over the floor.

| case | today ms / MB | floor ms / MB | best ms / MB | route of the best | gap time / mem |
|---|---|---|---|---|---|
| means_tay | 60 / 44 | 4.5 / 4 | 16.6 / 23 | engine + C sums + stored codes | 3.7x / 5.8x |
| means_tay_g24 | 359 / 433 | 8 / 5 | 30.7 / 40 | engine + C sums + stored codes | 3.8x / 8x |
| means_rep | 110 / 78 | 12 / 3 | 27.7 / 25 | engine + pattern + C sums | 2.3x / 8x |
| means_rep_g24 | 1102 / 396 | 13 / 3 | 47.2 / 40 | engine + pattern + C sums | 3.6x / 13x |
| totals_tay | 43 / 44 | 4.5 / 4 | 18.8 / 23 | engine + C sums + stored codes | 4.2x / 5.7x |
| totals_tay_g24 | 276 / 433 | 8 / 5 | 32.9 / 39 | engine + C sums + stored codes | 4.1x / 7.9x |
| totals_rep_g24 | 776 / 359 | 13 / 3 | 39.6 / 38 | engine + pattern + C sums | 3.0x / 13x |
| ratios_tay | 93 / 128 | 6 / 5 | 21.0 / 28 | engine + C sums + stored codes | 3.5x / 5.6x |
| ratios_tay_g24 | 1474 / 1982 | 8.5 / 6 | 33.3 / 44 | engine + C sums + stored codes | 3.9x / 7.4x |
| ratios_rep_g24 | 2606 / 989 | 14 / 3 | 50.2 / 51 | engine + pattern + C sums | 3.6x / 17x |
| freqs_tay | 67 / 106 | 5.5 / 3 | 20.3 / 18 | engine + C sums + stored codes | 3.7x / 6.2x |
| freqs_tay_g4 | 238 / 288 | 6 / 4 | 30.4 / 31 | engine + C sums + stored codes | 5.1x / 7.9x |
| freqs_rep | 218 / 244 | 12 / 3 | 29.3 / 22 | engine + pattern + C sums | 2.4x / 7.4x |
| freqs_rep_g4 | 391 / 359 | 13 / 3 | 41.9 / 31 | engine + pattern + C sums | 3.2x / 10x |
| quantiles_tay | 215 / 286 | 10 / 4 | 33.1 / 32 | engine + C sums + stored codes | 3.3x / 8x |
| quantiles_tay_g4 | 562 / 656 | 11 / 5 | 39.3 / 43 | engine + C sums + stored codes | 3.6x / 8.6x |
| quantiles_rep | 392 / 406 | 17 / 4 | 56.2 / 45 | engine + pattern + C sums | 3.3x / 11x |
| quantiles_rep_g4 | 935 / 662 | 18 / 5 | 108.6 / 64 | engine + pattern + C sums | 6.0x / 13x |
| corr_tay | 150 / 266 | 11 / 8 | 71.6 / 96 | degf + PSU pair variance | 6.5x / 12x |
| corr_tay_g4 | 449 / 637 | 15 / 10 | 177 / 172 | degf + PSU pair variance | 12x / 17x |
| corr_rep | 1095 / 1980 | 15 / 8 | 70.9 / 112 | all patches + pattern | 4.7x / 14x |
| diffs_tay | 350 / 494 | 25 / 24 | 233 / 229 | all patches | 9.3x / 9.5x |
| diffs_rep | 2189 / 2009 | 45 / 30 | 415 / 426 | all patches + pattern | 9.2x / 14x |
| glm_tay | 366 / 504 | 30 / 24 | 283 / 377 | all patches | 9.4x / 16x |
| glm_rep | 3385 / 2528 | 50 / 30 | 559 / 712 | all patches + pattern | 11x / 24x |
| anova_tay | 1483 / 1773 | 70 / 30 | 930 / 573 | all patches + one-QR LRT deviance | 13x / 19x |
| anova_rep | 4058 / 4365 | 100 / 40 | 1268 / 999 | all patches + one-QR LRT deviance + pattern | 13x / 25x |

Replicate routes without the pattern (general replicate weights, for
example calibrated replicates), best measured:

| case | today ms | general best ms / MB | route | floor ms |
|---|---|---|---|---|
| means_rep | 110 | 70.7 / 17 | engine + C totals | 12 |
| means_rep_g24 | 1102 | 60.5 / 30 | engine + C totals | 13 |
| totals_rep_g24 | 776 | 61.0 / 30 | engine + C totals | 13 |
| ratios_rep_g24 | 2606 | 84.8 / 36 | engine + C totals | 14 |
| freqs_rep | 218 | 40.8 / 14 | engine + C totals | 12 |
| freqs_rep_g4 | 391 | 47.1 / 23 | engine + C totals | 13 |
| quantiles_rep | 392 | 150 / 26 | engine + C totals + C rank | 17 |
| quantiles_rep_g4 | 935 | 177 / 46 | engine + C totals + C rank | 18 |
| corr_rep | 1095 | 182 / 58 | all patches + C | 50 |
| diffs_rep | 2189 | 575 / 372 | all patches + C | 200 |
| glm_rep | 3385 | 1102 / 596 | all patches + C | 300 |
| anova_rep | 4058 | 1324 / 935 | all patches + C + one-QR LRT deviance | 400 |

Plain-R best (no C, no stored codes), for the cell functions
(`round2-means.csv`, `round2-freqs.csv`, `round2-totals-ratios.csv`,
`round2-quantiles.csv`, `round2-quantiles-rank.csv`):

| case | package ms (same run) | plain-R engine ms / MB |
|---|---|---|
| means_tay | 41.2 | 42.4 / 41 |
| means_tay_g24 | 470 | 93.2 / 61 |
| means_rep | 102 | 110 / 81 |
| means_rep_g24 | 1057 | 141 / 156 |
| freqs_tay | 77.8 | 45.6 / 35 |
| freqs_tay_g4 | 250 | 84.5 / 51 |
| freqs_rep | 406 | 90.4 / 77 |
| freqs_rep_g4 | 427 | 102 / 85 |
| totals_tay_g24 | 301 | 93.5 / 61 |
| totals_rep_g24 | 961 | 132 / 154 |
| ratios_tay | 114 | 46.0 / 45 |
| ratios_tay_g24 | 1688 | 97.8 / 65 |
| ratios_rep_g24 | 2713 | 215 / 283 |
| quantiles_tay | 255 | 67.5 / 50 |
| quantiles_tay_g4 | 670 | 97.0 / 62 |
| quantiles_rep | 586 | 230 / 270 |
| quantiles_rep_g4 | 1023 | 435 / 287 |

Small designs (1,000 rows, `round2-floor.csv`): the prototype is as fast as
the package ungrouped (2.6 against 2.5 ms) and 2.6 times faster grouped
(5.2 against 13.4 ms). The engine adds no fixed cost.

## By function

### get_means(), get_totals(), get_ratios()

One engine serves all three (`round2-means.R`, `round2-linear.R`,
`round2-engine.R`). Today each cell runs its own pass over the rows and its
own `.svy_onestage()` call, so the cost is n x cells.

What is left in the best ungrouped Taylor route (`round2-means-steps.csv`,
before C sums and stored codes): codes 11.5 ms, SRS variance 7.8 ms, PSU
totals 6.4 ms, cell sums 3.6 ms, the PSU frame 2.0 ms, row subsets 1.9 ms,
checks 1.5 ms, the one-stage variance 1.1 ms, the result tibble 0.6 ms.

Top 3 hotspots and the ideas tried on each:

1. Strata and PSU codes: vctrs codes (today), an integer fast path with
   `tabulate()` (`18-codes.R`: 14.0 ms against 8.8 ms, slower: it reads every
   value twice and allocates the span), codes stored on the design (saves 8
   to 14 ms per call). Stopped because the stored codes take the cost to 0
   per call; the build cost is the limit.
2. PSU x cell totals: one `.svy_onestage()` per cell (today), one padded
   `rowsum()` keyed by (cell, PSU) (plain R), one C pass on the dense key
   (`22-psu-sums.R`: 2.1 ms against 41.7 ms with 24 cells). Stopped at the C
   pass: it is one read of two n-length vectors.
3. SRS variance and cell sums: per-cell sums (today), one `rowsum()` for all
   cells, the C dense pass. Stopped for the same reason.

Replicate hotspots: the replicate totals (per-cell `crossprod()` today;
`as.matrix()` plus `rowsum()`; the row-subset `unlist()`; one sparse
`Matrix::crossprod()`; one dense indicator `crossprod()`; the C pass over the
columns in place; the replicate pattern), the copy of the replicate columns
(`as.matrix()`, `unlist()` of the rows, the C pass in place), and the finite
check of the replicate weights (R today, a C pre-check that calls the R
check only when a value is not finite). The finite check had 2 ideas; a third
(the check inside the C totals pass) was not tried. It is now one pass over
the replicate matrix per call, and that pass is the floor.

Ratios keep their order of errors: the zero-denominator abort comes after
the variance step, so a lonely-PSU abort still fires first.

Stop rule: condition 2, except the replicate finite check (2 ideas).

### get_freqs()

One `rowsum()` of the weights keyed by (cell, level, PSU)
(`round2-freqs.R`). The denominator PSU totals are the sums over levels. The
SRS variance has a closed form. Single-level groups and zero levels fall back
to the package in the prototype.

Hotspots: the keyed PSU totals (per cell today, padded `rowsum()`, C dense
pass), the codes (as for means), the replicate totals (as for means). Stop
rule: condition 2.

### get_quantiles()

One `order(g, y)` (radix, stable) replaces 3 sorts per cell and probability.
The cumulative weights per cell match `.wtd_qs()` bit for bit. The Woodruff
CDF indicator becomes a bucket per row, and one keyed sum gives every total.
All max relative differences are 0.

Hotspots and ideas:

1. The sorts: 3 `.wtd_qs()` sorts per (cell, probability) today; one sort for
   all cells; `findInterval()` on the sorted cumulative weights for the
   quantile positions.
2. The replicate degrees of freedom (`20-quantiles-rank.R`):
   `.repweights_rank(W[rows_c, ])` per cell copies the n_c x 80 matrix and
   squares it. Ideas: the column norms of every cell from one
   `rowsum(W * W)`; the same from one C pass in long double, as `colSums()`
   does; the same from the replicate pattern. The Gram matrix is built from
   the 20 R spread rows only. The ranks agree cell by cell (80 in each); a
   cell falls back to `.repweights_rank()` when a decision is not proved.
   With the C totals: 220 ms with the package rank, 177 ms with the C rank
   (4 groups).
3. The replicate totals: as for means.

Stop rule: condition 2.

### get_corr()

Patches in `round2-patches.R` (`16-corr-glm-anova.R`):

- `.degf()` without the copy of every column of the domain rows: 180 to 122
  ms.
- `.vcov_pair_taylor()` on PSU totals: 122 to 88 ms; grouped 492 to 211 ms.
- `.vcov_pair_replicate()` with one product for all replicates: 1,076 to
  427 ms; with the C kernel 182 ms; with the pattern 71 ms.

Not met. The Taylor case is 6.5 times above its floor and was not
profiled again after the patches. Not tried: the pairs of one call share
`cx` and `cy`, so all pairs could come from one keyed sum of the product
columns, and the grouped case still loops over cells.

### survey_glm() and get_diffs()

Patches: `.degf()` column-only; the score matrix on PSU totals; the fit on
the formula columns only (no copy of the 89 columns); the gaussian replicate
fits from the normal equations of one product of the column products (a
`chol()` per replicate, with a fallback for negative weights or a failed
`chol()`); the C product; the pattern. Replicate GLM: 3,704 to 1,273 ms
(plain R), 1,102 ms (C), 559 ms (pattern).

What is left (`round2-patched-profile-glm_*.txt`): in the Taylor GLM,
`glm.fit()` 38%, `summary.glm()` and `residuals.glm()` 21%, `[.data.frame`
19%, `model.frame()` 10%. In the replicate GLM with C, the replicate products
65%.

Not met. Not tried: one QR in place of `glm.fit()` for the gaussian family
(it must still return a complete `glm` object); the dispersion from the fit's
own residuals in place of `summary.glm()`; a second idea for the data-frame
subset.

### get_anova()

Patches: as for the GLM, plus a memo that refits each LRT deviance once per
call (the reduced model at step i is the full model at step i + 1), plus
(`28-anova-lm.R`) the gaussian LRT deviance from one weighted least-squares
QR with the QR tolerance `glm.fit()` uses. The LRT reads only `$deviance`.

`round2-anova-lm.csv` (package times from the same run):

| case | package ms | all patches + C | + one-QR deviance | + pattern |
|---|---|---|---|---|
| anova_tay (LRT) | 1,442 | 1,110 | 930 | |
| anova_rep (LRT) | 3,836 | 1,502 | 1,324 | 1,268 |
| anova_tay (Wald) | 534 | 318 | 326 | |
| anova_rep (Wald) | 2,834 | 657 | 660 | 611 |

The one-QR deviance moves the LRT result by up to 2.2e-11 relative. The
chi-square is a difference of two deviances, so rounding in each deviance
grows in the difference. The Wald test does not refit deviances and does not
change.

What is left (`round2-patched-profile-anova_*.txt`): the reduced-model refits
through the whole `survey_glm()` (35% Taylor, 52% replicate), and
`.reg_term_test()` (65% Taylor, 48% replicate).

Not met. Not tried: reduced models from the full model matrix by dropping
columns, with no new model frame; reduced fits without their replicate
variance where the test does not read it.

## Ideas ranked by measured gain

Gain is the package time minus the prototype time in the same run, on the
case named. The engine and the C kernels stack, so later rows show the gain
over the row before.

| rank | idea | measured gain (case: package -> prototype) | `R/` files it would change | needs the shared cell-loop helper |
|---|---|---|---|---|
| 1 | Vectorized cell engine, plain R | ratios_rep_g24 2,713 -> 215 ms; ratios_tay_g24 1,688 -> 98 ms; means_rep_g24 1,057 -> 141 ms; totals_rep_g24 961 -> 132 ms; quantiles_tay_g4 670 -> 97 ms; means_tay_g24 470 -> 93 ms | `analysis-means*.R`, `analysis-totals*.R`, `analysis-ratios*.R`, `analysis-freqs*.R`, `analysis-quantiles*.R`, `analysis-helpers.R` (`.taylor_se_step()`, `.joint_vcov()`, `.cell_context()`) | yes: it is the helper's body |
| 2 | Replicate-pattern compression | glm_rep 3,704 -> 559 ms; anova_rep 4,648 -> 1,515 ms; diffs_rep 2,318 -> 415 ms; corr_rep 1,076 -> 71 ms; ratios_rep_g24 2,511 -> 50 ms (with C sums) | `core-classes.R` (a stored property and its rebuild), `core-constructors.R`, `update-design.R`, `variance-replicate.R`, `glm.R`, the cell functions' replicate branch | yes for the cell functions; no for `get_corr()` and the GLM |
| 3 | C kernels: dense keyed sums, replicate totals in place, the column-product cross product, the finite pre-check, per-cell column norms | PSU x cell totals step 41.7 -> 2.1 ms; means_rep_g24 141 -> 61 ms; ratios_rep_g24 215 -> 85 ms; corr_rep 427 -> 182 ms; means_tay_g24 93 -> 54 ms | new `src/`, `DESCRIPTION`, `zzz.R` or `NAMESPACE` (`useDynLib`), plus the callers | yes for the cell functions |
| 4 | Gaussian replicate GLM from the normal equations, and the fit on the formula columns | glm_rep 3,300 -> 1,273 ms; anova_rep 3,894 -> 2,104 ms (with the memo) | `glm.R` | no |
| 5 | `.degf()` without the whole-frame copy | corr_tay 180 -> 122 ms; glm_tay 395 -> 344 ms; anova_tay 1,761 -> 1,606 ms | `analysis-helpers.R` | no |
| 6 | Taylor pair variance and GLM score matrix on PSU totals | corr_tay_g4 492 -> 211 ms; anova_tay 1,606 -> 1,345 ms; glm_tay 344 -> 286 ms | `variance-taylor.R`, `glm.R` | no |
| 7 | Replicate `get_corr()` with one product for all replicates | corr_rep 1,076 -> 427 ms | `variance-replicate.R` | no |
| 8 | Codes stored on the design | means_tay 28.7 -> 16.6 ms; freqs_tay 31.7 -> 20.3 ms (each about -11 ms per Taylor call) | `core-classes.R`, `core-constructors.R`, `update-design.R`, `analysis-helpers.R` (`.cell_context()`) | no |
| 9 | Per-cell replicate rank without the row copy | quantiles_rep_g4 220 -> 177 ms (C totals in both) | `analysis-helpers.R` (`.repweights_rank()`), `analysis-quantiles-helpers.R` | yes |
| 10 | Gaussian LRT deviance from one QR | anova_tay 1,110 -> 930 ms; anova_rep 1,502 -> 1,324 ms | `glm-anova.R` | no |
| 11 | Integer codes by `tabulate()` | negative: 14.0 ms against 8.8 ms | none: do not use | no |

## Costs to weigh

### C code

- The kernels are 185 lines of C in `round2_kernels.c`, called with
  `.Call()`. The DLL builds in about 7 s with Rtools 4.5.
- Shipping C adds a `src/` directory, `useDynLib` in `NAMESPACE`, and a
  compiler to every source install. CRAN builds Windows and macOS binaries,
  so users of binaries need no compiler. `R CMD check --as-cran` then also
  checks the C code (warnings with `-Wall -pedantic`, `R_registerRoutines`
  registration, and the UBSAN and valgrind checks CRAN runs after
  acceptance).
- The C sums add in row order in double, as `rowsum()` does, so their
  results match `rowsum()` bit for bit. The per-cell column norms sum in long
  double, as `colSums()` does.

### Stored data on the design

Two ideas store data on the design: the strata and PSU codes, and the
replicate pattern. The rule allows this only when `update_design()` and
subsetting rebuild it.

- Codes: `as_survey()` goes from 15.4 to 24.7 ms at 1e5 rows (+9.3 ms) and
  stores 12 MB. Every `update_design()`, every subset and every write to an
  id, strata or fpc column must rebuild them. In surveycore a write to
  `@data` is a property set, so the rebuild belongs in the S7 setter of
  `core-classes.R`. surveytidy's verbs write `@data` too.
- Replicate pattern: `as_survey_replicate()` goes from 39 to 107 ms (+69 ms,
  C check) or to 206 ms (+167 ms, plain-R check), and stores 17.6 MB (pattern
  id per row and a 3,001 x 80 matrix). A design whose replicate weights break
  the pattern returns no pattern and keeps today's route
  (`27-rep-pattern-c.R` checks this with one changed value). The rebuild
  rule is the same as for the codes, plus any write to the weight or
  replicate columns.
- The pattern check allows 8 units of rounding per value. So results move at
  the level of rounding (1e-15 to 1e-12 relative), as a new summation order
  does.

### Checks kept

Every prototype keeps the package's input checks, warnings and error
classes: the single-level and small-cell warnings (same text and class), the
lonely-PSU rules (inside `.svy_onestage()`), the ratio zero-denominator abort
after the variance step, and the finite check of the replicate weights (the C
pre-check calls the package check whenever a value is not finite). Cases the
prototypes do not cover fall back to the package: calibration, multistage
designs with a population size, non-finite influence values, `na.rm =
FALSE`, single-level freqs groups. `round2-quick.R` runs the covered cases
with the fallback turned into an error, and none falls back.

## Files

- `11-baseline.R`: baseline times and Rprof profiles of 30 cases.
- `12` to `15`: the engine for means, freqs, totals and ratios, quantiles,
  plain R and C.
- `16-corr-glm-anova.R`: the helper patches, applied in sets.
- `17-proto-profile.R`, `23-patched-profile.R`: profiles after the changes.
- `18-codes.R`: integer codes and stored codes; build cost.
- `19-floor.R`: pass costs and fixed costs.
- `20-quantiles-rank.R`: replicate rank without the row copy.
- `21-timing-check.R`: `memory = TRUE` against `memory = FALSE`.
- `22-psu-sums.R`: C dense sums for the PSU x cell totals.
- `24-means-steps.R`: the cost of each step of the means prototype.
- `25-rep-pattern.R`, `27-rep-pattern-c.R`: the replicate pattern, plain R
  and with C sums; build cost.
- `26-taylor-best.R`: C sums and stored codes for every Taylor case.
- `28-anova-lm.R`: the gaussian LRT deviance from one QR.
- `round2-setup.R`, `round2-engine.R`, `round2-means.R`, `round2-freqs.R`,
  `round2-linear.R`, `round2-quantiles.R`, `round2-patches.R`,
  `round2-pattern.R`: the prototype code. `round2-quick.R`: the
  correctness pass at 20,000 rows.
- Build the kernels with `R CMD SHLIB round2_kernels.c` in
  `bench/prototypes/`. The `.dll` and `.o` are not committed.
