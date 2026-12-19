# R/analysis-corr.R
#
# Survey-weighted correlation for survey designs.
# Exported function: get_corr()
#
# Internal helpers: analysis-corr-helpers.R (Pearson variance),
# analysis-corr-latent.R (polychoric / polyserial MLE + variance paths).

# ── .corr_extract_n_failed_from_condition() ──────────────────────────────────
#
# Parse the integer count of non-converged replicates from a
# surveycore_warning_polychoric_replicate_convergence condition message.
# The PC-12 message is formatted as "N of R replicate fit(s) failed to
# converge." with N = n_failed rendered as an unquoted integer by cli.
# Returns NA_integer_ if the count cannot be recovered.
.corr_extract_n_failed_from_condition <- function(cnd) {
  msg <- paste(conditionMessage(cnd), collapse = " ")
  # Match the leading "N of R" in the PC-12 message.
  m <- regmatches(msg, regexpr("[0-9]+(?=\\s+of\\s+[0-9]+)", msg, perl = TRUE))
  if (length(m) != 1L || !nzchar(m)) {
    return(NA_integer_) # nocov
  }
  suppressWarnings(as.integer(m))
}


# ── get_corr() ────────────────────────────────────────────────────────────────

#' Survey-Weighted Correlation (Pearson, Polychoric, Polyserial)
#'
#' Compute pairwise correlations between two or more variables in a survey
#' design, with design-based standard errors and confidence intervals. Returns
#' results in long or wide format. The estimator is selected by `method`:
#' `"pearson"` (default) for two numeric variables, `"polychoric"` for two
#' ordinal variables under a bivariate-normal latent model (Olsson 1979),
#' or `"polyserial"` for one ordinal + one continuous variable (Cox 1974).
#' The survey-weighted polychoric and polyserial estimators (point estimates
#' and design-based variance) are implemented from scratch following
#' Mannan (2025); they are not derived from the `survey` package, which does
#' not provide these estimators.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`. `method` values `"polychoric"`
#'   and `"polyserial"` are supported on `survey_taylor`, `survey_replicate`,
#'   and `survey_nonprob` designs that supply replicate weights
#'   (`repweights` argument in `as_survey_nonprob()`). `survey_nonprob`
#'   without replicate weights and `survey_twophase` designs raise
#'   `surveycore_error_polychoric_design_unsupported` for latent methods.
#' @param x <[`tidy-select`][tidyselect::language]> Two or more unquoted
#'   variable names. For `method = "pearson"`, non-numeric columns are dropped
#'   with a warning.
#'
#'   For `method = "polychoric"`, every selected column must classify as
#'   ordinal — an ordered factor, an unordered factor, or a numeric column
#'   whose values are all whole numbers, none of them infinite, with 1 to 10
#'   distinct values. Non-ordinal columns raise
#'   `surveycore_error_polychoric_requires_ordinal`. Missing values do not
#'   count: `NA` and `NaN` are removed before the distinct values are counted.
#'
#'   A numeric column with no non-missing value at all is not ordinal, and it
#'   raises the same error. A factor or ordered column declares its levels, so
#'   it stays ordinal even when every value is missing; a bare numeric column
#'   has only its values to go on, and an empty one shows no scale. An all-`NA`
#'   factor pair returns an `r` of `NA` and an `n` of `0`.
#'
#'   A numeric column with few distinct whole values is treated as a scale.
#'   This is what makes the method work on a value-labelled column read from
#'   an SPSS, Stata or SAS file, where every coded scale arrives as a numeric
#'   column. It also means a coarse measurement in whole units is accepted as
#'   ordinal: three distinct values of `1000`, `2000` and `3000` are read as a
#'   three-point scale, not as income in whole dollars. Two consequences to
#'   check before you call it:
#'
#'   - Recode in-band missing codes to `NA` first. A four-point scale that
#'     still carries `8` for "Don't know" and `9` for "Refused" is read as a
#'     six-category scale, and the two codes become the top two categories.
#'   - Use `method = "pearson"` for a genuine count with few values, such as
#'     the number of people in a household.
#'
#'   For `method = "polyserial"`, each pair is canonicalized by type: one
#'   ordinal column and one continuous column. A pair of ordinal columns —
#'   including two numeric columns that both meet the rule above — raises
#'   `surveycore_error_polyserial_requires_mixed_types`; use
#'   `method = "polychoric"` for that pair. Logical, character and
#'   high-cardinality integer columns raise
#'   `surveycore_error_polyserial_canonicalization_ambiguous`.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`.
#' @param format `"long"` (default) or `"wide"`. Long format returns one row
#'   per variable pair with inference statistics. Wide format returns the
#'   correlation matrix (`r` values only — no variance or inference columns).
#'   When `group` is active, group columns are prepended in both formats.
#'   Case-sensitive.
#' @param redundant Logical. If `FALSE` (default), each pair appears once
#'   (lower triangle: pairs where var1 precedes var2 in input order). If
#'   `TRUE`, both `(A, B)` and `(B, A)` are included (full directed pairs).
#'   Only affects long format; wide format always shows the full symmetric
#'   matrix.
#' @param diagonal Logical. If `FALSE` (default), self-correlations are
#'   excluded (diagonal is `NA` in wide format). If `TRUE`, self-correlations
#'   (r equals 1) are included.
#' @param variance `NULL` or a character vector of one or more of `"se"`,
#'   `"ci"`, `"var"`, `"cv"`, `"moe"`, `"deff"`. Default `"ci"`. CI bounds
#'   use the Fisher Z transform (guaranteeing bounds in (-1, 1)). For
#'   Pearson, the interval is `tanh(atanh(r) +/- z * se / (1 - r^2))`,
#'   where `se` is the SE of `r` and `se / (1 - r^2)` is the delta-method
#'   SE of `atanh(r)`. Only applies to long format.
#' @param conf_level Numeric scalar in (0, 1). Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   pairwise sum of weights (both variables non-NA). Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `r`, `se`, `ci_low`, `ci_high`) to this many decimal
#'   places. Default `NULL` (no rounding). Silently ignored when
#'   `format = "wide"` (the wide matrix contains only `r` values, which are
#'   not rounded by this argument).
#' @param min_cell_n Integer. Minimum pairwise unweighted count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR guidance).
#' @param na.rm Logical. Controls `NA` handling for group variables and the
#'   computation domain. Pairwise complete-case deletion is always applied
#'   for the correlation variables themselves regardless of this flag. If
#'   `TRUE` (default), observations where any group variable is `NA` are
#'   excluded from the output. If `FALSE`, observations where a group variable
#'   is `NA` are collected into their own group row in the output (appearing
#'   after all non-`NA` group rows).
#' @param label_values Logical. If `TRUE` (default) and the grouping variable
#'   has value labels, the group column is converted to a labelled factor.
#'   Has no visible effect when no groups are active.
#' @param label_vars Logical. If `TRUE` (default) and variable labels are
#'   set in metadata, `var1`/`var2` columns (long) and `variable` column
#'   (wide) show labels instead of raw names. Falls back to raw names if
#'   labels are unset.
#' @param name_style `"surveycore"` (default) or `"broom"`. When `"broom"`,
#'   renames `r` → `estimate`, `se` → `std.error`, etc. Only affects long
#'   format.
#' @param method Character(1). Estimator applied to every pair. One of
#'   `"pearson"` (default, sample-based product-moment correlation),
#'   `"polychoric"` (MLE under a bivariate-normal latent model for two
#'   ordinal variables), or `"polyserial"` (MLE for one ordinal + one
#'   continuous variable). The same `method` applies to every pair; it
#'   cannot be vectorised. Non-matching values raise the standard
#'   [base::match.arg()] signal.
#' @param ... Unused. Reserved so that `.id` and `.if_missing_var` remain
#'   named-only when a `survey_collection` is passed as `design`.
#' @param .id Character(1) or `NULL`. Column name used to identify each
#'   survey when `design` is a [`survey_collection`]. For collection inputs,
#'   `NULL` (the default) resolves to the collection's stored `@id` property.
#'   Pass a non-`NULL` value to override. Ignored when `design` is a single
#'   survey.
#' @param .if_missing_var `"error"`, `"skip"`, or `NULL`. How to handle
#'   surveys in a collection that lack one of the requested NSE variables.
#'   For collection inputs, `NULL` (the default) resolves to the collection's
#'   stored `@if_missing_var` property. Pass a non-`NULL` value to override.
#'   Ignored when `design` is a single survey.
#'
#' @return A `survey_corr` tibble (also inheriting `survey_result`).
#'
#'   When `group` is active, group variable columns are prepended before all
#'   other columns in both long and wide formats.
#'
#'   **Long format** columns:
#'   \itemize{
#'     \item `[group_cols...]` — group variable columns (when active), first.
#'     \item `var1`, `var2` — variable names (or labels when
#'       `label_vars = TRUE`).
#'     \item `r` — correlation coefficient. For `method = "pearson"`, the
#'       weighted product-moment correlation; for `"polychoric"` /
#'       `"polyserial"`, the MLE of `rho` under a bivariate-normal latent
#'       model.
#'     \item Variance columns (`se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#'       `deff`) — only those requested via `variance`.
#'     \item `p_value` — two-tailed p-value.
#'     \item `statistic` — test statistic. A t-statistic for
#'       `method = "pearson"`; a Wald z-statistic for latent methods.
#'     \item `df` — degrees of freedom. `n - 2` for `method = "pearson"`;
#'       `NA_integer_` for `"polychoric"` and `"polyserial"` (asymptotic
#'       normal distribution is used).
#'     \item `n` — pairwise unweighted count.
#'     \item `n_weighted` — pairwise sum of weights (only when requested).
#'   }
#'
#'   **Wide format** columns:
#'   \itemize{
#'     \item `[group_cols...]` — group variable columns (when active), first.
#'     \item `variable` — row variable names (or labels).
#'     \item One column per focal variable, containing `r` values.
#'   }
#'
#'   Use `meta(result)` to access design type, variable labels, and
#'   `method` (`"pearson"`, `"polychoric"`, or `"polyserial"`). For
#'   `method != "pearson"`, `meta(result)$bivariate_normal_cdf` is
#'   `"pbivnorm"` (the bivariate-normal CDF used internally). When the
#'   replicate variance path observed one or more non-converged replicates,
#'   `meta(result)$n_failed_replicates_total` carries the scalar total.
#'
#' @details
#' **Polychoric / polyserial semantics.** For `method != "pearson"`, each pair
#' is fit by a two-step MLE: weighted marginal thresholds (and, for
#' polyserial, a weighted standardization of the continuous side) are
#' estimated first, then `rho` is maximised over the weighted
#' log-likelihood via [stats::optimize()] on `(-1 + 1e-6, 1 - 1e-6)`.
#' Confidence intervals are constructed on the Fisher-z scale
#' (`atanh(rho)`) and back-transformed via `tanh` with truncation to
#' `[-1, 1]`. The Wald statistic `zeta.hat / SE(zeta.hat)` is referred to
#' a standard normal distribution, so `df = NA_integer_` — distinct from
#' the Pearson case where `df = n - 2` and the t-distribution is used.
#' Column label attributes are method-neutral (e.g. `"statistic"`, not
#' `"t-statistic"` / `"z-statistic"`); check `meta(result)$method` to
#' interpret the values.
#'
#' **Bivariate-normal assumption.** The polychoric / polyserial MLEs
#' assume the underlying latent variables are jointly bivariate-normal.
#' This is an unverified assumption; no runtime diagnostic is performed.
#'
#' **Taylor-path cost.** On a `survey_taylor` design, the variance path
#' for `method != "pearson"` is `O(n)` re-optimisations per variable pair
#' (a perturbation-based influence function). For large `n` and many
#' pairs, passing a `survey_replicate` design (one re-fit per replicate,
#' not per respondent) is substantially faster.
#'
#' **Replicate-type caveat.** Mannan (2025) verifies the replicate-weight
#' variance formula for jackknife and bootstrap replicates. BRR and Fay
#' replicates are admitted mechanically via the design's stored `scale`
#' / `rscales` coefficients, but the paper does not validate their
#' behaviour for this non-linear pseudo-likelihood estimator.
#'
#' @references
#' Cox, N. R. (1974). Estimation of the correlation between a continuous
#'   and a discrete variable. *Biometrics*, 30(1), 171-178.
#'
#' Mannan, H. (2025). SAS programs for estimation of weighted polychoric
#'   and weighted polyserial correlations in a complex survey. SSRN.
#'   \doi{10.2139/ssrn.6580480}
#'
#' Olsson, U. (1979). Maximum likelihood estimation of the polychoric
#'   correlation coefficient. *Psychometrika*, 44(4), 443-460.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' get_corr(d, x = c(ridageyr, bpxsy1))
#'
#' # Wide correlation matrix
#' get_corr(d, x = c(ridageyr, bpxsy1), format = "wide")
#'
#' # AAPOR-compliant
#' get_corr(
#'   d,
#'   x = c(ridageyr, bpxsy1),
#'   variance = c("ci", "moe"),
#'   n_weighted = TRUE
#' )
#'
#' # Polychoric correlation between two ordinal variables
#' df <- data.frame(
#'   id = 1:200,
#'   wt = runif(200, 0.5, 2),
#'   o1 = factor(sample(1:4, 200, replace = TRUE), ordered = TRUE),
#'   o2 = factor(sample(1:4, 200, replace = TRUE), ordered = TRUE)
#' )
#' d_ord <- as_survey(df, weights = wt)
#' get_corr(d_ord, x = c(o1, o2), method = "polychoric")
#' @family analysis
#' @export
get_corr <- function(
  design,
  x,
  group = NULL,
  format = c("long", "wide"),
  redundant = FALSE,
  diagonal = FALSE,
  variance = "ci",
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore",
  method = "pearson",
  ...,
  .id = NULL,
  .if_missing_var = NULL
) {
  if (S7::S7_inherits(design, survey_collection)) {
    return(.dispatch_over_collection(
      get_corr,
      design,
      x = {{ x }},
      group = {{ group }},
      method = method,
      ...,
      .id = .id,
      .if_missing_var = .if_missing_var,
      .caller_env = environment()
    ))
  }
  # ── Step 1: Validate ────────────────────────────────────────────────────────
  .check_unsupported_class(design, "get_corr")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )
  format <- match.arg(format)
  method <- match.arg(method, c("pearson", "polychoric", "polyserial"))

  # ── Step 2: Resolve variables ───────────────────────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  x_names_all <- .resolve_tidy_select(x_quo, design@data)

  # Method-aware non-numeric handling. Pearson: silently drop non-numeric
  # columns with a warning. Polychoric / polyserial: retain all columns and
  # let the latent-pair dispatcher gate on ordinal / canonicalization errors.
  if (identical(method, "pearson")) {
    x_names <- .drop_non_numeric(
      x_names_all,
      design@data,
      c(
        "!" = paste0(
          "{.fn get_corr} requires numeric variables. ",
          "Dropping non-numeric column{?s}: {.field {dropped}}."
        )
      ),
      "surveycore_warning_corr_non_numeric"
    )
  } else {
    x_names <- x_names_all
  }

  if (length(x_names) < 2L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn get_corr} requires at least 2 variables, but {.arg x} ",
          "resolved to {length(x_names)} variable{?s}."
        )
      ),
      class = "surveycore_error_insufficient_variables"
    )
  }

  # ── Step 3: Domain mask ─────────────────────────────────────────────────────
  domain_mask <- .apply_domain(design)

  # ── Step 4: Variable metadata and display names ─────────────────────────────
  x_meta_list <- lapply(x_names, function(nm) .extract_var_meta(design, nm))
  names(x_meta_list) <- x_names
  display_names <- .var_display_names(x_names, x_meta_list, label_vars)

  # ── Step 5: Pair plan and groups ────────────────────────────────────────────
  plan <- .pair_plan(length(x_names), redundant, diagonal)
  group_vars <- .resolve_groups(design, group_quo)
  is_long <- format == "long"
  rows_per_cell <- if (is_long) length(plan$row_i) else length(x_names)

  # ── Steps 6-9: Cells, pairs, small-cell warning, groups_df ──────────────────
  # .run_cells() (R/analysis-helpers.R) warns on a single-level group, builds
  # the cells, runs .corr_cells() and warns on small cells.
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    function(cells, call) {
      .corr_cells(
        cells,
        design,
        x_names,
        plan,
        rows_per_cell,
        method,
        na.rm,
        conf_level,
        self_n = is_long && isTRUE(diagonal),
        call = call
      )
    }
  )

  # ── Step 10: Group metadata and meta_args ───────────────────────────────────
  is_latent <- !identical(method, "pearson")
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    method = method,
    group = .build_group_meta(design, group_vars),
    x = x_meta_list
  )
  if (is_latent) {
    meta_args$bivariate_normal_cdf <- "pbivnorm"
  }
  if (is_latent && run$n_failed > 0L) {
    meta_args$n_failed_replicates_total <- as.integer(run$n_failed)
  }

  # ── Step 11: Wide format ────────────────────────────────────────────────────
  if (!is_long) {
    return(.corr_wide_result(
      run,
      x_names,
      display_names,
      plan,
      diagonal,
      design,
      meta_args
    ))
  }

  # ── Step 12: Long format ────────────────────────────────────────────────────
  cols <- .corr_long_cols(run, plan, display_names, is_latent)
  # With groups but no cell left, the group columns have always been NULL
  # here, which leaves the .survey_result group_cols NULL; keep that.
  groups_df <- if (length(group_vars) > 0L && length(run$cell) == 0L) {
    NULL
  } else {
    run$groups_df
  }
  var_col_list <- .corr_var_cols(cols, variance, conf_level, is_latent)

  col_vecs <- list(var1 = cols$var1, var2 = cols$var2, r = cols$r)
  col_vecs <- c(col_vecs, var_col_list)
  col_vecs$p_value <- cols$p_value
  col_vecs$statistic <- cols$statistic
  col_vecs$df <- cols$df
  col_vecs <- .add_count_cols(col_vecs, cols$n, cols$n_weighted, n_weighted)

  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    "survey_corr",
    design,
    meta_args,
    CORR_META_KEYS,
    estimate_cols = c("r"),
    statistic = "corr"
  )

  # For Taylor/twophase designs, store finite design df in .survey_result.
  is_taylor_like <- S7::S7_inherits(design, survey_taylor) ||
    S7::S7_inherits(design, survey_twophase)
  if (is_taylor_like) {
    design_df <- .degf(design)
    sr <- attr(result, ".survey_result")
    if (!is.null(sr)) {
      sr$df <- rep(design_df, nrow(result))
      attr(result, ".survey_result") <- sr
    }
  }

  # confint() builds the Fisher-z interval from these, read by name: it then
  # does not depend on which `variance` columns show, on `decimals`, or on
  # the row order of a filtered result (#458).
  result <- .store_confint_inputs(result, cols$r, cols$se)

  # ── Step 13: Convert var1/var2 to factors (levels in variable supply order) ─
  # Display strings determine the factor level values; supply order is
  # preserved. Same uniq_display levels across all groups.
  uniq_display <- unique(display_names)
  result$var1 <- factor(result$var1, levels = uniq_display)
  result$var2 <- factor(result$var2, levels = uniq_display)

  # ── Step 14: Attach method-neutral labels for `statistic`, `df`, `p_value` ─
  # The spec requires these three columns carry method-neutral `label`
  # attributes (e.g., "statistic", not "t-statistic" / "z-statistic") so
  # downstream gt consumers render consistently across Pearson and the
  # latent methods. Other columns are left un-labelled in this release to
  # preserve existing tests — full column-label coverage is a separate
  # follow-up (see MEMORY.md project_column_labels).
  result <- .attach_corr_inference_labels(result, name_style)

  # ── Step 15: Apply decimals and name style ──────────────────────────────────
  .apply_display(result, decimals, name_style)
}


# ── .attach_corr_inference_labels() ──────────────────────────────────────────
#
# Attach method-neutral `label` attributes to the three inference columns
# (`statistic`, `df`, `p_value`) of a survey_corr result. For name_style =
# "broom", the p_value column is named `p.value`.
.attach_corr_inference_labels <- function(result, name_style) {
  saved_meta <- attr(result, ".meta")
  saved_class <- class(result)

  p_value_col <- if (identical(name_style, "broom")) "p.value" else "p_value"

  if ("statistic" %in% names(result)) {
    attr(result[["statistic"]], "label") <- "statistic"
  }
  if ("df" %in% names(result)) {
    attr(result[["df"]], "label") <- "df"
  }
  if (p_value_col %in% names(result)) {
    attr(result[[p_value_col]], "label") <- "p-value"
  }

  attr(result, ".meta") <- saved_meta
  class(result) <- saved_class
  result
}
