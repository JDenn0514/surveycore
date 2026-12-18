# R/analysis-freqs.R
#
# Weighted frequency tables for categorical survey variables.
# Exported function: get_freqs()
#
# Internal helpers: analysis-freqs-helpers.R

# ── get_freqs() ───────────────────────────────────────────────────────────────

#' Weighted Frequency Tables for Categorical Survey Variables
#'
#' Compute weighted proportions (percentages) for one or more categorical
#' variables in a survey design, with optional grouping, uncertainty
#' quantification, and metadata-driven labelling.
#'
#' @param design A survey design object: `survey_taylor`, `survey_replicate`,
#'   `survey_twophase`, or `survey_nonprob`.
#' @param x <[`tidy-select`][tidyselect::language]> One or more categorical
#'   variables. Bare names or tidy-select helpers (e.g., `c(q1, q2, q3)`).
#'   When two or more variables are selected, multi-variable stacking mode
#'   is activated (see Details).
#' @param ... Additional arguments forwarded to `.dispatch_over_collection()`
#'   when `design` is a [`survey_collection`]. For single-survey inputs these
#'   arguments are ignored.
#' @param group <[`tidy-select`][tidyselect::language]> Optional grouping
#'   variable(s). Combined with any grouping set by `group_by()`. Default
#'   `NULL`.
#' @param names_to Character(1). Column name for the variable identifier in
#'   multi-variable mode. Default `"name"`.
#' @param values_to Character(1). Column name for the response value in
#'   multi-variable mode. Default `"value"`.
#' @param variance `NULL` or a character vector of one or more of `"se"`,
#'   `"ci"`, `"var"`, `"cv"`, `"moe"`, `"deff"`. Controls which uncertainty
#'   columns appear in the output. Default `NULL` (no uncertainty columns).
#' @param conf_level Numeric scalar in (0, 1). Confidence level for intervals.
#'   Default `0.95`.
#' @param n_weighted Logical. If `TRUE`, add an `n_weighted` column with the
#'   sum of weights (estimated population count) per cell. Default `FALSE`.
#' @param decimals Integer or `NULL`. If an integer, rounds all numeric output
#'   columns (e.g., `pct`, `se`, `ci_low`, `ci_high`) to this many decimal
#'   places. Default `NULL` (no rounding).
#' @param min_cell_n Integer. Minimum unweighted cell count before
#'   `surveycore_warning_small_cell` fires. Default `30L` (AAPOR guidance).
#' @param na.rm Logical. If `TRUE` (default), `NA` values are excluded from
#'   analysis: observations where the focal variable is `NA` are dropped from
#'   frequency counts, and observations where any group variable is `NA` are
#'   excluded from the output. If `FALSE`, `NA` values in the focal variable
#'   appear as a dedicated frequency row in the output (not merely counted),
#'   and observations where a group variable is `NA` are collected into their
#'   own group row (appearing after all non-`NA` group rows).
#' @param label_values Logical. If `TRUE` (default), convert raw variable
#'   values to labels using metadata or `haven` attributes. Falls back to
#'   raw values when no labels exist.
#' @param label_vars Logical. If `TRUE` (default), use variable labels from
#'   metadata in the `names_to` column (multi-variable mode only). Falls back
#'   to the raw variable name when no label is set.
#' @param name_style `"surveycore"` (default) or `"broom"`. When `"broom"`,
#'   renames `pct` → `estimate`, `se` → `std.error`, etc.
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
#' @details
#' **Single-variable mode** (when `x` resolves to exactly one variable):
#' The focal variable name becomes the first column. Rows follow the factor
#' level order (if the variable is a factor) or ascending sort order otherwise.
#'
#' **Multi-variable mode** (when `x` resolves to two or more variables):
#' Results are stacked in long format. The `names_to` column contains the
#' variable label (when `label_vars = TRUE`) or the raw variable name as
#' fallback. The `values_to` column contains the response values.
#'
#' **Domain estimation:** Proportions use the ratio linearization approach,
#' equivalent to `survey::svymean()` on a binary indicator within the active
#' domain. The full design structure is used for variance estimation — rows are
#' not physically removed for domain/group subsets.
#'
#' **`na.rm = FALSE`:** `NA` is appended as the last level. All proportions
#' (including non-`NA` levels) have their denominator inflated to include
#' `NA` rows, so the `pct` column sums to 1.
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
#' For a proportion, the variable is the 0/1 indicator of the level within
#' its group, as in `survey::svymean()` on a factor.
#'
#' @return A `survey_freqs` tibble (also inheriting `survey_result`). Columns:
#' \itemize{
#'   \item `[group_cols...]` — group variable columns (when active), first.
#'   \item `[variable_name]` (single) or `[names_to]` + `[values_to]` (multi).
#'   \item `pct` — weighted proportion (0–1).
#'   \item Variance columns (`se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#'     `deff`) — only those requested via `variance`.
#'   \item `n` — unweighted cell count (sample basis of each estimate).
#'   \item `n_weighted` — estimated population count (only when requested).
#' }
#' Use `meta(result)` to access design type, variable labels, value labels,
#' and other metadata.
#'
#' On a Taylor or replicate design (including a `survey_nonprob` design with
#' replicate weights), the result also stores the joint covariance matrix of
#' its estimates, covering every pair of rows. Read it with `vcov(result)`; see
#' [vcov.survey_result()].
#'
#' @examples
#' # NHANES exam weights are 0 for non-examined participants; filter first
#' nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
#' d <- as_survey(
#'   nhanes_sub,
#'   ids = sdmvpsu,
#'   weights = wtmec2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#'
#' # Single variable
#' get_freqs(d, riagendr)
#'
#' # With confidence intervals
#' get_freqs(d, riagendr, variance = "ci")
#'
#' # Grouped
#' get_freqs(d, riagendr, group = sdmvstra)
#'
#' # Multi-variable (stacked)
#' get_freqs(d, c(riagendr, ridreth3), names_to = "item", values_to = "value")
#' @family analysis
#' @export
get_freqs <- function(
  design,
  x,
  ...,
  group = NULL,
  names_to = "name",
  values_to = "value",
  variance = NULL,
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore",
  .id = NULL,
  .if_missing_var = NULL
) {
  if (S7::S7_inherits(design, survey_collection)) {
    return(.dispatch_over_collection(
      get_freqs,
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
  .check_unsupported_class(design, "get_freqs")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )

  # ── Step 2: Resolve variables, groups, domain ───────────────────────────────
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)

  var_names <- .resolve_tidy_select(x_quo, design@data)
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design) # logical, full length
  degf <- Inf # Normal approximation; matches survey::svymean() default

  is_multi <- length(var_names) >= 2L

  # ── Steps 3 to 8: Cells, Taylor SE step, cell warnings ──────────────────────
  # .run_cells() warns on a single-level group (get_freqs() wording), builds
  # the group cells, runs the compute step below, warns on small cells and
  # builds groups_df. The compute step warns on mixed prefaces (two or more
  # variables), then runs .freq_cells().
  x_meta_list <- lapply(var_names, function(vn) .extract_var_meta(design, vn))
  names(x_meta_list) <- var_names
  run <- .run_cells(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n,
    label_values,
    compute = function(cells, call) {
      if (is_multi) {
        .warn_mixed_prefaces(design, var_names)
      }
      .freq_cells(
        cells,
        design,
        var_names,
        x_meta_list,
        na.rm,
        label_vars,
        label_values,
        call = call
      )
    },
    single_level = "freqs"
  )
  acc_focal <- run$focal
  acc_pct <- run$pct
  acc_se <- run$se

  # ── Step 9: Build column vectors ────────────────────────────────────────────
  # Variance columns (only requested types)
  var_cols <- .add_variance_cols(
    se_vec = acc_se,
    estimate_vec = acc_pct,
    se_srs_vec = run$se_srs,
    conf_level = conf_level,
    degf = degf,
    variance = variance
  )

  # Assemble col_vecs in canonical column order
  col_vecs <- list()

  if (is_multi) {
    # names_to column: factor with levels in variable supply order
    # (display string order: label if label_vars=TRUE, else raw name)
    names_to_levels <- vapply(
      var_names,
      function(vn) {
        if (label_vars && !is.null(x_meta_list[[vn]]$variable_label)) {
          x_meta_list[[vn]]$variable_label
        } else {
          vn
        }
      },
      character(1L)
    )
    col_vecs[[names_to]] <- factor(acc_focal, levels = unique(names_to_levels))

    # values_to column: stay as character (mixed variables may have different
    # value label sets; no single factor level set applies across all)
    col_vecs[[values_to]] <- run$value
  } else {
    # Single-var: convert NA display back to NA (not "NA" string)
    focal_out <- acc_focal
    is_na_str <- !is.na(acc_focal) & acc_focal == "NA"
    if (any(is_na_str)) {
      focal_out[is_na_str] <- NA_character_
    }

    # Convert to factor when label_values=TRUE and value labels exist
    col_vecs[[var_names[[1L]]]] <- .focal_level_column(
      focal_out,
      x_meta_list[[var_names[[1L]]]]$value_labels,
      label_values
    )
  }

  col_vecs$pct <- acc_pct
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- run$n

  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- run$n_weighted
  }

  # ── Step 11: Build meta_args ────────────────────────────────────────────────
  group_meta <- .build_group_meta(design, group_vars)
  required_keys <- FREQS_META_KEYS

  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = group_meta,
    x = x_meta_list
  )

  # ── Step 12: Assemble result ────────────────────────────────────────────────
  result <- .make_result_tibble(
    col_vecs,
    run$groups_df,
    "survey_freqs",
    design,
    meta_args,
    required_keys,
    estimate_cols = c("pct"),
    statistic = "freq"
  )
  # Taylor: attach the matrix of the SE step. Replicate: run$v is NULL, so
  # .svy_rep_vcov() computes it here, as before.
  result <- .attach_joint_vcov(result, design, run$joint, v = run$v)
  # confint() reads the unrounded estimate and SE by name (#499).
  result <- .store_confint_inputs(result, acc_pct, acc_se)

  # The .survey_result df is left at its Inf default (from
  # .make_result_tibble()), the same df the ci_low/ci_high columns use, so
  # confint() returns the same interval.

  # ── Step 13: Apply decimals and name style ──────────────────────────────────
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}
