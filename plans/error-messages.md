# surveycore Canonical Error Message Table

**Version:** 1.0
**Created:** February 2025
**Status:** Authoritative — spec prose and plan templates must match this table exactly.

**Phase 1 rows:** 43–64 (analysis functions)
**Phase 2 rows:** 65–87 (survey GLM — 19 new + 2 reused from Phase 1)
**get_diffs() rows:** 92–100 (9 new)

---

## Purpose

This file is the single source of truth for all error and warning messages in
surveycore Phase 0. Tests that use `expect_snapshot(error = TRUE)` are testing
against the messages defined here.

**Rules:**
- All `cli_abort()` calls must have an error `class` argument (typed errors)
- Error class format: `"surveycore_error_<snake_case_condition>"`
- Warning class format: `"surveycore_warning_<snake_case_condition>"`
- Message templates use cli inline markup: `{.arg}`, `{.field}`, `{.fn}`, `{.val}`, `{.cls}`

---

## Error Case Table

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| 1 | `as_survey()` | `data` is not a data frame | ERROR | `surveycore_error_not_data_frame` | `"{.arg data} must be a data frame, not {.cls {class(data)}}"` |
| 2 | `as_survey()` | `data` has 0 rows | ERROR | `surveycore_error_empty_data` | `"{.arg data} must have at least one row"` Note: Also thrown by the S7 validators of `survey_taylor`, `survey_replicate`, `survey_twophase` and `survey_nonprob` on construction and on every `@data <-` write (issue #248), through the shared helper `.validate_not_empty()`. |
| 3 | `as_survey()` | `data` has duplicate column names | ERROR | `surveycore_error_duplicate_names` | `"Column names in {.arg data} must be unique. Duplicates: {.field {dupes}}"` |
| 4 | `as_survey()` | `data` has 1 row | ERROR | `surveycore_error_single_row` | `"{.arg data} has only 1 row. A survey design requires at least 2 observations."` Note: Also thrown by the four design-class S7 validators on every `@data <-` write (issue #248), through `.validate_not_single_row()`. For `survey_twophase` the count is `nrow(@data)`, the full phase 1 sample; the phase 2 subset is not row-counted. |
| 5 | `as_survey()` | *Retired by issue #519.* Both `probs` and `weights` are now refused whatever their values, with row 56's class | — | ~~`surveycore_error_probs_weights_conflict`~~ | — |
| 6 | `as_survey()` | *Retired by issue #519.* A consistent pair no longer builds; see row 56 | — | ~~`surveycore_inform_probs_weights_consistent`~~ | — |
| 7 | `as_survey()` | No weights, probs, or ids (SRS) | WARN | `surveycore_warning_srs_no_weights` | `"No weights or population size provided. Treating as equal-probability SRS with unknown population size. Valid: means, proportions, correlations. Invalid: population totals."` |
| 8 | `as_survey()` | `weights` selects 0 columns | ERROR | `surveycore_error_weights_not_found` | `"{.arg weights} matched no columns in {.arg data}"` |
| 9 | `as_survey()` | `weights` selects >1 column | ERROR | `surveycore_error_weights_multiple` | `"{.arg weights} must select exactly one column, not {length(weights_cols)}"` |
| 10 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` via `.validate_weights()` | `weights` has no non-NA value, or every non-NA value is zero | ERROR | `surveycore_error_weights_all_zero` | `"x" = "All values in weight column {.field {weights_var}} are zero or missing.", "i" = "No valid (non-NA, positive) weights found.", "v" = "Check {.field {weights_var}} for data issues or supply a different column."` Note: Also thrown by the `survey_nonprob` S7 validator, with its own messages, in two places: when the weight column has no non-NA value (`"x" = "Weight column {.field {weights_var}} has no non-NA values."`), and at condition 4b when no non-NA weight is positive (`"x" = "Weight column {.field {weights_var}} has no positive values."`). That validator refuses only an all-zero column, while `.validate_weights()` refuses any zero; the difference is deliberate (see row 33). |
| 11 | `as_survey()` | `strata` selects 0 columns | ERROR | `surveycore_error_strata_not_found` | `"{.arg strata} matched no columns in {.arg data}"` |
| 11b | `as_survey()` | `strata` selects >1 column | ERROR | `surveycore_error_strata_multiple` | `"{.arg strata} must select exactly one column, not {length(strata_cols)}"` |
| 12 | `as_survey()` | `strata` resolves to 1 unique value | WARN | `surveycore_warning_single_stratum` | `"{.arg strata} ({.field {strata_var}}) has only 1 unique value — stratification has no effect"` |
| 13 | `as_survey()` (not `as_survey_replicate()` since RF-1) | `fpc` selects 0 columns | ERROR | `surveycore_error_fpc_not_found` | `"{.arg fpc} matched no columns in {.arg data}"` |
| 13b | `as_survey()` (not `as_survey_replicate()` since RF-1) | `fpc` selects >1 column | ERROR | `surveycore_error_fpc_multiple` | `"{.arg fpc} must select exactly one column, not {length(fpc_cols)}"` |
| 14 | `as_survey()` | `fpc` column contains `NA` | ERROR | `surveycore_error_fpc_na` | `"{.arg fpc} column {.field {fpc_var}} contains {sum(is.na(fpc_col))} NA value(s). FPC must be fully observed."` |
| 15 | `as_survey()` | `nest = TRUE` with no `strata` | ERROR | `surveycore_error_nest_without_strata` | `"{.arg nest = TRUE} requires {.arg strata} to be specified"` |
| 16 | `as_survey_replicate()` | `repweights` selects 0 columns | ERROR | `surveycore_error_repweights_empty` | `"{.arg repweights} must select at least one column"` |
| 17 | `as_survey_replicate()` | `scale`/`rscales` length mismatch | ERROR | `surveycore_error_rscales_length` | `"Length of {.arg rscales} ({length(rscales)}) must equal number of replicate weights ({n_rep})"` |
| 18 | `as_survey_replicate()` | `type` not in valid set | ERROR | `surveycore_error_type_invalid` | See row CR-12. Until issue #524 `match.arg()` raised an untyped error here. |
| 19 | `as_survey_twophase()` | `phase1` is not a survey design object | ERROR | `surveycore_error_phase1_class` | `"x" = "{.arg phase1} must be a survey design object ({.cls survey_base}), not {.cls {class(phase1)[[1L]]}}.", "i" = "Create it first with {.fn as_survey}."` |
| 20 | `as_survey_twophase()` | `subset` not provided (missing) | ERROR | `surveycore_error_subset_missing` | `"{.arg subset} is required: a logical column indicating Phase 2 membership"` |
| 21 | `as_survey_twophase()` | `subset` selects >1 column | ERROR | `surveycore_error_subset_multiple` | `"{.arg subset} must select exactly one column, not {length(subset_cols)}"` |
| 22 | `as_survey_twophase()` | `subset` column is not logical | ERROR | `surveycore_error_subset_not_logical` | `"{.arg subset} column {.field {subset_var}} must be logical, not {.cls {class(data[[subset_var]])}}"` |
| 23 | `as_survey_twophase()` | `subset` is all TRUE or all FALSE (among non-NA) | ERROR | `surveycore_error_subset_degenerate` | `"{.arg subset} column {.field {subset_var}} must contain both TRUE and FALSE values (non-NA). Found {n_true} TRUE and {n_false} FALSE (non-NA) value(s)."` |
| 23b | `as_survey_twophase()` | `subset` column contains NA values | ERROR | `surveycore_error_subset_na` | `"x" = "{.arg subset} column {.field {subset_var}} contains {n_na} NA value(s).", "i" = "The phase 2 membership indicator must be fully observed for all phase 1 units.", "v" = "Remove rows with missing {.arg subset} values before calling {.fn as_survey_twophase}."` |
| 24 | `as_survey_twophase()` | *Retired by issue #330.* `method = "simple"` is `method = "approx"`, as in `survey::twophase()`, so the variance no longer ignores the Phase 1 clusters and the warning no longer fires | — | ~~`surveycore_warning_simple_clustered`~~ | — |
| 26 | `as_survey_twophase()` (validator) | *Retired by issue #516.* `.validate_phase2_fpc_strata()` and `.validate_probs2()` refuse an `NA` in every phase 2 column on a phase 2 row (rows TP-4, TP-6, TP-7, CR-6), so no phase 2 column can be all `NA` there and the warning no longer fires | — | ~~`surveycore_warning_phase2_all_na`~~ | — |
| 27 | `set_var_label()` | Variable not found in data | ERROR | `surveycore_error_var_not_found` | `"Variable {.field {var_name}} not found in {.arg x}. Available: {.field {names(x@data)}}"` |
| 28 | `set_variable_labels()` | One or more variables not found | ERROR | `surveycore_error_vars_not_found` | `"Variable(s) not found in {.arg x}: {.field {missing}}"` |
| 29 | `set_val_labels()` | `labels` is not a named vector | ERROR | `surveycore_error_labels_unnamed` | `"{.arg labels} must be a fully named vector. All elements must have names."` |
| 30 | `set_val_labels()` | Some data values lack a label | WARN | `surveycore_warning_missing_labels` | `"Not all values of {.field {var_name}} are labeled. Unlabeled values: {.val {missing}}"` |
| 31 | S7 validator (`survey_taylor`) | Design variable not in data | ERROR | `surveycore_error_design_var_missing` | `"Design variable(s) not found in {.arg data}: {.field {missing}}"` |
| 32 | S7 validator (`survey_taylor`) | Weight column not numeric | ERROR | `surveycore_error_weights_not_numeric` | `"Weight column {.field {weights_var}} must be numeric, not {.cls {class(wt_col)}}"` |
| 33 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` via `.validate_weights()`; S7 validator (`survey_taylor`, `survey_replicate`) | Weight column has non-positive values | ERROR | `surveycore_error_weights_nonpositive` | Constructor route (Layer 3, dual pattern): `.validate_weights()` raises it before any S7 object exists, with `"x" = "Weight column {.field {weights_var}} has {n_bad} non-positive value(s).", "i" = "All non-NA weights must be strictly greater than 0.", "v" = "Remove or replace rows where {.field {weights_var}} is 0 or negative."`. A column whose non-NA values are all zero takes row 10 instead. Validator route (Layer 1, `class =` only): the `survey_taylor` and `survey_replicate` S7 validators raise it on a direct construction or property write that bypasses the constructors, with `"Weight column {.field {weights_var}} has {n_bad} non-positive value(s). All non-NA weights must be > 0."` Note: No longer thrown by `survey_nonprob` validator (see row 101, `surveycore_error_weights_negative`). The difference is deliberate, and was confirmed in issue #248: `as_survey_nonprob()` still raises this class through `.validate_weights()`, so a zero weight never enters from input data, while the `survey_nonprob` validator accepts a zero so that surveywts's `adjust_nonresponse()` can write zero nonrespondent weights into `@data` after construction. Source: `archive/nonprob-zero-weights/` (#80). |
| 34 | S7 validator (`survey_taylor`) | Design variable is a list-column | ERROR | `surveycore_error_design_var_list` | `"Design variable {.field {var}} is a list-column. Design variables must be atomic vectors."` |
| 35 | `as_survey()`, S7 validator (`survey_taylor`) | A first-stage PSU id appears in more than one stratum with `nest = FALSE`, as `survey::svydesign()` refuses (issue #518; was the warning ~~`surveycore_warning_psu_multi_strata`~~) | ERROR | `surveycore_error_psu_multi_strata` | `"x" = "{.field {ids[[1L]]}} has {n_multi} PSU{?s} in more than one stratum: {.val {head(multi_strata_psus, 5)}}.", "i" = "With {.code nest = FALSE}, a PSU id names one cluster in the whole design, so it must sit in one stratum.", "v" = "Set {.code nest = TRUE} if PSU ids restart within each stratum."` |
| 36 | `update_design()` | Any design variable update | WARN | *(inform, not warn)* | `"Survey design updated. This may affect statistical validity. Updated: {.field {changed_vars}}"` |
| 37 | S7 validator (`survey_replicate`) | Replicate weight column not numeric | ERROR | `surveycore_error_repweights_not_numeric` | `"Replicate weight column {.field {rw}} must be numeric, not {.cls {class(rw_col)}}"` |
| 38 | S7 validator (`survey_twophase`) | Subset column is not logical | ERROR | `surveycore_error_subset_not_logical` | `"Subset column {.field {subset_var}} must be logical, not {.cls {col_class}}"` |
| 39 | S7 validator (`survey_twophase`) | *Retired by issue #516.* See row 26 | — | ~~`surveycore_warning_phase2_all_na`~~ | — |
| 40 | `filter()` (surveytidy) | filter() produces all-FALSE domain | WARN | `surveycore_warning_empty_domain` | `"filter() produced an empty domain — no rows match the supplied condition. Variance estimation on this domain will fail."` |
| 41 | `mutate()` (surveytidy) | mutate() modifies the weight column | WARN | `surveycore_warning_weight_modified` | `"mutate() modified the weight column {.field {wt_var}}. This changes the survey design. Use {.fn update_design} to update the weight column explicitly."` |
| 42 | `subset()` (surveytidy) | subset() physically removes rows | WARN | `surveycore_warning_physical_subset` | `"subset() physically removes rows from the survey data. This is different from filter(), which preserves all rows for correct variance estimation. Subpopulation analyses should use filter() instead."` |
| 43 | `get_means()`, `get_totals()`, `get_ratios()`, `get_variance()`, `get_quantiles()`, `get_t_test()`, `get_diffs()` | Non-numeric column passed (`get_totals()`: a column that is neither numeric, a factor, nor a character vector; its message names all three) | ERROR | `surveycore_error_non_numeric_variable` | `"{.arg x} must be numeric, not {.cls {class(col)}}. Column {.field {var}} cannot be used with {.fn {fn_name}}."` |
| 44 | `get_corr()` | Fewer than 2 variables supplied | ERROR | `surveycore_error_insufficient_variables` | `"{.fn get_corr} requires at least 2 variables, but {.arg x} resolved to {length(vars)} variable{?s}."` |
| 45 | all `get_*()` | Unknown value for `variance` argument | ERROR | `surveycore_error_invalid_variance_arg` | `'{.arg variance} values must be from {.val {valid_variance}}. Unknown value{?s}: {.val {bad_vals}}.'` |
| 45a | all `get_*()` | `conf_level` not a single number strictly between 0 and 1 | ERROR | `surveycore_error_invalid_conf_level` | `"{.arg conf_level} must be a single number strictly between 0 and 1. Got {.val {conf_level}}."` |
| 45b | all `get_*()` | `decimals` is not a non-negative whole number or `NULL` | ERROR | `surveycore_error_invalid_decimals` | `"{.arg decimals} must be a non-negative whole number or {.code NULL}. Got {.val {decimals}}."` |
| 46 | all `get_*()` | Unknown value for `name_style` argument | ERROR | `surveycore_error_invalid_name_style` | `'{.arg name_style} must be {.val "surveycore"} or {.val "broom"}, not {.val {name_style}}.'` |
| 47 | `get_quantiles()` | `probs` outside (0,1) or length 0 | ERROR | `surveycore_error_invalid_probs` | `"{.arg probs} must be a non-empty numeric vector with all values in (0, 1). Invalid value{?s}: {.val {bad_probs}}."` |
| 48 | `get_ratios()` | All denominator values are zero | ERROR | `surveycore_error_ratio_zero_denominator` | `"All values of the denominator ({.field {denom_var}}) are zero. Cannot compute ratio."` |
| 49 | all `get_*()` | Any cell has unweighted `n < min_cell_n` (default 30, AAPOR guidance; for `get_corr()` "cell" = variable pair, threshold applies to pairwise n) | WARN | `surveycore_warning_small_cell` | `"{n_small} cell{?s} {?has/have} fewer than {min_cell_n} unweighted observations. Estimates in these cells may be unreliable for public reporting (AAPOR guidance)."` |
| 50 | all `get_*()` | A grouping variable has only one observed level | WARN | `surveycore_warning_single_level` | `"Grouping variable {.field {var}} has only one observed level ({.val {level}}). Grouped estimates will have a single row."` |
| 51 | `get_corr()` | Non-numeric variable in `x` silently dropped | WARN | `surveycore_warning_corr_non_numeric` | `"{.fn get_corr} requires numeric variables. Dropping non-numeric column{?s}: {.field {dropped}}."` |
| 52 | `get_freqs()` multi-var | Variables have different non-NULL question prefaces | WARN | `surveycore_warning_mixed_prefaces` | `"{length(unique_prefaces)} different question prefaces found across {length(vars)} variables. Variables with different prefaces may not belong in the same {.fn get_freqs} call. Prefaces stored in {.code meta(result)$question_prefaces}."` |
| 53 | `get_freqs()`, `get_totals()` (factor or character `x`) | Focal variable all NA with `na.rm = FALSE` (categorical only — no levels to tabulate; numeric functions propagate NA naturally) | ERROR | `surveycore_error_all_na` | `"All values of {.field {var}} are {.code NA}. Cannot compute estimate with {.arg na.rm = FALSE}. Set {.arg na.rm = TRUE} to exclude {.code NA} values."` |
| 54 | all `get_*()` | `variance = "cv"` but estimate is 0 or negative | WARN | `surveycore_warning_cv_undefined` | `'{.arg variance = "cv"} is undefined for {n_undef} cell{?s} where the estimate is 0 or negative. {.code cv} set to {.code NA} for those cells.'` |
| 55 | `get_freqs()` | All values of focal variable are `NA` with `na.rm = TRUE` | WARN | `surveycore_warning_all_na_freqs` | `"All values of {.field {var}} are {.code NA} with {.arg na.rm = TRUE}. Returning 0 rows."` |
| 55a | `get_totals()` | All values of a factor or character `x` are `NA` with `na.rm = TRUE` | WARN | `surveycore_warning_all_na_totals` | `"All values of {.field {var}} are {.code NA} with {.arg na.rm = TRUE}. Returning 0 rows."` |
| 56 | `as_survey()` | Both `weights` and `probs` supplied, whatever their values, as `survey::svydesign()` refuses (issue #519; the row first served the retired `as_survey_srs()`) | ERROR | `surveycore_error_weights_probs_both` | `"x" = "Supply {.arg weights} or {.arg probs}, not both.", "i" = "A weight is 1 / the sampling probability; one sets the other.", "v" = "Drop {.arg probs}, or drop {.arg weights}."` |
| 57 | `as_survey_srs()` | `fpc` column has non-positive values | ERROR | `surveycore_error_fpc_nonpositive` | `"{.arg fpc} column {.field {fpc_var}} has {n_bad} non-positive value(s). FPC values must be > 0."` |
| 58 | `as_survey_srs()` | `fpc` column mixes values > 1 and ≤ 1 | ERROR | `surveycore_error_fpc_ambiguous` | `"{.arg fpc} column {.field {fpc_var}} mixes values > 1 (population sizes) and values \u2264 1 (sampling fractions). All FPC values must be consistently one type."` |
| 59 | `as_survey_srs()` | `fpc` population size < sample size | ERROR | `surveycore_error_fpc_below_sample` | `"{.arg fpc} column {.field {fpc_var}} has {n_bad} value(s) smaller than the sample size ({n}). Population size cannot be smaller than the number of sampled units."` |
| 60 | `as_survey()` | No `ids` or `strata` — dispatching to `survey_srs` | INFO | `surveycore_message_as_survey_srs_fallback` | `c("i" = "No {.arg ids} or {.arg strata} specified; creating a {.cls survey_srs} design.", "i" = "Use {.fn as_survey_srs} to avoid this message.")` |
| 61 | `as_survey_srs()` | No `weights` provided — auto-assigning uniform weights | WARN | `surveycore_warning_srs_no_weights` | `"No {.arg weights} provided to {.fn as_survey_srs}. Assigning uniform weights ({.code ..surveycore_wt.. = 1}). Population size unknown — total estimates will use {.code \u03a3w_i = n} as the estimated N."` |
| 62 | `from_svydesign()` (twophase) | *Retired by issue #335.* `survey::twophase()` stores no method, and the object's class decides it: `twophase2` is `"full"`, `twophase` is `"approx"` (surveycore treats `"simple"` as `"approx"`, issue #330), so nothing is left to guess | — | ~~`surveycore_warning_twophase_method_unknown`~~ | — |
| 63 | `.twophasevar()` | *Retired by issue #527.* `survey::twophase(method = "full")` reads a phase 2 with no `ids2`, `strata2` or `probs2` as a simple random sample of the phase 1 rows, drawn at n2 / n1 or at the `fpc2` rate, and computes the variance; surveycore now does the same | — | ~~`surveycore_error_full_requires_phase2`~~ | — |
| 64 | `.check_unsupported_class()`, `.build_meta()` fallback | Object does not inherit from `survey_base` (`.check_unsupported_class()`), or inherits from `survey_base` but is not one of the five supported subclasses (`.build_meta()`) | ERROR | `surveycore_error_unsupported_class` | `.check_unsupported_class()`: `"{.fn {fn_name}} requires a survey design object. Got {.cls {class(design)[[1]]}}."` / `.build_meta()`: `"Unrecognized design class {.cls {class(design)[1]}}."` |
| 65 | `survey_glm()` | `formula` is `NULL` (not supplied by caller) | ERROR | `surveycore_error_formula_missing` | `"{.arg formula} is required."` |
| 66 | `survey_glm()` | `formula` not a formula object | ERROR | `surveycore_error_formula_invalid` | `"{.arg formula} must be a formula object, not {.cls {class(formula)[1]}}."` |
| 67 | `survey_glm()` | Response variable absent from `design@data` | ERROR | `surveycore_error_response_not_found` | `"Response variable {.field {resp}} not found in survey data."` |
| 68 | `survey_glm()` | Predictor absent from `design@data` | ERROR | `surveycore_error_predictor_not_found` | `"Predictor {.field {pred}} not found in survey data. Available columns: {.field {names(design@data)}}."` |
| 69 | `survey_glm()` | GLM did not converge | WARN | `surveycore_warning_glm_convergence` | `"{.fn survey_glm} did not converge. {.i Increase {.arg control$maxit} or simplify the model.}"` |
| 70 | `survey_glm()` | Response is a design variable | WARN | `surveycore_warning_response_is_design_var` | `"Response variable {.field {resp}} is a design variable ({.field {role}}). Results may be misleading."` |
| 71 | `survey_glm()` | Perfect separation (binomial family) | WARN | `surveycore_warning_perfect_separation` | `"Fitted probabilities are numerically 0 or 1. Perfect or quasi-complete separation may have occurred."` |
| 72 | `survey_glm()` | Singular or aliased model matrix | ERROR | `surveycore_error_singular_model_matrix` | `"Model matrix is singular. Check for perfect collinearity or empty factor levels."` |
| 73 | `survey_glm()` | `@groups` set on design | WARN | `surveycore_warning_groups_ignored_in_glm` | `"{.fn survey_glm} does not support grouped designs. The {.field @groups} property is ignored. Use {.fn surveytidy::group_by} after fitting to group results."` |
| 74 | `survey_glm()` | Weight column contains `NA` | ERROR | `surveycore_error_na_weights` | `"Weight column {.field {wt_var}} contains {sum(is.na(wt))} NA value(s). Survey weights must be fully observed. Remove rows with missing weights or impute before calling {.fn survey_glm}."` |
| 75 | `clean()` | `model` not a `survey_glm_fit` | ERROR | `surveycore_error_not_glm_fit` | `"{.arg model} must be a {.cls survey_glm_fit} object, not {.cls {class(model)[1]}}."` |
| 76 | `predict.survey_glm_fit()`, `residuals.survey_glm_fit()` | `fit_` slot is `NULL` | ERROR | `surveycore_error_predict_no_fit` | `"The internal {.field fit_} slot is NULL. This can happen after serialization. Refit the model to restore prediction support."` |
| 77 | `survey_glm()` | `df_residual` would be ≤ 0 | WARN | `surveycore_warning_insufficient_df` | `"Design degrees of freedom ({degf}) minus model parameters ({p - 1}) is ≤ 0. Clamping {.code df_residual = 1}. CI bounds and p-values are conservative."` |
| 82 | `survey_glm()` | Both `formula` and `response`/`predictors` supplied | ERROR | `surveycore_error_formula_conflict` | `"{.arg formula} and {.arg response}/{.arg predictors} are mutually exclusive. {.i Specify the model using either {.arg formula} or {.arg response}/{.arg predictors}, not both.}"` |
| 83 | `survey_glm()` | Active domain contains zero in-domain rows | ERROR | `surveycore_error_empty_domain` | `"Active domain contains no in-domain rows. {.i Apply a less restrictive {.fn surveytidy::filter} before calling {.fn survey_glm}.}"` |
| 84 | `clean()` | `exponentiate = TRUE` with non-log link | WARN | `surveycore_warning_exponentiate_nonlog` | `"{.arg exponentiate = TRUE} with a non-log link ({.val {model@family$link}}) may produce uninterpretable estimates."` |
| 85 | `survey_glm()` | Weight column contains zero or negative values | WARN | `surveycore_warning_nonpositive_weights` | `"Weight column {.field {wt_var}} contains {sum(wt <= 0)} non-positive value(s). {.i Zero-weight rows are excluded from fitting by {.fn stats::glm}. Negative weights are statistically invalid.}"` |
| 86 | `survey_glm()` | `cbind()` on LHS of formula | ERROR | `surveycore_error_cbind_response_unsupported` | `"{.code cbind()} on the left-hand side of {.arg formula} is not supported. {.i Multinomial logistic regression is deferred to a later phase. Use a single binary or continuous response variable.}"` |
| 87 | `survey_glm()` | `na.action = na.fail` and response/predictor has NA | ERROR | `surveycore_error_na_in_data` | `"x" = "{n_na_cols} column{?s} in the model {?has/have} NA values with {.arg na.action = na.fail}: {.field {na_info}}.", "v" = "Set {.arg na.action = na.omit} to drop rows with NA, or remove them manually before calling {.fn survey_glm}."` |
| 87a | `survey_glm()`, and through it `get_diffs()` and `get_anova()` | A factor or character predictor has fewer than 2 levels in the rows used in the fit (after the domain and `na.action`) (#461) | ERROR | `surveycore_error_predictor_one_level` | `"x" = "Predictor {.field {col}} has {n_levels} level{?s} in the rows used in the fit.", "i" = "A factor predictor needs at least 2 levels.", "v" = "Remove {.field {col}} from the model, or use a domain where it has at least 2 levels."` |
| 78 | `infer_question_prefaces()` | `x` is not a survey object or data frame | ERROR | `surveycore_error_not_survey_or_df` | `"{.arg x} must be a survey design object or a data frame, not {.cls {class(x)[[1L]]}}."` |
| 79 | `infer_question_prefaces()` | Variable already has `question_preface` and `overwrite = FALSE` | WARN | `surveycore_warning_preface_not_overwritten` | `"{length(skipped)} variable{?s} already {?has/have} a question preface and {?was/were} skipped. Set {.arg overwrite = TRUE} to replace them."` |
| 80 | `infer_question_prefaces()` | Trimming the preface leaves an empty label | WARN | `surveycore_warning_empty_label_after_trim` | `"Variable {.field {var_name}} would have an empty label after trimming the preface. Skipping."` |
| 81 | all `get_*()` (via `.validate_shared_args()`) | `na.rm` is not `TRUE` or `FALSE` (e.g., `NA`, `1`, `"yes"`) | ERROR | `surveycore_error_na_rm_not_logical` | `"x" = "{.arg na.rm} must be {.code TRUE} or {.code FALSE}.", "i" = "Got {.obj_type_friendly {na.rm}}."` |
| 102 | `survey_data()` | `haven_class` is not a length-one logical (e.g., `NA`, `NULL`, `"yes"`, `c(TRUE, TRUE)`) | ERROR | `surveycore_error_haven_class_not_logical` | `"x" = "{.arg haven_class} must be {.code TRUE} or {.code FALSE}.", "i" = "Got {.obj_type_friendly {haven_class}}."` |
| M-2/M-7 | all extractors (M-2), all setters (M-7) | A variable specified in `...` / input is not found in `x@data` / `names(x)` | WARN | `surveycore_warning_var_not_found` | Extractor (M-2): `"!" = "{length(missing)} variable{?s} not found in {.arg x} and {?was/were} skipped: {.field {missing}}."` / Setter (M-7): `"!" = "{length(missing)} variable{?s} not found in {.arg x} and {?was/were} skipped: {.field {missing}}.", "i" = "Check spelling. Available columns: {.field {head(all_cols, 10)}}{?.}"` |
| M-3 | all setters; `extract_dataset_metadata()` | Both `...` and explicit `variable`/content args are provided simultaneously | ERROR | `surveycore_error_setter_ambiguous` | `"x" = "Provide variable names via {.arg ...} or via {.arg variable}, not both.", "i" = "Use named {.arg ...} args, a named vector in {.arg ...}, or {.arg variable} + {.arg {content_arg}} — not a mix."` — message text is parameterized per calling function (see the dataset-level-metadata section). `set_dataset_metadata()` variant: `"x" = "Provide key names via {.arg ...} or via {.arg key}, not both.", "i" = "Use named {.arg ...} args, a named list in {.arg ...}, or {.arg key} + {.arg value} — not a mix."` / `extract_dataset_metadata()` variant (both `...` and `key` supplied): `"x" = "Provide key names via {.arg ...} or via {.arg key}, not both.", "i" = "Use named {.arg ...} args, a named list in {.arg ...}, or the {.arg key} argument — not a mix."` |
| M-4 | all setters | Neither `...` nor `variable`/content args are provided | ERROR | `surveycore_error_setter_empty` | `"x" = "{.fn {fn_name}} requires at least one variable-label pair.", "v" = "Use named {.arg ...} args: {.code {fn_name}(x, age = 'Age in years')}."` — message text is parameterized per calling function (see the dataset-level-metadata section). `set_dataset_metadata()` variant: `"x" = "{.fn set_dataset_metadata} requires at least one key-value pair.", "v" = "Use named {.arg ...} args: {.code set_dataset_metadata(x, vendor = 'Ipsos')}."` / Four scalar-wrapper variant (`set_survey_name()`, `set_data_name()`, `set_vendor()`, `set_field_period()`), emitted by the wrapper itself with its own function and argument names: `"x" = "{.fn {fn_name}} requires a value for {.arg {arg_name}}.", "v" = "Supply a single character value, or {.code NULL} to delete the key."` / `set_field_dates()` variant: `"x" = "{.fn set_field_dates} requires at least one of {.arg field_start} or {.arg field_end}.", "v" = "Supply a single character value, or {.code NULL} to delete the key."` |
| M-5 | all setters (convention 3) | `length(variable) != length(content)` | ERROR | `surveycore_error_setter_mismatched_lengths` | `"x" = "{.arg variable} has {length(variable)} element{?s} but {.arg {content_arg}} has {length(content)} element{?s}.", "i" = "They must be the same length (one content value per variable name)."` — message text is parameterized per calling function (see the dataset-level-metadata section); `set_dataset_metadata()` renders `key` and `value` in place of `variable` and `content`. |
| M-6 | all extractors | `format` argument has an invalid value | ERROR | `surveycore_error_format_invalid` | `"x" = "{.fn {fn_name}} received an invalid {.arg format} value {.val {format}}.", "i" = "{.arg format} must be one of {.val {valid_formats}}."` |
| M-10 | `set_missing_codes()` | A `codes` entry is not an atomic vector | ERROR | `surveycore_error_missing_codes_not_vector` | `"x" = "Missing codes for {.field {var_name}} must be an atomic vector, not {.cls {class(codes_entry)[[1L]]}}.", "i" = "Use a numeric, integer, or character vector (e.g., {.code c(Refused = 99L, {\"Don't know\"} = 98L)})."` |
| M-11 | `set_var_label()` | Old positional NSE form detected | ERROR | `surveycore_error_old_positional_setter` | `"x" = "The old positional calling form {.code {fn_name}(x, var, content)} is no longer supported.", "i" = "The new unified setter uses named arguments.", "v" = "Use {.code {fn_name}(x, {var_name} = {.val {content_val}})} instead."` |
| M-12 | all setters | `...` contains any unnamed element(s) — either all unnamed or a mix of named and unnamed | ERROR | `surveycore_error_setter_mixed_dots` | `"x" = "All {.arg ...} arguments must be named when using Convention 1.", "i" = "Got {sum(nzchar(names(dots)))} named and {sum(!nzchar(names(dots)))} unnamed element{?s}.", "v" = "Use {.code {fn_name}(x, age = 'Age', income = 'Annual income')} or a fully named vector."` — message text is parameterized per calling function (see the dataset-level-metadata section); `set_dataset_metadata()` renders its own examples and `a fully named list`. |
| M-13 | scalar-content setters (`set_var_label`, `set_question_preface`, `set_var_note`, `set_universe`) | A content value is not a character scalar (wrong type or length > 1) | ERROR | `surveycore_error_label_not_scalar` | `"x" = "Label content for {.field {var_name}} must be a character scalar, not {.cls {class(val)[[1L]]}} of length {length(val)}.", "v" = "Pass a single character string, e.g. {.code {fn_name}(x, {var_name} = 'My label')}."` |
| M-14 | all setters (convention 3) | `variable` argument is explicitly provided as `character(0)` (length 0) | WARN | `surveycore_warning_setter_empty_variables` | `"!" = "{.fn {fn_name}} was called with {.arg variable} of length 0.", "i" = "No metadata was set. Did you accidentally filter all variable names out?"` — message text is parameterized per calling function (see the dataset-level-metadata section); `set_dataset_metadata()` renders `{.arg key}` in place of `{.arg variable}` and `key names` in place of `variable names`. |
| M-15 | all extractors, `extract_metadata()`, `extract_dataset_metadata()` | `fill` argument has an invalid value for this function | ERROR | `surveycore_error_fill_invalid` | `"x" = "{.fn {fn_name}} does not accept {.code fill = {.val {fill}}}.", "i" = "Valid values for {.fn {fn_name}}: {.val {valid_fill_values}}."` — the shared fill validator gains a widening parameter whose default keeps this two-value message byte-identical. `extract_dataset_metadata()` variant: `valid_fill_values` lists `NULL`, `NA`, and `NA_character_`. |
| 88 | `as_survey()` | `fpc` selects more columns than `ids` stages | ERROR | `surveycore_error_fpc_too_many_stages` | `"x" = "{.arg fpc} selected {n_fpc} column(s) but {.arg ids} has only {n_ids} stage(s).", "i" = "FPC columns must correspond 1-to-1 with ID stages. Supply at most {n_ids} FPC column(s)."` |
| 89 | `as_survey()` | `fpc` selects fewer columns than `ids` stages | WARN | `surveycore_warning_fpc_partial_stages` | `"!" = "{.arg fpc} has {n_fpc} column(s) but {.arg ids} has {n_ids} stage(s).", "i" = "Later stages assume sampling from an infinite population (no FPC)."` |
| 90 | `as_survey()` | Stage-j FPC population size < stage-j cluster count within parent | ERROR | `surveycore_error_fpc_smaller_than_n` | `"x" = "Stage-{j} FPC column {.field {fpc_var}} has population sizes smaller than the observed cluster count in {n_bad} parent group(s).", "i" = "Population size must be >= the number of sampled units within each parent cluster."` |
| 91 | `as_survey()` | Stage-j FPC fraction not constant within parent cluster | ERROR | `surveycore_error_fpc_not_constant` | `"x" = "Stage-{j} FPC column {.field {fpc_var}} is not constant within parent clusters.", "i" = "FPC fractions must be the same for all units within each parent cluster."` |
| 91b | `as_survey()` | No `weights` or `probs`, and `fpc` on every `ids` stage: weights derived from `fpc` (issue #447) | WARN | `surveycore_warning_weights_from_fpc` | `"!" = "No weights provided.", "i" = "Weights derived from {.arg fpc} as population size / sample size at each stage, as {.fn survey::svydesign} does.", "v" = "Supply {.arg weights} or {.arg probs} to set the weights."` |
| 13b | `as_survey()` | `fpc` selects >1 column (multi-stage: now allowed) / `as_survey_replicate()` | ERROR | `surveycore_error_fpc_multiple` | `"{.arg fpc} must select exactly one column, not {length(fpc_cols)}"` (only enforced for `as_survey_replicate()` and `as_survey_srs()`) |
| 92 | `get_diffs()` | `x` resolves to != 1 column | ERROR | `surveycore_error_wrong_variable_count` | `"{.arg x} must select exactly one column."` |
| 93 | `get_diffs()` | `treats` resolves to != 1 column | ERROR | `surveycore_error_treats_single` | `"{.arg treats} must select exactly one column."` |
| 94 | `get_diffs()` | `ref_level` not in levels of treats | ERROR | `surveycore_error_ref_level_not_found` | `"{.arg ref_level} {.val {ref_level}} not found in levels of {.field {treats_name}}."` |
| 95 | `get_diffs()` | `treats` has < 2 levels after NA removal | ERROR | `surveycore_error_treats_one_level` | `"{.arg treats} must have at least 2 levels. {.field {treats_name}} has only 1."` |
| 96 | `get_diffs()` | `pval_adj` not a valid method | ERROR | `surveycore_error_invalid_pval_adj` | `"{.arg pval_adj} must be a valid method for {.fn stats::p.adjust}."` |
| 97 | `get_diffs()` | `covariates` is not character | ERROR | `surveycore_error_covariates_not_character` | `"{.arg covariates} must be a character vector of model terms."` |
| 98 | `get_diffs()` | `clean()` output missing intercept | ERROR | `surveycore_error_reference_row_not_found` | `"Reference row not found in model output. Expected exactly one intercept row."` |
| 99 | `get_diffs()` | `show_pct_change = TRUE` and ref mean is 0 | WARN | `surveycore_warning_pct_change_zero_ref` | `"Reference group mean is 0; percentage change is undefined."` |
| 100 | `get_diffs()` | `treats` column not a factor | WARN | `surveycore_warning_treats_coerced` | `"{.field {treats_name}} coerced to factor."` |
| 101 | S7 validator (`survey_nonprob`) | Weight column has negative values | ERROR | `surveycore_error_weights_negative` | `"x" = "Weight column {.field {weights_var}} has {n_neg} negative value(s)."`, `"i" = "All non-NA weights must be non-negative (>= 0)."`, `"v" = "Remove or replace rows where {.field {weights_var}} is negative."` Note: Permits zero weights on purpose — the post-construction route surveywts's `adjust_nonresponse()` uses. The constructor stays strict (row 33). Confirmed in issue #248; source `archive/nonprob-zero-weights/` (#80). |
| 103 | S7 validator (`survey_base`) | `@data` holds a column named by `SURVEYCORE_DOMAIN_COL` whose type is not logical | ERROR | `surveycore_error_domain_not_logical` | `"x" = "Domain column {.field {SURVEYCORE_DOMAIN_COL}} must be logical, not {.cls {col_class}}."`, `"i" = "{.fn surveytidy::filter} writes this column as a logical mask; {.code TRUE} marks a row inside the active domain."` |
| A-2 | `get_anova()` | Models not symbolically nested | ERROR | `surveycore_error_models_not_nested` | `"x" = "Models are not symbolically nested.", "i" = "Neither model's term set is a subset of the other.", "v" = "Refit one model so its terms are a superset of the other's."` |
| A-3 | `get_anova()` | `model` / `model2` have different responses | ERROR | `surveycore_error_response_mismatch` | `"x" = "Models have different response variables.", "i" = "{.field {lhs1}} vs. {.field {lhs2}}."` |
| A-4 | `get_anova()` | `null` supplied with `method = "LRT"` | ERROR | `surveycore_error_null_with_lrt` | `"x" = "{.arg null} is only valid with {.code method = \"Wald\"}.", "v" = "Set {.code method = \"Wald\"} to test a non-zero null hypothesis."` |
| A-5 | `get_anova()` | `model` / `model2` fit on designs whose `@data` or `@variables` slots differ | ERROR | `surveycore_error_design_mismatch` | `"x" = "Models were fit on designs with different {.field @data} or {.field @variables} slots.", "i" = "Comparison mode requires both fits to reference semantically-identical designs (same rows, same design variables).", "v" = "Confirm the two designs wrap the same data frame and use the same {.code ids} / {.code weights} / {.code strata} / {.code fpc} columns; typically this means fitting both models against one stored design object."` |
| A-7 | `anova.survey_glm_fit()` | More than one extra argument in `...`, or the extra is not a `survey_glm_fit` | ERROR | `surveycore_error_anova_bad_dots` | `"x" = "anova() on {.cls survey_glm_fit} accepts at most one additional {.cls survey_glm_fit} model.", "i" = "Got {length(others)} extra argument(s)."` |
| A-8 | `get_anova()` | `method = "LRT"` and the saddlepoint solver fails (numerical) | WARN | `surveycore_warning_saddlepoint_fallback` | `"!" = "Saddlepoint p-value failed for term {.field {term}}; falling back to the χ²(q) reference.", "i" = "The χ²(q) reference is only exact when all misspecification eigenvalues are equal. If eigenvalues are heterogeneous (large design effect), the fallback p-value may be inaccurate in either direction.", "v" = "Inspect {.code meta(result)$terms[[i]]$lambda} and consider refitting or using {.code test = \"Chisq\"} with a large sample."` |
| A-9 | `get_anova()` | `model@degf - (p - 1) < 1` (insufficient residual df) | ERROR | `surveycore_error_insufficient_df_for_anova` | `"x" = "Design has {.val {round(ddf_raw, 2)}} residual degree{?s} of freedom for a model with {p} coefficient{?s}; at least 1 is required.", "i" = "The reference distribution cannot be calibrated at this ddf and the p-value is not well-defined for either {.val F} or {.val Chisq} tests.", "v" = "Fit a simpler model (fewer coefficients) or use a design with more primary sampling units."` |
| A-10 | `get_anova()` (via `.reg_term_test()`) | `length(null) != q` for the tested term | ERROR | `surveycore_error_null_length_mismatch` | `"x" = "{.arg null} has length {length(null)} but {q} coefficient(s) are tested for term {.field {term}}.", "v" = "Supply one value per tested coefficient, or {.code null = NULL}."` |
| A-11 | `get_anova()` | Sequential LRT with `model@fit_ = NULL`, or comparison mode (any method) with either `model@fit_` or `model2@fit_` = `NULL` | ERROR | `surveycore_error_lrt_requires_fit_object` | `"x" = "Variance / n-invariance checks require the underlying GLM fit object(s), which are not persisted after serialization.", "i" = "Sequential LRT needs {.field model@fit_}. Comparison mode (both LRT and Wald) needs {.field model@fit_} and {.field model2@fit_} for the row-identity check.", "v" = "Re-fit the model(s) in the current R session. Sequential Wald is unaffected and remains serialization-safe."` |
| A-12 | `get_anova()` | Row identifiers differ between full and reduced fits (sequential n-mismatch) or between `model` and `model2` (comparison mode) | ERROR | `surveycore_error_n_mismatch` | `"x" = "Full model was fit on {n_full} row(s); reduced fit has {n_reduced}.", "i" = "LRT requires the two fits to cover the same rows — usually this means a dropped term was the only source of NAs in some rows, or the comparison-mode fits were fit on different subsets.", "v" = "Filter the design to rows complete on all predictors, then re-fit both models."` |
| A-13 | `get_anova()` | Naive covariance V₀ is near-singular (`rcond(V0) < tolerance`) in the Rao-Scott eigenvalue decomposition | WARN | `surveycore_warning_singular_v0` | `"!" = "Naive covariance V₀ is near-singular for term {.field {term}}; using pseudoinverse.", "i" = "Reciprocal condition number: {.val {signif(rcond(V0), 3)}} (threshold: {.val {signif(tolerance, 3)}}).", "v" = "Inspect the model for collinearity in the tested coefficients."` |
| A-14 | `get_anova()` | `model@design` is a `survey_nonprob` object (fires once per call, at top of `get_anova()`) | WARN | `surveycore_warning_nonprob_inference` | `"!" = "Variance for nonprob designs is model-based; inference assumes the fitted model is correctly specified.", "i" = "ANOVA p-values do not account for selection bias.", "v" = "Treat results as model-based inference; for design-based ANOVA use a probability-sample design."` |
| A-15 | `get_anova()` | `reduced@deviance - model@deviance < 0` (negative LRT deviance difference) | WARN | `surveycore_warning_negative_deviance_diff` | `"!" = "Deviance difference is negative for term {.field {term}} ({.val {signif(chisq, 3)}}); the reduced fit may not have converged.", "i" = "Treating as 0 to keep the LRT well-defined.", "v" = "Inspect reduced-model convergence via {.fn summary} on a manual refit."` |
| A-16 | `get_anova()` | Comparison mode called with two models that have identical term sets | ERROR | `surveycore_error_identical_term_sets` | `"x" = "Both models have identical term sets; there are no terms to test.", "i" = "Comparison mode requires one model's terms to be a strict superset of the other's.", "v" = "Use {.code get_anova(model)} for sequential term tests, or fit one of the models with additional terms."` |
| A-17 | `get_anova()` | Sequential mode called on an intercept-only model (`nt < 1`) | ERROR | `surveycore_error_no_terms_to_test` | `"x" = "Model is intercept-only; there are no terms to test.", "i" = "Sequential ANOVA requires at least one non-intercept term in the formula.", "v" = "Fit a model with at least one predictor, e.g. {.code y ~ x}."` |
| A-18 | `get_anova()` | `tolerance` fails boundary validation (non-numeric, length ≠ 1, non-finite, or negative) | ERROR | `surveycore_error_invalid_tolerance` | `"x" = "{.arg tolerance} must be a single finite non-negative numeric value.", "i" = "Got {.cls {class(tolerance)[1]}} of length {length(tolerance)}: {.val {tolerance}}.", "v" = "Use the default {.code sqrt(.Machine$double.eps)}, or supply any {.val 0}-or-positive numeric scalar."` |
| A-19 | `get_anova()` (via `.refit_drop_terms()`) | Replicate refit: one or more replicate fits inside the refitted reduced model failed to converge | WARN | `surveycore_warning_replicate_nonconvergence` | `"!" = "{k} of {K} replicate fit(s) did not converge for the reduced model in term {.field {term}}; variance may be biased.", "i" = "Inspect {.code fit@rep_failures} (on the reduced refit) for which replicates failed.", "v" = "Consider a coarser replicate structure or re-fit with stricter convergence controls."` |
| A-21 | `get_anova()` | `object` is neither a `survey_glm_fit`, a list of `survey_glm_fit`, nor a `survey_base` design (catch-all for unsupported class and mixed-class lists) | ERROR | `surveycore_error_anova_object_invalid` | Generic: `"x" = "{.arg object} must be a {.cls survey_glm_fit}, a list of {.cls survey_glm_fit} objects, or a survey design.", "i" = "Got {.cls {class(object)[[1L]]}}."` / Mixed-class list: `"x" = "All elements of {.arg object} must inherit {.cls survey_glm_fit}.", "i" = "Bad element(s) at position(s) {.val {bad_idx}}: {.cls {bad_classes}}."` |
| A-22 | `get_anova()` | `object` is a zero-length list | ERROR | `surveycore_error_anova_empty_model_list` | `"x" = "{.arg object} is a zero-length list.", "v" = "Supply at least one {.cls survey_glm_fit}."` |
| A-23 | `get_anova()` | `object` is a `survey_base` design but all of `formula`, `response`, `predictors` are `NULL` | ERROR | `surveycore_error_anova_formula_missing` | `"x" = "{.arg formula} (or {.arg response} / {.arg predictors}) is required when {.arg object} is a survey design.", "v" = "Supply a model formula, e.g. {.code get_anova(design, y ~ x1 + x2)}."` |
| A-24 | `get_anova()` | `formula`, `response`, or `predictors` is non-`NULL` when `object` is a `survey_glm_fit` or a list of fits | ERROR | `surveycore_error_anova_formula_unexpected` | `"x" = "{.arg formula} / {.arg response} / {.arg predictors} must be {.code NULL} when {.arg object} is a {.cls survey_glm_fit} or a list of fits.", "i" = "These arguments only apply when {.arg object} is a survey design.", "v" = "Drop the formula argument, or pass a design as {.arg object} instead."` |
| A-25 | `get_anova()` | `null` supplied when `object` is a list of fits (multi-model comparison) | WARN | `surveycore_warning_anova_null_ignored` | `"!" = "{.arg null} has no effect when {.arg object} is a list of fits.", "i" = "{.arg null} only applies to single-model anova.", "i" = "Dropping {.arg null} and continuing with model comparison."` |
| T-1 | `get_t_test()` | Model matrix has ≠ 2 columns after fitting (active `by` levels ≠ 2) | ERROR | `surveycore_error_by_not_two_levels` | `"{.arg by} ({.field {by_name}}) must produce exactly 2 active groups, not {n_active}. Filter the design to 2 groups with {.fn surveytidy::filter}, or use {.fn get_pairwise} for k > 2 groups."` |
| T-2 | `get_t_test()` | `by` is character, integer, or logical — coerced to factor | WARN | `surveycore_warning_by_coerced` | `"{.field {by_name}} coerced to factor. Level order: {.val {levels}}."` |
| T-3 | `get_t_test()` | After NA removal, one active level of `by` has zero rows (no `group`) | ERROR | `surveycore_error_by_empty_cell` | `"Level {.field {empty_level}} of {.arg by} ({.field {by_name}}) has no non-NA observations. Cannot compute t-test."` |
| T-3g | `get_t_test()` | Within a group stratum, one active level of `by` has zero rows | ERROR | `surveycore_error_by_empty_cell` | `"In group stratum {.val {group_vals}}, level {.field {empty_level}} of {.arg by} ({.field {by_name}}) has no non-NA observations."` |
| T-4 | `get_t_test()` | `by` has < 2 active levels in the domain or in a group stratum, such as a one-row domain (#461) | ERROR | `surveycore_error_by_one_level` | `"{.arg by} ({.field {by_name}}) must have at least 2 active groups, not {n_active}."`; in a group stratum the message opens `"In group stratum {.val {gv_str}}, "` |
| P-1 | `get_pairwise()` | `by` has < 2 active levels | ERROR | `surveycore_error_by_one_level` | `"{.arg by} ({.field {by_name}}) must have at least 2 active groups, not {n_active}."` |
| S-1 | `set_sata()`, `extract_sata()` | Both `...` and `variable` provided | ERROR | `surveycore_error_sata_ambiguous_input` | `"x" = "Provide variable names via {.arg ...} or via {.arg variable}, not both."` |
| S-2 | `set_sata()` | Neither `...` nor `variable` provided (or `variable = character(0)`) | ERROR | `surveycore_error_sata_no_vars` | `"x" = "{.fn set_sata} requires at least one variable name."` |
| S-3 | `set_sata()`, `extract_sata()` | `sata` / `fill` is not a valid logical scalar (`TRUE`/`FALSE`; `NULL` also accepted for `fill`) | ERROR | `surveycore_error_sata_not_logical` | Setter: `"x" = "{.arg sata} must be {.code TRUE} or {.code FALSE}."` / Extractor: `"x" = "{.arg fill} must be {.code TRUE}, {.code FALSE}, or {.code NULL}."` |
| D-1 | `classify_question_type()` | Both `...` and `variable` provided | ERROR | `surveycore_error_detect_ambiguous_input` | `"x" = "Provide variable names via {.arg ...} or via {.arg variable}, not both."` |
| D-2 | `classify_question_type()` | Neither `...` nor `variable` provided (or `variable = character(0)`) | ERROR | `surveycore_error_detect_no_vars` | `"x" = "{.fn classify_question_type} requires at least one variable name."` |
| D-3 | `classify_question_type()` | SATA variable has no shared `question_preface` with other requested variables | WARN | `surveycore_warning_sata_no_preface` | `"!" = "Variable {.field {var_name}} is marked SATA but has no shared {.code question_preface} with other variables. Classified as {.val single}."` |
| D-4 | `classify_question_type()` | Mixed SATA status within a `question_preface` group | WARN | `surveycore_warning_sata_mixed_group` | `"!" = "Variables sharing {.code question_preface} {.val {preface}} have mixed SATA status. Treating entire group as {.val sata}. Use {.fn set_sata} to mark all variables in the group."` |
| V-1 | `get_variance()` | All values of a focal variable are `NA` in the active domain (per-variable, after `na.rm`) | WARN | `surveycore_warning_variance_all_na` | `"!" = "All values of {.field {var}} are {.code NA} in the active domain. Returning {.code NaN} with {.code n = 0}."` |
| V-2 | `get_variance()` | Focal variable has fewer than 2 non-NA observations (with positive weight) in the active domain | WARN | `surveycore_warning_variance_insufficient_n` | `"!" = "{.field {var}} has {n} non-NA observation{?s} in the active domain; variance requires at least 2. Returning {.code NaN}."` |
| CV-1 | `get_covariance()` | All values of at least one variable in a pair are `NA` in the active domain (per-pair, after pairwise-complete intersection) | WARN | `surveycore_warning_covariance_all_na` | `"!" = "Pair ({.field {x_var}}, {.field {y_var}}) is all-{.code NA} on the active domain. Returning {.code NaN} with {.code n = 0}."` |
| CV-2 | `get_covariance()` | A pair has fewer than 2 pairwise-complete observations (with positive weight) in the active domain | WARN | `surveycore_warning_covariance_insufficient_n` | `"!" = "Pair ({.field {x_var}}, {.field {y_var}}) has {n} pairwise-complete observation{?s} in the active domain; covariance requires at least 2. Returning {.code NaN}."` |
| CV-3 | `get_covariance()` | One or more variables passed via `x` are non-numeric and silently dropped from the pair list | WARN | `surveycore_warning_covariance_non_numeric` | `"!" = "Dropped non-numeric variable{?s} from {.arg x}: {.field {dropped}}.", "i" = "{.fn get_covariance} requires numeric variables."` |

### polychoric / polyserial rows (2026-04-23)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| PC-1 | `get_corr(method = "polychoric")` | One or more selected variables are not ordinal. Ordinal means `factor`, `ordered`, or a numeric column whose non-missing values are all finite and all whole, with at least one and no more than the cardinality cutoff distinct values. A numeric column with no non-missing value at all is not ordinal; a `factor` or `ordered` column declares its levels and stays ordinal | ERROR | `surveycore_error_polychoric_requires_ordinal` | `"x" = "{.code method = \"polychoric\"} requires ordinal variables. Non-ordinal column{?s}: {.field {bad_vars}} ({.cls {bad_classes}}).", "v" = "Coerce to {.cls factor} or {.cls ordered}, or use {.code method = \"pearson\"}."` |
| PC-2 | `get_corr(method = "polyserial")` | Pair does not have exactly one ordinal and one continuous variable after auto-detection. A whole-valued `double` within the cardinality cutoff counts as ordinal, so a pair of them raises this | ERROR | `surveycore_error_polyserial_requires_mixed_types` | `"x" = "{.code method = \"polyserial\"} requires exactly one ordinal and one continuous variable per pair.", "i" = "For pair ({.field {var1}}, {.field {var2}}): classified as ({.val {type1}}, {.val {type2}}).", "v" = "Supply one {.cls factor}/{.cls ordered} variable and one {.cls numeric} variable, or use {.code method = \"polychoric\"} / {.code method = \"pearson\"}."` |
| PC-3 | `get_corr(method = "polyserial")` | A selected variable's type cannot be unambiguously classified (integer with many distinct values, logical, character, or both sides ambiguous). The `double` branch never returns ambiguous | ERROR | `surveycore_error_polyserial_canonicalization_ambiguous` | `"x" = "Cannot determine whether {.field {var}} is ordinal or continuous.", "i" = "Integer vectors with more than {.val {threshold}} distinct values, and logical / character vectors, are ambiguous.", "v" = "Coerce to {.cls ordered} for ordinal or {.cls double} for continuous before calling {.fn get_corr}."` |
| PC-4 | `get_corr(method ∈ {polychoric,polyserial})` | An ordinal variable has only one observed level after domain / NA filtering | ERROR | `surveycore_error_polychoric_single_level_ordinal` | `"x" = "Ordinal variable {.field {var}} has only {.val {n_levels}} observed level{?s} in the active domain.", "i" = "Threshold estimation requires at least 2 distinct levels.", "v" = "Filter to a domain with more than one level of {.field {var}}."` |
| PC-5 | `get_corr(method = "polychoric")` | For a pair, fewer than 4 non-empty bivariate cells are observed (surveycore stability guardrail; not paper-mandated) | ERROR | `surveycore_error_polychoric_insufficient_cells` | `"x" = "Pair ({.field {var1}}, {.field {var2}}) has only {.val {n_cells}} non-empty cell{?s} in the active domain.", "i" = "Polychoric MLE is not identified with fewer than 4 non-empty cells (surveycore guardrail).", "v" = "Collapse levels or choose a different pair."` |
| PC-6 | `get_corr(method ∈ {polychoric,polyserial})` | Numerical optimizer failed to converge for a pair on the full sample | ERROR | `surveycore_error_polychoric_optim_failed` | `"x" = "Numerical optimization did not converge for pair ({.field {var1}}, {.field {var2}}).", "i" = "Optimizer message: {.val {msg}}.", "v" = "Inspect the pair for extreme weight skew, sparse cells, or degenerate ordinal coding."` |
| PC-7 | `get_corr(method ∈ {polychoric,polyserial})` | Design class is `survey_twophase` or `survey_nonprob` in v1 | ERROR | `surveycore_error_polychoric_design_unsupported` | `"x" = "{.code method = {.val {method}}} is not supported for {.cls {class(design)[[1L]]}} designs in this release.", "v" = "Use {.code method = \"pearson\"}, or call {.fn get_corr} on a {.cls survey_taylor} or {.cls survey_replicate} design."` |
| PC-8 | `get_corr(method ∈ {polychoric,polyserial})` (replicate path) | More than 20% of replicates failed to converge, or all replicates failed | ERROR | `surveycore_error_replicate_convergence_failure` | `"x" = "{.val {n_failed}} of {.val {R}} replicate fit{?s} failed to converge for pair ({.field {var1}}, {.field {var2}}) ({.val {pct}}%).", "i" = "Threshold for hard failure is {.val 20}% of replicates.", "v" = "Inspect the design's replicate weights or reduce the number of ordinal levels."` |
| PC-9 | `get_corr(method ∈ {polychoric,polyserial})` | Estimated ρ̂ lands within ε = 1e-6 of ±1 (boundary of parameter space) | WARN | `surveycore_warning_polychoric_boundary_rho` | `"!" = "Estimated correlation for pair ({.field {var1}}, {.field {var2}}) is within {.val {eps}} of the boundary ({.val {rho}}).", "i" = "Standard errors based on the delta method or Fisher-z linearization are unreliable near {.val -1} and {.val 1}."` |
| PC-10 | `get_corr(method ∈ {polychoric,polyserial})` | One or more interior ordinal categories have zero observed weight in the active domain; dropped and levels renumbered before threshold estimation | WARN | `surveycore_warning_polychoric_zero_count_level` | `"!" = "Ordinal variable {.field {var}} has zero-weight level{?s} {.val {dropped_levels}} in the active domain.", "i" = "Dropped level(s) removed; remaining levels renumbered before threshold estimation."` |
| PC-11 | `get_corr(method = "polychoric")` | One or more observed bivariate cells have modeled probability below 1e-12 at the MLE (floor applied) | WARN | `surveycore_warning_polychoric_sparse_cell` | `"!" = "{.val {n_sparse}} cell{?s} in pair ({.field {var1}}, {.field {var2}}) {?has/have} modeled probability below {.val {tol}} at the MLE.", "i" = "Log-likelihood was floored; estimate may be sensitive to small perturbations."` |
| PC-12 | `get_corr(method ∈ {polychoric,polyserial})` (replicate path) | Some replicates failed but fewer than 20% | WARN | `surveycore_warning_polychoric_replicate_convergence` | `"!" = "{.val {n_failed}} of {.val {R}} replicate fit{?s} failed to converge for pair ({.field {var1}}, {.field {var2}}).", "i" = "Variance is computed over the {.val {n_ok}} successful replicate(s). See {.code meta(result)$n_failed_replicates_total}."` |
| PC-13 | `get_corr(method = "polychoric")` | An ordinal variable is an unordered `factor` (not `ordered`); `levels()` order is used | WARN | `surveycore_warning_polychoric_unordered_factor` | `"!" = "Variable {.field {var}} is an unordered {.cls factor}; using {.fn levels} order for thresholds.", "v" = "Coerce to {.cls ordered} to make the level order explicit."` |
| PC-14 | `get_corr(method ∈ {polychoric,polyserial})` (Taylor path) | ρ̂ is within ε = 1e-6 of ±1 on a `survey_taylor` design; the numerical-IF CI is structurally wide (same ε as PC-9) | WARN | `surveycore_warning_polychoric_taylor_boundary_wide_ci` | `"!" = "Taylor linearization for pair ({.field {var1}}, {.field {var2}}) is near the boundary ({.val {rho}}); CI is structurally wide.", "i" = "This is a known limitation of the delta-method / numerical influence-function approach (Mannan 2025).", "v" = "Use a {.cls survey_replicate} design for tighter inference near the boundary."` |
| PC-15 | `get_corr(method = "polyserial")` | The continuous side of a pair holds an infinite value on the rows in the active domain. `NA` and `NaN` do not raise this — the weighted-moment helper drops them — and the ordinal side cannot hold one, because an `Inf`-carrying `double` classifies as continuous | ERROR | `surveycore_error_polyserial_nonfinite_continuous` | `"x" = "{.code method = \"polyserial\"} requires a finite continuous variable.", "i" = "Column {.field {var}} has {n_bad} non-finite value{?s} ({.val {bad_vals}}) in the active domain.", "v" = "Filter the non-finite rows, or recode them to {.code NA}."` |

### survey_collection rows (PR 1)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| C1 | S7 validator (`survey_collection`) | Empty collection, or `@surveys` has unnamed / NA-named / empty-named elements | ERROR | `surveycore_error_collection_empty` | Empty: `"Collection must contain at least one survey."` / Unnamed: `"All surveys in the collection must be named."` (validator text; not CLI-formatted) |
| C2 | S7 validator (`survey_collection`, backstop only) | Duplicate names (via direct `survey_collection(surveys = ...)` bypass) | ERROR | `surveycore_error_collection_duplicate_name` | `"Collection names must be unique. Duplicates: {.field {dupes}}"` |
| C2a | `as_survey_collection()` / `add_survey()` | Duplicate names repaired via `_N` suffix | WARNING | `surveycore_warning_collection_duplicate_name_repaired` | `"!" = "Collection names must be unique; repaired {length(renames)} name{?s} by suffixing: {.code {fmt_mapping}}."` |
| C3 | `as_survey_collection()` / `add_survey()` | Unnamed non-symbol argument | ERROR | `surveycore_error_collection_unnamed_expr` | `"x" = "All arguments must be named or passed as bare symbols.", "i" = "Position {.val {i}} is an unnamed expression."` |
| C4 | S7 validator (`survey_collection`) | Non-`survey_base` element | ERROR | `surveycore_error_collection_bad_element` | `"All elements must inherit from {.cls survey_base}. Bad: {.field {bad}}"` (validator text; not CLI-formatted) |
| C8 | `remove_survey()` | Name(s) not found in the collection | ERROR | `surveycore_error_collection_name_not_found` | `"x" = "Survey {.val {missing}} not found in collection.", "i" = "Available: {.val {have}}."` |

### survey_collection rows (PR 2 — dispatch)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| C5 | `.dispatch_over_collection()` | Survey missing variable, `.on_missing = "error"` | ERROR | `surveycore_error_collection_missing_var` | `"x" = "Survey {.val {nm}} in the collection is missing a required variable.", "i" = "Original error: {conditionMessage(cnd)}", "v" = "Set {.code .on_missing = \"skip\"} to drop surveys missing the variable."` (wraps the per-survey condition as `parent`) |
| C6 | `.dispatch_over_collection()` | All surveys skipped | ERROR | `surveycore_error_collection_all_skipped` | `"x" = "No surveys in the collection contained the requested variable."` |
| C7 | `.dispatch_over_collection()` | `.id` collides with analysis-function column | ERROR | `surveycore_error_collection_id_collision` | `"x" = "{.arg .id} value {.val {id_name}} conflicts with a column produced by the analysis function.", "v" = "Pass a different {.arg .id}, e.g. {.code .id = \"wave\"}."` (bind `id_name <- .id` locally before the call for readability) |
| C9 | `.dispatch_over_collection()` | Informational: surveys skipped | MESSAGE | `surveycore_message_collection_skipped_surveys` | `"i" = "Skipped {length(skipped)} survey{?s} missing the requested variable: {.val {skipped}}."` |
| C10 | Every `get_*()` in spec §4.2 | Tidy-selected variable(s) not present in `@data` | ERROR | `surveycore_error_variable_not_found` | `"x" = "Variable{?s} {.val {missing}} not found in survey data.", "i" = "Available: {.val {have}}."` (pre-check runs before tidyselect; `parent = NULL`) |
| C11 | `.warn_on_meta_divergence()` | Per-survey `.meta` value_labels / variable_label / question_preface differ across surveys for the same variable (closed set — see spec §4.1.1) | WARNING | `surveycore_warning_collection_meta_divergence` | `"!" = "Per-survey metadata diverges for {length(divergent_vars)} variable{?s}: {.field {divergent_vars}}.", "i" = "The top-level {.code .meta} reflects only the first survey. Per-survey metadata is preserved under {.code attr(result, \".meta\")$per_survey}.", "i" = "Downstream helpers (e.g., {.fn clean}, {.fn gt}) should consult {.code $per_survey} for accurate per-row labeling."` |
| C12 | `survey_glm()` / `get_anova()` | Called on a `survey_collection` | ERROR | `surveycore_error_collection_not_supported_by_fn` | `"x" = "{.fn {fn_name}} does not yet support {.cls survey_collection} inputs.", "i" = "Run {.fn {fn_name}} on each survey individually, or see {.topic survey_collection} for the current dispatch coverage."` |
| C13 | `.dispatch_over_collection()` | `.id` is not a single non-empty, non-NA character string | ERROR | `surveycore_error_collection_invalid_id` | `"x" = "{.arg .id} must be a single non-empty, non-NA character string.", "i" = "Got {.cls {class(.id)[1]}} of length {.val {length(.id)}}."` |
| C15 | S7 validator (`survey_collection`) / `as_survey_collection()` / `.dispatch_over_collection()` / `set_collection_if_missing_var()` | `if_missing_var` / `.if_missing_var` is not a length-1 character string in `c("error", "skip")` | ERROR | `surveycore_error_collection_invalid_if_missing_var` | `"x" = "{.arg {arg_name}} must be one of {.val \"error\"} or {.val \"skip\"}.", "i" = "Got {.cls {class(value)[[1L]]}} of length {.val {length(value)}}: {.val {value}}."` (where `arg_name` is `.if_missing_var` at the constructor / dispatcher / setter call sites and `if_missing_var` at the S7 validator branch) |
| C14 | `.dispatch_over_collection()` | `dplyr::bind_rows()` fails because per-survey results have incompatible types for a shared column | ERROR | `surveycore_error_collection_bind_type_mismatch` | `"x" = "Cannot combine per-survey results: column type mismatch.", "i" = "Each survey must produce compatible types for shared columns.", "i" = "Original error: {conditionMessage(cnd)}"` (wraps the underlying `vctrs` error as `parent`) |

### survey_collection uniform grouping (collection-uniform-groups)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| G1 | S7 validator (`survey_collection`) | Any member's `@groups` differs from `coll@groups` (order-sensitive via `identical()`) | ERROR | `surveycore_error_collection_groups_invariant` | `"Member {.val {first_divergent_name}} has @groups {.val {member_groups}}, collection has {.val {coll_groups}}."` (Layer 1 — `class=`-only; no snapshot) |
| G1b | S7 validator (`survey_collection`) | A member's `@groups` names a column not present in that member's `@data` | ERROR | `surveycore_error_collection_group_not_in_member_data` | `"x" = "Member {.val {name}} has @groups {.val {member_groups}} but column {.field {missing_col}} is not in its @data.", "i" = "Columns available: {.val {member_data_cols}}."` (Layer 1 — `class=`-only; no snapshot) |
| G1c | S7 validator (`survey_collection`) | `coll@groups` contains `NA`, empty string, or duplicates | ERROR | `surveycore_error_collection_groups_malformed` | `"x" = "{.arg groups} must be a character vector of column names with no {.val NA}, empty strings, or duplicates."` plus one `"i"` bullet per failing condition: `"i" = "Contains {.val {n_na}} {.val NA} value(s)."` / `"i" = "Contains {.val {n_empty}} empty string(s)."` / `"i" = "Duplicates: {.val {duplicated_names}}."` (Layer 1 — `class=`-only; no snapshot) |
| G2 | `as_survey_collection()` | Members have divergent `@groups` and no `group =` supplied / empty-resolved | ERROR | `surveycore_error_collection_group_divergent` | `"x" = "Member surveys have different @groups, and no {.arg group} was supplied.", "i" = "Found: {divergence summary}.", "v" = "Supply {.arg group} explicitly, or ungroup members first via {.fn surveytidy::ungroup}."` |
| G3 | `as_survey_collection()` | `group =` names a column missing from a member | ERROR | `surveycore_error_collection_group_var_not_found` | `"x" = "Column {.field {var}} (from {.arg group}) not found in member {.val {name}}.", "i" = "Members: {.val {member_names}}."` |
| G4 | `add_survey()` | New survey `@groups` mismatches collection (ungrouped-coll + grouped-new, or divergent-grouped-new) | ERROR | `surveycore_error_collection_group_conflict` | `"x" = "Cannot add survey {.val {name}}: {.arg @groups} differs from collection.", "i" = "Collection: {.val {coll_groups}}; survey: {.val {new_groups}}.", "v" = "Ungroup the survey via {.fn surveytidy::ungroup} before adding, or group the collection to match."` |
| G8 | `as_survey_collection()` | `group =` supplied; a member's non-empty `@groups` differs from resolved target and is being overridden | WARNING | `surveycore_warning_collection_group_overridden` | `"!" = "Member {.val {name}} had @groups {.val {member_groups}}; overriding with {.val {target}}.", "i" = "The {.arg group} argument to {.fn as_survey_collection} takes precedence over pre-existing member grouping.", "i" = "If this was unintentional, call {.fn surveytidy::ungroup} on the member first, or omit {.arg group} to adopt from members."` |

*Note: the spec also defined `[[<-`-specific classes G5 / G5b (group mismatch on replace / append), G6 (`not_survey_base`), G7 (`index_out_of_range`), and G7b (`index_bad_type`). The `[[<-` method was not implemented because `S7::method("[[<-", ...)` registers the method in S3methods metadata in a form that trips R CMD check's `checkReplaceFuns` and produces a spurious warning. Users should mutate a collection via `add_survey()` / `remove_survey()` instead. If a future workaround is found, those classes can be added here without breaking callers.*

### survey_collection dim (design-dim)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| C16 | `dim()` on a `survey_collection` (and therefore `nrow()`, `ncol()`, `NROW()`, `NCOL()`) | Always — a collection has no single set of dimensions | ERROR | `surveycore_error_collection_no_dim` | `"x" = "A {.cls survey_collection} has no single set of dimensions.", "i" = "It holds {n} survey{?s}, each with its own row and column counts.", "v" = "Extract one member with {.code [[} and ask that survey instead, e.g. the member named {.val {first_name}}."` |

### get_effective_n() rows (2026-05-05)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| EN-1 | `get_effective_n()` | `design` is not a `survey_base` or `survey_collection` | ERROR | `surveycore_error_unsupported_class` | (reuses existing class — thrown by `.check_unsupported_class(design, "get_effective_n")`: `"x" = "{.fn get_effective_n} requires a survey design object.", "i" = "Got {.cls {class(design)[[1L]]}}."`) |
| EN-2 | `get_effective_n()` | `method = "deff"` and `x = NULL` | ERROR | `surveycore_error_effective_n_deff_requires_x` | `"x" = "{.arg x} is required when {.arg method} = {.val \"deff\"}.", "i" = "Supply a numeric variable name, or switch to {.code method = \"kish\"} which needs no variable."` |
| EN-3 | `get_effective_n()` | `x` resolves to more than one column | ERROR | `surveycore_error_effective_n_x_multi_col` | `"x" = "{.arg x} must select exactly one variable, not {length(selected)}.", "i" = "Selected: {.field {selected}}.", "v" = "Pass one variable at a time, or loop over variables."` |
| EN-4 | `get_effective_n()` | `method` is not `"kish"` or `"deff"` | ERROR | (thrown by `match.arg()`; no custom class) | — |

### higher_is / direction rows (PR 1 — 2026-05-08)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| HI-1 | `set_higher_is()`, `extract_higher_is()` | Both `...` and `variable` provided simultaneously | ERROR | `surveycore_error_higher_is_ambiguous_input` | `"x" = "Provide variable names via {.arg ...} or via {.arg variable}, not both."` |
| HI-2 | `set_higher_is()` | Neither `...` nor `variable` provided | ERROR | `surveycore_error_higher_is_no_vars` | `"x" = "{.fn set_higher_is} requires at least one variable name."` |
| HI-3 | `set_higher_is()` | `direction` value is not `"better"`, `"worse"`, `"neutral"`, or `NULL` | ERROR | `surveycore_error_direction_invalid` | `"x" = "{.arg direction} must be {.or {.val {allowed}}} (or {.code NULL} to remove). Got {.val {bad}}."` |
| HI-4 | S7 validator (`survey_metadata`) | A stored `higher_is` entry is not one of `"better"`, `"worse"`, `"neutral"` (wrong type, length, `NA`, or other string) | ERROR | `surveycore_error_direction_invalid` | Layer 1, plain: `"higher_is for {v} must be better, worse or neutral."` |

### reverse_coded rows (PR 2 — 2026-05-08)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| RC-1 | `set_reverse_coded()`, `extract_reverse_coded()` | Both `...` and `variable` provided simultaneously | ERROR | `surveycore_error_reverse_coded_ambiguous_input` | `"x" = "Provide variable names via {.arg ...} or via {.arg variable}, not both."` |
| RC-2 | `set_reverse_coded()` | Neither `...` nor `variable` provided (or `variable = character(0)`) | ERROR | `surveycore_error_reverse_coded_no_vars` | `"x" = "{.fn set_reverse_coded} requires at least one variable name."` |
| RC-3 | `set_reverse_coded()` | `reverse_coded` is not `TRUE` or `FALSE` (e.g., `NA`, non-logical) | ERROR | `surveycore_error_reverse_coded_not_logical` | `"x" = "{.arg reverse_coded} must be {.code TRUE} or {.code FALSE}."` |

### diffs favorability rows (PR 3 — 2026-05-11)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| FA-1 | `get_diffs()` | `alpha` not a single numeric value strictly between 0 and 1 | ERROR | `surveycore_error_alpha_invalid` | `"{.arg alpha} must be a single numeric value strictly between 0 and 1. Got {.val {alpha}}."` |

### pool_pvals rows (2026-04-29)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| PP-1 | `pool_pvals()` | `length(results) == 0` | ERROR | `surveycore_error_pool_pvals_empty` | `"x" = "{.arg results} must be a list of length ≥ 1.", "i" = "Got an empty list."` |
| PP-2 | `pool_pvals()` | `results` is not a list (atomic vector, `NULL`, or a `data.frame`/tibble passed directly) | ERROR | `surveycore_error_pool_pvals_not_list` | `"x" = "{.arg results} must be a list of tibbles, not {.cls {class(results)[[1L]]}}.", "i" = "Got {.cls {class(results)}}.", "v" = "Wrap a single result in {.code list()} (e.g., {.code pool_pvals(list(get_diffs(...)))}). For multiple results, supply a named or unnamed list."` |
| PP-3 | `pool_pvals()` (via shared `.validate_pval_adjustment_method()` helper) | `method` is not a single string in `stats::p.adjust.methods` | ERROR | `surveycore_error_pool_pvals_invalid_method` | `"x" = "{.arg method} must be a valid method for {.fn stats::p.adjust}.", "i" = "Valid methods: {.or {.val {valid_methods}}}.", "i" = "Got {.val {method}}."` |
| PP-4 | `pool_pvals()` | One or more list elements lack a column matching `p_col` | ERROR | `surveycore_error_pool_pvals_missing_pcol` | `"x" = "All elements of {.arg results} must contain a column named {.val {p_col}}.", "i" = "Element{?s} missing the column: {.val {bad}}.", "v" = "Add the column or pass a different {.arg p_col}."` |
| PP-5 | `pool_pvals()` | One or more list elements already contain a column matching `id_col` (collision) | ERROR | `surveycore_error_pool_pvals_id_col_collision` | `"x" = "{.arg id_col} {.val {id_col}} collides with an existing column in {length(bad)} input element{?s}.", "i" = "Offending element{?s}: {.val {bad}}.", "v" = "Rename the offending column, or supply a different {.arg id_col}."` |
| PP-6 | `pool_pvals()` | After binding, one or more non-NA values of pooled `p_col` are outside `[0, 1]` | ERROR | `surveycore_error_pool_pvals_invalid_pvalues` | `"x" = "Pooled column {.val {p_col}} contains {n_bad} value(s) outside {.code [0, 1]}.", "i" = "Offending row{?s} (source / row-within-source): {.val {bad_locs}}.", "v" = "Verify that {.arg p_col} names a p-value column, not a coefficient or test statistic."` |
| PP-7 | `pool_pvals()` | `strip_within_adj = FALSE` and at least one input element already contains `new_col` | WARNING | `surveycore_warning_pool_pvals_input_pre_adjusted` | `"!" = "{length(bad)} input element{?s} already contained a column named {.val {new_col}}.", "i" = "Renamed to {.val {within_col}} per element before binding. Double-adjustment does not formally maintain FDR control.", "v" = "Set {.arg strip_within_adj = TRUE} to drop pre-existing within-call adjustments, or pass {.code pval_adj = NULL} to upstream {.fn get_*} calls."` |
| PP-8 | `pool_pvals()` | After binding, every value of `p_col` is `NA` | WARNING | `surveycore_warning_pool_pvals_no_pvalues_available` | `"!" = "All values of pooled column {.val {p_col}} are {.code NA}.", "i" = "Returning the bound tibble with all-{.code NA} {.val {new_col}}."` |

### nonprob-bootstrap-variance rows (PR 1 — class, constructor, validator)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| NB-1 | `as_survey_nonprob()` | `type` is not `"bootstrap"` | ERROR | `surveycore_error_type_invalid` | `"x" = "{.arg type} must be {.val \"bootstrap\"} for {.cls survey_nonprob} objects.", "i" = "Jackknife and other replicate types are not supported for non-probability samples. Got {.val {type}}."` |
| NB-2 | `get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`, `get_quantiles()`, `get_variance()`, `get_covariance()`, `get_diffs()`, `get_t_test()`, `get_pairwise()`, `get_effective_n()` (`method = "deff"`), `get_anova()`, `anova()` on a `survey_glm_fit`, `update()` on a `survey_glm_fit`, `survey_glm()` | A call reaches the SRS approximation on a `survey_nonprob` object with no bootstrap replicate weights. Raised once per R session: the first such call raises it, and later calls raise nothing, on any design | WARN | `surveycore_warning_nonprob_srs_fallback` | `"!" = "{.cls survey_nonprob} object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.", "i" = "Run {.fn surveywts::create_bootstrap_weights} on this design for correct SEs.", "i" = "This warning is displayed once per session."` |
| NB-3 | `as_survey_nonprob()` | `repweights` resolves to exactly 1 column | ERROR | `surveycore_error_repweights_single` | `"x" = "{.arg repweights} must name at least 2 replicate weight columns.", "i" = "Replicate variance requires >= 2 replicates. Got {.val 1}."` |
| NB-4 | `get_means()` etc. (analysis functions, bootstrap path) | >5% of replicates have NA in a domain cell for `survey_nonprob` | WARN | `surveycore_warning_domain_replicates_na` | `"!" = "{na_dropped} of {R} bootstrap replicates have no observations in this domain ({pct}% of R).", "i" = "Standard errors for this cell understate variance when more than 5% of replicates are dropped.", "i" = "Consider collapsing small domain categories or increasing R."` |
| NB-5 | `as_survey_nonprob()` | `reference_sample` is not a `survey_taylor` | ERROR | `surveycore_error_reference_sample_nonprob` | `"x" = "{.arg reference_sample} must be a {.cls survey_taylor} object.", "i" = "Got {.cls {class(reference_sample)[[1L]]}}.", "v" = "Pass the {.cls survey_taylor} object used to estimate propensity scores."` |
| NB-6 | `as_survey_nonprob()` | `calibration$bootstrap` is `FALSE` when `repweights` is present | ERROR | `surveycore_error_provenance_not_bootstrap` | `"x" = "{.arg calibration} indicates the replicate weights were not produced by re-running the adjustment procedure.", "i" = "{.code calibration$bootstrap} must be {.val TRUE} for bootstrap variance to be valid.", "v" = "Use {.fn surveywts::create_bootstrap_weights} to produce repweights with re-calibration."` |
| NB-7 | `as_survey_nonprob()` | `calibration$R` mismatches count of resolved `repweights` columns | ERROR | `surveycore_error_provenance_R_mismatch` | `"x" = "Provenance records {.val {calibration$R}} replicates but {.val {length(repweights_vars)}} replicate weight columns were found.", "i" = "The {.arg calibration} object and {.arg repweights} columns must come from the same {.fn surveywts::create_bootstrap_weights} call."` |
| NB-8 | `as_survey_nonprob()`, `as_survey_replicate()` | `rscales` has NA, negative, or non-numeric values | ERROR | `surveycore_error_rscales_na` | `"x" = "{.arg rscales} must be a non-negative numeric vector with no NA values.", "i" = "Got {sum(is.na(rscales))} NA value(s) and/or {sum(rscales[!is.na(rscales)] < 0, na.rm = TRUE)} negative value(s).", "v" = "Supply a numeric vector of length {n_rep} with all values >= 0."` |

**Updated trigger descriptions for existing rows:**

- Row 16 (`surveycore_error_repweights_empty`): trigger description extended — now fired by both `as_survey_replicate()` and `as_survey_nonprob()`.
- Row 17 (`surveycore_error_rscales_length`): trigger description extended — now fired by both `as_survey_replicate()` and `as_survey_nonprob()`.

### calibrate-survey-taylor rows (PR 1 — class, constructor, as_caldata)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| CAL-1 | `as_caldata()` | `base_weights` contains `NA`, `NaN`, or `Inf` | ERROR | `surveycore_error_caldata_weights_missing` | `"x" = "base_weights contains non-finite values ({sum(!is.finite(base_weights))} value(s))."` |
| CAL-2 | `as_caldata()` | `base_weights` contains non-positive values (or length 0) | ERROR | `surveycore_error_caldata_weights_nonpositive` | `"x" = "base_weights must be strictly positive."` |
| CAL-3 | `as_caldata()` | `g_weights` contains `NA`, `NaN`, or `Inf` | ERROR | `surveycore_error_caldata_gweights_missing` | `"x" = "g_weights contains non-finite values."` |
| CAL-4 | `as_caldata()` | `g_weights` contains non-positive values (or length 0) | ERROR | `surveycore_error_caldata_gweights_nonpositive` | `"x" = "g_weights must be strictly positive."` |
| CAL-5 | `as_caldata()` | `length(g_weights) != length(base_weights)` | ERROR | `surveycore_error_caldata_gweights_length_mismatch` | `"x" = "g_weights length ({length(g_weights)}) must equal base_weights length ({length(base_weights)})."` |
| CAL-6 | `as_caldata()` | `g_weights * sqrt(base_weights)` < `.Machine$double.eps^0.5` | ERROR | `surveycore_error_caldata_weights_near_zero` | `"x" = "g_weights * sqrt(base_weights) contains near-zero values ({sum(w_prod < .Machine$double.eps^0.5)} value(s))."` |
| CAL-7 | `as_caldata()` | `nrow(model_matrix) != length(base_weights)` | ERROR | `surveycore_error_caldata_dimension_mismatch` | `"x" = "model_matrix has {nrow(model_matrix)} rows but base_weights has length {length(base_weights)}."` |
| CAL-8 | `as_caldata()` | `model_matrix` has 0 columns | ERROR | `surveycore_error_caldata_empty_model_matrix` | `"x" = "model_matrix must have at least 1 column."` |
| CAL-9 | `as_caldata()` | `model_matrix` contains `NA`, `NaN`, or `Inf` | ERROR | `surveycore_error_caldata_model_matrix_invalid` | `"x" = "model_matrix contains non-finite values."` |
| CAL-10 | `.apply_caldata_projection()` | Any caldata element has `stage != 0L` | ERROR | `surveycore_error_caldata_within_stage_unsupported` | `"x" = "Within-PSU calibration (stage != 0) is not supported in v1."` |
| CAL-11 | `.apply_caldata_projection()` | `nrow(u) != length(cd$w)` | ERROR | `surveycore_error_caldata_projection_dimension_mismatch` | `"x" = "Calibration projection dimension mismatch.", "i" = "Linearization vector has {nrow(u)} rows; caldata {.code w} has length {length(cd$w)}.", "v" = "Use {.fn surveytidy::filter} for a domain, or set {.code design@calibration <- NULL} after removing rows."` Note: reached from `get_means()`, `get_totals()`, `get_freqs()` and, since #453, `survey_glm()` when rows were removed from a calibrated design (`subset()`, `slice()`) and `@calibration` kept its full length. |
| CAL-12 | `.apply_caldata_projection()` | NULL element found in caldata list | ERROR | `surveycore_error_caldata_invalid_element` | `"x" = "caldata element(s) {bad_idx} are NULL."` |
| CAL-13 | `update_design()` | Weight column changes on a calibrated design | WARNING | `surveycore_warning_weight_change_invalidates_calibration` | `"!" = "Weight column changed on a calibrated design."` |
| CAL-14 | `get_means()` / variance | Calibration df reduction >= design df | WARNING | `surveycore_warning_zero_df_after_calibration` | `"!" = "Calibration reduces design df ({df_design}) to {df_final}."` |
| CAL-15 | `as_survey()`, `as_survey_replicate()` | `calibration` argument is non-`NULL` but not a list | ERROR | `surveycore_error_calibration_not_list` | `"x" = "{.arg calibration} must be a list of {.fn as_caldata} outputs or {.code NULL}.", "i" = "Got {.cls {class(calibration)[[1L]]}}."` |
| CAL-16 | `as_survey()`, `as_survey_replicate()` | A list element of `calibration` fails the caldata structure check | ERROR | `surveycore_error_caldata_invalid_element` | `"x" = "Element {.val {i}} of {.arg calibration} is not a valid caldata object.", "i" = "Each element must be a named list with fields {.val qr}, {.val w}, {.val stage}, and {.val index}, produced by {.fn as_caldata}."` (reuses class from CAL-12) |

---

## Notes on Typed Errors

All `cli_abort()` calls must include a `class` argument so tests can match on
error class without depending on exact message text:

```r
cli::cli_abort(
  c("x" = "{.arg data} must be a data frame, not {.cls {class(data)}}"),
  class = "surveycore_error_not_data_frame"
)
```

Tests should use BOTH:
1. `expect_error(..., class = "surveycore_error_not_data_frame")` — tests that the right error fires
2. `expect_snapshot(error = TRUE, ...)` — tests the exact message text (golden test)

---

## Snapshot Test Policy

- Snapshot tests live in `tests/testthat/_snaps/`
- One snapshot file per source test file (e.g., `test-constructors.R` → `_snaps/test-constructors.md`)
- Run `testthat::snapshot_review()` to review and approve message text changes
- Snapshot tests are brittle to cli formatting changes — only snapshot the message
  body, not ANSI codes. Use `cli::test_that_cli()` if needed.

---

### twophase-multistage-phase2 rows (2026-11-02)

Issue #338. The two-phase variance in `R/variance-twophase.R` reads one phase
2 cluster column (`ids[[1L]]`), one strata column and one fpc column. A
multi-stage phase 2 used to build and then got a standard error from its first
stage alone (about 5.6% too small on the issue's fixture), with no condition.
Multi-stage phase 2 is refused, not supported. One class serves all three
entry points; `{fn}` names the one that raised it.

`as_survey_twophase()` needs the check on `ids2` only: `strata2` and `fpc2`
go through `.resolve_single_col()`, which already refuses more than one column
with `surveycore_error_strata_multiple` and `surveycore_error_fpc_multiple`.
`from_svydesign()` counts the stages of the phase 2 `id`, `strata` and `fpc`
formulas in `x$phase2$call`, or the columns of the evaluated cluster, strata
and population-size slots when there is no call. `survey` 4.5 refuses more
`strata` or `fpc` stages than `id` stages, so a multi-stage `strata` or `fpc`
always comes with a multi-stage `id`. The `survey_twophase` validator checks
the `ids`, `strata` and `fpc` keys of `@variables$phase2`, which covers the
exported class constructor and every `@variables` assignment.
`update_design()` refuses every `survey_twophase` already.

**Variable bindings.** `{fn}` = `as_survey_twophase`, `from_svydesign` or
`survey_twophase`. `{multi}` = the arguments that name more than one stage:
`ids2` from the constructor; any of `id`, `strata`, `fpc` from
`from_svydesign()`; any of `ids`, `strata`, `fpc` from the validator.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-3 | `as_survey_twophase()`, `from_svydesign()` (twophase), S7 validator (`survey_twophase`) | Phase 2 has more than one sampling stage: `ids2` resolves to more than one column; a phase 2 `id`, `strata` or `fpc` of a `survey` two-phase object has more than one stage; or `@variables$phase2$ids`, `$strata` or `$fpc` holds more than one name. Checked in the constructor directly after `ids2` is resolved, in `from_svydesign()` before phase 1 is converted | ERROR | `surveycore_error_twophase_multistage_phase2` | `"x" = "{.fn {fn}} does not support a multi-stage phase 2.", "i" = "{.arg {multi}} {cli::qty(length(multi))}{?names/name} more than one phase 2 sampling stage, and the two-phase variance uses only the first, so the standard error would be wrong.", "v" = "Use a single-stage phase 2: one cluster, one strata and one fpc column. Multi-stage phase 2 is not supported."` |

## Coverage Map

Which test files cover which error table rows:

| Test File | Error Rows Covered |
|-----------|-------------------|
| `test-constructors.R` | 1–24, 23b, 56–61, 88–91, 13b; DM-7a, DM-7b, DM-7c, DM-7d (constructor promotion — the four `surveycore_warning_dataset_metadata_dropped` message variants) |
| `test-constructor-transformations.R` | TR-1 |
| `test-constructor-column-flags.R` | CA-1 |
| `test-variance-twophase.R` | 63 |
| `test-validators.R` | 27–35 |
| `test-metadata-system.R` | 27–30, M-2/M-7, M-3–M-15 |
| `test-s7-classes.R` | 31–35, 37–39; DM-1a, DM-2a, DM-3a, DM-4a, DM-5a, DM-6c (`survey_metadata` validator — Layer 1) |
| `test-update-design.R` | 36 |
| `test-analysis-helpers.R` | 45, 45a, 45b, 46 (direct unit tests on `.validate_shared_args()` and `.apply_decimals()`); 64 (`.check_unsupported_class()` and `.build_meta()` fallback); also integration-checked in per-function files |
| `test-analysis-freqs.R` | 45, 45a, 45b, 46, 49, 50, 52, 53, 55 |
| `test-analysis-means.R` | 43, 45, 45a, 45b, 46, 49, 50, 54 |
| `test-analysis-totals.R` | 43, 45, 45a, 45b, 46, 49, 50, 54 |
| `test-analysis-corr.R` | 43, 44, 45, 45a, 45b, 46, 49, 50, 51, 54 |
| `test-analysis-quantiles.R` | 45, 45a, 45b, 46, 47, 49, 50, 54 |
| `test-analysis-ratios.R` | 43, 45, 45a, 45b, 46, 48, 49, 50, 54 |
| `test-glm.R` | 64 (via `.check_unsupported_class()`), 65–74, 77, 82–87 (Layer 3 dual pattern); S7 validator errors in Section 3.3 (class= only, not in this table) |
| `test-glm-methods.R` | 76 |
| `test-glm-clean.R` | 75, 84 |
| `test-metadata-infer.R` | 78, 79, 80 |
| `test-analysis-diffs.R` | 43 (reused), 45/45a/45b/46 (reused), 49 (reused), 64 (reused), 81 (reused), 92–100 (new), FA-1 (new) |
| `test-analysis-diffs-helpers.R` | .stars_pval() and .apply_name_style(exclude) tests |
| `test-glm-anova.R` | A-1 (reused row 75), A-2..A-5, A-7..A-19 (new); 45b, 46 (reused via `.validate_decimals_namestyle()`) |
| `test-survey-collection.R` | C1, C2, C2a, C3, C4, C8, C15 |
| `test-survey-collection-dispatch.R` | C5, C6, C7, C9, C10, C11, C12, C13, C14 |
| `test-glm-anova-numerical.R` | numerical parity tests vs `survey` package (no new error rows) |
| `test-glm-anova-dispatch.R` | A-21, A-22, A-23, A-24, A-25 (polymorphic dispatch for `get_anova()`) |
| `test-analysis-pool-pvals.R` | PP-1, PP-2, PP-3, PP-4, PP-5, PP-6, PP-7, PP-8 |
| `test-effective-n.R` | EN-1, EN-2, EN-3, EN-4 |
| `test-metadata-system.R` | HI-1, HI-2, HI-3, HI-4 (PR 1 — higher_is; HI-4 from #387); RC-1, RC-2, RC-3 (PR 2 — reverse_coded); M-16, M-17 (var-extension-slot) |
| `test-calibration.R` | CAL-15, CAL-16 |
| `test-analysis-methods-coef-vcov.R` | SCR-1, SCR-3, SCR-W1, SCR-W3, SCR-W4 |
| `test-dataset-metadata.R` | DM-1b, DM-2b, DM-3b, DM-4b, DM-5b, DM-6a, DM-6b, DM-8, DM-9; M-3, M-4, M-5, M-12, M-14, M-15 (dataset-metadata variants) |
| `test-conversion.R` | CN-1, CN-3 |

### coef-vcov-methods rows (2026-06-22)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| SCR-1 | `coef.survey_result()`, `vcov.survey_result()`, `SE.survey_result()`, `confint.survey_result()` | Object is `survey_t_test` or `survey_pairwise` (unsupported), OR `attr(object, ".survey_result")` is `NULL` (attribute absent), OR estimate column not found (broom rename), OR wide-format `survey_corr` | ERROR | `surveycore_error_result_method_unsupported` | Template 1 (unsupported class): `"x" = "{.fn {fn_name}} is not supported for {.cls {class(object)[1L]}} objects.", "i" = "These result types have dedicated columns ({.field estimate}, {.field se}, {.field t_stat}, {.field df}, {.field p_value}). Access them directly.", "v" = "Use {.code result$estimate}, {.code result$se}, etc."` / Template 2 (absent attribute): `"x" = "{.fn {fn_name}} requires a {.cls survey_result} built with {.fn get_means}, {.fn get_totals}, or another supported {.fn get_*} function.", "i" = "The {.code .survey_result} metadata attribute is absent."` / Template 3 (broom rename): `"x" = "{.fn {fn_name}} cannot find estimate column {.field {estimate_col}} in {.cls {class(object)[1L]}}.", "i" = "Column was renamed by {.code name_style = \"broom\"}. The original column name {.field {estimate_col}} is stored in {.code attr(x, '.survey_result')$estimate_cols}.", "v" = "Call {.fn coef} before applying {.code name_style = \"broom\"}, or access the estimate directly."` / Template 4 (wide-format corr): `"x" = "{.fn {fn_name}} is not supported for wide-format {.cls survey_corr} objects.", "i" = "Wide-format correlation results do not have an {.code estimate_cols} mapping.", "v" = "Use {.code format = \"long\"} in {.fn get_corr} before calling {.fn {fn_name}}."` / Template 5 (more than one estimate column; added 2026-12-07, replacing a bare `stop()`; every `get_*()` function sets one column, so only a hand-edited attribute reaches it): `"x" = "{.fn {fn_name}} does not support a result with more than one estimate column.", "i" = "The {.code .survey_result} attribute names {length(sr$estimate_cols)} estimate columns: {.field {sr$estimate_cols}}."` |
| SCR-3 | `confint.survey_result()` | `df` stored in `.survey_result` attribute is `NA` or finite and ≤ 0 | ERROR | `surveycore_error_invalid_df` | `"x" = "Design degrees of freedom must be positive (got {.val {df}}).", "i" = "The {.code .survey_result} attribute was constructed with {.code df = {df}}.", "v" = "Ensure the survey design has at least one degree of freedom."` |
| SCR-4 | `confint.survey_result()` | `parm` is logical and its length differs from `length(coef(object))`. Added 2026-12-07, replacing a bare `stop()` | ERROR | `surveycore_error_parm_length_mismatch` | `"x" = "A logical {.arg parm} must have the same length as {.code coef(object)}.", "i" = "{.arg parm} has length {length(parm)}; {.code coef(object)} has length {p}."` |
| SCR-5 | `confint.survey_result()` | A `get_quantiles()` result that stores a Woodruff interval, and `level` differs from the `conf_level` the result was computed at. The Woodruff interval cannot be rebuilt from the SE. Added 2026-12-15 (#458) | ERROR | `surveycore_error_confint_level_unavailable` | `"x" = "{.fn confint} cannot compute a Woodruff interval at {.arg level} {.val {level}}.", "i" = "A {.fn get_quantiles} result stores the interval at its {.arg conf_level}, {.val {stored}}.", "v" = "Call {.code confint(result)} with no {.arg level}, or re-run {.fn get_quantiles} with {.code conf_level = {level}}."` |
| SCR-W5 | `confint.survey_result()` | A `get_quantiles()` result that stores no Woodruff interval, because a surveycore version before issue #458 built it. `confint()` returns the symmetric t interval on the SE it gave before. Added 2026-12-15 (#458) | WARNING | `surveycore_warning_confint_no_stored_interval` | `"!" = "This {.fn get_quantiles} result stores no Woodruff interval, so {.fn confint} returns a symmetric interval on the SE.", "i" = "The result was built by a surveycore version before the stored interval was added. Its {.field ci_low} and {.field ci_high} columns can differ.", "v" = "Re-run {.fn get_quantiles} to get the Woodruff interval."` |
| SCR-W1 | `vcov.survey_result()` | Result has p > 1 parameters, an `se` column, and no stored joint covariance (every result other than `get_freqs()`/`get_totals()` on a Taylor or replicate design, or a stored matrix that no longer matches the rows); off-diagonal elements are `NA_real_` | WARNING | `surveycore_warning_vcov_incomplete` | `"!" = "Off-diagonal elements of {.fn vcov} are {.code NA_real_} for this {.cls {class(object)[1L]}} result.", "i" = "No joint covariance is stored for it; only the diagonal variances are available.", "i" = "Use {.code diag(vcov(result))} for the variances, or {.code result$se} directly."` |
| SCR-W2 | `vcov.survey_result()` | **Retired (issue #200).** Was raised when off-diagonal elements were structural zeros. No code raises it: `vcov()` now returns the stored joint covariance, or `NA_real_` off-diagonals with SCR-W1 | WARNING | `surveycore_warning_vcov_diagonal_only` | — |
| SCR-W3 | `confint.survey_result()` | `parm` character vector contains `NA` elements | WARNING | `surveycore_warning_parm_na` | `"!" = "{.arg parm} contains {.val {sum(is.na(parm))}} {.code NA} element(s).", "i" = "{.code NA} elements are dropped before parameter selection."` |
| SCR-W4 | `confint.survey_result()` | `parm` character vector contains names not found in `names(coef(object))` | WARNING | `surveycore_warning_parm_unmatched` | `"!" = "{.arg parm} contains {.val {sum(is.na(m))}} name(s) not found in {.fn coef} output.", "i" = "Unmatched names: {.val {parm[is.na(m)]}}.", "i" = "These parameters are dropped. Check {.code names(coef(result))} for valid names."` |

### doc-fixes rows (2026-06-05)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| DF-1 | `update.survey_glm_fit` | `object@call` is `NULL` | ERROR | `surveycore_error_update_no_call` | `"Cannot update {.cls survey_glm_fit}: {.field @call} is NULL."` |
| DF-2 | S7 validator (`survey_collection`) | `@surveys` list has missing/empty/NA names | ERROR | `surveycore_error_collection_unnamed` | `"All surveys in the collection must be named."` (renamed from `surveycore_error_collection_empty` — distinct from the empty-list condition) |
| DF-3 | `remove_survey()` | `name` not a character vector | ERROR | `surveycore_error_invalid_name_type` | `"{.arg name} must be a character vector, not {.cls {class(name)[[1L]]}}."` |
| DF-4 | `.vcov_pair_taylor()` / `.svy_onestrat()` | unknown `lonely.psu` value | ERROR | `surveycore_error_lonely_psu_unknown_option` | `"Unknown {.arg lonely.psu} value: {.val {lonely.psu}}."` |
| DF-5 | `extract_sata()` | `fill` is not `FALSE` or `NULL` | ERROR | `surveycore_error_fill_not_logical` | `"{.arg fill} must be {.code FALSE} or {.code NULL}."` |
| DF-6 | `.svy_onestrat()` | stratum with one PSU + `lonely.psu = "fail"` | ERROR | `surveycore_error_lonely_psu` | `"Stratum {.val {stratum}} has only one PSU at stage {stage}."` |
| DF-7 | `.svy_rep_var()` | all replicate thetas are `NA` | ERROR | `surveycore_error_all_replicates_na` | `"All replicates produced NA estimates."` |

### dataset-level-metadata rows (2026-08-19)

Layer 1 rows (the `survey_metadata` S7 validator) carry plain one-line text,
not the CLI x/i/v register — the C1 / C4 / G1 precedent. Test them with
`expect_error(class = ...)` plus `expect_error(regexp = ...)`; never with a
snapshot. Layer 3 rows use the full CLI register and the dual test pattern.

**Variable bindings.** `{key}` = the offending key name; `{value}` = the
offending value; `{n_bad}` = count of unnamed or blank entries; `{dupes}` =
the duplicated names; `{valid_keys}` = the six canonical key names;
`{suggestion}` = the nearest valid key (bound only when the hint condition
holds); `{expected}` = one of two fixed strings — `"a single non-NA character
string"` (character keys) or `"a Date scalar or an ISO 8601 date string
(YYYY-MM-DD)"` (date keys); `{start}` / `{end}` = the effective ISO-formatted
dates.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|----------|-----------|-------|-------------|----------------------|
| DM-1a | S7 validator (`survey_metadata`) — fires on direct construction and on `@<-` | An element of `@dataset_metadata` has no name, an `NA` name, or an empty name | ERROR | `surveycore_error_dataset_metadata_unnamed` | Layer 1, plain: `"All dataset metadata entries must have a non-empty name."` |
| DM-1b | `set_dataset_metadata()` (Convention 3) | A key name is `NA` or `""` | ERROR | `surveycore_error_dataset_metadata_unnamed` | `"x" = "All dataset metadata keys must have a non-empty name.", "i" = "Found {n_bad} unnamed or blank-named entr{?y/ies}."` |
| DM-2a | S7 validator (`survey_metadata`) | A key name is duplicated | ERROR | `surveycore_error_dataset_metadata_duplicate_key` | Layer 1, plain: `"Duplicate dataset metadata key(s): {dupes_txt}."` (`dupes_txt` is the duplicated names collapsed with `", "`) |
| DM-2b | `set_dataset_metadata()` | A key name appears twice in one call (after the `dates` alias resolves) | ERROR | `surveycore_error_dataset_metadata_duplicate_key` | `"x" = "Duplicate dataset metadata key{?s}: {.val {dupes}}.", "i" = "Each key must appear exactly once."` |
| DM-3a | S7 validator (`survey_metadata`) | A character key (`survey_name`, `data_name`, `vendor`, `field_period`) has the wrong type, length != 1, or is `NA`; or any element of `@dataset_metadata` is `NULL` | ERROR | `surveycore_error_dataset_metadata_bad_type` | Layer 1, plain: `"Dataset metadata key {key} must be a single non-NA character string."` |
| DM-3b | `set_dataset_metadata()` and the four character-key wrappers (`set_survey_name()`, `set_data_name()`, `set_vendor()`, `set_field_period()`) | Same condition, raised at the setter by `.check_dataset_key_value(mode = "error")` | ERROR | `surveycore_error_dataset_metadata_bad_type` | `"x" = "Dataset metadata key {.val {key}} must be {expected}, not {.cls {class(value)[[1L]]}} of length {length(value)}.", "v" = "Supply a single non-NA character value, or {.code NULL} to delete the key."` |
| DM-4a | S7 validator (`survey_metadata`) | Both dates are present and `field_start` is after `field_end` | ERROR | `surveycore_error_field_dates_reversed` | Layer 1, plain: `"field_start is after field_end."` |
| DM-4b | `set_dataset_metadata()`; `set_field_dates()` | Effective `field_start` is after effective `field_end` (three-way effective-pair rule) | ERROR | `surveycore_error_field_dates_reversed` | `"x" = "{.val field_start} ({start}) is after {.val field_end} ({end}).", "v" = "Swap the two dates, or correct the wrong one."` |
| DM-5a | S7 validator (`survey_metadata`) | A stored key is not one of the six canonical keys | ERROR | `surveycore_error_dataset_key_unknown` | Layer 1, plain: `"Unknown dataset metadata key: {key}."` |
| DM-5b | All six dataset-metadata setters and all six extractors | A supplied or requested key is not one of the six canonical keys | ERROR | `surveycore_error_dataset_key_unknown` | `"x" = "{.val {key}} is not a dataset metadata key.", "i" = "Valid keys: {.val {valid_keys}}."` — plus, when the lowercased key is within Levenshtein distance 1 of a valid key: `"i" = "Did you mean {.val {suggestion}}?"` — plus, when the key is `dates` with a non-`NULL` value: `"i" = "The legacy {.val dates} attribute maps to {.val field_period}.", "v" = "Use {.fn set_field_period}, or {.code dates = NULL} to delete."` |
| DM-6a | `set_dataset_metadata()` only (shared checker with `key_style = "val"`; the wrappers pre-validate, so a delegated date value is already a `Date`) | A `field_start` / `field_end` value fails `.coerce_field_date()` | ERROR | `surveycore_error_field_date_invalid` | `"x" = "{.val {key}} must be {expected}, not {.cls {class(value)[[1L]]}} of length {length(value)}.", "i" = "Got {.val {value}}."` — plus, when the value is `NA`: `"i" = "The value is NA."` |
| DM-6b | `set_field_dates()` (shared checker with `key_style = "arg"` and the wrapper's own `call`) | Same condition, naming the function's own argument | ERROR | `surveycore_error_field_date_invalid` | `"x" = "{.arg {key}} must be {expected}, not {.cls {class(value)[[1L]]}} of length {length(value)}.", "i" = "Got {.val {value}}."` — same NA bullet. (`{key}` is `field_start` or `field_end`, which is both the key and the argument name.) |
| DM-6c | S7 validator (`survey_metadata`) | A date key's stored value is not a non-`NA` `Date` of length 1 (the validator accepts stored values only, so an ISO string is rejected here) | ERROR | `surveycore_error_field_date_invalid` | Layer 1, plain: `"Dataset metadata key {key} must be a Date scalar."` |
| DM-7a | Constructor promotion (`as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()`) via `.promote_dataset_metadata()` | One of the six canonical whole-frame attributes has a wrong-typed, `NA`, unparseable, or length > 1 value; the key is skipped and construction proceeds | WARN | `surveycore_warning_dataset_metadata_dropped` | `"!" = "Dataset attribute {.field {key}} has an invalid value and was not promoted.", "i" = "Expected {expected}; got {.cls {class(value)[[1L]]}} of length {length(value)}.", "v" = "Fix the attribute on the data frame, or set the key later with {.fn set_dataset_metadata}."` |
| DM-7b | Constructor promotion | One of the six canonical whole-frame attributes has a zero-length value; the key is skipped. Loss is signalled, never silent — only an ABSENT attribute is skipped silently | WARN | `surveycore_warning_dataset_metadata_dropped` | `"!" = "Dataset attribute {.field {key}} has a zero-length value and was not promoted.", "v" = "Set a single non-NA value, or remove the attribute."` |
| DM-7c | Constructor promotion | After per-key coercion both dates are present and `field_start` is after `field_end`; BOTH date keys are dropped with ONE warning (the validator would reject the pair, so promotion must not write it) | WARN | `surveycore_warning_dataset_metadata_dropped` | `"!" = "Dataset attributes {.field field_start} and {.field field_end} are reversed ({start} is after {end}); neither was promoted.", "v" = "Correct the dates on the data frame, or set them later with {.fn set_field_dates}."` |
| DM-7d | Constructor promotion | The legacy `dates` attribute has ANY invalid value (wrong type, zero-length, or length > 1); the key is skipped. Takes precedence over DM-7a and DM-7b for the `dates` name, so the remedy points at `field_period` rather than at the rejected legacy name | WARN | `surveycore_warning_dataset_metadata_dropped` | `"!" = "Legacy dataset attribute {.field dates} has an invalid value and was not promoted to {.val field_period}.", "v" = "Set the period with {.fn set_field_period}."` |
| DM-8 | All six dataset-metadata setters | The survey object was restored from a file written by surveycore <= 1.1.0, so its stored class lacks the `dataset_metadata` property | ERROR | `surveycore_error_dataset_metadata_unavailable` | `"x" = "This object cannot store dataset metadata.", "i" = "It was created by surveycore <= 1.1.0, before the {.field dataset_metadata} property existed.", "v" = "Rebuild the object with {.fn as_survey} (or the matching constructor), then set the metadata."` |
| DM-9 | `extract_dataset_metadata()` | A `...` element is a call, including a tidyselect helper such as `all_of()` | ERROR | `surveycore_error_dataset_key_not_name` | `"x" = "{.arg ...} must contain bare key names or strings.", "i" = "Tidy-select helpers do not apply here: a dataset metadata key is not a column.", "v" = "Use bare names ({.code vendor}), strings ({.val vendor}), or the {.arg key} argument."` |

**Updated trigger descriptions for existing rows:**

- Rows M-3 (`surveycore_error_setter_ambiguous`), M-4
  (`surveycore_error_setter_empty`), M-5
  (`surveycore_error_setter_mismatched_lengths`), M-12
  (`surveycore_error_setter_mixed_dots`), and M-14
  (`surveycore_warning_setter_empty_variables`): the message text of these
  five convention classes is parameterized per calling function.
  `.parse_setter_input()` gains `name_arg_name`, `pair_noun`,
  `example_pairs`, and `container_noun`, whose defaults render the canonical
  templates byte-identically. `set_dataset_metadata()` passes
  `name_arg_name = "key"`, `pair_noun = "key-value"`,
  `container_noun = "list"`, and its own `example_pairs`, so its messages read
  `key` / `key-value` / `a named list in ...` in place of `variable` /
  `variable-label` / `a named vector in ...`. The seven per-variable setters
  keep their 1.1.0 text unchanged.
- Row M-4 also carries two wrapper-level variants, stated on the row itself:
  the four scalar convenience setters and `set_field_dates()` emit their own
  `surveycore_error_setter_empty` message naming the calling function and its
  missing argument, not the general key-value template.
- Row M-3 also carries an `extract_dataset_metadata()` variant, stated on the
  row itself: both `...` and `key` supplied.
- Row M-15 (`surveycore_error_fill_invalid`): the shared fill validator gains
  a widening parameter. Its default keeps the existing extractors' two-value
  message byte-identical; `extract_dataset_metadata()` passes the widened
  mode, whose message lists `NULL`, `NA`, and `NA_character_` as valid.

The construction-promotion warning class
(`surveycore_warning_dataset_metadata_dropped`) and its message variants land
with the promotion PR.

### var-extension-slot rows (2026-08-27)

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| M-16 | `set_var_extra()` | A value passed for one variable is non-`NULL` and is not a list, OR is a non-empty list whose top-level names are missing, empty-string, or duplicated | ERROR | `surveycore_error_var_extra_not_list` | `"x" = "Extension slot content for {.field {var_name}} must be a list or {.code NULL}, not {.cls {class(content)[[1L]]}}.", "i" = "surveycore stores {.arg extra} as-is and does not validate its values, but every top-level entry must be named.", "v" = "Pass a named list, e.g. {.code set_var_extra(x, {var_name} = list(role = \"free_text\"))}."` |
| M-17 | `set_var_extra()` | Convention 3, exactly one variable, and `extra` itself is a named list of length 1 (payload not wrapped in an outer list) | ERROR | `surveycore_error_var_extra_ambiguous_wrap` | `"x" = "{.arg extra} for a single variable must be wrapped in an outer list.", "i" = "{.code extra = list(role = \"free_text\")} is ambiguous with a length-1 outer list.", "v" = "Use {.code extra = list(list(role = \"free_text\"))} instead."` |

`set_var_extra()` and `extract_var_extra()` otherwise reuse the shared unified-setter/extractor error and warning classes already in this table: `surveycore_error_setter_ambiguous` (M-3), `surveycore_error_setter_empty` (M-4), `surveycore_error_setter_mismatched_lengths` (M-5), `surveycore_error_format_invalid` (M-6), `surveycore_warning_var_not_found` (M-2/M-7), `surveycore_error_setter_mixed_dots` (M-12), `surveycore_warning_setter_empty_variables` (M-14), `surveycore_error_fill_invalid` (M-15), and `surveycore_error_not_survey_or_df` (row 78). Per the dataset-level-metadata update above, these reused classes are now parameterized in `.parse_setter_input()` (`name_arg_name`, `pair_noun`, `example_pairs`, `container_noun`); the seven per-variable setters — including `set_var_extra()` — keep the pre-parameterization defaults, so their message text is unchanged.

### svydesign-replicate-bridge rows (2026-09-04)

All four errors and the warning are user-facing conversion conditions raised by
an exported function, so they carry the full CLI x/i/v register.
Row 62 (`surveycore_warning_twophase_method_unknown`) and row 89
(`surveycore_warning_fpc_partial_stages`) are the precedent for a
`surveycore_warning_*` class raised when a design detail cannot cross a
conversion route intact.

**Variable bindings.** `{n_rep}` = the number of columns in the expanded
replicate matrix; `{n_names}` = the number of usable, distinct replicate column
names the route resolved — a usable name is non-`NA` and non-empty;
`{collisions}` = the generated names that already name a column of the design
data; `{n_collisions}` = how many of them there are; `{fpc_var}` = the name of
the dropped FPC column; `{rep_type}` = the replicate
type the `survey` design records; `{accepted}` = the nine replicate types
`as_survey_replicate()` accepts.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CB-1 | `from_svydesign()` (replicate) | The route cannot resolve one usable, distinct name per replicate column — an empty-string name, or a repeated name | ERROR | `surveycore_error_repweights_names_lost` | `"x" = "The {.pkg survey} design has {n_rep} replicate weight column{?s} but {n_names} usable column name{?s}.", "i" = "{.fn from_svydesign} needs one name per replicate column to store the weights in the design data.", "v" = "Rebuild the design with {.fn survey::svrepdesign} and pass {.arg repweights} as a data frame with one named column per replicate."` |
| CB-2 | `from_svydesign()` (replicate) | The route generated the replicate column names, and one or more of them already names a column of the design data | ERROR | `surveycore_error_repwt_name_collision` | `"x" = "{.fn from_svydesign} cannot store the replicate weights under generated names.", "i" = "The design data already {cli::qty(n_collisions)}{?has a column/has columns} named {.field {collisions}}.", "i" = "A generated name reaches the data when an earlier conversion left its replicate columns there.", "v" = "Rename the conflicting {cli::qty(n_collisions)} column{?s} in the design data, then convert again."` |
| CB-3 | `as_svydesign()` (replicate) | `@variables$fpc` names a column and `@variables$fpc_applied` is `NULL` (trigger narrowed by #320; see the replicate-fpc-applied block); the FPC is omitted from the `survey::svrepdesign()` call | WARN | `surveycore_warning_replicate_fpc_dropped` | `"!" = "{.fn as_svydesign} dropped the finite population correction column {.field {fpc_var}}.", "i" = "The design does not record whether the correction is already inside the replicate scales or weights.", "i" = "{.fn survey::svrepdesign} takes one FPC value per replicate, and a {.cls survey_replicate} design records one value per row.", "i" = "surveycore's replicate variance does not read the FPC, so the returned design reproduces surveycore's own standard errors.", "v" = "Call {.fn survey::svrepdesign} directly with {.arg fpc} to apply a per-replicate correction."` |
| CB-4 | `as_svydesign()` (replicate) | `@variables$type` is `"Fay"` and `@variables$rho` is absent, `NULL`, or not a single finite number in `[0, 1)`. A design built before surveycore stored `rho` has no such key. | ERROR | `surveycore_error_fay_rho_unrecoverable` | `"x" = "{.fn as_svydesign} cannot export this {.val Fay} design: it records no usable {.arg rho}.", "i" = "{.fn survey::svrepdesign} requires {.arg rho} for {.code type = \"Fay\"}.", "i" = "A {.val Fay} design built before surveycore stored {.arg rho} records none.", "v" = "Rebuild the design with {.code as_survey_replicate(type = \"Fay\", rho = )}."` |
| CB-5 | `from_svydesign()` (replicate) | `x$type` is not one of the nine replicate types `as_survey_replicate()` accepts — `survey::as.svrepdesign()` also produces `"subbootstrap"` and `"mrbbootstrap"` | ERROR | `surveycore_error_replicate_type_unsupported` | `"x" = "The {.pkg survey} design records replicate type {.val {rep_type}}, which surveycore does not accept.", "i" = "surveycore accepts {.val {accepted}}.", "v" = "Rebuild the design with {.fn survey::as.svrepdesign} and an accepted type, then convert it again."` |

CB-4 was restated by issue #243: the export route reads `rho` from
`@variables$rho` and no longer derives it from the scale.

**Updated trigger descriptions for existing rows:**

- Row 2 (`surveycore_error_empty_data`): trigger description extended — now
  also fired by `from_svydesign()` on a `survey::svrepdesign` object whose data
  has 0 rows. That route raises the class with a conversion-register message of
  its own; it does not reuse the `{.arg data}` template.
- Row 16 (`surveycore_error_repweights_empty`): trigger description extended —
  now also fired by `as_svydesign()` on a `survey_replicate` whose
  `@variables$repweights` has length 0.

### as-svydesign-bridge rows (2026-09-09)

Both rows belong to the `as_svydesign()` dispatch chain. CN-1 records a class
that already existed and was never entered in this table. CN-3 is new.

**The ID `CN-2` is not used, and the gap is deliberate.** It held the dropped
replicate FPC warning, which shipped in the `svydesign-replicate-bridge` arc as
row CB-3 above, with the same class name,
`surveycore_warning_replicate_fpc_dropped`. That row's `"v"` bullet is the
better remedy, so CN-2 was dropped rather than filled. Do not reuse the ID. The
CB block above skips CB-2 to CB-5 on the same reading.

`CN` is the prefix for conversion. `CV` is covariance.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CN-1 | `as_svydesign()`, `as_tbl_svy()`, `survey_data()`, `survey_weighting_history()` | `x` does not inherit `survey_base` | ERROR | `surveycore_error_not_survey_object` | `"x" = "{.arg x} must be a survey design object.", "i" = "Got {.cls {class(x)[[1L]]}}."` — raised from `.check_survey_object()` in `R/utils.R` |
| CN-3 | `as_svydesign()`, `as_tbl_svy()` | `x` is a `survey_nonprob` design with no replicate weights, and the conversion takes the plain route | WARNING | `surveycore_warning_nonprob_srs_conversion` | `"!" = "{.cls survey_nonprob} object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.", "i" = "The returned {.pkg survey} object records nothing about the approximation, so no later call warns again.", "v" = "Run {.fn surveywts::create_bootstrap_weights} on this design, then convert the design it returns."` |

CN-3 is a distinct class from row NB-2
(`surveycore_warning_nonprob_srs_fallback`) and not a re-emission of it. NB-2
describes `get_*()` behaviour on a surveycore design; CN-3 describes an object
leaving surveycore's hands. Its first bullet repeats NB-2's word for word, so
one concept keeps one phrasing.

### replicate-fay-rho rows (2026-09-30)

Issue #243. `as_survey_replicate()` gains `rho`, the Fay shrinkage factor.
All four rows are user-facing constructor conditions, so they carry the full
CLI x/i/v register. `FR` is the prefix for Fay `rho`. `TP` is the prefix
for the two-phase row TP-1, which the same issue adds. Row CB-4 above is
restated for this work in the same PR that ships the code; its new text is
fixed in the `replicate-fay-rho` spec.

**Variable bindings.** `{rho_txt}` = the supplied `rho` as text:
`paste(format(utils::head(rho, 5L)), collapse = ", ")`, or `"a value of
length 0"` when `length(rho)` is 0; `{rho_cls}` = `class(rho)[[1L]]`;
`{type}` = the replicate type after `match.arg()`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| FR-1 | `as_survey_replicate()` | `type` is `"Fay"` and `rho` is `NULL` (not supplied, or supplied as `NULL`) | ERROR | `surveycore_error_fay_rho_missing` | `"x" = "{.code type = \"Fay\"} requires {.arg rho}.", "i" = "{.arg rho} is the Fay shrinkage factor the replicate weights were built with, and the Fay scale {.code 1 / (R * (1 - rho)^2)} needs it.", "v" = "Pass the value the survey's technical documentation gives, for example {.code rho = 0.5}."` |
| FR-2 | `as_survey_replicate()` | `type` is `"Fay"` and `rho` is not `NULL` and is not one finite number in `[0, 1)`: not numeric (logical and character included), a `dim` attribute (a 1 x 1 matrix or array), length other than 1, `NA`, `NaN`, infinite, below 0, or 1 or more | ERROR | `surveycore_error_fay_rho_invalid` | `"x" = "{.arg rho} must be a single finite number in {.code [0, 1)}.", "i" = "Got {.cls {rho_cls}}: {rho_txt}.", "v" = "Pass the Fay shrinkage factor as one number, for example {.code rho = 0.5}."` |
| FR-3 | `as_survey_replicate()` | `type` is not `"Fay"` and `rho` is not `NULL`. The design stores `rho = NULL` | WARN | `surveycore_warning_rho_ignored` | `"!" = "{.arg rho} applies only to {.code type = \"Fay\"} and was ignored.", "i" = "The design has type {.val {type}} and stores no {.arg rho}.", "v" = "Remove {.arg rho}, or use {.code type = \"Fay\"} if the replicate weights are Fay weights."` |
| TP-1 | `as_survey_twophase()` | `phase1` is a `survey_replicate`, of any replicate type. Checked directly after row 19 and before every `subset` check. Decision S9 of issue #243; reverses PR #74 | ERROR | `surveycore_error_twophase_replicate_phase1` | `"x" = "{.fn as_survey_twophase} does not accept a {.cls survey_replicate} phase 1.", "i" = "Phase 1 variance for a replicate design is not implemented, and {.pkg survey} has no two-phase design with a replicate phase 1.", "v" = "Build phase 1 with {.fn as_survey} from the design's cluster, strata and weight columns."` |

### replicate-supplied-args rows (2026-10-01)

Issue #255. `RS` is the prefix for replicate supplied arguments. RS-1 is the
single class for "the replicate type ignores this argument": one warning
names every discarded argument in its bullet. RS-2 adds a call site to an
existing class. RS-3 records the `as_survey_nonprob()` site of the same class,
which shipped without a register row.

**Variable bindings.** `{ignored}` = the discarded argument names, in the
order `"scale"`, `"rscales"`; `{n_ignored}` = `length(ignored)`; `{type}` =
the replicate type after `match.arg()`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| RS-1 | `as_survey_replicate()` | `type` is `"BRR"`, `"JK2"`, `"ACS"` or `"successive-difference"` and `scale` is not `NULL`; or `type` is `"JK2"`, `"ACS"` or `"successive-difference"` and `rscales` is not `NULL`. One warning names every discarded argument. The design stores the type's own `scale` and `rscales = NULL`. No warning when neither is supplied (D8). Also carried as the second class of FR-3 | WARN | `surveycore_warning_replicate_arg_ignored` | `"!" = "{.arg {ignored}} {?has/have} no effect for this replicate type and {?was/were} ignored.", "i" = "For type {.val {type}}, the design stores the type's own {cli::qty(n_ignored)}value{?s}, as {.fn survey::svrepdesign} does.", "v" = "Remove {.arg {ignored}} from the call."` |
| RS-2 | `as_survey_replicate()` | `type` is `"JKn"` and `rscales` is `NULL`. Checked after the `rscales` length and value checks and before the `rho` step | ERROR | `surveycore_error_stratified_jk_rscales_unset` | `"x" = "{.code type = \"JKn\"} requires {.arg rscales}.", "i" = "JKn replicate weights are combined weights, so the stratum factor {.code (n_h - 1) / n_h} reaches the variance only through {.arg rscales}. {.fn survey::svrepdesign} refuses the same input.", "v" = "Pass {.arg rscales} with one entry per replicate column: {.code (n_h - 1) / n_h}, where {.code n_h} is the number of PSUs in the stratum the replicate drops a PSU from."` |
| RS-3 | `as_survey_nonprob()` | `type` is `"JK2"` or `"JKn"` and `rscales` is `NULL`. Shipped before this work; recorded here | ERROR | `surveycore_error_stratified_jk_rscales_unset` | `"x" = "{.arg type} = {.val {type}} requires explicit {.arg rscales}.", "i" = "Stratified jackknife rscales are stratum-specific: {.code (n_h - 1) / n_h}. Supplying {.code NULL} would silently use {.code rep(1, R)}, which is statistically incorrect for JK2/JKn.", "v" = "Compute {.code rscales} as {.code (n_h - 1) / n_h} where {.code n_h} is the number of units in stratum {.code h}, indexed to replicate order."` |

**Updated trigger descriptions for existing rows:**

- Row FR-3 (`surveycore_warning_rho_ignored`): the condition now carries two
  classes, `c("surveycore_warning_rho_ignored",
  "surveycore_warning_replicate_arg_ignored")`. The trigger and message do not
  change.

### replicate-fpc-refusal rows (2026-10-16)

Issue #251, decision D12. `RF` is the prefix for the replicate FPC refusal.
`as_survey_replicate()` no longer accepts `fpc` or `fpctype`: no replicate
variance formula read the column. The `"v"` bullet gives the `rscales` route,
which is what `survey::svrepdesign()` does with its own `fpc`.

Rows 13 and 13b no longer fire from `as_survey_replicate()`: RF-1 refuses
`fpc` before any column is resolved. Row CB-3 stays, because a
`survey_replicate` built with the exported `survey_replicate()` constructor,
as surveywts' `create_*_weights()` does, can still record an FPC.

**Variable bindings.** `{refused}` = the supplied arguments, in the order
`"fpc"`, `"fpctype"`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| RF-1 | `as_survey_replicate()` | `fpc` names a column of `data`: a bare symbol, or a single string, equal to a column name. Checked first, before the data frame is validated, whenever `data` is a data frame. Restated by #320; see the block below | ERROR | `surveycore_error_replicate_fpc_unsupported` | `"x" = "{.arg fpc} names the column {.field {fpc_col}}, and {.fn as_survey_replicate} does not accept an FPC column.", "i" = "No replicate variance formula reads a finite population correction column, so a column {.arg fpc} never changed a standard error.", "i" = "A replicate FPC is one value per replicate: {.fn survey::svrepdesign} multiplies {.arg rscales} by {.code 1 - f}, where {.code f} is the sampling fraction.", "i" = "For a Taylor series design with an FPC, use {.fn as_survey}.", "v" = "Pass a number or one value per replicate column, for example {.code fpc = 0.05}, or write {.code .env${fpc_col}} to use a variable of that name from the calling environment."` |
| RF-1b | `as_survey_replicate()` | `fpctype` is not `NULL` and `fpc` is `NULL`. Checked first, before the data frame is validated | ERROR | `surveycore_error_replicate_fpc_unsupported` | `"x" = "{.arg fpctype} was supplied without {.arg fpc}.", "i" = "{.arg fpctype} says how to read {.arg fpc}: {.val fraction} for the sampling fraction {.code f}, {.val correction} for {.code 1 - f}.", "v" = "Remove {.arg fpctype}, or pass {.arg fpc} with it."` |

### replicate-fpc-applied rows (2026-10-16)

Issue #320, amending D12 in `plans/issue-cleanup.md`. `as_survey_replicate()`
now accepts a numeric `fpc`, one number or one value per replicate, and folds
it into `rscales` as `survey::svrepdesign()` does (`rscales * (1 - f)`). Every
`survey_replicate` design records whether its FPC was applied, and where, in
`@variables$fpc_applied`; `@variables$fpc_fraction` holds the `f` vector.

**RF-1 is restated, not removed.** Its class is unchanged. Before #320 it fired
on any non-`NULL` `fpc` or `fpctype`. It now fires on two triggers only, the
column form (RF-1) and `fpctype` without `fpc` (RF-1b), each with its own
message. A numeric `fpc` passes it.

**How `fpc` is read.** `fpc` stays a quosure. A bare symbol or a single string
that names a column of `data` is a column, and RF-1 refuses it, even when a
variable of that name exists in the calling environment: the column wins, as
in data masking. Anything else is evaluated in the calling environment with
the `.env` pronoun available, so `.env$f` reaches a variable that shares a
column's name. RF-3 handles every evaluated value.

**Order.** RF-1 and RF-1b first. Then `.validate_data_frame()` and the
column, `rscales` and JKn checks that already exist. Then RF-2, then RF-3 in
the order of its sub-rows below.

**Variable bindings.** `{fpc_col}` = the column name `fpc` resolved to;
`{type}` = the replicate type; `{n_rep}` = the number of replicate columns;
`{n_fpc}` = `length(fpc)`; `{fpc_cls}` = the first class of the evaluated
`fpc`; `{fpctype_txt}` = the supplied `fpctype`, formatted; `{n_bad}` = the
count of offending values; `{bounds}` = `[0, 1)` for `"fraction"`, `(0, 1]`
for `"correction"`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| RF-2 | `as_survey_replicate()` | A numeric `fpc` is supplied and `type` is not `"JK1"`, `"JKn"` or `"other"` | ERROR | `surveycore_error_replicate_fpc_type_unsupported` | `"x" = "{.arg fpc} applies to {.code type = \"JK1\"}, {.code \"JKn\"} and {.code \"other\"} only.", "i" = "The design has type {.val {type}}, and {.fn survey::svrepdesign} refuses {.arg fpc} for it too.", "v" = "Remove {.arg fpc}."` For `type = "bootstrap"` the `"i"` bullet is: `"i" = "A bootstrap FPC belongs in the replicate weights, built in when the weights are drawn. {.fn survey::svrepdesign} also refuses a separate one."` |
| RF-3a | `as_survey_replicate()` | `fpc` is supplied and `fpctype` is `NULL` | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} needs {.arg fpctype}.", "i" = "The same value reads as the sampling fraction {.code f} or as the correction {.code 1 - f}, and the two give different standard errors.", "v" = "Pass {.code fpctype = \"fraction\"} or {.code fpctype = \"correction\"}."` |
| RF-3b | `as_survey_replicate()` | `fpctype` is not exactly one of the strings `"fraction"`, `"correction"`. No partial matching | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpctype} must be {.val fraction} or {.val correction}.", "i" = "Got {fpctype_txt}.", "v" = "Pass {.code fpctype = \"fraction\"} or {.code fpctype = \"correction\"}."` |
| RF-3c | `as_survey_replicate()` | Evaluating `fpc` raises an error. The error is attached as the parent | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} could not be evaluated.", "i" = "Only a bare column name is read as a column. Any other {.arg fpc} is evaluated in the calling environment.", "v" = "Pass a number or one value per replicate column."` |
| RF-3d | `as_survey_replicate()` | The evaluated `fpc` is not a numeric vector: not numeric, or carries a `dim` | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} must be a numeric vector.", "i" = "Got {.cls {fpc_cls}}.", "v" = "Pass a number or one value per replicate column."` |
| RF-3e | `as_survey_replicate()` | `length(fpc)` is neither 1 nor `R` | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} must have length 1 or {n_rep}, one value per replicate column.", "i" = "Got length {n_fpc}."` |
| RF-3f | `as_survey_replicate()` | `fpc` holds `NA`, `NaN` or an infinite value | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} contains {n_bad} missing or non-finite value{?s}.", "i" = "Every replicate needs a finite correction."` |
| RF-3g | `as_survey_replicate()` | A value lies outside `[0, 1)` for `"fraction"`, or outside `(0, 1]` for `"correction"` | ERROR | `surveycore_error_replicate_fpc_invalid` | `"x" = "{.arg fpc} has {n_bad} value{?s} outside {.code {bounds}}.", "i" = "With {.code fpctype = \"fraction\"} each value is a sampling fraction {.code f} in {.code [0, 1)}; with {.code fpctype = \"correction\"} it is {.code 1 - f}, in {.code (0, 1]}.", "v" = "Check {.arg fpctype}, or pass {.code n / N} for each replicate."` |
| RF-4 | `survey_replicate` validator (Layer 1) | `@variables$fpc_applied` is not `NULL` and not one of `"rscales"`, `"repweights"`, `"none"`; or `@variables$fpc_fraction` is not `NULL` and not a finite numeric vector in `[0, 1]` with one value per replicate column | ERROR | `surveycore_error_replicate_fpc_record_invalid` | `"x" = "{.field @variables$fpc_applied} must be {.code NULL}, {.val rscales}, {.val repweights} or {.val none}."` / `"x" = "{.field @variables$fpc_fraction} must be {.code NULL} or a finite numeric vector in {.code [0, 1]} with one value per replicate column."` |

RF-4 is a structural validator error: `class =` only in tests, no snapshot.
`fpc_fraction` is checked against the closed interval `[0, 1]`, wider than
RF-3g's `[0, 1)`: a `"correction"` value below about `1e-16` stores
`1 - c`, which rounds to `1` in double precision. A
missing key reads as `NULL`, so a design saved before #320, or built by
`survey_replicate()` without the keys, passes it.

**Updated trigger descriptions for existing rows:**

- Row CB-3 (`surveycore_warning_replicate_fpc_dropped`): fires only when
  `@variables$fpc` names a column **and** `@variables$fpc_applied` is `NULL`,
  the state in which the design does not record whether the correction was
  applied. For `"rscales"` and `"repweights"` the correction is already in
  what is exported; for `"none"` nothing was applied, so nothing is dropped.
  The route passes no `fpc` to `survey::svrepdesign()` in every state. The
  template gains one `"i"` bullet, second in order: `"i" = "The design does
  not record whether the correction is already inside the replicate scales
  or weights."`

### update-design-repweights-count rows (2026-10-21)

Issue #300. `UD` is the prefix for `update_design()`. A `survey_replicate`
design stores `scale`, `rscales` and `fpc_fraction` for the replicate count it
was built with, and does not record whether `scale` was the type's default or
supplied by the caller. A `repweights` update that changes the count is
refused rather than re-scaled. An update that keeps the count keeps all three
as they are.

**Variable bindings.** `{n_new}` = the number of columns `repweights`
resolves to; `{n_old}` = `length(x@variables$repweights)`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| UD-1 | `update_design()` | `x` is a `survey_replicate` and `repweights` resolves to a number of columns other than the design's current replicate count. Checked after `repweights` is resolved and before any `@variables` key is changed | ERROR | `surveycore_error_repweights_count_changed` | `"x" = "{.arg repweights} selects {n_new} column{?s}, but the design has {n_old} replicate{?s}.", "i" = "The design's {.field scale} and {.field rscales} were set for {n_old} replicate{?s} and would no longer match.", "v" = "Rebuild the design with {.fn as_survey_replicate} to change the number of replicates."` |

### from-svydesign-twophase rows (2026-10-22)

Issue #335. `from_svydesign()` recovers the phase 2 design of a
`survey::twophase()` object from the formulas in `x$phase2$call`. A formula
that names no column directly, a phase 2 `weights` formula, or a phase 2
design with no stored call goes into a generated column named
`..surveycore_{key}2..`, with no condition, as the `..surveycore_wt..` fallback does. The one
condition is a generated name that already names a data column.

**Variable bindings.** `{collisions}` = the generated names that already name
a column of the design data.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-1 | `from_svydesign()` (twophase) | The route generated a phase 2 column name, and it already names a column of the design data | ERROR | `surveycore_error_phase2_name_collision` | `"x" = "{.fn from_svydesign} cannot store the phase 2 design under generated names.", "i" = "The design data already {cli::qty(length(collisions))}{?has a column/has columns} named {.field {collisions}}.", "v" = "Rename the conflicting {cli::qty(length(collisions))}column{?s} in the design data, then convert again."` |

### twophase-full-no-fpc rows (2026-10-29)

Issue #340. `method = "full"` computes `survey::twophase2()`'s variance.
Without a phase-1 `fpc` that variance treats each phase-1 sampling unit as
Poisson-sampled: the expanded unit totals are never centred, so the variance
of a total is many times the true one for a fixed-size phase-1 sample. A
simulation of a stratified cluster sample measured about 13 times the
variance (3.7 times the SE); an unclustered, unstratified phase 1 is
overstated by a similar amount. surveycore matches `survey` here, so the
condition is a warning, not a change to the estimator. `survey` itself raises
no condition. The warning fires once, when the design is built, and never
from an analysis function.

**Trigger.** All three hold: the method is `"full"`; the phase-1
`@variables$fpc` is `NULL`; the phase-1 weight column is not all 1. Phase-1
weights of all 1 are the no-weights fallback, which `"full"` treats as iid,
or a census, which contributes no phase-1 variance; neither is overstated.
Clustering and stratification do not enter the rule.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-2 | `as_survey_twophase()`, `from_svydesign()` (`twophase2`) | The trigger above holds. Raised after the design is built | WARN | `surveycore_warning_twophase_full_no_fpc` | `"!" = "Phase 1 has no {.arg fpc}, so {.code method = \"full\"} treats its sampling units as Poisson-sampled.", "i" = "Standard errors are then conservative, often several times too large for a total.", "i" = "With an {.arg fpc} on the phase 1 design, the variance is that of a fixed-size sample."` |

### diffs-na-guards rows (2026-11-02)

Issue #294, optional hardening. `.build_diffs_output()` told reference rows
from comparison rows with bare `estimate == 0` / `estimate != 0` guards, so an
`NA` estimate aborted with base R's "missing value where TRUE/FALSE needed".
That is how the marginaleffects 1.0.0 `rowid` defect surfaced on CRAN before
#174 fixed it. No supported model returns an `NA` difference today (an
aliased treatment coefficient is refused earlier by
`surveycore_error_singular_model_matrix`), so the warning guards against an
upstream regression rather than a reachable input. The row keeps its `NA`
estimate, is left out of p-value adjustment, and gets an `NA` `pct_change`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| DN-1 | `get_diffs()` | One or more comparison rows carry an `NA` estimate. Raised once per call, naming each affected level once | WARN | `surveycore_warning_diffs_na_estimate` | `"!" = "The difference for treatment level{?s} {.val {na_est_levels}} could not be estimated and is reported as {.code NA}.", "i" = "Rows with an {.code NA} estimate are excluded from p-value adjustment and have an {.code NA} percentage change."` |

### unregistered classes found by test-source-conventions.R (2026-12-07)

`tests/testthat/test-source-conventions.R` checks that every literal class in
a `cli::cli_abort()` or `cli::cli_warn()` call in `R/` appears in this file.
Its first run found the eleven classes below in use with no row. The rows
record the code as it stands; no message changed.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| SC-1 | `as_survey_nonprob()` | `weights` is not supplied | ERROR | `surveycore_error_weights_missing` | `"x" = "{.arg weights} is required for {.fn as_survey_nonprob}.", "i" = "Supply the column name of your calibration weight variable (e.g., {.code weights = cal_wt})."` |
| SC-2 | `as_survey_nonprob()` | `repweights` is supplied and `type` is not a single string from `"bootstrap"`, `"JK1"`, `"JK2"`, `"JKn"` (`"jackknife"` is mapped to `"JK1"` before this check) | ERROR | `surveycore_error_type_unsupported_for_nonprob` | `"x" = "{.arg type} must be one of {.val bootstrap}, {.val JK1}, {.val JK2}, {.val JKn}, or {.val jackknife} for {.cls survey_nonprob} objects.", "i" = "Got {.val {type}}."` Note: row NB-1 (`surveycore_error_type_invalid`, bootstrap only) records the earlier contract. |
| SC-3 | `as_survey_nonprob()` | A supplied `scale` is negative | ERROR | `surveycore_error_scale_negative` | `"x" = "{.arg scale} must be >= 0. Got {.val {scale}}.", "i" = "A negative scale factor produces negative variance, which is nonsensical.", "v" = "Use {.code scale = 0} to exclude a replicate's contribution, or omit {.arg scale} to use the type-specific default."` |
| SC-4 | `.check_is_survey()` (internal) | `x` is not a survey design object. On 2026-12-07 no function in `R/` called this helper; `test-metadata-system.R` calls it directly | ERROR | `surveycore_error_not_survey` | `"x" = "{.arg x} must be a survey design object, not {.cls {class(x)[[1L]]}}.", "v" = "Create a survey object with {.fn as_survey}, {.fn as_survey_replicate}, or {.fn as_survey_twophase}."` |
| SC-5 | `.validate_val_labels()` (internal) | `strict = TRUE` and a non-`NA` value of the variable has no label. On 2026-12-07 every caller passed `strict = FALSE` | ERROR | `surveycore_error_missing_labels` | `"x" = "Not all values of {.field {var_name}} are labeled.", "i" = "Unlabeled values: {.val {missing}}"` |
| SC-6 | `get_anova()`, `anova()` on a `survey_glm_fit`, through `.reg_term_test()` | A term to test is not among the model's term labels (interaction operands are matched in sorted order) | ERROR | `surveycore_error_term_not_in_model` | `"x" = "Term(s) {.field {paste(these_labels[is.na(term_positions)], collapse = ', ')}} not found in model formula."` |
| SC-7 | `plot.survey_glm_fit()` | No coefficient is left after the intercept is removed | ERROR | `surveycore_error_plot_no_coef` | `"x" = "No coefficients to plot after removing intercept."` |
| SC-8 | `as_svydesign()`, `as_tbl_svy()`, `from_svydesign()`, `from_tbl_svy()` | `survey` (all four) or `srvyr` (`as_tbl_svy()`, `from_tbl_svy()`) is not installed | ERROR | `surveycore_error_pkg_not_installed` | `"x" = "{.pkg survey} must be installed to use {.fn as_svydesign}.", "v" = "Install it with {.code install.packages(\"survey\")}."` (the package and function names change per site) |
| SC-9 | `from_svydesign()` | `x` is not a `svydesign`, `svyrep.design` or `twophase` object | ERROR | `surveycore_error_not_survey_design` | `"x" = "{.arg x} must be a {.pkg survey} design object ({.cls svydesign}, {.cls svyrep.design}, or {.cls twophase}).", "i" = "Got {.cls {class(x)[[1L]]}}."` |
| SC-10 | `from_tbl_svy()` | `x` is not a `tbl_svy` object | ERROR | `surveycore_error_not_tbl_svy` | `"x" = "{.arg x} must be a {.cls tbl_svy} object.", "i" = "Got {.cls {class(x)[[1L]]}}."` |
| SC-11 | `add_survey()`, `remove_survey()`, `set_collection_id()`, `set_collection_if_missing_var()` | The collection argument is not a `survey_collection` | ERROR | `surveycore_error_not_survey_collection` | `"x" = "{.arg .collection} must be a {.cls survey_collection}, not {.cls {class(.collection)[[1L]]}}."` (`add_survey()`; the other three name {.arg x}) |

### reject-nonfinite-repweights rows (2026-12-10)

Issue #399 follow-up. A `survey_replicate` or `survey_nonprob` design accepted
`NA`, `NaN`, `Inf` and `-Inf` replicate weights, so every later function had
to defend against them; `survey::svrepdesign()` refuses all four. The check is
Layer 1, so it runs on every route that builds or writes a design:
`as_survey_replicate()`, `as_survey_nonprob()`, `from_svydesign()` and a
property write. It reads only the replicate weight columns that exist in
`@data` and are numeric; the existence and numeric checks keep their own
classes and run first. A zero replicate weight stays valid. This row reverses
the `NA` pass-through that `from_svydesign()` had under
`archive/svydesign-replicate-bridge/`.

Issue #403 (2026-12-12) adds a second caller. `readRDS()` does not run the
validators, so a design saved before #401 can still hold a non-finite
replicate weight. `.check_unsupported_class()` runs the same check at the
start of every analysis function and `survey_glm()`, with the same class and
message. That error names the analysis function as its call.

**Variable bindings.** `{bad_cols}` = the replicate weight columns that hold
at least one non-finite value; `{n_bad}` = the number of non-finite values
across those columns.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| NF-1 | S7 validators (`survey_replicate`, `survey_nonprob`); every `get_*()` and `survey_glm()` through `.check_unsupported_class()` | A replicate weight column that exists in `@data` and is numeric holds a value for which `is.finite()` is `FALSE`: `NA`, `NaN`, `Inf` or `-Inf` | ERROR | `surveycore_error_repweights_nonfinite` | `"x" = "Replicate weight {cli::qty(length(bad_cols))}column{?s} {.field {bad_cols}} {?has/have} {n_bad} non-finite value{?s}.", "i" = "Replicate weights must be finite: no NA, NaN, Inf or -Inf."` |

### refuse-inf-main-weight rows (2026-12-12)

Issue #402. The constructors and the class validators accepted an `Inf` main
weight, which makes every weighted total infinite. `.validate_weights()` (the
constructor route) and the `survey_taylor`, `survey_replicate` and
`survey_nonprob` validators now refuse it. `NA` and `NaN` are not `Inf`
(`is.na(NaN)` is `TRUE`); issue #413 handles them (rows NW-1 and NW-2).
`-Inf` keeps its old class: the non-positive check (row 33) or the negative
check (row 101) runs first. Both
routes call `.validate_weights_finite()` in `R/utils.R`, so they raise the
same message.

**Variable bindings.** `{weights_var}` = the main weight column;
`{n_bad}` = the number of `Inf` values in it.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| IW-1 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` via `.validate_weights()` (Layer 3); S7 validators `survey_taylor`, `survey_replicate`, `survey_nonprob` (Layer 1) | The main weight column holds `Inf` | ERROR | `surveycore_error_weights_nonfinite` | `"x" = "Weight column {.field {weights_var}} has {n_bad} infinite value{?s}.", "i" = "All non-NA weights must be finite.", "v" = "Remove or replace rows where {.field {weights_var}} is {.code Inf}."` |

### twophase-weight-check rows (2026-12-12)

Issue #414. The `survey_twophase` validator checked no weight, and
`as_survey_twophase()` checked no `probs2` value. An `Inf` or a non-positive
phase 1 weight gave `NaN` estimates. A `probs2` of 0 gave a phase 2 weight of
`Inf` and `NaN` estimates, and a negative `probs2` gave a finite, wrong
estimate with no condition.

The `survey_twophase` validator now checks the phase 1 weight column
(`@variables$phase1$weights`) with the `survey_taylor` checks: row 32
(`surveycore_error_weights_not_numeric`), row 33
(`surveycore_error_weights_nonpositive`) and row IW-1
(`surveycore_error_weights_nonfinite`). It adds no new class for that.

Row TP-4 is new. `as_survey_twophase()` (Layer 3) and the `survey_twophase`
validator (Layer 1) both call `.validate_probs2()` in `R/utils.R`, so they
raise the same message. Only phase 2 rows are checked: the variance code sets
the phase 1-only rows to 1. A value above 1 stays valid, because `survey` 4.5
`twophase()` and `as_survey(probs = )` accept it. `NA` is refused, as a
missing main weight is by default since #413: `survey` 4.5 stops on it, and
surveycore stopped later with an unclassed base error in `get_means()` and
`get_totals()`.

**Variable bindings.** `{probs2_var}` = the `probs2` column;
`{probs2_col}` = its values; `{n_bad}` = the number of phase 2 rows whose
value is `NA`, `NaN`, `Inf` or at most 0.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-4 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | The `probs2` column is not numeric | ERROR | `surveycore_error_probs2_invalid` | `"x" = "{.arg probs2} column {.field {probs2_var}} must be numeric, not {.cls {class(probs2_col)}}.", "i" = "Phase 2 inclusion probabilities must be numbers.", "v" = "Supply a numeric column of phase 2 inclusion probabilities."` |
| TP-4 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | A phase 2 row has a `probs2` value that is `NA`, `NaN`, `Inf` or at most 0 | ERROR | `surveycore_error_probs2_invalid` | `"x" = "{.arg probs2} column {.field {probs2_var}} has {n_bad} invalid value{?s} in phase 2 rows.", "i" = "Phase 2 inclusion probabilities must be finite and greater than 0: no {.code NA}, {.code NaN}, {.code Inf}, 0 or negative value.", "v" = "Remove or replace the phase 2 rows where {.field {probs2_var}} is not a positive number."` |

### missing-main-weight rows (2026-12-12)

Issue #413. A design whose main weight column held `NA` or `NaN` built without
an error, and analysis then failed with an untyped base R error or returned
`NA`. `as_survey()`, `as_survey_replicate()` and `as_survey_nonprob()` gain
`na_weights = c("fail", "warn", "allow")`, the argument and values of
`survey::svydesign()`. `"fail"` refuses a missing weight; `"warn"` and
`"allow"` drop those rows before every other check. A weight column with no
non-missing value keeps row 10 in every mode. Every analysis function refuses
a design that still holds a missing main weight (saved before #413, or
written after construction). The class validators are unchanged. Both error
routes call `.validate_weights_not_na()` in `R/core-validators.R` and reuse
the class of row 74. Because `.check_unsupported_class()` runs first, the
row 74 message in `survey_glm()` is now reached only from a two-phase
calibrated weight.

**Variable bindings.** `{col_label}` = the column the user named: the
`weights` column, or the `probs` column when `as_survey()` derived the
weights from it; `{n_na}` = the number of `NA` and `NaN` values in it;
`{n_kept}` = the rows that remain after the drop.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| NW-1 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` with `na_weights = "fail"` (Layer 3); every `get_*()` and `survey_glm()` through `.check_unsupported_class()` | The main weight column (or `probs` column) holds `NA` or `NaN`, and at least one value is not missing | ERROR | `surveycore_error_na_weights` | `"x" = "Column {.field {col_label}} has {n_na} missing weight{?s} ({.code NA} or {.code NaN}).", "i" = "Every row of a survey design needs a weight.", "v" = "Remove those rows, or build the design with {.code na_weights = \"warn\"} to drop them."` |
| NW-2 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` with `na_weights = "warn"` | Rows with a missing main weight were dropped | WARN | `surveycore_warning_na_weights_dropped` | `"!" = "Dropped {n_na} row{?s} with a missing weight in column {.field {col_label}}.", "i" = "The design keeps the other {n_kept} row{?s}."` |

### Constructor transformation records (issue #386, 2026-12-13)

The constructors that take a data frame copy each column's
`surveytidy_recode` attribute into `@metadata@transformations`, through
`.promote_transformations()` in `R/utils.R`, then remove the attribute.
Construction never fails because of a record. `{n_dropped}` = the number of
refused records; `{dropped}` = their column names.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TR-1 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` via `.promote_transformations()` | A column's `surveytidy_recode` attribute is not a list; or its `fn` is not a single non-NA string; or `source_cols` (or `var`) is not a character vector without `NA`; or `expr` is not a non-empty character vector without `NA`; or `output_type` is not `"factor"` or `"vector"`; or `description` is neither `NULL` nor a single non-NA string. The record is not copied, the attribute is still removed, and one warning names every refused column | WARN | `surveycore_warning_transformation_dropped` | `"!" = "{n_dropped} transformation record{?s} {?was/were} malformed and not copied: {.field {dropped}}.", "i" = "A record is a list whose {.field fn} is a single string. The optional fields are {.field source_cols} (or {.field var}), {.field expr}, {.field output_type} and {.field description}.", "v" = "Fix or remove the {.code surveytidy_recode} attribute on {cli::qty(n_dropped)}{?that/those} column{?s}."` |

### Constructor column flags (issue #425, 2026-12-14)

The constructors that take a data frame copy each column's `higher_is`,
`reverse_coded` and `sata` attribute into the metadata property of the same
name, through `.promote_column_flags()` in `R/utils.R`, then remove the
attributes. A `reverse_coded` or `sata` value of `FALSE` is valid and is not
copied. Construction never fails because of a flag. `{n_dropped}` = the
number of refused attributes; `{dropped}` = each one as `column (attribute)`;
`{allowed}` = `.higher_is_values`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CA-1 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` via `.promote_column_flags()` | A column's `higher_is` attribute is not one of `"better"`, `"worse"` or `"neutral"`; or its `reverse_coded` or `sata` attribute is not a single non-NA logical. The value is not copied, the attribute is still removed, and one warning names every refused attribute | WARN | `surveycore_warning_column_attr_dropped` | `"!" = "{n_dropped} column attribute{?s} {?was/were} invalid and not copied: {.field {dropped}}.", "i" = "{.code higher_is} must be {.or {.val {allowed}}}. {.code reverse_coded} and {.code sata} must be {.code TRUE} or {.code FALSE}.", "v" = "Fix or remove {cli::qty(n_dropped)}{?that/those} attribute{?s}."` |

### survey_glm() weight scale (issue #456, 2026-12-14)

`survey_glm()` fits `stats::glm()` on the weights divided by their mean, as
`survey::svyglm()` does. The fit is not maximum likelihood, so `logLik()`
returns `-deviance / 2` with a warning, as `survey:::logLik.svyglm()` does.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| GW-1 | `logLik()` on a `survey_glm_fit` | Always: the fit is not maximum likelihood | WARN | `surveycore_warning_glm_loglik_not_ml` | `"!" = "A {.cls survey_glm_fit} is not fitted by maximum likelihood.", "i" = "{.fn logLik} returns {.code -deviance / 2}, as {.fn survey::svyglm} does."` |

### survey_glm() AIC and BIC (issue #457, 2026-12-14)

`AIC()` on a `survey_glm_fit` returns the design-based AIC of Lumley and
Scott (2015), as `survey:::AIC.svyglm()` does. `BIC()` refuses: the
design-based BIC compares each model with a maximal model.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| GW-2 | `AIC()` on a `survey_glm_fit` | `null_has_intercept = TRUE` and the model has no intercept | ERROR | `surveycore_error_glm_aic_no_intercept` | `"x" = "The model has no intercept, so the null model cannot have one.", "i" = "The design-based AIC compares the model with a null model.", "v" = "Set {.code null_has_intercept = FALSE}, or add an intercept to the model."` |
| GW-3 | `BIC()` on a `survey_glm_fit` | Always | ERROR | `surveycore_error_glm_bic_needs_maximal` | `"x" = "{.fn BIC} has no design-based value for a {.cls survey_glm_fit}.", "i" = "The design-based BIC of Lumley and Scott (2015) compares each model with a maximal model that contains it.", "v" = "Use {.fn AIC} to compare the models, or fit them with {.fn survey::svyglm} and call {.code BIC(fit, maximal = big_fit)}."` |
| GW-4 | `AIC()` on a `survey_glm_fit` | A model in `...` is not a `survey_glm_fit` | ERROR | `surveycore_error_glm_aic_not_glm_fit` | `"x" = "Each model passed to {.fn AIC} must be a {.cls survey_glm_fit}.", "i" = "One model is a {.cls {class(object)[[1L]]}}.", "v" = "Pass only {.fn survey_glm} fits."` |

### Two-phase negative variance (issue #484, 2026-12-15)

`.twophasevar()` returns `NA` in place of a variance below zero, so the
analysis functions report an `NA` standard error and not 0. `survey` reports
`NaN` for the same design. The tolerance is
`length(influence) * .Machine$double.eps * sum(abs(influence))^2`, so a
variance that is zero up to rounding is kept. `{v}` = the negative variance.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-5 | every analysis function on a `survey_twophase`, via `.twophasevar()` | The two-phase variance of one influence vector is below the rounding tolerance | WARN | `surveycore_warning_twophase_negative_variance` | `"!" = "The two-phase variance estimate is negative ({signif(v, 3)}).", "i" = "The phase 1 and phase 2 design information disagree, for example phase 2 probabilities that do not describe the phase 2 sample.", "i" = "The standard error is set to {.code NA}."` |

### Two-phase strata2 and fpc2 that survey refuses (issue #486, 2026-12-15)

`as_survey_twophase()` (Layer 3) and the `survey_twophase` validator
(Layer 1) refuse three `strata2` and `fpc2` inputs that `survey::twophase()`
refuses when it builds the phase 2 design. Both call
`.validate_phase2_fpc_strata()` in `R/utils.R`. Only phase 2 rows are checked.
TP-7 and TP-8 reuse the classes of rows 14 and 58; TP-6 adds
`surveycore_error_strata_na`. `{strata2_var}` and `{fpc2_var}` = the column
names; `{n_na}` = the count of `NA` in phase 2 rows.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| TP-6 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | Any row, phase 1-only rows included (issue #515), has an `NA` `strata2`. The validator checks phase 2 rows only when `strata2` is the generated column `..surveycore_strata2..`, which `from_svydesign()` fills from a `twophase2` object with no stored phase 2 call | ERROR | `surveycore_error_strata_na` | `"x" = "{.arg strata2} column {.field {strata2_var}} has {n_na} {.code NA} value{?s}.", "i" = "Every row needs a phase 2 stratum, phase 1-only rows included.", "v" = "Remove or replace the rows where {.field {strata2_var}} is {.code NA}."` |
| TP-7 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | A phase 2 row has an `NA` `fpc2` | ERROR | `surveycore_error_fpc_na` | `"x" = "{.arg fpc2} column {.field {fpc2_var}} has {n_na} {.code NA} value{?s} in phase 2 rows.", "i" = "Every phase 2 row needs a population size or a fraction.", "v" = "Remove or replace the phase 2 rows where {.field {fpc2_var}} is {.code NA}."` |
| TP-8 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | The phase 2 rows of `fpc2` hold a value above 1 and a value below 1, as `survey::as.fpc()` refuses | ERROR | `surveycore_error_fpc_ambiguous` | `"x" = "{.arg fpc2} column {.field {fpc2_var}} mixes values above 1 (population sizes) and below 1 (sampling fractions) in phase 2 rows.", "i" = "A column holds population sizes or fractions, not both.", "v" = "Use population sizes in every phase 2 row, or sampling fractions in every phase 2 row."` |

### as_survey() inputs that survey refuses (issues #514, #516, #517, #522, 2026-12-15)

The constructor refusal sweep (`plans/survey-parity/constructor-refusals.md`,
rows T14, T17, T18, T21 and T31) found five `as_survey()` inputs that
`survey::svydesign()` refuses and surveycore built or refused with an
untyped error. CR-1 and CR-2 run in `as_survey()` (Layer 3) and in the
`survey_taylor` validator (Layer 1), through
`.validate_ids_strata_not_na()` in `R/core-validators.R`. CR-2 reuses the
class of row TP-6. CR-4 and CR-5 run through
`.validate_design_col_numeric()` before any arithmetic on the column.
`{ids_var}`, `{strata_var}` and `{v}` = the column names; `{n_na}` = the count
of `NA`.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CR-1 | `as_survey()` (Layer 3); S7 validator `survey_taylor` (Layer 1) | An `ids` stage column has an `NA` | ERROR | `surveycore_error_ids_na` | `"x" = "{.arg ids} column {.field {ids_var}} has {n_na} {.code NA} value{?s}.", "i" = "Every row needs a cluster at every sampling stage.", "v" = "Remove or replace the rows where {.field {ids_var}} is {.code NA}."` |
| CR-2 | `as_survey()` (Layer 3); S7 validator `survey_taylor` (Layer 1) | The `strata` column has an `NA` | ERROR | `surveycore_error_strata_na` | `"x" = "{.arg strata} column {.field {strata_var}} has {n_na} {.code NA} value{?s}.", "i" = "Every row needs a stratum.", "v" = "Remove or replace the rows where {.field {strata_var}} is {.code NA}."` |
| CR-3 | `as_survey()` | The first `ids` stage holds one distinct value, and not both `nest = TRUE` and `strata` (the `survey::svydesign()` rule) | ERROR | `surveycore_error_single_psu` | `"x" = "{.arg ids} column {.field {ids_vars[[1L]]}} holds one value on every row, so the design has one primary sampling unit.", "i" = "A variance estimate needs at least two primary sampling units.", "v" = "Supply the column that names each row's cluster, or set {.code ids = NULL} when each row is its own unit."` |
| CR-4 | `as_survey()` | The `probs` column is not numeric | ERROR | `surveycore_error_probs_not_numeric` | `"x" = "{.arg probs} column {.field {v}} must be numeric.", "i" = "Got {.cls {class(col)}}.", "v" = "Convert {.field {v}} to a numeric column."` |
| CR-5 | `as_survey()` | An `fpc` column is not numeric | ERROR | `surveycore_error_fpc_not_numeric` | `"x" = "{.arg fpc} column {.field {v}} must be numeric.", "i" = "Got {.cls {class(col)}}.", "v" = "Convert {.field {v}} to a numeric column."` |

### as_survey_twophase() inputs that survey refuses (issues #516, #520, #521, #522, 2026-12-15)

The constructor refusal sweep (`plans/survey-parity/constructor-refusals.md`,
rows W06 and W15 to W19) found six `as_survey_twophase()` inputs that
`survey::twophase()` refuses and surveycore built. All run in
`as_survey_twophase()` (Layer 3) and in the `survey_twophase` validator
(Layer 1), through `.validate_phase2_fpc_strata()` in `R/utils.R`, the helper
of rows TP-6 to TP-8. Only phase 2 rows are checked, except TP-6 and CR-7,
which read the `strata2` values of every row (TP-6 since issue #515). An `NA`
`strata2` that the TP-6 exception lets through is not a stratum for CR-7. CR-6, CR-8, CR-9 and CR-10
reuse the classes of rows CR-1, 57, 90 and CR-5. The validator also runs
CR-1 and CR-2 on the phase 1 `ids` and `strata`. `{ids2_var}`, `{strata2_var}`
and `{fpc2_var}` = the column names; `{n_na}` and `{n_bad}` = row counts;
`{empty}` = the `strata2` values with no phase 2 row.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CR-6 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | A phase 2 row has an `NA` `ids2` | ERROR | `surveycore_error_ids_na` | `"x" = "{.arg ids2} column {.field {ids2_var}} has {n_na} {.code NA} value{?s} in phase 2 rows.", "i" = "Every phase 2 row needs a phase 2 cluster.", "v" = "Remove or replace the phase 2 rows where {.field {ids2_var}} is {.code NA}."` |
| CR-7 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | A non-`NA` `strata2` value is held by phase 1 rows and by no phase 2 row (survey: "Some phase-2 strata have zero sampling fraction") | ERROR | `surveycore_error_phase2_stratum_empty` | `"x" = "{.arg strata2} column {.field {strata2_var}} has {n_empty} strat{?um/a} with no phase 2 row: {.val {utils::head(empty, 5L)}}.", "i" = "Each phase 2 stratum needs a phase 2 row to represent its phase 1 rows.", "v" = "Merge each empty stratum into one that holds phase 2 rows."` |
| CR-8 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | A phase 2 row has an `fpc2` of zero or below | ERROR | `surveycore_error_fpc_nonpositive` | `"x" = "{.arg fpc2} column {.field {fpc2_var}} has {n_bad} non-positive value{?s} in phase 2 rows.", "i" = "{.arg fpc2} must be population sizes (> 1) or sampling fractions (0 < f ≤ 1).", "v" = "Remove or replace the phase 2 rows where {.field {fpc2_var}} is 0 or negative."` |
| CR-9 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | `fpc2` holds population sizes, and a phase 2 row's value is below its `strata2` stratum's count of phase 2 units (`ids2` clusters, or rows with no `ids2`) | ERROR | `surveycore_error_fpc_smaller_than_n` | `"x" = "{.arg fpc2} column {.field {fpc2_var}} is below the phase 2 unit count of its stratum in {n_bad} phase 2 row{?s}.", "i" = "A population size must be at least the number of phase 2 units sampled from it.", "v" = "Give each stratum's population size in {.field {fpc2_var}}."` |
| CR-10 | `as_survey_twophase()` (Layer 3); S7 validator `survey_twophase` (Layer 1) | The `fpc2` column is not numeric | ERROR | `surveycore_error_fpc_not_numeric` | `"x" = "{.arg fpc2} column {.field {v}} must be numeric.", "i" = "Got {.cls {class(col)}}.", "v" = "Convert {.field {v}} to a numeric column."` |

### Constructor error classes (issues #523, #524, 2026-12-15)

The constructor refusal sweep (`plans/survey-parity/constructor-refusals.md`)
found two groups of untyped constructor errors. A tidy-select argument that
names a column not in the data raised tidyselect's
`vctrs_error_subscript_oob` (rows T08, T20, T22, T32, R43, R45, W22, W23,
N08). Now `.eval_select_typed()` in `R/utils.R` raises the class of row C10,
with tidyselect's error as `parent`. It runs for every tidy-select argument
of the four constructors, through `.resolve_single_col()` or directly. The
zero-match classes (`surveycore_error_weights_not_found` and the others) stay
for a selection that matches no column. An unknown `type`, `method` or
`na_weights` raised `match.arg()`'s untyped error (rows R12, W20, T36, R44,
N36). Now `.match_arg_typed()` in `R/utils.R` raises a class, with the same
matching rules as `match.arg()`: an exact match or a unique prefix. CR-12
reuses the class of row NB-1. `{arg_nm}` = the argument name; `{choices}` =
the valid values; `{arg}` = the value given.

| # | Function | Condition | Level | Error Class | cli Message Template |
|---|---|---|---|---|---|
| CR-11 | `as_survey()`, `as_survey_replicate()`, `as_survey_twophase()`, `as_survey_nonprob()` | A tidy-select argument names a column not in the data | ERROR | `surveycore_error_variable_not_found` | `"x" = "{.arg {arg_nm}} selects a column that is not in {.arg data}."` with `parent` = tidyselect's `vctrs_error_subscript_oob`, whose message names the column |
| CR-12 | `as_survey_replicate()` | `type` is not one of the nine types, or a unique prefix of one | ERROR | `surveycore_error_type_invalid` | `"x" = "{.arg {arg_nm}} must be one of {.or {.val {choices}}}.", "i" = "Got {.val {arg}}."` |
| CR-13 | `as_survey_twophase()` | `method` is not `"full"`, `"approx"` or `"simple"`, or a unique prefix of one | ERROR | `surveycore_error_method_invalid` | Template of row CR-12 |
| CR-14 | `as_survey()`, `as_survey_replicate()`, `as_survey_nonprob()` | `na_weights` is not `"fail"`, `"warn"` or `"allow"`, or a unique prefix of one | ERROR | `surveycore_error_na_weights_invalid` | Template of row CR-12 |
