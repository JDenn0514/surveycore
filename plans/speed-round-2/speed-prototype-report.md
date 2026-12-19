# Speed round 2: floors and prototypes

Status: exploration only. No file in `R/` changed. The prototypes are in
`bench/prototypes/11-*.R` to `41-*.R` and `round2-*.R`, with the C kernels in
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
  Replicate `survey_glm()` goes from 3,261 ms to 248 ms (second pass),
  `get_corr()` from 1,494 ms to 69 ms. The pattern must be stored on the design. It costs 69
  ms per design build (C check) or 167 ms (plain R check).
- Stored strata and PSU codes save 8 to 14 ms per Taylor call. They cost
  9.3 ms and 12 MB per `as_survey()` build.
- Every prototype result matches the package. The max relative difference is
  0 to 2e-14 for the cell functions, 1.5e-13 for grouped replicate totals,
  up to 5.6e-12 for the GLM-based functions, and 2.2e-11 for the one-QR LRT
  deviance in `get_anova()`.
- No function is within 2x of its floor. After the third pass the cell
  functions are 2.3 to 6 times above the floor, `get_corr()` 4.6 to 5.6
  times, `survey_glm()` 5.0 to 5.8, `get_diffs()` 5.8 to 7.6, and
  `get_anova()` 6.1 to 6.8 (2.4 general replicate with C).
- Second pass: `get_corr()` grouped goes from 449 to 79 ms (Taylor) and
  from 5,710 to 98 ms (replicate pattern) through one engine for all pairs
  and cells. `survey_glm()` goes to 175 ms Taylor and 248 ms replicate
  (pattern): one QR for the gaussian fit, `cov.unscaled` from that QR, and
  the fit on the formula columns. The PSU key and the SRS variance in C take
  means_tay to 13.1 ms (2.9x its floor).
- Third pass: `get_anova()` builds its reduced models from the full model
  matrix and frame, and the last one straight from that fit: anova_tay
  1,606 -> 473 ms in plain R, anova_rep 4,237 -> 613 ms (pattern + C). The
  predictor check on glm's own frame removes the second model frame (21.5
  -> 0.5 ms). Two ideas were negative: the group cells from factor codes,
  and all LRT deviances from one QR.
- Without C and without stored data (one plain-R run, all cases): 1.7 to 17
  times faster than the package, except ungrouped Taylor means and totals
  and ungrouped replicate means (0.9x). With the replicate pattern found in
  each call (206 ms plain-R check), `survey_glm()`, `get_diffs()`,
  `get_anova()` and `get_corr()` still gain; the cell functions lose.
- A second-pass correction: the swap of an exported function
  (`survey_glm()`, `get_corr()`) did not reach top-level calls in the first
  pass. The glm and corr numbers in this report are from runs after the fix.
