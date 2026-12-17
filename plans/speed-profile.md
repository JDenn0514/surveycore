# Speed profile of surveycore

**Status:** done. The eight steps of "Recommended order of work" are merged
into `develop` (2026-12-16). The investigation sections below are as first
written; the tables have an "after ms" column, and "Results after the speed
work" gives the outcome. The scripts and raw results are in `bench/`.

## Results after the speed work

The steps shipped as #549 (step 1), #563 (2), #551 (3), #550 (4), #552 (5),
#558 (6), #559 (7) and #556 (8). Follow-ups: #553, #554, #557, #560, #561,
#562 and #564. The "after ms" columns are `develop` at `eaab325b`.

- Taylor analysis calls on `nhanes_2017` and `gss_2024` are 3 to 16 times
  faster. In the first profile each was 1.0 to 3.7 times slower than
  `survey`. Now every analysis function in the real-data table takes 0.1 to
  0.7 of `survey`'s time.
- Replicate `survey_glm()` is 4.5 to 5.7 times faster. The replicate
  `get_anova()` LRT went from 4,477 ms to 401 ms (11 times faster).
- A 1e6-row Taylor `get_means()` takes 515 ms. Hotspot 1 estimated about
  0.3 s.
- Replicate `get_means()` and `get_freqs()`, the constructors and the
  two-phase `get_means()` are unchanged within noise. No step targeted them.

How the "after" numbers were measured:

