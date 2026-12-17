# Code health review, round 2

**Status:** report only. No package file changed. Branch
`chore/code-health-review`, cut from `origin/develop` at `77e77ccf`
(2026-12-17).

This report gives the leader of round 2 four things:

1. The complexity scores of `R/`, to compare after the work.
2. The DRY findings (logic copied in two or more places).
3. For each finding, whether it touches a speed file.
4. Candidate code-health steps outside the speed files. Each step is one PR,
   and no two steps touch the same file.

## How it was measured

- Tool: the `complexity-review` skill, `measure.py R/`. R functions are scored
  with `cyclocomp`, the tool goodpractice uses.
- Scope: 48 files, 472 functions.
- Thresholds: skill defaults. The repo sets none (`.lintr` has no
  `cyclocomp_linter`). CCN > 15, length > 50 lines, nesting > 4, required
  arguments > 5, `ifelse` depth > 2, condition terms > 5.
- Result: 155 functions over at least one threshold. By signal: CCN 71,
  length 138, nesting 6, required arguments 21, `ifelse` depth 1, condition
  terms 5.
- No one-call wrappers were found.
- Reading: one reviewer read the speed files. Three read-only reviewers read
  the other files in three groups:
  - A: the analysis files outside the speed set;
  - B: glm, variance, calibration and collection;
  - C: core, metadata, utils, conversion and print.
  Every copy count comes from a Grep on one distinctive line. The raw group
  reports are in the shared notes folder of this session family, as
  `review-A.md`, `review-B.md` and `review-C.md`.
- No R code ran, apart from the measuring script. No claim here about output
  is measured. "No output change" means the reviewer read the arithmetic and
  messages as the same.

## Speed files

These files count as speed files:

| File | Why |
|---|---|
| `R/analysis-means.R`, `R/analysis-means-helpers.R` | per-cell loop of `get_means()` and its cell helpers |
| `R/analysis-totals.R`, `R/analysis-totals-helpers.R` | per-cell loop of `get_totals()` |
| `R/analysis-freqs.R`, `R/analysis-freqs-helpers.R` | per-cell and per-level loops of `get_freqs()` |
| `R/analysis-ratios.R`, `R/analysis-ratios-helpers.R` | per-cell loop of `get_ratios()` |
| `R/analysis-quantiles.R`, `R/analysis-quantiles-helpers.R` | per-cell loop of `get_quantiles()` |
| `R/analysis-helpers.R` | `.build_group_cells()`, `.cell_mask()`, `.cell_context()`, `.taylor_cell_se()`, `.taylor_se_step()`, `.variance_flush_se()`, `.joint_vcov()`, `.attach_joint_vcov()`. The whole file counts, because the step 1 helper most likely goes here. |

Two more sets of files are not speed files, but a speed step can reach them.
A code-health step on them must check the speed plan first.

**Loop-adjacent files.** These have the same cell-loop header as the speed
files (`group_cells`, `.cell_mask()`, `.cell_context()`, the `acc_*`
vectors). If step 1's shared helper also replaces their loops, they become
speed files:

- `R/analysis-variance.R`, `R/analysis-variance-helpers.R`
- `R/analysis-covariance.R`, `R/analysis-covariance-helpers.R`
- `R/analysis-corr.R`, `R/analysis-corr-helpers.R`
- `R/analysis-effective-n.R`

This report keeps every finding in these files out of the candidate steps
(see "Deferred to the last pass").

**Speed-adjacent engines.** The speed path calls into these files:

- `R/utils.R`: `.build_cluster_matrices()`, called by `.cell_context()`.
- `R/variance-taylor.R`: `.svy_recvar()` and `.svy_onestage()`, called by
  `.taylor_cell_se()`.
- `R/variance-replicate.R`: `.svy_rep_var()` and `.svy_rep_vcov()`, called by
  the replicate cells and `.attach_joint_vcov()`.

Candidate step CH-7 touches all three files, but not those functions. It
conflicts with a speed step only if that step edits the same files.

## Complexity scores

Top 25 by cyclomatic complexity (CCN). "Length" is lines. The full result for
all 472 functions is in the JSON file that `measure.py` wrote; rerun
`python ~/.claude/skills/complexity-review/scripts/measure.py R/ --all` to
compare.

