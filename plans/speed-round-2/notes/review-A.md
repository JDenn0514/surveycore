# Code health review, group A (analysis functions outside the speed files)

Repo: a worktree of surveycore, branch `chore/code-health-review`. Read only. No R was run. Every copy count below comes from a Grep on one distinctive line. The four group blocks (A1 to A4) were also checked with an md5 hash of each copy.

## Triage

Every function with CCN > 20, plus three below the line that I read anyway.

| file:line | function | CCN | verdict | reason |
|---|---|---|---|---|
| R/analysis-diffs-helpers.R:340 | `.build_diffs_output` | 122 | Simplify: extract function | It builds rows, warns, adjusts p-values, computes pct_change and assembles columns in one body. The level-mask loop (384, 455) and the preds_df reference-mean lookup (403, 608) each appear twice. The 15 required args are internal: pass the options as one list. |
| R/analysis-corr.R:270 | `get_corr` | 113 | Simplify: split by responsibility | The wide path (536-599) and the long path (601-894) are two output builders in one function. The per-row t/z statistic block (661-731) and the variance-column block (759-814) extract cleanly. About 60 lines are the shared group preamble (A1-A4). |
| R/analysis-covariance.R:145 | `get_covariance` | 87 | Simplify: extract function | The pair plan (309-362) repeats get_corr's (A11). The two dedup warning loops (491-534) are one shape (A22). The group preamble is A1-A4. |
| R/analysis-diffs.R:165 | `get_diffs` | 67 | Simplify: extract function | It runs validation of six arguments (216-360), the fit, favorability (509-539) and column labels (567-605) in a row. Each step is flat and moves to its own helper. |
| R/analysis-variance.R:120 | `get_variance` | 63 | Simplify: extract function | The cell loop is essential. The group preamble (187-223), the small-cell and per-variable warnings (369-411) and groups_df (434-445) are shared blocks (A1-A4). |
| R/analysis-methods-coef-vcov.R:602 | `confint.survey_result` | 54 | Simplify: extract function | The `parm` resolution (691-779) is its own job and builds the same empty matrix three times (A23). The two `level` aborts (604-625) have the same message and merge into one condition. |
| R/analysis-t-test.R:163 | `get_t_test` | 52 | Simplify: extract function | The by-coercion block (237-272) and the label block (577-610) are copied in get_pairwise (A13, A14). The two loops over `active_levels_here` (343-392) count `n_lv` twice and can share one `table()`. |
| R/analysis-corr-latent.R:1728 | `.corr_latent_pair` | 51 | Simplify: extract function | The gates are essential. The zero-count-level warning is written three times (1956-2002) and the unordered-factor warning twice (1826-1860) (A19). The PC-7 and PC-1 gates move to one `.corr_latent_gate()`. |
| R/analysis-effective-n.R:124 | `get_effective_n` | 33 | Simplify: extract function | The kish loop (260-328) is a separate method from the deff branch, which delegates to get_means(). Move it to `.effective_n_kish()`. The preamble is A1-A4. |
| R/analysis-t-test.R:775 | `get_pairwise` | 31 | Simplify: extract function | About half the body is copied from get_t_test: x/by resolution, the decimals loop and the label map (A13, A14, A16). |
| R/analysis-corr-latent.R:1495 | `.corr_replicate_variance_latent` | 27 | Simplify: extract function | The polychoric/polyserial `tryCatch` fit is written three times (1519, 1605, 1650) (A18). Also, `w_full` is read again on each pass of the loop (1645). |
| R/analysis-corr-helpers.R:156 | `.corr_pair_result` | 25 | Leave it | It is a numeric routine. The `||` guard checks distinct degenerate inputs (a, c <= 0, NA), and the negative-variance snap (185-190) is a needed rounding case. |
| R/analysis-corr-latent.R:44 | `.corr_detect_ordinal` | 20 | The metric misleads | It is a flat classifier: each type test returns early, one level deep. Half the 48 lines are comments. |
| R/analysis-variance-helpers.R:207 | `.replicate_variance_cell` | 18 | Simplify: extract function | Its early returns, `.svy_rep_var()` call and se_srs block are copies (A6, A7, A10). |
| R/analysis-covariance-helpers.R:276 | `.covariance_pair_replicate` | 17 | Simplify: extract function | It is the same skeleton as `.replicate_variance_cell` (A6, A8, A10). |

