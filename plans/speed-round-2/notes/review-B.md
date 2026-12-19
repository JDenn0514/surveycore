# Review B: glm, anova, calibration, collection, variance files

Worktree: `fix-anova-domain-divisor-09ca23` at `77e77ccf`. Read only; no R run.
Copy counts come from Grep on one distinctive line per finding.

## Triage

CCN > 20 first (each gets a verdict). The rows below the line are functions I read anyway.

| file:line | function | CCN | verdict | reason |
|---|---|---|---|---|
| R/glm.R:983 | survey_glm | 65 | Simplify: extract function | One body does six jobs in a row (formula resolution and checks at 1026-1171, domain, weight checks, `na.fail` scan at 1249-1280, fit and post-fit checks, row bookkeeping at 1364-1393); each step has its own `# Step` banner and becomes one helper, such as `.glm_resolve_formula()` and `.glm_used_rows()`. The two `.glm_vcov_dispatch()` calls at 1401-1420 differ only in the `withCallingHandlers()` wrapper and can share one call. |
| R/glm-anova.R:700 | .get_anova_single | 64 | Simplify: extract function | Validation (714-827), the result tibble and its labels (851-967) and the `.meta` build (969-1073) are three jobs; the design-type `if` chain (970-989) is a copy of B7, and the family/link block is written twice (998-1007, 1032-1041; see B8). |
| R/glm-clean.R:360 | clean | 41 | Simplify: extract function | The six-way `if` chain on `term_type` (501-537) maps a type to `(variable, var_label, label)` and fits one helper `.glm_coef_labels()`; the row-list-to-tibble block (570-597) is a second job. |
| R/variance-taylor.R:123 | .svy_onestage | 39 | Leave it | This is a vectorised variance algorithm: the `use_loop` guards (140-145, 167) and the five `lonely.psu` rules (209-231) are each a real case. One small fix: the two identical `.svy_onestage_loop()` calls (147-156, 168-177) can share one local closure. |
| R/glm.R:453 | .glm_replicate_vcov | 29 | Simplify: extract function | The refit loop body (517-552, the WLS path or `glm.fit()` with a convergence warning) becomes `.glm_refit_one()`. The fit-row block (466-474) is B18, and the final accumulation (555-564) is a copy of `.svy_rep_vcov()` (B5). |
| R/calibration.R:302 | .validate_calibration_arg | 24 | Leave it | Five separate input rules, each with its own error class. The `&&` chain in `is_valid` (360-363) inflates the count and is already a named predicate. Small fix: line 362 repeats the key literal in place of `.caldata_keys`. |
| R/survey-collection.R:990 | .warn_on_meta_divergence | 24 | Simplify: named predicate | Nesting 5 comes from a hand loop with `break` (1015-1020) that asks "do all values equal the first". Write it as `.values_diverge(vals)` with `vapply(vals[-1], identical, logical(1), vals[[1]])`, then use `any()` over `fields`. That cuts the depth to 2. |
| R/glm-anova.R:146 | .reg_term_test | 21 | Simplify: extract function | The Wald branch (229-247) and the LRT branch (248-408) are two tests in one body. Split them into `.wald_term_test()` and `.lrt_term_test()`, and fold the two scaled-deviance `tryCatch` copies (281-324) into one helper (B9). |
| --- | | | | |
| R/glm-anova-dispatch.R:111 | get_anova | 20 | The metric misleads | Three type checks, then three flat branches that each make one call with an early return. |
| R/glm-clean.R:166 | .glm_n_obs_for | 18 | The metric misleads | A flat chain of early returns on `term_type`. The interaction `mapply` is the only depth. |
| R/glm-clean.R:226 | .build_glm_meta | 18 | Simplify: group arguments | It is internal and takes 8 arguments. `mf`, `mm` and `tt` all come from `model@fit_`, so it can compute them itself. Lines 249-252 repeat `.glm_var_label_for()` from the same file. |
| R/glm-anova-dispatch.R:236 | .anova_dispatch_list | 17 | Simplify: group arguments | Seven options pass through to three `.get_anova_single()` calls (297, 327, 345) unchanged. Pass them as one list. The k == 2 call is the chain loop with one pair. |
| R/glm-methods.R:523 | confint.survey_glm_fit | 17 | The metric misleads | The count comes from one five-term `conf_level` check (B19). The rest is a straight line. |
| R/variance-replicate.R:201 | .vcov_pair_replicate | 16 | Simplify: extract function | The pair-moment block is B3. The two NA-sigma early returns (281-300) have the same body and merge with `||`. |
| R/variance-taylor.R:22 | .svy_onestrat | 16 | Leave it | Vendored `survey:::onestrat` with `nocov` notes; a `switch` over the lonely-PSU options. |
| R/survey-collection.R:759 | .dispatch_over_collection | 14 | Simplify: extract function | The two `bind_rows` handlers (907-934) are identical (B13). The `.id` collision block (874-899) can become a helper. |
| R/survey-collection.R:369 | add_survey | 12 | Simplify | The ungrouped branch (410-433) repeats `.propagate_or_match()` (B12). |

