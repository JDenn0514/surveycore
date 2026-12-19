# R/analysis-variance.R
#
# Design-based finite-population variance estimation for survey designs.
# Exported function: get_variance()
#
# Internal helpers: analysis-variance-helpers.R

# ── get_variance() ────────────────────────────────────────────────────────────

#' Design-Based Population Variance for a Survey Design
#'
#' Compute the design-based estimate of the finite-population variance for one
#' or more numeric variables in a survey design, with optional grouping,
#' uncertainty quantification, and metadata-driven labelling. Matches
#' `survey::svyvar()` numerically (Kish `n/(n-1)` correction) on Taylor,
#' replicate, twophase, and nonprob designs.
#'
#' @details
#' Confidence intervals use the normal-Wald approximation on the SE of the
#' variance estimate: `ci_low = variance - z * se`,
#' `ci_high = variance + z * se`, where `z = qnorm((1 + conf_level) / 2)`.
#' The bounds are **not clamped**. When the true variance is near zero with
#' wide SE, `ci_low` may be negative. Users who want non-negative lower
#' bounds can clamp at `0` post-hoc. This behaviour matches
#' `survey::svyvar()`.
#'
#' Under `na_handling = "pairwise"` (the default), each focal variable
#' contributes its own per-variable complete-case count to `n`. Under
#' `na_handling = "listwise"`, every output row shares the intersection
#' complete-case count — rows with `NA` in any selected variable are
#' excluded from every variable's calculation.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`. Also accepts a
#'   [`survey_collection`].
#' @param x <[`tidy-select`][tidyselect::language]> One or more unquoted
#'   numeric variable names. Must resolve to at least one numeric column;
#'   non-numeric columns are rejected (no silent drop).
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`.
#' @param variance `NULL` or a character vector of one or more of `"se"`,
#'   `"ci"`, `"var"`, `"cv"`, `"moe"`, `"deff"`. Controls which uncertainty
#'   columns appear in the output. Default `"ci"`.
#' @param conf_level Numeric scalar in (0, 1). Confidence level for intervals.
#'   Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   sum of weights for non-NA, positive-weight observations in each row's
#'   estimate. Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns to this many decimal places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Minimum unweighted cell count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR guidance).
#' @param na.rm Logical. If `TRUE` (default), `NA` values in the focal
#'   variable are excluded from the estimate and rows with `NA` in any
#'   grouping variable are excluded from the output. If `FALSE`, `NA`
#'   propagates to produce `NaN` estimates.
#' @param na_handling `"pairwise"` (default) or `"listwise"`. In
#'   multi-variable mode controls whether each focal variable uses its own
#'   complete-case set (`"pairwise"`) or the intersection across all focal
#'   variables (`"listwise"`). Ignored when `na.rm = FALSE`.
#' @param label_values Logical. Accepted for API consistency across `get_*()`
#'   functions. Used to convert grouping-variable codes to value labels.
#'   Default `TRUE`.
#' @param label_vars Logical. If `TRUE` (default), the `name` column
#'   shows variable labels when available (falling back to raw names).
#' @param name_style `"surveycore"` (default) or `"broom"`. Under `"broom"`,
#'   renames `variance` → `estimate`, `se` → `std.error`, `ci_low` →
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
#' @return A `survey_variance` tibble (also inheriting `survey_result`).
#'   Columns, in order:
#' \itemize{
#'   \item `[.id]` — survey identifier column, only when `design` is a
#'     [`survey_collection`].
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `name` — focal variable name (or its label when `label_vars = TRUE`).
#'   \item `variance` — design-based point estimate of the finite-population
#'     variance. Note: the column is always named `variance` regardless of the
#'     `variance` parameter (which controls uncertainty columns, not this
#'     column). `NaN` for degenerate cells; exact `0` for constant-in-domain
#'     variables.
#'   \item Uncertainty columns (`se`, `var`, `cv`, `ci_low`, `ci_high`,
#'     `moe`, `deff`) — only those requested via the `variance` parameter.
#'     The `var` uncertainty column is the variance of the estimated variance,
#'     distinct from the `variance` point estimate column.
#'   \item `n` — unweighted count of non-NA observations used.
#'   \item `n_weighted` — sum of weights (only when `n_weighted = TRUE`).
#' }
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' get_variance(d, ridageyr)
#'
#' # Multiple variables
#' get_variance(d, c(ridageyr, bpxsy1))
#'
#' # With grouping
#' get_variance(d, ridageyr, group = riagendr)
#' @family analysis
#' @export
get_variance <- function(
  design,
  x,
  group = NULL,
  variance = "ci",
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  na_handling = c("pairwise", "listwise"),
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore",
  ...,
  .id = NULL,
  .if_missing_var = NULL
) {
  if (S7::S7_inherits(design, survey_collection)) {
    return(.dispatch_over_collection(
      get_variance,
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
  .check_unsupported_class(design, "get_variance")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )
  na_handling <- match.arg(na_handling)

  # ── Step 2: Resolve variables, groups, domain ───────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  var_names <- .resolve_tidy_select(x_quo, design@data)

  if (length(var_names) == 0L) {
    cli::cli_abort(
      c(
        "x" = "{.fn get_variance} requires at least one variable.",
        "i" = "{.arg x} resolved to 0 variables."
      ),
      class = "surveycore_error_wrong_variable_count"
    )
  }

  for (vn in var_names) {
    .check_numeric_variable(design@data[[vn]], vn, fn = "get_variance")
  }

  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  degf <- Inf # Normal approximation; matches survey::svyvar() default

  x_meta_list <- lapply(var_names, function(vn) .extract_var_meta(design, vn))
  names(x_meta_list) <- var_names

  # ── Steps 3-10: Cells, variance step, warnings, groups_df ───────────────────
  # .run_cells() (R/analysis-helpers.R) warns on a single-level group, builds
  # the cells, runs .variance_cells() and warns on small cells.
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    function(cells, call) {
      .variance_cells(
        cells,
        design,
        var_names,
        x_meta_list,
        na.rm,
        na_handling,
        label_vars,
        call = call
      )
    }
  )

  var_cols <- .add_variance_cols(
    se_vec = run$se,
    estimate_vec = run$variance,
    se_srs_vec = run$se_srs,
    conf_level = conf_level,
    degf = degf,
    variance = variance
  )

  col_vecs <- list()
  col_vecs$name <- run$name
  col_vecs$variance <- run$variance
  col_vecs <- c(col_vecs, var_cols)
  col_vecs <- .add_count_cols(col_vecs, run$n, run$n_weighted, n_weighted)

  # ── Step 11: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)

  design_class <- class(design)[[1L]]

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = group_meta,
    x = x_meta_list,
    design_class = design_class,
    name_style = name_style,
    min_cell_n = min_cell_n,
    na_handling = na_handling
  )

  # ── Step 12: Assemble result ────────────────────────────────────────────────
  result <- .make_result_tibble(
    col_vecs,
    run$groups_df,
    "survey_variance",
    design,
    meta_args,
    VARIANCE_META_KEYS
  )

  # ── Step 13: Apply decimals and name style ──────────────────────────────────
  result <- .apply_display(result, decimals, name_style)

  # ── Step 14: Attach column-level label attributes ───────────────────────────
  result <- .attach_variance_labels(
    result,
    conf_level,
    name_style,
    group_vars,
    design
  )

  result
}


# ── .attach_variance_labels() ─────────────────────────────────────────────────
#
# Attach `label` attributes to every column in a survey_variance result
# tibble, for gt integration. Preserves the .meta attribute and S3 class.
#
# @param result        A survey_variance tibble (post-name-style rename).
# @param conf_level    Numeric scalar. Used to interpolate CI bound labels.
# @param name_style    Character(1). "surveycore" or "broom" — determines
#                      the actual column names in `result`.
# @param group_vars    Character vector of group variable names (raw).
# @param design        The survey design object (used for group-var labels).
# @return The tibble with labels attached to every column, unchanged
#         otherwise.
.attach_variance_labels <- function(
  result,
  conf_level,
  name_style,
  group_vars,
  design
) {
  saved_meta <- attr(result, ".meta")
  saved_class <- class(result)

  conf_pct <- formatC(100 * conf_level, digits = 0, format = "f")

  # Canonical label map keyed by surveycore column names
  lbl_map_surveycore <- c(
    name = "Variable",
    variance = "Variance",
    se = "SE",
    var = "Variance of estimate",
    ci_low = paste0(conf_pct, "% CI low"),
    ci_high = paste0(conf_pct, "% CI high"),
    cv = "CV",
    moe = "Margin of error",
    deff = "Design effect",
    n = "N",
    n_weighted = "Weighted N"
  )

  # Broom renames: variance → estimate, se → std.error, ci_low → conf.low,
  # ci_high → conf.high. Build a matching map keyed by broom column names.
  if (identical(name_style, "broom")) {
    lbl_map <- c(
      name = "Variable",
      estimate = "Variance",
      std.error = "SE",
      var = "Variance of estimate",
      conf.low = paste0(conf_pct, "% CI low"),
      conf.high = paste0(conf_pct, "% CI high"),
      cv = "CV",
      moe = "Margin of error",
      deff = "Design effect",
      n = "N",
      n_weighted = "Weighted N"
    )
  } else {
    lbl_map <- lbl_map_surveycore
  }

  for (nm in names(result)) {
    if (nm %in% names(lbl_map)) {
      attr(result[[nm]], "label") <- lbl_map[[nm]]
    } else if (nm %in% group_vars) {
      gv_label <- design@metadata@variable_labels[[nm]] %||%
        attr(design@data[[nm]], "label", exact = TRUE) %||%
        nm
      attr(result[[nm]], "label") <- gv_label
    }
  }

  attr(result, ".meta") <- saved_meta
  class(result) <- saved_class
  result
}