## DRY findings

"Speed files" means R/analysis-means*, -totals*, -freqs*, -ratios*, -quantiles* and R/analysis-helpers.R. The other reviewer covers those copies.

### A1. Single-level group warning (23 lines)

- Copies (9): analysis-corr.R:get_corr:402, analysis-covariance.R:get_covariance:271, analysis-effective-n.R:get_effective_n:221, analysis-variance.R:get_variance:187. Speed files: analysis-means.R:get_means:190, analysis-ratios.R:get_ratios:237, analysis-totals.R:get_totals:228, analysis-quantiles.R:get_quantiles:210, and a variant at analysis-freqs.R:get_freqs:209.
- Differences: 7 copies have the same hash. Quantiles adds " per quantile" to the last sentence. Freqs splits the 0-level and 1-level cases into two messages with different wording.
- Defect found: in the 8 shared copies a group with 0 observed levels warns "has only one observed level . Grouped estimates ..." (stray space, wrong count). Freqs has the correct wording.
- Helper: `.warn_single_level_groups(design, group_vars, domain_mask, suffix = "")` in R/analysis-helpers.R.
- Safe: yes for the 7 identical copies and quantiles (`suffix`). Freqs only with care: adopting one wording changes the warning text and its snapshots. Fixing the 0-level text is a separate, visible change.

### A2. Group-cell build (13 lines)

- Copies (9, all the same hash): analysis-corr.R:get_corr:426, analysis-covariance.R:get_covariance:295, analysis-effective-n.R:get_effective_n:245, analysis-variance.R:get_variance:211. Speed files: analysis-freqs.R:276, analysis-means.R:214, analysis-quantiles.R:234, analysis-ratios.R:261, analysis-totals.R:252.
- Differences: none.
- Helper: `.group_cells_or_all(design, group_vars, domain_mask, na.rm)` returning `list(cells, combos, n_combos)`, in R/analysis-helpers.R. It can also call A1, because the two blocks sit next to each other in 8 of 9 functions.
- Safe: yes. get_t_test (analysis-t-test.R:282) builds its cells differently (0-cell case) and stays out.

### A3. groups_df assembly (12 lines)

- Copies (10): analysis-corr.R:get_corr:742 and :563 (wide path), analysis-covariance.R:get_covariance:599, analysis-effective-n.R:get_effective_n:323, analysis-variance.R:get_variance:435. Speed files: analysis-freqs.R:528, analysis-means.R:342, analysis-quantiles.R:414, analysis-ratios.R:491, analysis-totals.R:452.
- Differences: corr (both) and covariance do not have the `&& length(acc_grp_rows) > 0L` guard. effective-n passes `TRUE` for `label_values`.
- Helper: `.assemble_groups_df(rows, group_vars, design, label_values)` in R/analysis-helpers.R.
- Safe: yes for the 7 copies with the guard. Corr and covariance only with care: with 0 group cells they now call `rbind` on an empty list, and the guard would return `data.frame()` instead. Pin that case with a test first.

### A4. AAPOR small-cell warning (12 lines)

- Copies (9): analysis-corr.R:get_corr:518, analysis-covariance.R:get_covariance:537, analysis-effective-n.R:get_effective_n:301, analysis-variance.R:get_variance:399. Speed files: analysis-freqs.R:455, analysis-means.R:296, analysis-quantiles.R:340, analysis-ratios.R:455, analysis-totals.R:407.
- Differences: none in the rendered text. Covariance and effective-n split the `paste0()` at different points.
- Helper: `.warn_small_cells(small_cell_ns, min_cell_n)` in R/analysis-helpers.R.
- Safe: yes. The small-cell warnings in get_t_test (analysis-t-test.R:381) and .build_diffs_output (analysis-diffs-helpers.R:518) have different text and stay out.

### A5. Per-design dispatcher with nonprob fallback (25-55 lines)