## DRY findings

20 findings. B1, B2, B3 and B15 save the most lines; B4, B8, B12 and B13 are the cheapest safe wins.

### B1. Design-class routing with the nonprob replicate/SRS split
- Copies (the same five-way `if` chain, the same nonprob `.nonprob_has_repweights()` / `.warn_nonprob_srs_fallback()` split, and the "Unsupported design class" abort):
  - R/glm.R:.glm_vcov_dispatch:400-433
  - R/analysis-means-helpers.R:.mean_cell:~420-460
  - R/analysis-totals-helpers.R:.total_cell:~380-410
  - R/analysis-corr-helpers.R:.corr_vcov_pair:~10-60
  - R/analysis-covariance-helpers.R:.covariance_pair_result:~610-640
  - R/analysis-variance-helpers.R:.variance_cell:~530-550
  - R/analysis-freqs-helpers.R:.freq_cell:~390-410
  - the abort alone: R/analysis-corr-latent.R:.corr_latent_pair:2071
- Grep counts: 8 `Unsupported design class` sites and 7 `.warn_nonprob_srs_fallback()` call sites.
- What differs: the four cell functions called and their argument lists; the function name in the abort, with `"in GLM."` in glm.R; and the glm Taylor branch, which runs score, then calibration, then sandwich inline.
- Helper: `.route_by_design(design, taylor, replicate, twophase, srs, fn_name, call)`. Each route is a zero-argument closure. The nonprob split and the abort live inside. File: R/utils.R.
- Safe: only with care.
  - The abort text differs per site, so snapshots move unless `fn_name` keeps each wording. glm's "in GLM." differs from the rest.
  - The warning must still fire before the SRS cell runs.
  - It overlaps with the analysis reviewer's files; agree on it there.

### B2. Two-phase calibrated weight `w_ph1 / pi2`
- Copies (`subset` column, phase-1 weight, `.compute_phase2_probs()`, divide):
  - R/glm.R:.get_glm_weights:219-226
  - R/variance-twophase.R:.vcov_pair_twophase:775-781
  - R/analysis-means-helpers.R:.twophase_mean_cell:272-273
  - R/analysis-totals-helpers.R:.twophase_total_cell:223-224
  - R/analysis-freqs-helpers.R:.twophase_freq_cell:222-223
  - R/analysis-variance-helpers.R:.twophase_variance_cell:353-354
  - R/analysis-covariance-helpers.R:.covariance_pair_twophase:426-427
  - R/analysis-effective-n.R:.get_analysis_weights:20-22
  - R/analysis-quantiles-helpers.R:.get_quantile_weights:76-78
- Grep count: 10 call sites of `.compute_phase2_probs(`. Nine compute `w / pi2`; the tenth (.twophase_full_var) uses `pi2` alone.
- What differs: glm sets the non-phase-2 rows to 0. The others leave `w / 1` there, because `pi2` is 1 on those rows.
- Helper: `.twophase_cal_weights(design)`, which returns the full-length `w_ph1 / pi2`. `.get_glm_weights()` calls it and then zeroes `!subset`. File: R/utils.R.
- Safe: yes. It is a pure function with the same arithmetic.

