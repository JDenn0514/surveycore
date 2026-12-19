# R/analysis-covariance.R
#
# Design-based finite-population covariance estimation for survey designs.
# Exported function: get_covariance()
#
# Internal helpers: analysis-covariance-helpers.R

# ── get_covariance() ──────────────────────────────────────────────────────────

#' Design-Based Population Covariance for a Survey Design
#'
#' Compute the design-based estimate of the finite-population Pearson
#' covariance for every (unordered, by default) pair of numeric variables
#' selected from `x`, with optional grouping, uncertainty quantification,
#' and metadata-driven labelling. Matches the off-diagonal entries of
#' `survey::svyvar()` (Kish `n/(n-1)` correction) on Taylor, replicate,
#' twophase, and nonprob designs at numerical parity.
#'
#' @details
#' Confidence intervals use the normal-Wald approximation on the SE of the
#' covariance estimate: `ci_low = covariance - z * se`,
#' `ci_high = covariance + z * se`, where `z = qnorm((1 + conf_level) / 2)`.
#' The bounds are **not clamped**. Covariance is unbounded — `ci_low` and
#' `ci_high` may have opposite signs and may cross zero. Users who want
#' clamped intervals can post-process. This behaviour matches
#' `survey::svyvar()`.
#'
#' NA handling is **pairwise-complete per pair**: each ordered pair drops
#' rows where either variable is `NA`. There is no `na_handling` argument;
#' pairwise is the only policy. This matches `survey::svyvar()` off-diagonal
#' pair-at-a-time semantics, **not** `svyvar()`'s default listwise deletion
#' across a multi-variable formula. Numerical parity therefore only holds
#' when oracle calls are made pair-at-a-time
#' (`survey::svyvar(~x + y, design)` per pair).
#'
#' Under `diagonal = TRUE`, the self-pair `(x, x)` returns the design-based
#' Kish-corrected **variance** of `x` on the active domain — not `1` as in
#' `get_corr()`. The covariance matrix diagonal is the variance vector, not
#' the identity. The diagonal-parity gate guarantees that
#' `get_covariance(d, c(x, x), diagonal = TRUE)$covariance` and `$se` equal
#' `get_variance(d, x)$variance` and `$se` numerically (point at `1e-10`,
#' SE at `1e-8`) when the active domains match.
#'
#' Design effect (`deff`) uses the Goodnight / Mood-Graybill SRS reference
#' `SE_SRS(cov) = sqrt((Var(x) * Var(y) + cov^2) / (n - 1))`. When both
#' the design SE and SRS SE are zero (constant-variable pairs), `deff` is
#' set to exactly `0` (0 / 0 guard).
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`. Also accepts a
#'   [`survey_collection`].
#' @param x <[`tidy-select`][tidyselect::language]> Two or more unquoted
#'   variable names. Must resolve to at least two columns. Non-numeric
#'   columns are dropped with a warning; if fewer than 2 numeric variables
#'   remain, an error is raised.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`. Covariances are estimated separately within each group using
#'   that group's own weighted means for centring.
#' @param redundant Logical. If `FALSE` (default), each unordered pair
#'   appears once in supply order (lower-triangle). If `TRUE`, both
#'   `(A, B)` and `(B, A)` are emitted.
#' @param diagonal Logical. If `FALSE` (default), self-pairs `(x, x)` are
#'   excluded. If `TRUE`, one self-pair per variable is emitted with
#'   `covariance = \eqn{\widehat{\mathrm{Var}}(x)}{Var_hat(x)}` (the
#'   design-based variance -- **not** `1`).
#' @param variance `NULL` or a character vector of one or more of `"se"`,
#'   `"ci"`, `"var"`, `"cv"`, `"moe"`, `"deff"`. Default `"ci"`.
#' @param conf_level Numeric scalar in `(0, 1)`. Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, append an `n_weighted` column
#'   with the pair's pairwise-complete sum of weights. Default `FALSE`.
#' @param decimals Integer or `NULL`. If integer, rounds all numeric
#'   output columns to this many places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Minimum pairwise unweighted count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR).
#' @param na.rm Logical. If `TRUE` (default), pairwise-complete deletion
#'   per pair, and rows with `NA` in any group variable are excluded from
#'   the output. If `FALSE`, NAs propagate to produce `NaN` estimates;
#'   NA group values are retained as their own group row.
#' @param label_values Logical. If `TRUE` (default) and the grouping
#'   variable has value labels, the group column is converted to a
#'   labelled factor.
#' @param label_vars Logical. If `TRUE` (default) and variable labels are
#'   set in metadata, `var1` and `var2` show labels instead of raw names.
#' @param name_style `"surveycore"` (default) or `"broom"`. Under
#'   `"broom"`, renames `covariance` -> `estimate`, `se` -> `std.error`,
#'   `ci_low` -> `conf.low`, `ci_high` -> `conf.high`.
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
#' @return A `survey_covariance` tibble (also inheriting `survey_result`).
#'   Columns, in order:
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `var1`, `var2` — factor columns identifying the pair (levels in
#'     `x`-supply order).
#'   \item `covariance` — design-based Pearson covariance estimate
#'     (Kish-corrected). `NaN` for degenerate cells; `0` for pairs where
#'     at least one variable is constant on the active domain.
#'   \item Uncertainty columns (`se`, `var`, `cv`, `ci_low`, `ci_high`,
#'     `moe`, `deff`) — only those requested via `variance`.
#'   \item `n` — pairwise unweighted count.
#'   \item `n_weighted` — pair's sum of weights (only when requested).
#' }
#'
#' @references
#'   Mood, A. M., Graybill, F. A., & Boes, D. C. (1974).
#'     *Introduction to the Theory of Statistics* (3rd ed.). McGraw-Hill.
#'
#'   Lumley, T. (2010). *Complex Surveys: A Guide to Analysis Using R*.
#'     Wiley.
#'
#'   Cochran, W. G. (1977). *Sampling Techniques* (3rd ed.). Wiley.
#'
#'   Demnati, A., & Rao, J. N. K. (2004). Linearization variance
#'     estimators for survey data. *Survey Methodology*, 30, 17--26.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' get_covariance(d, x = c(ridageyr, bpxsy1))
#'
#' # Include the diagonal (self-pairs return Var(x), not 1)
#' get_covariance(d, x = c(ridageyr, bpxsy1), diagonal = TRUE)
#'
#' # With grouping
#' get_covariance(d, x = c(ridageyr, bpxsy1), group = riagendr)
#' @family analysis
#' @export
get_covariance <- function(
  design,
  x,
  group = NULL,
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
  ...,
  .id = NULL,
  .if_missing_var = NULL
) {
  if (S7::S7_inherits(design, survey_collection)) {
    return(.dispatch_over_collection(
      get_covariance,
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
  .check_unsupported_class(design, "get_covariance")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )

  # ── Step 2: Resolve variables ───────────────────────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  x_names_all <- .resolve_tidy_select(x_quo, design@data)

  # Empty-selection guard runs *before* numeric drop pass (matches get_corr).
  if (length(x_names_all) < 2L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn get_covariance} requires at least 2 variables, but ",
          "{.arg x} resolved to {length(x_names_all)} variable{?s}."
        )
      ),
      class = "surveycore_error_insufficient_variables"
    )
  }

  # Drop non-numeric variables with one CV-3 warning listing all dropped cols.
  x_names <- .drop_non_numeric(
    x_names_all,
    design@data,
    c(
      "!" = paste0(
        "Dropped non-numeric variable{?s} from {.arg x}: ",
        "{.field {dropped}}."
      ),
      "i" = "{.fn get_covariance} requires numeric variables."
    ),
    "surveycore_warning_covariance_non_numeric"
  )

  if (length(x_names) < 2L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn get_covariance} requires at least 2 numeric variables, ",
          "but only {length(x_names)} numeric variable{?s} remain after ",
          "dropping non-numeric columns."
        )
      ),
      class = "surveycore_error_insufficient_variables"
    )
  }

  # ── Step 3: Domain mask ─────────────────────────────────────────────────────
  domain_mask <- .apply_domain(design)
  degf <- Inf # Normal approximation; matches get_variance() / svyvar()

  # ── Step 4: Variable metadata and display names ─────────────────────────────
  x_meta_list <- lapply(x_names, function(nm) .extract_var_meta(design, nm))
  names(x_meta_list) <- x_names
  display_names <- .var_display_names(x_names, x_meta_list, label_vars)

  # ── Step 5: Resolve groups ──────────────────────────────────────────────────
  group_vars <- .resolve_groups(design, group_quo)

  # ── Step 6: Pair plan ───────────────────────────────────────────────────────
  # The needed pairs are the lower-triangle pairs (i < j), plus the
  # self-pairs (i = i) when diagonal = TRUE. A redundant row (j, i) reads the
  # (i, j) pair.
  p <- length(x_names)
  plan <- .pair_plan(p, redundant, diagonal)
  pair_a <- plan$pairs_i
  pair_b <- plan$pairs_j
  if (isTRUE(diagonal)) {
    pair_a <- c(pair_a, seq_len(p))
    pair_b <- c(pair_b, seq_len(p))
  }
  pair_of <- matrix(NA_integer_, p, p)
  pair_of[cbind(pair_a, pair_b)] <- seq_along(pair_a)
  pair_of[cbind(pair_b, pair_a)] <- seq_along(pair_a)
  row_pair <- pair_of[cbind(plan$row_i, plan$row_j)]

  # ── Steps 7-15: Cells, pairs, warnings, groups_df ───────────────────────────
  # .run_cells() (R/analysis-helpers.R) warns on a single-level group, builds
  # the cells, runs .covariance_cells() and warns on small cells.
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    function(cells, call) {
      .covariance_cells(
        cells,
        design,
        x_names,
        pair_a,
        pair_b,
        row_pair,
        na.rm,
        call = call
      )
    }
  )
  n_cells <- length(run$cell) %/% length(row_pair)
  # With groups but no cell left, the group columns have always been NULL
  # here, which leaves the .survey_result group_cols NULL; keep that.
  groups_df <- if (length(group_vars) > 0L && length(run$cell) == 0L) {
    NULL
  } else {
    run$groups_df
  }

  # ── Step 16: Build variance columns ─────────────────────────────────────────
  var_cols <- .add_variance_cols(
    se_vec = run$se,
    estimate_vec = run$covariance,
    se_srs_vec = run$se_srs,
    conf_level = conf_level,
    degf = degf,
    variance = variance
  )

  # 0 / 0 deff guard: per-row override. Where both se and se_srs are exactly
  # 0 (constant-variable pairs), report deff = 0 (not NA).
  if (!is.null(variance) && "deff" %in% variance) {
    is_zero_zero <- !is.na(run$se) &
      !is.na(run$se_srs) &
      run$se == 0 &
      run$se_srs == 0
    if (any(is_zero_zero)) {
      var_cols$deff[is_zero_zero] <- 0
    }
  }

  # ── Step 17: Assemble col_vecs ──────────────────────────────────────────────
  col_vecs <- list(
    var1 = rep(unname(display_names[plan$row_i]), times = n_cells),
    var2 = rep(unname(display_names[plan$row_j]), times = n_cells),
    covariance = run$covariance
  )
  col_vecs <- c(col_vecs, var_cols)
  col_vecs <- .add_count_cols(col_vecs, run$n, run$n_weighted, n_weighted)

  # ── Step 18: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)

  design_class <- class(design)[[1L]]

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    method = "covariance",
    group = group_meta,
    x = x_meta_list,
    design_class = design_class,
    name_style = name_style,
    min_cell_n = min_cell_n,
    redundant = redundant,
    diagonal = diagonal,
    na_rm = isTRUE(na.rm)
  )

  # ── Step 19: Assemble result tibble ─────────────────────────────────────────
  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    "survey_covariance",
    design,
    meta_args,
    COVARIANCE_META_KEYS,
    estimate_cols = c("covariance"),
    statistic = "covariance"
  )

  # The .survey_result df is left at its Inf default (from
  # .make_result_tibble()), the same df the ci_low/ci_high columns use, so
  # confint() returns the same interval.

  # ── Step 20: Convert var1/var2 to factors (supply order) ────────────────────
  uniq_display <- unique(display_names)
  result$var1 <- factor(result$var1, levels = uniq_display)
  result$var2 <- factor(result$var2, levels = uniq_display)
  # confint() reads the unrounded estimate and SE by name (#499).
  result <- .store_confint_inputs(result, run$covariance, run$se)

  # ── Step 21: Apply decimals and name style ──────────────────────────────────
  result <- .apply_display(result, decimals, name_style)

  # ── Step 22: Attach column-level label attributes ───────────────────────────
  result <- .attach_covariance_labels(
    result,
    conf_level,
    name_style,
    group_vars,
    design
  )

  result
}
