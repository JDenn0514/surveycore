# Two-phase shape sweep

`survey_twophase` against `survey::twophase()` and `survey::twophase2()`,
over the design shapes that reach different code in
`R/variance-twophase.R`. First measured 2026-12-15 on `develop` at
`3799493`. Rerun 2026-12-15 at `4f535be1` plus the working tree, after the
fixes for #527 (PR #529) and for #512 and #513 (PR #532).
`survey` 4.5, R 4.6.1, `surveytidy` 0.6.2.

**Result:** 381 shapes, 2,346 cells.

| Class | Cells, first run | Cells, after the fixes |
|---|---|---|
| match | 1,058 | 1,098 |
| surveycore defect | 338 | 0 |
| `survey` defect | 662 | 960 |
| no reference | 288 | 288 |

Every cell that differs has a cause, and a script rule decides each
cause from a measurement. No cell is left unexplained. No cell outside
the four causes of the first run's surveycore defects changed class, and
no surveycore SE outside them moved.

Of those 338 cells, 40 match and 298 differ by a `survey` defect alone:
236 by `TPUSU2` (#526), 24 by #484 (`TPFRAC`), 18 by the full method's
stratum count (`TPFULLNH`), 16 by `survey`'s `subset()` (`TPSUBSET`) and 4
by #341 (`TP341`).

`TPUSU2` was a surveycore defect in the first run. By the maintainer's
decision on #526 it is a `survey` defect: surveycore keeps the PSU phase 2
fraction at stage 1. Its 188 first-run cells have no phase 1 fpc, and their
surveycore SEs did not move. A two-stage phase 1 under approx now matches
`survey` where phase 2 takes whole PSUs within `strata2` (`c1S`), on padded
labels. The sweep frame has 3 SSUs in every PSU; with unequal SSU counts, or
with no `strata2`, `survey`'s fraction differs there too.

**Issues filed:** #526 (`TPUSU2`, closed as not planned) and #527
(`TPFULLREQ`, fixed). Comments on #489 (explained by #341, can close) and
#513 (a second cause shares its cells).

**Tests:** `tests/testthat/test-oracle-twophase.R` (6 blocks, fast) and
`tests/testthat/test-oracle-twophase-shapes.R` (21 blocks, 2,808
expectations, skips on CRAN). Their fixtures are in
`tests/testthat/helper-oracle-twophase.R`. The two-stage blocks of
`tests/testthat/test-variance-twophase.R` check `TPUSU2` shapes against
`survey`'s own stage terms.

## Rerun

```sh
Rscript plans/survey-parity/scripts/sweep-twophase.R           # about 3 min
Rscript plans/survey-parity/scripts/sweep-twophase.R evidence  # the checks below
Rscript plans/survey-parity/scripts/sweep-twophase-table.R     # the shape table
```

The first command writes `results/twophase-sweep-cells.csv` (one row per
cell: both values, the difference, the cause) and
`results/twophase-sweep.csv` (one row per output). Both are git-ignored.
The shape table at the end of this file is the whole-sample mean of every
shape.

## What a cell is

A shape is one phase 1 design, one phase 2 design, one `method` and one
`survey.lonely.psu` option. A cell is one shape, one function and one
subset:

- `whole`: the whole sample.
- `dom`: a `surveytidy::filter()` domain, against `subset()` on the `survey`
  side.
- `grp`: `group = g1`, against `svyby()`.

A cell matches when the estimate agrees to 1e-10, and the SE and the CI
bounds agree to 1e-8 and 1e-6 (`.claude/rules/testing-surveycore.md`).
The comparison is `parity_compare()` from `scripts/_harness.R`.

The frame is the harness frame with 6 PSUs dropped, so the strata hold 10,
8, 7 and 9 PSUs. The result is 337 rows, 34 PSUs and 3 SSUs per PSU.
Unequal counts are what expose `TPFULLNH`.

## Shapes

Shape ids read `p1/fpc/wtype/nest/p2/fpc2/method/frame/lonely`.

| Dimension | Values |
|---|---|
| `p1`, phase 1 | `srs`; `strat` (strata, no clusters); `clus1`, `sclus1` (one-stage clusters, without and with strata); `clus2`, `sclus2` (two stages, PSU and SSU) |
| `fpc`, phase 1 fpc | `none`; `size`, `frac` (stage 1, as population sizes or fractions); `s12size`, `s12frac` (both stages) |
| `wtype` | `weights`, or `probs` (`1 / weight`) |
| `nest` | `uniq` (unique PSU labels), or `nest` (labels repeat across strata, `nest = TRUE`) |
| `p2`, phase 2 | `r0` rows, no `strata2`; `rS1` rows, `strata2` = phase 1 strata; `rS2` rows, `strata2` nested in phase 1 PSUs; `rX` rows, `strata2 = g1`, which cuts across PSUs; `c2`, `c2S` `ids2 = ssu` without and with `strata2`; `c1S`, `c1S1` `ids2 = psu` with `strata2` nested or equal to phase 1 strata |
| `fpc2` | `none`; `size`, `frac` (`fpc2`); `probs2` |
| `method` | `approx`, `full`, `simple` |
| `frame`, `lonely` | `base`; `L1` a phase 1 stratum with one PSU; `L2` a phase 1 stratum with one phase 2 PSU; `L3` a phase 2 stratum with one row. Each lonely frame runs under `remove`, `adjust`, `average`, `certainty` |

The blocks cross only the dimensions that reach different code:

| Block | Shapes | What it crosses | Code it reaches |
|---|---|---|---|
| A | 88 | every `p1` and `fpc`, `p2` = `rS2`, `c1S`, approx and full | phase 1 term, full phase 1 check matrix |
| W | 12 | `probs` in place of `weights` | the stored weight (phase 2 score, full `p1`) |
| N | 8 | `nest = TRUE` | the `interaction()` PSU key, the stratum key in samescale and full |
| B | 208 | every `p2` and `fpc2` on four phase 1 shapes, approx and full | phase 2 term, `usu`, phase 2 probabilities |
| S | 9 | `method = "simple"` | the approx code, which simple shares |
| L1, L2, L3 | 32, 16, 8 | lonely PSUs under each option, approx and full | `.twophase_lonely_phase1()`, the phase 2 lonely rule |

Shapes and cells: every shape runs `get_means()` and `get_totals()` on
the three subsets, which gives 6 cells per shape. Three shapes also run
`get_freqs()`, `get_ratios()`, `get_quantiles()`, `get_variance()`,
`get_covariance()`, `get_corr()` and `survey_glm()`:

- `sclus1/size/.../rS2/none/approx`
- `sclus1/size/.../c1S/none/full`
- `clus2/none/.../c2S/none/approx`

`survey_glm()` has no group argument, so it runs on 2 subsets. Those 3
shapes add 60 cells.

## Second looks

A differing cell on an approx or simple shape gets two more comparisons:

- **Padded labels.** The same shape on a frame with zero-padded PSU and SSU
  labels (`psu_01`). `survey`'s approx phase 1 term pairs `rowsum()`'s PSU
  totals, sorted by label, with phase 2 fractions in row order (#341). With
  padded labels the sorted order is the row order. A cell that matches only
  on the padded frame differs by that defect alone. surveycore's numbers do
  not depend on the labels.
- **Whole-design form** (domain and group cells of means and totals). The
  domain total is the total of `y * 1(domain)` on the whole design, and the
  domain mean is that total over the total of `1(domain)`. This form does
  not call `survey`'s `subset()`.

## Causes

| Cause | Class | Issue | Cells | Shapes | SE difference | What differs |
|---|---|---|---|---|---|---|
| `TPFULLNH` | `survey` defect | recorded in PR #332 | 293 | 46 | -41% to +6% | `method = "full"`, stratified phase 1 with an fpc, unequal unit counts per stratum. `Dcheck_multi_subset()` passes a row-length `sampsize` that `Dcheck_subset()` indexes by unit, so `survey` reads the stratum count from the wrong rows. |
| `TPSUBSET` | `survey` defect | none | 249 | 85 | -1% to +6% | Domain and group cells on approx. `survey`'s `[.twophase` marks out-of-domain rows as outside phase 2 (`x$subset[x$subset] <- i`) and cuts `prob` and `usu`, so the phase 1 term changes. surveycore equals `survey`'s whole-design form in every one of these cells. |
| `TPUSU2` | `survey` defect | #526 | 236 | 36 | -30% to +29% | Two-stage phase 1 under approx, where phase 2 keeps some SSUs of a PSU (every `p2` but `c1S`). `survey` takes the stage 1 phase 2 fraction from the last-stage units (`cluster[, m]`), so with no fpc its phase 1 term changes with the stage declaration alone. surveycore takes the PSU fraction at stage 1 and the SSU fraction at stage 2. |
| `TP341` | `survey` defect | #341 | 110 | 31 | -4% to +8% | Approx phase 1 term: `survey` pairs sorted PSU totals with row-order fractions, and takes the first row's fraction for a PSU whose fraction varies (one that spans `strata2`). |
| `TPFRAC` | `survey` defect | #484 | 72 | 12 | -10% to +9% | Approx with a phase 1 fpc as fractions, at either stage, where phase 2 leaves out units of that stage: `survey` builds the population size from the phase 2 count. |
| `SV2STAGE` | no reference | none | 288 | 48 | | `survey::twophase2()` stops on every two-stage phase 1 (`replacement has length zero`, `replacement diagonal has wrong length`). |

The SE difference is surveycore's SE over `survey`'s, minus 1, over the
differing cells of the cause, after the fixes.

Fixed causes, as the first run found them:

| Cause | Issue | Fixed by | Cells | Shapes | SE difference | What differed |
|---|---|---|---|---|---|---|
| `TPFULLREQ` | #527 | PR #529 | 54 | 9 | (refused) | `method = "full"` with no `ids2`, `strata2` or `probs2` stopped with `surveycore_error_full_requires_phase2`, with or without `fpc2`; `survey` computes it. |
| `TPFPC1ONLY` | #513 | PR #532 | 48 | 8 | -27% to +3% | Two-stage phase 1 with an fpc on stage 1 only: no stage 2 term. |
| `TPFPC12` | #512 | PR #532 | 48 | 8 | (error) | Two-stage phase 1 fpc on both stages: `subscript out of bounds`. |

The sweep script has no rules for these three causes, so a regression shows
as an unexplained cell. `TPFPC1ONLY` and `TPFPC12` cells that keep some
SSUs of a PSU now carry `TPUSU2`.

Cells by block and class, after the fixes (first run in brackets):

| Block | match | surveycore defect | `survey` defect | no reference |
|---|---|---|---|---|
| A | 189 (185) | 0 (108) | 259 (155) | 120 (120) |
| B | 592 (556) | 0 (212) | 520 (344) | 156 (156) |
| W | 20 (20) | 0 (6) | 40 (34) | 12 (12) |
| N | 28 (28) | 0 (0) | 20 (20) | 0 (0) |
| S | 20 (20) | 0 (12) | 34 (22) | 0 (0) |
| L1 | 112 (112) | 0 (0) | 80 (80) | 0 (0) |
| L2 | 96 (96) | 0 (0) | 0 (0) | 0 (0) |
| L3 | 41 (41) | 0 (0) | 7 (7) | 0 (0) |

Every lonely-PSU cell matches under every option except for two causes:

- `TPFULLNH`: L1 with an fpc under full.
- `TPSUBSET`: the L1 approx domain and group cells of the `c1S` shapes, and
  the L3 approx group cells under `adjust` and `average`.

No lonely-PSU cell differs for a lonely-PSU reason.

On the three shapes with every function, each function's cells take the
shape's cause: all match on the approx `rS2` shape, `TPFULLNH` on the full
shape, and `TPUSU2` on the two-stage shape. The exception is
`get_quantiles()`, which matches on the full shape.

## Evidence

`sweep-twophase.R evidence` prints these checks. The values are SEs of the
whole-sample mean unless the row says otherwise.

**`TP341`.** `survey` moves with the PSU labels and surveycore does not:

| Shape | sc | sv | sv, padded labels |
|---|---|---|---|
| `clus1/none/.../c1S/none/approx` | 0.5678422196 | 0.5672512727 | 0.5678422196 |
| `sclus1/none/.../c2S/none/approx` | 0.6523836077 | 0.6519982872 | 0.6523836077 |
| `sclus1/none/.../rX/none/approx` | 0.6314692818 | 0.6298538131 | 0.6316819964 |

The first two have nested `strata2`. The comment in
`.twophase_phase1_var()` says nested strata give the same answer either
way. That is true only when the fraction is constant across the PSUs of a
phase 1 stratum. It is not when the phase 1 design is unstratified and
`strata2` splits its PSUs, or when phase 2 subsamples SSUs. `rX` cuts
across PSUs, so padding does not fix it: `survey` takes each PSU's first
row and surveycore the mean.

**`TPUSU2`.** Given the PSU fraction at stage 1, `survey`'s own stage terms
give surveycore's SE. The check takes `survey:::svyrecvar.phase1()` with
the PSU fraction as `ph2prob` and `one.stage = TRUE` for the stage 1 term,
adds `survey`'s stage 2 terms (its full phase 1 term minus its stage 1
term, both on its own `usu`), and adds `survey`'s phase 2 term. Padded
labels, `lonely.psu = "remove"`:

| Shape | sc | sv | sv, PSU fraction at stage 1 |
|---|---|---|---|
| `clus2/none/.../rS2/none/approx` | 0.6647501486 | 0.6249538205 | 0.6647501486 |
| `clus2/size/.../rS2/none/approx` | 0.6805776915 | 0.6462796607 | 0.6805776915 |
| `clus2/s12size/.../rS2/none/approx` | 0.6552411801 | 0.6195420969 | 0.6552411801 |
| `sclus2/s12size/.../rS2/none/approx` | 0.6762105687 | 0.6405104466 | 0.6762105687 |
| `sclus2/size/.../rS2/none/approx` | 0.7102650689 | 0.6763648180 | 0.7102650689 |
| `clus2/none/.../c2S/none/approx` | 0.7923313341 | 0.6769116331 | 0.7923313341 |
| `clus2/none/.../rX/none/approx` | 0.6076120172 | 0.5285072344 | 0.6076120172 |

With no phase 1 fpc, a two-stage phase 1 is the same design as its
one-stage form. On the #526 reproduction, `svydesign()` gives one SE for
both declarations and `twophase()` does not; surveycore gives 0.2757077 for
both:

| `ids` | `svydesign()` | `twophase()` |
|---|---|---|
| `~psu` | 0.2743743 | 0.2757077 |
| `~psu + ssu` | 0.2743743 | 0.2727513 |

The two declarations still differ, on both sides, when each SSU is one row:
`survey`'s `samescale` rule then changes the phase 2 term. On a phase 1 of
three or more stages with an fpc, surveycore's stage 2 term uses the SSU
fraction where `survey` uses the last-stage fraction (0.246917 against
0.248385 in the review of PR #532). The sweep has no three-stage shape.

**`TPFULLNH`.** With equal unit counts per stratum the two agree:

| Shape | Counts | Mean sc | Mean sv | Total sc | Total sv |
|---|---|---|---|---|---|
| `sclus1/size/.../c1S/none/full` | 10/8/7/9 PSUs | 0.5803125615 | 0.5785879864 | 19312.79 | 24055.95 |
| | 10 each | 0.6696735466 | 0.6696735466 | 22357.87 | 22357.87 |
| `sclus1/size/.../rS1/none/full` | 10/8/7/9 PSUs | 0.6681489752 | 0.6625412535 | 10741.89 | 18196.81 |
| | 10 each | 0.8643110271 | 0.8643110271 | 14843.84 | 14843.84 |
| `strat/size/.../rS2/none/full` | unequal rows | 0.7580638764 | 0.7581668812 | 5344.65 | 5033.45 |
| | 80 rows each | 0.9051829537 | 0.9051829537 | 5579.84 | 5579.84 |

surveycore's `-(1 - p) / (n_h - 1)` is the without-replacement check
value for a stratum of `n_h` units drawn with probability `p`.

**`TPFULLREQ`** (fixed by PR #529). Before the fix, surveycore's own
`.twophase_full_var()`, with the check bypassed, gave `survey`'s SE:
0.7565518415 on both sides for `srs/none/.../r0/none/full` and
`srs/none/.../r0/size/full`. The evidence command no longer prints this
check.

**`TPSUBSET` and `TPFRAC`** are decided per cell in the run.

- A `TPSUBSET` cell is one where surveycore equals the whole-design form.
- A `TPFRAC` cell is one where surveycore's fraction-form SE equals its
  population-size SE to 1e-12, and the population-size cell agrees with
  `survey`.

**#489** is `TP341`. In the harness design `TP_approx`, `strata2 = g1`
cuts across 33 of the 39 phase 2 PSUs. With padded labels and the per-PSU
mean of `survey`'s own `usu`, `survey`'s phase 1 term is 0.61142373, which
is surveycore's. Without the mean, it is 0.59639765. The comment on #489
has the detail.

## Issues and comments

- #526 (new, `bug`): `TPUSU2`. Closed as not planned: the maintainer chose
  to keep the PSU fraction at stage 1 and to record `survey`'s value as a
  `survey` defect.
- #527 (new, `bug`): `TPFULLREQ`. Fixed in PR #529: the check is removed
  and its error class retired.
- #512 and #513: fixed in PR #532. A phase 1 fpc adds the stage 2 term of
  `survey:::multistage.phase1()`, and the stage 2 term uses the SSU
  fraction.
- #489, comment: explained by #341, so the issue can close as a duplicate.
- #513, comment: its cells also carry `TPUSU2`. With phase 2 taking whole
  PSUs (no `TPUSU2`), the stage-1-only fpc gives -6.4%. With rows in phase
  2 it gives -3.5%, where `TPUSU2` alone is +5.5%.

No issue for the other `survey` defects. `TPSUBSET` is new as a recorded
finding. It changes how to write a two-phase domain oracle: on an approx
design, compare against the whole-design form, not against `subset()` or
`svyby()`.

## Oracle tests

Both files build their designs once. Neither file hands `survey` a number
that surveycore computed. Both assert the estimate, the SE and both CI
bounds.

- `test-oracle-twophase.R` (no `skip_on_cran()`, 68 expectations, 6
  blocks): approx `sclus1` with fpc and nested `strata2`; approx with
  `ids2 = ssu`; full with `ids2 = psu`; a lonely phase 2 PSU under
  `adjust`; approx group cells; approx domain cells.
- `test-oracle-twophase-shapes.R` (file-level `skip_on_cran()`, 21 blocks,
  2,808 expectations): every one-stage phase 1 under approx; fractions
  where phase 2 holds every PSU; two-stage phase 1 with whole PSUs in
  phase 2 under approx and simple, with no fpc, a stage 1 fpc and an fpc on
  both stages; `probs`; `nest`; every phase 2 shape and `fpc2` form under
  approx and full; simple; the three lonely frames under four options and
  both methods; domain and group cells on 20 shapes; and `get_freqs()`,
  `get_ratios()`, `get_quantiles()`, `get_variance()` and `survey_glm()` on
  three shapes.

The test frame uses padded labels, so `TP341` cannot move a result. It
cannot hide a surveycore change either, because surveycore's results do
not depend on labels. Domain and group cells compare against the
whole-design form on both methods. One full-method block compares domains
against `subset()` too, where `survey` is correct.

Left out, because `survey` is no valid oracle there: `TPFULLNH`, `TPFRAC`,
`TPUSU2`, `rX` under approx, and `SV2STAGE`. `test-variance-twophase.R`
covers `TPUSU2` shapes with the stage-term check above, under `remove`,
`adjust` and `certainty`. `get_covariance()` and `get_corr()` match on the
approx shape but have no test here. Their `survey` reference needs the
harness's `svycontrast()` step.

Break-it check, at PR #528: scaling `.twophase_phase1_var()`, `.twophase_phase2_var()`
or `.twophase_full_var()` by `1 + 1e-6` turns 22, 22 and 14 of the 27
blocks red.

## Shape table

The whole-sample `get_means()` SE for every shape, after the fixes;
`scripts/sweep-twophase-table.R` writes it from the cell file. "Means and totals"
counts the matching cells of the 6 `get_means()` and `get_totals()` cells.
A shape that matches on the whole sample can still differ in a domain or
group cell (`TPSUBSET`). The cause column gives the whole-sample cell's
cause.

| Block | Shape | sc SE | sv SE | Difference | Means and totals | Cause | Issue |
|---|---|---|---|---|---|---|---|
| A | clus1/frac/weights/uniq/c1S/none/approx/base/remove | 0.55099771 | 0.53508785 | +2.97% | 0 of 6 | TPFRAC | #484 |
| A | clus1/frac/weights/uniq/c1S/none/full/base/remove | 0.56167639 | 0.56167639 | +0.00% | 6 of 6 | match |  |
| A | clus1/frac/weights/uniq/rS2/none/approx/base/remove | 0.62780122 | 0.62780122 | +0.00% | 6 of 6 | match |  |
| A | clus1/frac/weights/uniq/rS2/none/full/base/remove | 0.6370156 | 0.6370156 | +0.00% | 6 of 6 | match |  |
| A | clus1/none/weights/uniq/c1S/none/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| A | clus1/none/weights/uniq/c1S/none/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| A | clus1/none/weights/uniq/rS2/none/approx/base/remove | 0.66475015 | 0.66475015 | -0.00% | 6 of 6 | match |  |
| A | clus1/none/weights/uniq/rS2/none/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| A | clus1/size/weights/uniq/c1S/none/approx/base/remove | 0.55099771 | 0.55045773 | +0.10% | 0 of 6 | TP341 | #341 |
| A | clus1/size/weights/uniq/c1S/none/full/base/remove | 0.56167639 | 0.56167639 | +0.00% | 6 of 6 | match |  |
| A | clus1/size/weights/uniq/rS2/none/approx/base/remove | 0.62780122 | 0.62780122 | +0.00% | 6 of 6 | match |  |
| A | clus1/size/weights/uniq/rS2/none/full/base/remove | 0.6370156 | 0.6370156 | +0.00% | 6 of 6 | match |  |
| A | clus2/frac/weights/uniq/c1S/none/approx/base/remove | 0.58923263 | 0.60718052 | -2.96% | 0 of 6 | TPFRAC | #484 |
| A | clus2/frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/frac/weights/uniq/rS2/none/approx/base/remove | 0.68057769 | 0.65089446 | +4.56% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/none/weights/uniq/c1S/none/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| A | clus2/none/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/none/weights/uniq/rS2/none/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/none/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12frac/weights/uniq/c1S/none/approx/base/remove | 0.57327912 | 0.57761282 | -0.75% | 0 of 6 | TPFRAC | #484 |
| A | clus2/s12frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12frac/weights/uniq/rS2/none/approx/base/remove | 0.65524118 | 0.62406595 | +5.00% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/s12frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12size/weights/uniq/c1S/none/approx/base/remove | 0.57327912 | 0.57276015 | +0.09% | 0 of 6 | TP341 | #341 |
| A | clus2/s12size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12size/weights/uniq/rS2/none/approx/base/remove | 0.65524118 | 0.62435455 | +4.95% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/s12size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/size/weights/uniq/c1S/none/approx/base/remove | 0.58923263 | 0.58872773 | +0.09% | 0 of 6 | TP341 | #341 |
| A | clus2/size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/size/weights/uniq/rS2/none/approx/base/remove | 0.68057769 | 0.65089446 | +4.56% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus1/frac/weights/uniq/c1S/none/approx/base/remove | 0.54837498 | 0.52276024 | +4.90% | 0 of 6 | TPFRAC | #484 |
| A | sclus1/frac/weights/uniq/c1S/none/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| A | sclus1/frac/weights/uniq/rS2/none/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| A | sclus1/frac/weights/uniq/rS2/none/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| A | sclus1/none/weights/uniq/c1S/none/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| A | sclus1/none/weights/uniq/c1S/none/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| A | sclus1/none/weights/uniq/rS2/none/approx/base/remove | 0.69177984 | 0.69177984 | +0.00% | 6 of 6 | match |  |
| A | sclus1/none/weights/uniq/rS2/none/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| A | sclus1/size/weights/uniq/c1S/none/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| A | sclus1/size/weights/uniq/c1S/none/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| A | sclus1/size/weights/uniq/rS2/none/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| A | sclus1/size/weights/uniq/rS2/none/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| A | sclus2/frac/weights/uniq/c1S/none/approx/base/remove | 0.60464004 | 0.6308903 | -4.16% | 0 of 6 | TPFRAC | #484 |
| A | sclus2/frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/frac/weights/uniq/rS2/none/approx/base/remove | 0.71026507 | 0.67640295 | +5.01% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/none/weights/uniq/c1S/none/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| A | sclus2/none/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/none/weights/uniq/rS2/none/approx/base/remove | 0.69177984 | 0.6502983 | +6.38% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/none/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12frac/weights/uniq/c1S/none/approx/base/remove | 0.58142948 | 0.58752927 | -1.04% | 0 of 6 | TPFRAC | #484 |
| A | sclus2/s12frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12frac/weights/uniq/rS2/none/approx/base/remove | 0.67621057 | 0.64011741 | +5.64% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/s12frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12size/weights/uniq/c1S/none/approx/base/remove | 0.58142948 | 0.58142948 | +0.00% | 2 of 6 | match |  |
| A | sclus2/s12size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12size/weights/uniq/rS2/none/approx/base/remove | 0.67621057 | 0.64055071 | +5.57% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/s12size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/size/weights/uniq/c1S/none/approx/base/remove | 0.60464004 | 0.60464004 | +0.00% | 2 of 6 | match |  |
| A | sclus2/size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/size/weights/uniq/rS2/none/approx/base/remove | 0.71026507 | 0.67640295 | +5.01% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | srs/frac/weights/uniq/c1S/none/approx/base/remove | 0.63997931 | 0.62268174 | +2.78% | 0 of 6 | TPFRAC | #484 |
| A | srs/frac/weights/uniq/c1S/none/full/base/remove | 0.64855898 | 0.64855898 | +0.00% | 6 of 6 | match |  |
| A | srs/frac/weights/uniq/rS2/none/approx/base/remove | 0.75159728 | 0.73443919 | +2.34% | 0 of 6 | TPFRAC | #484 |
| A | srs/frac/weights/uniq/rS2/none/full/base/remove | 0.75511067 | 0.75511067 | -0.00% | 6 of 6 | match |  |
| A | srs/none/weights/uniq/c1S/none/approx/base/remove | 0.65794256 | 0.65794256 | +0.00% | 4 of 6 | match |  |
| A | srs/none/weights/uniq/c1S/none/full/base/remove | 0.64762154 | 0.64762154 | +0.00% | 6 of 6 | match |  |
| A | srs/none/weights/uniq/rS2/none/approx/base/remove | 0.76769677 | 0.76769677 | +0.00% | 4 of 6 | match |  |
| A | srs/none/weights/uniq/rS2/none/full/base/remove | 0.7540298 | 0.7540298 | -0.00% | 6 of 6 | match |  |
| A | srs/size/weights/uniq/c1S/none/approx/base/remove | 0.63997931 | 0.63997931 | +0.00% | 4 of 6 | match |  |
| A | srs/size/weights/uniq/c1S/none/full/base/remove | 0.64855898 | 0.64855898 | +0.00% | 6 of 6 | match |  |
| A | srs/size/weights/uniq/rS2/none/approx/base/remove | 0.75159728 | 0.75159728 | +0.00% | 4 of 6 | match |  |
| A | srs/size/weights/uniq/rS2/none/full/base/remove | 0.75511067 | 0.75511067 | -0.00% | 6 of 6 | match |  |
| A | strat/frac/weights/uniq/c1S/none/approx/base/remove | 0.63716424 | 0.61533645 | +3.55% | 0 of 6 | TPFRAC | #484 |
| A | strat/frac/weights/uniq/c1S/none/full/base/remove | 0.6509342 | 0.65108192 | -0.02% | 0 of 6 | TPFULLNH | PR #332 |
| A | strat/frac/weights/uniq/rS2/none/approx/base/remove | 0.74937366 | 0.72837667 | +2.88% | 0 of 6 | TPFRAC | #484 |
| A | strat/frac/weights/uniq/rS2/none/full/base/remove | 0.75806388 | 0.75816688 | -0.01% | 0 of 6 | TPFULLNH | PR #332 |
| A | strat/none/weights/uniq/c1S/none/approx/base/remove | 0.65946679 | 0.65946679 | +0.00% | 2 of 6 | match |  |
| A | strat/none/weights/uniq/c1S/none/full/base/remove | 0.64762154 | 0.64762154 | +0.00% | 6 of 6 | match |  |
| A | strat/none/weights/uniq/rS2/none/approx/base/remove | 0.76901301 | 0.76901301 | +0.00% | 2 of 6 | match |  |
| A | strat/none/weights/uniq/rS2/none/full/base/remove | 0.7540298 | 0.7540298 | -0.00% | 6 of 6 | match |  |
| A | strat/size/weights/uniq/c1S/none/approx/base/remove | 0.63716424 | 0.63716424 | +0.00% | 2 of 6 | match |  |
| A | strat/size/weights/uniq/c1S/none/full/base/remove | 0.6509342 | 0.65108192 | -0.02% | 0 of 6 | TPFULLNH | PR #332 |
| A | strat/size/weights/uniq/rS2/none/approx/base/remove | 0.74937366 | 0.74937366 | +0.00% | 2 of 6 | match |  |
| A | strat/size/weights/uniq/rS2/none/full/base/remove | 0.75806388 | 0.75816688 | -0.01% | 0 of 6 | TPFULLNH | PR #332 |
| W | clus2/none/probs/uniq/c1S/none/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| W | clus2/none/probs/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| W | clus2/none/probs/uniq/rS2/none/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| W | clus2/none/probs/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| W | sclus1/size/probs/uniq/c1S/none/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| W | sclus1/size/probs/uniq/c1S/none/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| W | sclus1/size/probs/uniq/rS2/none/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| W | sclus1/size/probs/uniq/rS2/none/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| W | srs/frac/probs/uniq/c1S/none/approx/base/remove | 0.63997931 | 0.62268174 | +2.78% | 0 of 6 | TPFRAC | #484 |
| W | srs/frac/probs/uniq/c1S/none/full/base/remove | 0.64855898 | 0.64855898 | +0.00% | 6 of 6 | match |  |
| W | srs/frac/probs/uniq/rS2/none/approx/base/remove | 0.75159728 | 0.73443919 | +2.34% | 0 of 6 | TPFRAC | #484 |
| W | srs/frac/probs/uniq/rS2/none/full/base/remove | 0.75511067 | 0.75511067 | -0.00% | 6 of 6 | match |  |
| N | sclus1/none/weights/nest/c1S/none/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| N | sclus1/none/weights/nest/c1S/none/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| N | sclus1/none/weights/nest/rS2/none/approx/base/remove | 0.69177984 | 0.69177984 | +0.00% | 6 of 6 | match |  |
| N | sclus1/none/weights/nest/rS2/none/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| N | sclus1/size/weights/nest/c1S/none/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| N | sclus1/size/weights/nest/c1S/none/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| N | sclus1/size/weights/nest/rS2/none/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| N | sclus1/size/weights/nest/rS2/none/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| B | clus2/none/weights/uniq/c1S/frac/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| B | clus2/none/weights/uniq/c1S/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c1S/probs2/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| B | clus2/none/weights/uniq/c1S/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c1S/size/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| B | clus2/none/weights/uniq/c1S/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2/frac/approx/base/remove | 0.75722326 | 0.65624274 | +15.39% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2/none/approx/base/remove | 0.75722326 | 0.65624274 | +15.39% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2/probs2/approx/base/remove | 0.75722326 | 0.65624274 | +15.39% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2/size/approx/base/remove | 0.75722326 | 0.65624274 | +15.39% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2S/frac/approx/base/remove | 0.79233133 | 0.6755129 | +17.29% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2S/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2S/none/approx/base/remove | 0.79233133 | 0.6755129 | +17.29% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2S/probs2/approx/base/remove | 0.79233133 | 0.6755129 | +17.29% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2S/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/c2S/size/approx/base/remove | 0.79233133 | 0.6755129 | +17.29% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/c2S/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/r0/frac/approx/base/remove | 0.65647473 | 0.64076932 | +2.45% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/r0/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/r0/none/approx/base/remove | 0.65647473 | 0.64076932 | +2.45% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/r0/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/r0/probs2/approx/base/remove | 0.65647473 | 0.64076932 | +2.45% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/r0/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/r0/size/approx/base/remove | 0.65647473 | 0.64076932 | +2.45% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/r0/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS1/frac/approx/base/remove | 0.66351425 | 0.63161926 | +5.05% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS1/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS1/none/approx/base/remove | 0.66351425 | 0.63161926 | +5.05% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS1/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS1/probs2/approx/base/remove | 0.66351425 | 0.63161926 | +5.05% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS1/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS1/size/approx/base/remove | 0.66351425 | 0.63161926 | +5.05% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS1/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS2/frac/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS2/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS2/probs2/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS2/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rS2/size/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rS2/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rX/frac/approx/base/remove | 0.60761202 | 0.52298726 | +16.18% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rX/frac/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rX/none/approx/base/remove | 0.60761202 | 0.52298726 | +16.18% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rX/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rX/probs2/approx/base/remove | 0.60761202 | 0.52298726 | +16.18% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rX/probs2/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | clus2/none/weights/uniq/rX/size/approx/base/remove | 0.60761202 | 0.52298726 | +16.18% | 0 of 6 | TPUSU2 | #526 |
| B | clus2/none/weights/uniq/rX/size/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| B | sclus1/none/weights/uniq/c1S/frac/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| B | sclus1/none/weights/uniq/c1S/frac/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c1S/probs2/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| B | sclus1/none/weights/uniq/c1S/probs2/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c1S/size/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| B | sclus1/none/weights/uniq/c1S/size/full/base/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/frac/approx/base/remove | 0.62153934 | 0.62153934 | +0.00% | 4 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/frac/full/base/remove | 0.61478798 | 0.61478798 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/none/approx/base/remove | 0.62153934 | 0.62153934 | +0.00% | 4 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/none/full/base/remove | 0.61478798 | 0.61478798 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/probs2/approx/base/remove | 0.62153934 | 0.62153934 | +0.00% | 4 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/probs2/full/base/remove | 0.61478798 | 0.61478798 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/size/approx/base/remove | 0.62153934 | 0.62153934 | +0.00% | 4 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2/size/full/base/remove | 0.61478798 | 0.61478798 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2S/frac/approx/base/remove | 0.65238361 | 0.65199829 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/c2S/frac/full/base/remove | 0.65029373 | 0.65029373 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2S/none/approx/base/remove | 0.65238361 | 0.65199829 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/c2S/none/full/base/remove | 0.65029373 | 0.65029373 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2S/probs2/approx/base/remove | 0.65238361 | 0.65199829 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/c2S/probs2/full/base/remove | 0.65029373 | 0.65029373 | -0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/c2S/size/approx/base/remove | 0.65238361 | 0.65199829 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/c2S/size/full/base/remove | 0.65029373 | 0.65029373 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/frac/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/frac/full/base/remove | 0.62516676 | 0.62516676 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/none/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/none/full/base/remove | 0.62516676 | 0.62516676 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/probs2/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/probs2/full/base/remove | 0.62516676 | 0.62516676 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/size/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/size/full/base/remove | 0.62516676 | 0.62516676 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/frac/approx/base/remove | 0.68924599 | 0.68924599 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/frac/full/base/remove | 0.63438078 | 0.63438078 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/none/approx/base/remove | 0.68924599 | 0.68924599 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/none/full/base/remove | 0.63438078 | 0.63438078 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/probs2/approx/base/remove | 0.68924599 | 0.68924599 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/probs2/full/base/remove | 0.63438078 | 0.63438078 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/size/approx/base/remove | 0.68924599 | 0.68924599 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS1/size/full/base/remove | 0.63438078 | 0.63438078 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/frac/approx/base/remove | 0.69177984 | 0.69177984 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/frac/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/probs2/approx/base/remove | 0.69177984 | 0.69177984 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/probs2/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/size/approx/base/remove | 0.69177984 | 0.69177984 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rS2/size/full/base/remove | 0.62810842 | 0.62810842 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rX/frac/approx/base/remove | 0.63146928 | 0.62985381 | +0.26% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/rX/frac/full/base/remove | 0.62658712 | 0.62658712 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rX/none/approx/base/remove | 0.63146928 | 0.62985381 | +0.26% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/rX/none/full/base/remove | 0.62658712 | 0.62658712 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rX/probs2/approx/base/remove | 0.63146928 | 0.62985381 | +0.26% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/rX/probs2/full/base/remove | 0.62658712 | 0.62658712 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/rX/size/approx/base/remove | 0.63146928 | 0.62985381 | +0.26% | 0 of 6 | TP341 | #341 |
| B | sclus1/none/weights/uniq/rX/size/full/base/remove | 0.62658712 | 0.62658712 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/c1S/frac/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| B | sclus1/size/weights/uniq/c1S/frac/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c1S/probs2/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| B | sclus1/size/weights/uniq/c1S/probs2/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c1S/size/approx/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| B | sclus1/size/weights/uniq/c1S/size/full/base/remove | 0.58031256 | 0.57858799 | +0.30% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2/frac/approx/base/remove | 0.5721042 | 0.5721042 | +0.00% | 4 of 6 | match |  |
| B | sclus1/size/weights/uniq/c2/frac/full/base/remove | 0.61453752 | 0.61387576 | +0.11% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2/none/approx/base/remove | 0.5721042 | 0.5721042 | +0.00% | 4 of 6 | match |  |
| B | sclus1/size/weights/uniq/c2/none/full/base/remove | 0.61453752 | 0.61387576 | +0.11% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2/probs2/approx/base/remove | 0.5721042 | 0.5721042 | +0.00% | 4 of 6 | match |  |
| B | sclus1/size/weights/uniq/c2/probs2/full/base/remove | 0.61453752 | 0.61387576 | +0.11% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2/size/approx/base/remove | 0.5721042 | 0.5721042 | +0.00% | 4 of 6 | match |  |
| B | sclus1/size/weights/uniq/c2/size/full/base/remove | 0.61453752 | 0.61387576 | +0.11% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2S/frac/approx/base/remove | 0.60231618 | 0.60196839 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/c2S/frac/full/base/remove | 0.64892953 | 0.64802244 | +0.14% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2S/none/approx/base/remove | 0.60231618 | 0.60196839 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/c2S/none/full/base/remove | 0.64892953 | 0.64802244 | +0.14% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2S/probs2/approx/base/remove | 0.60231618 | 0.60196839 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/c2S/probs2/full/base/remove | 0.64892953 | 0.64802244 | +0.14% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/c2S/size/approx/base/remove | 0.60231618 | 0.60196839 | +0.06% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/c2S/size/full/base/remove | 0.64892953 | 0.64802244 | +0.14% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/r0/frac/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/frac/full/base/remove | 0.65899116 | 0.65307971 | +0.91% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/r0/none/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/none/full/base/remove | 0.65899116 | 0.65307971 | +0.91% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/r0/probs2/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/probs2/full/base/remove | 0.65899116 | 0.65307971 | +0.91% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/r0/size/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/size/full/base/remove | 0.65899116 | 0.65307971 | +0.91% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS1/frac/approx/base/remove | 0.63753175 | 0.63753175 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS1/frac/full/base/remove | 0.66814898 | 0.66254125 | +0.85% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS1/none/approx/base/remove | 0.63753175 | 0.63753175 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS1/none/full/base/remove | 0.66814898 | 0.66254125 | +0.85% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS1/probs2/approx/base/remove | 0.63753175 | 0.63753175 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS1/probs2/full/base/remove | 0.66814898 | 0.66254125 | +0.85% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS1/size/approx/base/remove | 0.63753175 | 0.63753175 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS1/size/full/base/remove | 0.66814898 | 0.66254125 | +0.85% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS2/frac/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS2/frac/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS2/probs2/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS2/probs2/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rS2/size/approx/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/rS2/size/full/base/remove | 0.66306819 | 0.65700577 | +0.92% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rX/frac/approx/base/remove | 0.58443488 | 0.58299535 | +0.25% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/rX/frac/full/base/remove | 0.66064766 | 0.65456273 | +0.93% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rX/none/approx/base/remove | 0.58443488 | 0.58299535 | +0.25% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/rX/none/full/base/remove | 0.66064766 | 0.65456273 | +0.93% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rX/probs2/approx/base/remove | 0.58443488 | 0.58299535 | +0.25% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/rX/probs2/full/base/remove | 0.66064766 | 0.65456273 | +0.93% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/rX/size/approx/base/remove | 0.58443488 | 0.58299535 | +0.25% | 0 of 6 | TP341 | #341 |
| B | sclus1/size/weights/uniq/rX/size/full/base/remove | 0.66064766 | 0.65456273 | +0.93% | 0 of 6 | TPFULLNH | PR #332 |
| B | srs/none/weights/uniq/c1S/frac/approx/base/remove | 0.65794256 | 0.65794256 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c1S/frac/full/base/remove | 0.64762154 | 0.64762154 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c1S/probs2/approx/base/remove | 0.65794256 | 0.65794256 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c1S/probs2/full/base/remove | 0.64762154 | 0.64762154 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c1S/size/approx/base/remove | 0.65794256 | 0.65794256 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c1S/size/full/base/remove | 0.64762154 | 0.64762154 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2/frac/approx/base/remove | 0.66795103 | 0.66795103 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2/frac/full/base/remove | 0.65330848 | 0.65330848 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2/none/approx/base/remove | 0.66795103 | 0.66795103 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2/none/full/base/remove | 0.65330848 | 0.65330848 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2/probs2/approx/base/remove | 0.66795103 | 0.66795103 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2/probs2/full/base/remove | 0.65330848 | 0.65330848 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2/size/approx/base/remove | 0.66795103 | 0.66795103 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2/size/full/base/remove | 0.65330848 | 0.65330848 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/frac/approx/base/remove | 0.68008546 | 0.68008546 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/frac/full/base/remove | 0.66653279 | 0.66653279 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/none/approx/base/remove | 0.68008546 | 0.68008546 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/none/full/base/remove | 0.66653279 | 0.66653279 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/probs2/approx/base/remove | 0.68008546 | 0.68008546 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/probs2/full/base/remove | 0.66653279 | 0.66653279 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/size/approx/base/remove | 0.68008546 | 0.68008546 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/c2S/size/full/base/remove | 0.66653279 | 0.66653279 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/r0/frac/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/frac/full/base/remove | 0.75655184 | 0.75655184 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/r0/none/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/none/full/base/remove | 0.75655184 | 0.75655184 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/r0/probs2/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/probs2/full/base/remove | 0.75655184 | 0.75655184 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/r0/size/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/size/full/base/remove | 0.75655184 | 0.75655184 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/frac/approx/base/remove | 0.77724443 | 0.77724443 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/frac/full/base/remove | 0.76385489 | 0.76385489 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/none/approx/base/remove | 0.77724443 | 0.77724443 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/none/full/base/remove | 0.76385489 | 0.76385489 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/probs2/approx/base/remove | 0.77724443 | 0.77724443 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/probs2/full/base/remove | 0.76385489 | 0.76385489 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/size/approx/base/remove | 0.77724443 | 0.77724443 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS1/size/full/base/remove | 0.76385489 | 0.76385489 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/frac/approx/base/remove | 0.76769677 | 0.76769677 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/frac/full/base/remove | 0.7540298 | 0.7540298 | -0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/probs2/approx/base/remove | 0.76769677 | 0.76769677 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/probs2/full/base/remove | 0.7540298 | 0.7540298 | -0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/size/approx/base/remove | 0.76769677 | 0.76769677 | +0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rS2/size/full/base/remove | 0.7540298 | 0.7540298 | -0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rX/frac/approx/base/remove | 0.77207375 | 0.77207375 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rX/frac/full/base/remove | 0.7584595 | 0.7584595 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rX/none/approx/base/remove | 0.77207375 | 0.77207375 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rX/none/full/base/remove | 0.7584595 | 0.7584595 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rX/probs2/approx/base/remove | 0.77207375 | 0.77207375 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rX/probs2/full/base/remove | 0.7584595 | 0.7584595 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/rX/size/approx/base/remove | 0.77207375 | 0.77207375 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/rX/size/full/base/remove | 0.7584595 | 0.7584595 | +0.00% | 6 of 6 | match |  |
| S | clus2/none/weights/uniq/c1S/none/simple/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| S | clus2/none/weights/uniq/c2S/none/simple/base/remove | 0.79233133 | 0.6755129 | +17.29% | 0 of 6 | TPUSU2 | #526 |
| S | clus2/none/weights/uniq/rS2/none/simple/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| S | sclus1/size/weights/uniq/c1S/none/simple/base/remove | 0.54837498 | 0.54837498 | +0.00% | 2 of 6 | match |  |
| S | sclus1/size/weights/uniq/c2S/none/simple/base/remove | 0.60231618 | 0.60196839 | +0.06% | 0 of 6 | TP341 | #341 |
| S | sclus1/size/weights/uniq/rS2/none/simple/base/remove | 0.63929992 | 0.63929992 | +0.00% | 6 of 6 | match |  |
| S | srs/none/weights/uniq/c1S/none/simple/base/remove | 0.65794256 | 0.65794256 | +0.00% | 4 of 6 | match |  |
| S | srs/none/weights/uniq/c2S/none/simple/base/remove | 0.68008546 | 0.68008546 | -0.00% | 4 of 6 | match |  |
| S | srs/none/weights/uniq/rS2/none/simple/base/remove | 0.76769677 | 0.76769677 | +0.00% | 4 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/approx/L1/adjust | 0.57692703 | 0.57692703 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/approx/L1/average | 0.61146053 | 0.61146053 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/approx/L1/certainty | 0.57692703 | 0.57692703 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/approx/L1/remove | 0.57692703 | 0.57692703 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/full/L1/adjust | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/full/L1/average | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/full/L1/certainty | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/c1S/none/full/L1/remove | 0.55363788 | 0.55363788 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/approx/L1/adjust | 0.68617345 | 0.68617345 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/approx/L1/average | 0.76293884 | 0.76293884 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/approx/L1/certainty | 0.68533432 | 0.68533432 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/approx/L1/remove | 0.68533432 | 0.68533432 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/full/L1/adjust | 0.62220908 | 0.62220908 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/full/L1/average | 0.62220908 | 0.62220908 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/full/L1/certainty | 0.62220908 | 0.62220908 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/none/weights/uniq/rS2/none/full/L1/remove | 0.62220908 | 0.62220908 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/c1S/none/approx/L1/adjust | 0.55097975 | 0.55097975 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/c1S/none/approx/L1/average | 0.58100125 | 0.58100125 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/c1S/none/approx/L1/certainty | 0.55097975 | 0.55097975 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/c1S/none/approx/L1/remove | 0.55097975 | 0.55097975 | +0.00% | 2 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/c1S/none/full/L1/adjust | 0.58173784 | 0.57809558 | +0.63% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/c1S/none/full/L1/average | 0.58173784 | 0.57809558 | +0.63% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/c1S/none/full/L1/certainty | 0.58173784 | 0.57809558 | +0.63% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/c1S/none/full/L1/remove | 0.58173784 | 0.57809558 | +0.63% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/rS2/none/approx/L1/adjust | 0.63605795 | 0.63605795 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/rS2/none/approx/L1/average | 0.70665776 | 0.70665776 | -0.00% | 6 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/rS2/none/approx/L1/certainty | 0.6352281 | 0.6352281 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/rS2/none/approx/L1/remove | 0.6352281 | 0.6352281 | +0.00% | 6 of 6 | match |  |
| L1 | sclus1/size/weights/uniq/rS2/none/full/L1/adjust | 0.6572823 | 0.65023915 | +1.08% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/rS2/none/full/L1/average | 0.6572823 | 0.65023915 | +1.08% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/rS2/none/full/L1/certainty | 0.6572823 | 0.65023915 | +1.08% | 0 of 6 | TPFULLNH | PR #332 |
| L1 | sclus1/size/weights/uniq/rS2/none/full/L1/remove | 0.6572823 | 0.65023915 | +1.08% | 0 of 6 | TPFULLNH | PR #332 |
| L2 | sclus1/none/weights/uniq/c1S/none/approx/L2/adjust | 0.60155459 | 0.60155459 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/approx/L2/average | 0.62013552 | 0.62013552 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/approx/L2/certainty | 0.59488859 | 0.59488859 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/approx/L2/remove | 0.59488859 | 0.59488859 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/full/L2/adjust | 0.58587974 | 0.58587974 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/full/L2/average | 0.58587974 | 0.58587974 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/full/L2/certainty | 0.58587974 | 0.58587974 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S/none/full/L2/remove | 0.58587974 | 0.58587974 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/approx/L2/adjust | 0.86557337 | 0.86557337 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/approx/L2/average | 0.51336622 | 0.51336622 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/approx/L2/certainty | 0.44458819 | 0.44458819 | -0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/approx/L2/remove | 0.44458819 | 0.44458819 | -0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/full/L2/adjust | 0.86757518 | 0.86757518 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/full/L2/average | 0.86757518 | 0.86757518 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/full/L2/certainty | 0.86757518 | 0.86757518 | +0.00% | 6 of 6 | match |  |
| L2 | sclus1/none/weights/uniq/c1S1/none/full/L2/remove | 0.86757518 | 0.86757518 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/approx/L3/adjust | 0.77676985 | 0.77676985 | +0.00% | 3 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/approx/L3/average | 0.77531373 | 0.77531373 | +0.00% | 2 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/approx/L3/certainty | 0.76865381 | 0.76865381 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/approx/L3/remove | 0.76865381 | 0.76865381 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/full/L3/adjust | 0.7113424 | 0.7113424 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/full/L3/average | 0.7113424 | 0.7113424 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/full/L3/certainty | 0.7113424 | 0.7113424 | +0.00% | 6 of 6 | match |  |
| L3 | sclus1/none/weights/uniq/rS3/none/full/L3/remove | 0.7113424 | 0.7113424 | +0.00% | 6 of 6 | match |  |