### B3. Pair-moment block in the three `.vcov_pair_*()` functions
- Copies (pair mask, `n_d`, `W_d`, the all-NA early return, `x_safe`/`y_safe`, `xbar`/`ybar`, `cx`/`cy`, `a`/`b`/`c`), about 30 lines each:
  - R/variance-taylor.R:.vcov_pair_taylor:611-646
  - R/variance-replicate.R:.vcov_pair_replicate:208-239
  - R/variance-twophase.R:.vcov_pair_twophase:797-828
- Grep: 3 hits on `n_d < 2L || W_d <= 0`. The all-NA `list(a = , b = , c = , sigma = NA 3x3, n, n_weighted)` literal appears 5 times: once in each function above, plus twice more in .vcov_pair_replicate at 281-300.
- What differs: one value, the weight vector. Taylor and replicate use `w`; two-phase uses `cal_ph2`, on the phase-2 rows only. R/analysis-corr-helpers.R:.vcov_pair_calibrated:~105-120 is a related fourth form that subsets the rows in place of masking them.
- Helpers, both in R/utils.R:
  - `.pair_moments(x, y, w, domain, na.rm)`, which returns the mask, `n`, `W`, `cx`, `cy`, `a`, `b`, `c`;
  - `.pair_result(a, b, c, sigma, n, W)`.
- Safe: yes. The arithmetic and its order are unchanged.

### B4. Polarization-identity covariance written twice
- Copies:
  - R/glm.R:.twophase_var_score_matrix:332-374 (p x p, in a loop)
  - R/variance-twophase.R:.vcov_pair_twophase:841-878 (3 x 3, unrolled into 6 `.twophasevar()` calls and 3 differences)
- What differs: nothing but the size. `.vcov_pair_twophase()` equals `.twophase_var_score_matrix(cbind(infl_a, infl_b, infl_c), design, dropped, call = call)`. Both read `lonely.psu` from the same option, and both return a matrix with no dimnames.
- Helper: the existing `.twophase_var_score_matrix()`. It would then be used in two files, so the project rule moves it to R/utils.R.
- Safe: yes. The calls and the arithmetic are the same, in the same order. About 35 lines go.

### B5. Replicate covariance re-implemented in the GLM path
- Copies:
  - R/glm.R:.glm_replicate_vcov:555-564 (center on `colMeans` over OK rows with `rscales > 0`, then `scale * sum rscales * outer(d, d)`)
  - R/variance-replicate.R:.svy_rep_vcov:68-82 (the same formula)
- What differs: NA handling. glm drops whole replicate rows from the center, and one NA coefficient makes the whole sigma NA. `.svy_rep_vcov()` drops cell by cell and puts 0 for an NA. The summation order differs too: a loop of `outer()` against one `crossprod`.
- Helper: call `.svy_rep_vcov(rep_coefs, scale, rscales, mse, coef_0)`.
- Safe: only with care. An aliased replicate coefficient (WLS path, `NA`) gives a different sigma, and the last bits of the SE can move. The oracle tests in test-variance-replicate.R and the glm tests decide whether that is acceptable.

### B6. Default `rscales`
- Copies of `if (!is.null(vars$rscales)) vars$rscales else rep(1L, n)`, 10 in all:
  - R/glm.R:.glm_replicate_vcov:462 (writes `1.0`)
  - R/variance-replicate.R:.replicate_estimate:128
  - R/variance-replicate.R:.vcov_pair_replicate:261
  - R/analysis-corr-latent.R:.corr_replicate_variance_latent:1509
  - R/analysis-covariance-helpers.R:.covariance_pair_replicate:379
  - R/analysis-freqs-helpers.R:.replicate_freq_cell:154
  - R/analysis-means-helpers.R:.replicate_mean_cell:228
  - R/analysis-ratios-helpers.R:.replicate_ratio_cell:68
  - R/analysis-totals-helpers.R:.replicate_total_cell:181
  - R/analysis-variance-helpers.R:.replicate_variance_cell:300
