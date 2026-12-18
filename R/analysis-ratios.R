# R/analysis-ratios.R
#
# Survey-weighted ratio estimation via delta method or direct per-replicate.
# Exported function: get_ratios()
#
# Internal helpers: analysis-ratios-helpers.R

# ── get_ratios() ──────────────────────────────────────────────────────────────

#' Survey-Weighted Ratio Estimation
#'
#' Estimate the ratio of two survey-weighted totals (numerator / denominator)
#' for a survey design object. Uses the delta method (linearization) for
#' variance estimation for Taylor, SRS, calibrated, and two-phase designs, and
#' direct per-replicate computation for replicate-weight designs. Both
#' approaches are equivalent to `survey::svyratio()` for their respective
#' design types.
#' Supports optional grouping, domain estimation, and all five survey design
#' classes.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`.
#' @param numerator <[`tidy-select`][tidyselect::language]> A single unquoted
#'   numeric variable name for the numerator. Must resolve to exactly one
#'   numeric column.
#' @param denominator <[`tidy-select`][tidyselect::language]> A single unquoted
#'   numeric variable name for the denominator. Must resolve to exactly one
#'   numeric column. All in-domain values must not sum to zero.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Rows where
#'   the grouping variable is `NA` are excluded from all groups and do not
#'   appear in the output. This matches `dplyr::group_by()` semantics.
#'   Default `NULL`.
#' @param variance `NULL` or a character vector from `"se"`, `"ci"`, `"var"`,
#'   `"cv"`, `"moe"`, `"deff"`. Controls which uncertainty columns appear in
#'   the output. Default `"ci"`.
#' @param conf_level Numeric scalar in (0, 1). Confidence level for
#'   confidence intervals. Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   sum of weights for rows where both numerator and denominator are non-NA
#'   in each group. Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `ratio`, `se`, `ci_low`, `ci_high`) to this many decimal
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
#'   functions. For `get_ratios()`, no value-level cells appear in the output,
#'   so this parameter has no effect. Default `TRUE`.
#' @param label_vars Logical. Accepted for API uniformity; has no visible
#'   effect on `get_ratios()` output. Default `TRUE`.
#' @param name_style `"surveycore"` (default) or `"broom"`. When `"broom"`,
#'   renames `ratio` → `estimate`, `se` → `std.error`, `ci_low` →
#'   `conf.low`, `ci_high` → `conf.high`.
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
#' size n. This is the design effect of `survey::svyratio(deff = "replace")`.
#'
#' `survey::svyratio(deff = TRUE)` also multiplies the SRS variance by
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
#' A ratio's SRS variance is the SRS variance of the total of the linearized
#' variable `numerator - ratio * denominator`, divided by the squared
#' denominator total, as in `survey::svyratio()`. On a replicate design the
#' design variance is the ratio's own replicate variance. On such a design
#' `survey::svyratio(deff = TRUE)` puts the replicate variance of the
#' linearized total in place of it, so its `deff` differs slightly (1.3% on
#' the package's test data). `survey` 4.5 has no replicate-design ratio
#' `deff = "replace"`.
#'
#' @return A `survey_ratios` tibble (also inheriting `survey_result`).
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `ratio` — estimated ratio (weighted total of numerator / weighted
#'     total of denominator).
#'   \item Variance columns (`se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#'     `deff`) — only those requested via `variance`.
#'   \item `n` — unweighted count of rows where both numerator and denominator
#'     are non-NA.
#'   \item `n_weighted` — sum of weights (only when requested).
#' }
#' Numerator and denominator variable names are stored in `meta(result)`, not
#' as output columns. Use `meta(result)$numerator` and
#' `meta(result)$denominator` to access them.
#'
#' On a Taylor or replicate design (including a `survey_nonprob` design with
#' replicate weights), the result also stores the joint covariance matrix of
#' its estimates, covering every pair of rows. Read it with `vcov(result)`; see
#' [vcov.survey_result()].
#'
#' @examples
#' d <- as_survey(pew_npors_2025, weights = weight, strata = stratum)
#'
#' # Ratio of prayer frequency to in-person attendance frequency
#' get_ratios(d, numerator = pray, denominator = attendper)
#'
#' # With grouped estimates
#' get_ratios(d, pray, attendper, group = gender)
#'
#' # AAPOR-compliant output
#' get_ratios(d, pray, attendper, variance = c("ci", "moe"), n_weighted = TRUE)
#' @family analysis
#' @export
get_ratios <- function(
  design,
  numerator,
  denominator,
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
      get_ratios,
      design,
      numerator = {{ numerator }},
      denominator = {{ denominator }},
      group = {{ group }},
      ...,
      .id = .id,
      .if_missing_var = .if_missing_var,
      .caller_env = environment()
    ))
  }
  # ── Step 1: Validate ────────────────────────────────────────────────────────
  .check_unsupported_class(design, "get_ratios")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )

  # ── Step 2: Resolve variables, groups, domain ─────────────────────────────
  num_quo <- rlang::enquo(numerator)
  denom_quo <- rlang::enquo(denominator)
  group_quo <- rlang::enquo(group)

  num_names <- .resolve_tidy_select(num_quo, design@data)
  denom_names <- .resolve_tidy_select(denom_quo, design@data)

  if (length(num_names) != 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn get_ratios} requires exactly one ",
          "{.arg numerator} variable."
        ),
        "i" = "{.arg numerator} resolved to {length(num_names)} variable{?s}."
      ),
      class = "surveycore_error_wrong_variable_count"
    )
  }

  if (length(denom_names) != 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn get_ratios} requires exactly one {.arg denominator} variable."
        ),
        "i" = paste0(
          "{.arg denominator} resolved to {length(denom_names)} variable{?s}."
        )
      ),
      class = "surveycore_error_wrong_variable_count"
    )
  }

  num_name <- num_names[[1L]]
  denom_name <- denom_names[[1L]]
  y_col <- design@data[[num_name]]
  x_col <- design@data[[denom_name]]

  .check_numeric_variable(
    y_col,
    num_name,
    fn = "get_ratios",
    arg = "numerator"
  )
  .check_numeric_variable(
    x_col,
    denom_name,
    fn = "get_ratios",
    arg = "denominator"
  )

  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  degf <- Inf # Normal approximation; matches survey::svyratio() default

  # ── Steps 3 to 7: Cells, Taylor SE step, cell warnings ────────────────────
  # .run_cells() warns on a single-level group, builds the group cells, runs
  # .ratio_cells() over them, warns on small cells and builds groups_df.
  num_meta <- .extract_var_meta(design, num_name)
  denom_meta <- .extract_var_meta(design, denom_name)
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    compute = function(cells, call) {
      .ratio_cells(
        cells,
        design,
        num_name,
        denom_name,
        y_col,
        x_col,
        na.rm,
        call = call
      )
    }
  )
  acc_ratio <- run$ratio
  acc_se <- run$se

  # ── Step 8: Build variance columns ────────────────────────────────────────
  var_cols <- .add_variance_cols(
    se_vec = acc_se,
    estimate_vec = acc_ratio,
    se_srs_vec = run$se_srs,
    conf_level = conf_level,
    degf = degf,
    variance = variance
  )

  # ── Step 9: Assemble col_vecs ─────────────────────────────────────────────
  col_vecs <- list()
  col_vecs$ratio <- acc_ratio
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- run$n

  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- run$n_weighted
  }

  # ── Step 11: Build meta_args ──────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = group_meta,
    numerator = c(list(name = num_name), num_meta),
    denominator = c(list(name = denom_name), denom_meta)
  )

  # ── Step 12: Assemble result ───────────────────────────────────────────────
  # The .survey_result df is left at its Inf default, the same df the
  # ci_low/ci_high columns use, so confint() returns the same interval.
  result <- .make_result_tibble(
    col_vecs,
    run$groups_df,
    "survey_ratios",
    design,
    meta_args,
    RATIOS_META_KEYS,
    estimate_cols = c("ratio"),
    statistic = "ratio"
  )
  # Taylor: attach the matrix of the SE step. Other routes: run$v is NULL,
  # so .attach_joint_vcov() computes it here (or stores none), as before.
  result <- .attach_joint_vcov(result, design, run$joint, v = run$v)
  # confint() reads the unrounded estimate and SE by name (#499).
  result <- .store_confint_inputs(result, acc_ratio, acc_se)

  # ── Step 13: Apply decimals and name style ────────────────────────────────
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}