- `bench::mark()` with exactly 25 runs per case (#555). The first profile
  used 3 to 20 runs, so its columns and the "after" column differ in method.
- For like-for-like speed-ups, `b5c3d464` (before the speed PRs) and
  `eaab325b` ran again with 25 runs each, the two builds in turn. The
  speed-ups in this section come from that rerun. It is in
  `bench/results/final-real-data.csv` and `bench/results/final-scaling.csv`.
  The "after" scaling run did not time `survey` again; its `survey` times
  are from the "before" run.
- Replicate `get_freqs()` at 1e5 rows is not stable on this machine. The
  scaling run gave 220 ms before and 388 ms after. Four reruns, alternating
  the two builds, gave 372 to 398 ms on both.
- The "before" scaling run held the job lock for about 1 h 40 min. After 90
  minutes another session's jobs removed the lock as stale and ran at the
  same time: two package installs and three short scripts, from about 18:20
  to 18:43 on 2026-12-16. They overlapped the last 2.5e5-row replicate cases
  of the "before" run and all of the "after" scaling run. Those times may
  be high. The real-data run, the `06-anova-replicate.R` runs and the
  `get_freqs()` reruns ran with no other R job.

## Summary

surveycore spends most of its analysis time turning numeric strata and PSU
ids into factors. `interaction()`, `tapply()`, `factor()` and `paste()` call
`as.character()` on every row, on every analysis call. On `nhanes_2017` this is
68% of one `get_means()` call. A plain-R patch that makes integer codes with
`match(unique())` and computes all strata in one `rowsum()` makes the Taylor
analysis functions 4 to 11 times faster on `nhanes_2017`. Every estimate and
standard error stays the same to 4e-14.

The next four hotspots are on replicate designs and GLMs. All five have a
plain-R fix. The measurements do not support compiled code. A C++ kernel was
1.2 times faster than the plain-R kernel, because the cost is in grouping,
and `vctrs`, which is already installed with dplyr and tibble, groups 1e6 rows
in 35 ms. Rust and polars add more build and CRAN risk than C++ for the same
or less gain.

## Method

- Machine: Windows 11, 16 logical cores, 14.7 GB RAM, R 4.6.1, `survey` 4.5.
- Code: `develop` at `65542f1b`, installed byte-compiled into a temporary
  library (`R CMD INSTALL`), so the timings match an installed package.
- Every R job ran under `.claude/scripts/r-job-lock.sh`. Before #567, the
  lock was removed as stale after 90 minutes, even while its holder still
  ran. So the lock kept other R jobs out for the first 90 minutes of a run
  only. "Results after the speed work" lists the one run that this affected.
- Timings are `bench::mark()` medians, with at least 3 runs (20 at most).
  Memory is `bench::mark()`'s `mem_alloc`, the total allocated during one call.
- Profiles are `Rprof()` at 2 ms. On this machine `Rprof()` sampled only 20%
  to 40% of the wall time, so the report uses the profile shares, not the
  profile seconds.
- Real-data designs: `gss_2024` (3,309 rows, `vpsu`/`vstrat`/`wtssps`) and
  `nhanes_2017` (9,254 rows, `sdmvpsu`/`sdmvstra`/`wtint2yr`; `wtmec2yr` has
  550 zero weights, which `as_survey()` refuses). Replicate designs use 80
  bootstrap replicate weights that `survey::as.svrepdesign()` made, so both
  packages read the same columns.
- Synthetic designs: `make_big()` in `bench/setup.R` — 300 strata, 10 PSUs
  per stratum, 2% missing `y1`, and 80 replicate weights when asked.
- `options(survey.lonely.psu = "adjust")` unless a table says otherwise.
  This option matters: "adjust" costs 3 to 4 times more than "remove" in the
  current kernel (see hotspot 1).

The agreement check in `bench/01-real-data.R` confirms that both packages
compute the same numbers before the timings are compared:

| case | max estimate difference | max SE difference |
| --- | --- | --- |
| means, nhanes, Taylor | 0 | 0 |
| means, nhanes, 80 replicates | 0 | 3.6e-14 |
| means by race, nhanes | 1.4e-14 | 6.7e-16 |
| totals, nhanes | 0 | 0 |
| ratios, nhanes | 0 | 1.7e-18 |

## Functions on real data

Median time per call. "Ratio" is surveycore time divided by `survey` time;
below 1 means surveycore is faster. Full table:
`bench/results/real-data.csv`.

| function | case | rows | surveycore ms | survey ms | ratio | after ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `as_survey()` | gss | 3,309 | 5.0 | 30.9 | 0.16 | 6.6 |
| `as_survey()` | nhanes | 9,254 | 4.8 | 86.8 | 0.06 | 5.0 |
| `as_survey_replicate()` | nhanes, 80 reps | 9,254 | 21.8 | 106 | 0.21 | 18.4 |
| `as_survey_twophase()` | nhanes | 9,254 | 26.9 | 3,500 | 0.01 | 30.4 |
| `get_means()` | nhanes | 9,254 | 70.2 | 30.8 | 2.28 | 8.6 |
| `get_means()` | gss | 3,309 | 33.6 | 26.2 | 1.29 | 3.3 |
| `get_means()` | nhanes by race (6 cells) | 9,254 | 85.1 | 82.1 | 1.04 | 19.6 |
| `get_means()` | nhanes by race x gender (12) | 9,254 | 127 | 108 | 1.18 | 29.0 |
| `get_totals()` | nhanes | 9,254 | 69.2 | 31.0 | 2.23 | 7.4 |
| `get_freqs()` | nhanes race (6 levels) | 9,254 | 73.0 | 35.8 | 2.04 | 13.4 |
| `get_freqs()` | gss partyid (8 levels) | 3,309 | 37.9 | 29.9 | 1.27 | 6.6 |
| `get_freqs()` | nhanes race by gender | 9,254 | 91.0 | 57.7 | 1.58 | 26.0 |
| `get_quantiles()` | nhanes, 3 probs | 9,254 | 257 | 104 | 2.47 | 21.4 |
| `get_ratios()` | nhanes | 9,254 | 140 | 60.4 | 2.31 | 18.3 |
| `get_corr()` | nhanes, 3 vars | 9,254 | 263 | 70.1 | 3.75 | 18.9 |
| `get_diffs()` | nhanes, 2 groups (vs `svyttest()`) | 9,254 | 127 | 43.3 | 2.93 | 40.0 |
| `get_diffs()` | nhanes, 6 groups (vs `svyglm()`) | 9,254 | 114 | 49.4 | 2.32 | 40.1 |
| `survey_glm()` | gaussian, 3 terms | 6,302 | 104 | 47.0 | 2.20 | 27.3 |
| `survey_glm()` | quasibinomial, 3 terms | 6,302 | 119 | 63.3 | 1.88 | 45.2 |
| `get_anova()` | LRT, 3 terms | 6,302 | 577 | 249 | 2.32 | 126 |
| `get_anova()` | Wald, 3 terms | 6,302 | 188 | 122 | 1.54 | 49.9 |
| `get_means()` | nhanes, 80 reps | 9,254 | 16.4 | 81.6 | 0.20 | 14.1 |
| `get_means()` | nhanes, 80 reps, by race | 9,254 | 48.3 | 232 | 0.21 | 37.3 |
| `get_freqs()` | nhanes, 80 reps | 9,254 | 28.6 | 40.6 | 0.71 | 25.9 |
| `get_quantiles()` | nhanes, 80 reps | 9,254 | 156 | 115 | 1.37 | 66.3 |
| `survey_glm()` | gaussian, 80 reps | 9,254 | 868 | 562 | 1.55 | 215 |
| `survey_glm()` | gaussian, 80 reps, complete cases | 6,302 | 1,183 | 443 | 2.67 | 197 |
| `get_anova()` | LRT, 80 reps, 3 terms | 6,302 | 4,769 | 1,798 | 2.65 | 401 |
| `get_anova()` | Wald, 80 reps, 3 terms | 6,302 | 1,716 | 951 | 1.80 | 280 |
| `get_means()` | two-phase, nhanes | 9,254 | 203 | 3,330 | 0.06 | 207 |
| `get_means()` | collection of 2 nhanes designs | 18,508 | 145 | 57.8 | 2.51 | 16.4 |
| `get_freqs()` | collection of 2 nhanes designs | 18,508 | 151 | 72.7 | 2.08 | 33.1 |

Notes on the table:

- The constructors are 5 to 130 times faster than `survey`, because they
  store the data and defer the work. `survey` builds its cluster and FPC
  structures once, at construction. surveycore builds them again in each
  analysis call (`.cell_context()`), so a single Taylor estimate is about
  2 times slower than `survey`'s.
- `as_survey_collection()` has no `survey` match; the `survey` column times
  a plain `list()`. A collection call costs the sum of its members, so the
  collection code adds nothing worth fixing.
- The replicate `get_means()` and `get_freqs()` are already 1.4 to 5 times
  faster than `survey`. Replicate `get_quantiles()`, `survey_glm()` and
  `get_anova()` are not.

## Scaling

Synthetic designs (`bench/02-scaling.R`). Full table:
`bench/results/scaling.csv`.

| function | design | 1e4 rows sc / sv ms | 1e5 rows sc / sv ms | 1e6 rows sc / sv ms | after ms, 1e4 / 1e5 / 1e6 |
| --- | --- | --- | --- | --- | --- |
| `as_survey()` | Taylor | 4 / 54 | 10 / 361 | 79 / 4,007 | 5.0 / 9.9 / 89.6 |
| `get_means()` | Taylor | 82 / 197 | 285 / 437 | 2,647 / 2,793 | 6.4 / 32.8 / 515 |
| `get_means()` | Taylor, 24 cells | 237 / 3,258 | 1,042 / 4,751 | 8,181 / 10,429 | 47.6 / 445 / 2,486 |
| `get_freqs()` | Taylor, 5 levels | 77 / 167 | 325 / 370 | 3,712 / 2,903 | 13.0 / 63.8 / 677 |
| `get_quantiles()` | Taylor | 225 / 558 | 987 / 1,315 | 10,555 / 11,430 | 21.5 / 155 / 1,850 |
| `get_corr()` | Taylor, 3 vars | 283 / 401 | 946 / 975 | 10,451 / 6,874 | 15.9 / 103 / 1,201 |
| `survey_glm()` | Taylor, 10 coefs | 119 / 208 | 755 / 783 | 6,222 / 5,149 | 31.4 / 418 / 2,583 |

| function | design | 1e4 rows sc / sv ms | 1e5 rows sc / sv ms | 2.5e5 rows sc / sv ms | after ms, 1e4 / 1e5 / 2.5e5 |
| --- | --- | --- | --- | --- | --- |
| `as_survey_replicate()` | 80 reps | 20 / 81 | 49 / 981 | 135 / 2,066 | 17.7 / 44.7 / 85.6 |
| `get_means()` | 80 reps | 16 / 90 | 96 / 960 | 232 / 2,377 | 14.2 / 90.2 / 231 |
| `get_freqs()` | 80 reps | 24 / 40 | 202 / 293 | 556 / 784 | 23.3 / 388 / 680 |
| `get_quantiles()` | 80 reps | 153 / 69 | 1,305 / 435 | 3,100 / 1,117 | 60.9 / 575 / 1,113 |
| `survey_glm()` | 80 reps | 1,723 / 901 | 13,614 / 8,653 | 35,797 / 23,169 | 353 / 3,413 / 8,525 |

- Time grows linearly with rows for every function. One Taylor mean of 1e6
  rows takes 2.6 s and allocates 688 MB. Both packages are slow here, because
  both run the same vendored kernel (`survey:::onestage`).
- With 300 strata, `survey` is slower than surveycore at 1e4 rows. Its
  per-stratum loop costs more when strata are many and small.
- The replicate runs stop at 2.5e5 rows. A 1e6 x 80 matrix is 640 MB per
  copy, and `.cell_context()` makes two copies (`[.data.frame` and
  `as.matrix()`). That is more than this machine can hold next to another
  session's test run.

## Hotspots, ranked

Ranked by gain times reach (how many calls the hotspot slows). The expected
gains are measured where the table says "measured" and estimated otherwise.

### 1. Factor-based grouping in the Taylor variance

**Where:** `.build_cluster_matrices()` (`R/utils.R`), `.svy_onestage()`
(`R/variance-taylor.R`), `.degf_taylor()` (`R/analysis-helpers.R`), and the
two-phase helpers in `R/variance-twophase.R` (`stats::ave()` in the
`group_sum()` closure, and `interaction()` in `.phase2_units()`).

**Cause:** each analysis call converts the strata and PSU columns to factors
several times:

- `interaction(strata, psu, drop = TRUE)` for the nested PSU id;
- `tapply(..., function(ids) length(unique(ids)))` for the PSUs per stratum;
- `tapply(seq_len(n), list(factor(strata)), ...)` in `.svy_onestage()`, which
  then loops over strata in R;
- `tapply(nPSU, as.numeric(strata), ...)` again, for `lonely.psu = "adjust"`
  only;
- `paste(strata, psu)` and `tapply()` in `.degf_taylor()`.

`factor()` on a number calls `as.character()` on every row. At 1e6 rows,
`as.integer(interaction(s, p, drop = TRUE))` alone takes 4.07 s.

Profile shares (`bench/results/profile-*.txt`): `factor()` and
`as.character()` are 83% of `get_means()`, 73% of `get_quantiles()`, 72% of
`get_corr()` and 46% of `survey_glm()` on `nhanes_2017`. Every Taylor function
and the two-phase `get_means()` (`interaction()` 37%) pay this cost.

**Fix:** make dense integer codes once per call and reuse them.
`match(x, unique(x))` hashes doubles without `as.character()`, and
`vctrs::vec_group_id()` is 4 times faster again. Replace the loop over
strata in `.svy_onestage()` with two `rowsum()` calls and one `crossprod()`.

**Measured** (`bench/prototypes/07-patched-end-to-end.R`, which swaps the
three helpers in the loaded namespace and checks every number):

| function | case | before ms | after ms | speed-up | max relative difference |
| --- | --- | ---: | ---: | ---: | ---: |
| `get_means()` | nhanes | 86.2 | 8.0 | 10.8x | 0 |
| `get_means()` | nhanes, 12 cells | 129 | 60.5 | 2.1x | 1.8e-16 |
| `get_freqs()` | nhanes | 93.7 | 11.3 | 8.3x | 2.2e-16 |
| `get_quantiles()` | nhanes | 299 | 37.7 | 7.9x | 0 |
| `get_ratios()` | nhanes | 178 | 21.6 | 8.2x | 0 |
| `get_corr()` | nhanes, 3 vars | 288 | 29.0 | 9.9x | 0 |
| `survey_glm()` | nhanes | 105 | 28.1 | 3.7x | 4.2e-14 |
| `get_means()` | 1e6 rows | 3,237 | 833 | 3.9x | 0 |
| `get_freqs()` | 1e6 rows | 3,624 | 1,186 | 3.1x | 9.7e-16 |
| `survey_glm()` | 1e6 rows | 7,515 | 4,042 | 1.9x | 1.2e-14 |

With `lonely.psu = "remove"` the gains are 3.3x to 10.3x on `nhanes_2017` and
1.3x to 1.7x at 1e6 rows (`bench/results/prototype-end-to-end.csv`).

After the patch, 71% of a 1e6-row `get_means()` is `match(unique())`, run
twice: once in `.build_cluster_matrices()` and once in `.svy_onestage()`.
Codes made once, with `vctrs::vec_group_id()` (35 ms for 1e6 pairs against
144 ms for `match(unique())`), should bring a 1e6-row mean to about 0.3 s
(estimated, 9x faster than now).

The kernel alone (`bench/prototypes/04-recvar-prototype.R`, 2 influence
columns):

| rows | lonely.psu | package ms | plain R ms | collapse ms | C++ ms |
| ---: | --- | ---: | ---: | ---: | ---: |
| 9,254 | adjust | 76.2 | 3.0 | 0.9 | 2.5 |
| 1e5 | adjust | 325 | 18.1 | 4.9 | 15.9 |
| 1e6 | adjust | 2,834 | 182 | 42.9 | 153 |
| 1e6 | remove | 754 | 186 | 43.5 | 154 |

All three versions agree with the package to 2.3e-15 (relative). The C++
kernel is only 1.2 times faster than plain R, because both use the same R
code step for the codes. `collapse` is fastest, because its grouping is in C.

**Limits of the prototype:** it covers one stage and `lonely.psu` "remove",
"adjust" and "certainty". It falls back to the package code for "average",
"fail" and a stratum with fewer observed PSUs than its `sampsize`. A real
change must keep the later-stage recursion in `.svy_multistage()` and the FPC
and lonely-PSU branches.

### 2. Replicate degrees of freedom recomputed with `qr()` on every call

**Where:** `.degf_repweights()` (`R/analysis-helpers.R`), reached from
`.degf()` by `get_quantiles()`, `survey_glm()` and other functions that need
the replicate df.

**Cause:** the df is the column rank of the replicate-weight matrix over the
analysis rows. The code runs `qr()` on the full n x R matrix on each call:
919 ms and 369 MB at 1e5 x 80. It is 59% of replicate `get_quantiles()` and
9% of replicate `survey_glm()`.

**Fix:** the rank of an n x R matrix equals the rank of its R x R
`crossprod()`, which BLAS forms in a few ms. A different route squares the
condition number, so the rank tolerance must be checked against the
`test-degf-replicate.R` cases. A second option is to store the full-sample
rank at construction, which needs a new stored value on the design.

**Expected gain:** replicate `get_quantiles()` about 2 to 2.5 times faster
(estimated from the 59% share). This alone takes it from 3 times slower than
`survey` to close to parity.

### 3. Replicate `survey_glm()` refits with `stats::glm()`

**Where:** `.glm_replicate_vcov()` (`R/glm.R`).

**Cause:** the loop calls `do.call(stats::glm, ...)` once per replicate.
Each call rebuilds the model frame and model matrix from the formula. The
profile shows `glm.fit()` at 64% and `model.frame()` at 17%.

**Fix, in two steps:**

1. Build `X` and `y` once and call `stats::glm.fit()` per replicate, as
   `survey::svyglm()` does. Measured at 1e5 rows x 80 replicates: 13.9 s to
   9.2 s (1.5x), with identical coefficients.
2. For the gaussian family with the identity link, IRLS converges in one
   step, so each replicate is one weighted least-squares solve. Measured:
   13.9 s to 1.6 s (8.7x), coefficients within 9e-12 of `glm()`.

**Expected gain:** 1.5x for every family, 8.7x for gaussian. The variance
tolerance is 1e-8, so the 9e-12 difference is inside it, but the oracle
tests must confirm it.

### 4. `get_anova()` LRT refits models it does not need

**Where:** `.anova_sequential()` and `.reg_term_test()` (`R/glm-anova.R`).

**Cause:** for each term, `.reg_term_test()` calls `.refit_drop_terms()`,
which runs a full `survey_glm()` including the design-based variance. The LRT
reads only the reduced fit's rows, weights and deviance, and then refits the
deviance again with `.glm_fit_weighted()`. `.anova_sequential()` then calls
`.refit_drop_terms()` a second time for the same reduced model, to carry the
chain on. With 3 terms the LRT costs 4 `survey_glm()` calls: 4.8 s on a
replicate design.

**Fix:** refit each reduced model once and pass it to `.reg_term_test()`
through its existing `reduced` argument. Give the refit for the last step a
mode that skips the variance, which nothing reads.

**Expected gain:** about 2x on Taylor designs and 2 to 4x on replicate
designs (estimated from the refit count; not measured).

### 5. Work repeated inside the per-cell and per-probability loops

**Where and cause:**

- `.quantile_woodruff_cell()` writes a temporary column with
  `design@data[[tmp_col]] <- z_full` for each probability. Each S7 property
  write runs the class validators and copies the data: 47 ms and 63 MB at
  1e5 rows, against 40 µs for a write to a plain list. It then calls
  `.mean_cell()` without the cached `mats` or `rep_mat`, so each probability
  rebuilds them.
- `.check_unsupported_class()` calls `.validate_repweights_finite()` on every
  analysis call. That is 20% of replicate `get_means(group = )`. The check
  must stay, because `readRDS()` does not run the S7 validators and an old
  saved design can hold a non-finite weight (#403). It can be cheaper.
- `.build_group_combos()` uses `unique.data.frame()` and
  `.match_group_combo()` compares factors once per cell over all rows. After
  the hotspot 1 patch these two are 45% of `get_means()` with 12 cells.
- `get_corr()` rebuilds the cluster matrices for each pair of variables.

**Fix:** pass the indicator as a vector, not through `@data`; pass
`ctx$mats` and `ctx$rep_mat` down; test the replicate weights with one
`sum(colSums())` pass and run the full check only when that sum is not
finite; make the cell
ids once with `vctrs::vec_group_id()` and split the row index; build the
cluster matrices once per `get_corr()` call.

**Expected gain:** 1.5 to 2x on top of hotspot 1 for grouped estimates and
quantiles (estimated).

## Options

The same five options apply to every hotspot. The gain column is for
hotspots 1 and 5, where grouping is the cost. For hotspots 2 to 4 only the
plain-R row applies: the fixes are about doing less work, and no library
does that for you.

| option | gain (measured) | new dependency or toolchain | CRAN checks | Windows builds | maintenance |
| --- | --- | --- | --- | --- | --- |
| 1. Plain R: `match(unique())`, `rowsum()`, no loop over strata, no repeated work | kernel 4–27x; functions 4–11x on nhanes, 1.3–3.9x at 1e6 | none | no change | no change | low; stays readable R |
| 1b. Plain R with `vctrs::vec_group_id()` for the codes | codes 115x faster than `interaction()`, 4x faster than `match(unique())` | `vctrs` to Imports; it is already installed with `dplyr` and `tibble` | no change | no change | low |
| 2. `collapse` (`GRP()`, `fsum()`) | kernel 17–125x; codes 2x faster than `vctrs` | `collapse` and `Rcpp`, compiled, for every package above surveycore | no change for surveycore; one more compiled Import | CRAN binaries exist | medium; a large package for two functions |
| 2b. `data.table` grouping | codes 67 ms at 1e6, slower than `vctrs` | `data.table`, compiled | no change | CRAN binaries exist | medium; its own semantics |
| 3. C++ (Rcpp or cpp11) | kernel 1.2x over plain R; equals `collapse` only if the grouping also moves to C++ | `src/`, a compiler, `LinkingTo: Rcpp` or `cpp11` | compiled-code checks (UBSAN, valgrind, compiler warnings); longer check time | source installs need Rtools; GitHub installs of every surveyverse package need it | high; the package is pure R today |
| 4. Rust (extendr / rextendr) | not measured (no Rust toolchain here); at best as C++ | `cargo` and `rustc` on every machine that builds from source | CRAN Rust policy: vendored crates, offline build, thread limits, toolchain version checks | needs a Rust toolchain beside Rtools | highest; a second language and build system |
| 5. polars / tidypolars | not measured | the R `polars` package is published on R-universe, not CRAN, so a CRAN package cannot import it | blocks a CRAN Import | binaries from R-universe only | high; data copied to Arrow each call, and polars has no `crossprod()` |

Why compiled code does not pay here:

- The prototype kernel in C++ (`bench/prototypes/recvar_kernel.cpp`) did the
  arithmetic in one pass and was still only 1.2x faster than plain R. The
  arithmetic is a grouped sum and a small `crossprod()`. R already does both
  in C (`rowsum()`, BLAS).
- The slow part is grouping. `vctrs`, already in the dependency tree, does it
  in C at 35 ms for 1e6 rows.
- surveycore is the base of the surveyverse. A compiled surveycore makes
  every package above it need a toolchain for a source install.

## Recommended order of work

Gain for risk, highest first. Each step is one PR. Every step must pass the
oracle tests with the tolerances unchanged: `tests/testthat/test-oracle-*.R`
(two-phase, from PR #528), `tests/testthat/test-variance-replicate.R`, and the
`survey` comparisons in `test-variance-taylor.R`, `test-degf-replicate.R`,
`test-glm-numerical.R` and `test-glm-anova-numerical.R`.

| step | change | files | expected gain | risk |
| --- | --- | --- | --- | --- |
| 1 | Integer codes in place of `interaction()` / `tapply()` / `paste()` in `.build_cluster_matrices()` and `.degf_taylor()`, with `vctrs::vec_group_id()` | `R/utils.R`, `R/analysis-helpers.R`, `DESCRIPTION` | about 3x on small Taylor calls (estimated: `.build_cluster_matrices()` is 68% of an nhanes `get_means()`) | low; not vendored code; the sums are unchanged |
| 2 | Replicate rank from `crossprod()` in `.degf_repweights()` | `R/analysis-helpers.R` | replicate `get_quantiles()` about 2x | low to medium; check the rank tolerance |
| 3 | `glm.fit()` on a model matrix built once in `.glm_replicate_vcov()` | `R/glm.R` | replicate `survey_glm()` 1.5x | low; identical coefficients measured |
| 4 | No `@data` write in `.quantile_woodruff_cell()`; pass `ctx` down; a one-pass pre-check before `.validate_repweights_finite()` | `R/analysis-quantiles-helpers.R`, `R/analysis-helpers.R` | quantiles 1.3–2x; replicate grouped calls 1.2x | low |
| 5 | Refit each reduced model once in the sequential LRT, and skip the unused variance | `R/glm-anova.R` | `get_anova()` LRT about 2x | medium; touches the #462 and #412 behaviour |
| 6 | Vectorise `.svy_onestage()`: two `rowsum()` calls, no loop over strata, codes passed in from step 1 | `R/variance-taylor.R` | the rest of hotspot 1: 1e6-row Taylor mean to about 0.3 s | medium; vendored code; must keep FPC, multistage and every `lonely.psu` branch |
| 7 | Group ids made once for grouped estimates; cluster matrices once per `get_corr()` | `R/analysis-helpers.R`, `R/analysis-corr.R` | grouped calls 1.5–2x on top of step 1 | low to medium |
| 8 | Closed-form weighted least squares for gaussian identity replicate GLMs | `R/glm.R` | gaussian replicate `survey_glm()` 6x on top of step 3 | medium; a second code path to keep in step with `glm.fit()` |

Not recommended now: `collapse`, `data.table`, C++, Rust, polars. Look at
`collapse` again only if, after steps 1 and 6, a 1e6-row Taylor call still
spends most of its time in grouping. Its measured gain over `vctrs` is about
20 ms per call at 1e6 rows.

## Reproduce

Install the branch into a scratch library, point `SURVEYCORE_BENCH_LIB` at
it, and run each script from the repository root under the job lock:

```sh
R CMD INSTALL --no-docs --library=<dir> .
export SURVEYCORE_BENCH_LIB=<dir>
bash .claude/scripts/r-job-lock.sh Rscript bench/01-real-data.R
bash .claude/scripts/r-job-lock.sh Rscript bench/02-scaling.R
bash .claude/scripts/r-job-lock.sh Rscript bench/03-profile.R
bash .claude/scripts/r-job-lock.sh Rscript bench/06-anova-replicate.R
bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/04-recvar-prototype.R
bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/05-replicate-prototype.R
bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/07-patched-end-to-end.R
bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/08-residual-profile.R
bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/09-grouping-codes.R
Rscript bench/10-tables.R
```

The scripts need `bench`, `collapse`, `data.table`, `Rcpp` and Rtools (for
the C++ prototype). The profiles use `Rprof()`, not `profvis`. With 25 runs per case
(#555), `02-scaling.R` takes about 1 hour 40 minutes on the code before the
speed PRs, most of it the 1e6-row cases. The 1e6-row cases need about 3 GB of free memory.