| # | file:line | function | CCN | length | nesting | speed file |
|---|---|---|---|---|---|---|
| 1 | R/analysis-diffs-helpers.R:340 | `.build_diffs_output` | 122 | 411 | 6 | no |
| 2 | R/analysis-corr.R:270 | `get_corr` | 113 | 606 | 6 | loop-adjacent |
| 3 | R/analysis-covariance.R:145 | `get_covariance` | 87 | 541 | 6 | loop-adjacent |
| 4 | R/analysis-diffs.R:165 | `get_diffs` | 67 | 445 | 3 | no |
| 5 | R/glm.R:983 | `survey_glm` | 65 | 480 | 3 | no |
| 6 | R/glm-anova.R:700 | `.get_anova_single` | 64 | 366 | 4 | no |
| 7 | R/analysis-variance.R:120 | `get_variance` | 63 | 353 | 4 | loop-adjacent |
| 8 | R/analysis-freqs.R:155 | `get_freqs` | 62 | 405 | 4 | yes |
| 9 | R/analysis-totals.R:144 | `get_totals` | 61 | 344 | 4 | yes |
| 10 | R/core-constructors.R:209 | `as_survey` | 59 | 473 | 5 | no |
| 11 | R/analysis-methods-coef-vcov.R:602 | `confint.survey_result` | 54 | 250 | 2 | no |
| 12 | R/analysis-quantiles.R:119 | `get_quantiles` | 53 | 340 | 4 | yes |
| 13 | R/analysis-t-test.R:163 | `get_t_test` | 52 | 451 | 4 | no |
| 14 | R/analysis-corr-latent.R:1728 | `.corr_latent_pair` | 51 | 412 | 3 | no |
| 15 | R/core-metadata.R:4027 | `.extract_haven_metadata` | 45 | 97 | 2 | no |
| 16 | R/analysis-ratios.R:138 | `get_ratios` | 43 | 384 | 4 | yes |
| 17 | R/utils.R:965 | `.as_transformation_record` | 43 | 33 | 1 | no |
| 18 | R/core-metadata.R:107 | `.parse_setter_input` | 42 | 129 | 3 | no |
| 19 | R/glm-clean.R:360 | `clean` | 41 | 258 | 4 | no |
| 20 | R/core-metadata.R:3774 | `classify_question_type` | 40 | 178 | 4 | no |
| 21 | R/core-constructors.R:2215 | `as_survey_nonprob` | 39 | 295 | 4 | no |
| 22 | R/metadata-infer.R:180 | `infer_question_prefaces` | 39 | 193 | 4 | no |
| 23 | R/variance-taylor.R:123 | `.svy_onestage` | 39 | 115 | 2 | adjacent |
| 24 | R/analysis-means.R:125 | `get_means` | 35 | 260 | 4 | yes |
| 25 | R/core-metadata.R:2973 | `set_var_extra` | 35 | 79 | 2 | no |

goodpractice flags every row above: each is over CCN 15, and most are over
50 lines.

## Triage verdicts

Every function with CCN > 20 has a verdict (50 functions). The verdict rules
are in the skill's `references/triage.md`:

- **Simplify:** the complexity is accidental; the technique is named.
- **Leave it:** the problem itself is complex.
- **The metric misleads:** the function is easy to read.

### Speed files

| function | CCN | verdict | reason |
|---|---|---|---|
| `get_freqs` | 62 | Simplify: extract function | The variable × group × level loop is essential. The preamble (I1, I2), the all-NA checks (I11) and the assembly (I3, I4) are shared blocks, and step 1 replaces the loop header (I5). |
| `get_totals` | 61 | Simplify: extract function | Step 5b, the expansion of a categorical `x` into 0/1 indicator columns (lines 266-316), is its own job: `.expand_level_indicators()`. The rest is the shared skeleton. |
| `get_quantiles` | 53 | Simplify: extract function | 13 numbered steps; steps 3, 4, 7 and 10 are the shared blocks I1 to I4. The per-probability loop is essential. |
| `get_ratios` | 43 | Simplify: extract function | The same 13-step skeleton. Lines 179-235 resolve two variables with two copies of the one-variable abort (I6). |
| `get_means` | 35 | Simplify: extract function | Almost all of its body is the shared skeleton. Nothing is specific to it except the calibrated-df columns (lines 313-376). |
| `.apply_group_labels` | 33 | Simplify: extract function | Nesting 6 comes from the haven tagged-NA map built inline (lines 200-247). `.tagged_na_label_map(labels)` and a per-value lookup take it to 2. |

**The skeleton.** All nine `get_*()` functions in the speed and
loop-adjacent files run the same 13 numbered steps, in the same order:

