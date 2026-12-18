# R/analysis-quantiles.R
#
# Survey-weighted quantile estimation (Woodruff 1952 method).
# Exported function: get_quantiles()
#
# Internal helpers: analysis-quantiles-helpers.R

# ── get_quantiles() ───────────────────────────────────────────────────────────

#' Survey-Weighted Quantiles
#'
#' Compute survey-weighted quantiles (including the median) for a single
#' numeric variable using the Woodruff (1952) confidence interval method.
#' Supports optional grouping, domain estimation, and all five survey design
#' classes.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`.
#' @param x <[`tidy-select`][tidyselect::language]> A single unquoted numeric
#'   variable name. Must resolve to exactly one numeric column.
#' @param probs Numeric vector of probabilities in (0, 1). Default
#'   `c(0.25, 0.5, 0.75)` (IQR + median).
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`.
#' @param variance `NULL` or a character vector from `"se"`, `"ci"`, `"var"`,
#'   `"cv"`, `"moe"`, `"deff"`. Controls which uncertainty columns appear in
#'   the output. CIs use the Woodruff (1952) back-transformation method and
#'   are **not** symmetric around the estimate. The t critical value takes
#'   its degrees of freedom from the rows each estimate uses: only PSUs and
#'   strata holding a row in the filtered domain, the group, and (with
#'   `na.rm = TRUE`) the non-missing values count, as `survey::degf()` does
#'   on the design `survey::svyquantile()` receives. On a replicate design
#'   the df is the column rank of the replicate weights over those rows,
#'   minus one. A `survey_nonprob` design takes the df of the design built
#'   from the same weights: the replicate rank minus one with replicate
#'   weights, and the row count minus one without. `"deff"` is always `NA`
#'   for quantiles (no closed-form SRS SE). Default `"ci"`.
#' @param conf_level Numeric scalar in (0, 1). Confidence level for Woodruff
#'   intervals. Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   sum of weights for non-NA observations in each group. Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `estimate`, `se`, `ci_low`, `ci_high`) to this many
#'   decimal places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Minimum unweighted cell count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR guidance).
#' @param na.rm Logical. If `TRUE` (default), `NA` values in the analysis
#'   variable are excluded from calculations. If `FALSE`, any `NA` values in
#'   the analysis variable cause all quantile estimates for that cell to be
#'   `NA_real_`. Observations where any group variable is `NA` are always
#'   excluded from the output when `na.rm = TRUE`; when `na.rm = FALSE` they
#'   are collected into their own group row (appearing after all non-`NA` rows).
#' @param label_values Logical. Accepted for API consistency across `get_*()`
#'   functions. For `get_quantiles()`, no value-level cells appear in the
#'   output, so this parameter has no effect. Default `TRUE`.
#' @param label_vars Logical. Accepted for API uniformity; has no visible
#'   effect on `get_quantiles()` output. Default `TRUE`.
#' @param name_style `"surveycore"` (default) or `"broom"`. When `"broom"`,
#'   renames `se` → `std.error`, `ci_low` → `conf.low`,
#'   `ci_high` → `conf.high`. The `estimate` column is unchanged.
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
#' @return A `survey_quantiles` tibble (also inheriting `survey_result`).
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `quantile` — probability label: `"p25"`, `"p50"`, etc.
#'   \item `estimate` — weighted quantile estimate.
#'   \item Variance columns (`se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#'     `deff`) — only those requested via `variance`. CIs are Woodruff
#'     intervals and are generally asymmetric around `estimate`. `deff` is
#'     always `NA` for quantile estimates: computing it requires a kernel
#'     density estimate at the quantile point (the Woodruff SRS approximation
#'     used by `survey::svyquantile(deff = TRUE)`), which is not implemented.
#'   \item `n` — unweighted count of observations in the active domain used
#'     in the estimate. When `na.rm = TRUE`, counts only non-NA observations;
#'     when `na.rm = FALSE`, counts all active-domain rows (including NAs,
#'     though the estimate will be `NA_real_`).
#'   \item `n_weighted` — sum of weights (only when requested).
#' }
#' One row per (group combination × quantile probability). The variable name
#' and `probs` vector are stored in `meta(result)`.
#'
#' @references
#' Woodruff, R. S. (1952). Confidence intervals for medians and other
#' position measures. *Journal of the American Statistical Association*,
#' **47**(260), 635–646.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#'
#' # IQR + median (default)
#' get_quantiles(d, ridageyr)
#'
#' # Median only with SE
#' get_quantiles(d, ridageyr, probs = 0.5, variance = c("ci", "se"))
#'
#' # Grouped quartiles
#' get_quantiles(d, ridageyr, group = riagendr)
#' @family analysis
#' @export
get_quantiles <- function(
  design,
  x,
  probs = c(0.25, 0.5, 0.75),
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
      get_quantiles,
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
  .check_unsupported_class(design, "get_quantiles")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )

  .check_probs(probs)

  # ── Step 2: Resolve variable, groups, domain ────────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  x_names <- .resolve_tidy_select(x_quo, design@data)

  .require_one_var(x_names, "get_quantiles")
  x_name <- x_names[[1L]]
  x_col <- design@data[[x_name]]

  .check_numeric_variable(x_col, x_name, fn = "get_quantiles")

  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  # A two-phase design keeps its phase-1-only rows in @data with a finite
  # phase-1 weight. They carry no phase-2 measurement, so every quantile
  # cell, its weighted ECDF and its group combinations use phase-2 rows only,
  # as survey::svyquantile() does (issue #328).
  if (S7::S7_inherits(design, survey_twophase)) {
    domain_mask <- domain_mask & design@data[[design@variables$subset]]
  }

  # ── Steps 3 to 7: Cells and cell warnings ───────────────────────────────────
  # .run_cells() warns on a single-level group, builds the group cells, runs
  # .quantile_cells() over them, warns on small cells and builds groups_df.
  x_meta <- .extract_var_meta(design, x_name)
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    compute = function(cells, call) {
      .quantile_cells(
        cells,
        design,
        x_col,
        probs,
        conf_level,
        na.rm,
        call = call
      )
    },
    single_level = "quantile"
  )
  acc_estimate <- run$estimate

  # ── Step 8: Build variance column vectors ───────────────────────────────────
  # Quantile CIs use Woodruff back-transformation (asymmetric); SE is derived
  # from the Woodruff CI. Cannot use .add_variance_cols() directly.
  var_cols <- .quantile_variance_cols(
    variance,
    acc_estimate,
    run$se,
    run$ci_low,
    run$ci_high
  )

  # ── Step 9: Assemble col_vecs ───────────────────────────────────────────────
  col_vecs <- list()
  col_vecs$quantile <- run$quantile
  col_vecs$estimate <- acc_estimate
  col_vecs <- c(col_vecs, var_cols)
  col_vecs <- .add_count_cols(col_vecs, run$n, run$n_weighted, n_weighted)

  # ── Step 11: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)
  x_list <- stats::setNames(list(x_meta), x_name)

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    probs = probs,
    group = group_meta,
    x = x_list
  )

  # ── Step 12: Assemble result ────────────────────────────────────────────────
  result <- .make_result_tibble(
    col_vecs,
    run$groups_df,
    "survey_quantiles",
    design,
    meta_args,
    QUANTILES_META_KEYS,
    estimate_cols = c("estimate"),
    statistic = "quantile"
  )
  result <- .store_quantile_inference(result, design, run, conf_level)

  # ── Step 13: Apply decimals and name style ──────────────────────────────────
  .apply_display(result, decimals, name_style)
}
