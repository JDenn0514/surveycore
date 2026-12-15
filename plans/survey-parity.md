# survey parity inventory

Phase 1 of 2. This file records, for every analysis function, design, subset
and data edge case, whether surveycore's output matches the `survey` package.
Phase 2 writes the missing oracle and golden-value tests from it, in new files
named `tests/testthat/test-oracle-<family>.R`.

## Goals

1. Find every existing mismatch with `survey`, such as the nonprob domain
   SEs of #437 and #438, and file each one as an issue. The broad measurement
   in the tables below serves this goal: each function is measured on each
   design route at least once, because a per-function cell can hide a bug.
2. Make a later speed-up safe. Phase 2 writes two kinds of test from this
   file:
   - oracle tests, one per code path, from the "needs a test" list in
     §Test plan;
   - golden-value tests that store the current outputs over many
     combinations (functions × routes × subsets × edge cases) and fail when
     any number moves. §Golden combinations lists them per function, and
     prefers cells that agree with `survey`, so each stored value is
     already checked.

Measured on `develop` at `14938c1`, R 4.6.1, `survey` 4.5, `surveytidy` 0.6.2,
on 2026-12-14. surveycore was loaded from source with `pkgload::load_all()`.

## How to read and re-run this file

- `plans/survey-parity/scripts/` holds one script per function family
  (`means.R`, `totals.R`, `ratios.R`, `freqs.R`, `quantiles.R`,
  `variance.R` with covariance, `corr.R`, `effective-n.R`, `methods.R`,
  `glm.R`, `diffs.R`, `ttest.R` with pairwise, `anova.R`), plus
  `_harness.R` (frame, paired designs, subsets, comparator), `_models.R`
  (shared code of the four model scripts), `build-summary.R`,
  `build-plan.R`, `repro.R` (minimal reproductions), and `show.R` /
  `nonagree.R` (print result rows).
- Run a family from the package root:
  `Rscript plans/survey-parity/scripts/means.R`. It writes
  `plans/survey-parity/results/means.csv`: one row per output per cell, with
  the relative difference and the values on both sides. The result files
  are not committed (9 MB); the four model scripts take about 40 minutes,
  the others about 15 minutes together.
- Then `Rscript plans/survey-parity/scripts/build-summary.R` rebuilds
  `plans/survey-parity/cells.csv` (one row per cell, with status, root cause,
  outputs compared, maximum difference and covering tests) and the tables
  below the `tables:start` marker.
- Then `Rscript plans/survey-parity/scripts/build-plan.R` rebuilds
  §Test plan and `plans/survey-parity/test-plan.csv`, and adds the planned
  test of each cell to `cells.csv`.
- `plans/survey-parity/causes.csv` maps non-agreeing rows to root causes. A
  row no rule matches shows as `D:UNCLASSIFIED`. There are none.
- `plans/survey-parity/routes.md` is the route map: the code each function
  runs per design class, with `file:line`.
- `plans/survey-parity/results/models-findings.md` describes the model
  causes, with reproductions.
- `plans/survey-parity/existing-oracle-tests.tsv` lists the 658 existing test
  blocks that compare an analysis output with `survey` or with a saved golden
  value, with the outputs each one asserts.

The comparison follows `.claude/rules/testing-surveycore.md` §The oracle rule:
both sides from one frame, the same weight and replicate columns, the same
`type` and an explicit `mse`; no `scale` on either side; one literal `rscales`
(JKn) and `rho` (Fay) on both sides. Tolerances are the ones the rule sets:
estimate 1e-10, SE and variance 1e-8, CI bound 1e-6, df and `n` exact. The
difference is testthat's mean relative difference.

## Status codes

| Code | Status | Meaning |
|---|---|---|
| `C` | covered | An existing oracle test asserts the cell against `survey`, on the estimate, the SE and the CI. |
| `Cp` | partly covered | An existing test asserts the cell, but not all of estimate, SE and CI, or it feeds surveycore's numbers to `survey`. |
| `A` | agrees, no test | Measured here: every compared output is inside tolerance. No existing test asserts it. |
| `D:<cause>` | differs | Outside tolerance. The cause id is in the root-cause table, with its issue. |
| `DD:<cause>` | differs by design | Outside tolerance for a recorded reason (an archived decision or a `survey` defect). No surveycore issue. |
| `N:<cause>` | no survey equivalent | `survey` has no counterpart, or returns no usable value (an error, `NaN`, or 0 for an empty domain). The cause id says which, and names the nearest reference. |
| `X:<class>` | not applicable | surveycore refuses the combination by design. The error class is given (`X:lonely_psu` is `surveycore_error_lonely_psu`). |