1. validate;
2. resolve the variable, groups and domain;
3. warn on a single-level group;
4. build the group cells;
5. collect the variable metadata;
6. run the cell loop;
7. run the Taylor SE step;
8. warn on small cells;
9. build the variance columns;
10. build the `col_vecs` list;
11. build `groups_df`;
12. build `meta_args`;
13. assemble the result, then apply decimals and name style.

Step 1 of the speed plan replaces step 6. Steps 3, 4, 8 and 11 are I1 to I4
below. If the step 1 helper takes these four too, most of each `get_*()`
becomes the part that is specific to it.

### Other files

| file:line | function | CCN | verdict | reason |
|---|---|---|---|---|
| R/analysis-diffs-helpers.R:340 | `.build_diffs_output` | 122 | Simplify: extract function | It builds rows, warns, adjusts p-values, computes `pct_change` and assembles columns in one body. The level-mask loop (384, 455) and the reference-mean lookup (403, 608) each appear twice (A21). Its 15 required arguments are internal: pass the options as one list. |
| R/analysis-corr.R:270 | `get_corr` | 113 | Simplify: split by responsibility | The wide path (536-599) and the long path (601-894) are two output builders in one function. |
| R/analysis-covariance.R:145 | `get_covariance` | 87 | Simplify: extract function | The pair plan (309-362) repeats `get_corr`'s (A11). The two warning loops that drop repeated pairs (491-534) have one shape (A22). |
| R/analysis-diffs.R:165 | `get_diffs` | 67 | Simplify: extract function | Validation of six arguments (216-360), the fit, favorability (509-539) and column labels (567-605) run in a row; each moves to its own helper. |
| R/glm.R:983 | `survey_glm` | 65 | Simplify: extract function | Six jobs in a row, each with its own `# Step` banner (formula, domain, weights, `na.fail` scan, fit, row bookkeeping). The two `.glm_vcov_dispatch()` calls (1401-1420) can share one call. |
| R/glm-anova.R:700 | `.get_anova_single` | 64 | Simplify: extract function | Validation (714-827), the result tibble (851-967) and the `.meta` build (969-1073) are three jobs; the family/link block is written twice (B8). |
| R/analysis-variance.R:120 | `get_variance` | 63 | Simplify: extract function | The cell loop is essential; the rest is the shared skeleton. |
| R/core-constructors.R:209 | `as_survey` | 59 | Simplify: extract function | Lines 449-621 are one 170-line job at nesting 5, the multi-stage FPC checks: `.validate_multistage_fpc()`. The two SRS warnings (349-379) become `.warn_srs_no_weights()`. |
| R/analysis-methods-coef-vcov.R:602 | `confint.survey_result` | 54 | Simplify: extract function | The `parm` resolution (691-779) is its own job, and it builds the same empty matrix three times (A23). |
| R/analysis-t-test.R:163 | `get_t_test` | 52 | Simplify: extract function | The `by` coercion (237-272) and the label block (577-610) are copied in `get_pairwise` (A13, A14). |
| R/analysis-corr-latent.R:1728 | `.corr_latent_pair` | 51 | Simplify: extract function | The gates are essential. One warning is written three times and another twice (A19). |
| R/core-metadata.R:4027 | `.extract_haven_metadata` | 45 | Simplify: named predicate | The preface, note and universe blocks are the same 8-line non-empty-string test (C6). |
| R/utils.R:965 | `.as_transformation_record` | 43 | The metric misleads | 33 lines, one level deep: five `%||%` defaults and one named predicate. |
| R/core-metadata.R:107 | `.parse_setter_input` | 42 | Leave it | A parser for three calling conventions with five typed conditions; its guards already return early. |
| R/glm-clean.R:360 | `clean` | 41 | Simplify: extract function | A six-way `if` chain on `term_type` (501-537) maps a type to three values: `.glm_coef_labels()`. |
| R/core-metadata.R:3774 | `classify_question_type` | 40 | Simplify: extract function | Lines 3776-3827 are the variable resolution copied in four other functions (C4); the group-numbering loop (3864-3881) is `match(key, unique(key))`. |
| R/core-constructors.R:2215 | `as_survey_nonprob` | 39 | Simplify: extract function | The replicate-weight branch (2281-2449) is one job: `.resolve_nonprob_repweights()`. The reference-sample check is copied in both branches (C11). |
| R/metadata-infer.R:180 | `infer_question_prefaces` | 39 | Simplify: extract function | Detection and application are two jobs; `.detect_preface_groups()` returns the group list. |
| R/variance-taylor.R:123 | `.svy_onestage` | 39 | Leave it | A vectorised variance algorithm; the five lonely-PSU rules are real cases. The two identical `.svy_onestage_loop()` calls can share one local closure. |
| R/core-metadata.R:2973 | `set_var_extra` | 35 | Simplify: named predicate | A 7-term condition (2985-2993) needs its comment to read. |
| R/analysis-effective-n.R:124 | `get_effective_n` | 33 | Simplify: extract function | The Kish loop (260-328) is a separate method from the deff branch: `.effective_n_kish()`. |
| R/analysis-t-test.R:775 | `get_pairwise` | 31 | Simplify: extract function | About half its body is copied from `get_t_test` (A13, A14, A16). |
| R/core-constructors.R:1160 | `as_survey_replicate` | 31 | Simplify: extract function | The Fay step (1330-1390) is one job: `.resolve_fay_rho()`. The scale `switch()` is already a lookup. |
| R/update-design.R:95 | `update_design` | 31 | Simplify: split by responsibility | Each class branch is its own function; two blocks are copied in both (C9). |
| R/core-metadata.R:2372 | `set_var_label` | 29 | Simplify: named predicate | The old-positional test (2379-2385) nests three calls; name it `.is_old_positional_call()`. |
| R/glm.R:453 | `.glm_replicate_vcov` | 29 | Simplify: extract function | The refit loop body (517-552) becomes `.glm_refit_one()`. |
| R/analysis-corr-latent.R:1495 | `.corr_replicate_variance_latent` | 27 | Simplify: extract function | The latent fit in `tryCatch` is written three times (A18). |
| R/core-metadata.R:2485 | `set_val_labels` | 27 | Simplify: extract function | Only the labels check is its own; the rest is the setter loop (C3). |
| R/utils.R:2071 | `.validate_phase2_fpc_strata` | 27 | Simplify: extract function | Three independent column checks in a row (ids2, strata2, fpc2); one helper per column. |
| R/core-metadata.R:3312 | `set_higher_is` | 26 | Simplify: extract function | Its own checks (3320-3340) fire before `.parse_setter_input()`, so the parser's checks for the same cases never run for it. |
| R/analysis-corr-helpers.R:156 | `.corr_pair_result` | 25 | Leave it | A numeric routine; the guards check separate degenerate inputs. |
| R/core-metadata.R:2803 | `set_missing_codes` | 25 | Simplify: extract function | Only the not-a-list check is its own (C3). |
| R/core-metadata.R:3103 | `set_sata` | 25 | Simplify: extract function | The same body as `set_reverse_coded`, line for line (C4). |
| R/core-metadata.R:3550 | `set_reverse_coded` | 25 | Simplify: extract function | The same body as `set_sata` (C4). |
| R/calibration.R:302 | `.validate_calibration_arg` | 24 | Leave it | Five input rules, each with its own error class. |
| R/core-metadata.R:1625 | `set_dataset_metadata` | 24 | Leave it | Twelve numbered rules run before any write, so a refused call changes nothing. |
| R/survey-collection.R:990 | `.warn_on_meta_divergence` | 24 | Simplify: named predicate | A hand loop with `break` (1015-1020) asks "do all values equal the first"; `.values_diverge()` takes nesting from 5 to 2. |
| R/metadata-infer.R:20 | `.collect_labels_survey` | 23 | Simplify: named predicate | The 4-term label test is the C6 predicate. |
| R/utils.R:1303 | `.coerce_field_date` | 23 | The metric misleads | 25 lines of guard clauses, each an early `return(NULL)`. |
| R/utils.R:1635 | `.build_cluster_matrices` | 23 | Leave it | Six numbered steps build four matrices for a k-stage design. Speed-adjacent. |
| R/core-constructors.R:2608 | `as_survey_collection` | 22 | Simplify: extract function | The two group branches (2643-2770) are one job: `.resolve_collection_groups()`. |
| R/methods-conversion.R:677 | `.find_col_by_value` | 22 | The metric misleads | 20 lines, one loop, one condition, one early return. |
| R/methods-print.R:531 | `print(survey_twophase)` | 22 | The metric misleads | A flat run of one-line field prints; C10 removes the shared sections. |
| R/glm-anova.R:146 | `.reg_term_test` | 21 | Simplify: extract function | The Wald branch and the LRT branch are two tests in one body. |

