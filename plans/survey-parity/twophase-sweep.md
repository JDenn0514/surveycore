# Two-phase shape sweep

`survey_twophase` against `survey::twophase()` and `survey::twophase2()`,
over the design shapes that reach different code in
`R/variance-twophase.R`. Measured 2026-12-15 on `develop` at `3799493`,
`survey` 4.5, R 4.6.1, `surveytidy` 0.6.2.

**Result:** 381 shapes, 2,346 cells.

| Class | Cells |
|---|---|
| match | 1,058 |
| surveycore defect | 338 |
| `survey` defect | 662 |
| no reference | 288 |

Every cell that differs has a cause, and a script rule decides each
cause from a measurement. No cell is left unexplained.

**Issues filed:** #526 (`TPUSU2`) and #527 (`TPFULLREQ`). Comments on
#489 (explained by #341, can close) and #513 (a second cause shares its
cells).

**Tests:** `tests/testthat/test-oracle-twophase.R` (6 blocks, fast) and
`tests/testthat/test-oracle-twophase-shapes.R` (21 blocks, 2,490
expectations, skips on CRAN). Their fixtures are in
`tests/testthat/helper-oracle-twophase.R`.

## Rerun

```sh
Rscript plans/survey-parity/scripts/sweep-twophase.R           # about 3 min
Rscript plans/survey-parity/scripts/sweep-twophase.R evidence  # the checks below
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
| `TPUSU2` | surveycore defect | #526 (new) | 188 | 28 | -30% to +29% | Two-stage phase 1, approx, no fpc: the phase 1 term counts phase 2 PSUs for each PSU's phase 2 fraction; `survey` counts last-stage units (`cluster[, m]`). |
| `TPFULLREQ` | surveycore defect | #527 (new) | 54 | 9 | (refused) | `method = "full"` with no `ids2`, `strata2` or `probs2` stops with `surveycore_error_full_requires_phase2`, with or without `fpc2`; `survey` computes it. |
| `TPFPC1ONLY` | surveycore defect | #513 | 48 | 8 | -27% to +3% | Two-stage phase 1 with an fpc on stage 1 only: no stage 2 term. Shares cells with `TPUSU2`. |
| `TPFPC12` | surveycore defect | #512 | 48 | 8 | (error) | Two-stage phase 1 fpc on both stages: `subscript out of bounds`. |
| `TPSUBSET` | `survey` defect | none | 233 | 81 | -1% to +6% | Domain and group cells on approx. `survey`'s `[.twophase` marks out-of-domain rows as outside phase 2 (`x$subset[x$subset] <- i`) and cuts `prob` and `usu`, so the phase 1 term changes. surveycore equals `survey`'s whole-design form in every one of these cells. |
| `TPFULLNH` | `survey` defect | recorded in PR #332 | 275 | 43 | -41% to +6% | `method = "full"`, stratified phase 1 with an fpc, unequal unit counts per stratum. `Dcheck_multi_subset()` passes a row-length `sampsize` that `Dcheck_subset()` indexes by unit, so `survey` reads the stratum count from the wrong rows. |
| `TP341` | `survey` defect | #341 | 106 | 29 | -4% to +8% | Approx phase 1 term: `survey` pairs sorted PSU totals with row-order fractions, and takes the first row's fraction for a PSU that spans `strata2`. |
| `TPFRAC` | `survey` defect | #484 | 48 | 8 | -0.5% to +9% | Approx with a phase 1 fpc as fractions, where phase 2 leaves out phase 1 units: `survey` builds the population size from the phase 2 count. |
| `SV2STAGE` | no reference | none | 288 | 48 | | `survey::twophase2()` stops on every two-stage phase 1 (`replacement has length zero`, `replacement diagonal has wrong length`). |

The SE difference is surveycore's SE over `survey`'s, minus 1, over the
differing cells of the cause.

Cells by block and class:

| Block | match | surveycore defect | `survey` defect | no reference |
|---|---|---|---|---|
| A | 185 | 108 | 155 | 120 |
| B | 556 | 212 | 344 | 156 |
| W | 20 | 6 | 34 | 12 |
| N | 28 | 0 | 20 | 0 |
| S | 20 | 12 | 22 | 0 |
| L1 | 112 | 0 | 80 | 0 |
| L2 | 96 | 0 | 0 | 0 |
| L3 | 41 | 0 | 7 | 0 |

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

**`TPFULLREQ`.** surveycore's own `.twophase_full_var()`, with the check
bypassed, gives `survey`'s SE: 0.7565518415 on both sides for
`srs/none/.../r0/none/full` and `srs/none/.../r0/size/full`.

**`TPUSU2`.** Given surveycore's PSU-level fractions as `ph2prob`,
`survey:::svyrecvar.phase1()` returns surveycore's phase 1 term. The phase
2 terms already agree.

| Shape | Phase 1 sc | Phase 1 sv | sv with PSU fractions | Phase 2 (both) |
|---|---|---|---|---|
| `clus2/none/.../rS2/none/approx` | 0.42139755 | 0.37007207 | 0.42139755 | 0.020495207 |
| `clus2/none/.../c2S/none/approx` | 0.43044376 | 0.26086417 | 0.43044376 | 0.19734519 |
| `sclus2/none/.../rS2/none/approx` | 0.45806415 | 0.40233076 | 0.45806415 | 0.020495207 |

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

- #526 (new, `bug`): `TPUSU2`. The issue asks for a decision. `survey`'s
  last-stage fraction mixes stages, and its value then depends on row order.
- #527 (new, `bug`): `TPFULLREQ`. The issue asks for a decision: remove
  the check, or accept `fpc2` and keep the refusal for a bare phase 2.
- #489, comment: explained by #341, so the issue can close as a duplicate.
- #513, comment: its cells also carry `TPUSU2`. With phase 2 taking whole
  PSUs (no `TPUSU2`), the stage-1-only fpc gives -6.4%. With rows in phase
  2 it gives -3.5%, where `TPUSU2` alone is +5.5%. Fix the two together.

No issue for the `survey` defects. `TPSUBSET` is new as a recorded finding.
It changes how to write a two-phase domain oracle: on an approx design,
compare against the whole-design form, not against `subset()` or `svyby()`.

## Oracle tests

Both files build their designs once. Neither file hands `survey` a number
that surveycore computed. Both assert the estimate, the SE and both CI
bounds.

- `test-oracle-twophase.R` (no `skip_on_cran()`, 68 expectations, 6
  blocks): approx `sclus1` with fpc and nested `strata2`; approx with
  `ids2 = ssu`; full with `ids2 = psu`; a lonely phase 2 PSU under
  `adjust`; approx group cells; approx domain cells.
- `test-oracle-twophase-shapes.R` (file-level `skip_on_cran()`, 21 blocks,
  2,490 expectations, about 45 s): every one-stage phase 1 under
  approx; fractions where phase 2 holds every PSU; two-stage phase 1 with
  whole PSUs in phase 2; `probs`; `nest`; every phase 2 shape and `fpc2`
  form under approx and full; simple; the three lonely frames under four
  options and both methods; domain and group cells on 20 shapes; and
  `get_freqs()`, `get_ratios()`, `get_quantiles()`, `get_variance()` and
  `survey_glm()` on three shapes.

The test frame uses padded labels, so `TP341` cannot move a result. It
cannot hide a surveycore change either, because surveycore's results do
not depend on labels. Domain and group cells compare against the
whole-design form on both methods. One full-method block compares domains
against `subset()` too, where `survey` is correct.

Left out until fixed: `TPUSU2`, `TPFPC1ONLY`, `TPFPC12` and `TPFULLREQ`
shapes. Also left out, because `survey` is no valid oracle there:
`TPFULLNH`, `TPFRAC`, `rX` under approx, and `SV2STAGE`.
`get_covariance()` and `get_corr()` match on the approx shape but have no
test here. Their `survey` reference needs the harness's `svycontrast()`
step.

Break-it check: scaling `.twophase_phase1_var()`, `.twophase_phase2_var()`
or `.twophase_full_var()` by `1 + 1e-6` turns 22, 22 and 14 of the 27
blocks red.

## Shape table

The whole-sample `get_means()` SE for every shape. "Means and totals"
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
| A | clus2/frac/weights/uniq/c1S/none/approx/base/remove | 0.55099771 | 0.60718052 | -9.25% | 0 of 6 | TPFPC1ONLY | #513 |
| A | clus2/frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/frac/weights/uniq/rS2/none/approx/base/remove | 0.62780122 | 0.65089446 | -3.55% | 0 of 6 | TPFPC1ONLY | #513 |
| A | clus2/frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/none/weights/uniq/c1S/none/approx/base/remove | 0.56784222 | 0.56725127 | +0.10% | 0 of 6 | TP341 | #341 |
| A | clus2/none/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/none/weights/uniq/rS2/none/approx/base/remove | 0.66475015 | 0.63033215 | +5.46% | 0 of 6 | TPUSU2 | #526 |
| A | clus2/none/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12frac/weights/uniq/c1S/none/approx/base/remove |  | 0.57761282 |  | 0 of 6 | TPFPC12 | #512 |
| A | clus2/s12frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12frac/weights/uniq/rS2/none/approx/base/remove |  | 0.62406595 |  | 0 of 6 | TPFPC12 | #512 |
| A | clus2/s12frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12size/weights/uniq/c1S/none/approx/base/remove |  | 0.57276015 |  | 0 of 6 | TPFPC12 | #512 |
| A | clus2/s12size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/s12size/weights/uniq/rS2/none/approx/base/remove |  | 0.62435455 |  | 0 of 6 | TPFPC12 | #512 |
| A | clus2/s12size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/size/weights/uniq/c1S/none/approx/base/remove | 0.55099771 | 0.58872773 | -6.41% | 0 of 6 | TPFPC1ONLY | #513 |
| A | clus2/size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | clus2/size/weights/uniq/rS2/none/approx/base/remove | 0.62780122 | 0.65089446 | -3.55% | 0 of 6 | TPFPC1ONLY | #513 |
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
| A | sclus2/frac/weights/uniq/c1S/none/approx/base/remove | 0.54837498 | 0.6308903 | -13.08% | 0 of 6 | TPFPC1ONLY | #513 |
| A | sclus2/frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/frac/weights/uniq/rS2/none/approx/base/remove | 0.63929992 | 0.67640295 | -5.49% | 0 of 6 | TPFPC1ONLY | #513 |
| A | sclus2/frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/none/weights/uniq/c1S/none/approx/base/remove | 0.57623108 | 0.57623108 | +0.00% | 2 of 6 | match |  |
| A | sclus2/none/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/none/weights/uniq/rS2/none/approx/base/remove | 0.69177984 | 0.6502983 | +6.38% | 0 of 6 | TPUSU2 | #526 |
| A | sclus2/none/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12frac/weights/uniq/c1S/none/approx/base/remove |  | 0.58752927 |  | 0 of 6 | TPFPC12 | #512 |
| A | sclus2/s12frac/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12frac/weights/uniq/rS2/none/approx/base/remove |  | 0.64011741 |  | 0 of 6 | TPFPC12 | #512 |
| A | sclus2/s12frac/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12size/weights/uniq/c1S/none/approx/base/remove |  | 0.58142948 |  | 0 of 6 | TPFPC12 | #512 |
| A | sclus2/s12size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/s12size/weights/uniq/rS2/none/approx/base/remove |  | 0.64055071 |  | 0 of 6 | TPFPC12 | #512 |
| A | sclus2/s12size/weights/uniq/rS2/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/size/weights/uniq/c1S/none/approx/base/remove | 0.54837498 | 0.60464004 | -9.31% | 0 of 6 | TPFPC1ONLY | #513 |
| A | sclus2/size/weights/uniq/c1S/none/full/base/remove |  |  |  | 0 of 6 | SV2STAGE |  |
| A | sclus2/size/weights/uniq/rS2/none/approx/base/remove | 0.63929992 | 0.67640295 | -5.49% | 0 of 6 | TPFPC1ONLY | #513 |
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
| B | sclus1/none/weights/uniq/r0/frac/full/base/remove |  | 0.62516676 |  | 0 of 6 | TPFULLREQ | #527 |
| B | sclus1/none/weights/uniq/r0/none/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/none/full/base/remove |  | 0.62516676 |  | 0 of 6 | TPFULLREQ | #527 |
| B | sclus1/none/weights/uniq/r0/probs2/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/probs2/full/base/remove | 0.62516676 | 0.62516676 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/size/approx/base/remove | 0.68258319 | 0.68258319 | +0.00% | 6 of 6 | match |  |
| B | sclus1/none/weights/uniq/r0/size/full/base/remove |  | 0.62516676 |  | 0 of 6 | TPFULLREQ | #527 |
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
| B | sclus1/size/weights/uniq/r0/frac/full/base/remove |  | 0.65307971 |  | 0 of 6 | TPFULLREQ | #527 |
| B | sclus1/size/weights/uniq/r0/none/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/none/full/base/remove |  | 0.65307971 |  | 0 of 6 | TPFULLREQ | #527 |
| B | sclus1/size/weights/uniq/r0/probs2/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/probs2/full/base/remove | 0.65899116 | 0.65307971 | +0.91% | 0 of 6 | TPFULLNH | PR #332 |
| B | sclus1/size/weights/uniq/r0/size/approx/base/remove | 0.63117098 | 0.63117098 | +0.00% | 6 of 6 | match |  |
| B | sclus1/size/weights/uniq/r0/size/full/base/remove |  | 0.65307971 |  | 0 of 6 | TPFULLREQ | #527 |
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
| B | srs/none/weights/uniq/r0/frac/full/base/remove |  | 0.75655184 |  | 0 of 6 | TPFULLREQ | #527 |
| B | srs/none/weights/uniq/r0/none/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/none/full/base/remove |  | 0.75655184 |  | 0 of 6 | TPFULLREQ | #527 |
| B | srs/none/weights/uniq/r0/probs2/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/probs2/full/base/remove | 0.75655184 | 0.75655184 | +0.00% | 6 of 6 | match |  |
| B | srs/none/weights/uniq/r0/size/approx/base/remove | 0.77016769 | 0.77016769 | -0.00% | 4 of 6 | match |  |
| B | srs/none/weights/uniq/r0/size/full/base/remove |  | 0.75655184 |  | 0 of 6 | TPFULLREQ | #527 |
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