- Copies (6): analysis-corr-helpers.R:.corr_vcov_pair:21, analysis-covariance-helpers.R:.covariance_pair_result:584, analysis-variance-helpers.R:.variance_cell:521. Speed files: analysis-means-helpers.R:.mean_cell:407, analysis-totals-helpers.R:.total_cell:364. Outside both scopes: R/glm.R:400. analysis-freqs-helpers.R:.freq_cell:381 has a different shape (it uses ctx flags).
- Differences: the argument list of each branch, the function name in the abort, and whether the abort has the "i" bullet (corr, means, totals and glm have it; variance and covariance do not).
- Helper: `.dispatch_by_design(design, fn_name, taylor, replicate, twophase, nonprob_srs, call)` taking four functions. It goes in R/utils.R if glm.R uses it, else R/analysis-helpers.R.
- Safe: only with care. Giving every copy the same abort text changes two error messages. The abort is reachable only by a `survey_base` subclass outside the four, so check coverage first. Each closure must keep passing `call = call`.

### A6. Score-cell early returns (8-10 lines, 16 blocks)

- Copies (8 functions, 2 blocks each): analysis-variance-helpers.R: .taylor_variance_cell:141, .replicate_variance_cell:222, .twophase_variance_cell:364, .nonprob_variance_cell:453. analysis-covariance-helpers.R: .covariance_pair_taylor:211, .covariance_pair_replicate:294, .covariance_pair_twophase:437, .covariance_pair_nonprob:517.
- Differences: the estimate field name (`variance` or `covariance`). Covariance adds `var_x` and `var_y`.
- Helper: `.score_cell_early(sc, est_name, extra = character(0))`, which returns the NaN list or `NULL`. It goes in R/analysis-helpers.R (2 files).
- Safe: yes.

### A7. SRS SE of the score (7 lines)

- Copies (4): analysis-variance-helpers.R: .taylor_variance_cell:177, .replicate_variance_cell:311, .twophase_variance_cell:410, .nonprob_variance_cell:490 (uses `score_sub`).
- Differences: the input vector name only. The `n_d >= 2L` test is dead in all four because the cells return earlier when `n_d < 2`.
- Helper: `.score_se_srs(score_active, n_d)` in R/analysis-variance-helpers.R.
- Safe: yes.

### A8. A variance cell is a covariance pair with x = y

- Copies: all of R/analysis-variance-helpers.R (score builder, 4 cells, dispatcher) and the matching functions in R/analysis-covariance-helpers.R. The two replicate per-replicate loops are 40 lines each (variance-helpers:248-306, covariance-helpers:321-386).
- Differences: with x = y, `.score_covariance()` uses the same active mask, Kish factor and snap thresholds as `.score_variance()`, because `(|ybar|+1)^2` equals `(|xbar|+1)(|ybar|+1)`. The code itself claims 1e-10 diagonal parity (covariance-helpers:132). The one real difference is `se_srs`: variance uses the SRS SE of the score, covariance uses the Goodnight formula.
- Helper: route `.variance_cell()` to `.covariance_pair_result(design, y, y, ...)`, rename the estimate field and recompute `se_srs` with A7. A narrower option keeps both files and shares one replicate core that takes the per-replicate statistic as a function.
- Safe: only with care. Results must be bit-identical on all four design classes and the deff column must not move. Measure before you switch.

### A9. Two-phase calibrated weights and scalar SE (5 + 8 lines)

- Copies (6): analysis-variance-helpers.R:.twophase_variance_cell:348/393, analysis-covariance-helpers.R:.covariance_pair_twophase:421/467. Speed files: analysis-means-helpers.R:.twophase_mean_cell:267/297, analysis-totals-helpers.R:.twophase_total_cell:218/252, analysis-freqs-helpers.R:222/250. Outside both scopes: R/variance-twophase.R:780/831.
- Differences: the influence vector and the `dropped` mask. Freqs takes `drop(v_raw)[1L, 1L]` where the others take `[1L]`.
- Helpers: `.twophase_cal_weights(design)` returning `list(subset, cal_wt)`, and `.twophase_scalar_se(infl_ph2, design, subset, dropped, call)`. Both go in R/variance-twophase.R (it already holds `.twophasevar()`).
- Safe: yes, except freqs, which is only with care because of its different indexing.

### A10. Replicate variance from design settings (7 lines, plus a 4-line NA gate)