## DRY findings

**Totals: 14 inside the speed files, 46 outside.**

A finding is inside when at least one copy is in a speed file. The ids A, B
and C come from the group reports; I1 to I14 are the merged findings that
reach a speed file.

### Inside the speed files (14)

Most of these also have copies in non-speed files. Each one belongs either to
step 1 or to the last pass after the speed steps merge.

| id | Block | Copies | What differs | Shared helper | Safe |
|---|---|---|---|---|---|
| I1 (A1) | Single-level group warning, 23 lines | 9: means, totals, quantiles, ratios, freqs; corr, covariance, variance, effective-n | quantiles adds " per quantile"; freqs splits the 0-level and 1-level cases into two messages | `.warn_single_level_groups(design, group_vars, domain_mask, suffix)` in `R/analysis-helpers.R` | yes for 8; freqs only with care (message text) |
| I2 (A2) | Group-cell build, 13 lines | 9, all the same hash | nothing | `.group_cells_or_all(design, group_vars, domain_mask, na.rm)` | yes |
| I3 (A3) | `groups_df` assembly (`rbind`, row names, `.apply_group_labels()`), 12 lines | 10 | corr (2) and covariance have no `length(acc_grp_rows) > 0L` guard; effective-n passes `TRUE` for `label_values` | `.assemble_groups_df(rows, group_vars, design, label_values)` | yes for 7; corr and covariance only with care (0-cell case; pin with a test first) |
| I4 (A4) | AAPOR small-cell warning, 12 lines | 9, the same rendered text | covariance and effective-n split the `paste0()` at other points | `.warn_small_cells(small_cell_ns, min_cell_n)` | yes |
| I5 | Cell-loop header (`combo_row`, `.cell_mask()`, else `domain_mask`) and the `acc_* <- c(acc_*, ...)` growth | header 7 (corr, effective-n, freqs, means, quantiles, ratios, totals); `acc_grp_rows` growth 8 | the accumulated fields per function | the step 1 cell-loop helper | step 1 |
| I6 | "requires exactly one variable" abort, class `surveycore_error_wrong_variable_count` | same text 3 (means, quantiles, totals); the class 11 times in 6 files | the function name; other wordings in ratios, variance, t-test, diffs | `.require_one_var(x_names, fn, call)` | yes for the 3; the others only with care (text) |
| I7 (A5, B1) | Per-design dispatch with the nonprob replicate/SRS split and the "Unsupported design class" abort | 8: `.mean_cell`, `.total_cell`, `.freq_cell` (other shape), `.variance_cell`, `.covariance_pair_result`, `.corr_vcov_pair`, `.glm_vcov_dispatch`; abort alone in `.corr_latent_pair` | branch argument lists; abort wording (with or without the "i" bullet, "in GLM.") | `.dispatch_by_design(design, fn_name, taylor, replicate, twophase, nonprob_srs, call)` | only with care: abort text; the abort is reachable only by a `survey_base` subclass outside the four |
| I8 (A9, B2) | Two-phase calibrated weight `w_ph1 / pi2`, and the scalar two-phase SE | weight 9 (means, totals, freqs, quantiles, variance, covariance, effective-n helpers, `.get_glm_weights`, `.vcov_pair_twophase`); SE 6 | glm zeroes rows outside phase 2; freqs indexes `[1L, 1L]` where the others index `[1L]` | `.twophase_cal_weights(design)`, `.twophase_scalar_se(...)` | yes; freqs and glm only with care |
| I9 (A10, B6) | Replicate variance from design settings: `.svy_rep_var(..., scale = vars$scale, rscales = <default>, mse = isTRUE(vars$mse))` then `sqrt(max(0, v))` | `.svy_rep_var` call 8; `rscales` default 10 (adds glm.R and `.vcov_pair_replicate`) | the replicate vector and `coef`; glm writes `1.0` for `1L` | `.design_rep_var(design, thetas, coef, call)`; `.rep_rscales(vars, R)` | yes |
| I10 (A10) | Nonprob replicate NA gate (`na_frac`, `.nonprob_rep_na_warn()`, NA return) | 5: freqs, means, totals, variance, covariance helpers | the NA-filled return list | fold into I9's helper, which returns `NULL` for the all-NA case | yes |
| I11 | Categorical all-NA abort and "Returning 0 rows" warning, about 20 lines | 2: `get_freqs`, `get_totals` | the warning class (`_all_na_freqs`, `_all_na_totals`); freqs uses `next` | `.check_all_na_levels(x_domain, name, na.rm, warn_class)` | yes |
| I12 (B14) | Calibration df-reduction warning, 15 lines | 3: `.taylor_mean_cell`, and `.taylor_mean`, `.taylor_total` in `R/variance-taylor.R` | nothing | `.calibrated_df(df_design, design)`; not needed if CH-7 removes the two unused copies | yes |
| I13 (B7, A15) | Design-type string and display label | type string 3 (`.build_meta`, `.glm_design_type_string`, `.get_anova_single`); label 5 (glm-methods, glm-anova, `print.survey_diffs`, `print.survey_t_test`, `print.survey_pairwise`) | the fallback (abort, `"unknown"`, raw value); anova adds `srs` and a replicate-type suffix | `.design_type_string(design)` plus a named-vector label lookup | only with care: the fallbacks differ, but no reachable design hits them |
| I14 (B19) | Confidence-level check, class `surveycore_error_invalid_conf_level` | 5 aborts: `.validate_shared_args`, `clean`, `confint.survey_glm_fit`, `confint.survey_result` (2) | wording, the "i" bullet, the `is.na` term, the argument name | `.check_conf_level(x, arg, call)` | only with care: one wording changes at least two snapshots |

