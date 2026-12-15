# R/analysis-totals.R
#
# Weighted total estimation for survey designs.
# Exported function: get_totals()
#
# Internal helpers: analysis-totals-helpers.R

# ── get_totals() ──────────────────────────────────────────────────────────────

#' Weighted Total for a Survey Design
#'
#' Compute the estimated population total of a numeric variable in a survey
#' design, one total per level of a categorical variable, or the estimated
#' population size when no variable is supplied.
#' Supports optional grouping, uncertainty quantification, and metadata-driven
#' labelling.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`.
#' @param x <[`tidy-select`][tidyselect::language]> Optional single unquoted
#'   variable name. When `NULL` (default), estimates the population
#'   size (sum of weights). When numeric, estimates the weighted sum
#'   (sum of w_i * x_i). When a factor or character vector, returns one row
#'   per level: the level's total is the weighted sum of its 0/1 indicator,
#'   the same estimate and standard error as `survey::svytotal()` on a factor.
#'   Factor levels keep their declared order and character levels sort
#'   ascending. A level with no observed rows in the active domain is dropped,
#'   as in [get_freqs()]; `survey::svytotal()` returns it as a zero row.
#'   Logical and other column types are rejected.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Default `NULL`.
#' @param variance `NULL` or a character vector from `"se"`, `"ci"`, `"var"`,
#'   `"cv"`, `"moe"`, `"deff"`. Default `"ci"`.
#' @param conf_level Numeric scalar in (0, 1). Default `0.95`.
#' @param n_weighted Logical. For `get_totals(d)` (no variable), equals the
#'   `total` column and is included for API uniformity. For a numeric `x`,
#'   adds the sum of weights for non-NA observations. For a categorical `x`,
#'   adds the sum of weights at each level, which equals `total`. Default
#'   `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `total`, `se`, `ci_low`, `ci_high`) to this many decimal
#'   places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Default `30L`.
#' @param na.rm Logical. If `TRUE` (default), `NA` values are excluded from
#'   analysis: observations where the analysis variable is `NA` are dropped
#'   from calculations, and observations where any group variable is `NA` are
#'   excluded from the output. If `FALSE`, `NA` observations in the analysis
#'   variable are included in calculations, and observations where a group
#'   variable is `NA` are collected into their own group row in the output
#'   (appearing after all non-`NA` group rows). For a categorical `x`,
#'   `FALSE` also adds an `NA` level row after the other levels, holding the
#'   total of the rows where `x` is `NA`.
#' @param label_values Logical. If `TRUE` (default), group columns and the
#'   level column of a categorical `x` show value labels where they exist.
#'   For a numeric `x`, no value-level cells appear in the output.
#' @param label_vars Logical. Accepted for API uniformity. Default `TRUE`.
#' @param name_style `"surveycore"` (default) or `"broom"`.
#' @param ... Additional arguments forwarded to `.dispatch_over_collection()`
#'   when `design` is a [`survey_collection`]. For single-survey inputs these
#'   arguments are ignored.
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
#' size n. This is the design effect of `survey::svytotal(deff = "replace")`.
#'
#' `survey::svytotal(deff = TRUE)` also multiplies the SRS variance by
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
#' A total's SRS variance is N^2 times the SRS variance of the mean, as in
#' `survey::svytotal()`.
#'
#' @return A `survey_totals` tibble (also inheriting `survey_result`). Columns:
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `[x]` — the level of a categorical `x`, named after the variable
#'     (categorical `x` only).
#'   \item `total` — the weighted sum estimate.
#'   \item Variance columns — only those requested via `variance`.
#'   \item `n` — unweighted count (omitted in no-variable mode). For a
#'     categorical `x`, the count of rows at the level.
#'   \item `n_weighted` — sum of weights (only when requested).
#' }
#' The variable name (or `NULL` for no-variable mode) is in
#' `meta(result)$x`. Use `meta(result)` for additional metadata.
#'
#' On a Taylor or replicate design (including a `survey_nonprob` design with
#' replicate weights), the result also stores the joint covariance matrix of
#' its estimates, covering every pair of rows. Read it with `vcov(result)`; see
#' [vcov.survey_result()].
#'
#' @examples
#' d <- as_survey_replicate(
#'   acs_pums_wy,
#'   weights = pwgtp,
#'   repweights = pwgtp1:pwgtp80,
#'   type = "successive-difference"
#' )
#'
#' # Population size
#' get_totals(d)
#'
#' # Total for a variable
#' get_totals(d, agep)
#'
#' # Grouped
#' get_totals(d, agep, group = sex)
#'
#' # One total per level of a factor
#' acs <- acs_pums_wy
#' acs$sex_f <- factor(acs$sex, levels = 1:2, labels = c("Male", "Female"))
#' d_f <- as_survey_replicate(
#'   acs,
#'   weights = pwgtp,
#'   repweights = pwgtp1:pwgtp80,
#'   type = "successive-difference"
#' )
#' get_totals(d_f, sex_f)
#' @family analysis
#' @export
get_totals <- function(
  design,
  x = NULL,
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
      get_totals,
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
  .check_unsupported_class(design, "get_totals")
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

  no_variable <- rlang::quo_is_null(x_quo)

  if (no_variable) {
    x_name <- NULL
    x_col <- NULL
  } else {
    x_names <- .resolve_tidy_select(x_quo, design@data)

    if (length(x_names) != 1L) {
      cli::cli_abort(
        c(
          "x" = "{.fn get_totals} requires exactly one variable.",
          "i" = "{.arg x} resolved to {length(x_names)} variable{?s}."
        ),
        class = "surveycore_error_wrong_variable_count"
      )
    }

    x_name <- x_names[[1L]]
    x_col <- design@data[[x_name]]

    if (!is.numeric(x_col) && !is.factor(x_col) && !is.character(x_col)) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg x} must be numeric, a factor, or a character vector, ",
            "not {.cls {class(x_col)}}."
          ),
          "i" = "Column {.field {x_name}} cannot be used with {.fn get_totals}."
        ),
        class = "surveycore_error_non_numeric_variable"
      )
    }
  }
  is_categorical <- !no_variable && !is.numeric(x_col)

  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  degf <- Inf # Normal approximation; matches survey::svytotal() default

  # ── Step 3: Single-level warning for group variables ────────────────────────
  if (length(group_vars) > 0L) {
    for (gv in group_vars) {
      gv_vals <- design@data[[gv]][domain_mask]
      uniq_lvls <- unique(gv_vals[!is.na(gv_vals)])
      if (length(uniq_lvls) < 2L) {
        cli::cli_warn(
          c(
            "!" = paste0(
              "Grouping variable {.field {gv}} has only one observed level ",
              if (length(uniq_lvls) == 1L) {
                "({.val {as.character(uniq_lvls[[1L]])}})."
              } else {
                "."
              },
              " Grouped estimates will have a single row."
            )
          ),
          class = "surveycore_warning_single_level"
        )
      }
    }
  }

  # ── Step 4: Build group combinations ────────────────────────────────────────
  if (length(group_vars) > 0L) {
    domain_data <- design@data[domain_mask, group_vars, drop = FALSE]
    group_combos <- .build_group_combos(domain_data, na.rm)
    n_combos <- nrow(group_combos)
  } else {
    group_combos <- data.frame()
    n_combos <- 1L
  }

  # ── Step 5: Collect variable metadata ───────────────────────────────────────
  x_meta <- if (!no_variable) .extract_var_meta(design, x_name) else NULL

  # ── Step 5b: Expand a categorical x into one 0/1 indicator per level ────────
  # A level total is the total of its indicator (matches survey::svytotal()
  # on a factor). The indicators are written to temporary columns so every
  # design class reuses the numeric .total_cell() path unchanged.
  if (is_categorical) {
    x_domain <- x_col[domain_mask]
    if (!na.rm && all(is.na(x_domain))) {
      cli::cli_abort(
        c(
          "x" = "All values of {.field {x_name}} are {.code NA}.",
          "i" = paste0(
            "Cannot compute estimate with {.arg na.rm = FALSE}. ",
            "Set {.arg na.rm = TRUE} to exclude {.code NA} values."
          )
        ),
        class = "surveycore_error_all_na"
      )
    }
    x_levels <- .get_levels(x_domain, na.rm)
    if (length(x_levels) == 0L) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "All values of {.field {x_name}} are {.code NA} with ",
            "{.arg na.rm = TRUE}. Returning 0 rows."
          )
        ),
        class = "surveycore_warning_all_na_totals"
      )
    }
    vl_map <- .value_label_map(x_meta$value_labels, x_col)
    ind_cols <- paste0("..surveycore_level_", seq_along(x_levels), "..")
    ind_data <- design@data
    for (li in seq_along(x_levels)) {
      lvl <- x_levels[[li]]
      ind_data[[ind_cols[[li]]]] <- if (is.na(lvl)) {
        as.numeric(is.na(x_col))
      } else {
        as.numeric(!is.na(x_col) & x_col == lvl)
      }
    }
    design@data <- ind_data
  } else {
    # One pass per group combination, totalling x itself (or the weights)
    x_levels <- list(NULL)
    ind_cols <- list(x_name)
  }

  # ── Step 6: Main accumulation loop ──────────────────────────────────────────
  acc_focal <- character(0)
  acc_total <- numeric(0)
  acc_se <- numeric(0)
  acc_sesrs <- numeric(0)
  acc_n <- integer(0)
  acc_nw <- numeric(0)
  acc_grp_rows <- vector("list", 0L)
  acc_joint <- list()

  small_cell_ns <- integer(0)

  # Work shared by every cell, done once per call: the cluster matrices
  # (Taylor) and the replicate matrix (replicate). Built after step 5b; the
  # indicator columns are not design columns, so both are the same either
  # way.
  ctx <- .cell_context(design)

  for (ci in seq_len(n_combos)) {
    if (length(group_vars) > 0L) {
      combo_row <- group_combos[ci, , drop = FALSE]
      data_cols <- as.list(design@data[group_vars])
      group_match <- .match_group_combo(data_cols, combo_row)
      active_mask <- domain_mask & group_match
    } else {
      active_mask <- domain_mask
    }

    if (no_variable) {
      # Population size: domain includes all in-mask rows (no NA filtering)
      domain <- as.numeric(active_mask)
    } else {
      domain <- .mean_domain_vec(active_mask, x_col, na.rm)
    }

    for (li in seq_along(x_levels)) {
      # Taylor cells skip their own variance call; the SE step below fills
      # their SE.
      cell <- .total_cell(
        design,
        ind_cols[[li]],
        domain,
        mats = ctx$mats,
        compute_se = FALSE,
        rep_mat = ctx$rep_mat
      )

      if (is_categorical) {
        # A level's n and n_weighted count the rows at that level, as in
        # get_freqs(), not the rows of the whole group
        cell$n <- as.integer(sum(domain * design@data[[ind_cols[[li]]]]))
        cell$n_weighted <- if (is.na(cell$total)) 0 else cell$total
        acc_focal <- c(
          acc_focal,
          .level_display(x_levels[[li]], vl_map, label_values)
        )
      }

      if (
        !no_variable && !is.na(cell$n) && cell$n > 0L && cell$n < min_cell_n
      ) {
        small_cell_ns <- c(small_cell_ns, cell$n)
      }

      acc_total <- c(acc_total, cell$total)
      acc_se <- c(acc_se, cell$se)
      acc_sesrs <- c(acc_sesrs, cell$se_srs)
      acc_nw <- c(acc_nw, cell$n_weighted)
      acc_joint <- c(acc_joint, list(cell$joint))

      if (!no_variable) {
        acc_n <- c(acc_n, cell$n)
      }

      if (length(group_vars) > 0L) {
        acc_grp_rows <- c(acc_grp_rows, list(combo_row))
      }
    }
  }

  # ── Taylor SE step ──────────────────────────────────────────────────────────
  # One stacked .svy_recvar() call over every live cell gives the .vcov
  # matrix, and each live cell's SE is read from its diagonal. Runs before
  # any post-loop condition, so a lonely-PSU abort fires here.
  se_step <- .taylor_se_step(design, acc_joint, acc_se, ctx)
  acc_se <- se_step$se
  v_all <- se_step$v

  # ── Step 7: Small-cell warning ──────────────────────────────────────────────
  n_small <- length(small_cell_ns)
  if (n_small > 0L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{n_small} cell{?s} {?has/have} fewer than {min_cell_n} unweighted ",
          "observations. Estimates in these cells may be unreliable for ",
          "public reporting (AAPOR guidance)."
        )
      ),
      class = "surveycore_warning_small_cell"
    )
  }

  # ── Step 8: Build column vectors ────────────────────────────────────────────
  var_cols <- .add_variance_cols(
    se_vec = acc_se,
    estimate_vec = acc_total,
    se_srs_vec = acc_sesrs,
    conf_level = conf_level,
    degf = degf,
    variance = variance
  )

  col_vecs <- list()
  if (is_categorical) {
    col_vecs[[x_name]] <- .focal_level_column(
      acc_focal,
      x_meta$value_labels,
      label_values
    )
  }
  col_vecs$total <- acc_total
  col_vecs <- c(col_vecs, var_cols)

  if (!no_variable) {
    col_vecs$n <- acc_n
  }

  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- acc_nw
  }

  # ── Step 9: Build groups_df ─────────────────────────────────────────────────
  if (length(group_vars) > 0L && length(acc_grp_rows) > 0L) {
    groups_df <- do.call(rbind, acc_grp_rows)
    rownames(groups_df) <- NULL
    groups_df <- .apply_group_labels(
      groups_df,
      group_vars,
      design,
      label_values
    )
  } else {
    groups_df <- data.frame()
  }

  # ── Step 10: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)
  x_list <- if (is.null(x_meta)) {
    NULL
  } else {
    stats::setNames(list(x_meta), x_name)
  }

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = group_meta,
    x = x_list
  )

  # ── Step 11: Assemble result ────────────────────────────────────────────────
  # The .survey_result df is left at its Inf default, the same df the
  # ci_low/ci_high columns use, so confint() returns the same interval.
  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    "survey_totals",
    design,
    meta_args,
    TOTALS_META_KEYS,
    estimate_cols = c("total"),
    statistic = "total"
  )
  # Taylor: attach the matrix of the SE step. Replicate: v_all is NULL, so
  # .svy_rep_vcov() computes it here, as before.
  result <- .attach_joint_vcov(result, design, acc_joint, v = v_all)
  # confint() reads the unrounded estimate and SE by name (#499).
  result <- .store_confint_inputs(result, acc_total, acc_se)

  # ── Step 12: Apply decimals and name style ──────────────────────────────────
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}
