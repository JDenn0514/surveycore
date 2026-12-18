# R/analysis-means.R
#
# Weighted mean estimation for survey designs.
# Exported function: get_means()
#
# Internal helpers: analysis-means-helpers.R

# ── get_means() ───────────────────────────────────────────────────────────────

#' Weighted Mean for a Survey Design
#'
#' Compute the weighted mean of a single numeric variable in a survey design,
#' with optional grouping, uncertainty quantification, and metadata-driven
#' labelling.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`.
#' @param x <[`tidy-select`][tidyselect::language]> A single unquoted numeric
#'   variable name. Must resolve to exactly one numeric column.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`.
#' @param variance `NULL` or a character vector of one or more of `"se"`,
#'   `"ci"`, `"var"`, `"cv"`, `"moe"`, `"deff"`. Controls which uncertainty
#'   columns appear in the output. Default `"ci"`.
#' @param conf_level Numeric scalar in (0, 1). Confidence level for intervals.
#'   Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   sum of weights for non-NA observations in each group. Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `mean`, `se`, `ci_low`, `ci_high`) to this many decimal
#'   places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Minimum unweighted cell count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR guidance).
#' @param na.rm Logical. If `TRUE` (default), `NA` values are excluded from
#'   analysis: observations where the analysis variable is `NA` are dropped
#'   from calculations, and observations where any group variable is `NA` are
#'   excluded from the output. If `FALSE`, `NA` observations in the analysis
#'   variable are included in calculations, and observations where a group
#'   variable is `NA` are collected into their own group row in the output
#'   (appearing after all non-`NA` group rows).
#' @param label_values Logical. Accepted for API consistency across `get_*()`
#'   functions. For `get_means()`, no value-level cells appear in the output,
#'   so this parameter has no effect. Default `TRUE`.
#' @param label_vars Logical. Accepted for API uniformity; has no visible
#'   effect since `get_means()` output contains no variable-name value cells.
#'   Default `TRUE`.
#' @param name_style `"surveycore"` (default) or `"broom"`. When `"broom"`,
#'   renames `mean` → `estimate`, `se` → `std.error`, etc.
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
#' @section Design effect:
#' `deff` is the design variance of each estimate divided by its variance
#' under a simple random sample (SRS) of the same size, drawn with
#' replacement. The SRS variance uses the weighted variance estimate of the
#' variable, as `survey::svyvar()` computes it, divided by the cell's sample
#' size n. This is the design effect of `survey::svymean(deff = "replace")`.
#'
#' `survey::svymean(deff = TRUE)` also multiplies the SRS variance by
#' `1 - n / N`, where N is the sum of the weights. surveycore leaves that
#' factor out, so `deff` does not depend on the scale of the weights. On
#' weights that sum to the sample size, as in `gss_2024`, that factor is 0
#' or close to 0 and `deff = TRUE` is `NA` or many times too large. On
#' weights that sum to a large population the two differ by less than n / N.
#'
#' A cell with one row has no sample variance, so its `deff` is `NA`.
#'
#' On a two-phase design, `survey` counts every phase-2 row in n for a
#' domain, a group, or a variable with `NA` values. surveycore counts the
#' cell's rows, as `survey` does on every other design. The two `deff`
#' values then differ; the SEs agree.
#'
#' @return A `survey_means` tibble (also inheriting `survey_result`). Columns:
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `mean` — weighted mean estimate.
#'   \item Variance columns (`se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#'     `deff`) — only those requested via `variance`.
#'   \item `df` — degrees of freedom used for CI calculation. Present only for
#'     `survey_taylor` designs with an active `@calibration` object
#'     (GREG-corrected SE); counts only the PSUs and strata holding a row in
#'     the cell. For all other designs the normal approximation
#'     (`Inf`) is used and `df` is not included. `confint()` on the result
#'     uses the same df, so it reproduces `ci_low` and `ci_high`.
#'   \item `n` — unweighted count of non-NA observations used in the estimate.
#'   \item `n_weighted` — sum of weights (only when requested).
#' }
#' The variable name is stored in `meta(result)$x`, not as a column.
#' Use `meta(result)` to access design type, variable labels, and other
#' metadata.
#'
#' On a Taylor or replicate design (including a `survey_nonprob` design with
#' replicate weights), the result also stores the joint covariance matrix of
#' its estimates, covering every pair of rows. Read it with `vcov(result)`; see
#' [vcov.survey_result()].
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' get_means(d, ridageyr)
#'
#' # With grouped estimate
#' get_means(d, ridageyr, group = riagendr)
#'
#' # AAPOR-compliant
#' get_means(d, ridageyr, variance = c("ci", "moe"), n_weighted = TRUE)
#' @family analysis
#' @export
get_means <- function(
  design,
  x,
  group = NULL,
  variance = "ci",
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore",
  ...,
  .id = NULL,
  .if_missing_var = NULL
) {
  if (S7::S7_inherits(design, survey_collection)) {
    return(.dispatch_over_collection(
      get_means,
      design,
      x = {{ x }},
      group = {{ group }},
      ...,
      .id = .id,
      .if_missing_var = .if_missing_var,
      .caller_env = environment()
    ))
  }
  # ── Step 1: Validate ────────────────────────────────────────────────────────
  .check_unsupported_class(design, "get_means")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )

  # ── Step 2: Resolve variable, groups, domain ────────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  x_names <- .resolve_tidy_select(x_quo, design@data)

  if (length(x_names) != 1L) {
    cli::cli_abort(
      c(
        "x" = "{.fn get_means} requires exactly one variable.",
        "i" = "{.arg x} resolved to {length(x_names)} variable{?s}."
      ),
      class = "surveycore_error_wrong_variable_count"
    )
  }

  x_name <- x_names[[1L]]
  x_col <- design@data[[x_name]]

  .check_numeric_variable(x_col, x_name, fn = "get_means")

  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  degf <- Inf # Normal approximation; matches survey::svymean() default

  # ── Steps 3 to 7: Cells, Taylor SE step, cell warnings ──────────────────────
  # .run_cells() warns on a single-level group, builds the group cells, runs
  # .mean_cells() over them, warns on small cells and builds groups_df.
  x_meta <- .extract_var_meta(design, x_name)
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    compute = function(cells, call) {
      .mean_cells(cells, design, x_name, x_col, na.rm, call = call)
    }
  )
  acc_mean <- run$mean
  acc_se <- run$se
  acc_df <- run$df

  # ── Step 8: Build column vectors ────────────────────────────────────────────
  # Use per-cell df from .taylor_mean_cell() when calibration is active;
  # fall back to Inf (normal approximation) for non-Taylor or uncalibrated.
  has_calibration <- S7::S7_inherits(design, survey_taylor) &&
    !is.null(design@calibration) &&
    length(design@calibration) > 0L
  effective_degf <- if (has_calibration) acc_df else degf

  var_cols <- .add_variance_cols(
    se_vec = acc_se,
    estimate_vec = acc_mean,
    se_srs_vec = run$se_srs,
    conf_level = conf_level,
    degf = effective_degf,
    variance = variance
  )

  col_vecs <- list()
  col_vecs$mean <- acc_mean
  col_vecs <- c(col_vecs, var_cols)
  # Add df column only for calibrated Taylor designs
  if (has_calibration) {
    col_vecs$df <- acc_df
  }
  col_vecs$n <- run$n

  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- run$n_weighted
  }

  # ── Step 10: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)
  x_list <- stats::setNames(list(x_meta), x_name)

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = group_meta,
    x = x_list
  )

  # ── Step 11: Assemble result ────────────────────────────────────────────────
  # Determine cell_df for .survey_result attribute. It must equal the df
  # behind the ci_low/ci_high columns, so confint() returns the same interval:
  #   - Calibrated Taylor: per-cell df from .taylor_mean_cell()
  #   - Everything else: Inf (NULL defaults to Inf in .make_result_tibble())
  cell_df_attr <- if (has_calibration) {
    cell_df_vec <- acc_df
    cell_df_vec[is.na(cell_df_vec)] <- Inf
    cell_df_vec
  } else {
    NULL
  }

  result <- .make_result_tibble(
    col_vecs,
    run$groups_df,
    "survey_means",
    design,
    meta_args,
    MEANS_META_KEYS,
    estimate_cols = c("mean"),
    statistic = "mean",
    cell_df = cell_df_attr
  )
  # Taylor: attach the matrix of the SE step. Replicate: run$v is NULL, so
  # .svy_rep_vcov() computes it here, as before.
  result <- .attach_joint_vcov(result, design, run$joint, v = run$v)
  # confint() reads the unrounded estimate and SE by name (#499).
  result <- .store_confint_inputs(result, acc_mean, acc_se)

  # ── Step 12: Apply decimals and name style ──────────────────────────────────
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}