### Outside the speed files (46)

Short form. The full blocks, with line numbers, are in `review-A.md`,
`review-B.md` and `review-C.md`.

| id | Block | Files | Safe | Placed in |
|---|---|---|---|---|
| A6 | Early returns in the score cells (16 blocks in 8 functions) | variance-helpers, covariance-helpers | yes | deferred (loop-adjacent) |
| A7 | SRS SE of the score, 4 copies | variance-helpers | yes | deferred (loop-adjacent) |
| A8 | A variance cell is a covariance pair with x = y | variance-helpers, covariance-helpers | only with care: measure bit-identity on all four classes | deferred |
| A11 | Pair plan and display names | corr, covariance | yes | deferred (loop-adjacent) |
| A12 | Drop non-numeric columns with a warning | corr, covariance | yes | deferred (loop-adjacent) |
| A13 | Resolve and coerce `by`, 35 lines, 2 copies | t-test | yes | CH-8 |
| A14 | t-test column labels, 34 lines, 2 copies | t-test | yes | CH-8 |
| A16 | Inline copy of `.apply_decimals()` | t-test | yes | CH-8 |
| A17 | Column-label attach loop, 5 copies | variance, covariance-helpers, diffs, t-test | yes for 2; diffs and t-test only with care | deferred (spans steps) |
| A18 | Latent rho fit in `tryCatch`, 3 copies | corr-latent | yes | CH-9 |
| A19 | Repeated latent warnings (3 + 2) | corr-latent | yes | CH-9 |
| A20 | `pval_adj` validation, 2 copies | diffs, t-test | only with care (text) | output change |
| A21 | Treatment-level row mask and reference-mean lookup | diffs-helpers | yes | CH-8 |
| A22 | Warning loops that drop repeated pairs, 2 copies | covariance | yes | deferred (loop-adjacent) |
| A23 | Empty-matrix return, 3 copies | coef-vcov | yes | CH-9 |
| B3 | Pair-moment block, about 30 lines, 3 copies; all-NA result literal 5 times | variance-taylor, -replicate, -twophase | yes | CH-7 |
| B4 | Two-phase 3x3 covariance written out; `.twophase_var_score_matrix()` already computes it | glm.R, variance-twophase | yes | deferred (spans CH-5 and CH-7) |
| B5 | Replicate covariance written again in the GLM path | glm.R, variance-replicate | only with care: NA handling differs, SE last bits can move | output change |
| B8 | Fit summary list and family rebuild, 3 + 3 copies | glm-anova, glm-anova-dispatch | yes | CH-5 |
| B9 | LRT scaled deviance, 2 copies of 20 lines | glm-anova | yes | CH-5 |
| B10 | Anova row-identity and LRT guards, 2 + 2 copies | glm-anova | yes, with each hint kept | CH-5 |
| B11 | Collection guards: 2 copies (glm, anova) and 4 copies (collection) | glm.R, glm-anova-dispatch, survey-collection | only with care: pass `call` | 4-copy part CH-6; 2-copy part deferred |
| B12 | `add_survey()` repeats `.propagate_or_match()` | survey-collection | yes | CH-6 |
| B13 | Two identical `bind_rows` error handlers | survey-collection | yes | CH-6 |
| B15 | Six unused variance helpers, about 230 lines | variance-taylor, variance-replicate | only with care: 42 test calls, 10 in the oracle file | CH-7 |
| B16 | Two-phase stratum and PSU defaults, 4 copies | variance-twophase | yes | CH-7 |
| B17 | Clamped residual df `max(1, degf - (p - 1))`, 5 copies | utils, glm-clean, glm-methods, diffs-helpers | yes | deferred (spans steps) |
| B18 | GLM fit-row resolution, 3 copies | glm.R | yes | CH-5 |
| B20 | Lonely-PSU aborts, 3 + 2 copies | variance-taylor, variance-twophase | only with care: two-phase gains a call line | output change |
| C1 | Survey-slot against column-attribute read and write branch: 19 reads, 12 writes | core-metadata, metadata-infer | yes | CH-1 (core-metadata copies) |
| C2 | Extractor variable selection, 9 copies; four extractors are whole copies | core-metadata | only with care: pass the tidyselect error call | CH-1 |
| C3 | Unified setter loop, 7 copies of 22 lines | core-metadata | only with care: `set_var_extra()` keeps the last value for a repeated name, the other six keep the first | CH-1 (six setters) |
| C4 | Variable resolution from `...` or `variable`, 5 copies of 35 lines | core-metadata | yes | CH-1 |
| C5 | Long-format list result, 2 copies of 30 lines | core-metadata | yes | CH-1 |
| C6 | Non-empty string attribute test, 6 copies | core-metadata, metadata-infer | only with care: 3 copies raise a base error on `character(0)` | output change |
| C7 | Rename and delete slot lists that drifted apart | core-validators | no: a behaviour fix | output change |
| C8 | Class validator weight and design-variable checks, 3 + 2 copies | core-classes | yes, with the validator text kept | CH-4 |
| C9 | `update_design()` calibration warning and commit, 2 copies | update-design | yes | CH-4 |
| C10 | Print and summary sections, 4 to 8 copies each | methods-print | yes | CH-2 |
| C11 | Reference-sample check, 2 copies of 17 lines | core-constructors | yes | CH-4 |
| C12 | Package-installed guard, 6 copies | methods-conversion | yes, with `call` passed | CH-3 |
| C13 | FPC value checks, `as_survey()` against phase 2 | core-constructors, utils | no: differ in more than two values | not recommended |
| C14 | Inline copies of `.is_one_string()`, 3 | core-metadata, utils | yes | CH-1 (1 copy), CH-7 (2 copies) |
| C15 | The nine replicate types, 2 copies | core-constructors, methods-conversion | yes | CH-3 (the conversion copy reads the formals) |
| C16 | `"..surveycore_wt.."` written as a literal, 3 copies | methods-conversion, methods-print | yes | CH-2 (1), CH-3 (2) |
| C17 | Survey-or-data-frame check inline; `.check_is_survey()` has no caller | metadata-infer, core-metadata | only with care: one snapshot gains a "v" bullet | output change |