- Copies of the `.svy_rep_var(..., scale = vars$scale, rscales = ..., mse = isTRUE(vars$mse))` call (8): analysis-covariance-helpers.R:376, analysis-variance-helpers.R:297, analysis-corr-latent.R:1589 and :1684 (the scale settings are read once at 1508-1511). Speed files: analysis-freqs-helpers.R:151, analysis-means-helpers.R:225, analysis-ratios-helpers.R:65, analysis-totals-helpers.R:178. Outside both scopes: R/variance-replicate.R:125.
- The `.nonprob_rep_na_warn()` gate is in 5 of these (covariance-helpers:362, variance-helpers:285, freqs-helpers:138, means-helpers:212, totals-helpers:165).
- Differences: the replicate vector, `coef`, and the early-return list after the gate.
- Helper: `.design_rep_var(design, thetas, coef, call)` in R/variance-replicate.R.
- Safe: yes.

### A11. Pair plan and display names in get_corr and get_covariance

- Copies (2 each):
  - Display names, 17 lines identical: analysis-corr.R:368, analysis-covariance.R:249.
  - Row expansion with `redundant` and `diagonal`, 15 lines: analysis-corr.R:603, analysis-covariance.R:334.
  - The var1/var2 fill and group-row repeat: corr:647-660 and 734-737, covariance:563-594.
  - Factor levels: corr:877, covariance:681.
- Differences: none in row order. Covariance keys pairs by `"i-j"` strings and corr by an index matrix, but both list (i, j) then (j, i) in the same order.
- Helpers: `.var_display_names(x_names, x_meta_list, label_vars)` and `.pair_rows(p, redundant, diagonal)` returning `list(row_i, row_j)`. Both go in R/analysis-helpers.R, or a new R/analysis-pairs-helpers.R.
- Safe: yes. Note that get_variance labels names with a third rule (analysis-variance.R:271): it does not test `nchar() > 0`. Do not fold that one in without a test.

### A12. Drop non-numeric columns with a warning (18 lines)

- Copies (2): analysis-corr.R:get_corr:326, analysis-covariance.R:get_covariance:207.
- Differences: warning class and message text (2 values).
- Helper: `.drop_non_numeric(x_names, data, msg, class)` in R/analysis-helpers.R.
- Safe: yes, if each caller passes its own message and class.

### A13. Resolve and coerce `by` in get_t_test and get_pairwise (35 lines)

- Copies (2, identical): analysis-t-test.R:get_t_test:237, analysis-t-test.R:get_pairwise:854. The x-not-found nocov abort is a third copy in get_diffs (analysis-diffs.R:244, 9 lines, without nocov).
- Differences: none.
- Helper: `.resolve_by_factor(design, by_name)` returning the updated design and `by_col`, in R/analysis-t-test.R.
- Safe: yes.

### A14. t-test column labels (34 lines)

- Copies (2): analysis-t-test.R:get_t_test:577, analysis-t-test.R:get_pairwise:1020.
- Differences: the two `p_value` labels only ("P-Value" or "P-Value (holm)").
- Helper: `.t_test_col_labels(result, design, by_name, group_vars, p_label)` in R/analysis-t-test.R.
- Safe: yes.

### A15. Design-type label switch and print header (7-18 lines)

- Copies (3): analysis-t-test.R:print.survey_t_test:660, analysis-t-test.R:print.survey_pairwise:1086, analysis-meta.R:print.survey_diffs:141. A fourth variant is R/glm-anova.R:.anova_design_label:655 (adds `srs` and the replicate type).
- Differences: none in the switch. The two t-test prints also share the `n_fmt`/`x_label` lines (18 lines).
- Helper: `.design_type_label(design_type)` in R/analysis-helpers.R. The glm-anova version could call it and add its two cases.
- Safe: yes.

### A16. A copy of `.apply_decimals()` written inline (4 lines)

- Copies (2): analysis-t-test.R:get_t_test:559, analysis-t-test.R:get_pairwise:1003. `.apply_decimals()` (analysis-helpers.R:749) is the same loop plus meta and class restore.
- Differences: none that change output (no `.meta` is attached yet at that point).
- Helper: call `.apply_decimals()`.
- Safe: yes.

### A17. Column-label attach loop (10-55 lines)