- What differs: `1L` against `1.0` in glm.R. The product with a double is the same.
- Helper: `.rep_rscales(vars, n_rep)`. File: R/utils.R.
- Safe: yes.

### B7. Design-type string and display label
- Type-string copies, an `if` chain of four `S7_inherits()` tests:
  - R/analysis-helpers.R:.build_meta:445-460
  - R/glm-methods.R:.glm_design_type_string:45-57
  - R/glm-anova.R:.get_anova_single:970-989
- Display-label copies:
  - R/glm-methods.R:.glm_design_type_label:23-36 (the same chain again)
  - R/glm-anova.R:.anova_design_label:656-670
  - R/analysis-meta.R:print.survey_diffs:141-148
  - R/analysis-t-test.R:print.survey_t_test:661-668
  - R/analysis-t-test.R:print.survey_pairwise:~1087-1094
- Grep: 5 hits on `"Taylor series"` as a value.
- What differs:
  - The fallback: `.build_meta()` aborts, glm returns `"unknown"` / `"Unknown"`, and the prints echo the raw value.
  - Anova adds `"srs"` (Taylor with no ids or strata) and a replicate-type suffix.
- Helpers, both in R/utils.R:
  - `.design_type_string(design)`;
  - a named-vector lookup `.design_type_labels[type]`.
  - `.glm_design_type_label()` then becomes the lookup on the string. Anova keeps its `srs` and suffix step on top.
- Safe: only with care. The fallback differs, but no reachable design hits it, because every design is one of the four classes. Keep the anova `srs` rule outside the shared helper.

### B8. Fit summary list and family rebuild in the anova code
- Copies of the `(formula, family, link, n_obs, coefficients)` list with the `inherits(@family, "family")` branches:
  - R/glm-anova.R:.get_anova_single:998-1015 (model)
  - R/glm-anova.R:.get_anova_single:1032-1048 (model2)
  - R/glm-anova-dispatch.R:.anova_dispatch_list:390-407
  - Grep: 6 `inherits(... @family, "family")` hits for names and links.
- Family-object rebuild, `do.call(stats::family, list(...$family, link = ...))`:
  - R/glm-anova.R:.refit_drop_terms:68-75
  - R/glm-anova.R:.reg_term_test:285-292
  - R/glm-anova.R:.reg_term_test:307-314
- What differs: only the fit object. Both branches of each `inherits()` test return `@family$family`, so the test does nothing.
- Helpers: `.anova_fit_summary(fit)` (used in 2 files, so R/utils.R) and `.glm_family_object(fit)` (R/glm-anova.R).
- Safe: yes.

### B9. LRT scaled deviance, twice inside `.reg_term_test()`
- Copies:
  - R/glm-anova.R:.reg_term_test:281-302 (full fit)
  - R/glm-anova.R:.reg_term_test:303-324 (reduced fit); about 20 lines each
- What differs: the fit (`model` or `reduced`), the weights (`w_full` or `w_red`) and the fallback deviance. Both fallbacks use the full model's `fit_scale`.
- Helper: `.lrt_scaled_deviance(fit, w, w_mean, fallback)`. File: R/glm-anova.R.
- Safe: yes.

### B10. Anova guards repeated across the sequential and comparison paths
- Copies of the `surveycore_error_n_mismatch` row-identity check:
  - R/glm-anova.R:.reg_term_test:253-265
  - R/glm-anova.R:.anova_compare:581-593
  - In comparison mode with LRT, both run on the same pair.
- Copies of the `surveycore_error_lrt_requires_fit_object` abort:
  - R/glm-anova.R:.anova_compare:568-578
  - R/glm-anova.R:.get_anova_single:763-777