## Candidate steps outside the speed files

Each step is one PR. Each changes no output and no exported API, and no two
steps touch the same file. "No output change" includes condition classes,
message text and print snapshots: each step must leave every `_snaps/` file
byte-identical and the warning baseline at 369.

| Step | Files | Findings | Notes |
|---|---|---|---|
| CH-1 Metadata setters and extractors | `R/core-metadata.R` | C1 (core-metadata copies), C2, C3 (the six setters that loop by name; `set_var_extra()` keeps its loop), C4, C5, C14 (1 copy). Named predicates in `set_var_label` and `set_var_extra`; `match()` numbering in `classify_question_type` | The largest step. Helpers stay in this one file. Pass the tidyselect error call through (C2), or error headers move. |
| CH-2 Print sections | `R/methods-print.R` | C10, C16 (1 copy) | Print snapshots must stay byte-identical. |
| CH-3 Conversion routes | `R/methods-conversion.R` | C12, C15, C16 (2 copies) | `.require_pkg()` must pass `call`. |
| CH-4 Constructors and classes | `R/core-constructors.R`, `R/core-classes.R`, `R/update-design.R` | C8, C9, C11. Extract functions: `.validate_multistage_fpc()`, `.warn_srs_no_weights()`, `.resolve_fay_rho()`, `.resolve_nonprob_repweights()`, `.resolve_collection_groups()`; split `update_design()` by class | Keep the validator message text; do not reuse `.validate_design_vars()` (its message ends with a period). |
| CH-5 GLM and anova | `R/glm.R`, `R/glm-anova.R`, `R/glm-anova-dispatch.R`, `R/glm-clean.R`, `R/glm-methods.R` | B8 (copies in `glm-anova.R` only; helper local to that file), B9, B10, B18. Extract functions in `survey_glm`, `.get_anova_single`, `clean`, `.reg_term_test`, and the refit loop of `.glm_replicate_vcov` (not B5) | Round 1 sped up replicate `survey_glm()`. Check that no round 2 speed step edits `R/glm.R`. |
| CH-6 Collections and calibration | `R/survey-collection.R`, `R/calibration.R` | B11 (4-copy part), B12, B13; `.values_diverge()` in `.warn_on_meta_divergence`; the `.id` collision block in `.dispatch_over_collection`; the key literal at `calibration.R:362` | `.check_collection_arg()` must pass `call`. |
| CH-7 Variance engines and utils | `R/variance-taylor.R`, `R/variance-replicate.R`, `R/variance-twophase.R`, `R/utils.R`, and the tests that call the unused helpers | B15, B3, B16, C14 (2 copies), the `.svy_onestage_loop()` closure, `.validate_phase2_fpc_strata` split by column | Speed-adjacent: run it only if no speed step edits these files, or after the speed steps. B15: move the 10 oracle-file calls to `get_means()` / `get_totals()` and keep the oracle assertions. Do not delete them. This step owns `R/utils.R`, so it is the only step that may add a helper there. |
| CH-8 t-test and diffs | `R/analysis-t-test.R`, `R/analysis-diffs-helpers.R` | A13, A14, A16, A21; extract functions in `.build_diffs_output` and pass its options as one list | Helpers stay in their own file. |
| CH-9 Latent correlation and confint | `R/analysis-corr-latent.R`, `R/analysis-methods-coef-vcov.R` | A18, A19, A23; `.confint_resolve_parm()` | Helpers stay in their own file. |

