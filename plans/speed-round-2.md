# Speed round 2 and code health: the plan

**Status on 2026-12-19:** round 2 is complete. All 20 steps are merged, in 23
PRs (#570 to #592, after the guard #569), and the final bench rerun is in
"Final results". Read "Hand-over" first.

## Hand-over

This section is for a session that continues the work on another computer.

What is done:

- Phase 0 (the guard, #569), Phase 1 (the two reports), Phase 2 (this plan)
  and Phase 3: one PR per step, and three fix PRs (#580, #581, #587). A
  fourth fix, for a macOS test, is inside #588.
- The step log below has one row per step, with the worker's own timings
  and complexity scores. The leader did not run those numbers again.

What is left of round 2: nothing. The final bench rerun ran on 2026-12-19;
"Final results" has the numbers and the method.

What is open for the user after round 2:

- D1 and D2 in "Decisions for the user", which gate the Phase C steps.
- V2 and the other items in "Notes for later steps".
- The defects that the round found and left out are issues #595 to #609.
  "Issues filed" at the end of this file has the list.
- The `assertion-count` check is not a required check in branch protection,
  so auto-merge does not wait for it. #580 merged with it red.

Where the files are:

| file | content |
|---|---|
| `plans/speed-round-2/leader-brief.md` | the user's brief for the round, as written: the phases and the rules for every worker |
| `plans/speed-round-2/speed-prototype-report.md` | the Phase 1 speed report: floors, prototypes, three passes. The prototype scripts are on branch `chore/speed-round-2-prototypes` under `bench/prototypes/` |
| `plans/speed-round-2/code-health-report.md` | the Phase 1 complexity and repeated-code report. Ids such as I5, A13 and CH-4 come from it |
| `plans/speed-round-2/notes/` | one hand-over note per worker (`s1-...` to `l3-...`) and the three review files behind the code-health report |

Facts that the repository does not show:

- macOS on arm64 rounds a `crossprod()` sum differently from a multiply and
  a `rowsum()`. Compare two variance routes with
  `expect_equal(tolerance = )`, never `expect_identical()`.
- The macOS job runs only on pushes to `develop` and `main`. Read the
  `develop` run after each merge. A job cancelled with "not acquired by
  Runner" or stopped at 45 minutes in a setup step is a runner fault:
  `gh run rerun <id> --failed`.
- A worktree can open on an old `main` commit. Reset it to a fresh
  `origin/develop` before you branch.

Sources:

- Speed: `bench/prototypes/round-2-report.md` on branch
  `chore/speed-round-2-prototypes` (`54eb2ca6`, three passes). All times are
  medians of 25 runs on a 1e5-row design with 300 strata, 3,000 PSUs and 80
  bootstrap replicates. "Package" is `develop` at `77e77ccf`, timed in the
  same run as the prototype. Package medians move up to 30% between runs on
  this laptop.
- Code health: `plans/code-health-round-2.md` on branch
  `chore/code-health-review` (`73cc7884`). Ids such as I5, A13 and CH-4 are
  from that report.
- The guard: PR #569, merged as `d8b6cf82`. Every listed error class must be
  raised and tested, and a PR that lowers the assertion count fails.

Neither report branch has a PR. The leader read the numbers; it did not run
them again. A copy of each report is in `plans/speed-round-2/`.

## Final results

Measured on 2026-12-19 by one worker session, with no other R job running.

- "Before" is `eaab325b`, the end of round 1. "After" is `develop` at
  `ef30c286`, which holds all 23 PRs of round 2.
- Each build was installed into its own scratch library with
  `R CMD INSTALL --no-docs`. `bench/01-real-data.R` and `bench/02-scaling.R`
  ran unchanged, 25 runs per case. Times are medians. Memory is `mem_alloc`
  from `bench::mark()`.
- All cases are in `bench/results/round2-final-real-data.csv` and
  `bench/results/round2-final-scaling.csv`. The `survey` columns there come
  from the "before" run.
- Noise: `survey` runs the same code in both runs. Its time moved by 1.7% at
  the median on real data and 2.2% on the scaling script, and by 19.5% at
  most.
- Agreement with `survey` on the "after" build: the largest estimate
  difference is 1.4e-14 and the largest SE difference is 3.6e-14, the same
  as on the "before" build.

### The 1e5-row design

300 strata, 3,000 PSUs, and 80 replicates for the replicate cases. The floor
is from "Expected result of the planned steps" below, where that table has
the same case.

| function | case | before ms | after ms | speed-up | before MB | after MB | floor ms |
|---|---|---:|---:|---:|---:|---:|---:|
| `get_means()` | Taylor | 36.7 | 28.1 | 1.31 | 43.9 | 37.7 | 4.5 |
| `get_means()` | Taylor, 4 groups | 97.7 | 46.4 | 2.11 | 105.9 | 63.5 | |
| `get_means()` | Taylor, 24 groups | 466.7 | 64.7 | 7.21 | 432.9 | 86.4 | 8 |
| `get_means()` | replicate | 84.9 | 87.3 | 0.97 | 78.2 | 75.4 | 12 |
| `get_means()` | replicate, 4 groups | 223.9 | 126.7 | 1.77 | 130.9 | 160.3 | |
| `get_totals()` | Taylor | 33.6 | 26.3 | 1.28 | 43.2 | 34.6 | 4.5 |
| `get_freqs()` | Taylor, 5 levels | 68.9 | 45.7 | 1.51 | 106.4 | 57.2 | 5.5 |
| `get_freqs()` | replicate, 5 levels | 202.7 | 107.9 | 1.88 | 244.1 | 96.0 | 12 |
| `get_quantiles()` | Taylor | 159.8 | 50.7 | 3.15 | 164.6 | 57.8 | 10 |
| `get_quantiles()` | replicate | 570.1 | 178.3 | 3.20 | 408.6 | 157.5 | 17 |
| `get_corr()` | Taylor, 3 variables | 103.8 | 67.7 | 1.53 | 144.3 | 108.4 | 11 |
| `survey_glm()` | Taylor, gaussian | 440.4 | 149.6 | 2.94 | 260.1 | 153.4 | 30 |
| `survey_glm()` | replicate, gaussian | 3,209.9 | 1,229.5 | 2.61 | 2,528.3 | 553.0 | 300 |

The scaling script has no case for `get_ratios()`, `get_diffs()` or
`get_anova()`. Their rows are in the next table, and the workers' timings on
the 1e5-row design are in the step log.

### Functions timed on `nhanes_2017` only (9,254 rows)

| function | case | before ms | after ms | speed-up | before MB | after MB |
|---|---|---:|---:|---:|---:|---:|
| `get_ratios()` | Taylor | 16.4 | 6.2 | 2.63 | 11.6 | 3.7 |
| `get_diffs()` | by gender | 32.3 | 27.3 | 1.18 | 20.9 | 13.1 |
| `get_diffs()` | by race (6) | 38.6 | 29.8 | 1.30 | 21.5 | 13.0 |
| `get_anova()` | LRT, 3 terms | 118.1 | 59.8 | 1.98 | 74.2 | 21.6 |
| `get_anova()` | Wald, 3 terms | 49.7 | 26.9 | 1.85 | 29.4 | 12.0 |
| `get_corr()` | 3 variables | 19.7 | 12.5 | 1.57 | 15.6 | 8.9 |
| `survey_glm()` | replicate, gaussian | 199.3 | 104.0 | 1.92 | 162.5 | 63.1 |

The floors of these functions are for the 1e5-row design: `get_ratios()`
Taylor 6 ms, `get_diffs()` Taylor with 6 groups 25 ms, `get_anova()` Taylor
LRT 70 ms.

### What did not get faster

- The constructors, the two-phase `get_means()` and the ungrouped replicate
  `get_means()` are within noise. No step targeted them.
- `get_corr()` Taylor at 10,000 rows reads 16.5 to 19.1 ms (0.86). `survey`
  moved by 16% on that case, so the rule calls it noise. At 1e5 and 1e6
  rows the same call is 1.53 and 1.60 times faster.
- Two cases are 5% slower, and both are under 13 ms: `as_survey()` on
  `gss_2024` (4.8 to 5.1 ms) and replicate `get_means()` at 10,000 rows
  (11.8 to 12.4 ms).
- Replicate `get_means()` with 4 groups uses 22 to 23% more memory: 13.3 to
  16.2 MB at 10,000 rows, 130.9 to 160.3 MB at 1e5, 325.4 to 399.0 MB at
  2.5e5. Its time is 1.70 to 1.88 times better. Memory does not vary
  between runs, so this is a real increase.
- No function is at its floor. The nearest is `get_quantiles()` Taylor, at
  5 times its floor. The Phase C steps cover part of the rest.

### Complexity

Cyclomatic complexity from `cyclocomp`. "Before" is the Phase 1 report
(`plans/speed-round-2/code-health-report.md`). "After" is one run on the
tree of `ef30c286`.

| function | before | after |
|---|---:|---:|
| `.build_diffs_output()` | 122 | 7 |
| `get_corr()` | 113 | 19 |
| `get_covariance()` | 87 | 13 |
| `survey_glm()` | 65 | 5 |
| `.get_anova_single()` | 64 | 3 |
| `get_variance()` | 63 | 6 |
| `get_freqs()` | 62 | 6 |
| `get_totals()` | 61 | 10 |
| `as_survey()` | 59 | 24 |
| `confint()` for a result | 54 | 36 |
| `get_quantiles()` | 53 | 4 |
| `get_t_test()` | 52 | 17 |
| `.corr_latent_pair()` | 51 | 16 |
| `get_ratios()` | 43 | 5 |
| `classify_question_type()` | 40 | 22 |
| `as_survey_nonprob()` | 39 | 3 |
| `get_means()` | 35 | 9 |
| `set_var_extra()` | 35 | 6 |
| `get_effective_n()` | 33 | 13 |
| `update_design()` | 31 | 10 |
| `get_pairwise()` | 31 | 12 |
| `as_survey_replicate()` | 31 | 26 |
| `.glm_replicate_vcov()` | 31 | 9 |
| `set_var_label()` | 29 | 5 |
| `set_val_labels()` | 27 | 7 |
| `set_missing_codes()` | 25 | 4 |
| `.warn_on_meta_divergence()` | 24 | 13 |
| `as_survey_collection()` | 22 | 3 |

The highest score in the package was 122 and is now 67. That function is
`get_diffs()`; the plan did not split it. Eight functions score over 30:
`get_diffs()` 67, `.extract_haven_metadata()` 45,
`.as_transformation_record()` 43, `.parse_setter_input()` 42,
`.svy_onestage()` 39, `infer_question_prefaces()` 39, `confint()` for a
result 36 and `.apply_group_labels()` 33.

## What the exploration found

- The analysis functions loop over cells, and each cell reads all n rows.
  One pass over the rows with a key (cell, PSU), then one `.svy_onestage()`
  call on the PSU x cell matrix, gives the same numbers. In plain R this is
  3 to 17 times faster on grouped calls. It is the body of the shared
  cell-loop helper.
- In plain R with nothing stored on the design, the prototypes are 1.7 to
  17 times faster than the package. Three ungrouped cases are slower, at
  0.9x: Taylor means, Taylor totals and replicate means.
- No function is within 2x of its floor. With every idea (C code and stored
  data included), the cell functions are 2.3 to 6 times above it,
  `get_corr()` 4.6 to 5.6, `survey_glm()` 5.0 to 5.8, `get_diffs()` 5.8 to
  7.6 and `get_anova()` 6.1 to 6.8.
- Every prototype matches the package: 0 to 2e-14 relative for the cell
  functions, up to 5.6e-12 for the GLM functions, 2.2e-11 for the LRT.
- Three ideas have a cost outside the code. They are the decisions below.

The stop rule of the exploration: each function meets the second condition,
3 ideas on each of its top 3 hotspots. The count takes today's code as one
idea, and a step at its floor needs no further idea. The leader accepted
that count. One part outside the top 3 had no idea: the model frame inside
`stats::glm()` (17 ms of a 175 to 202 ms call).

## Decisions for the user

| # | decision | gain (measured) | cost | leader's view |
|---|---|---|---|---|
| D1 | C code in surveycore (`src/`, 317 lines in the prototype) | a further 1.5 to 3 times on replicate and grouped Taylor calls; grouped Taylor means 93 to 54 ms | every source install needs a compiler, for surveycore and each package above it; CRAN checks the C code | not now. Decide after the plain-R steps merge, with the real numbers |
| D2 | The replicate pattern (base weight times one multiplier per PSU). Stored on the design, or found again in each call | found in each call, plain R: replicate `survey_glm()` 1,216 to 632 ms, `get_diffs()` 890 to 647, `get_anova()` 1,212 to 889, `get_corr()` 463 to 306 (866 to 406 with 4 groups). Stored, with C sums: `survey_glm()` to 248 ms, `get_corr()` to 69 ms | in each call: a 206 ms check on every replicate call that uses it; the cell functions get slower (means 108 to 245 ms), so they must not use it; the cost on a design without the pattern was not measured. Stored: +69 to 167 ms per `as_survey_replicate()`, 17.6 MB, a new class property, and every write to `@data` must rebuild it, in surveytidy too | not stored. The route found in each call, for the GLM functions and `get_corr()` only, is step C1. Decide it after the planned steps merge |
| D3 | Strata and PSU codes stored on the design | about 11 ms per Taylor call | +9.3 ms and 12 MB per `as_survey()`; the same rebuild rule as the stored pattern | no. The gain is small and a stale code gives a wrong variance |
| D4 | The findings that change output (list at the end) | none for speed | each needs an issue and its own PR | file the issues; keep them out of this round |

The steps below need none of D1 to D3. Phase C at the end holds the steps
that need D1 or D2.

## Rules for every step

The rules of the leader brief apply. The ones that shape the plan:

- No two steps that run at the same time touch the same file.
- A speed step keeps the per-cell path for the cases the prototypes do not
  cover: calibration, multistage designs with a population size, two-phase
  and nonprob designs, non-finite influence values, `na.rm = FALSE`, and
  single-level `get_freqs()` groups. Each such case has a test that shows it
  still takes the per-cell path and gives the same result.
- A speed step makes no measured case slower. The plain-R engine is 0.9x on
  three ungrouped cases. S3 finds the cause first. If the engine stays
  slower with one cell, the call with one cell keeps today's route.
- S3, S4, S5, V, G1 and G2 get the one review pass of
  `.claude/rules/github-strategy.md`. Each one changes how an estimate or a
  variance is summed.
- Code-health steps leave every `_snaps/` file identical and the warning
  count at the baseline (0).
- No step adds the `removes-assertions` label.

## Speed steps

### Chain S: the cell functions

These steps run one after the other. Each one edits `R/analysis-helpers.R`.
The S3 to S5 times are from one plain-R run with nothing stored
(`round2-plain-best.csv`).

| step | change | files | expected gain |
|---|---|---|---|
| S1 | One shared cell-loop helper replaces the five copies of the loop (I5). It also takes the four blocks beside the loop, for these five functions: the single-level warning (I1, not the `get_freqs()` wording), the group-cell build (I2), the small-cell warning (I4) and the `groups_df` assembly (I3). No change in output | `R/analysis-helpers.R`; `R/analysis-{means,totals,freqs,ratios,quantiles}.R` and their `-helpers.R` files | no speed gain. Complexity of `get_freqs` (62), `get_totals` (61), `get_quantiles` (53), `get_ratios` (43), `get_means` (35) goes down |
| S2 | Shared helpers without copies: `.build_group_cells()` from vectors, with no data-frame row subset (28.9 to 3.5 ms with 4 cells); `.degf()` without the copy of every column | `R/analysis-helpers.R` | first-pass runs: `get_corr()` Taylor 180 to 122 ms; 4 groups 149 to 129 ms; `survey_glm()` Taylor 395 to 344 ms; `get_anova()` Taylor 1,761 to 1,606 ms |
| S3 | The engine for `get_means()`, `get_totals()`, `get_ratios()`, Taylor and replicate, inside the helper | `R/analysis-helpers.R`; `R/analysis-{means,totals,ratios}-helpers.R` | 24 groups: means 310 to 96 ms (Taylor), 1,031 to 144 (replicate); totals 297 to 100, 804 to 133; ratios 1,541 to 93, 2,664 to 209. Ungrouped: ratios 115 to 44; means 40 to 47 and totals 40 to 45 (slower, see the rules). Memory, 24 groups: Taylor means 433 to 61 MB, replicate means 396 to 156 MB |
| S4 | The engine for `get_freqs()`: one keyed sum by (cell, level, PSU) | `R/analysis-helpers.R`; `R/analysis-freqs-helpers.R` | Taylor 89 to 53 ms; 4 groups 252 to 85. Replicate 221 to 86; 4 groups 417 to 94 |
| S5 | The engine for `get_quantiles()`: one sort for all cells, one keyed sum for the Woodruff totals, the replicate rank without the row copy | `R/analysis-helpers.R`; `R/analysis-quantiles-helpers.R` | Taylor 227 to 66 ms; 4 groups 624 to 98. Replicate 424 to 253; 4 groups 1,028 to 283 |

The brief says the speed steps change only the helper. S3 to S5 also list
one `-helpers.R` file each, because the influence values of a mean, a
frequency and a quantile differ, and that code lives there today. If S1 can
move those pieces into the helper file, S3 to S5 touch that file alone.

### Steps beside chain S

V and G1 touch no file of chain S and no file of each other. G2 edits
`R/glm.R` too, so it waits for G1.

| step | change | files | expected gain |
|---|---|---|---|
| V | The pair variance on PSU totals in `.vcov_pair_taylor()`; one product for all replicates in `.vcov_pair_replicate()` | `R/variance-taylor.R`, `R/variance-replicate.R` | with S2: `get_corr()` Taylor 198 to 78 ms; 4 groups 504 to 156-178; replicate 1,042 to 463; replicate, 4 groups 4,286 to 866 |
| G1 | `survey_glm()`: fit on the formula columns only (58 to 0.3 ms); `cov.unscaled` from the fit's own QR (20 to 0.03 ms); one QR for the gaussian identity fit; the score matrix on PSU totals; the gaussian replicate fits from one product; the predictor-level check on the frame `glm()` builds (21.5 to 0.5 ms); `term_assign` from one row (2.6 to 0.8 ms) | `R/glm.R` | Taylor 390 to 175-202 ms. Replicate 3,758 to 1,216 ms. `get_diffs()` is 84% to 88% `survey_glm()`: Taylor 406 to 200 ms, replicate 2,427 to 890 |
| G2 | `get_anova()`: each LRT deviance from one weighted QR (153 to 40 ms per term test), refit once per call; each reduced model from the full model matrix and frame (one refit 175 to 122 ms); the last reduced model straight from that fit (131 to 62 ms); `cov.unscaled` from the QR | `R/glm-anova.R`, `R/glm.R` | with G1 and S2: Taylor LRT 1,606 to 473 ms; replicate LRT 4,274 to 1,212 ms |

Limits on G1 and G2, from the prototype:

- G1, the predictor-level check: in the prototype `glm.fit()` runs before
  the check, so a `glm.fit()` warning can come before the
  `surveycore_error_predictor_one_level` abort. The step keeps the idea only
  if the abort comes with no new warning before it.
- G2 moves the LRT statistic by up to 2.2e-11 relative. A chi-square is a
  difference of two deviances.
- G2, the reduced model from the full matrix: it runs only with the default
  `na.action`, on a Taylor or replicate design, with main effects only, and
  when the dropped term has no `NA` rows of its own. Other calls refit as
  today, and a term with `NA` rows of its own still aborts with
  `surveycore_error_n_mismatch`.
- One idea was negative and is left out: all LRT deviances from one QR
  (508 to 787 ms).

`get_corr()` gets no step of its own in plain R. Its gain comes from S2 and
V. The engine for all pairs and cells is slower than the per-pair route in
plain R, except in one grouped case.

## Code-health steps

Seven steps touch no speed file. They can run at any time:

| step | files |
|---|---|
| CH-1 Metadata setters and extractors | `R/core-metadata.R` |
| CH-2 Print sections | `R/methods-print.R` |
| CH-3 Conversion routes | `R/methods-conversion.R` |
| CH-4 Constructors and classes | `R/core-constructors.R`, `R/core-classes.R`, `R/update-design.R` |
| CH-6 Collections and calibration | `R/survey-collection.R`, `R/calibration.R` |
| CH-8 t-test and diffs | `R/analysis-t-test.R`, `R/analysis-diffs-helpers.R` |
| CH-9 Latent correlation and confint | `R/analysis-corr-latent.R`, `R/analysis-methods-coef-vcov.R` |

Two steps share files with a speed step and wait for it:

| step | files | waits for |
|---|---|---|
| CH-5 GLM and anova | `R/glm.R`, `R/glm-anova.R`, `R/glm-anova-dispatch.R`, `R/glm-clean.R`, `R/glm-methods.R` | G1 and G2 |
| CH-7 Variance engines and utils | `R/variance-taylor.R`, `R/variance-replicate.R`, `R/variance-twophase.R`, `R/utils.R` | V |

CH-7 removes six unused variance helpers that 42 test calls use (B15). If
that lowers the assertion count, the guard fails the PR. Then the leader
stops the step and tells the user. CH-7 can also ship without B15.

The last pass runs after chain S, V, G1, G2, CH-5, CH-7 and CH-8 merge:

| step | change | files | order |
|---|---|---|---|
| L1 | The rest of the shared skeleton in the five speed functions (I6, I8 to I12), with the helpers in `R/analysis-helpers.R` | the speed files | first |
| L2 | The loop-adjacent functions use the S1 and L1 helpers; A6, A7, A11, A12, A22; `get_corr()` split into its wide and long builders | `R/analysis-variance*.R`, `R/analysis-covariance*.R`, `R/analysis-corr.R`, `R/analysis-corr-helpers.R`, `R/analysis-effective-n.R` | after L1 |
| L3 | Helpers that span files: B4, B11 (2-copy part), B17, the third copy of B8 | `R/utils.R`, `R/glm.R`, `R/glm-clean.R`, `R/glm-methods.R`, `R/glm-anova-dispatch.R`, `R/variance-twophase.R`, `R/analysis-diffs-helpers.R` | after L1, beside L2 |

Findings that change a message (I1 for `get_freqs()`, I7, I13, I14, A17,
A20) stay out, with D4.

## Order of work

At most 5 workers run at once.

1. Start S1, V, G1, CH-1 and CH-2.
2. As a worker's PR merges, start the next step that is free: S2 after S1,
   then S3, S4, S5 in turn; G2 after G1; CH-3, CH-4, CH-6, CH-8, CH-9 in
   any free place; CH-5 after G2; CH-7 after V.
3. L1, then L2 and L3 together.
4. Rerun `bench/01-real-data.R` and `bench/02-scaling.R` against `eaab325b`,
   25 runs each, and add the results here.

## Phase C: steps that need a decision

Not planned until the user decides D1 and D2.

| step | needs | change | gain (measured) |
|---|---|---|---|
| C1 | D2 | The replicate pattern found in each call, plain R, for `survey_glm()`, `get_diffs()`, `get_anova()` and `get_corr()`. Nothing stored | `survey_glm()` 1,216 to 632 ms; `get_diffs()` 890 to 647; `get_anova()` 1,212 to 889; `get_corr()` 463 to 306, 4 groups 866 to 406. The check costs 206 ms per call. Results move by 1e-15 to 1e-12 relative |
| C2 | D1 | C kernels for the keyed sums, the replicate totals, the SRS variance and the finite check | grouped Taylor means 93 to 54 ms; replicate means, 24 groups, 141 to 61 ms; the finite check 26.4 to 11.3 ms |
| C3 | D1 | The `get_corr()` engine for all pairs and cells | 4 groups, Taylor 129 to 90 ms; slower ungrouped |

## Expected result of the planned steps

Plain R, nothing stored on the design, from one run
(`round2-plain-best.csv`). "Floor" is the time of the passes that cannot be
skipped.

| case | package ms | after the plan ms | floor ms |
|---|---:|---:|---:|
| `get_means()` Taylor | 40 | 47 | 4.5 |
| `get_means()` Taylor, 24 groups | 310 | 96 | 8 |
| `get_means()` replicate | 102 | 108 | 12 |
| `get_means()` replicate, 24 groups | 1,031 | 144 | 13 |
| `get_totals()` Taylor | 40 | 45 | 4.5 |
| `get_totals()` Taylor, 24 groups | 297 | 100 | 8 |
| `get_totals()` replicate, 24 groups | 804 | 133 | 13 |
| `get_ratios()` Taylor | 115 | 44 | 6 |
| `get_ratios()` Taylor, 24 groups | 1,541 | 93 | 8.5 |
| `get_ratios()` replicate, 24 groups | 2,664 | 209 | 14 |
| `get_freqs()` Taylor | 89 | 53 | 5.5 |
| `get_freqs()` Taylor, 4 groups x 5 levels | 252 | 85 | 6 |
| `get_freqs()` replicate | 221 | 86 | 12 |
| `get_freqs()` replicate, 4 groups | 417 | 94 | 13 |
| `get_quantiles()` Taylor | 227 | 66 | 10 |
| `get_quantiles()` Taylor, 4 groups | 624 | 98 | 11 |
| `get_quantiles()` replicate | 424 | 253 | 17 |
| `get_quantiles()` replicate, 4 groups | 1,028 | 283 | 18 |
| `get_corr()` Taylor | 198 | 78 | 11 |
| `get_corr()` Taylor, 4 groups | 504 | 178 | 15 |
| `get_corr()` replicate | 1,042 | 463 | 50 |
| `get_corr()` replicate, 4 groups | 4,286 | 866 | 55 |
| `survey_glm()` Taylor | 390 | 202 | 30 |
| `survey_glm()` replicate | 3,758 | 1,216 | 300 |
| `get_diffs()` Taylor, 6 groups | 406 | 200 | 25 |
| `get_diffs()` replicate, 6 groups | 2,427 | 890 | 200 |
| `get_anova()` Taylor, LRT | 1,606 | 473 | 70 |
| `get_anova()` replicate, LRT | 4,274 | 1,212 | 400 |

The replicate floors of `get_corr()`, `survey_glm()`, `get_diffs()` and
`get_anova()` are the floors for general replicate weights. With the
replicate pattern they are 15, 50, 45 and 100 ms.

## Step log

Each row is the worker's report. The leader checked the PR state and the
`develop` run, not the numbers. Times are medians of 25 runs on the 1e5-row
design, before and after on the worker's machine.

| step | PR | merged | result |
|---|---|---|---|
| S1 | #571 | 2026-12-18 | `.run_cells()` in `R/analysis-helpers.R`. Each statistic has one `*_cells()` function in its `-helpers.R` file. 422 old-against-new cases identical. Time unchanged (means, 24 groups, Taylor 296 to 293 ms). Complexity: `get_means` 35 to 12, `get_totals` 61 to 18, `get_freqs` 62 to 11, `get_ratios` 43 to 7, `get_quantiles` 53 to 27 |
| G1 | #574 | 2026-12-18 | `survey_glm()` Taylor 425 to 258 ms, 504 to 285 MB; replicate 3,565 to 1,485 ms, 2,528 to 677 MB. `get_diffs()` Taylor 412 to 273 ms; replicate 2,415 to 1,063 ms. The score matrix on PSU totals did not ship (no gain). Gaussian replicate SEs move by at most 9e-12 relative. The stored `glm` object now holds only the formula columns in `$data`. Complexity: `survey_glm` 65 to 63, `.glm_replicate_vcov` 29 to 31 |
| CH-1 | #570 | 2026-12-18 | `R/core-metadata.R` 4,123 to 3,839 lines; 102 old-against-new calls identical. Complexity: `classify_question_type` 40 to 22, `set_var_extra` 35 to 6, `set_var_label` 29 to 5, `set_val_labels` 27 to 7, `set_missing_codes` 25 to 4, `set_sata` and `set_reverse_coded` 25 to 1 |
| CH-2 | #572 | 2026-12-18 | 18 shared helpers in `R/methods-print.R`; 9 snapshot blocks added on the old code first; no old snapshot changed. Complexity: `print(survey_twophase)` 22 to 8, `print(survey_taylor)` 19 to 12, `summary(survey_twophase)` 15 to 2 |
| V | #573 | 2026-12-18 | `get_corr()` Taylor 181 to 143 ms; 4 groups 533 to 279; replicate 1,542 to 966; replicate, 4 groups 5,869 to 577. The review pass found one defect (a population size that varies within a stratum); that input now takes the old route. The replicate matrix is still built once per pair, about 50 ms each. Complexity: `.vcov_pair_taylor` 6 to 10, `.vcov_pair_replicate` 16 to 13 |
| S2 | #578 | 2026-12-18 | `.build_group_cells()` and `.degf()` without row copies; 24,062 old-against-new cases identical. `get_corr()` Taylor 169 to 103 ms, 267 to 135 MB; 4 groups 473 to 399 ms. `survey_glm()` Taylor 219 to 175 ms, 285 to 153 MB. `get_anova()` Taylor LRT 1,350 to 1,183 ms. `get_means()` Taylor, 24 groups, 256 to 242 ms. Complexity unchanged (2, 10) |
| G2 | #579, #580 | 2026-12-18 | `get_anova()` Taylor LRT 1,266 to 740 ms, 1,224 to 328 MB; replicate LRT 2,431 to 1,537 ms, 1,877 to 647 MB; Taylor Wald 359 to 230 ms; replicate Wald 1,389 to 1,086 ms. The LRT statistic moves by up to 2.2e-11 relative; Wald is bit-identical. Complexity: `survey_glm` 63 to 47, `.get_anova_single` 64 to 64, `.reg_term_test` 21 to 19. #580 fixed an R-devel failure of #579 and failed the assertion-count check (2029 to 2027); see the problems below |
| CH-3 | #576 | 2026-12-18 | `.require_pkgs()` replaces six missing-package aborts; the replicate types come from the formals of `as_survey_replicate()`; 26 conversion outputs equal. Complexity: `as_tbl_svy` 3 to 1, `from_tbl_svy` 4 to 2 |
| CH-4 | #577 | 2026-12-18 | Constructor and validator checks shared; `update_design()` split by class; 59 old-against-new condition records identical. Complexity: `as_survey` 59 to 24, `as_survey_nonprob` 39 to 3, `update_design` 31 to 10, `as_survey_replicate` 31 to 26, `as_survey_collection` 22 to 3 |
| CH-6 | #575 | 2026-12-18 | `.check_collection_arg()` for the four collection mutators; one `vctrs_error` handler. Complexity: `.warn_on_meta_divergence` 24 to 13, `add_survey` 12 to 7 |
| CH-8 | #582 | 2026-12-18 | `.build_diffs_output()` split into 21 helpers; 79 old-against-new calls equal. A wrong `# nocov` mark removed, with 4 tests for the branch. Complexity: `.build_diffs_output` 122 to 7, `get_t_test` 52 to 17, `get_pairwise` 31 to 12 |
| CH-9 | #583 | 2026-12-18 | Latent fit and warnings shared; 1,133 old-against-new cases match. Complexity: `confint.survey_result` 54 to 36, `.corr_latent_pair` 51 to 16, `.corr_replicate_variance_latent` 27 to 12 |
| macOS fix | #581 | 2026-12-18 | Five route comparisons in `test-variance-taylor.R` use `expect_equal(tolerance = 1e-10)`. macOS passes on `develop` at `da4f6933` and `87e2a7be` |
| CH-5 | #584 | 2026-12-18 | Anova guards shared; five long GLM functions split; 724 old-against-new calls with 0 differences; timing unchanged (`survey_glm()` Taylor 152 to 154 ms). Complexity: `.get_anova_single` 64 to 3, `survey_glm` 47 to 6, `clean` 41 to 11, `.glm_replicate_vcov` 31 to 10, `.reg_term_test` 19 to 8 |
| S3 | #585 | 2026-12-18 | The cell engine for means, totals and ratios. 24 groups: means Taylor 277 to 61 ms, 429 to 86 MB; means replicate 1,123 to 130 ms; totals Taylor 231 to 67, replicate 851 to 122; ratios Taylor 1,453 to 70 ms, 1,978 to 97 MB; ratios replicate 2,625 to 157. Ungrouped: ratios Taylor 93 to 39; means and totals unchanged (34 to 34, 35 to 32). Bit-identical on 14 of 15 bench cases; grouped Taylor ratios move by at most 1.8e-16. The review pass found two defects from `rowsum()` rounding (a lost zero-denominator abort, a false deff); both fixed with `colSums()` per cell. Complexity: `.ratio_cells` 17 to 2; the old bodies stay as `*_by_cell()` |
| CH-7 | #586 | 2026-12-18 | Pair helpers moved to `R/utils.R`; two-phase defaults shared; six unused variance helpers removed with their 19 test calls moved to `get_means()`, `get_totals()` and `.build_cluster_matrices()`; assertion count held at 2,039; 2,698 old-against-new cases identical |
| S4 | #588 | 2026-12-18 | The engine for `get_freqs()`. Taylor 70 to 49 ms, 108 to 59 MB; 4 groups 211 to 82 ms; replicate 358 to 108 ms; replicate, 4 groups 359 to 121 ms, 355 to 127 MB. Engine results `identical()` to the per-cell path. The review pass found two defects (a factor with an explicit `NA` level; condition order after an all-NA variable); both inputs now take the per-cell path. Complexity: `.freq_cells` 23 to 1; the old body stays as `.freq_cells_by_cell` (20) |
| L1 | #590 | 2026-12-18 | Shared helpers for the one-variable abort, the two-phase weight and SE, the replicate variance, the nonprob `NA` gate and the all-`NA` level check; 9,207 old-against-new calls identical; no case slower. Complexity: `get_quantiles` 27 to 4, `get_totals` 18 to 10, `get_means` 12 to 9, `get_freqs` 11 to 6, `get_ratios` 7 to 5 |
| L2 | #592 | 2026-12-19 | `get_corr()`, `get_covariance()`, `get_variance()` and `get_effective_n()` use the shared cell loop and helpers. Five new helpers at the end of `R/analysis-helpers.R`, each with two callers: `.score_cell_early()`, `.drop_non_numeric()`, `.var_display_names()`, `.pair_plan()`, `.taylor_se_buffer()`. 1,077 old-against-new calls and 1,156 conditions identical. Assertion count 2086 to 2088. Complexity: `get_corr` 113 to 19, `get_covariance` 87 to 13, `get_variance` 63 to 6, `get_effective_n` 33 to 13 |
| L3 | #591 | 2026-12-19 | `.twophase_var_score_matrix()` moved to `R/utils.R` and `.vcov_pair_twophase()` calls it (B4). New `.check_not_collection()` for `survey_glm()` and `get_anova()` (B11). New `.glm_resid_df()` replaces five copies of the clamped df (B17). `.build_diffs_output()` takes `(result, ctx, opts)`. Left out: the third copy of B8 in `.anova_dispatch_list()`, because the move changes output for a hand-built fit with no `family` element. Old against new: 962, 2,698 and 79 cases, 0 differ. Assertion count 2086 to 2087. No case slower in both of two rounds. Complexity: `survey_glm` 6 to 5, `.glm_replicate_vcov` 10 to 9, `get_anova` 20 to 19 |
| S5 | #589 | 2026-12-18 | The engine for `get_quantiles()`. Taylor 148 to 62 ms, 157 to 59 MB; 4 groups 382 to 89 ms, 424 to 102 MB; replicate 540 to 374 ms; replicate, 4 groups 914 to 371 ms, 689 to 437 MB. Results `identical()` between the two builds on all six bench cases. The review pass found no defect. Two full copies of the replicate matrix (64 MB each) remain outside the step's files. Complexity: `get_quantiles` 27 to 27, `.quantile_cells` 6 to 2, `.gram_rank` 13 to 7 |

`develop` passed on all four platforms at `177fdfc0` (through S4) and at
`62d67e04` (through S5 and L1), macOS included. It passed on all four at
`5dd14565` (through L2) on 2026-12-19. It passed on all four at
`afc8745f` (through L3) and at `ef30c286`.

L2 found one defect that `develop` had before: wide `get_corr()` with groups
and no cell left stops with a base "subscript out of bounds" error. L2 did
not change it.

Problems found on 2026-12-18:

- macOS fails on `develop` at `105ea44f` in one S3 test block ("a replicate
  group of one repeated value gets the per-cell deff"): the deff of a
  constant group is rounding noise, and the engine and the per-cell path
  give different noise on arm64. The S4 worker's finding: the per-cell
  replicate path sums inside a BLAS product and the engine multiplies and
  then sums with `rowsum()`; a BLAS that fuses multiply and add rounds the
  two differently. The estimate matches. The fix is in #588: the test
  compares that one deff only where the two products give the same bits.
  One edge is noted and not tested: a replicate ratio whose x total cancels
  to exactly 0 on one path only. The macOS job did not run at all for #584 to #586 (no runner
  free); the rerun at `105ea44f` covers them and shows only this failure.

- S3 lost one abort. On a design that holds a zero main weight (only a
  file saved before the weight check can hold one), `get_totals()` on a
  factor and `get_ratios()` on a Taylor design stopped with
  `surveycore_error_weights_nonpositive` before #585 and return a result
  after it. PR #587 restores the abort: a design whose main weight fails
  the class validator takes the per-cell path. 80 bad-weight calls match
  `develop` before #585; the check costs 0.37 ms on 1e5 rows.

Notes for later issues, from #587: with an `Inf` weight, grouped means,
numeric totals and ratios stop with an untyped `simpleError`. `develop`
had this before #585. It goes with D4.

- macOS fails on `develop` from `66e66702` (#573) on. One test added by V
  compares two variance routes with `expect_identical()`; on macOS one
  entry differs in the last bit (4e-16 relative). A fix PR that changes the
  test to `expect_equal()` with a tolerance is in work.
- #580 lowered the assertion count from 2029 to 2027 and merged, because
  `assertion-count` is not a required check. It replaced two
  `expect_warning()` calls in `test-glm-anova.R` that fail on R-devel, where
  `glm.fit()` no longer warns "NaNs produced" for a negative weight. No one
  added the `removes-assertions` label. Both assertions were new in #579:
  the count was 2023 before G2 and is 2027 after #580. The user accepted
  the drop on 2026-12-18.

Notes for later steps:

- G2's review found three defects that `develop` had before G2: a
  sequential LRT on a model with no intercept stops with an untyped error;
  the LRT p-value fails when the statistic is 0; the BRR Wald oracle block
  always skips, because it looks for columns named `prwgtp` and the columns
  are `pwgtp1` to `pwgtp80`. They go with D4.
- CH-9: `confint()` with `parm = 0` or a negative `parm` stops with the
  untyped base error "missing value where TRUE/FALSE needed". It goes with
  D4.
- CH-5: `survey_glm(d, strata ~ y2)` and `survey_glm(d, psu ~ y2)` stop
  with the untyped base error "non-numeric argument to binary operator".
  `develop` had this before. It goes with D4.
- CH-8: `.build_diffs_output()` still takes 15 arguments, because its
  caller is in `R/analysis-diffs.R`. The last pass can pass the list in.
- CH-6: the grouped-collection `add_survey()` error names the internal
  `.propagate_or_match()`, not `add_survey()`. Kept as it was; it goes with
  D4.

- V: `.pair_moments()` has callers in two files and belongs in
  `R/utils.R`. CH-7 moves it.
- V2, left out of this round by the user (2026-12-18), kept as a possible
  follow-up: build the replicate matrix once per `get_corr()` call, not once
  per pair. It needs `R/analysis-corr.R` and `R/variance-replicate.R`. After
  V, replicate `get_corr()` without groups is at 966 ms; the prototype
  reached 463 ms, and the copy costs about 50 ms per pair.
- G1: with no positive weight in the domain, `survey_glm()` stops with the
  untyped error "object 'fit' not found". `develop` had this before G1. It
  goes with D4.
- S1: `min_cell_n` has no input check. With `NA` or `NULL` the base error
  can now come at another point.

## Findings that change output (D4)

None of these is a step here. Each needs an issue:

- `get_anova()`: after the `negative_deviance_diff` warning, the p-value
  code fails at a difference of 0 and the call stops with an error. Found by
  the guard worker; not confirmed by the leader.
- The single-level group warning says "has only one observed level ." for a
  group with 0 observed levels, in 8 of its 9 copies (A1).
- `.rename_metadata_keys()` updates 7 of the 11 per-column metadata slots,
  and `.delete_metadata_col()` updates 6 (C7). Check against surveytidy.
- A `character(0)` preface, note or universe attribute raises a base error
  in `as_survey()` (C6).
- A repeated variable name in a setter keeps the first value in six setters
  and the last value in `set_var_extra()` (C3).
- The GLM replicate covariance drops `NA` replicates by row;
  `.svy_rep_vcov()` drops them by cell (B5).
- PR #569 removed three rows of `plans/error-messages.md` for classes that
  surveytidy raises: `surveycore_warning_empty_domain`, `_weight_modified`
  and `_physical_subset`.

## Issues filed

Filed on 2026-12-19. The leader ran each one on `develop` at `f0600064`
before it filed it, except #606, which comes from reading the code.

| issue | defect | source |
|---|---|---|
| #595 | `get_anova()` LRT stops with a base error after the negative-deviance warning | #569, G2 |
| #596 | Sequential LRT on a model with no intercept stops with an S7 validation error | G2 |
| #597 | The BRR Wald/F oracle test of `get_anova()` always skips | G2 |
| #598 | `confint()` stops with a base error for `parm = 0` or a negative `parm` | CH-9 |
| #599 | `survey_glm()` with a character or factor design variable as the response stops with a base error | CH-5 |
| #600 | `survey_glm()` stops with "object 'fit' not found" when no domain row is left for the fit | G1 |
| #601 | `min_cell_n` has no input check in `get_corr()` and `get_covariance()` | S1 |
| #602 | The single-level group warning is wrong for a group with no observed level | A1 |
| #603 | The metadata rename and delete helpers skip some per-column slots | C7 |
| #604 | `as_survey()` stops with a base error for a zero-length preface, note or universe attribute | C6 |
| #605 | A repeated variable name keeps the first value in six setters and the last in `set_var_extra()` | C3 |
| #606 | The GLM replicate covariance and `.svy_rep_vcov()` treat `NA` replicates differently | B5 |
| #607 | `plans/error-messages.md` no longer lists three `surveycore_` classes that surveytidy raises | #569 |
| #608 | `get_freqs()` shows the levels of a Date variable as numbers | S4 |
| #609 | `get_corr(format = "wide")` stops with a base error when a grouped call has no cell left | L2 |

Not filed:

- CH-6, the `add_survey()` error that names `.propagate_or_match()`: not
  reproduced. A member whose groups differ from the collection gives
  `surveycore_error_collection_group_conflict` with the call
  `add_survey()`.
- #587, an `Inf` main weight: `as_survey()` refuses it with
  `surveycore_error_weights_nonfinite`, so only a design object changed by
  hand can hold one.
- The message-text differences (A20, B19, B20, C17, I7) and the third copy
  of B8: repeated code, not defects.