- What differs: the `"i"` bullet text in each pair, and the `"v"` text in the second pair.
- Helper: `.check_same_fit_rows(full, reduced, hint, call)`. File: R/glm-anova.R.
- Safe: yes, if `hint` keeps each wording. Dropping the second check in the comparison LRT path changes no output, because the first check would already have aborted.

### B11. Collection guards
- `surveycore_error_collection_not_supported_by_fn`: 2 identical copies of 12 lines; only `fn_name` differs.
  - R/glm.R:survey_glm:996-1008
  - R/glm-anova-dispatch.R:get_anova:125-137
- `surveycore_error_not_survey_collection`: 4 copies of about 10 lines; only the argument name differs.
  - R/survey-collection.R:add_survey:370-380
  - R/survey-collection.R:remove_survey:497-507
  - R/survey-collection.R:set_collection_id:583-593
  - R/survey-collection.R:set_collection_if_missing_var:640-650
- Helpers: `.abort_collection_unsupported(fn_name, call)` (R/utils.R) and `.check_collection_arg(x, arg, call)` (R/survey-collection.R).
- Safe: only with care. Pass `call = rlang::caller_env()`, so the error still names the user's function. The snapshot tests show the call.

### B12. `add_survey()` repeats `.propagate_or_match()`
- Copies of the same abort, word for word (x, i and v bullets, the same class):
  - R/survey-collection.R:add_survey:410-433 (the ungrouped branch)
  - R/survey-collection.R:.propagate_or_match:189-207
- What differs: nothing. With an empty collection group, `.propagate_or_match()` returns the empty target for an empty candidate and aborts for a non-empty one. That is the same behaviour.
- Fix: delete the `if` branch and keep only the loop at 437-446.
- Safe: yes. The only effect is that an ungrouped member's `@groups` is written as the collection's `character(0)`, which it already holds.

### B13. Duplicate `bind_rows` error handlers
- Copies:
  - R/survey-collection.R:.dispatch_over_collection:907-920
  - R/survey-collection.R:.dispatch_over_collection:921-934 (identical bodies)
- What differs: nothing. `vctrs_error_incompatible_type` inherits from `vctrs_error`, so the second handler catches both.
- Fix: keep the `vctrs_error` handler only.
- Safe: yes.

### B14. Calibration df-reduction warning
- Copies, `df_final <- df_design - .get_calibration_df_reduction()` with the same 15-line `cli_warn()`:
  - R/variance-taylor.R:.taylor_mean:483-499
  - R/variance-taylor.R:.taylor_total:537-553
  - R/analysis-means-helpers.R:.taylor_mean_cell:123-138
- Grep: 3 hits on `zero_df_after_calibration`.
- What differs: nothing inside the block.
- Helper: `.calibrated_df(df_design, design)`. File: R/utils.R.
- Safe: yes. If B15 removes the two variance-taylor copies, the helper is not needed.

### B15. Unused variance helpers that copy the analysis cells
- `.taylor_build_inputs()`, `.taylor_mean()` and `.taylor_total()`:
  - Location: R/variance-taylor.R:412-561, about 150 lines.
  - `.taylor_mean()` and `.taylor_total()` are near copies of each other, about 45 lines each.
- `.replicate_estimate()`, `.replicate_mean()` and `.replicate_total()`:
  - Location: R/variance-replicate.R:98-180.
- Callers: Grep finds no call to these six functions anywhere in R/, apart from their own internal calls. Only tests call them:
  - test-variance-taylor.R
  - test-variance-taylor-onestage.R
  - test-variance-replicate.R
- The analysis functions use the `*_cell()` helpers in R/analysis-*-helpers.R instead.
- Fix: delete them and their direct tests. Or, if they are kept as test oracles, say so in a comment.
- Safe: yes for output and API, because they are internal and unexported. Some test blocks are deleted or moved, and coverage changes because those lines go.

### B16. Two-phase unit keys
- The default `strata <- if (!is.null(v$strata)) as.character(data[[v$strata]]) else rep("1", n)`, 4 copies:
  - R/variance-twophase.R:.twophase_phase1_var:143-147
  - R/variance-twophase.R:.twophase_same_scale:528-532
  - R/variance-twophase.R:.twophase_full_var:581-585
  - R/variance-twophase.R:.phase2_units:716-720