Steps CH-1 to CH-4, CH-6, CH-8 and CH-9 touch no speed, loop-adjacent or
speed-adjacent file. They can run at the same time as the speed steps. CH-5
and CH-7 need the check in their notes.

### Deferred to the last pass

These need a speed file, a loop-adjacent file, or two candidate steps' files.
Do them in the last code-health pass, after the speed steps (and CH-5, CH-7)
merge:

- I1 to I14, unless step 1 takes them. I1 to I4 sit next to the loop that
  step 1 replaces, so step 1 is the cheapest place for them.
- A6, A7, A8, A11, A12, A22: loop-adjacent files.
- A17: spans loop-adjacent files and CH-8.
- B4: spans CH-5 (`R/glm.R`) and CH-7 (`R/variance-twophase.R`). The
  helper then moves to `R/utils.R`.
- B11 (2-copy part) and B17: their helpers belong in `R/utils.R`, which CH-7
  owns. B17 also touches `R/analysis-diffs-helpers.R` (CH-8).
- B8's third copy in `R/glm-anova-dispatch.R`: it would put a CH-5 helper in
  two files, so by the code-style rule the helper moves to `R/utils.R`.

### Findings that change output

These are not code-health steps. Each one needs a decision, and most need an
issue:

- **A1 defect.** In 8 copies of the single-level warning, a group with 0
  observed levels gets "has only one observed level . Grouped estimates will
  have a single row." The count is wrong and there is a stray space.
  `get_freqs()` already words the 0-level case correctly. Confirmed in
  `R/analysis-means.R:197-204`.