- The stop rule is met by condition 2 (3 ideas on each of the top 3
  hotspots, today's code counted as one, or a step at its floor) for every
  function: `get_means()`, `get_totals()`, `get_ratios()`, `get_freqs()`,
  `get_quantiles()`, `get_corr()`, `survey_glm()`, `get_diffs()` and
  `get_anova()`. One `survey_glm()` gap: the model frame that is left
  (`glm()`'s own, 17 ms) had no idea. The replicate finite check is within 2x
  of its floor.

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
  replicate matrix (the finite check) plus n-length passes. With 4 groups
  (corr_rep_g4, added in the second pass): about 19 ms and 10 MB with the
  pattern, about 55 ms general. Both are the ungrouped floor plus the 4 ms
  that grouping adds to the Taylor floor.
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
| means_tay | 60 / 44 | 4.5 / 4 | 13.1 / 16 | engine + C sums (PSU key and SRS variance in C) + stored codes | 2.9x / 4x |
| means_tay_g24 | 359 / 433 | 8 / 5 | 25.7 / 32 | engine + C sums (PSU key and SRS variance in C) + stored codes | 3.2x / 6.4x |
| means_rep | 110 / 78 | 12 / 3 | 27.7 / 25 | engine + pattern + C sums | 2.3x / 8x |
| means_rep_g24 | 1102 / 396 | 13 / 3 | 47.2 / 40 | engine + pattern + C sums | 3.6x / 13x |
| totals_tay | 43 / 44 | 4.5 / 4 | 18.8 / 23 | engine + C sums + stored codes | 4.2x / 5.7x |
| totals_tay_g24 | 276 / 433 | 8 / 5 | 32.9 / 39 | engine + C sums + stored codes | 4.1x / 7.9x |
| totals_rep_g24 | 776 / 359 | 13 / 3 | 39.6 / 38 | engine + pattern + C sums | 3.0x / 13x |
| ratios_tay | 93 / 128 | 6 / 5 | 21.0 / 28 | engine + C sums + stored codes | 3.5x / 5.6x |
| ratios_tay_g24 | 1474 / 1982 | 8.5 / 6 | 33.3 / 44 | engine + C sums + stored codes | 3.9x / 7.4x |
| ratios_rep_g24 | 2606 / 989 | 14 / 3 | 50.2 / 51 | engine + pattern + C sums | 3.6x / 17x |
| freqs_tay | 67 / 106 | 5.5 / 3 | 20.3 / 18 | engine + C sums + stored codes | 3.7x / 6.2x |
| freqs_tay_g4 | 238 / 288 | 6 / 4 | 28.8 / 31 | engine + C sums (PSU key and SRS variance in C) + stored codes | 4.8x / 7.8x |
| freqs_rep | 218 / 244 | 12 / 3 | 29.3 / 22 | engine + pattern + C sums | 2.4x / 7.4x |
| freqs_rep_g4 | 391 / 359 | 13 / 3 | 41.9 / 31 | engine + pattern + C sums | 3.2x / 10x |
| quantiles_tay | 215 / 286 | 10 / 4 | 33.1 / 32 | engine + C sums + stored codes | 3.3x / 8x |
| quantiles_tay_g4 | 562 / 656 | 11 / 5 | 39.3 / 43 | engine + C sums + stored codes | 3.6x / 8.6x |
| quantiles_rep | 392 / 406 | 17 / 4 | 56.2 / 45 | engine + pattern + C sums | 3.3x / 11x |
| quantiles_rep_g4 | 935 / 662 | 18 / 5 | 108.6 / 64 | engine + pattern + C sums | 6.0x / 13x |
| corr_tay | 150 / 266 | 11 / 8 | 62.1 / 100 | degf + PSU pair variance + group cells from vectors | 5.6x / 12x |
| corr_tay_g4 | 449 / 637 | 15 / 10 | 78.8 / 156 | corr engine + C sums + stored codes | 5.3x / 16x |
| corr_rep | 1095 / 1980 | 15 / 8 | 68.5 / 112 | all patches + pattern, per pair | 4.6x / 14x |
| corr_rep_g4 | 5,710 / 7,943 (second-pass run) | 19 / 10 | 98.3 / 149 | corr engine + pattern + C sums | 5.2x / 15x |
| diffs_tay | 350 / 494 | 25 / 24 | 189 / 178 | all patches + cov-qr + one-qr + degf-rank | 7.6x / 7.4x |
| diffs_rep | 2189 / 2009 | 45 / 30 | 262 / 168 | all patches + second-pass ideas + pattern + C product sums | 5.8x / 5.6x |
| glm_tay | 366 / 504 | 30 / 24 | 175 / 185 | all patches (fixed swap) + cov-qr + one-qr + degf-rank | 5.8x / 7.7x |
| glm_rep | 3385 / 2528 | 50 / 30 | 248 / 168 | all patches + second-pass ideas + pattern + C product sums | 5.0x / 5.6x |
| anova_tay | 1483 / 1773 | 70 / 30 | 473 / 349 | all patches + second- and third-pass ideas (drop-columns, light-last), plain R | 6.8x / 12x |
| anova_rep | 4058 / 4365 | 100 / 40 | 613 / 327 | all patches + second- and third-pass ideas + pattern + C product sums | 6.1x / 8.2x |

Replicate routes without the pattern (general replicate weights, for
example calibrated replicates), best measured:

| case | today ms | general best ms / MB | route | floor ms |
|---|---|---|---|---|
| means_rep | 110 | 61.1 / 17 | engine + C totals with the finite check inside | 12 |
| means_rep_g24 | 1102 | 60.5 / 30 | engine + C totals | 13 |
| totals_rep_g24 | 776 | 61.0 / 30 | engine + C totals | 13 |
| ratios_rep_g24 | 2606 | 84.8 / 36 | engine + C totals | 14 |
| freqs_rep | 218 | 40.8 / 14 | engine + C totals | 12 |
| freqs_rep_g4 | 391 | 47.1 / 23 | engine + C totals | 13 |
| quantiles_rep | 392 | 150 / 26 | engine + C totals + C rank | 17 |
| quantiles_rep_g4 | 935 | 177 / 46 | engine + C totals + C rank | 18 |
| corr_rep | 1095 | 140 / 94 | all patches + all pairs in one C call | 50 |
| corr_rep_g4 | 5,710 (second-pass run) | 220 / 100 | all patches + C + group cells from vectors | 55 |
| diffs_rep | 2189 | 581 / 203 | all patches + C + second-pass ideas | 200 |
| glm_rep | 3385 | 980 / 403 | all patches (fixed swap) + C + cov-qr + one-qr | 300 |
| anova_rep | 4058 | 942 / 350 | all patches + C + second- and third-pass ideas | 400 |

### Plain R, nothing stored on the design

C code and data stored on the design (codes, the replicate pattern) are
decisions for the user. This table (`40-plain-best.R`,
`round2-plain-best.csv`) is the best route without them: plain R only (the
C kernels are not loaded, so a C call would fail), no stored codes, no
stored pattern. One run, after the `patch_ns()` fix; the package time is
from the same run. The anova rows are from `41-anova-rerun.R` (same rules),
because the run of `40-plain-best.R` held the dev-one-qr idea, which is
slower. The corr rows use the factor-codes group cells; the vectors idea is
16 ms faster on corr_tay_g4 (`37-corr-cells3.R`).

The last column is the replicate pattern found inside each call and not
stored: each call runs the plain-R pattern check (206 ms alone in this run,
`pattern_check` in the csv) and takes the pattern route in plain R when the
check passes.

| case | package ms / MB | plain R ms / MB | speed-up | pattern found in the call ms / MB |
|---|---|---|---:|---|
| means_tay | 40.3 / 43.9 | 46.7 / 40.9 | 0.9x |  |
| means_tay_g24 | 310 / 433 | 95.8 / 61.3 | 3.2x |  |
| means_rep | 102 / 78.2 | 108 / 81.4 | 0.9x | 245 / 266 |
| means_rep_g24 | 1,031 / 396 | 144 / 156 | 7.1x | 350 / 291 |
| totals_tay | 39.6 / 43.9 | 45.4 / 39.9 | 0.9x |  |
| totals_tay_g24 | 297 / 433 | 99.5 / 60.5 | 3.0x |  |
| totals_rep_g24 | 804 / 359 | 133 / 154 | 6.0x |  |
| ratios_tay | 115 / 128 | 44.4 / 44.5 | 2.6x |  |
| ratios_tay_g24 | 1,541 / 1,982 | 92.5 / 65.4 | 16.7x |  |
| ratios_rep_g24 | 2,664 / 989 | 209 / 283 | 12.8x |  |
| freqs_tay | 88.8 / 106 | 53.3 / 35.1 | 1.7x |  |
| freqs_tay_g4 | 252 / 288 | 84.9 / 50.4 | 3.0x |  |
| freqs_rep | 221 / 244 | 86.2 / 77.1 | 2.6x |  |
| freqs_rep_g4 | 417 / 359 | 93.7 / 85.4 | 4.5x |  |
| quantiles_tay | 227 / 286 | 66.1 / 50.0 | 3.4x |  |
| quantiles_tay_g4 | 624 / 656 | 97.5 / 61.4 | 6.4x |  |
| quantiles_rep | 424 / 406 | 253 / 272 | 1.7x |  |
| quantiles_rep_g4 | 1,028 / 662 | 283 / 291 | 3.6x |  |
| corr_tay | 198 / 266 | 78.0 / 99.6 | 2.5x |  |
| corr_tay_g4 | 504 / 637 | 178 / 167 | 2.8x |  |
| corr_rep | 1,042 / 1,980 | 463 / 422 | 2.2x | 306 / 346 |
| corr_rep_g4 | 4,286 / 7,943 | 866 / 1,011 | 4.9x | 406 / 411 |
| diffs_tay | 406 / 493 | 200 / 163 | 2.0x |  |
| diffs_rep | 2,427 / 2,009 | 890 / 523 | 2.7x | 647 / 487 |
| glm_tay | 390 / 504 | 202 / 157 | 1.9x |  |
| glm_rep | 3,758 / 2,528 | 1,216 / 595 | 3.1x | 632 / 620 |
| anova_tay | 1,606 / 1,773 | 473 / 349 | 3.4x |  |
| anova_rep | 4,274 / 4,365 | 1,212 / 840 | 3.5x | 889 / 664 |

Which functions still win with the pattern check on every call (pattern in
the call against the general plain-R route): `survey_glm()` (1,216 -> 632
ms), `get_diffs()` (890 -> 647), `get_anova()` (1,212 -> 889), `get_corr()`
(463 -> 306 ungrouped, 866 -> 406 with 4 groups). The cell functions lose:
means_rep 108 -> 245 ms, means_rep_g24 144 -> 350 ms, because the general
plain-R route there is already below the cost of the check. The anova call
builds the pattern once and uses it in every refit.

In plain R the engine is slower than the package on ungrouped means and
totals (0.9x; the profile of that loss was not taken). Grouped, it is 3 to
17 times faster.

Small designs (1,000 rows, `round2-floor.csv`): the prototype is as fast as
the package ungrouped (2.6 against 2.5 ms) and 2.6 times faster grouped
(5.2 against 13.4 ms). The engine adds no fixed cost.

## By function

### get_means(), get_totals(), get_ratios()

One engine serves all three (`round2-means.R`, `round2-linear.R`,
`round2-engine.R`). Today each cell runs its own pass over the rows and its
own `.svy_onestage()` call, so the cost is n x cells.

Step table of the best Taylor route (engine + C sums + stored codes),
`34-cell-steps.R`, `round2-cell-steps.csv`. Each step is timed alone with
its inputs made before the timing, 25 runs:

| step | means_tay ms | means_tay_g24 ms |
|---|---:|---:|
| checks and tidy-select | 1.2 | 1.5 |
| `.apply_domain()` | 0.3 | 0.3 |
| group ids and the level check | 0 | 9.9 |
| strata and PSU codes (stored) | 0.0 | 0.0 |
| PSU frame | 2.4 | 2.1 |
| rows and subsets | 1.9 | 1.8 |
| cell sums, C | 1.9 | 0.7 |
| influence values | 0.9 | 0.8 |
| PSU x cell totals, C (`group_sums` on a key made in R) | 1.1 | 1.6 |
| one-stage variance | 1.3 | 3.5 |
| SRS variance, C sums | 3.7 | 2.4 |
| sum of the engine steps | 14.7 | 24.6 |
| the engine alone, timed whole | 14.3 | 14.4 |
| the whole call | 17.6 | 33.2 |

The steps add up to the engine time. The 3.3 ms between the engine and the
whole ungrouped call is the result tibble, the metadata and the call
overhead. Grouped, the group ids (9.9 ms, vctrs ids of 2 columns plus the
level check) are the largest step. Stored codes do not cover them, because
the group columns change from call to call.

The 3 hotspots and the ideas on each (today's code counts as one):

1. Strata and PSU codes: vctrs codes (today); an integer fast path with
   `tabulate()` (`18-codes.R`: 14.0 against 8.8 ms, slower); codes stored on
   the design. At the floor: the stored codes cost 0.001 ms per call. The
   cost moves to the build (+9.3 ms, 12 MB).
2. PSU x cell totals: one `.svy_onestage()` per cell (today); one padded
   `rowsum()` (plain R); the C dense pass on a key made in R (1.1 ms); third
   idea, the key made inside the C loop (`psu_cell_sums`): 0.29 ms ungrouped,
   0.33 ms with 24 cells, identical results. At the floor: 0.29 ms is two
   reads of n-length vectors (0.16 ms each).
3. SRS variance: per-cell sums (today); one `rowsum()`; the C dense sums of
   the squares (3.7 ms, it makes 3 n-length temporaries); third idea, two C
   passes with no temporaries (`srs_var_cells`): 1.05 ms ungrouped, 0.52 ms
   with 24 cells, max relative difference 0. Within 2x of its floor (about
   0.5 ms, two reads of y, w and the cell id).

With both third ideas (`round2-cell-steps.csv`, package time from the same
run): means_tay 26.1 -> 13.1 ms / 15.9 MB, means_tay_g24 446 -> 25.7 ms / 31.8
MB, freqs_tay_g4 233 -> 28.8 ms / 31.2 MB. The steps left above 1 ms in
means_tay are the PSU frame (2.4), rows and subsets (1.9), the cell sums
(1.9) and the result build (3.3); each is 1 to 3 passes.

Replicate hotspots: the replicate totals (per-cell `crossprod()` today;
`as.matrix()` plus `rowsum()`; the row-subset `unlist()`; one sparse
`Matrix::crossprod()`; one dense indicator `crossprod()`; the C pass over the
columns in place; the replicate pattern), the copy of the replicate columns
(`as.matrix()`, `unlist()` of the rows, the C pass in place), and the finite
check of the replicate weights (below).

The finite check of the replicate weights (`33-finite-check.R`,
`round2-finite-check.csv`). Its floor is one read of the 1e5 x 80 matrix,
6.4 ms. Each idea raises `surveycore_error_repweights_nonfinite` on a design
with one `NA` replicate weight.

| idea | code | check alone ms | means_rep ms | means_rep_g24 ms |
|---|---|---:|---:|---:|
| `sum()` of each column, then a full scan on a failure (today) | R | 26.4 | 87.4 | 71.7 |
| `min()` and `max()` of each column | R | 33.7 | 85.2 | 72.8 |
| one C pass, the package check on a failure (`all_finite_cols`) | C | 11.3 | 69.1 | 62.3 |
| the check inside the C totals pass (`rep_cell_sums_chk`) | C | +3.6 on the totals pass (41.7 -> 45.4) | 61.1 | 67.8 |

The means columns use the engine with the general C totals. Package times
in the same run: 82 to 110 ms (means_rep), 1,210 to 1,241 ms
(means_rep_g24). The plain-R idea is slower than today: `min()` and `max()`
read each column twice. The C pass is 1.8x its floor. The fused check costs
3.6 ms, because the totals pass reads every value anyway. The fused check
moves the error: it runs after the argument checks, so a call with bad
replicate weights and a second bad argument raises the other error first.
The g24 medians differ by 5 ms between the C ideas, inside the run-to-run
spread.

Ratios keep their order of errors: the zero-denominator abort comes after
the variance step, so a lonely-PSU abort still fires first.

Stop rule: condition 2, with today's code as one idea. Codes and the PSU x
cell totals are at their floor, the SRS variance and the finite check are
within 2x of theirs.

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

Step shares of the best replicate route on quantiles_rep_g4 (engine +
pattern + C sums + pattern rank, `34-cell-steps.R`, Rprof by.self over 30
calls, `round2-cell-steps-quantiles_rep_g4.txt`). The median was 132.5 ms in
this run (108.6 ms in the first pass). The ms column is the share times that
median:

| step | share | ms |
|---|---:|---:|
| per-cell replicate rank (`pr_cell_ranks()`), total time | 56% | 74 |
| inside it: the Gram `crossprod()` (self time) | 28% | 37 |
| inside it: `backsolve()` (total time) | 9% | 12 |
| `pr_pattern_cell_sums()` (self time) | 8% | 11 |
| C calls (`.Call`, self time) | 10% | 13 |
| `rowsum()` and `as.matrix()` (total time) | 14% | 19 |
| `order()` and `pr_wtd_qs_sorted()` (total time) | 6% | 8 |

The rank is the step left. Its 3 ideas (one `rowsum(W * W)`, the C long
double pass, the pattern) are in the list above, and the pattern one is in
this route. The Gram product is R x R per cell from 20 spread rows; no
fourth idea was tried.

Stop rule: condition 2.

### get_corr()

Patches in `round2-patches.R` (`16-corr-glm-anova.R`):

- `.degf()` without the copy of every column of the domain rows: 180 to 122
  ms.
- `.vcov_pair_taylor()` on PSU totals: 122 to 88 ms; grouped 492 to 211 ms.
- `.vcov_pair_replicate()` with one product for all replicates: 1,076 to
  427 ms; with the C kernel 182 ms; with the pattern 71 ms.

Profile after these patches (`29-profile-pass2.R`,
`round2-pass2-profile-corr_*.txt`):

- corr_tay: the pair variance `.vcov_pair_taylor()` 74% (`rowsum()` 26%,
  the PSU sum matrix 22%, `.svy_onestage()` 12%), `.build_cluster_matrices()`
  10%, `.degf()` 8%.
- corr_tay_g4: the pair variance 63%, `.build_group_cells()` 20%
  (`[.data.frame` and `anyDuplicated()`), the PSU frame 16% (built again for
  each pair and cell).
- corr_rep with C: the per-pair C product 83%.
- corr_rep with the pattern: `.vcov_pair_replicate()` 70% (`rowsum()` 30%),
  the finite check 20%.

Second-pass ideas (`30-corr-engine.R`, `round2-corr.R`,
`round2-corr-engine.csv`). Each step adds to the one before; package times
from the same run. Max relative difference 1.8e-14 or less.

| step | corr_tay ms / MB | corr_tay_g4 ms / MB |
|---|---|---|
| package | 141 / 266 | 436 / 637 |
| previous best (degf + PSU pair variance) | 65.3 / 96 | 149 / 172 |
| + group cells from vectors, no data-frame row subset | 62.1 / 100 | 129 / 169 |
| + engine: all pairs and cells from keyed sums, one `.svy_onestage()`, plain R | 122 / 179 | 188 / 196 |
| + the engine's sums in C | 82.4 / 146 | 90.2 / 164 |
| + stored codes (cluster matrices and degf) | 72.9 / 139 | 78.8 / 156 |

| step | corr_rep ms / MB | corr_rep_g4 ms / MB |
|---|---|---|
| package | 1,494 / 1,980 | 5,710 / 7,943 |
| general: previous best (C product per pair) | 163 / 58 | 237 / 103 |
| general: + all pairs from one C call (ungrouped only) and the group cells | 140 / 94 | 220 / 100 |
| general: + `.degf()` rank without the matrix copy | 144 / 94 | 222 / 100 |
| pattern: previous best (per pair) | 68.5 / 112 | 156 / 215 |
| pattern: + engine, plain R | 102 / 155 | 146 / 173 |
| pattern: + `.degf()` rank | 103 / 155 | 142 / 173 |
| pattern: + the engine's sums in C | 83.1 / 134 | 98.3 / 149 |

The engine wins on grouped calls and loses on ungrouped ones. Ungrouped,
the per-pair route on PSU totals is already a few passes per pair. The
engine adds n x 3 influence matrices per pair. Its profile
(`round2-pass2-best-profile-corr_tay.txt`, engine + C, 77 ms): `cbind()`
23%, the engine's own arithmetic on n-length vectors 23%, the C sums 14%, the
PSU x cell totals 14%, `.build_cluster_matrices()` 8%. In plain R the
engine is slower in every case but the grouped pattern case.

The best route per case: corr_tay 62 ms (per pair, plain R); corr_tay_g4 79
ms (engine + C + stored codes), 129 ms in plain R; corr_rep 68.5 ms (pattern,
per pair), 140 ms general (C); corr_rep_g4 98 ms (pattern + engine + C), 220
ms general.

Ideas per hotspot (today's code counts as one):

1. Taylor pair variance: per pair on the rows (today); per pair on PSU
   totals (first pass); the engine in plain R; the engine with C sums.
2. Group cells: `[.data.frame` and `anyDuplicated()` (today); vectors with
   no row subset; third pass, the cells from the factor codes with no hash
   (`pr_build_group_cells_codes()`: a mixed-radix key of the codes, one
   `split()`). See the table below.
3. PSU frame and codes: built per pair and cell (today); built once in the
   engine; stored on the design (-10 ms).
4. Replicate products: per pair (today); one product for all replicates,
   C, pattern (first pass); all pairs in one C call; the engine by pattern.

Third pass, the group cells (`37-corr-cells3.R`, `round2-corr-cells3.csv`).
All three give an identical list for 1 and 2 group columns, with and
without `NA` group values, with `na.rm` TRUE and FALSE (8 cases).

| group cells, the step alone | ms | MB |
|---|---:|---:|
| `.build_group_cells()`, 4 cells (today) | 28.9 | 9.9 |
| vectors, no row subset | 3.5 | 6.7 |
| factor codes, no hash | 6.8 | 4.6 |
| `.build_group_cells()`, 24 cells (today) | 32.3 | 11.4 |
| vectors, no row subset | 6.5 | 9.4 |
| factor codes, no hash | 11.5 | 6.5 |

Whole calls (package in the same run: corr_tay_g4 559 ms, corr_rep_g4 6,224
ms): per pair, plain R, 156 ms with vectors and 172 ms with codes
(corr_tay_g4), 1,032 and 1,076 ms (corr_rep_g4, general replicate); the
engine with C sums, 110 and 115 ms (Taylor), 119 and 123 ms (pattern). The
codes idea uses less memory and is slower: the `split()` and the key take
more time than one vctrs hash of a factor. The vectors idea stays the best.
It is one hash pass plus the row lists, 3.5 ms; the floor of the step is one
pass over the group column plus the row lists, about 1 ms.

Stop rule: condition 1 is not met (corr_tay is 5.6x its floor, corr_tay_g4
5.3x, corr_rep 4.6x). Condition 2 is met for the pair variance, the PSU
frame, the replicate products and the group cells (3 ideas each).

### survey_glm() and get_diffs()

Patches: `.degf()` column-only; the score matrix on PSU totals; the fit on
the formula columns only (no copy of the 89 columns); the gaussian replicate
fits from the normal equations of one product of the column products (a
`chol()` per replicate, with a fallback for negative weights or a failed
`chol()`); the C product; the pattern. Replicate GLM: 3,704 to 1,273 ms
(plain R), 1,102 ms (C), 559 ms (pattern).

Correction to the first pass. `patch_ns()` swapped functions in the
namespace only. A top-level call `survey_glm(...)` or `get_corr(...)`
finds the exported copy in the attached package, so the `survey_glm()`
swap (the fit on the formula columns) did not reach the glm_tay and glm_rep
cases. It did reach `get_diffs()` and `get_anova()`, which call
`survey_glm()` from inside the package. The first-pass glm rows (283 ms
Taylor, 559 and 1,102 ms replicate) and the `[.data.frame` 19% in their
profile are from that state. `patch_ns()` now swaps both copies, and every
glm and corr number below is from a run after the fix.

Step table of one Taylor call with the first-pass helper patches
(`31-glm-steps.R`, `round2-glm-steps.csv`, each step timed alone):

| step | ms | MB |
|---|---:|---:|
| the whole call, package `survey_glm()` body | 449 | 378 |
| `design@data[domain, ]`, all 89 columns (today) | 58.0 | 136 |
| the formula columns only (`pr_fit_data()`) | 0.32 | 0.06 |
| `.glm_check_predictor_levels()` (its own model frame) | 19.1 | 17.8 |
| `stats::glm()`, of which: | 137 | 124 |
| - `model.frame()` | 15.0 | 16.3 |
| - `model.matrix()` | 4.5 | 9.2 |
| - `glm.fit()` (2 iterations for the gaussian family) | 110 | 93 |
| one weighted QR, `.lm.fit()` | 32.9 | 18.3 |
| `summary(fit)$cov.unscaled` | 20.0 | 17.2 |
| `chol2inv()` of the fit's QR | 0.03 | 0.002 |
| `.glm_score()` | 13.3 | 29.0 |
| `.taylor_var_score_matrix()` on PSU totals | 30.2 | 30.9 |
| `.glm_degrees_of_freedom()` | 4.0 | 4.4 |

The `[.data.frame` share is the row subset of the whole data frame. The
formula columns only take it from 58 ms to 0.32 ms: one read of 4 columns of
the domain rows, so at the floor. A third idea is not needed.

Second-pass ideas (`round2-glm2.R`, `32-glm-pass2.R`,
`round2-glm-pass2.csv` for diffs and anova, `round2-glm-pass2-glm_tay-glm_rep.csv`
for glm). Each step adds to the one before; package times from the same run.
All ideas here are plain R; the general replicate rows use the C product of
the first pass.

- `+cov-qr`: `cov.unscaled` from `chol2inv()` of the fit's own QR, in
  `.glm_vcov_dispatch()` and `.reg_term_test()`. It is the dispersion idea:
  it skips `summary.glm()` and its deviance residuals (`ifelse()` in
  `residuals.glm()`).
- `+one-qr`: for the gaussian identity family, `glm()` runs with
  `maxit = 1`. One IRLS step of `glm.fit()` is one weighted QR and gives
  the solution. The prototype mutes only the "algorithm did not converge"
  warning of that call and sets `iter` and `converged` as a 2-iteration fit
  would. It returns the complete `glm` object.
- `+degf-rank`: the replicate `.degf()` rank without the matrix copy (the
  C or pattern rank), and a memo of `.degf()` for the length of one
  `get_anova()` call.

| step | glm_tay | glm_rep | diffs2_tay | diffs6_tay | diffs2_rep | diffs6_rep |
|---|---:|---:|---:|---:|---:|---:|
| package | 348 | 3,261 | 362 | 390 | 1,410 | 2,347 |
| previous best (fit columns, degf, score on PSU totals, normal equations, C product) | 234 | 1,045 | 230 | 266 | 415 | 715 |
| + cov-qr | 210 | 1,053 | 205 | 258 | 389 | 701 |
| + one-qr | 184 | 980 | 195 | 210 | 359 | 589 |
| + degf-rank | 175 | 986 | 155 | 189 | 347 | 581 |
| pattern, all ideas, plain-R sums | | 375 | | | 272 | 346 |
| pattern, all ideas, C product sums | | 248 | | | 228 | 262 |

Max relative difference: 0 for Taylor, 4.5e-14 general replicate, 4.0e-13
pattern. MB: glm_tay 185, glm_rep 403 general and 168 pattern, diffs6_tay
178, diffs6_rep 203 general and 168 pattern.

The glm_tay +one-qr step in the first (unfixed) run of `32-glm-pass2.R`
showed no gain, because the swap did not reach the case.

What is left in the best Taylor route (`35-best-profile.R`,
`round2-pass2-best-profile-glm_tay.txt`, 189 ms median in that run):
`stats::glm()` 37% (`glm.fit()` 26%, `model.frame()` 17% with `na.omit` 12%),
the variance step 29% (`.taylor_var_score_matrix()` 24%, of which the PSU
frame 9%), the `survey_glm_fit` constructor and its validator 19%, the
predictor-level check 8% (its own model frame), `model.matrix()` 8%. In the
pattern route (238 ms): the replicate vcov 29%, `as.numeric()` 23%, the C
sums 18%, `glm.fit()` 20%.

`get_diffs()` (`29-profile-pass2.R`, `round2-pass2-profile-diffs*.txt`): its
hotspots are the GLM's. `survey_glm()` is 87% of diffs2_tay (`summary.glm()`
29%, `residuals.glm()` 27%, `glm.fit()` 22%, `model.frame()` 15%), 84% of
diffs6_tay and 88% of diffs6_rep with C (replicate vcov 48%, `.degf()` 13%).
The output build and the marginaleffects path are 12 to 16%. So the GLM
ideas are the diffs ideas, and no diffs-only idea was tried.

Ideas per GLM hotspot (today's code counts as one):

1. The fit: `glm.fit()` with 2 iterations (today); one QR in `glm.fit()`
   (`maxit = 1`); `.lm.fit()` alone (32.9 ms, used for the LRT deviance, not
   for the fit, because it returns no `glm` object). The QR floor is about 13
   ms.
2. The variance: `summary.glm()` (today); `chol2inv()` of the QR (at the
   floor, 0.03 ms); the score matrix on PSU totals (first pass). The PSU frame
   inside it would go with stored codes.
3. The data: the whole-frame row subset (today); the formula columns only (at
   the floor). The model frame (15 to 32 ms, built twice: once in the
   predictor check and once in `glm()`) was not tried.

Third pass (`round2-glm3.R`, `38-glm3.R`, `round2-glm3.csv`). Steps, each
timed alone on the Taylor fit:

| step | ms | MB |
|---|---:|---:|
| `survey_glm_fit()` with its arguments ready, validator included | 0.87 | 0.003 |
| the validator alone | 0.43 | 0.03 |
| `term_assign`: `attr(model.matrix(fit), "assign")` (today) | 2.6 | 9.9 |
| `term_assign` from one row of the fit's frame | 0.83 | 0.001 |
| `as.numeric()` of the fitted values and the residuals | 4.6 | 3.1 |
| the predictor-level check on its own model frame (today) | 21.5 | 17.8 |
| the same check on glm's own frame (`pr_levels_ok()`) | 0.48 | 0.8 |
| the model frame inside `glm()` | 17.2 | 17.0 |
| `.build_cluster_matrices()`, no stored codes | 11.6 | 12.0 |
| the PSU frame from them (`pr_psu_frame()`) | 1.5 | 2.4 |

- The constructor and its validator cost 1.3 ms. The 19% share in the
  profile is the constructor's arguments, which R evaluates inside the
  call: the model matrix built again for `term_assign` and the
  `as.numeric()` copies. Timed alone they are 7 ms (4% of the call); the
  rest of the share is not reproduced by the steps and is most likely
  garbage collection counted at that point. Ideas: today; `term_assign` from
  one row (2.6 -> 0.83 ms, identical); the constructor itself is at its
  floor, so no third idea.
- The model frame built twice. Ideas: today; the check on glm's own frame
  after the fit (`check-on-fit-frame`): 21.5 -> 0.48 ms. When `glm()`
  fails, or a predictor has fewer than 2 levels on its frame, the package
  check runs and raises `surveycore_error_predictor_one_level` with its own
  message (tested on a one-level factor with 2 declared levels and on a
  one-level character column; both give the class). Order change: on a
  factor with 2 declared levels and 1 present, `glm.fit()` runs before the
  abort, so a `glm.fit()` warning could come first. Third idea: the frame
  that is left is `glm()`'s own (17.2 ms); it holds `na.omit()` and the
  terms, and no idea was tried on it.
- The PSU frame inside `.taylor_var_score_matrix()` costs 13.1 ms per call
  without stored codes (cluster matrices 11.6 ms, PSU frame 1.5 ms). Stored
  codes take the 11.6 ms to 0.

Whole calls, package in the same run (glm_tay 417, glm_rep 3,740, diffs6_tay
360, diffs6_rep 2,355 ms). The machine ran slower in this run: the
second-pass best of glm_tay took 228 ms here and 175 ms in the second pass.

| step | glm_tay | glm_rep | diffs6_tay | diffs6_rep |
|---|---:|---:|---:|---:|
| plain R: second-pass best | 228 | 1,255 | 219 | 863 |
| plain R: + check on fit frame | 189 | 1,212 | 217 | 882 |
| plain R: + assign from one row | 211 | 1,199 | 197 | 826 |
| C: second-pass best | | 1,284 | | 706 |
| C: + check on fit frame | | 1,194 | | 657 |
| C: + assign from one row | | 1,186 | | 694 |

The check on the fit frame saves 21 ms per call by the step table; the
whole-call medians move by -39 to +19 ms around that, inside the spread of
this run. MB fall by 15 to 25 per call (glm_tay 184 -> 159).

Stop rule: condition 1 is not met (glm_tay is 5.8x its floor, glm_rep 5.0x
with the pattern, diffs6_tay 7.6x, diffs6_rep 5.8x). Condition 2 is met for
the fit, the variance and the data subset, for both `survey_glm()` and
`get_diffs()`. The constructor is at its floor (1.3 ms). The model frames
have 2 ideas: the second frame is gone, and the one left (`glm()`'s, 17 ms)
had none.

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

After the first-pass patches (`29-profile-pass2.R`): anova_tay
`.reg_term_test()` 58%, the refits 42%; anova_rep with C, the refits 62%,
`.reg_term_test()` 38%, `.degf()` 16%.

`.reg_term_test()` step by step (`36-reg-term-steps.R`,
`round2-reg-term-steps.csv`): one LRT call, Taylor, testing `g2`, each step
timed alone.

| step | ms | MB |
|---|---:|---:|
| the whole call, package | 250 | 210 |
| the two deviance refits, `glm.fit()` (today) | 153 | 170 |
| the two deviance refits, one weighted QR each | 40.1 | 27.5 |
| `summary(fit)$cov.unscaled` | 13.8 | 15.7 |
| `chol2inv()` of the fit's QR | 0.02 | 0.002 |
| `model.response()` and `model.matrix()`, both fits | 3.1 | 16.8 |
| `.lrt_weight_divisor()` | 1.1 | 1.9 |
| eigenvalues and saddlepoint p-value | 0.4 | 0.04 |
| `rownames(model.frame())`, both fits | 0.04 | 0 |
| the whole call with the one-QR deviance and `chol2inv()` | 61.4 | 61.6 |

The p-value of the best route matches the package (relative difference 0
on this term). The top 3 hotspots inside `.reg_term_test()` are the deviance
refits (61%), `summary.glm()` (6%) and the model matrices (1%). Ideas:

1. Deviance refits: `glm.fit()` (today); a memo that refits each deviance
   once per `get_anova()` call (first pass); one weighted QR (153 -> 40 ms).
   The floor is two QRs, about 26 ms, so 40 ms is 1.5x.
2. `cov.unscaled`: `summary.glm()` (today); `chol2inv()` of the QR (0.02
   ms, at the floor).
3. The model matrices: 3.1 ms. The row names: 0.04 ms. Neither is worth an
   idea. The `+row-ids` step (`pr_row_ids()`, the row ids without
   `rownames()`) measured 843 -> 658 ms on anova_tay and 1,148 -> 999 ms on
   anova_rep. Its step costs 0.04 ms, so that change is run-to-run spread,
   not the idea.

The reduced refits:

- Reduced fits without the variance where the test does not read it: the
  package does this already. `.anova_sequential()` refits the last reduced
  model with `variance = FALSE`. Every other reduced model becomes the next
  full model, and the next test reads its `@vcov`.
- Reduced models from the full model matrix by dropping columns: the
  second-pass bound was about 94 ms per refit. Built in the third pass
  (below).

Second-pass results (`32-glm-pass2.R`, package times from the same run):

| step | anova_tay ms / MB | anova_rep ms / MB |
|---|---|---|
| package | 1,602 / 1,780 | 4,551 / 4,368 |
| previous best (all patches + C + one-QR deviance) | 1,179 / 573 | 1,688 / 935 |
| + cov-qr | 1,147 / 493 | 1,673 / 855 |
| + one-qr fits | 910 / 405 | 1,390 / 767 |
| + degf-rank and degf memo | 843 / 397 | 1,148 / 398 |
| + row ids (run-to-run spread, above) | 658 / 394 | 999 / 396 |
| pattern, all ideas, plain-R sums | | 890 / 475 |
| pattern, all ideas, C product sums | | 793 / 372 |

Max relative difference 2.2e-11 in every row (the one-QR LRT deviance). The
fair best for anova_tay is 658 to 843 ms; the spread of one run is that
wide.

Third pass: the reduced refits (`round2-glm3.R`, `39-anova-refits.R`,
`41-anova-rerun.R`, `round2-anova-refits.csv`, `round2-anova-rerun-*.csv`).

- `drop-columns`: the reduced model from the full fit. The kept columns of
  the full model matrix, the full model frame without the dropped columns
  (`drop.terms()` for the terms), and `glm.fit()` on them (one QR for the
  gaussian family). The `glm` object is put together as `stats::glm()`
  does, then `survey_glm()` runs with that fit in place of its model frame
  and `glm()` call. Every other step is the package's: the input checks,
  the predictor check (on the fit's frame), the variance, the degrees of
  freedom and the constructor. The route runs only when `na.action` is the
  default `na.omit`, the design is Taylor or replicate, every term is a main
  effect, and the dropped term removes no `NA` rows of its own. Otherwise the
  package refit runs.
- `light-last`: the last reduced model (refit with `variance = FALSE`) is
  read by the LRT only for its fit, weights, family and deviance. It is
  built straight from the drop-columns fit with `survey_glm_fit()`, with
  the full model's weights and degrees of freedom (the same rows give the
  same values). It is not used when the reduced degrees of freedom would
  raise `surveycore_warning_insufficient_df`.
- `dev-one-qr`: the LRT deviances of every nested model from one QR of the
  full weighted model matrix in term order (tail sums of the squared
  effects). Negative: anova_tay 508 -> 787 ms. The profile
  (`round2-anova-dev-one-qr-profile.txt`) gives `c()` 44% of the call: the
  copies made for the exact check that a reduced matrix is the first k
  columns cost more than the QRs they save. It is left out of every best
  route below.

The `NA` rule, tested on 4,000 rows: when `g2` has `NA` rows of its own,
the package refit runs (fallback counter 1) and the LRT aborts with
`surveycore_error_n_mismatch`, as in the package. When the same rows are
`NA` in the response too, the drop-columns route runs for all 3 refits (2
drop, 1 light, 0 fallbacks), and the result matches the package (max
relative difference 0).

One refit alone (Taylor, drop `g2`, best second-pass helpers):

| refit | ms | MB |
|---|---:|---:|
| with the variance, package path | 175 | 122 |
| with the variance, drop-columns | 122 | 121 |
| without the variance, package path | 131 | 81 |
| without the variance, drop-columns | 82 | 85 |
| without the variance, light-last | 62 | 75 |

Whole calls, each step on top of the one before (package in the same run:
anova_tay 1,751 ms, anova_rep 4,653 ms; max relative difference 2.2e-11):

| step | anova_tay ms / MB | anova_rep plain R ms / MB | anova_rep C ms / MB |
|---|---|---|---|
| best so far (second pass + check on fit frame + assign) | 769 / 369 | 1,675 / 861 | 1,135 / 371 |
| + drop-columns | 540 / 354 | 1,261 / 845 | 963 / 356 |
| + light-last | 508 / 349 | 1,304 / 840 | 942 / 350 |
| + dev-one-qr (negative) | 787 / 420 | 1,473 / 912 | 1,110 / 422 |

Without dev-one-qr (`41-anova-rerun.R`, package 1,599 to 1,606 and 4,237 to
4,274 ms in the same run): anova_tay 473 ms / 349 MB in plain R; anova_rep
1,212 ms / 841 MB in plain R, 754 ms / 430 MB with the stored pattern and
plain-R sums, 613 ms / 327 MB with the stored pattern and C sums.

Ideas on the refits: the variance skip of the last refit (in the package);
drop-columns; light-last. dev-one-qr is a fourth, on the deviances, and
negative.

Stop rule: condition 1 is not met (anova_tay is 6.8x its floor in plain R,
anova_rep 6.1x with the pattern and C, 2.4x general with C). Condition 2 is
met: the deviance refits and `cov.unscaled` inside `.reg_term_test()` have 3
and 2 ideas (the second at its floor), the third hotspot inside it is too
small for an idea, and the reduced refits have 3.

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
| 11 | One QR for the gaussian GLM fit (`glm()` with `maxit = 1`, complete `glm` object) | anova_tay 1,147 -> 910 ms; diffs6_rep 701 -> 589 ms; glm_tay 210 -> 184 ms | `glm.R` | no |
| 12 | `get_corr()` engine for all pairs and cells, with C sums | corr_rep_g4 (pattern) 142 -> 98 ms; corr_tay_g4 129 -> 90 ms; slower ungrouped (62 -> 82 ms) and in plain R | `analysis-corr.R`, `variance-taylor.R`, `variance-replicate.R` | no |
| 13 | Replicate `.degf()` rank without the copy, plus a memo inside one `get_anova()` call | anova_rep 1,390 -> 1,148 ms; diffs2_tay 195 -> 155 ms (within run spread); glm_rep no change | `analysis-helpers.R`, `glm-anova.R` | no |
| 14 | `cov.unscaled` from `chol2inv()` of the fit's QR | the step: 13.8 -> 0.02 ms per call; glm_tay 234 -> 210 ms; diffs2_tay 230 -> 205 ms | `glm.R`, `glm-anova.R` | no |
| 15 | Group cells from vectors, no data-frame row subset | corr_tay_g4 149 -> 129 ms | `analysis-corr.R` | no |
| 16 | The finite check inside the C totals pass | means_rep 69.1 -> 61.1 ms (against the C pre-check); the check costs 3.6 ms; it moves the error after the argument checks | with idea 3 | yes |
| 17 | PSU key and SRS variance in C | PSU x cell totals 1.08 -> 0.29 ms; SRS variance 3.75 -> 1.05 ms; means_tay best 13.1 ms | with idea 3 | yes |
| 18 | Reduced LRT fits from the full model matrix and frame (drop-columns), with the light last model | anova_tay 769 -> 508 ms; anova_rep 1,135 -> 942 ms (C); one refit 175 -> 122 ms | `glm-anova.R`, `glm.R` | no |
| 19 | Integer codes by `tabulate()` | negative: 14.0 ms against 8.8 ms | none: do not use | no |
| 20 | `min()` and `max()` finite check, plain R | negative: 33.7 ms against 26.4 ms | none: do not use | no |
| 21 | Predictor-level check on glm's own frame | the step 21.5 -> 0.48 ms; glm_tay 228 -> 189 ms | `glm.R` | no |
| 22 | `term_assign` from one row of the fit's frame | the step 2.6 -> 0.83 ms | `glm.R` | no |
| 23 | Replicate pattern found in each call (not stored), plain R | glm_rep 1,216 -> 632 ms; corr_rep_g4 866 -> 406 ms; negative for means_rep (108 -> 245 ms) | as idea 2, without the stored property | no |
| 24 | Group cells from factor codes, no hash | negative: 6.8 ms against 3.5 ms (vectors) | none | no |
| 25 | All LRT deviances from one QR in term order | negative: anova_tay 508 -> 787 ms (the identity copies) | none as built | no |

Rows 1 to 10 are first-pass numbers. Their glm_tay and glm_rep numbers are
from before the swap fix (see `survey_glm()` above), so they leave out the
fit on the formula columns. Rows 11 to 20 are from the second pass, rows 21
to 25 from the third.

## Costs to weigh

### C code

- The kernels are 317 lines of C in `round2_kernels.c`, called with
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
  replicate columns. Without storage, each call can run the check itself:
  206 ms in plain R in the third-pass run. See "Plain R, nothing stored on
  the design" for which functions still gain.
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
- Third pass: `37-corr-cells3.R`, `38-glm3.R`, `39-anova-refits.R`,
  `40-plain-best.R` (`ROUND2_NO_C=1` inside: the C kernels are not
  loaded), `41-anova-rerun.R`. Prototype code: `round2-glm3.R` and
  `pr_build_group_cells_codes()` in `round2-corr.R`.
- Second pass: `29-profile-pass2.R` (profiles after the first-pass
  patches), `30-corr-engine.R`, `31-glm-steps.R`, `32-glm-pass2.R`
  (`ROUND2_CASES=glm_tay,glm_rep` reruns the glm cases), `33-finite-check.R`,
  `34-cell-steps.R`, `35-best-profile.R`, `36-reg-term-steps.R`. Prototype
  code: `round2-corr.R`, `round2-glm2.R`. `ROUND2_ROWS=20000 ROUND2_ITER=2`
  makes a dry run that writes no result file.
- `round2-setup.R`, `round2-engine.R`, `round2-means.R`, `round2-freqs.R`,
  `round2-linear.R`, `round2-quantiles.R`, `round2-patches.R`,
  `round2-pattern.R`: the prototype code. `round2-quick.R`: the
  correctness pass at 20,000 rows.
- Build the kernels with `R CMD SHLIB round2_kernels.c` in
  `bench/prototypes/`. The `.dll` and `.o` are not committed.