- R/variance-twophase.R:.twophase_full_var:580-591 is `.phase2_units()` run on the phase-1 variables.
- R/variance-twophase.R:.twophase_phase2_var builds the strata and PSU columns with defaults twice: over the phase-2 rows (413-424) and over all rows (455-464).
- Helper: `.phase_units(data, phase_vars)`, which returns `list(strata, psu)`. `.phase2_units(design)` then wraps it. File: R/variance-twophase.R.
- Safe: yes.

### B17. Clamped residual df `max(1, degf - (p - 1))`
- Copies:
  - R/utils.R:.glm_confint:168
  - R/glm-clean.R:clean:441
  - R/glm-methods.R:summary.survey_glm_fit:198
  - R/glm-methods.R:df.residual.survey_glm_fit:626
  - R/analysis-diffs-helpers.R:.extract_me_estimates:151
  - The unclamped form appears at R/glm-anova.R:213, 598, 782 and R/glm.R:746.
- Helper: `.glm_resid_df(fit)`, or call `stats::df.residual(fit)`. File: R/utils.R.
- Safe: yes. The value is small, but each copy is one place where the df rule could drift from the others.

### B18. GLM fit-row resolution
- Copies of `row_mask` NULL means all rows, then filter by `domain_mask`:
  - R/glm.R:.glm_score:174-178
  - R/glm.R:.glm_replicate_vcov:466-474
  - R/glm.R:.glm_calibrated_vcov:638-641
- What differs: `.glm_score()` zeroes the out-of-domain rows afterwards and does not filter them. Note: `survey_glm()` passes a `domain_mask` that is TRUE exactly on `row_mask`, so the domain filter in the two vcov helpers changes nothing today.
- Helper: `.glm_fit_rows(row_mask, domain_mask, n)`. File: R/glm.R.
- Safe: yes.

### B19. Confidence-level check
- Copies:
  - R/glm-clean.R:clean:385-399
  - R/glm-methods.R:confint.survey_glm_fit:524-540
  - R/analysis-methods-coef-vcov.R:confint.survey_result:604-625 (two blocks)
  - R/analysis-helpers.R:.validate_shared_args:~660-675
- Grep: 5 `surveycore_error_invalid_conf_level` aborts.
- What differs: the wording ("in (0, 1)" against "strictly between 0 and 1"), whether an `"i"` bullet is present, the `is.na` term, and the argument name.
- Helper: `.check_conf_level(x, arg = rlang::caller_arg(x), call)`. File: R/utils.R.
- Safe: only with care. Choosing one wording changes the snapshots of at least two sites. The error class stays the same.

### B20. Lonely-PSU aborts
- Copies of "Stratum ... has only one PSU at stage ..." with `surveycore_error_lonely_psu`:
  - R/variance-taylor.R:.svy_onestrat:82-86
  - R/variance-taylor.R:.svy_onestage:220-224
  - R/variance-twophase.R:.twophase_lonely_phase1:371-374
- The unknown-option abort: R/variance-taylor.R:87-91 and R/variance-twophase.R:375-378.
- What differs: the two-phase copies pass no `call =`.
- Helpers: `.abort_lonely_psu(stratum, stage, call)` and `.abort_lonely_psu_option(value, call)`. File: R/utils.R.
- Safe: only with care. The two-phase error would gain a call line. These are small, 5-line copies, so the gain is low.

### Considered, not recommended
- R/calibration.R:as_caldata:115-178. The `base_weights` and `g_weights` checks are two pairs of about 15 lines, but they differ in class, the `"i"` text, the `"v"` text and the count clause. A shared helper would need four parameters, which is no gain.
- R/glm-clean.R:.glm_interaction_label:131-149 and .glm_n_obs_for:186-203. Both split the term and the coefficient on `:` and match levels, but each branch returns a different thing: a label against a mask. A shared helper needs a mode flag.