- **C7 possible defect.** `.rename_metadata_keys()` updates 7 of the 11
  per-column metadata slots, and `.delete_metadata_col()` updates 6. After a
  rename, `universe`, `missing_codes`, `higher_is` and `reverse_coded` stay
  under the old name; after a removal, `sata` stays too. CLAUDE.md says
  metadata renames and deletes with the column. Confirm with surveytidy.
- **C6.** A `character(0)` question preface, note or universe attribute
  raises a base "subscript out of bounds" error in `as_survey()`.
- **C3 rule.** A repeated variable name in a setter call keeps the first
  value in six setters and the last value in `set_var_extra()`.
- **B5.** The GLM replicate covariance drops NA replicates by whole rows;
  `.svy_rep_vcov()` drops them by cell. Unifying can move SE last bits.
- **A20, B19 (I14), B20, C17, the freqs part of I1, the abort text of I7.**
  Unifying these changes message text and snapshots.
- **C17.** `.check_is_survey()` has no caller in `R/`; only its own test
  calls it.

## Repeated option group

The script found one option group in 13 public functions (`as_survey_collection`,
`get_corr`, `get_covariance`, `get_diffs`, `get_effective_n`, `get_freqs`,
`get_means`, `get_pairwise` and others): `.id`, `.if_missing_var`,
`decimals`, `conf_level`, `group`, `min_cell_n`, `na.rm`, `name_style`,
`label_values`, `variance`.

A control function, as `glm.control()` is, could hold the display options
(`decimals`, `name_style`, `label_values`). The cost is one more function to
learn and more typing for common options. `group`, `variance`, `conf_level`
and `na.rm` change in most calls and are better left as direct arguments.
The API is stable and this would be an exported change, so it is a note
only.