All `NP_*` cells are `N`, because `survey` has no non-probability class.
`N:NEAREST_AGREES` means the nearest reference (`svydesign(ids = ~1)` or
`svrepdesign()` on the same replicate columns, as #437 and #438 used) agrees
inside tolerance, so a phase 2 test can assert against it.

## Summary

- **Tests needed: 262** (§Test plan). 36 shared-engine tests run
  `get_means()` and `get_totals()` once per design variant; 71
  function-route tests cover each function's own cell code once per route;
  43 option tests, 107 edge tests and 5 result-method tests cover the rest.
- **The planned tests assert 1,936 cells directly. The shared tests cover
  8,021 more cells**: those cells reach the same engine or helper lines as a
  planned test, and the function has no own code for that design or subset.
  482 cells are refusals by design and stay with the existing error-class
  tests.
- **Measured: 10,439 cells**, 14 functions plus the `survey_glm()` and
  result methods, on 39 design keys and 11 subsets.

| Status | Cells |
|---|---|
| `C` covered | 48 |
| `Cp` partly covered | 59 |
| `A` agrees, no test | 4,825 |
| `D` differs | 3,302 |
| `DD` differs by design | 419 |
| `N` no survey equivalent | 1,304 (421 of them agree with the nearest reference) |
| `X` not applicable | 482 |

A cell counts as `D` when any one of its outputs differs. Most `D` cells in
the model families differ on one output (`df` in `get_diffs()`; `AIC()`,
`predict()` SE, `df.residual()` or `deviance()` in `survey_glm()`), and
their estimate and SE agree.

**Issues filed: 19.** #447 to #451 and #453 to #466, one per root cause
(§Root causes). #443 (nonprob GLM df) was already open and is being fixed.

**Gaps, most risk first.** Phase 2 should take these first:

1. Nonprob routes 5 and 6, every function (`FN-*-R5`, `FN-*-R6`). #437 and
   #438 were domain bugs on these routes. Each function has its own SRS
   formula on route 5 (7 copies), and no `survey` class to check against;
   the nearest reference agrees on 421 cells and no test asserts any of them.
2. Calibrated route 2 for the functions that skip the calibration
   projection: `get_variance()`, `get_covariance()`, `get_corr()` (#449) and
   `survey_glm()` with the four functions built on it (#453). Write these
   tests with the fixes.
3. Replicate types and `mse` (`SE-R_*`). The engine is shared, but no test
   asserts SE and CI for most type × mse pairs against `survey`. `type` acts
   only at construction, through `scale` and `rscales`.
4. FPC without weights (#447) and the lonely-PSU options (`SE-LONELY-*`):
   the engine agrees with `survey` for every option, and no oracle test
   holds `adjust`, `average` or `certainty`.
5. Functions with their own replicate or Taylor code: `get_ratios()` (own
   replicate cell and stacked SE step), `get_quantiles()` (own Woodruff
   columns), Pearson `get_corr()` (own pair functions on every route, #450),
   latent `get_corr()` (#463, #464; no `survey` equivalent).
6. Two-phase `approx` and `simple` (#465, #466): phase 1 has its own loop,
   apart from the Taylor engine.
7. `survey_glm()` methods: `predict()`, `df.residual()`, `AIC()`,
   `deviance()` (#454 to #457). No test asserts them against `svyglm()`.

Not a mismatch, and not filed: the Pearson `p_value` of `get_corr()` is the
SRS t test on `n - 2` df (`R/analysis-corr.R:695-704`), as the help page
says. It ignores the design SE. `survey` has no correlation test to compare
with.

## Route map

`plans/survey-parity/routes.md` traces each function's estimate and variance
code per route, with `file:line` for every step. Routes:

| Route | Design class | Representative design for the tests |
|---|---|---|
| R1 | `survey_taylor`, no calibration | `T_sc` |
| R2 | `survey_taylor` with calibration (linear, post-stratified, raked share one code path) | `CAL_lin` |
| R3 | `survey_replicate` (every type: `type` acts only at construction) | `R_JK1_mse` |
| R4 | `survey_twophase` (`approx` and `simple` share code; `full` splits) | `TP_full` |
| R5 | `survey_nonprob` without replicate weights (SRS fallback) | `NP_wt` |
| R6 | `survey_nonprob` with replicate weights (route 3 code) | `NP_JK1` |

Variance code per function and route. "Engine" is one shared engine:
`.svy_recvar()` (Taylor), `.svy_rep_var()` (replicate), `.twophasevar()`
(two-phase). "Own" names the function's own code before the engine.

| Function | R1 | R2 | R3 | R4 | R5 | R6 |
|---|---|---|---|---|---|---|
| `get_means()` | own cell, stacked engine | + projection, df − rank | own cell | own cell | own SRS | as R3 |
| `get_totals()` | own cell, stacked engine | + projection | own cell | own cell | own SRS | as R3 |
| `get_freqs()` | own cell, stacked engine | + projection | own cell | own cell | own SRS | as R3 |
| `get_ratios()` | own stacked SE step | via totals cell | own ratio cell | via totals cell | via totals cell | as R3, no NA warning |
| `get_quantiles()` | Woodruff via means cell | via means cell | via means cell | via means cell | via means cell | via means cell |
| `get_variance()` | own cell | **no projection** | own cell | own cell | own SRS | as R3 |
| `get_covariance()` | own cell | **no projection** | own cell | own cell | own SRS | as R3 |
| `get_corr()` Pearson | own 3-column pair | **no projection** | own pair loop | own polarization | own SRS | as R3 |
| `get_corr()` latent | own numerical IF | **no projection** | own refits, `mse = TRUE` fixed | refused | refused | as R3 |
| `get_effective_n()` | Kish: weights only; deff: `get_means()` | same | same | own phase-2 weights | same | same |
| `survey_glm()` | sandwich, engine | **no projection** | own refits, own `mse` copy | own polarization | own SRS sandwich | as R3 |
| `get_diffs()`, `get_t_test()`, `get_pairwise()`, `get_anova()` | through `survey_glm()`; own df and `n` code | same | same | same | same | same |

Design variants (strata, clusters, `nest`, multistage, FPC, lonely-PSU
options, replicate type, `scale`, `rscales`, `mse`) are handled in the
shared engine for every function, with three exceptions: `survey_glm()`
has its own copy of the `mse` rule, latent `get_corr()` ignores `mse`
(#464), and two-phase `approx` phase 1 has its own loop that ignores the
lonely-PSU option (#465). Domains and groups go through shared helpers
(`.apply_domain()`, `.build_group_combos()`), and each function's own cell
code applies the domain mask.

## Test plan

How the plan was made:

1. **Shared engine (`SE-*`).** One test per design variant, through
   `get_means()` and `get_totals()`: every Taylor design, each lonely-PSU
   option, each calibration kind, each replicate type (with `mse = TRUE`
   and `FALSE` in one test), each two-phase method, each nonprob design.
   Other functions on those designs count as covered by the engine test,
   unless they have their own code for the variant.
2. **Function route (`FN-<fun>-<route>`).** One test per function per
   route, on the route's representative design, on the whole sample, the
   domain column and one group: the subsets that the function's own cell
   code handles. `FN-means-*` and `FN-totals-*` also hold the subsets that
   only shared helpers handle (`dom_filter`, `grp2`, `grp_dom`,
   `dom_dropstrata`, `dom_lonely`), so the other functions' cells on those
   subsets count as covered. `survey_glm()` and the functions built on it
   get one more test on `R_JK1_nomse`, for their own `mse` code.
3. **Options (`OPT-*`) and edges (`EDGE-*`).** One test per function per
   option or edge that reaches its own code, looped over the
   representative designs (and `TP_approx`, where the edge runs measured
   two-phase). `conf_level` on the functions that use
   `.add_variance_cols()`, `labelled` outcomes and `NA` in the group are
   shared, and one `get_means()` test covers them.
4. **Result methods (`METH-*`).** One test per result type, over the six
   representative designs.

`Rscript plans/survey-parity/scripts/build-plan.R` (after
`build-summary.R`) rebuilds this section and `test-plan.csv`, and adds the
plan columns to `cells.csv`.

### Test layout for phase 2

- Oracle tests (the "needs a test" list below) assert against `survey` and
  run everywhere: no `skip_on_cran()`.
- Fast-loop golden tests: the cells in §Fast-loop golden cells, about one
  per function per route (`golden_fast` in `cells.csv`). They run in
  `.claude/scripts/test-fast.R`.
- Full golden sweep: every other cell in §Golden combinations, in files
  with a file-level `skip_on_cran()`. They still run in `devtools::test()`
  and in CI.
- Each file builds each paired design once. One block per family calls an
  analysis twice on the same design, and once on a fresh copy, and asserts
  the three results are identical. That catches hidden state that a
  speed-up (a cache on the design, for example) might add.

Measured cost (`scripts/timing.R`, one R process, on the machine that made this inventory):

| Step | Time |
|---|---|
| Build all 41 paired designs (surveycore and survey sides) | 2 s |
| `get_means()`, 164 cells (41 designs × whole, domain, 1 and 2 groups) | 2.6 s surveycore (16 ms a cell), 2.5 s survey |
| `get_quantiles()`, the same 164 cells | 5.9 s surveycore (36 ms a cell), 4.6 s survey |

At 15 to 40 ms a cell, the about 6,000 descriptive cells of the golden
sweep take 1.5 to 4 minutes of surveycore time in one process. The 1,936
oracle cells take 1 to 2.5 minutes, both sides together. The
model families were not timed: a `survey_glm()` call on a replicate design
refits once per replicate, so expect those cells to cost several times
more. `devtools::test()` spreads files over its workers, so the wall-clock
cost is smaller when the sweep is split over several files.

<!-- plan:start -->
### Counts

- Planned tests: **262**. 102 of them are blocked by an open issue: write them after the fix.
- Measured cells: 10439. 482 are refusals by design (X) and stay with the existing error-class tests.
- The planned tests assert 1936 cells directly.
- The shared tests cover 8021 more cells: the cell reaches the same engine or helper lines as a planned test, and the function has no own code for that design or subset. 2632 of them differ from survey today. Most are model cells where one output differs (the df of get_diffs(), #458; the AIC() or predict() SE of survey_glm()). They count as covered once the issue is fixed.
- 293 of the direct cells have no survey reference (an empty domain, an all-NA outcome, a NaN in survey). Their tests assert surveycore's documented value, not an oracle.
- 670 direct cells differ from survey today. A test that holds one is blocked until its issue is fixed; the other outputs of the cell can be asserted now.

| Kind | Tests | Meaning |
|---|---|---|
| `SE` | 36 | shared engine (get_means and get_totals, one design each) |
| `FN` | 71 | function route (own cell code: whole, domain, one group) |
| `OPT` | 43 | function option |
| `EDGE` | 107 | subset or data edge with own code |
| `METH` | 5 | result methods (coef, vcov, confint) |

### Needs a test

One row per planned test. `Direct` cells are the ones the test asserts; `shared` cells are the ones it covers through shared code. `Agree`, `differ` and `no ref` split the direct cells by status. `plans/survey-parity/test-plan.csv` has the same rows, and the `test` column of `plans/survey-parity/cells.csv` names the test for each cell.

| Test | Functions | Designs | Subsets | Variants | Direct | Shared | Agree | Differ | No ref | Blocked by |
|---|---|---|---|---|---|---|---|---|---|---|
| `SE-CAL_lin` | get_means get_totals | CAL_lin | whole | default | 2 | 0 | 1 | 0 | 0 |  |
| `SE-CAL_post` | get_means get_totals | CAL_post | whole | default | 2 | 144 | 1 | 0 | 0 |  |
| `SE-CAL_rake` | get_means get_totals | CAL_rake | whole | default | 2 | 144 | 1 | 0 | 0 |  |
| `SE-LONELY-adjust` | get_means get_totals | LONELY_adjust | whole | default | 2 | 46 | 2 | 0 | 0 |  |
| `SE-LONELY-average` | get_means get_totals | LONELY_average | whole | default | 2 | 46 | 2 | 0 | 0 |  |
| `SE-LONELY-certainty` | get_means get_totals | LONELY_certainty | whole | default | 2 | 46 | 2 | 0 | 0 |  |
| `SE-LONELY-remove` | get_means get_totals | LONELY_remove | whole | default | 2 | 46 | 2 | 0 | 0 |  |
| `SE-NP_boot` | get_means get_totals | NP_boot | whole | default | 2 | 220 | 0 | 0 | 2 |  |
| `SE-NP_JK1` | get_means get_totals | NP_JK1 | whole | default | 2 | 0 | 2 | 0 | 0 |  |
| `SE-NP_JKn` | get_means get_totals | NP_JKn | whole | default | 2 | 145 | 2 | 0 | 0 |  |
| `SE-NP_wt` | get_means get_totals | NP_wt | whole | default | 2 | 0 | 2 | 0 | 0 |  |
| `SE-R_ACS` | get_means get_totals | R_ACS_mse R_ACS_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_boot` | get_means get_totals | R_boot_mse R_boot_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_BRR` | get_means get_totals | R_BRR_mse R_BRR_nomse | whole | default | 4 | 365 | 4 | 0 | 0 |  |
| `SE-R_Fay` | get_means get_totals | R_Fay_mse R_Fay_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_JK1` | get_means get_totals | R_JK1_mse R_JK1_nomse | whole | default | 4 | 212 | 4 | 0 | 0 |  |
| `SE-R_JK2` | get_means get_totals | R_JK2_mse R_JK2_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_JKn` | get_means get_totals | R_JKn_mse R_JKn_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_other` | get_means get_totals | R_other_mse R_other_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-R_SDR` | get_means get_totals | R_SDR_mse R_SDR_nomse | whole | default | 4 | 290 | 4 | 0 | 0 |  |
| `SE-T_clus` | get_means get_totals | T_clus | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_clus_fpc` | get_means get_totals | T_clus_fpc | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_multi` | get_means get_totals | T_multi | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_multi_fpc1` | get_means get_totals | T_multi_fpc1 | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_multi_fpc2` | get_means get_totals | T_multi_fpc2 | whole | default | 2 | 144 | 0 | 2 | 0 | #447 |
| `SE-T_probs` | get_means get_totals | T_probs | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_sc` | get_means get_totals | T_sc | whole | default | 2 | 0 | 2 | 0 | 0 |  |
| `SE-T_sc_fpc` | get_means get_totals | T_sc_fpc | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_srs` | get_means get_totals | T_srs | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_srs_fpc` | get_means get_totals | T_srs_fpc | whole | default | 2 | 144 | 1 | 1 | 0 | #447 |
| `SE-T_strat` | get_means get_totals | T_strat | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_strat_fpc` | get_means get_totals | T_strat_fpc | whole | default | 2 | 144 | 2 | 0 | 0 |  |
| `SE-T_wt` | get_means get_totals | T_wt | whole | default | 2 | 219 | 2 | 0 | 0 |  |
| `SE-TP_approx` | get_means get_totals | TP_approx | whole | default | 2 | 58 | 0 | 0 | 0 |  |
| `SE-TP_full` | get_means get_totals | TP_full | whole | default | 2 | 0 | 2 | 0 | 0 |  |
| `SE-TP_simple` | get_means get_totals | TP_simple | whole | default | 2 | 141 | 0 | 0 | 0 |  |
| `FN-corr-R1` | get_corr | T_sc | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #450 |
| `FN-corr-R2` | get_corr | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #449 |
| `FN-corr-R3` | get_corr | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #450 |
| `FN-corr-R4` | get_corr | TP_full | dom_col grp1 whole | default | 3 | 0 | 0 | 0 | 3 |  |
| `FN-corr-R5` | get_corr | NP_wt | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #450 |
| `FN-corr-R6` | get_corr | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #450 |
| `FN-covariance-R1` | get_covariance | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-covariance-R2` | get_covariance | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #449 |
| `FN-covariance-R3` | get_covariance | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-covariance-R4` | get_covariance | TP_full | dom_col grp1 whole | default | 3 | 0 | 0 | 0 | 3 |  |
| `FN-covariance-R5` | get_covariance | NP_wt | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-covariance-R6` | get_covariance | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-diffs-R1` | get_diffs | T_sc | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #458 |
| `FN-diffs-R2` | get_diffs | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #453 #458 |
| `FN-diffs-R3` | get_diffs | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #458 |
| `FN-diffs-R3-nomse` | get_diffs | R_JK1_nomse | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #458 |
| `FN-diffs-R4` | get_diffs | TP_full | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #458 #459 |
| `FN-diffs-R5` | get_diffs | NP_wt | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #443 #458 |
| `FN-diffs-R6` | get_diffs | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #443 #458 |
| `FN-effective_n-R1` | get_effective_n | T_sc | dom_col grp1 whole | default | 3 | 12 | 3 | 0 | 0 |  |
| `FN-effective_n-R4` | get_effective_n | TP_full | dom_col grp1 whole | default | 3 | 0 | 2 | 0 | 1 |  |
| `FN-freqs-R1` | get_freqs | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-freqs-R2` | get_freqs | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-freqs-R3` | get_freqs | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-freqs-R4` | get_freqs | TP_full | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-freqs-R5` | get_freqs | NP_wt | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-freqs-R6` | get_freqs | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-glm-R1` | survey_glm | T_sc | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #454 #455 #456 #457 |
| `FN-glm-R2` | survey_glm | CAL_lin | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #453 #454 #455 #456 #457 |
| `FN-glm-R3` | survey_glm | R_JK1_mse | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #454 #455 #456 #457 |
| `FN-glm-R3-nomse` | survey_glm | R_JK1_nomse | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #454 #455 #456 #457 |
| `FN-glm-R4` | survey_glm | TP_full | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #454 #455 #456 #457 |
| `FN-glm-R5` | survey_glm | NP_wt | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #443 #454 #456 #457 |
| `FN-glm-R6` | survey_glm | NP_JK1 | dom_col whole | default | 2 | 0 | 0 | 2 | 0 | #443 #454 #455 #456 #457 |
| `FN-means-R1` | get_means | T_sc | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 749 | 7 | 0 | 0 |  |
| `FN-means-R2` | get_means | CAL_lin | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 164 | 0 | 0 | 0 |  |
| `FN-means-R3` | get_means | R_JK1_mse | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 1034 | 7 | 0 | 0 |  |
| `FN-means-R4` | get_means | TP_full | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 164 | 7 | 0 | 0 |  |
| `FN-means-R5` | get_means | NP_wt | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 48 | 7 | 0 | 0 |  |
| `FN-means-R6` | get_means | NP_JK1 | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 164 | 7 | 0 | 0 |  |
| `FN-quantiles-R1` | get_quantiles | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-quantiles-R2` | get_quantiles | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-quantiles-R3` | get_quantiles | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-quantiles-R4` | get_quantiles | TP_full | dom_col grp1 whole | default | 3 | 0 | 2 | 0 | 1 |  |
| `FN-quantiles-R5` | get_quantiles | NP_wt | dom_col grp1 whole | default | 3 | 0 | 0 | 0 | 3 |  |
| `FN-quantiles-R6` | get_quantiles | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 0 | 0 | 3 |  |
| `FN-ratios-R1` | get_ratios | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ratios-R2` | get_ratios | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ratios-R3` | get_ratios | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ratios-R4` | get_ratios | TP_full | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ratios-R5` | get_ratios | NP_wt | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ratios-R6` | get_ratios | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-totals-R1` | get_totals | T_sc | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-totals-R2` | get_totals | CAL_lin | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-totals-R3` | get_totals | R_JK1_mse | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-totals-R4` | get_totals | TP_full | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-totals-R5` | get_totals | NP_wt | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-totals-R6` | get_totals | NP_JK1 | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp1... | default | 7 | 0 | 7 | 0 | 0 |  |
| `FN-ttest-R1` | get_t_test | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ttest-R2` | get_t_test | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #453 |
| `FN-ttest-R3` | get_t_test | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ttest-R3-nomse` | get_t_test | R_JK1_nomse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-ttest-R4` | get_t_test | TP_full | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #460 |
| `FN-ttest-R5` | get_t_test | NP_wt | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #443 |
| `FN-ttest-R6` | get_t_test | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #443 |
| `FN-variance-R1` | get_variance | T_sc | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-variance-R2` | get_variance | CAL_lin | dom_col grp1 whole | default | 3 | 0 | 0 | 3 | 0 | #449 |
| `FN-variance-R3` | get_variance | R_JK1_mse | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-variance-R4` | get_variance | TP_full | dom_col grp1 whole | default | 3 | 0 | 0 | 0 | 3 |  |
| `FN-variance-R5` | get_variance | NP_wt | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `FN-variance-R6` | get_variance | NP_JK1 | dom_col grp1 whole | default | 3 | 0 | 3 | 0 | 0 |  |
| `OPT-anova-fit_form` | get_anova | CAL_lin NP_wt T_sc TP_approx | dom_col whole | fit_form | 8 | 0 | 1 | 6 | 0 | #443 #453 #462 |
| `OPT-anova-LRT_Chisq` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | LRT_Chisq | 14 | 0 | 5 | 8 | 0 | #453 #462 |
| `OPT-anova-LRT_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col dom_dropstrata dom_filter dom_lonely whole | LRT_F | 35 | 0 | 3 | 31 | 0 | #443 #453 #462 |
| `OPT-anova-nested_LRT_Chisq` | get_anova | CAL_lin NP_wt T_sc TP_approx | dom_col whole | nested_LRT_Chisq | 8 | 0 | 2 | 5 | 0 | #453 #462 |
| `OPT-anova-nested_LRT_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | nested_LRT_F | 14 | 0 | 3 | 10 | 0 | #443 #453 #462 |
| `OPT-anova-nested_Wald_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | nested_Wald_F | 14 | 0 | 6 | 6 | 0 | #443 #453 |
| `OPT-anova-null_Wald` | get_anova | CAL_lin NP_wt T_sc TP_approx | dom_col whole | null_Wald | 8 | 0 | 2 | 4 | 0 | #443 #453 |
| `OPT-anova-qb_LRT_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | qb_LRT_F | 14 | 0 | 0 | 13 | 0 | #443 #453 #456 #462 |
| `OPT-anova-qb_Wald_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | qb_Wald_F | 14 | 0 | 1 | 11 | 0 | #443 #453 #456 |
| `OPT-anova-Wald_Chisq` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | Wald_Chisq | 14 | 0 | 10 | 2 | 0 | #453 |
| `OPT-anova-Wald_F` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | Wald_F | 14 | 0 | 6 | 6 | 0 | #443 #453 |
| `OPT-anova_fit-anova_method` | anova.survey_glm_fit | CAL_lin NP_wt T_sc TP_approx | dom_col whole | anova_method | 8 | 0 | 1 | 6 | 0 | #443 #453 #462 |
| `OPT-corr-conf90` | get_corr | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | conf90 | 12 | 0 | 0 | 9 | 3 | #449 #450 |
| `OPT-diffs-binom_ame` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col grp1 grp2 whole | binom_ame | 22 | 0 | 0 | 22 | 0 | #443 #453 #456 #458 #459 |
| `OPT-diffs-binom_ame_cov` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | binom_ame_cov | 14 | 0 | 0 | 14 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-binom_link` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | binom_link | 14 | 0 | 0 | 14 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-conf90` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | conf90 | 14 | 0 | 0 | 14 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-covariates` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col grp1 grp2 whole | covariates | 22 | 0 | 0 | 22 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-holm` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col grp1 grp2 whole | holm | 22 | 0 | 0 | 22 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-pct` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | pct | 14 | 0 | 0 | 14 | 0 | #443 #453 #458 #459 |
| `OPT-diffs-ref_b` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | ref_b | 14 | 0 | 0 | 14 | 0 | #443 #453 #458 #459 |
| `OPT-effective_n-deff` | get_effective_n | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | deff | 12 | 0 | 0 | 9 | 1 | #448 |
| `OPT-freqs-allvar` | get_freqs | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | allvar | 12 | 0 | 0 | 9 | 0 | #448 |
| `OPT-freqs-n_weighted` | get_freqs | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | n_weighted | 12 | 0 | 9 | 0 | 0 |  |
| `OPT-glm-binom_interact` | survey_glm | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | binom_interact | 12 | 0 | 0 | 12 | 0 | #443 #453 #454 #455 #456 #457 |
| `OPT-glm-binomial` | survey_glm | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | binomial | 14 | 0 | 0 | 14 | 0 | #443 #453 #454 #455 #456 #457 |
| `OPT-glm-poisson` | survey_glm | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | poisson | 14 | 0 | 0 | 14 | 0 | #443 #453 #454 #455 #456 #457 |
| `OPT-glm-quasibinomial` | survey_glm | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | quasibinomial | 14 | 0 | 0 | 14 | 0 | #443 #453 #454 #455 #456 #457 |
| `OPT-glm-quasipoisson` | survey_glm | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | quasipoisson | 14 | 0 | 0 | 14 | 0 | #443 #453 #454 #455 #456 #457 |
| `OPT-means-allvar` | get_means | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | allvar | 12 | 0 | 0 | 9 | 0 | #448 |
| `OPT-means-conf90` | get_means | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | conf90 | 12 | 60 | 6 | 0 | 0 |  |
| `OPT-means-deff_replace` | get_means | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | deff_replace | 12 | 0 | 0 | 6 | 4 | #448 |
| `OPT-pairwise-bonferroni` | get_pairwise | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | bonferroni | 14 | 0 | 6 | 6 | 0 | #443 #453 |
| `OPT-pairwise-none` | get_pairwise | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | none | 14 | 0 | 6 | 6 | 0 | #443 #453 |
| `OPT-pairwise-ref_fullglm` | get_pairwise | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col grp1 whole | ref_fullglm | 18 | 0 | 0 | 3 | 5 | #453 |
| `OPT-quantiles-conf90` | get_quantiles | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | conf90 | 12 | 0 | 7 | 0 | 4 |  |
| `OPT-quantiles-median` | get_quantiles | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | median | 12 | 0 | 7 | 0 | 4 |  |
| `OPT-quantiles-tails` | get_quantiles | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | tails | 12 | 0 | 0 | 0 | 12 |  |
| `OPT-ratios-allvar` | get_ratios | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | allvar | 12 | 0 | 0 | 9 | 2 | #448 |
| `OPT-totals-allvar` | get_totals | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | allvar | 12 | 0 | 0 | 9 | 0 | #448 |
| `OPT-totals-factor` | get_totals | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | factor | 12 | 0 | 9 | 0 | 0 |  |
| `OPT-totals-popsize` | get_totals | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | popsize | 12 | 0 | 9 | 0 | 0 |  |
| `OPT-ttest-conf90` | get_t_test | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | conf90 | 14 | 0 | 4 | 10 | 0 | #443 #453 #460 |
| `EDGE-anova-constant` | get_anova | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | constant | 10 | 0 | 0 | 2 | 8 | #453 |
| `EDGE-anova-dom_one` | get_anova | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc | dom_one | LRT_F | 5 | 0 | 0 | 5 | 0 | #453 #461 |
| `EDGE-anova-na_y` | get_anova | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | na_y | 10 | 0 | 2 | 7 | 0 | #443 #453 #462 |
| `EDGE-anova-small_n` | get_anova | NP_wt R_JK1_mse | dom_col whole | small_n | 4 | 0 | 1 | 3 | 0 | #443 #462 |
| `EDGE-corr-constant` | get_corr | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 7 | 1 | 2 | #449 |
| `EDGE-corr-dom_empty` | get_corr | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 2 | 0 | 5 |  |
| `EDGE-corr-dom_one` | get_corr | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 4 | 0 | 3 |  |
| `EDGE-corr-grp_single` | get_corr | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 0 | 5 | 2 | #449 #450 |
| `EDGE-corr-na_rm_T` | get_corr | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 0 | 8 | 2 | #449 #450 |
| `EDGE-corr-small_n` | get_corr | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 0 | 8 | 0 | #449 #450 |
| `EDGE-corr-zero_wt` | get_corr | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #449 |
| `EDGE-covariance-all_na` | get_covariance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-covariance-constant` | get_covariance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 8 | 0 | 1 |  |
| `EDGE-covariance-dom_empty` | get_covariance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 0 | 0 | 7 |  |
| `EDGE-covariance-dom_one` | get_covariance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 2 | 0 | 5 |  |
| `EDGE-covariance-grp_single` | get_covariance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 4 | 1 | 1 | #449 |
| `EDGE-covariance-listwise` | get_covariance | CAL_lin NP_wt T_sc TP_approx | dom_col grp1 whole | listwise | 12 | 0 | 6 | 3 | 2 | #449 |
| `EDGE-covariance-na_rm_F` | get_covariance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_F | 10 | 0 | 4 | 0 | 6 |  |
| `EDGE-covariance-na_rm_T` | get_covariance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 6 | 2 | 1 | #449 |
| `EDGE-covariance-small_n` | get_covariance | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 6 | 2 | 0 | #449 |
| `EDGE-covariance-zero_wt` | get_covariance | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #449 |
| `EDGE-diffs-constant` | get_diffs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | constant | 10 | 0 | 0 | 10 | 0 | #443 #453 #458 #459 |
| `EDGE-diffs-dom_one` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc | dom_one | default | 5 | 0 | 0 | 5 | 0 | #453 #461 |
| `EDGE-diffs-grp_single` | get_diffs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 0 | 7 | 0 | #453 #461 |
| `EDGE-diffs-na_treats` | get_diffs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | na_treats | 10 | 0 | 0 | 10 | 0 | #443 #453 #458 #459 |
| `EDGE-diffs-na_y` | get_diffs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | na_y | 10 | 0 | 0 | 10 | 0 | #443 #453 #458 #459 |
| `EDGE-diffs-small_n` | get_diffs | CAL_lin NP_wt R_JK1_mse T_sc | dom_col whole | small_n | 8 | 0 | 0 | 8 | 0 | #443 #453 #458 |
| `EDGE-diffs-zero_wt` | get_diffs | CAL_lin | dom_col whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #453 #458 |
| `EDGE-effective_n-deff_na` | get_effective_n | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | deff_na | 10 | 0 | 0 | 8 | 1 | #448 |
| `EDGE-effective_n-dom_empty` | get_effective_n | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 7 | 0 | 0 |  |
| `EDGE-effective_n-dom_one` | get_effective_n | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 7 | 0 | 0 |  |
| `EDGE-effective_n-grp_single` | get_effective_n | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 5 | 0 | 2 |  |
| `EDGE-effective_n-small_n` | get_effective_n | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-character` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | character | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-constant` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-freqs-dom_empty` | get_freqs | CAL_lin NP_JK1 R_JK1_mse TP_approx | dom_empty | default | 4 | 0 | 0 | 0 | 4 |  |
| `EDGE-freqs-dom_one` | get_freqs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 6 | 0 | 1 |  |
| `EDGE-freqs-factor_unused` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | factor_unused | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-grp_single` | get_freqs | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 6 | 0 | 0 |  |
| `EDGE-freqs-logical` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | logical | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-na_rm_F` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_F | 10 | 0 | 8 | 0 | 2 |  |
| `EDGE-freqs-na_rm_T` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-small_n` | get_freqs | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 8 | 0 | 0 |  |
| `EDGE-freqs-zero_wt` | get_freqs | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 2 | 0 | 0 |  |
| `EDGE-glm-constant` | survey_glm | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | constant | 10 | 0 | 0 | 10 | 0 | #443 #453 #454 #455 #456 #457 |
| `EDGE-glm-dom_one` | survey_glm | NP_JK1 NP_wt R_JK1_mse T_sc | dom_one | default | 4 | 0 | 0 | 4 | 0 | #461 |
| `EDGE-glm-na_x` | survey_glm | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | na_x | 10 | 0 | 0 | 10 | 0 | #443 #453 #454 #455 #456 #457 |
| `EDGE-glm-na_y` | survey_glm | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | dom_col whole | na_y | 10 | 0 | 0 | 10 | 0 | #443 #453 #454 #455 #456 #457 |
| `EDGE-glm-small_n` | survey_glm | CAL_lin NP_wt R_JK1_mse T_sc | dom_col whole | small_n | 8 | 0 | 0 | 8 | 0 | #443 #453 #454 #455 #456 #457 |
| `EDGE-glm-zero_wt` | survey_glm | CAL_lin | dom_col whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #453 #454 #455 #456 #457 |
| `EDGE-means-all_na` | get_means | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-means-constant` | get_means | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 10 | 0 | 0 |  |
| `EDGE-means-dom_empty` | get_means | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 1 | 0 | 6 |  |
| `EDGE-means-dom_one` | get_means | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 6 | 0 | 1 |  |
| `EDGE-means-grp_single` | get_means | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 5 | 0 | 0 |  |
| `EDGE-means-na_group` | get_means | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_group | 10 | 80 | 6 | 0 | 0 |  |
| `EDGE-means-na_group_F` | get_means | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_group_F | 10 | 0 | 6 | 0 | 0 |  |
| `EDGE-means-na_rm_F` | get_means | CAL_lin NP_wt T_sc TP_approx | grp1 whole | na_rm_F | 8 | 0 | 6 | 0 | 2 |  |
| `EDGE-means-na_rm_T` | get_means | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 6 | 0 | 0 |  |
| `EDGE-means-small_n` | get_means | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 6 | 0 | 0 |  |
| `EDGE-means-zero_wt` | get_means | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 0 | 0 | 0 |  |
| `EDGE-quantiles-all_na` | get_quantiles | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-quantiles-constant` | get_quantiles | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 9 | 0 | 1 |  |
| `EDGE-quantiles-dom_empty` | get_quantiles | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 0 | 0 | 7 |  |
| `EDGE-quantiles-dom_one` | get_quantiles | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 0 | 0 | 7 |  |
| `EDGE-quantiles-grp_single` | get_quantiles | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 3 | 0 | 4 |  |
| `EDGE-quantiles-na_rm_F` | get_quantiles | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_F | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-quantiles-na_rm_T` | get_quantiles | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 7 | 0 | 3 |  |
| `EDGE-quantiles-small_n` | get_quantiles | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 1 | 0 | 7 |  |
| `EDGE-quantiles-zero_wt` | get_quantiles | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 2 | 0 | 0 |  |
| `EDGE-ratios-all_na` | get_ratios | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-ratios-constant` | get_ratios | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-ratios-constant_den` | get_ratios | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant_den | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-ratios-dom_empty` | get_ratios | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 1 | 0 | 6 |  |
| `EDGE-ratios-dom_one` | get_ratios | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 6 | 0 | 1 |  |
| `EDGE-ratios-grp_single` | get_ratios | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 6 | 0 | 0 |  |
| `EDGE-ratios-na_rm_F` | get_ratios | CAL_lin NP_wt T_sc TP_approx | grp1 whole | na_rm_F | 8 | 0 | 6 | 0 | 2 |  |
| `EDGE-ratios-na_rm_T` | get_ratios | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-ratios-small_n` | get_ratios | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 8 | 0 | 0 |  |
| `EDGE-ratios-zero_wt` | get_ratios | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 2 | 0 | 0 |  |
| `EDGE-totals-all_na` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-totals-character` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | character | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-totals-constant` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-totals-dom_empty` | get_totals | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 0 | 0 | 7 |  |
| `EDGE-totals-dom_one` | get_totals | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 5 | 0 | 2 |  |
| `EDGE-totals-factor_unused` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | factor_unused | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-totals-grp_single` | get_totals | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 6 | 0 | 0 |  |
| `EDGE-totals-na_rm_F` | get_totals | CAL_lin NP_wt T_sc TP_approx | grp1 whole | na_rm_F | 8 | 0 | 5 | 0 | 3 |  |
| `EDGE-totals-na_rm_T` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 8 | 0 | 0 |  |
| `EDGE-totals-small_n` | get_totals | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 8 | 0 | 0 |  |
| `EDGE-totals-zero_wt` | get_totals | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 2 | 0 | 0 |  |
| `EDGE-ttest-constant` | get_t_test | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 0 | 6 | 4 | #443 #453 #460 |
| `EDGE-ttest-grp_single` | get_t_test | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 2 | 5 | 0 | #443 #453 #460 |
| `EDGE-ttest-logical_by` | get_t_test | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_col whole | logical_by | 14 | 0 | 4 | 10 | 0 | #443 #453 #460 |
| `EDGE-ttest-na_by` | get_t_test | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_by | 10 | 0 | 4 | 6 | 0 | #443 #453 #460 |
| `EDGE-ttest-na_y` | get_t_test | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_y | 10 | 0 | 4 | 6 | 0 | #443 #453 #460 |
| `EDGE-ttest-small_n` | get_t_test | NP_wt R_JK1_mse T_sc CAL_lin | grp1 whole | small_n | 7 | 0 | 1 | 5 | 1 | #443 #453 #461 |
| `EDGE-ttest-zero_wt` | get_t_test | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #453 |
| `EDGE-variance-all_na` | get_variance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | all_na | 10 | 0 | 0 | 0 | 10 |  |
| `EDGE-variance-constant` | get_variance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | constant | 10 | 0 | 8 | 0 | 1 |  |
| `EDGE-variance-dom_empty` | get_variance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_empty | default | 7 | 0 | 0 | 0 | 7 |  |
| `EDGE-variance-dom_one` | get_variance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | dom_one | default | 7 | 0 | 5 | 0 | 2 |  |
| `EDGE-variance-grp_single` | get_variance | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_approx TP_full | grp_single | default | 7 | 0 | 4 | 1 | 1 | #449 |
| `EDGE-variance-na_rm_F` | get_variance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_F | 10 | 0 | 4 | 0 | 6 |  |
| `EDGE-variance-na_rm_T` | get_variance | CAL_lin NP_wt R_JK1_mse T_sc TP_approx | grp1 whole | na_rm_T | 10 | 0 | 6 | 2 | 1 | #449 |
| `EDGE-variance-small_n` | get_variance | CAL_lin NP_wt R_JK1_mse T_sc | grp1 whole | small_n | 8 | 0 | 6 | 2 | 0 | #449 |
| `EDGE-variance-zero_wt` | get_variance | CAL_lin | grp1 whole | zero_wt | 2 | 0 | 0 | 2 | 0 | #449 |
| `METH-freqs` | coef/vcov/confint | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_full | dom_col grp_dom grp1 grp2 whole | freqs | 30 | 0 | 20 | 0 | 5 |  |
| `METH-means` | coef/vcov/confint | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_full | dom_col grp_dom grp1 grp2 whole | means | 30 | 0 | 19 | 0 | 3 |  |
| `METH-ratios` | coef/vcov/confint | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_full | dom_col grp_dom grp1 grp2 whole | ratios | 30 | 0 | 21 | 0 | 6 |  |
| `METH-totals` | coef/vcov/confint | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_full | dom_col grp_dom grp1 grp2 whole | totals | 30 | 0 | 24 | 0 | 3 |  |
| `METH-totals_factor` | coef/vcov/confint | CAL_lin NP_JK1 NP_wt R_JK1_mse T_sc TP_full | dom_col grp_dom grp1 grp2 whole | totals_factor | 30 | 0 | 20 | 0 | 5 |  |

### Golden combinations

Per function: the cells a golden-value test should store. `Ready` cells agree with survey or the nearest reference, or differ by a recorded design choice, so the stored value is already checked. `Wait` cells differ from survey: store them after the fix. `Other` cells have no survey equivalent; store them to catch movement, with the reason in the test.

`Core` counts the `Wait` cells whose estimate, SE, CI, statistic and p already agree: only `df`, `n`, `deff` or a `survey_glm()` method output differs. Store their core outputs now.

| Function | Ready | Wait | Core | Other | Routes (ready or core) | Subsets | Variants |
|---|---|---|---|---|---|---|---|
| `anova.survey_glm_fit` | 5 | 11 | 1 | 0 | R1 R3 R4 R6 | whole | anova_method |
| `coef/vcov/confint` | 937 | 35 | 0 | 53 | R1 R2 R3 R4 R5 R6 | dom_col grp_dom grp1 grp2 whole | freqs means ratios totals totals_factor |
| `get_anova` | 376 | 511 | 44 | 19 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | constant Wald_Chisq nested_Wald_F Wald_F null_Wald LRT_Chisq LRT_F ... |
| `get_corr` | 56 | 415 | 0 | 71 | R1 R2 R3 R5 R6 | dom_empty dom_one grp1 whole | default constant |
| `get_covariance` | 419 | 48 | 0 | 119 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | default conf90 listwise constant labelled na_group na_rm_F na_rm_T ... |
| `get_diffs` | 0 | 1163 | 538 | 1 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_single whole | conf90 default holm pct ref_b na_treats na_y small_n binom_link bin... |
| `get_effective_n` | 470 | 38 | 0 | 15 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_empty dom_filter dom_lonely dom_one grp_... | default deff na_group small_n deff_na |
| `get_freqs` | 530 | 30 | 18 | 55 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | allvar conf90 default n_weighted character factor_unused labelled l... |
| `get_means` | 500 | 44 | 25 | 74 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_empty dom_filter dom_lonely dom_one grp_... | conf90 default allvar deff_replace constant labelled na_group na_gr... |
| `get_pairwise` | 238 | 42 | 0 | 15 | R1 R2 R3 R4 | dom_col grp1 grp2 whole | bonferroni none ref_fullglm default |
| `get_quantiles` | 401 | 9 | 0 | 200 | R1 R2 R3 R4 R5 | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp_single grp... | conf90 default median tails constant labelled na_group na_rm_T zero... |
| `get_ratios` | 496 | 30 | 18 | 68 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_empty dom_filter dom_lonely dom_one grp_... | allvar conf90 default constant constant_den labelled na_group na_rm... |
| `get_t_test` | 385 | 143 | 12 | 17 | R1 R2 R3 R4 | dom_col dom_dropstrata dom_filter dom_lonely grp_dom grp_single grp... | conf90 default logical_by na_by na_y small_n |
| `get_totals` | 535 | 39 | 18 | 78 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | allvar conf90 default factor popsize character constant factor_unus... |
| `get_variance` | 420 | 45 | 0 | 97 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | default conf90 constant labelled na_group na_rm_F na_rm_T small_n |
| `survey_glm` | 4 | 699 | 304 | 1 | R1 R2 R3 R4 R5 R6 | dom_col dom_dropstrata dom_filter dom_lonely dom_one grp_dom grp_si... | default na_x na_y poisson quasipoisson binom_interact binomial quas... |

### Fast-loop golden cells

One golden cell per function per route (`golden_fast` in `cells.csv`): these golden tests run in `.claude/scripts/test-fast.R`. Each entry is `design / subset / variant`; `(core)` marks a cell where only the estimate, SE and CI can be stored before the fix. A dash means no cell on that route can be stored yet.

| Function | R1 | R2 | R3 | R4 | R5 | R6 |
|---|---|---|---|---|---|---|
| `anova.survey_glm_fit` | T_sc / whole / anova_method | - | R_BRR_mse / whole / anova_method | TP_approx / whole / anova_method | - | NP_boot / whole / anova_method (core) |
| `coef/vcov/confint` | T_sc / whole / means | CAL_lin / whole / means | R_JK1_mse / whole / means | TP_full / whole / means | NP_wt / whole / means | NP_JK1 / whole / means |
| `get_anova` | T_sc / whole / fit_form | CAL_lin / whole / constant (core) | R_JK1_mse / whole / LRT_Chisq | TP_full / whole / LRT_Chisq | NP_wt / whole / LRT_Chisq | NP_JK1 / whole / LRT_Chisq |
| `get_corr` | T_sc / whole / constant | CAL_lin / whole / constant | R_JK1_mse / whole / constant | - | NP_wt / whole / constant | NP_JK1 / dom_one / default |
| `get_covariance` | T_sc / whole / default | CAL_lin / whole / constant | R_JK1_mse / whole / default | TP_approx / grp_dom / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_diffs` | T_sc / whole / default (core) | CAL_lin / dom_one / default (core) | R_JK1_mse / whole / default (core) | TP_full / whole / default (core) | NP_wt / dom_one / default (core) | NP_JK1 / dom_one / default (core) |
| `get_effective_n` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_freqs` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_means` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_pairwise` | T_sc / whole / bonferroni | CAL_post / grp2 / default | R_JK1_mse / whole / bonferroni | TP_full / whole / bonferroni | - | - |
| `get_quantiles` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / constant | - |
| `get_ratios` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_t_test` | T_sc / whole / default | CAL_post / grp_dom / default | R_JK1_mse / whole / default | TP_full / whole / default (core) | - | - |
| `get_totals` | T_sc / whole / default | CAL_lin / whole / default | R_JK1_mse / whole / default | TP_full / whole / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `get_variance` | T_sc / whole / default | CAL_lin / whole / constant | R_JK1_mse / whole / default | TP_approx / grp_dom / default | NP_wt / whole / default | NP_JK1 / whole / default |
| `survey_glm` | T_sc / whole / default (core) | CAL_post / whole / binom_interact (core) | R_JK1_mse / whole / default (core) | TP_full / whole / default (core) | NP_wt / whole / constant (core) | NP_JK1 / dom_one / default (core) |
<!-- plan:end -->

## Design, subset and edge keys

Design keys (all on one 400-row frame from `make_survey_data(n = 400,
n_psu = 40, n_ssu = 3, n_strata = 4)`, 40 random replicate columns):

| Key | surveycore | survey |
|---|---|---|
| `T_wt` | `as_survey(weights = wt)` | `svydesign(ids = ~1, weights = ~wt)` |
| `T_srs` | `as_survey(df)` | `svydesign(ids = ~1, probs = ~1)` |
| `T_srs_fpc` | `as_survey(fpc = N)`, **no weights** | `svydesign(ids = ~1, fpc = ~N)` |
| `T_strat`, `T_strat_fpc` | strata + weights (+ fpc) | same |
| `T_clus`, `T_clus_fpc` | `ids = psu` + weights (+ fpc) | same |
| `T_sc`, `T_sc_fpc` | `ids = psu`, strata, weights, `nest = TRUE` (+ fpc) | same |
| `T_multi` | `ids = c(psu, ssu)`, strata, weights | `ids = ~psu + ssu` |
| `T_multi_fpc1` | as `T_multi`, fpc at stage 1 only | same |
| `T_multi_fpc2` | `ids = c(psu, ssu)`, `fpc = c(fpc, fpc2)`, **no weights** | same |
| `T_probs` | `probs = 1/wt` | same |
| `LONELY_<opt>` | `T_sc` with one stratum holding one PSU, `options(survey.lonely.psu = <opt>)` on both sides | same |
| `CAL_lin`, `CAL_post`, `CAL_rake` | `as_survey(calibration = list(as_caldata(wt, g, X)))` on `T_sc`, with g from `survey::calibrate()` | `calibrate(~cal_x)`, `calibrate(~g1)`, `calibrate(~g1 + g2, calfun = "raking")` |
| `R_<type>_<mse/nomse>` | `as_survey_replicate(type, mse)`, 9 types | `svrepdesign(type, mse, combined.weights = TRUE)` |
| `TP_full`, `TP_approx`, `TP_simple` | `as_survey_twophase(T_sc, strata2 = g1, fpc2, method)` | `twophase(id = list(~psu, ~1), strata = list(~strata, ~g1), probs = list(~1/wt, NULL), fpc = list(NULL, ~n2))` |
| `NP_wt` | `as_survey_nonprob(weights = wt)` | nearest: `svydesign(ids = ~1, weights = ~wt)` |
| `NP_boot`, `NP_JK1`, `NP_JKn` | `as_survey_nonprob(repweights, type)` | nearest: `svrepdesign(type)` |

`T_srs_fpc` and `T_multi_fpc2` deliberately pass no weights. The existing
tests the inventory maps to those keys pass weights as well as `fpc`, so they
test a different path (see #447).

Subset keys: `whole`; `dom_col` (the `SURVEYCORE_DOMAIN_COL` column set
directly); `dom_filter` (`surveytidy::filter()`); `grp1` (`group = g1`, three
levels); `grp2` (`group = c(g1, g2)`); `grp_dom` (`grp1` inside `dom_col`);
`dom_empty`; `dom_one` (one row); `dom_lonely` (a domain where stratum 1 keeps
one PSU); `dom_dropstrata` (a domain with no row in stratum 1); `grp_single`
(a one-level group). The survey side applies a domain with `subset()` on the
design's own column, and a group with `svyby()`, or with one `subset()` per
group level where `svyby()`'s result is not the per-domain answer
(quantiles, variance, correlation).

Edge keys: `na_rm_T` / `na_rm_F` (NA in the outcome), `all_na`, `na_group`
(NA in the group column), `zero_wt` (12 rows of weight 0), `constant`,
`factor_unused`, `logical`, `character`, `labelled`, `small_n` (8 rows, 4
PSUs, 2 strata), `conf90` (`conf_level = 0.9`). Edge variants run on `T_sc`,
`R_JK1_mse`, `TP_approx`, `NP_wt` and `CAL_lin`, on the whole sample and
`grp1`. Option variants (`deff`, `var`, quantile probabilities, and so on) run
on eight designs, on the whole sample, `grp1` and `dom_col`.

## Root causes

`plans/survey-parity/causes.csv` holds the rule for each cause. The Cells
column counts a cell once for each cause it has. `scripts/repro.R` reproduces FPC, DEFF,
CALVAR, CORRCI and NPQ; `results/models-findings.md` reproduces the model
causes; each issue holds its own reproduction.

Differs, with an issue (`D`):

| Cause | Issue | Cells | What differs |
|---|---|---|---|
| `FPC` | #447 | 212 | `as_survey()` with `fpc` and no weights uses weight 1; survey derives the weights from `fpc`. SRS total 27 against 270. |
| `DEFF` | #448 | 105 | `deff` uses the unweighted SRS variance and no `1 - n/N`: about 8% from `svymean(deff = TRUE)` on every design. Fixed by #448: `deff` now uses the weighted variance (`svyvar()`) over n with no `1 - n/N`, which is `svymean(deff = "replace")`, the reference these cells now take. It agrees to 1e-14 on Taylor, replicate and calibrated designs. One difference stays: on a replicate design, `svyratio(deff = TRUE)` puts the replicate variance of the linearized total `y - R x` in the numerator, and surveycore puts the ratio's own replicate variance there, so ratio `deff` differs by about 1.3%. `survey` 4.5's replicate `svyratio(deff = "replace")` stops with an error, so those cells are pinned by golden values in `tests/testthat/test-analysis-deff.R`. |
| `DEFFN` | #448 | 29 | `get_effective_n(method = "deff")` is `n / deff`, so it inherits DEFF. Fixed with DEFF by #448. |
| `CALVAR` | #449 | 116 | `get_variance()`, `get_covariance()`, `get_corr()` skip the calibration projection: SE 0.04% to 4.7%. |
| `CORRCI` | #450 | 356 | Pearson CI uses the SE of r on the Fisher-z scale; it needs `se / (1 - r^2)`. |
| `NP443` | #443 | 253 | Nonprob model df is `Inf` where `svyglm()` has `degf - p + 1`. Fix in progress. |
| `GLMCAL` | #453 | 282 | `survey_glm()` skips the calibration projection: SE 0.07% to 17%; reaches diffs, t-test, pairwise, anova. |
| `PREDSE` | #454 | 657 | `predict(se_fit = TRUE)` is the model-based SE: median 11%. |
| `DFRESID` | #455 | 595 | `df.residual()` is `n - p`, not `degf - p + 1`. |
| `RAWW` | #456 | 779 | Raw weights go to `glm()`: binomial fits diverge with large weights; deviance, dispersion and `logLik()` scale with the weights. |
| `AIC` | #457 | 665 | `AIC()` and `BIC()` are the glm criteria, not survey's design-based ones. |
| `CONFINT` | #458 | 1,085 | `confint()` on `get_diffs()` (df), `get_corr()` and `get_quantiles()` (symmetric Wald) disagrees with the CI columns. |
| `DIFFSN` | #459 | 90 | `get_diffs()` `n` counts rows the model drops. |
| `TTESTN` | #460 | 42 | `get_t_test()` `n_a`, `n_b` count phase-1-only rows. |
| `ONELEVEL` | #461 | 142 | A one-level factor raises an untyped base error in the model functions. |
| `LRTDOM` | #462 | 313 | LRT statistic and `deff` on a domain scaled by `mean(w[domain]) / mean(w)`; p agrees. |
| `LATW` | #463 | not in grid | Latent `get_corr()` Taylor SE scales with the weights (×1000 weights give ×1000 SE). |
| `LATMSE` | #464 | not in grid | Latent `get_corr()` replicate SE ignores `mse = FALSE`. |
| `TPLONELY` | #465 | not in grid | Two-phase `approx` phase 1 ignores the lonely-PSU option. |
| `TPFPC2` | #466 | not in grid | Two-phase `approx` `fpc2` as fractions moves the SE. |

The four "not in grid" causes came from the route map
(`plans/survey-parity/routes.md` §Findings) and were confirmed by a run.
The grid has no latent correlation (no `survey` equivalent), no lonely
stratum in phase 1 of a two-phase design, and no `fpc2` given as fractions.
Phase 2 adds those cells with the fixes.

Differs by design (`DD`), no issue:

| Cause | Cells | Reason |
|---|---|---|
| `TP341` | 277 | Two-phase `approx`/`simple` with `strata2` across phase-1 PSUs: a `survey` defect, kept by design in #347 (closed #341). |
| `CALCI` | 57 | Calibrated CIs use t on design df minus the calibration rank (archive/calibrate-survey-taylor). |
| `VCOVNA` | 38 | `vcov()` off-diagonals are NA, with `surveycore_warning_vcov_incomplete`, on nonprob SRS and two-phase full. |
| `REFCHOICE` | 78 | `get_pairwise()` df is the pair's own domain df; the all-levels `svyglm()` reference gives another df. |
| `MEFD` | inside `D` cells | The `get_diffs()` marginaleffects path uses a forward-difference Jacobian: SE off by up to 4e-6. Oracle tests on that path need `options(marginaleffects_numDeriv = list(method = "Richardson"))` or a looser tolerance. |

No survey equivalent (`N`):

| Cause | Cells | Nearest reference |
|---|---|---|
| `NEAREST_AGREES` | 421 | Nonprob cells where `svydesign(ids = ~1)` or `svrepdesign()` agrees. Usable as an oracle. |
| `EMPTY` | 382 | Empty domain, or a one-row domain: surveycore returns NA or refuses; survey returns 0, NaN or an error. |
| `NPBOOT` | 140 | Nonprob bootstrap scale `1/R` by design; survey uses `1/(R-1)`. Assert `sqrt((R-1)/R)` times the reference. |
| `SVERR` | 144 | survey errors where surveycore returns a value (single-level factor in `svyby()`, grouped `svyquantile()` on twophase2, calibrated grouped `svyratio()`). |
| `ALLNA` | 91 | All-NA outcome, or `na.rm = FALSE` with NA. |
| `NPQ` | 59 | Nonprob quantile SE and CI differ from the same weights on a Taylor or replicate design (#451). |
| `QNAN` | 21 | survey returns NaN for a Woodruff bound outside the data; surveycore clamps. |
| `MCONST`, `DEGEN` | 12 + | A constant variable: SEs are rounding noise, or r is undefined. |
| `SVTP` | 8 | `svyvar()` fails on a `subset()` of a twophase2 design. |
| `DFCLAMP` | 1 | df clamped to 1 with `surveycore_warning_insufficient_df`, where survey has df ≤ 0. |

#451 (NPQ) is filed as a bug although nonprob has no `survey` class: the
same weights on `survey_taylor` and `survey_replicate` give another SE.

## Existing tests: weak spots the inventory found

From `existing-oracle-tests.tsv` (658 blocks: 363 oracle, 248 golden, 48
partial). Phase 2 should replace or fix these, not count them as coverage.

- Dead test: `tests/testthat/test-glm-anova-numerical.R:284` selects
  replicate columns with `^prwgtp`, which matches nothing (the columns are
  `pwgtp*`).
- SE not asserted, or estimate only at 1e-4:
  `test-analysis-methods-coef-vcov.R:601` (also passes `mse` to one side),
  `:969`, `:1007`; `test-variance-taylor.R:1122`, `:1159`;
  `test-analysis-covariance.R:1039`; `test-analysis-variance.R:188`;
  `test-variance-twophase.R:1079` (coefficients only).
- `mse` not passed to both sides: `test-glm-numerical.R:47`;
  `test-conversion.R:1145`, `:1179`, `:1450`, `:1824`.
- Partly covered: `test-analysis-freqs.R:1112`, `:1123`;
  `test-analysis-methods-coef-vcov.R:567` (takes surveycore's df), `:1982`;
  `test-variance-replicate.R:1404`, `:1474` (literal Inf or NaN only); most
  `test-degf-replicate.R` blocks assert one output; 37 `as_svydesign()`
  round trips feed surveycore's design to `survey`.
- `test-calibration.R` takes the g-weights from `survey::calibrate()`. That
  input is unavoidable, but the test does not check the calibration itself.
- `test-edge-conditions.R:239` runs only with `SURVEYCORE_EXTENDED_TESTS`.
- FPC tests (`test-variance-srs.R:124`, `test-variance-taylor.R:998`) pass
  weights as well as `fpc`, so they miss #447.
- The dead internal helpers `.taylor_mean()`, `.taylor_total()`,
  `.replicate_mean()`, `.replicate_total()` have tests in
  `test-variance-taylor.R` and `test-variance-replicate.R`. No exported
  function calls them, so those tests prove no analysis.

## Tables

One table per function and variant. Rows are designs, columns are subsets.
Edge, option and lonely-PSU variants follow each function's main table.

<!-- tables:start -->
### Status counts, all families

| Status | Code | Cells |
|---|---|---|
| covered | `C` | 48 |
| partly covered | `Cp` | 59 |
| agrees, no test | `A` | 4825 |
| differs | `D` | 3302 |
| differs by design | `DD` | 419 |
| no survey equivalent | `N` | 1304 |
| not applicable | `X` | 482 |
| **total** | | 10439 |

### Status counts per function

| Function | C | Cp | A | D | DD | N | X |
|---|---|---|---|---|---|---|---|
| `anova.survey_glm_fit` | 0 | 0 | 4 | 11 | 1 | 0 | 0 |
| `coef/vcov/confint` | 0 | 14 | 783 | 35 | 84 | 109 | 0 |
| `get_anova` | 0 | 9 | 328 | 511 | 29 | 29 | 52 |
| `get_corr` | 0 | 0 | 49 | 415 | 0 | 78 | 13 |
| `get_covariance` | 0 | 2 | 355 | 48 | 14 | 167 | 23 |
| `get_diffs` | 0 | 0 | 0 | 1163 | 0 | 1 | 56 |
| `get_effective_n` | 0 | 0 | 419 | 38 | 3 | 63 | 2 |
| `get_freqs` | 0 | 2 | 436 | 30 | 39 | 108 | 28 |
| `get_means` | 23 | 9 | 344 | 44 | 76 | 122 | 45 |
| `get_pairwise` | 0 | 0 | 157 | 42 | 81 | 15 | 0 |
| `get_quantiles` | 8 | 11 | 375 | 9 | 5 | 202 | 23 |
| `get_ratios` | 5 | 1 | 410 | 30 | 32 | 116 | 25 |
| `get_t_test` | 0 | 3 | 382 | 143 | 0 | 17 | 95 |
| `get_totals` | 12 | 5 | 421 | 39 | 42 | 133 | 25 |
| `get_variance` | 0 | 3 | 358 | 45 | 13 | 143 | 23 |
| `survey_glm` | 0 | 0 | 4 | 699 | 0 | 1 | 72 |

### `get_freqs` (freqs)

Variant `allvar` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFF | D:DEFF | D:DEFF |
| NP_boot | D:DEFF | D:DEFF | D:DEFF |
| NP_wt | D:DEFF | D:DEFF | D:DEFF |
| R_BRR_mse | D:DEFF | D:DEFF | D:DEFF |
| R_JK1_nomse | D:DEFF | D:DEFF | D:DEFF |
| T_sc | D:DEFF | D:DEFF | D:DEFF |
| T_wt | D:DEFF | D:DEFF | D:DEFF |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | A | A | A | Cp | A | A | N:EMPTY | A | A | A | A |
| CAL_post | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| CAL_rake | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:NEAREST_AGREES | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | X:error | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | A | A | A | A | A | A | X:error | A | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | X:error | A | A | A | A |
| T_multi | A | A | A | A | A | A | X:error | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | X:error | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | X:error | A | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | X:error | A | A | A | A |
| T_sc | A | A | A | A | A | A | X:error | A | A | A | A |
| T_sc_fpc | A | A | A | A | A | A | X:error | A | A | A | A |
| T_srs | A | A | A | A | A | A | X:error | A | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | X:error | A | A | A | A |
| T_strat | A | A | A | A | A | A | X:error | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | X:error | A | A | A | A |
| T_wt | A | A | A | A | A | A | X:error | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | A | A | A | A | A | A | X:error | A | A | A | A |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `n_weighted` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `character` (edge `character`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:SVERR | N:SVERR |
| NP_wt | N:SVERR | N:SVERR |
| R_JK1_mse | N:SVERR | N:SVERR |
| T_sc | N:SVERR | N:SVERR |
| TP_approx | N:SVERR | N:SVERR |

Variant `factor_unused` (edge `factor_unused`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | Cp | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_means` (means)

Variant `allvar` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFF | D:DEFF | D:DEFF |
| NP_boot | D:DEFF | D:DEFF | D:DEFF |
| NP_wt | D:DEFF | D:DEFF | D:DEFF |
| R_BRR_mse | D:DEFF | D:DEFF | D:DEFF |
| R_JK1_nomse | D:DEFF | D:DEFF | D:DEFF |
| T_sc | D:DEFF | D:DEFF | D:DEFF |
| T_wt | D:DEFF | D:DEFF | D:DEFF |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI | DD:CALCI |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | N:EMPTY | A | DD:CALCI | DD:CALCI | DD:CALCI |
| CAL_post | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | N:EMPTY | A | DD:CALCI | DD:CALCI | DD:CALCI |
| CAL_rake | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | N:EMPTY | A | DD:CALCI | DD:CALCI | DD:CALCI |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:NEAREST_AGREES | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | C | Cp | Cp | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | C | Cp | A | C | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus_fpc | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi | Cp | A | Cp | Cp | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc1 | Cp | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | A | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc | C | C | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc_fpc | C | Cp | Cp | A | A | A | N:EMPTY | A | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs_fpc | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_wt | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | C | C | A | A | A | A | A | A | A | A | A |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `deff_replace` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFF | D:DEFF | N:SVERR |
| NP_boot | D:DEFF | D:DEFF | N:NPBOOT |
| NP_wt | D:DEFF | D:DEFF | N:SVERR |
| R_BRR_mse | D:DEFF | D:DEFF | N:SVERR |
| R_JK1_nomse | D:DEFF | D:DEFF | N:SVERR |
| T_sc | D:DEFF | D:DEFF | N:SVERR |
| T_wt | D:DEFF | D:DEFF | N:SVERR |
| TP_approx | DD:TP341 | DD:TP341 | N:SVERR |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `character` (edge `character`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | A | A |

Variant `factor` (edge `factor_unused`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_group_F` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | X:all_replicates_na | X:all_replicates_na |
| T_sc | A | A |
| TP_approx | A | A |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | C | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_ratios` (ratios)

Variant `allvar` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFF | D:DEFF | D:DEFF |
| NP_boot | D:DEFF | D:DEFF | D:DEFF |
| NP_wt | D:DEFF | D:DEFF | D:DEFF |
| R_BRR_mse | D:DEFF | D:DEFF | D:DEFF |
| R_JK1_nomse | D:DEFF | D:DEFF | D:DEFF |
| T_sc | D:DEFF | D:DEFF | D:DEFF |
| T_wt | D:DEFF | D:DEFF | D:DEFF |
| TP_approx | N:SVERR | N:SVERR | DD:TP341 |

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| CAL_post | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| CAL_rake | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:NEAREST_AGREES | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi | Cp | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | A | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc | A | C | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc_fpc | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_wt | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | A | A | A | A | A | A | A | A | A | A | A |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `constant_den` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | X:all_replicates_na | X:all_replicates_na |
| T_sc | A | A |
| TP_approx | A | A |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | C | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_totals` (totals)

Variant `allvar` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFF | D:DEFF | D:DEFF |
| NP_boot | D:DEFF | D:DEFF | D:DEFF |
| NP_wt | D:DEFF | D:DEFF | D:DEFF |
| R_BRR_mse | D:DEFF | D:DEFF | D:DEFF |
| R_JK1_nomse | D:DEFF | D:DEFF | D:DEFF |
| T_sc | D:DEFF | D:DEFF | D:DEFF |
| T_wt | D:DEFF | D:DEFF | D:DEFF |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| CAL_post | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| CAL_rake | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:EMPTY | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi | Cp | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | N:EMPTY | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc | C | C | A | Cp | A | A | N:EMPTY | A | A | A | A |
| T_sc_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs_fpc | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | N:EMPTY | D:FPC | D:FPC | D:FPC |
| T_strat | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_wt | C | A | A | A | A | A | N:EMPTY | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | C | C | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `factor` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | C | Cp | Cp |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `popsize` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `character` (edge `character`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `factor_unused` (edge `factor_unused`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | X:all_replicates_na | X:all_replicates_na |
| T_sc | A | A |
| TP_approx | A | N:ALLNA |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | Cp | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | C | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `anova.survey_glm_fit` (anova)

Variant `anova_method` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_wt | D:NP443 | D:LRTDOM+NP443 |
| R_BRR_mse | A | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| T_wt | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |

### `get_anova` (anova)

Variant `constant` (edge `constant`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_wt | N:MCONST | N:MCONST |
| R_JK1_mse | N:MCONST | N:MCONST |
| T_sc | N:MCONST | N:MCONST |
| TP_approx | N:MCONST | N:MCONST |

Variant `fit_form` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_wt | D:NP443 | D:LRTDOM+NP443 |
| R_BRR_mse | Cp | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| T_wt | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |

Variant `LRT_Chisq` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_post | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_rake | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_JK1 | N:NEAREST_AGREES | D:LRTDOM |
| NP_JKn | N:NEAREST_AGREES | D:LRTDOM |
| NP_wt | N:NEAREST_AGREES | D:LRTDOM |
| R_ACS_mse | A | D:LRTDOM |
| R_ACS_nomse | A | D:LRTDOM |
| R_boot_mse | A | D:LRTDOM |
| R_boot_nomse | A | D:LRTDOM |
| R_BRR_mse | Cp | D:LRTDOM |
| R_BRR_nomse | A | D:LRTDOM |
| R_Fay_mse | A | D:LRTDOM |
| R_Fay_nomse | A | D:LRTDOM |
| R_JK1_mse | A | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM |
| R_JK2_mse | A | D:LRTDOM |
| R_JK2_nomse | A | D:LRTDOM |
| R_JKn_mse | A | D:LRTDOM |
| R_JKn_nomse | A | D:LRTDOM |
| R_other_mse | A | D:LRTDOM |
| R_other_nomse | A | D:LRTDOM |
| R_SDR_mse | A | D:LRTDOM |
| R_SDR_nomse | A | D:LRTDOM |
| T_clus | A | D:LRTDOM |
| T_clus_fpc | A | D:LRTDOM |
| T_multi | A | D:LRTDOM |
| T_multi_fpc1 | A | D:LRTDOM |
| T_multi_fpc2 | D:FPC | D:LRTDOM+FPC |
| T_probs | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| T_sc_fpc | A | D:LRTDOM |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | D:LRTDOM |
| T_strat_fpc | A | D:LRTDOM |
| T_wt | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |
| TP_full | A | D:LRTDOM |
| TP_simple | DD:TP341 | D:LRTDOM |

Variant `LRT_F` (edge `none`).

| Design | whole | dom_col | dom_filter | dom_empty | dom_one | dom_lonely | dom_dropstrata |
|---|---|---|---|---|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL | X:empty_domain | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL |
| CAL_post | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL | X:empty_domain | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL |
| CAL_rake | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL | X:empty_domain | D:GLMCAL | D:LRTDOM+GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| NP_JK1 | D:NP443 | D:LRTDOM+NP443 | D:LRTDOM+NP443 | X:empty_domain | D:ONELEVEL | D:LRTDOM+NP443 | D:LRTDOM+NP443 |
| NP_JKn | D:NP443 | D:LRTDOM+NP443 | D:LRTDOM+NP443 | X:empty_domain | D:ONELEVEL | D:LRTDOM+NP443 | D:LRTDOM+NP443 |
| NP_wt | D:NP443 | D:LRTDOM+NP443 | D:LRTDOM+NP443 | X:empty_domain | D:ONELEVEL | D:LRTDOM+NP443 | D:LRTDOM+NP443 |
| R_ACS_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_ACS_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_boot_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_boot_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_BRR_mse | Cp | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_BRR_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_Fay_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_Fay_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JK1_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JK2_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JK2_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JKn_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_JKn_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_other_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_other_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_SDR_mse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| R_SDR_nomse | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_clus | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_clus_fpc | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_multi | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_multi_fpc1 | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_multi_fpc2 | D:FPC | D:LRTDOM+FPC | D:LRTDOM+FPC | X:empty_domain | N:EMPTY | D:LRTDOM+FPC | D:LRTDOM+FPC |
| T_probs | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_sc | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_sc_fpc | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_srs | A | A | A | X:empty_domain | D:ONELEVEL | A | A |
| T_srs_fpc | A | A | A | X:empty_domain | D:ONELEVEL | A | A |
| T_strat | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_strat_fpc | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| T_wt | A | D:LRTDOM | D:LRTDOM | X:empty_domain | D:ONELEVEL | D:LRTDOM | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM | D:LRTDOM | X:empty_domain | X:empty_domain | D:LRTDOM | D:LRTDOM |
| TP_full | A | D:LRTDOM | D:LRTDOM | X:empty_domain | X:empty_domain | D:LRTDOM | D:LRTDOM |
| TP_simple | DD:TP341 | D:LRTDOM | D:LRTDOM | X:empty_domain | X:empty_domain | D:LRTDOM | D:LRTDOM |

Variant `na_y` (edge `na_outcome`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_wt | D:NP443 | D:LRTDOM+NP443 |
| R_JK1_mse | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |

Variant `nested_LRT_Chisq` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_wt | N:NEAREST_AGREES | D:LRTDOM |
| R_BRR_mse | Cp | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| T_wt | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |

Variant `nested_LRT_F` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_post | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_rake | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_JK1 | D:NP443 | D:LRTDOM+NP443 |
| NP_JKn | D:NP443 | D:LRTDOM+NP443 |
| NP_wt | D:NP443 | D:LRTDOM+NP443 |
| R_ACS_mse | A | D:LRTDOM |
| R_ACS_nomse | A | D:LRTDOM |
| R_boot_mse | A | D:LRTDOM |
| R_boot_nomse | A | D:LRTDOM |
| R_BRR_mse | Cp | D:LRTDOM |
| R_BRR_nomse | A | D:LRTDOM |
| R_Fay_mse | A | D:LRTDOM |
| R_Fay_nomse | A | D:LRTDOM |
| R_JK1_mse | A | D:LRTDOM |
| R_JK1_nomse | A | D:LRTDOM |
| R_JK2_mse | A | D:LRTDOM |
| R_JK2_nomse | A | D:LRTDOM |
| R_JKn_mse | A | D:LRTDOM |
| R_JKn_nomse | A | D:LRTDOM |
| R_other_mse | A | D:LRTDOM |
| R_other_nomse | A | D:LRTDOM |
| R_SDR_mse | A | D:LRTDOM |
| R_SDR_nomse | A | D:LRTDOM |
| T_clus | A | D:LRTDOM |
| T_clus_fpc | A | D:LRTDOM |
| T_multi | A | D:LRTDOM |
| T_multi_fpc1 | A | D:LRTDOM |
| T_multi_fpc2 | D:FPC | D:LRTDOM+FPC |
| T_probs | A | D:LRTDOM |
| T_sc | A | D:LRTDOM |
| T_sc_fpc | A | D:LRTDOM |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | D:LRTDOM |
| T_strat_fpc | A | D:LRTDOM |
| T_wt | A | D:LRTDOM |
| TP_approx | DD:TP341 | D:LRTDOM |
| TP_full | A | D:LRTDOM |
| TP_simple | DD:TP341 | D:LRTDOM |

Variant `nested_Wald_F` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | Cp | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | A | A |
| TP_simple | DD:TP341 | DD:TP341 |

Variant `null_Wald` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_wt | D:NP443 | D:NP443 |
| R_BRR_mse | Cp | A |
| R_JK1_nomse | A | A |
| T_sc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |

Variant `qb_LRT_F` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_post | D:GLMCAL | D:LRTDOM+GLMCAL |
| CAL_rake | D:GLMCAL | D:LRTDOM+GLMCAL |
| NP_boot | D:DEFF | D:LRTDOM |
| NP_JK1 | D:NP443+RAWW | D:LRTDOM+NP443 |
| NP_JKn | D:NP443+RAWW | D:LRTDOM+NP443 |
| NP_wt | D:NP443+RAWW | D:LRTDOM+NP443 |
| R_ACS_mse | D:RAWW | D:LRTDOM+RAWW |
| R_ACS_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_boot_mse | D:RAWW | D:LRTDOM+RAWW |
| R_boot_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_BRR_mse | D:RAWW | D:LRTDOM+RAWW |
| R_BRR_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_Fay_mse | D:RAWW | D:LRTDOM+RAWW |
| R_Fay_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_JK1_mse | D:RAWW | D:LRTDOM+RAWW |
| R_JK1_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_JK2_mse | D:RAWW | D:LRTDOM+RAWW |
| R_JK2_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_JKn_mse | D:RAWW | D:LRTDOM+RAWW |
| R_JKn_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_other_mse | D:RAWW | D:LRTDOM+RAWW |
| R_other_nomse | D:RAWW | D:LRTDOM+RAWW |
| R_SDR_mse | D:RAWW | D:LRTDOM+RAWW |
| R_SDR_nomse | D:RAWW | D:LRTDOM+RAWW |
| T_clus | D:RAWW | D:LRTDOM+RAWW |
| T_clus_fpc | D:RAWW | D:LRTDOM+RAWW |
| T_multi | D:RAWW | D:LRTDOM+RAWW |
| T_multi_fpc1 | D:RAWW | D:LRTDOM+RAWW |
| T_multi_fpc2 | D:FPC | D:LRTDOM+FPC |
| T_probs | D:RAWW | D:LRTDOM+RAWW |
| T_sc | D:RAWW | D:LRTDOM+RAWW |
| T_sc_fpc | D:RAWW | D:LRTDOM+RAWW |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | D:RAWW | D:LRTDOM+RAWW |
| T_strat_fpc | D:RAWW | D:LRTDOM+RAWW |
| T_wt | D:RAWW | D:LRTDOM+RAWW |
| TP_approx | DD:TP341 | D:LRTDOM |
| TP_full | D:RAWW | D:LRTDOM+RAWW |
| TP_simple | DD:TP341 | D:LRTDOM |

Variant `qb_Wald_F` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:RAWW+NP443 |
| NP_JKn | D:NP443 | D:RAWW+NP443 |
| NP_wt | D:RAWW+NP443 | D:RAWW+NP443 |
| R_ACS_mse | A | D:RAWW |
| R_ACS_nomse | D:RAWW | D:RAWW |
| R_boot_mse | D:RAWW | D:RAWW |
| R_boot_nomse | D:RAWW | D:RAWW |
| R_BRR_mse | D:RAWW | D:RAWW |
| R_BRR_nomse | D:RAWW | D:RAWW |
| R_Fay_mse | A | D:RAWW |
| R_Fay_nomse | D:RAWW | D:RAWW |
| R_JK1_mse | A | D:RAWW |
| R_JK1_nomse | A | D:RAWW |
| R_JK2_mse | A | D:RAWW |
| R_JK2_nomse | A | D:RAWW |
| R_JKn_mse | A | D:RAWW |
| R_JKn_nomse | A | D:RAWW |
| R_other_mse | A | D:RAWW |
| R_other_nomse | A | D:RAWW |
| R_SDR_mse | A | D:RAWW |
| R_SDR_nomse | D:RAWW | D:RAWW |
| T_clus | D:RAWW | D:RAWW |
| T_clus_fpc | D:RAWW | D:RAWW |
| T_multi | D:RAWW | D:RAWW |
| T_multi_fpc1 | D:RAWW | D:RAWW |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | D:RAWW | D:RAWW |
| T_sc | D:RAWW | D:RAWW |
| T_sc_fpc | D:RAWW | D:RAWW |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | D:RAWW | D:RAWW |
| T_strat_fpc | D:RAWW | D:RAWW |
| T_wt | D:RAWW | D:RAWW |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | D:RAWW | D:RAWW |
| TP_simple | DD:TP341 | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | X:insufficient_df_for_anova | X:insufficient_df_for_anova |
| NP_wt | D:NP443 | D:LRTDOM+NP443 |
| R_JK1_mse | A | D:LRTDOM |
| T_sc | X:insufficient_df_for_anova | X:insufficient_df_for_anova |
| TP_approx | X:error | X:error |

Variant `Wald_Chisq` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | Cp | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | A | A |
| TP_simple | DD:TP341 | DD:TP341 |

Variant `Wald_F` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | Cp | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | A | A |
| TP_simple | DD:TP341 | DD:TP341 |

Edge and option variants.

| Variant | Edge | Design | Subset | Status |
|---|---|---|---|---|
| default | none | * | grp_dom | A |
| default | none | * | grp_single | A |
| default | none | * | grp1 | A |
| default | none | * | grp2 | A |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | D:LRTDOM |
| adjust | T_sc | dom_lonely | D:LRTDOM |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | D:LRTDOM |
| average | T_sc | dom_lonely | D:LRTDOM |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | D:LRTDOM |
| certainty | T_sc | dom_lonely | D:LRTDOM |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | D:LRTDOM |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | D:LRTDOM |
| remove | T_sc | dom_lonely | D:LRTDOM |
| remove | LONELY_remove | whole | A |

### `get_diffs` (diffs)

Variant `binom_ame` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 |
|---|---|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| NP_boot | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |  |  |
| R_ACS_nomse | D:CONFINT | D:CONFINT |  |  |
| R_boot_mse | D:CONFINT | D:CONFINT |  |  |
| R_boot_nomse | D:CONFINT | D:CONFINT |  |  |
| R_BRR_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_mse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK2_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_mse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_nomse | D:CONFINT | D:CONFINT |  |  |
| R_other_mse | D:CONFINT | D:CONFINT |  |  |
| R_other_nomse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_mse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_nomse | D:CONFINT | D:CONFINT |  |  |
| T_clus | D:CONFINT | D:CONFINT |  |  |
| T_clus_fpc | D:CONFINT | D:CONFINT |  |  |
| T_multi | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |  |  |
| T_probs | D:CONFINT | D:CONFINT |  |  |
| T_sc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |  |  |
| T_srs | D:CONFINT | D:CONFINT |  |  |
| T_srs_fpc | D:CONFINT | D:CONFINT |  |  |
| T_strat | D:CONFINT | D:CONFINT |  |  |
| T_strat_fpc | D:CONFINT | D:CONFINT |  |  |
| T_wt | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:RAWW+CONFINT | D:RAWW+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |

Variant `binom_ame_cov` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_boot | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |
| R_ACS_nomse | D:CONFINT | D:CONFINT |
| R_boot_mse | D:CONFINT | D:CONFINT |
| R_boot_nomse | D:CONFINT | D:CONFINT |
| R_BRR_mse | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |
| R_Fay_mse | D:CONFINT | D:CONFINT |
| R_Fay_nomse | D:CONFINT | D:CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| R_JK1_nomse | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |
| R_JK2_nomse | D:CONFINT | D:CONFINT |
| R_JKn_mse | D:CONFINT | D:CONFINT |
| R_JKn_nomse | D:CONFINT | D:CONFINT |
| R_other_mse | D:CONFINT | D:CONFINT |
| R_other_nomse | D:CONFINT | D:CONFINT |
| R_SDR_mse | D:CONFINT | D:CONFINT |
| R_SDR_nomse | D:CONFINT | D:CONFINT |
| T_clus | D:CONFINT | D:CONFINT |
| T_clus_fpc | D:CONFINT | D:CONFINT |
| T_multi | D:CONFINT | D:CONFINT |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |
| T_probs | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |
| T_srs | D:CONFINT | D:CONFINT |
| T_srs_fpc | D:CONFINT | D:CONFINT |
| T_strat | D:CONFINT | D:CONFINT |
| T_strat_fpc | D:CONFINT | D:CONFINT |
| T_wt | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `binom_link` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_boot | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |
| R_ACS_nomse | D:CONFINT | D:CONFINT |
| R_boot_mse | D:CONFINT | D:CONFINT |
| R_boot_nomse | D:CONFINT | D:CONFINT |
| R_BRR_mse | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |
| R_Fay_mse | D:CONFINT | D:CONFINT |
| R_Fay_nomse | D:CONFINT | D:CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| R_JK1_nomse | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |
| R_JK2_nomse | D:CONFINT | D:CONFINT |
| R_JKn_mse | D:CONFINT | D:CONFINT |
| R_JKn_nomse | D:CONFINT | D:CONFINT |
| R_other_mse | D:CONFINT | D:CONFINT |
| R_other_nomse | D:CONFINT | D:CONFINT |
| R_SDR_mse | D:CONFINT | D:CONFINT |
| R_SDR_nomse | D:CONFINT | D:CONFINT |
| T_clus | D:CONFINT | D:CONFINT |
| T_clus_fpc | D:CONFINT | D:CONFINT |
| T_multi | D:CONFINT | D:CONFINT |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |
| T_probs | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |
| T_srs | D:CONFINT | D:CONFINT |
| T_srs_fpc | D:CONFINT | D:CONFINT |
| T_strat | D:CONFINT | D:CONFINT |
| T_strat_fpc | D:CONFINT | D:CONFINT |
| T_wt | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_boot | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |
| R_ACS_nomse | D:CONFINT | D:CONFINT |
| R_boot_mse | D:CONFINT | D:CONFINT |
| R_boot_nomse | D:CONFINT | D:CONFINT |
| R_BRR_mse | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |
| R_Fay_mse | D:CONFINT | D:CONFINT |
| R_Fay_nomse | D:CONFINT | D:CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| R_JK1_nomse | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |
| R_JK2_nomse | D:CONFINT | D:CONFINT |
| R_JKn_mse | D:CONFINT | D:CONFINT |
| R_JKn_nomse | D:CONFINT | D:CONFINT |
| R_other_mse | D:CONFINT | D:CONFINT |
| R_other_nomse | D:CONFINT | D:CONFINT |
| R_SDR_mse | D:CONFINT | D:CONFINT |
| R_SDR_nomse | D:CONFINT | D:CONFINT |
| T_clus | D:CONFINT | D:CONFINT |
| T_clus_fpc | D:CONFINT | D:CONFINT |
| T_multi | D:CONFINT | D:CONFINT |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |
| T_probs | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |
| T_srs | D:CONFINT | D:CONFINT |
| T_srs_fpc | D:CONFINT | D:CONFINT |
| T_strat | D:CONFINT | D:CONFINT |
| T_strat_fpc | D:CONFINT | D:CONFINT |
| T_wt | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `constant` (edge `constant`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `covariates` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 |
|---|---|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| NP_boot | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |  |  |
| R_ACS_nomse | D:CONFINT | D:CONFINT |  |  |
| R_boot_mse | D:CONFINT | D:CONFINT |  |  |
| R_boot_nomse | D:CONFINT | D:CONFINT |  |  |
| R_BRR_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_mse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK2_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_mse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_nomse | D:CONFINT | D:CONFINT |  |  |
| R_other_mse | D:CONFINT | D:CONFINT |  |  |
| R_other_nomse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_mse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_nomse | D:CONFINT | D:CONFINT |  |  |
| T_clus | D:CONFINT | D:CONFINT |  |  |
| T_clus_fpc | D:CONFINT | D:CONFINT |  |  |
| T_multi | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |  |  |
| T_probs | D:CONFINT | D:CONFINT |  |  |
| T_sc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |  |  |
| T_srs | D:CONFINT | D:CONFINT |  |  |
| T_srs_fpc | D:CONFINT | D:CONFINT |  |  |
| T_strat | D:CONFINT | D:CONFINT |  |  |
| T_strat_fpc | D:CONFINT | D:CONFINT |  |  |
| T_wt | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | X:empty_domain | D:GLMCAL | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | X:empty_domain | D:GLMCAL | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | X:empty_domain | D:GLMCAL | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL |
| NP_boot | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | X:empty_domain | D:ONELEVEL | D:NP443+CONFINT | D:NP443+CONFINT | D:ONELEVEL |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | X:empty_domain | D:ONELEVEL | D:NP443+CONFINT | D:NP443+CONFINT | D:ONELEVEL |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | X:empty_domain | D:ONELEVEL | D:NP443+CONFINT | D:NP443+CONFINT | D:ONELEVEL |
| R_ACS_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_ACS_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_boot_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_boot_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_BRR_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_BRR_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_Fay_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_Fay_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JK1_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JK1_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JK2_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JK2_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JKn_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_JKn_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_other_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_other_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_SDR_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| R_SDR_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_clus | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_clus_fpc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_multi | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_multi_fpc1 | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT | D:FPC+CONFINT | D:FPC+CONFINT | D:FPC+CONFINT | D:FPC+CONFINT | X:empty_domain | N:EMPTY | D:FPC+CONFINT | D:FPC+CONFINT | D:FPC |
| T_probs | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_sc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_sc_fpc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_srs | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_srs_fpc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_strat | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_strat_fpc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| T_wt | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT | X:empty_domain | D:ONELEVEL | D:CONFINT | D:CONFINT | D:ONELEVEL |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | X:empty_domain | X:empty_domain | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:ONELEVEL |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | X:empty_domain | X:empty_domain | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:ONELEVEL |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | X:empty_domain | X:empty_domain | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:ONELEVEL |

Variant `holm` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 |
|---|---|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |  |  |
| NP_boot | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |  |  |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |  |  |
| R_ACS_nomse | D:CONFINT | D:CONFINT |  |  |
| R_boot_mse | D:CONFINT | D:CONFINT |  |  |
| R_boot_nomse | D:CONFINT | D:CONFINT |  |  |
| R_BRR_mse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_mse | D:CONFINT | D:CONFINT |  |  |
| R_Fay_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK1_nomse | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |  |  |
| R_JK2_nomse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_mse | D:CONFINT | D:CONFINT |  |  |
| R_JKn_nomse | D:CONFINT | D:CONFINT |  |  |
| R_other_mse | D:CONFINT | D:CONFINT |  |  |
| R_other_nomse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_mse | D:CONFINT | D:CONFINT |  |  |
| R_SDR_nomse | D:CONFINT | D:CONFINT |  |  |
| T_clus | D:CONFINT | D:CONFINT |  |  |
| T_clus_fpc | D:CONFINT | D:CONFINT |  |  |
| T_multi | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |  |  |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |  |  |
| T_probs | D:CONFINT | D:CONFINT |  |  |
| T_sc | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |  |  |
| T_srs | D:CONFINT | D:CONFINT |  |  |
| T_srs_fpc | D:CONFINT | D:CONFINT |  |  |
| T_strat | D:CONFINT | D:CONFINT |  |  |
| T_strat_fpc | D:CONFINT | D:CONFINT |  |  |
| T_wt | D:CONFINT | D:CONFINT | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |  |  |

Variant `na_treats` (edge `na_treats`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `na_y` (edge `na_outcome`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DIFFSN+CONFINT | D:GLMCAL+DIFFSN+CONFINT |
| NP_wt | D:NP443+DIFFSN+CONFINT | D:NP443+DIFFSN+CONFINT |
| R_JK1_mse | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| T_sc | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `pct` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_boot | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |
| R_ACS_nomse | D:CONFINT | D:CONFINT |
| R_boot_mse | D:CONFINT | D:CONFINT |
| R_boot_nomse | D:CONFINT | D:CONFINT |
| R_BRR_mse | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |
| R_Fay_mse | D:CONFINT | D:CONFINT |
| R_Fay_nomse | D:CONFINT | D:CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| R_JK1_nomse | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |
| R_JK2_nomse | D:CONFINT | D:CONFINT |
| R_JKn_mse | D:CONFINT | D:CONFINT |
| R_JKn_nomse | D:CONFINT | D:CONFINT |
| R_other_mse | D:CONFINT | D:CONFINT |
| R_other_nomse | D:CONFINT | D:CONFINT |
| R_SDR_mse | D:CONFINT | D:CONFINT |
| R_SDR_nomse | D:CONFINT | D:CONFINT |
| T_clus | D:CONFINT | D:CONFINT |
| T_clus_fpc | D:CONFINT | D:CONFINT |
| T_multi | D:CONFINT | D:CONFINT |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |
| T_probs | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |
| T_srs | D:CONFINT | D:CONFINT |
| T_srs_fpc | D:CONFINT | D:CONFINT |
| T_strat | D:CONFINT | D:CONFINT |
| T_strat_fpc | D:CONFINT | D:CONFINT |
| T_wt | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `ref_b` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_post | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| CAL_rake | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_boot | D:CONFINT | D:CONFINT |
| NP_JK1 | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_JKn | D:NP443+CONFINT | D:NP443+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_ACS_mse | D:CONFINT | D:CONFINT |
| R_ACS_nomse | D:CONFINT | D:CONFINT |
| R_boot_mse | D:CONFINT | D:CONFINT |
| R_boot_nomse | D:CONFINT | D:CONFINT |
| R_BRR_mse | D:CONFINT | D:CONFINT |
| R_BRR_nomse | D:CONFINT | D:CONFINT |
| R_Fay_mse | D:CONFINT | D:CONFINT |
| R_Fay_nomse | D:CONFINT | D:CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| R_JK1_nomse | D:CONFINT | D:CONFINT |
| R_JK2_mse | D:CONFINT | D:CONFINT |
| R_JK2_nomse | D:CONFINT | D:CONFINT |
| R_JKn_mse | D:CONFINT | D:CONFINT |
| R_JKn_nomse | D:CONFINT | D:CONFINT |
| R_other_mse | D:CONFINT | D:CONFINT |
| R_other_nomse | D:CONFINT | D:CONFINT |
| R_SDR_mse | D:CONFINT | D:CONFINT |
| R_SDR_nomse | D:CONFINT | D:CONFINT |
| T_clus | D:CONFINT | D:CONFINT |
| T_clus_fpc | D:CONFINT | D:CONFINT |
| T_multi | D:CONFINT | D:CONFINT |
| T_multi_fpc1 | D:CONFINT | D:CONFINT |
| T_multi_fpc2 | D:FPC+CONFINT | D:FPC+CONFINT |
| T_probs | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| T_sc_fpc | D:CONFINT | D:CONFINT |
| T_srs | D:CONFINT | D:CONFINT |
| T_srs_fpc | D:CONFINT | D:CONFINT |
| T_strat | D:CONFINT | D:CONFINT |
| T_strat_fpc | D:CONFINT | D:CONFINT |
| T_wt | D:CONFINT | D:CONFINT |
| TP_approx | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_full | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |
| TP_simple | D:DIFFSN+CONFINT | D:DIFFSN+CONFINT |

Variant `small_n` (edge `small_n`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_wt | D:NP443+CONFINT | D:NP443+CONFINT |
| R_JK1_mse | D:CONFINT | D:CONFINT |
| T_sc | D:CONFINT | D:CONFINT |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+CONFINT | D:GLMCAL+CONFINT |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | D:CONFINT |
| adjust | T_sc | dom_lonely | D:CONFINT |
| adjust | LONELY_adjust | whole | D:CONFINT |
| average | LONELY_average | dom_col | D:CONFINT |
| average | T_sc | dom_lonely | D:CONFINT |
| average | LONELY_average | whole | D:CONFINT |
| certainty | LONELY_certainty | dom_col | D:CONFINT |
| certainty | T_sc | dom_lonely | D:CONFINT |
| certainty | LONELY_certainty | whole | D:CONFINT |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | D:CONFINT |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | D:CONFINT |
| remove | T_sc | dom_lonely | D:CONFINT |
| remove | LONELY_remove | whole | D:CONFINT |

### `survey_glm` (glm)

Variant `binom_interact` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| CAL_post | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| CAL_rake | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| NP_boot | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| NP_JK1 | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_JKn | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:RAWW+NP443+AIC+PREDSE |
| R_ACS_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_ACS_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc1 | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |
| T_probs | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_strat | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_strat_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| TP_approx | X:error | D:DFRESID+RAWW+AIC+PREDSE |
| TP_full | X:error | D:DFRESID+RAWW+AIC+PREDSE |
| TP_simple | X:error | D:DFRESID+RAWW+AIC+PREDSE |

Variant `binomial` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| CAL_post | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| CAL_rake | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| NP_boot | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| NP_JK1 | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_JKn | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_wt | D:RAWW+NP443+AIC+PREDSE | D:RAWW+NP443+AIC+PREDSE |
| R_ACS_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_ACS_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc1 | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |
| T_probs | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_strat | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_strat_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| TP_approx | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_full | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| TP_simple | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `constant` (edge `constant`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+AIC+RAWW | D:GLMCAL+DFRESID+AIC+RAWW |
| NP_wt | D:NP443+AIC+RAWW | D:NP443+AIC+RAWW |
| R_JK1_mse | D:DFRESID+AIC+RAWW+PREDSE | D:DFRESID+AIC+RAWW+PREDSE |
| T_sc | D:DFRESID+AIC+RAWW | D:DFRESID+AIC+RAWW |
| TP_approx | D:DFRESID+AIC+RAWW | D:DFRESID+AIC+RAWW |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:error | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |
| CAL_post | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:error | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |
| CAL_rake | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:error | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |  |
| NP_boot | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| NP_JK1 | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE |  |
| NP_JKn | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:NP443+DFRESID+RAWW+AIC+PREDSE |  |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |  |
| R_ACS_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_ACS_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_boot_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_boot_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_BRR_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_BRR_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_Fay_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_Fay_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JK1_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JK1_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JK2_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JK2_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JKn_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_JKn_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_other_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_other_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_SDR_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| R_SDR_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_clus | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_clus_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_multi | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_multi_fpc1 | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | N:EMPTY | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |  |
| T_probs | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_sc_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |
| T_strat | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_strat_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |  |  | X:empty_domain | D:ONELEVEL | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |  |
| TP_approx | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:empty_domain | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| TP_full | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:empty_domain | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| TP_simple | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |  |  | X:empty_domain | X:empty_domain | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |  |
| * |  |  |  | A | A | A |  |  |  |  | A |

Variant `na_fail` (edge `na_fail`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | X:na_in_data | X:na_in_data |
| NP_wt | X:na_in_data | X:na_in_data |
| R_JK1_mse | X:na_in_data | X:na_in_data |
| T_sc | X:na_in_data | X:na_in_data |
| TP_approx | X:na_in_data | X:na_in_data |

Variant `na_x` (edge `na_predictor`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |
| R_JK1_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_approx | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `na_y` (edge `na_outcome`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |
| R_JK1_mse | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_approx | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `poisson` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| CAL_post | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| CAL_rake | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_boot | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| NP_JK1 | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_JKn | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |
| R_ACS_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_ACS_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_clus_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi_fpc1 | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |
| T_probs | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_strat | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_strat_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| TP_approx | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_full | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_simple | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `quasibinomial` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| CAL_post | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| CAL_rake | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE | D:RAWW+GLMCAL+DFRESID+AIC+PREDSE |
| NP_boot | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| NP_JK1 | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_JKn | D:RAWW+NP443+DFRESID+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_wt | D:RAWW+NP443+AIC+PREDSE | D:RAWW+NP443+AIC+PREDSE |
| R_ACS_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_ACS_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc1 | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |
| T_probs | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_sc_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_strat | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_strat_fpc | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| TP_approx | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_full | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| TP_simple | D:RAWW+DFRESID+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `quasipoisson` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| CAL_post | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| CAL_rake | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_boot | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| NP_JK1 | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_JKn | D:NP443+DFRESID+RAWW+AIC+PREDSE | D:RAWW+NP443+DFRESID+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |
| R_ACS_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_ACS_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_boot_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_BRR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_Fay_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK1_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JK2_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_JKn_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_mse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_other_nomse | D:DFRESID+RAWW+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_mse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| R_SDR_nomse | D:RAWW+DFRESID+AIC+PREDSE | D:RAWW+DFRESID+AIC+PREDSE |
| T_clus | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_clus_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi_fpc1 | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_multi_fpc2 | D:FPC+DFRESID+RAWW+AIC+PREDSE | D:FPC+DFRESID+RAWW+AIC+PREDSE |
| T_probs | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_sc_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_srs | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_srs_fpc | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_strat | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_strat_fpc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| T_wt | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| TP_approx | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_full | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_simple | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |

Variant `small_n` (edge `small_n`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_wt | D:NP443+RAWW+AIC+PREDSE | D:NP443+RAWW+AIC+PREDSE |
| R_JK1_mse | D:RAWW+AIC+PREDSE | D:RAWW+AIC+PREDSE |
| T_sc | D:DFRESID+RAWW+AIC+PREDSE | D:DFRESID+RAWW+AIC+PREDSE |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE | D:GLMCAL+DFRESID+RAWW+AIC+PREDSE |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | D:DFRESID+RAWW+AIC+PREDSE |
| adjust | T_sc | dom_lonely | D:DFRESID+RAWW+AIC+PREDSE |
| adjust | LONELY_adjust | whole | D:DFRESID+RAWW+AIC+PREDSE |
| average | LONELY_average | dom_col | D:DFRESID+RAWW+AIC+PREDSE |
| average | T_sc | dom_lonely | D:DFRESID+RAWW+AIC+PREDSE |
| average | LONELY_average | whole | D:DFRESID+RAWW+AIC+PREDSE |
| certainty | LONELY_certainty | dom_col | D:DFRESID+RAWW+AIC+PREDSE |
| certainty | T_sc | dom_lonely | D:DFRESID+RAWW+AIC+PREDSE |
| certainty | LONELY_certainty | whole | D:DFRESID+RAWW+AIC+PREDSE |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | D:DFRESID+RAWW+AIC+PREDSE |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | D:DFRESID+RAWW+AIC+PREDSE |
| remove | T_sc | dom_lonely | D:DFRESID+RAWW+AIC+PREDSE |
| remove | LONELY_remove | whole | D:DFRESID+RAWW+AIC+PREDSE |

### `get_pairwise` (ttest)

Variant `bonferroni` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | A | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | A | A |
| TP_simple | DD:TP341 | DD:TP341 |

Variant `none` (edge `none`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | A | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | DD:TP341 | DD:TP341 |
| TP_full | A | A |
| TP_simple | DD:TP341 | DD:TP341 |

Variant `ref_fullglm` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |  |
| CAL_rake | D:GLMCAL | D:GLMCAL |  |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:REFCHOICE | N:REFCHOICE |  |
| NP_JKn | N:REFCHOICE | N:REFCHOICE |  |
| NP_wt | N:REFCHOICE | N:REFCHOICE | N:REFCHOICE |
| R_ACS_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_ACS_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_boot_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_boot_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_BRR_mse | DD:REFCHOICE | DD:REFCHOICE | DD:REFCHOICE |
| R_BRR_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_Fay_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_Fay_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_JK1_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_JK1_nomse | DD:REFCHOICE | DD:REFCHOICE | DD:REFCHOICE |
| R_JK2_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_JK2_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_JKn_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_JKn_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_other_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_other_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_SDR_mse | DD:REFCHOICE | DD:REFCHOICE |  |
| R_SDR_nomse | DD:REFCHOICE | DD:REFCHOICE |  |
| T_clus | DD:REFCHOICE | DD:REFCHOICE |  |
| T_clus_fpc | DD:REFCHOICE | DD:REFCHOICE |  |
| T_multi | DD:REFCHOICE | DD:REFCHOICE |  |
| T_multi_fpc1 | DD:REFCHOICE | DD:REFCHOICE |  |
| T_multi_fpc2 | D:FPC | D:FPC |  |
| T_probs | DD:REFCHOICE | DD:REFCHOICE |  |
| T_sc | DD:REFCHOICE | DD:REFCHOICE | DD:REFCHOICE |
| T_sc_fpc | DD:REFCHOICE | DD:REFCHOICE |  |
| T_srs | DD:REFCHOICE | DD:REFCHOICE |  |
| T_srs_fpc | DD:REFCHOICE | DD:REFCHOICE |  |
| T_strat | DD:REFCHOICE | DD:REFCHOICE |  |
| T_strat_fpc | DD:REFCHOICE | DD:REFCHOICE |  |
| T_wt | DD:REFCHOICE | DD:REFCHOICE | DD:REFCHOICE |
| TP_approx | DD:TP341+REFCHOICE | DD:TP341+REFCHOICE | DD:TP341+REFCHOICE |
| TP_full | DD:REFCHOICE | DD:REFCHOICE |  |
| TP_simple | DD:TP341+REFCHOICE | DD:TP341+REFCHOICE |  |

Variant `default` (edge `none`).

| Design | grp2 |
|---|---|
| CAL_lin | D:GLMCAL |
| CAL_post | A |
| CAL_rake | A |
| NP_boot | N:NPBOOT |
| NP_JK1 | D:NP443 |
| NP_JKn | D:NP443 |
| NP_wt | D:NP443 |
| R_ACS_mse | A |
| R_ACS_nomse | A |
| R_boot_mse | A |
| R_boot_nomse | A |
| R_BRR_mse | A |
| R_BRR_nomse | A |
| R_Fay_mse | A |
| R_Fay_nomse | A |
| R_JK1_mse | A |
| R_JK1_nomse | A |
| R_JK2_mse | A |
| R_JK2_nomse | A |
| R_JKn_mse | A |
| R_JKn_nomse | A |
| R_other_mse | A |
| R_other_nomse | A |
| R_SDR_mse | A |
| R_SDR_nomse | A |
| T_clus | A |
| T_clus_fpc | A |
| T_multi | A |
| T_multi_fpc1 | A |
| T_multi_fpc2 | D:FPC |
| T_probs | A |
| T_sc | A |
| T_sc_fpc | A |
| T_srs | A |
| T_srs_fpc | A |
| T_strat | A |
| T_strat_fpc | A |
| T_wt | A |
| TP_approx | DD:TP341 |
| TP_full | A |
| TP_simple | DD:TP341 |

### `get_t_test` (ttest)

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | A | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | D:TTESTN | D:TTESTN |
| TP_full | D:TTESTN | D:TTESTN |
| TP_simple | D:TTESTN | D:TTESTN |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL | D:GLMCAL | D:GLMCAL |  | D:GLMCAL | X:empty_domain | X:by_one_level | D:GLMCAL | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL | D:GLMCAL | A |  | A | X:empty_domain | X:by_one_level | D:GLMCAL | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL | D:GLMCAL | D:GLMCAL |  | D:GLMCAL | X:empty_domain | X:by_one_level | D:GLMCAL | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |  | N:NPBOOT | X:empty_domain | X:by_one_level | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 | D:NP443 | D:NP443 |  | D:NP443 | X:empty_domain | X:by_one_level | D:NP443 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 | D:NP443 | D:NP443 |  | D:NP443 | X:empty_domain | X:by_one_level | D:NP443 | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 | D:NP443 | D:NP443 |  | D:NP443 | X:empty_domain | X:by_one_level | D:NP443 | D:NP443 | D:NP443 |
| R_ACS_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_ACS_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_boot_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_boot_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_BRR_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_BRR_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_Fay_mse | Cp | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_Fay_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JK1_mse | A | A | A | Cp |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JK1_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JK2_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JK2_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JKn_mse | Cp | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_JKn_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_other_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_other_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_SDR_mse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| R_SDR_nomse | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_clus | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_clus_fpc | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_multi | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_multi_fpc1 | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC |  | D:FPC | X:empty_domain | X:by_one_level | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_sc | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_sc_fpc | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_srs | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_srs_fpc | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_strat | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_strat_fpc | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| T_wt | A | A | A | A |  | A | X:empty_domain | X:by_one_level | A | A | A |
| TP_approx | D:TTESTN | D:TTESTN | D:TTESTN | D:TTESTN |  | D:TTESTN | X:empty_domain | X:empty_domain | D:TTESTN | D:TTESTN | D:TTESTN |
| TP_full | D:TTESTN | D:TTESTN | D:TTESTN | D:TTESTN |  | D:TTESTN | X:empty_domain | X:empty_domain | D:TTESTN | D:TTESTN | D:TTESTN |
| TP_simple | D:TTESTN | D:TTESTN | D:TTESTN | D:TTESTN |  | D:TTESTN | X:empty_domain | X:empty_domain | D:TTESTN | D:TTESTN | D:TTESTN |
| * |  |  |  |  | A |  |  |  |  |  |  |

Variant `logical_by` (edge `logical_by`).

| Design | whole | dom_col |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| CAL_post | D:GLMCAL | D:GLMCAL |
| CAL_rake | D:GLMCAL | D:GLMCAL |
| NP_boot | N:NPBOOT | N:NPBOOT |
| NP_JK1 | D:NP443 | D:NP443 |
| NP_JKn | D:NP443 | D:NP443 |
| NP_wt | D:NP443 | D:NP443 |
| R_ACS_mse | A | A |
| R_ACS_nomse | A | A |
| R_boot_mse | A | A |
| R_boot_nomse | A | A |
| R_BRR_mse | A | A |
| R_BRR_nomse | A | A |
| R_Fay_mse | A | A |
| R_Fay_nomse | A | A |
| R_JK1_mse | A | A |
| R_JK1_nomse | A | A |
| R_JK2_mse | A | A |
| R_JK2_nomse | A | A |
| R_JKn_mse | A | A |
| R_JKn_nomse | A | A |
| R_other_mse | A | A |
| R_other_nomse | A | A |
| R_SDR_mse | A | A |
| R_SDR_nomse | A | A |
| T_clus | A | A |
| T_clus_fpc | A | A |
| T_multi | A | A |
| T_multi_fpc1 | A | A |
| T_multi_fpc2 | D:FPC | D:FPC |
| T_probs | A | A |
| T_sc | A | A |
| T_sc_fpc | A | A |
| T_srs | A | A |
| T_srs_fpc | A | A |
| T_strat | A | A |
| T_strat_fpc | A | A |
| T_wt | A | A |
| TP_approx | D:TTESTN | D:TTESTN |
| TP_full | D:TTESTN | D:TTESTN |
| TP_simple | D:TTESTN | D:TTESTN |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_wt | D:NP443 | D:NP443 |
| R_JK1_mse | N:MCONST | N:MCONST |
| T_sc | N:MCONST | N:MCONST |
| TP_approx | D:TTESTN | D:TTESTN |

Variant `na_by` (edge `na_by`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_wt | D:NP443 | D:NP443 |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | D:TTESTN | D:TTESTN |

Variant `na_y` (edge `na_outcome`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_wt | D:NP443 | D:NP443 |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | D:TTESTN | D:TTESTN |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:GLMCAL | X:error |
| NP_wt | D:NP443 | D:ONELEVEL+NP443 |
| R_JK1_mse | A | D:ONELEVEL |
| T_sc | N:DFCLAMP | D:ONELEVEL |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:GLMCAL | D:GLMCAL |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | whole | A |

### `get_corr` (corr)

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | D:CORRCI | D:CORRCI | D:CORRCI |
| NP_wt | D:CORRCI | D:CORRCI | D:CORRCI |
| R_BRR_mse | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JK1_nomse | D:CORRCI | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI | D:CORRCI |
| T_wt | D:CORRCI | D:CORRCI | D:CORRCI |
| TP_approx | N:SVERR | N:SVERR | N:SVERR |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_post | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_rake | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | N:NEAREST_AGREES | D:CORRCI | D:CORRCI | D:CORRCI |
| NP_JK1 | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | N:NEAREST_AGREES | D:CORRCI | D:CORRCI | D:CORRCI |
| NP_JKn | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | N:NEAREST_AGREES | D:CORRCI | D:CORRCI | D:CORRCI |
| NP_wt | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:NEAREST_AGREES | N:NEAREST_AGREES | D:CORRCI | D:CORRCI | D:CORRCI |
| R_ACS_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_ACS_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_boot_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_boot_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_BRR_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_BRR_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_Fay_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_Fay_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JK1_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JK1_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JK2_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JK2_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JKn_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_JKn_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_other_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_other_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_SDR_mse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| R_SDR_nomse | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | N:EMPTY | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_clus | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_clus_fpc | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_multi | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_multi_fpc1 | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | A | A | D:FPC | D:FPC | D:FPC |
| T_probs | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_sc_fpc | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_srs | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_srs_fpc | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | A | A | D:FPC | D:FPC | D:FPC |
| T_strat | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_strat_fpc | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| T_wt | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | D:CORRCI | A | A | D:CORRCI | D:CORRCI | D:CORRCI |
| TP_approx | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | N:SVERR |
| TP_full | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | N:SVERR |
| TP_simple | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | N:SVERR |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | N:SVERR |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | D:CORRCI | D:CORRCI |
| R_JK1_mse | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI |
| TP_approx | N:SVERR | N:SVERR |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | D:CORRCI | D:CORRCI |
| R_JK1_mse | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI |
| TP_approx | N:SVERR | N:SVERR |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | D:CORRCI | D:CORRCI |
| R_JK1_mse | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI |
| TP_approx | N:SVERR | N:SVERR |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | D:CORRCI | D:CORRCI |
| R_JK1_mse | D:CORRCI | D:CORRCI |
| T_sc | D:CORRCI | D:CORRCI |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | D:CORRCI |
| adjust | T_sc | dom_lonely | D:CORRCI |
| adjust | LONELY_adjust | grp1 | D:CORRCI |
| adjust | LONELY_adjust | whole | D:CORRCI |
| average | LONELY_average | dom_col | D:CORRCI |
| average | T_sc | dom_lonely | D:CORRCI |
| average | LONELY_average | grp1 | D:CORRCI |
| average | LONELY_average | whole | D:CORRCI |
| certainty | LONELY_certainty | dom_col | D:CORRCI |
| certainty | T_sc | dom_lonely | D:CORRCI |
| certainty | LONELY_certainty | grp1 | D:CORRCI |
| certainty | LONELY_certainty | whole | D:CORRCI |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | D:CORRCI |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | D:CORRCI |
| remove | T_sc | dom_lonely | D:CORRCI |
| remove | LONELY_remove | grp1 | D:CORRCI |
| remove | LONELY_remove | whole | D:CORRCI |

### `get_covariance` (covariance)

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | N:SVERR | N:SVERR | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_post | D:CALVAR | D:CALVAR | D:CALVAR | A | A | A | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_rake | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | A | D:CALVAR | N:EMPTY | N:EMPTY | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:NEAREST_AGREES | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | N:EMPTY | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_sc | A | A | A | Cp | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_sc_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_strat | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_wt | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| TP_approx | N:SVERR | N:SVERR | N:SVERR | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | DD:TP341 |
| TP_full | N:SVERR | N:SVERR | N:SVERR | N:SVTP | N:SVTP | N:SVTP | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | N:SVTP |
| TP_simple | N:SVERR | N:SVERR | N:SVERR | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | DD:TP341 |

Variant `listwise` (edge `na_rm_T`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | N:SVERR | N:SVERR | DD:TP341 |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:insufficient_variables | X:insufficient_variables |
| NP_wt | X:insufficient_variables | X:insufficient_variables |
| R_JK1_mse | X:insufficient_variables | X:insufficient_variables |
| T_sc | X:insufficient_variables | X:insufficient_variables |
| TP_approx | X:insufficient_variables | X:insufficient_variables |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | A | A |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | Cp | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_quantiles` (quantiles)

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPQ | N:NPQ | N:NPQ |
| NP_wt | N:NPQ | N:NPQ | N:NPQ |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | DD:TP341 | A | N:SVERR |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| CAL_post | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| CAL_rake | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| NP_boot | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:EMPTY | N:EMPTY | N:NPQ | N:NPQ | N:NPQ |
| NP_JK1 | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:EMPTY | N:EMPTY | N:NPQ | N:NPQ | N:NPQ |
| NP_JKn | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:EMPTY | N:EMPTY | N:NPQ | N:NPQ | N:NPQ |
| NP_wt | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:NPQ | N:EMPTY | N:EMPTY | N:NPQ | N:NPQ | N:NPQ |
| R_ACS_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_boot_mse | Cp | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_BRR_mse | Cp | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_BRR_nomse | C | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_Fay_nomse | A | A | A | Cp | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JK1_nomse | A | A | A | Cp | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_clus | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi | Cp | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | N:EMPTY | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_sc | Cp | C | A | Cp | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_sc_fpc | C | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_strat | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| T_wt | C | A | A | A | A | A | N:EMPTY | N:EMPTY | A | A | A |
| TP_approx | DD:TP341 | C | A | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | A | A | N:SVERR |
| TP_full | A | A | A | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | A | A | N:SVERR |
| TP_simple | DD:TP341 | A | A | N:SVERR | N:SVERR | N:SVERR | N:EMPTY | N:EMPTY | A | A | N:SVERR |

Variant `median` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | A | A | A |
| NP_boot | N:NPQ | N:NPQ | N:NPQ |
| NP_wt | N:NPQ | N:NPQ | N:NPQ |
| R_BRR_mse | Cp | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | Cp | A | Cp |
| T_wt | C | A | A |
| TP_approx | DD:TP341 | A | N:SVERR |

Variant `tails` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | N:QNAN | N:QNAN | N:QNAN |
| NP_boot | N:NPQ | N:NPQ | N:NPQ |
| NP_wt | N:NPQ | N:QNAN | N:QNAN |
| R_BRR_mse | Cp | A | A |
| R_JK1_nomse | A | N:QNAN | N:QNAN |
| T_sc | N:QNAN | N:QNAN | N:QNAN |
| T_wt | C | N:QNAN | N:QNAN |
| TP_approx | N:QNAN | N:QNAN | N:SVERR |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | A | N:SVERR |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NPQ | N:NPQ |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | A | N:SVERR |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NPQ | N:NPQ |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | DD:TP341 | N:SVERR |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NPQ | N:NPQ |
| R_JK1_mse | A | A |
| T_sc | C | A |
| TP_approx | A | N:SVERR |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:QNAN | N:QNAN |
| NP_wt | N:QNAN+NPQ | N:QNAN |
| R_JK1_mse | A | N:QNAN |
| T_sc | N:QNAN | N:QNAN |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_variance` (variance)

Variant `conf90` (edge `conf90`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_BRR_mse | A | A | A |
| R_JK1_nomse | A | A | A |
| T_sc | A | A | A |
| T_wt | A | A | A |
| TP_approx | N:SVERR | N:SVERR | DD:TP341 |

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | N:EMPTY | A | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_post | D:CALVAR | D:CALVAR | D:CALVAR | A | A | A | N:EMPTY | A | D:CALVAR | D:CALVAR | D:CALVAR |
| CAL_rake | D:CALVAR | D:CALVAR | D:CALVAR | D:CALVAR | A | D:CALVAR | N:EMPTY | A | D:CALVAR | D:CALVAR | D:CALVAR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:EMPTY | N:NEAREST_AGREES | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:EMPTY | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_mse | Cp | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | N:EMPTY | A | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_sc | A | A | A | Cp | A | A | N:EMPTY | A | A | A | A |
| T_sc_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| T_wt | A | A | A | A | A | A | N:EMPTY | A | A | A | A |
| TP_approx | N:SVERR | N:SVERR | N:SVERR | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | DD:TP341 |
| TP_full | N:SVERR | N:SVERR | N:SVERR | N:SVTP | N:SVTP | N:SVTP | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | N:SVTP |
| TP_simple | N:SVERR | N:SVERR | N:SVERR | DD:TP341 | DD:TP341 | DD:TP341 | N:EMPTY | N:EMPTY | N:SVERR | N:SVERR | DD:TP341 |

Variant `all_na` (edge `all_na`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:ALLNA | N:ALLNA |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | N:ALLNA | N:ALLNA |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `constant` (edge `constant`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `labelled` (edge `labelled`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `logical` (edge `logical`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | X:non_numeric_variable | X:non_numeric_variable |
| NP_wt | X:non_numeric_variable | X:non_numeric_variable |
| R_JK1_mse | X:non_numeric_variable | X:non_numeric_variable |
| T_sc | X:non_numeric_variable | X:non_numeric_variable |
| TP_approx | X:non_numeric_variable | X:non_numeric_variable |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `na_rm_F` (edge `na_rm_F`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | N:ALLNA | N:ALLNA |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | N:ALLNA | N:ALLNA |
| T_sc | A | A |
| TP_approx | N:ALLNA | N:ALLNA |

Variant `na_rm_T` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | Cp | A |
| TP_approx | N:SVERR | DD:TP341 |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Variant `zero_wt` (edge `zero_wt`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:CALVAR | D:CALVAR |
| NP_wt | X:weights_nonpositive | X:weights_nonpositive |
| R_JK1_mse | X:weights_nonpositive | X:weights_nonpositive |
| T_sc | X:weights_nonpositive | X:weights_nonpositive |
| TP_approx | X:weights_nonpositive | X:weights_nonpositive |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | X:lonely_psu |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | X:lonely_psu |
| fail | LONELY_fail | whole | X:lonely_psu |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `get_effective_n` (effective_n)

Variant `default` (edge `none`).

| Design | whole | dom_col | dom_filter | grp1 | grp2 | grp_dom | dom_empty | dom_one | dom_lonely | dom_dropstrata | grp_single |
|---|---|---|---|---|---|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A | A | A | A | A | A | A |
| CAL_post | A | A | A | A | A | A | A | A | A | A | A |
| CAL_rake | A | A | A | A | A | A | A | A | A | A | A |
| NP_boot | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_ACS_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_other_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A | A | A | A | A | A | A |
| R_SDR_mse | A | A | A | A | A | A | A | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A | A | A | A | A | A | A |
| T_clus | A | A | A | A | A | A | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A | A | A | A | A | A | A |
| T_multi | A | A | A | A | A | A | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A | A | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC | A | A | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A | A | A | A | A | A | A |
| T_sc | A | A | A | A | A | A | A | A | A | A | A |
| T_sc_fpc | A | A | A | A | A | A | A | A | A | A | A |
| T_srs | A | A | A | A | A | A | A | A | A | A | A |
| T_srs_fpc | A | A | A | A | A | A | A | A | A | A | A |
| T_strat | A | A | A | A | A | A | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A | A | A | A | A | A | A |
| T_wt | A | A | A | A | A | A | A | A | A | A | A |
| TP_approx | A | A | A | N:SVERR | N:SVERR | N:SVERR | A | A | A | A | N:SVERR |
| TP_full | A | A | A | N:SVERR | N:SVERR | N:SVERR | A | A | A | A | N:SVERR |
| TP_simple | A | A | A | N:SVERR | N:SVERR | N:SVERR | A | A | A | A | N:SVERR |

Variant `deff` (edge `none`).

| Design | whole | dom_col | grp1 |
|---|---|---|---|
| CAL_lin | D:DEFFN | D:DEFFN | D:DEFFN |
| NP_boot | D:DEFFN | D:DEFFN | D:DEFFN |
| NP_wt | D:DEFFN | D:DEFFN | D:DEFFN |
| R_BRR_mse | D:DEFFN | D:DEFFN | D:DEFFN |
| R_JK1_nomse | D:DEFFN | D:DEFFN | D:DEFFN |
| T_sc | D:DEFFN | D:DEFFN | D:DEFFN |
| T_wt | D:DEFFN | D:DEFFN | D:DEFFN |
| TP_approx | DD:TP341 | DD:TP341 | N:SVERR |

Variant `deff_na` (edge `na_rm_T`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | D:DEFFN | D:DEFFN |
| NP_wt | D:DEFFN | D:DEFFN |
| R_JK1_mse | D:DEFFN | D:DEFFN |
| T_sc | D:DEFFN | D:DEFFN |
| TP_approx | DD:TP341 | N:SVERR |

Variant `na_group` (edge `na_group`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | A | N:SVERR |

Variant `small_n` (edge `small_n`).

| Design | whole | grp1 |
|---|---|---|
| CAL_lin | A | A |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES |
| R_JK1_mse | A | A |
| T_sc | A | A |
| TP_approx | X:error | X:error |

Lonely PSU (`options(survey.lonely.psu)` set on both sides).

| Option | Design | Subset | Status |
|---|---|---|---|
| adjust | LONELY_adjust | dom_col | A |
| adjust | T_sc | dom_lonely | A |
| adjust | LONELY_adjust | grp1 | A |
| adjust | LONELY_adjust | whole | A |
| average | LONELY_average | dom_col | A |
| average | T_sc | dom_lonely | A |
| average | LONELY_average | grp1 | A |
| average | LONELY_average | whole | A |
| certainty | LONELY_certainty | dom_col | A |
| certainty | T_sc | dom_lonely | A |
| certainty | LONELY_certainty | grp1 | A |
| certainty | LONELY_certainty | whole | A |
| fail | LONELY_fail | dom_col | A |
| fail | T_sc | dom_lonely | A |
| fail | LONELY_fail | grp1 | A |
| fail | LONELY_fail | whole | A |
| remove | LONELY_remove | dom_col | A |
| remove | T_sc | dom_lonely | A |
| remove | LONELY_remove | grp1 | A |
| remove | LONELY_remove | whole | A |

### `coef/vcov/confint` (methods)

Variant `freqs` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 | grp_dom |
|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A |
| CAL_post | A | A | A | A | A |
| CAL_rake | A | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:VCOVNA | N:VCOVNA | N:VCOVNA | N:VCOVNA | N:VCOVNA |
| R_ACS_mse | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A |
| R_other_mse | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A |
| R_SDR_mse | A | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A |
| T_clus | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A |
| T_multi | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A |
| T_sc | Cp | Cp | Cp | A | A |
| T_sc_fpc | A | A | A | A | A |
| T_srs | A | A | A | A | A |
| T_srs_fpc | A | A | A | A | A |
| T_strat | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A |
| T_wt | A | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `means` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 | grp_dom |
|---|---|---|---|---|---|
| CAL_lin | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI |
| CAL_post | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI |
| CAL_rake | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI | DD:CALCI |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:VCOVNA | N:VCOVNA | N:VCOVNA |
| R_ACS_mse | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A |
| R_other_mse | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A |
| R_SDR_mse | A | A | Cp | A | Cp |
| R_SDR_nomse | A | A | A | A | A |
| T_clus | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A |
| T_multi | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A |
| T_sc | Cp | A | Cp | A | Cp |
| T_sc_fpc | A | A | A | A | A |
| T_srs | A | A | A | A | A |
| T_srs_fpc | A | A | A | A | A |
| T_strat | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A |
| T_wt | A | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | A | A | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `ratios` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 | grp_dom |
|---|---|---|---|---|---|
| CAL_lin | A | A | N:SVERR | N:SVERR | N:SVERR |
| CAL_post | A | A | N:SVERR | N:SVERR | N:SVERR |
| CAL_rake | A | A | N:SVERR | N:SVERR | N:SVERR |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:VCOVNA | N:VCOVNA | N:VCOVNA |
| R_ACS_mse | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A |
| R_other_mse | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A |
| R_SDR_mse | A | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A |
| T_clus | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A |
| T_multi | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A |
| T_sc | A | A | A | A | A |
| T_sc_fpc | A | A | A | A | A |
| T_srs | A | A | A | A | A |
| T_srs_fpc | A | A | A | A | A |
| T_strat | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A |
| T_wt | A | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | A | A | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `totals` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 | grp_dom |
|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A |
| CAL_post | A | A | A | A | A |
| CAL_rake | A | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:NEAREST_AGREES | N:NEAREST_AGREES | N:VCOVNA | N:VCOVNA | N:VCOVNA |
| R_ACS_mse | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A |
| R_other_mse | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A |
| R_SDR_mse | A | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A |
| T_clus | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A |
| T_multi | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A |
| T_sc | Cp | Cp | Cp | A | A |
| T_sc_fpc | A | A | A | A | A |
| T_srs | A | A | A | A | A |
| T_srs_fpc | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_strat | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A |
| T_wt | A | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | A | A | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |

Variant `totals_factor` (edge `none`).

| Design | whole | dom_col | grp1 | grp2 | grp_dom |
|---|---|---|---|---|---|
| CAL_lin | A | A | A | A | A |
| CAL_post | A | A | A | A | A |
| CAL_rake | A | A | A | A | A |
| NP_boot | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT | N:NPBOOT |
| NP_JK1 | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_JKn | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES | N:NEAREST_AGREES |
| NP_wt | N:VCOVNA | N:VCOVNA | N:VCOVNA | N:VCOVNA | N:VCOVNA |
| R_ACS_mse | A | A | A | A | A |
| R_ACS_nomse | A | A | A | A | A |
| R_boot_mse | A | A | A | A | A |
| R_boot_nomse | A | A | A | A | A |
| R_BRR_mse | A | A | A | A | A |
| R_BRR_nomse | A | A | A | A | A |
| R_Fay_mse | A | A | A | A | A |
| R_Fay_nomse | A | A | A | A | A |
| R_JK1_mse | A | A | A | A | A |
| R_JK1_nomse | A | A | A | A | A |
| R_JK2_mse | A | A | A | A | A |
| R_JK2_nomse | A | A | A | A | A |
| R_JKn_mse | A | A | A | A | A |
| R_JKn_nomse | A | A | A | A | A |
| R_other_mse | A | A | A | A | A |
| R_other_nomse | A | A | A | A | A |
| R_SDR_mse | A | A | A | A | A |
| R_SDR_nomse | A | A | A | A | A |
| T_clus | A | A | A | A | A |
| T_clus_fpc | A | A | A | A | A |
| T_multi | A | A | A | A | A |
| T_multi_fpc1 | A | A | A | A | A |
| T_multi_fpc2 | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_probs | A | A | A | A | A |
| T_sc | Cp | Cp | Cp | A | A |
| T_sc_fpc | A | A | A | A | A |
| T_srs | A | A | A | A | A |
| T_srs_fpc | D:FPC | D:FPC | D:FPC | D:FPC | D:FPC |
| T_strat | A | A | A | A | A |
| T_strat_fpc | A | A | A | A | A |
| T_wt | A | A | A | A | A |
| TP_approx | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |
| TP_full | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA | DD:VCOVNA |
| TP_simple | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 | DD:TP341 |

<!-- tables:end -->