- Copies (5): analysis-variance.R:.attach_variance_labels:552, analysis-covariance-helpers.R:.attach_covariance_labels:703, analysis-diffs.R:get_diffs:590, analysis-t-test.R:get_t_test:603, analysis-t-test.R:get_pairwise:1046. The two `.attach_*_labels` functions are whole-function copies (55 lines each) that differ only in the label map.
- Differences: the label map. The group-variable fallback differs: variance and covariance try the metadata label, then the column `label` attribute, then the name. diffs and t-test skip the attribute step. diffs also labels the treats column.
- Helper: `.attach_col_labels(result, lbl_map, group_vars, design)` in R/analysis-helpers.R. It saves and restores `.meta` and class, as `.apply_decimals()` does.
- Safe: yes for variance and covariance. diffs and t-test only with care: they would gain the attribute fallback, which changes a label only when a group column has an attribute label and no metadata label.

### A18. Latent rho fit with `tryCatch` (24 lines)

- Copies (3): analysis-corr-latent.R:.corr_replicate_variance_latent:1519, :1605, :1650. A fourth, polyserial only, is at .corr_numerical_influence:1379.
- Differences: the weight vector, and `refit` (FALSE in the full unit-weight fit at 1605).
- Helper: `.corr_latent_rho_z(method, vec_a, vec_b, w, active_lgl, refit, call)` returning `atanh(rho)` or `NA`, in R/analysis-corr-latent.R.
- Safe: yes.

### A19. Repeated latent warnings (12-16 lines)

- Copies: the zero-count-level warning 3 times (analysis-corr-latent.R:.corr_latent_pair:1956, :1971, :1987). The unordered-factor warning 2 times (:1829, :1846).
- Differences: the variable name only.
- Helpers: `.warn_zero_count_levels(var, dropped)` and `.warn_unordered_factor(nm)` in R/analysis-corr-latent.R.
- Safe: yes.

### A20. `pval_adj` validation (15 lines)

- Copies (2): analysis-diffs.R:get_diffs:321, analysis-t-test.R:get_pairwise:820.
- Differences: diffs accepts `NULL`. Pairwise adds a "Got {pval_adj}" bullet.
- Helper: `.validate_pval_adj(pval_adj, allow_null)` in R/analysis-helpers.R.
- Safe: only with care. One message for both changes the get_diffs error text and its snapshot.

### A21. Treatment-level row mask in .build_diffs_output (10 lines)

- Copies (2): analysis-diffs-helpers.R:.build_diffs_output:384 (reference row) and :455 (treatment rows). The preds_df reference-mean lookup is also written twice (:403, :608, 8-11 lines).
- Differences: the level (`ref_level` or `lvl`).
- Helper: `.diffs_level_mask(design, treats_name, level, group_names, gc, used_rows)` in R/analysis-diffs-helpers.R.
- Safe: yes.

### A22. Pair warning dedup loops in get_covariance (22 lines)

- Copies (2): analysis-covariance.R:get_covariance:491 and :513.
- Differences: message text and class.
- Helper: `.warn_each_pair(pairs, msg, class)`, which runs `unique()` on the pairs first. It goes in R/analysis-covariance.R.
- Safe: yes.

### A23. Empty-matrix return in confint.survey_result (7 lines)

- Copies (3): analysis-methods-coef-vcov.R:confint.survey_result:709, :739, :772.
- Differences: none.
- Helper: `.empty_confint(col_nms)` in R/analysis-methods-coef-vcov.R. Better still, move all of `parm` resolution into `.confint_resolve_parm(parm, cf)`, which returns an empty index and lets one exit build the matrix.
- Safe: yes.

### Checked and not reported

- Collection dispatch at the top of each `get_*()` (11 lines each): this is already one helper call, and the argument list differs in every function.
- `.check_unsupported_class()` plus `.validate_shared_args()`: these are already helpers. Their order differs in get_diffs.
- The Taylor SE buffer push and flush in get_variance (349-366) and get_covariance (442-487): 2 copies, but the covariance copy carries a two-part locator, so a shared helper would need a mode. Leave it.
- The `is_taylor_like` df override in get_corr (857) and get_quantiles: 2 copies of 8 lines that differ in the df source. Under the threshold.
