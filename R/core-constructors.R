# R/core-constructors.R
#
# Constructor functions for survey design objects.
#
# Functions defined here (Phase 0, steps 5–7 + Phase 2.5 skeleton):
#   as_survey()           — survey_taylor object (Taylor series linearization)
#   as_survey_replicate() — survey_replicate object (replicate weights)
#   as_survey_twophase()  — survey_twophase object (two-phase sampling)
#   as_survey_nonprob()   — creates a survey_nonprob object (Phase 2.5 skeleton)
#
# This file implements Layer 3 of the 3-layer validator architecture:
#   Layer 1 — S7 class validators      (R/core-classes.R)
#   Layer 2 — reusable validator helpers (R/core-validators.R)
#   Layer 3 — constructor input parsing  (R/core-constructors.R)  <-- this file
#
# Error classes match plans/error-messages.md exactly.
# All cli_abort()/cli_warn() calls include a class= argument.
#
# The internal helpers below each hold one step of one constructor. Every
# helper that raises an error takes `call = rlang::caller_env()`, so the
# error still names the exported constructor. Warnings carry no call.

# ── as_survey() helpers ───────────────────────────────────────────────────────

# Warning 7: no weights or probs, so every weight is 1 (the SRS fallback).
# The text says "within clusters" when the design has ids.
#
# @param has_ids Logical(1). TRUE when the design has ids.
# @return invisible(NULL), after the warning.
# @noRd
.warn_srs_no_weights <- function(has_ids) {
  if (has_ids) {
    cli::cli_warn(
      c(
        "!" = "No weights provided.",
        "i" = paste0(
          "Treating as equal-probability sampling within clusters ",
          "(unknown population size)."
        ),
        "i" = paste0(
          "Population totals will equal sample totals, not ",
          "estimated population totals."
        )
      ),
      class = "surveycore_warning_srs_no_weights"
    )
  } else {
    cli::cli_warn(
      c(
        "!" = "No weights or population size provided.",
        "i" = paste0(
          "Treating as equal-probability SRS with unknown ",
          "population size."
        ),
        "i" = paste0(
          "Population totals will equal sample totals, not ",
          "estimated population totals."
        )
      ),
      class = "surveycore_warning_srs_no_weights"
    )
  }
  invisible(NULL)
}

# One primary sampling unit (issue #517). survey::svydesign() refuses a first
# stage with one distinct cluster unless nest = TRUE and strata are given:
# then the clusters are counted within each stratum. The same rule here.
#
# @param ids_vars   Character vector of ids columns, or NULL.
# @param strata_var Character(1) strata column, or NULL.
# @param nest       The `nest` argument.
# @param data       The data frame.
# @param call       The call the error names.
# @return invisible(TRUE) when the design has two or more PSUs.
# @noRd
.validate_single_psu <- function(
  ids_vars,
  strata_var,
  nest,
  data,
  call = rlang::caller_env()
) {
  if (
    !is.null(ids_vars) &&
      length(unique(data[[ids_vars[[1L]]]])) == 1L &&
      !(isTRUE(nest) && !is.null(strata_var))
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg ids} column {.field {ids_vars[[1L]]}} holds one value on ",
          "every row, so the design has one primary sampling unit."
        ),
        "i" = "A variance estimate needs at least two primary sampling units.",
        "v" = paste0(
          "Supply the column that names each row's cluster, or set ",
          "{.code ids = NULL} when each row is its own unit."
        )
      ),
      class = "surveycore_error_single_psu",
      call = call
    )
  }
  invisible(TRUE)
}

# Multi-stage FPC validation: errors 88 and 90, warning 89, and the
# per-column checks of rows 57 and 58. The stages are checked in order, and
# each stage runs its checks in the order .validate_fpc_stage() lists.
#
# @param data       The data frame.
# @param fpc_vars   Character vector of fpc columns, one per stage.
# @param ids_vars   Character vector of ids columns, or NULL.
# @param strata_var Character(1) strata column, or NULL.
# @param nest       The `nest` argument.
# @param call       The call the errors name.
# @return invisible(TRUE) when every check passes.
# @noRd
.validate_multistage_fpc <- function(
  data,
  fpc_vars,
  ids_vars,
  strata_var,
  nest,
  call = rlang::caller_env()
) {
  n_fpc <- length(fpc_vars)
  n_ids <- if (is.null(ids_vars)) 1L else length(ids_vars)

  # Error 88: fpc has more columns than ID stages
  if (n_fpc > n_ids) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} selected {n_fpc} column(s) but ",
          "{.arg ids} has only {n_ids} stage(s)."
        ),
        "i" = paste0(
          "FPC columns must correspond 1-to-1 with ID stages. ",
          "Supply at most {n_ids} FPC column(s)."
        )
      ),
      class = "surveycore_error_fpc_too_many_stages",
      call = call
    )
  }

  # Warning 89: fpc has fewer columns than ID stages
  if (n_fpc < n_ids) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg fpc} has {n_fpc} column(s) but ",
          "{.arg ids} has {n_ids} stage(s)."
        ),
        "i" = paste0(
          "Later stages assume sampling from an infinite ",
          "population (no FPC)."
        )
      ),
      class = "surveycore_warning_fpc_partial_stages"
    )
  }

  # The parent of each stage: the stratum at stage 1, and the stage j - 1
  # cluster at stage j, nested in the stratum when nest = TRUE. These are
  # the groups the variance and the fpc-derived weights read.
  fpc_parents <- .build_cluster_matrices(
    data,
    list(ids = ids_vars, strata = strata_var, fpc = NULL, nest = isTRUE(nest))
  )$strata_mat

  for (j in seq_along(fpc_vars)) {
    .validate_fpc_stage(j, fpc_vars[[j]], fpc_parents, ids_vars, data, call)
  }
  invisible(TRUE)
}

# The checks on the stage-j fpc column, in this order: NA values
# (.validate_fpc()), non-positive values (row 57), a mix of population sizes
# and fractions (row 58), then the parent-cluster check. A population size
# must be at least the cluster count in each parent (error 90); a fraction
# must be constant within each parent.
#
# @param j           Integer(1), the stage.
# @param fpc_var_j   Character(1), the stage-j fpc column.
# @param fpc_parents The parent matrix, one column per stage.
# @param ids_vars    Character vector of ids columns, or NULL.
# @param data        The data frame.
# @param call        The call the errors name.
# @return invisible(TRUE) when every check passes.
# @noRd
.validate_fpc_stage <- function(
  j,
  fpc_var_j,
  fpc_parents,
  ids_vars,
  data,
  call
) {
  fpc_col_j <- data[[fpc_var_j]]

  # FPC check: NA values (reuse Layer 2 helper for each column)
  .validate_fpc(fpc_var_j, data, call = call)

  # FPC check: non-positive values (row 57)
  n_bad <- sum(fpc_col_j <= 0, na.rm = TRUE)
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} column {.field {fpc_var_j}} has {n_bad} ",
          "non-positive value(s). FPC values must be > 0."
        ),
        "i" = paste0(
          "FPC must be either population sizes (> 1) or ",
          "sampling fractions (0 < f \u2264 1)."
        )
      ),
      class = "surveycore_error_fpc_nonpositive",
      call = call
    )
  }

  # Determine if this column is population size or fraction
  has_above_one <- any(fpc_col_j > 1, na.rm = TRUE)
  has_le_one <- any(fpc_col_j <= 1, na.rm = TRUE)

  # FPC check: ambiguous (mixes > 1 and <= 1) — row 58
  if (has_above_one && has_le_one) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} column {.field {fpc_var_j}} mixes ",
          "values > 1 (population sizes) and values ",
          "\u2264 1 (sampling fractions). All FPC values ",
          "must be consistently one type."
        ),
        "i" = paste0(
          "Use all values > 1 for population sizes, or ",
          "all values in (0, 1] for sampling fractions."
        )
      ),
      class = "surveycore_error_fpc_ambiguous",
      call = call
    )
  }

  # Stage-j-aware checks: parent cluster grouping
  parent_groups <- split(seq_len(nrow(data)), fpc_parents[, j])

  if (has_above_one) {
    # Population size type. Error 90: FPC pop size < cluster count within
    # parent.
    n_bad_parents <- 0L
    for (grp_rows in parent_groups) {
      fpc_val <- fpc_col_j[grp_rows[[1L]]]
      # Count clusters at this stage within this parent
      if (j <= length(ids_vars)) {
        n_clusters <- length(unique(data[[ids_vars[[j]]]][grp_rows]))
      } else {
        n_clusters <- length(grp_rows)
      }
      if (fpc_val < n_clusters) {
        n_bad_parents <- n_bad_parents + 1L
      }
    }

    if (n_bad_parents > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "Stage-{j} FPC column {.field {fpc_var_j}} has ",
            "population sizes smaller than the observed ",
            "cluster count in {n_bad_parents} parent ",
            "group(s)."
          ),
          "i" = paste0(
            "Population size must be >= the number of ",
            "sampled units within each parent cluster."
          )
        ),
        class = "surveycore_error_fpc_smaller_than_n",
        call = call
      )
    }
  } else {
    # Fraction type: check constancy within parent clusters
    any_not_constant <- FALSE
    for (grp_rows in parent_groups) {
      if (length(unique(fpc_col_j[grp_rows])) > 1L) {
        any_not_constant <- TRUE
        break
      }
    }

    if (any_not_constant) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "Stage-{j} FPC column {.field {fpc_var_j}} is ",
            "not constant within parent clusters."
          ),
          "i" = paste0(
            "FPC fractions must be the same for all units ",
            "within each parent cluster."
          )
        ),
        class = "surveycore_error_fpc_not_constant",
        call = call
      )
    }
  }
  invisible(TRUE)
}

# Warning 12: strata has only one unique value.
#
# @param strata_var Character(1) strata column, or NULL.
# @param data       The data frame.
# @return invisible(NULL).
# @noRd
.warn_single_stratum <- function(strata_var, data) {
  if (!is.null(strata_var) && length(unique(data[[strata_var]])) == 1L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg strata} ({.field {strata_var}}) has only 1 unique ",
          "value \u2014 stratification has no effect"
        )
      ),
      class = "surveycore_warning_single_stratum"
    )
  }
  invisible(NULL)
}

# ── as_survey ─────────────────────────────────────────────────────────────────

#' Create a Taylor Series Linearization Survey Design
#'
#' Creates a survey design object using Taylor series (linearization) for
#' variance estimation. Supports simple random samples, stratified designs,
#' single- and multi-stage cluster designs, and designs with finite population
#' correction. Uses a tidy-select interface for all design variable arguments.
#'
#' @param data A `data.frame` containing the survey responses. Must have at
#'   least one row and unique column names.
#' @param ids <[`tidy-select`][tidyselect::language]> Cluster (PSU) ID
#'   column(s).
#'   For single-stage: `ids = psu`. For multi-stage: `ids = c(psu, ssu)`.
#'   Omit entirely for simple random sampling.
#' @param probs <[`tidy-select`][tidyselect::language]> Sampling probability
#'   column (a single column, values in (0, 1]). Converted to weights
#'   `= 1/probs` and stored internally. Cannot be used together with
#'   `weights`, whatever the values, as in [survey::svydesign()].
#' @param weights <[`tidy-select`][tidyselect::language]> Sampling weight
#'   column (a single column, values strictly > 0).
#' @param strata <[`tidy-select`][tidyselect::language]> Stratification
#'   variable column (a single column).
#' @param fpc <[`tidy-select`][tidyselect::language]> Finite population
#'   correction column(s). For single-stage designs, supply one column.
#'   For multi-stage designs, supply one column per stage:
#'   `fpc = c(fpc_stage1, fpc_stage2)`. Each column accepts either total
#'   population size (integer, all > 1) or sampling fraction (numeric,
#'   all in (0, 1]). Cannot contain `NA`. Cannot have more columns than
#'   `ids` stages; fewer is allowed (later stages assume infinite population).
#'
#'   With no `weights` and no `probs`, and an `fpc` column for every `ids`
#'   stage, the weights come from `fpc`: the product over stages of
#'   population size / sample size, where the sample size is the number of
#'   units sampled at that stage within the stratum or parent cluster. A
#'   fraction `f` gives a stage weight of `1 / f`. This is the weight
#'   [survey::svydesign()] derives, and the constructor warns with class
#'   `surveycore_warning_weights_from_fpc`. With `fpc` on fewer stages than
#'   `ids`, every weight is 1.
#' @param nest Logical. If `TRUE`, PSU IDs are treated as nested within
#'   strata — i.e., the same ID value in two different strata refers to two
#'   distinct PSUs. Set `nest = TRUE` when PSU IDs are not globally unique
#'   (e.g., NHANES, where PSU IDs restart from 1 in each stratum). Requires
#'   `strata` to be specified. Default `FALSE`.
#' @param calibration A list of calibration data elements, each produced by
#'   [as_caldata()], or `NULL` (default) for no calibration adjustment. When
#'   non-`NULL`, variance estimation applies a Deville-Sarndal GREG projection
#'   that reduces standard errors proportional to the correlation between the
#'   auxiliary variables and the outcome. Equivalent to assigning
#'   `design@calibration <- list(cd)` after construction.
#'
#'   **Known limitations** (not validated at construction time):
#'   - *Weight consistency*: surveycore cannot verify that `cd$w` encodes the
#'     same base weights as the design weight column. Mismatched base weights
#'     produce incorrect variance estimates.
#'   - *Stale calibration after `update_design()`*: changing the weight column
#'     on a calibrated design with [update_design()] makes `@calibration`
#'     stale. Clear `@calibration` manually after any weight column change.
#' @param na_weights What to do with rows whose weight is missing (`NA` or
#'   `NaN`). One of:
#'   - `"fail"` (default): stop with an error of class
#'     `surveycore_error_na_weights`.
#'   - `"warn"`: drop those rows from the design, with a warning of class
#'     `surveycore_warning_na_weights_dropped`.
#'   - `"allow"`: drop those rows from the design, with no warning.
#'
#'   The dropped rows are not stored, so every estimate uses only the rows
#'   that have a weight. This is the `na_weights` argument of
#'   [survey::svydesign()], with the same three values. When the weights come
#'   from `probs`, a missing value in `probs` is a missing weight. A weight
#'   column with no non-missing value is always an error. Rows are dropped
#'   before every other check, so a `calibration` list passed to
#'   [as_survey()] must match the rows that remain.
#'
#' @return A `survey_taylor` object. Columns imported with `haven`-style value
#'   labels are stored as their underlying type: the `label` and `labels`
#'   attributes are kept, and the value labels are also recorded in the
#'   metadata system, but the `haven_labelled` class is not stored. Use
#'   `survey_data(x, haven_class = TRUE)` to read the data back with that class
#'   rebuilt.
#'   A column's `surveytidy_recode` attribute is copied into the metadata's
#'   transformation records and removed from the column. See the
#'   `transformations` argument of [survey_metadata()] for the format.
#'   A column's `higher_is`, `reverse_coded` and `sata` attributes, which
#'   [set_higher_is()], [set_reverse_coded()] and [set_sata()] write on a data
#'   frame, are copied into the metadata and removed from the column. An
#'   invalid value is not copied, and the constructor warns.
#'
#' @section Tidy-select:
#' All design variable arguments (`ids`, `probs`, `weights`, `strata`,
#' `fpc`) support tidy-select syntax: bare column names, `c()` to combine
#' multiple columns (multi-stage `ids = c(psu, ssu)`, multi-stage `fpc`),
#' and tidyselect helpers like `starts_with()`. See the Examples section
#' below for runnable demonstrations.
#'
#' @section Simple random sample:
#' When no `ids` or `strata` are specified, the result is a `survey_taylor`
#' object with `NULL` ids and strata — i.e., a simple random sample (SRS).
#' The Taylor variance machinery produces the same estimates as the classical
#' SRS formula `(1 - f) * s^2 / n`. If `weights` and `probs` are both
#' omitted, the weights come from `fpc` (`N / n`, or `1 / f` for a fraction)
#' when it is given, and are uniform otherwise. Either way the constructor
#' warns.
#'
#' @section Known limitations:
#' `as_survey()` does not support probability-proportional-to-size (PPS)
#' variance estimation. Taylor series linearization treats all designs as
#' with-replacement, which overestimates (is conservative for) variance in
#' PPS-without-replacement designs. The Yates-Grundy and Brewer/Overton
#' estimators available in [survey::svydesign()] via its `pps` and `variance`
#' arguments are not supported.
#'
#' If your design requires PPS-specific variance estimation, create the design
#' with [survey::svydesign()] and convert it with [from_svydesign()]:
#' ```r
#' d_survey <- survey::svydesign(
#'   ids = ~psu, weights = ~wt, strata = ~stratum,
#'   pps = "brewer", data = mydata
#' )
#' d <- from_svydesign(d_survey)
#' ```
#'
#' @examples
#' # Full NHANES design: stratified cluster with PSU IDs nested within strata
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#'
#' # Stratified design without PSU cluster IDs
#' d_strat <- as_survey(nhanes_2017, weights = wtint2yr, strata = sdmvstra)
#'
#' # Blood pressure analysis: filter to exam participants, use MEC weight
#' exam <- nhanes_2017[nhanes_2017$ridstatr == 2, ]
#' d_bp <- as_survey(
#'   exam,
#'   ids = sdmvpsu,
#'   weights = wtmec2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#'
#' # c() to combine multiple columns — sketched on a synthetic two-stage frame
#' df <- data.frame(
#'   psu = rep(1:5, each = 4),
#'   ssu = 1:20,
#'   wt = runif(20, 0.5, 2)
#' )
#' d_ms <- as_survey(df, ids = c(psu, ssu), weights = wt)
#'
#' # Tidy-select helpers like starts_with() also work
#' d_h <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   strata = vstrat,
#'   weights = starts_with("wtssn"),
#'   nest = TRUE
#' )
#' @references
#' Deville, J.-C. and Sarndal, C.-E. (1992) Calibration estimators in survey
#' sampling. \emph{Journal of the American Statistical Association}
#' \bold{87}(418), 376--382.
#'
#' Deville, J.-C., Sarndal, C.-E. and Sautory, O. (1993) Generalized raking
#' procedures in survey sampling. \emph{Journal of the American Statistical
#' Association} \bold{88}(423), 1013--1020.
#'
#' Lumley, T. (2004) Analysis of complex survey samples.
#' \emph{Journal of Statistical Software} \bold{9}(1), 1--19.
#'
#' Lumley, T. (2010) \emph{Complex Surveys: A Guide to Analysis Using R}.
#' John Wiley and Sons.
#'
#' Rao, J.N.K., Yung, W. and Hidiroglou, M.A. (2002) Estimating equations for
#' the analysis of survey data using poststratification information.
#' \emph{Sankhya} \bold{64-A}, 22--36.
#'
#' Sarndal, C-E., Swensson, B. and Wretman, J. (1992)
#' \emph{Model Assisted Survey Sampling}. Springer.
#'
#' @seealso
#'   [as_survey_replicate()] for replicate-weight designs,
#'   [as_survey_twophase()] for two-phase designs,
#'   [set_var_label()] to add variable labels
#'
#' @family constructors
#' @export
as_survey <- function(
  data,
  ids = NULL,
  probs = NULL,
  weights = NULL,
  strata = NULL,
  fpc = NULL,
  nest = FALSE,
  calibration = NULL,
  na_weights = c("fail", "warn", "allow")
) {
  call <- match.call()
  na_weights <- .match_arg_typed(
    na_weights,
    eval(formals(as_survey)$na_weights),
    "na_weights",
    "surveycore_error_na_weights_invalid"
  )

  # ── Layer 3: data-level validation ─────────────────────────────────────────
  .validate_data_frame(data)

  # Drops the haven labelled class from every column, keeping every other
  # attribute. This runs before any validation because the weight and fpc
  # checks below read this frame, not @data, so the `data` property setter has
  # not fired when they run. See R/utils.R for the helper.
  data <- .strip_labelled_columns(data)

  # ── Capture all quosures at top (before any resolution) ────────────────────
  ids_quo <- rlang::enquo(ids)
  probs_quo <- rlang::enquo(probs)
  weights_quo <- rlang::enquo(weights)
  strata_quo <- rlang::enquo(strata)
  fpc_quo <- rlang::enquo(fpc)

  # ── weights and probs together (issue #519) ─────────────────────────────────
  # survey::svydesign() refuses both, whatever their values: "Can't specify
  # both sampling weights and probabilities". The same rule here, before any
  # column is read.

  if (!rlang::quo_is_null(probs_quo) && !rlang::quo_is_null(weights_quo)) {
    cli::cli_abort(
      c(
        "x" = "Supply {.arg weights} or {.arg probs}, not both.",
        "i" = "A weight is 1 / the sampling probability; one sets the other.",
        "v" = "Drop {.arg probs}, or drop {.arg weights}."
      ),
      class = "surveycore_error_weights_probs_both"
    )
  }

  # ── Resolve tidy-select expressions ─────────────────────────────────────────

  ids_is_null <- rlang::quo_is_null(ids_quo)
  strata_is_null <- rlang::quo_is_null(strata_quo)

  # ids (may select multiple columns for multi-stage designs)
  if (ids_is_null) {
    ids_vars <- NULL
  } else {
    ids_cols <- .eval_select_typed(ids_quo, data, "ids")
    ids_vars <- names(ids_cols)
  }

  probs_var <- .resolve_single_col(
    probs_quo,
    data,
    "probs",
    class_none = "surveycore_error_weights_not_found",
    class_multi = "surveycore_error_weights_multiple"
  )
  weights_var <- .resolve_single_col(
    weights_quo,
    data,
    "weights",
    class_none = "surveycore_error_weights_not_found",
    class_multi = "surveycore_error_weights_multiple"
  )
  strata_var <- .resolve_single_col(
    strata_quo,
    data,
    "strata",
    class_none = "surveycore_error_strata_not_found",
    class_multi = "surveycore_error_strata_multiple"
  )
  # fpc (may select multiple columns for multi-stage designs)
  if (rlang::quo_is_null(fpc_quo)) {
    fpc_vars <- NULL
  } else {
    fpc_cols <- .eval_select_typed(fpc_quo, data, "fpc")
    if (length(fpc_cols) == 0L) {
      cli::cli_abort(
        c("x" = "{.arg fpc} matched no columns in {.arg data}"),
        class = "surveycore_error_fpc_not_found"
      )
    }
    fpc_vars <- names(fpc_cols)
  }

  # ── Numeric probs and fpc (issue #522) ─────────────────────────────────────
  # Before the reconciliation below, which divides by probs and derives
  # weights from fpc.

  .validate_design_col_numeric(
    probs_var,
    "probs",
    "surveycore_error_probs_not_numeric",
    data
  )
  .validate_design_col_numeric(
    fpc_vars,
    "fpc",
    "surveycore_error_fpc_not_numeric",
    data
  )

  # ── Probs / weights reconciliation ─────────────────────────────────────────

  probs_provided <- FALSE
  # TRUE when the weights come from fpc (issue #447). They are written after
  # the fpc checks below, because the derivation reads the checked columns.
  weights_from_fpc <- is.null(probs_var) &&
    is.null(weights_var) &&
    .fpc_gives_weights(data, ids_vars, fpc_vars)

  if (weights_from_fpc) {
    weights_var <- .SURVEYCORE_WT_COL
    data[[weights_var]] <- rep(1, nrow(data))
  } else if (!is.null(probs_var) && is.null(weights_var)) {
    # Only probs provided — convert to weights
    weights_var <- .SURVEYCORE_WT_COL
    data[[weights_var]] <- 1 / data[[probs_var]]
    probs_provided <- TRUE
  } else if (is.null(probs_var) && is.null(weights_var)) {
    # Neither probs nor weights — SRS fallback
    # Warning 7: no weights or probs (SRS fallback); text varies by ids presence
    weights_var <- .SURVEYCORE_WT_COL
    data[[weights_var]] <- rep(1L, nrow(data))
    probs_provided <- FALSE
    .warn_srs_no_weights(has_ids = !is.null(ids_vars))
  }

  # ── Missing weights (issue #413) ────────────────────────────────────────────
  # Runs before every check that reads rows, so a dropped row reaches none of
  # them. A weight derived from probs is missing where probs is, and the
  # message then names the probs column.

  derived_from_probs <- identical(weights_var, .SURVEYCORE_WT_COL) &&
    !is.null(probs_var)
  data <- .apply_na_weights(
    data,
    weights_var,
    na_weights,
    col_label = if (derived_from_probs) probs_var else weights_var
  )

  # ── Business-rule validations ───────────────────────────────────────────────

  # Error 15: nest = TRUE requires strata
  if (isTRUE(nest) && is.null(strata_var)) {
    cli::cli_abort(
      c("x" = "{.arg nest = TRUE} requires {.arg strata} to be specified"),
      class = "surveycore_error_nest_without_strata"
    )
  }

  # Validate weights column (all zero / non-positive check via Layer 2)
  .validate_weights(weights_var, data)

  # Validate design variable columns exist and are atomic
  .validate_design_vars(c(ids_vars, strata_var), data)

  # NA in ids or strata (issues #514, #516). The survey_taylor validator runs
  # the same check. It runs here too, so the error names as_survey().
  .validate_ids_strata_not_na(ids_vars, strata_var, data)

  # ── One primary sampling unit (issue #517) ──────────────────────────────────
  .validate_single_psu(ids_vars, strata_var, nest, data)

  # PSUs not nested in strata with nest = FALSE (issue #518), after the
  # one-PSU check, as in survey::svydesign(). The survey_taylor validator
  # runs the same check. It runs here too, so the error names as_survey().
  .validate_psu_strata(ids_vars, strata_var, nest, data)

  # ── Multi-stage FPC validation ──────────────────────────────────────────────

  if (!is.null(fpc_vars)) {
    .validate_multistage_fpc(data, fpc_vars, ids_vars, strata_var, nest)
  }

  # ── Weights from fpc (issue #447) ───────────────────────────────────────────
  # With fpc on every stage and no weights or probs, the design is a
  # without-replacement sample at each stage. The weight is the product over
  # stages of population size / sample size, as survey::svydesign() derives
  # it. A design with fpc on fewer stages, or an infinite fpc, keeps the SRS
  # fallback above.

  if (weights_from_fpc) {
    data[[weights_var]] <- .weights_from_fpc(
      data,
      list(
        ids = ids_vars,
        strata = strata_var,
        fpc = fpc_vars,
        nest = isTRUE(nest)
      )
    )
    .warn_weights_from_fpc()
  }

  # Warning 12: strata has only one unique value
  .warn_single_stratum(strata_var, data)

  # ── Build @variables list ───────────────────────────────────────────────────

  variables <- list(
    ids = ids_vars,
    weights = weights_var,
    strata = strata_var,
    fpc = fpc_vars,
    nest = isTRUE(nest),
    probs_provided = probs_provided,
    visible_vars = NULL
  )

  # ── Read column and data frame metadata ─────────────────────────────────────

  metadata <- .metadata_from_data(data)
  data <- .remove_promoted_attrs(data)

  # ── Validate calibration argument ──────────────────────────────────────────

  .validate_calibration_arg(calibration, nrow(data))

  # ── Construct and return survey_taylor object ───────────────────────────────

  # `call` is set after construction: S7 1.0.0 drops it when passed to the
  # constructor (RConsortium/S7#798). See .set_call() in R/utils.R.
  design <- survey_taylor(
    data = data,
    metadata = metadata,
    variables = variables,
    calibration = calibration
  )
  .set_call(design, call)
}


# ── as_survey_replicate() FPC helpers (issue #320) ────────────────────────────

# The column a replicate `fpc` names, or NULL. A bare symbol or a single
# string equal to a column name of `data` is a column, whatever the calling
# environment holds. Anything else is a value, evaluated by
# .resolve_replicate_fpc(). Returns NULL when `data` is not a data frame, so
# .validate_data_frame() reports that first.
.replicate_fpc_column <- function(fpc_quo, data) {
  if (!is.data.frame(data)) {
    return(NULL)
  }
  expr <- rlang::quo_get_expr(fpc_quo)
  name <- if (rlang::is_symbol(expr)) {
    rlang::as_string(expr)
  } else if (rlang::is_string(expr)) {
    expr
  } else {
    return(NULL)
  }
  if (name %in% names(data)) name else NULL
}

#' Evaluate and check a numeric replicate FPC
#'
#' Applies the rules of `survey:::svrepdesign.default` lines 132-147, with two
#' differences: `fpctype` must match exactly, and a scalar recycles to `R`.
#' Raises `surveycore_error_replicate_fpc_invalid` (register rows RF-3a to
#' RF-3g), in that order.
#'
#' @param fpc_quo The `fpc` quosure. Evaluated with an empty data mask, so
#'   the `.env` pronoun works and no column of `data` is visible.
#' @param fpctype The `fpctype` argument as supplied.
#' @param n_rep The number of replicate columns.
#' @param call The environment the error is reported from.
#' @return A list of two unnamed double vectors of length `n_rep`:
#'   `fraction` (`f`) and `correction` (`1 - f`), each exactly as the caller
#'   gave its own form.
#' @keywords internal
#' @noRd
.resolve_replicate_fpc <- function(
  fpc_quo,
  fpctype,
  n_rep,
  call = rlang::caller_env()
) {
  type_fix <- paste0(
    "Pass {.code fpctype = \"fraction\"} or ",
    "{.code fpctype = \"correction\"}."
  )
  if (is.null(fpctype)) {
    cli::cli_abort(
      c(
        "x" = "{.arg fpc} needs {.arg fpctype}.",
        "i" = paste0(
          "The same value reads as the sampling fraction {.code f} or as ",
          "the correction {.code 1 - f}, and the two give different ",
          "standard errors."
        ),
        "v" = type_fix
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }
  if (!rlang::is_string(fpctype, c("fraction", "correction"))) {
    fpctype_txt <- if (is.character(fpctype) && length(fpctype) > 0L) {
      paste0('"', utils::head(fpctype, 5L), '"', collapse = ", ")
    } else {
      paste0("an object of class <", class(fpctype)[[1L]], ">")
    }
    cli::cli_abort(
      c(
        "x" = "{.arg fpctype} must be {.val fraction} or {.val correction}.",
        "i" = "Got {fpctype_txt}.",
        "v" = type_fix
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }

  value_fix <- "Pass a number or one value per replicate column."
  fpc <- rlang::try_fetch(
    rlang::eval_tidy(fpc_quo, data = list()),
    error = function(cnd) {
      cli::cli_abort(
        c(
          "x" = "{.arg fpc} could not be evaluated.",
          "i" = paste0(
            "Only a bare column name is read as a column. Any other ",
            "{.arg fpc} is evaluated in the calling environment."
          ),
          "v" = value_fix
        ),
        class = "surveycore_error_replicate_fpc_invalid",
        parent = cnd,
        call = call
      )
    }
  )
  if (!is.numeric(fpc) || !is.null(dim(fpc))) {
    fpc_cls <- class(fpc)[[1L]]
    cli::cli_abort(
      c(
        "x" = "{.arg fpc} must be a numeric vector.",
        "i" = "Got {.cls {fpc_cls}}.",
        "v" = value_fix
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }
  n_fpc <- length(fpc)
  if (!n_fpc %in% c(1L, n_rep)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} must have length 1 or {n_rep}, one value per ",
          "replicate column."
        ),
        "i" = "Got length {n_fpc}."
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }
  n_bad <- sum(!is.finite(fpc))
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = "{.arg fpc} contains {n_bad} missing or non-finite value{?s}.",
        "i" = "Every replicate needs a finite correction."
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }
  is_fraction <- identical(fpctype, "fraction")
  in_range <- if (is_fraction) fpc >= 0 & fpc < 1 else fpc > 0 & fpc <= 1
  n_bad <- sum(!in_range)
  if (n_bad > 0L) {
    bounds <- if (is_fraction) "[0, 1)" else "(0, 1]"
    cli::cli_abort(
      c(
        "x" = "{.arg fpc} has {n_bad} value{?s} outside {.code {bounds}}.",
        "i" = paste0(
          "With {.code fpctype = \"fraction\"} each value is a sampling ",
          "fraction {.code f} in {.code [0, 1)}; with ",
          "{.code fpctype = \"correction\"} it is {.code 1 - f}, in ",
          "{.code (0, 1]}."
        ),
        "v" = "Check {.arg fpctype}, or pass {.code n / N} for each replicate."
      ),
      class = "surveycore_error_replicate_fpc_invalid",
      call = call
    )
  }

  fpc <- rep_len(as.double(unname(fpc)), n_rep)
  if (is_fraction) {
    list(fraction = fpc, correction = 1 - fpc)
  } else {
    list(fraction = 1 - fpc, correction = fpc)
  }
}

# ── .resolve_fay_rho() (issue #243) ───────────────────────────────────────────

# The Fay step of as_survey_replicate(). For type "Fay", `rho` is required
# and must pass .is_valid_rho(); the scale is then 1 / (R * (1 - rho)^2),
# whatever `scale` held, as survey::svrepdesign() does. For any other type a
# supplied `rho` is discarded with a warning, and its value is not checked
# (decision P2).
#
# @param type  Character(1), the matched replicate type.
# @param rho   The `rho` argument.
# @param scale The `scale` argument.
# @param n_rep Integer(1), the number of replicate columns.
# @param call  The call the errors name.
# @return A list with `rho` (a double, or NULL) and `scale` (unchanged
#   unless type is "Fay").
# @noRd
.resolve_fay_rho <- function(
  type,
  rho,
  scale,
  n_rep,
  call = rlang::caller_env()
) {
  if (identical(type, "Fay")) {
    if (is.null(rho)) {
      cli::cli_abort(
        c(
          "x" = "{.code type = \"Fay\"} requires {.arg rho}.",
          "i" = paste0(
            "{.arg rho} is the Fay shrinkage factor the replicate weights ",
            "were built with, and the Fay scale {.code 1 / (R * (1 - rho)^2)} ",
            "needs it."
          ),
          "v" = paste0(
            "Pass the value the survey's technical documentation gives, for ",
            "example {.code rho = 0.5}."
          )
        ),
        class = "surveycore_error_fay_rho_missing",
        call = call
      )
    }
    if (!.is_valid_rho(rho)) {
      rho_cls <- class(rho)[[1L]]
      rho_txt <- if (length(rho) == 0L) {
        "a value of length 0"
      } else {
        paste(format(utils::head(rho, 5L)), collapse = ", ")
      }
      cli::cli_abort(
        c(
          "x" = "{.arg rho} must be a single finite number in {.code [0, 1)}.",
          "i" = "Got {.cls {rho_cls}}: {rho_txt}.",
          "v" = paste0(
            "Pass the Fay shrinkage factor as one number, for example ",
            "{.code rho = 0.5}."
          )
        ),
        class = "surveycore_error_fay_rho_invalid",
        call = call
      )
    }
    rho <- as.double(unname(rho))
    scale <- 1 / (n_rep * (1 - rho)^2)
  } else if (!is.null(rho)) {
    # The value of rho is not checked for the other types (decision P2).
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg rho} applies only to {.code type = \"Fay\"} and was ",
          "ignored."
        ),
        "i" = "The design has type {.val {type}} and stores no {.arg rho}.",
        "v" = paste0(
          "Remove {.arg rho}, or use {.code type = \"Fay\"} if the replicate ",
          "weights are Fay weights."
        )
      ),
      class = c(
        "surveycore_warning_rho_ignored",
        "surveycore_warning_replicate_arg_ignored"
      )
    )
    rho <- NULL
  }
  list(rho = rho, scale = scale)
}


# ── as_survey_replicate ───────────────────────────────────────────────────────

#' Create a Replicate Weights Survey Design
#'
#' Creates a survey design object using replicate weights for variance
#' estimation. Supports all common replicate methods: jackknife (JK1, JK2,
#' JKn), balanced repeated replication (BRR, Fay), bootstrap, ACS,
#' successive-difference, and user-defined types. Uses a tidy-select
#' interface for weight and replicate-weight columns.
#'
#' @param data A `data.frame` containing the survey responses. Must have at
#'   least one row and unique column names.
#' @param weights <[`tidy-select`][tidyselect::language]> Sampling weight
#'   column (a single column, values strictly > 0). Required.
#' @param repweights <[`tidy-select`][tidyselect::language]> Replicate weight
#'   columns. Must select at least one column. Supports tidy-select helpers
#'   (e.g., `starts_with("repwt")`). Required.
#' @param type Character. Replicate weight method. One of `"JK1"` (delete-1
#'   jackknife), `"JK2"` (paired jackknife, two PSUs per stratum), `"JKn"`
#'   (delete-1 jackknife with varying replication counts), `"BRR"` (balanced
#'   repeated replication), `"Fay"` (Fay's method, a modified BRR; needs
#'   `rho`), `"bootstrap"`, `"ACS"` (used in American Community Survey),
#'   `"successive-difference"`, or `"other"` (user-specified scale).
#'   Case-sensitive.
#' @param rho Numeric scalar or `NULL` (default). The Fay shrinkage factor:
#'   the factor the replicate weights were built with. Each Fay replicate
#'   multiplies the weights of one half sample by `2 - rho` and the weights
#'   of the other half sample by `rho`. Required when `type = "Fay"`. The
#'   valid range is `[0, 1)`, and `rho = 0` gives BRR. An integer is
#'   accepted and stored as a double; a value with a `dim` attribute is
#'   refused. Find the value in the survey's technical documentation, where
#'   it is often called the Fay coefficient or epsilon. surveycore cannot
#'   check that the value matches the replicate columns.
#'
#'   The Fay scale `1 / (R * (1 - rho)^2)` assumes a two-PSU-per-stratum
#'   layout with Hadamard-balanced half samples, which surveycore does not
#'   check; the scale is exact for totals and first-order for means and
#'   ratios. `type` stays `"Fay"` at `rho = 0`, unlike
#'   `survey::as.svrepdesign()`, which relabels it `"BRR"`.
#'
#'   For every other `type`, a supplied `rho` is ignored with a warning and
#'   the design stores no `rho`. The warning has the class
#'   `surveycore_warning_rho_ignored` and also the class
#'   `surveycore_warning_replicate_arg_ignored`. For `"JKn"` with no
#'   `rscales`, the refusal fires and no `rho` warning is raised, where
#'   `survey::svrepdesign()` raises both.
#' @param scale Numeric. Scaling factor applied to the replicate variance
#'   formula. If `NULL` (default), computed automatically from `type` and
#'   the number of replicates `R`: `(R-1)/R` for `"JK1"`; `1/R` for
#'   `"BRR"`; `1 / (R * (1 - rho)^2)` for `"Fay"`; `1/(R-1)` for
#'   `"bootstrap"`; `4/R` for `"ACS"` and `"successive-difference"` (per
#'   Ash 2014 / Fay & Train 1995); `1` for `"JKn"`, `"JK2"` and `"other"`.
#'
#'   For `"JK1"`, `"JKn"`, `"bootstrap"` and `"other"`, a supplied `scale`
#'   is stored as given.
#'
#'   For `"BRR"`, `"JK2"`, `"ACS"` and `"successive-difference"`, a supplied
#'   `scale` is ignored with a warning of class
#'   `surveycore_warning_replicate_arg_ignored`, and the design stores the
#'   type's own value from the list above. `survey::svrepdesign()` also
#'   ignores a supplied `scale` for these four types. Any value other than
#'   `NULL` counts as supplied, even one equal to the type's own value, and
#'   surveycore does not check it.
#'
#'   surveycore warns only when the caller supplies `scale` or `rscales`.
#'   `survey::svrepdesign()` warns on every `"JK2"` call, even when the
#'   caller supplies neither. surveycore does not copy that warning: a
#'   warning that fires when the caller passed nothing tells the caller
#'   nothing, and warnings that no one asserts hide new ones.
#'
#'   For `"Fay"`, a supplied `scale` is discarded with no warning, as
#'   `survey::svrepdesign()` does, and the Fay scale always comes from
#'   `rho`.
#'
#'   `"JK2"` is the paired jackknife. Each replicate is a half sample, so
#'   the per-stratum factor is already inside the replicate weights:
#'   `rscales` stays at `rep(1, R)` and the overall scale stays at `1`.
#'   `survey::svrepdesign()` forces both. [as_survey_nonprob()] uses the
#'   same scale of `1` but requires `rscales` for `"JK2"`.
#'
#'   `"JKn"` is the stratified delete-one jackknife. Its per-stratum factor
#'   belongs in `rscales` and not in the overall scale. The factor is
#'   `(n_h - 1) / n_h` when PSUs are selected with replacement, or when the
#'   sampling fraction is negligible. `"JKn"` requires `rscales`, and
#'   `rscales = NULL` is refused, as `survey::svrepdesign()` refuses it for
#'   combined weights.
#'
#'   A caller who samples PSUs without replacement at a sampling fraction
#'   that is not negligible folds the correction into each `rscales` entry
#'   by hand, which makes the entry `(n_h - 1) * (1 - n_h / N_h) / n_h`.
#'   Here `n_h` is the number of sample PSUs in stratum `h`, and `N_h` is
#'   the number of population PSUs in stratum `h`. The caller supplies
#'   `N_h` from their own sampling frame. The `fpc` argument applies the
#'   same correction: `fpc = n_h / N_h` per replicate, with
#'   `fpctype = "fraction"`.
#'
#'   `"bootstrap"` divides by `R - 1`, which is the value
#'   `survey::svrepdesign()` computes at `bootstrap.average = 1`.
#'   surveycore has no `bootstrap.average` argument, so a caller cannot
#'   build a design with one and this default is always `1/(R-1)`; a design
#'   imported from `survey` keeps its effective scale exactly, in both
#'   directions. A bootstrap design of one replicate column gives
#'   `scale = Inf`, and `survey::svrepdesign()` stores `Inf` for the same
#'   input.
#'
#'   [as_survey_nonprob()] keeps `1/R` for `"bootstrap"`, so the same
#'   `type` string means a different divisor in the two constructors. The
#'   difference is a decision and not a defect; see [as_survey_nonprob()]
#'   for the reason and the size of the gap.
#'
#'   Pass `scale` explicitly to reproduce numbers published before these
#'   two defaults moved: `scale = (R - 1) / R` for `"JKn"` and
#'   `scale = 1 / R` for `"bootstrap"`. An old `"JKn"` call that passed no
#'   `rscales` also needs `rscales = rep(1, R)`, because `"JKn"` refuses
#'   `rscales = NULL`.
#' @param rscales Numeric vector of replicate-specific scaling factors, or
#'   `NULL`. If provided, must have the same length as the number of
#'   replicate weight columns selected by `repweights`, with no `NA` and no
#'   negative value. These length and value checks run on a supplied
#'   `rscales` for every `type`, including the three that ignore it.
#'
#'   Required for `"JKn"`: `rscales = NULL` is refused with
#'   `surveycore_error_stratified_jk_rscales_unset`.
#'
#'   For `"JK2"`, `"ACS"` and `"successive-difference"`, a supplied
#'   `rscales` is ignored with the same warning as a supplied `scale`,
#'   `surveycore_warning_replicate_arg_ignored`. The design stores `NULL`,
#'   which the variance treats as `rep(1, R)`. `survey::svrepdesign()`
#'   forces `rep(1, R)` for these three types.
#'
#'   For `"JKn"` and the other five types, `"JK1"`, `"BRR"`, `"Fay"`,
#'   `"bootstrap"` and `"other"`, a supplied `rscales` is stored as given.
#'
#'   For a stratified jackknife whose PSUs are selected without replacement
#'   at a sampling fraction that is not negligible, the `scale` argument
#'   gives the entry to build here.
#' @param fpc A finite population correction, as a number or as one value per
#'   replicate column, or `NULL` (default, no correction). A number is
#'   recycled to every replicate. Accepted for `"JK1"`, `"JKn"` and
#'   `"other"` only, as in `survey::svrepdesign()`; every other type raises
#'   an error of class `surveycore_error_replicate_fpc_type_unsupported`.
#'   For `"bootstrap"` the correction belongs in the replicate weights
#'   themselves.
#'
#'   The correction is applied the way `survey::svrepdesign()` applies its
#'   own `fpc`: each `rscales` entry is multiplied by `1 - f`, where `f` is
#'   the sampling fraction for that replicate. A `NULL` `rscales` starts from
#'   `rep(1, R)`. For `"JKn"`, `f` is the sampling fraction of the stratum
#'   the replicate drops a PSU from, and `rscales` is still required. The
#'   design stores the corrected `rscales` and records the fraction, so
#'   `print()` shows it.
#'
#'   A column is not accepted. A bare name, or a single string, that names a
#'   column of `data` raises an error of class
#'   `surveycore_error_replicate_fpc_unsupported`, even when a variable of
#'   the same name exists in the calling environment. No replicate variance
#'   formula reads a per-row FPC column. To use such a variable, write
#'   `.env$name`. Any other expression is evaluated in the calling
#'   environment. A value that is not numeric, has the wrong length, holds
#'   `NA` or lies out of range raises an error of class
#'   `surveycore_error_replicate_fpc_invalid`.
#' @param fpctype How to read `fpc`: `"fraction"` (the sampling fraction
#'   `f`, with `0 <= f < 1`) or `"correction"` (`1 - f`, used as given,
#'   with `0 < 1 - f <= 1`). Required whenever `fpc` is supplied, as in
#'   `survey::svrepdesign()`, because the same number reads either way and
#'   the two give different standard errors. Must match exactly. Supplying
#'   `fpctype` without `fpc` raises an error of class
#'   `surveycore_error_replicate_fpc_unsupported`.
#' @param mse Logical. If `TRUE` (default), use mean-squared-error estimates
#'   (subtract the full-sample estimate rather than the mean replicate estimate
#'   when computing variance). Recommended for most designs.
#' @param calibration A list of calibration data elements, each produced by
#'   [as_caldata()], or `NULL` (default). Stored at `@calibration` for
#'   provenance and reproducibility. **Not used in variance estimation**: the
#'   replicate variance estimator ignores `@calibration` entirely — calibration
#'   is already encoded in the replicate weights.
#'
#'   **Known limitations** (not validated at construction time):
#'   - *Weight consistency*: surveycore cannot verify that `cd$w` encodes the
#'     same base weights as the design weight column.
#'   - *Stale calibration after `update_design()`*: changing the weight column
#'     makes `@calibration` stale; clear it manually.
#' @inheritParams as_survey
#'
#' @return A `survey_replicate` object. Columns imported with `haven`-style
#'   value labels are stored as their underlying type: the `label` and `labels`
#'   attributes are kept, and the value labels are also recorded in the
#'   metadata system, but the `haven_labelled` class is not stored. Use
#'   `survey_data(x, haven_class = TRUE)` to read the data back with that class
#'   rebuilt.
#'   A column's `surveytidy_recode` attribute is copied into the metadata's
#'   transformation records and removed from the column. See the
#'   `transformations` argument of [survey_metadata()] for the format.
#'   A column's `higher_is`, `reverse_coded` and `sata` attributes, which
#'   [set_higher_is()], [set_reverse_coded()] and [set_sata()] write on a data
#'   frame, are copied into the metadata and removed from the column. An
#'   invalid value is not copied, and the constructor warns.
#'
#' @section Tidy-select:
#' Both `weights` and `repweights` support tidy-select syntax:
#' ```r
#' # Bare name for weights
#' as_survey_replicate(
#'   df, weights = wt, repweights = starts_with("repwt"), type = "BRR"
#' )
#' # c() for explicit replicate columns
#' as_survey_replicate(
#'   df, weights = wt, repweights = c(rep1, rep2, rep3), type = "JK1"
#' )
#' ```
#'
#' @section Replicate weight matrix:
#' The replicate weight matrix is **not stored** in the object. Only the
#' column names are stored in `@variables$repweights`. Variance estimation
#' computes the matrix on demand:
#' `as.matrix(design@data[, design@variables$repweights])`.
#'
#' @section Memory usage:
#' Each call to an estimation function (e.g., [get_means()], [get_totals()])
#' materialises the full replicate weight matrix from the data frame. For large
#' designs (e.g., ACS PUMS with 500k+ rows × 80 replicates), this is roughly
#' `nrow * n_replicates * 8` bytes per call (~363 MB for ACS Wyoming × 80).
#' If you are estimating many variables, this is repeated for each call.
#' This behaviour matches the `survey` package reference implementation.
#'
#' @examples
#' # ACS PUMS Wyoming: 80 successive-difference replicate weights
#' d_acs <- as_survey_replicate(
#'   acs_pums_wy,
#'   weights = pwgtp,
#'   repweights = pwgtp1:pwgtp80,
#'   type = "successive-difference"
#' )
#'
#' # Explicit replicate columns using c()
#' d_sub <- as_survey_replicate(
#'   acs_pums_wy,
#'   weights = pwgtp,
#'   repweights = c(pwgtp1, pwgtp2, pwgtp3, pwgtp4),
#'   type = "JK1"
#' )
#'
#' # A finite population correction: a 5% sampling fraction, folded into
#' # the replicate scales
#' d_fpc <- as_survey_replicate(
#'   acs_pums_wy,
#'   weights = pwgtp,
#'   repweights = c(pwgtp1, pwgtp2, pwgtp3, pwgtp4),
#'   type = "JK1",
#'   fpc = 0.05,
#'   fpctype = "fraction"
#' )
#'
#' # Fay's method: 4 replicate columns built with rho = 0.5
#' set.seed(1)
#' df_fay <- data.frame(
#'   y = rnorm(20),
#'   wt = runif(20, 1, 3)
#' )
#' for (r in 1:4) {
#'   factor_r <- sample(c(0.5, 1.5), 20, replace = TRUE)
#'   df_fay[[paste0("rep", r)]] <- df_fay$wt * factor_r
#' }
#' d_fay <- as_survey_replicate(
#'   df_fay,
#'   weights = wt,
#'   repweights = starts_with("rep"),
#'   type = "Fay",
#'   rho = 0.5
#' )
#' d_fay
#' @references
#' Canty, A.J. and Davison, A.C. (1999) Resampling-based variance estimation
#' for labour force surveys. \emph{The Statistician} \bold{48}(3), 379--391.
#'
#' Deville, J.-C. and Sarndal, C.-E. (1992) Calibration estimators in survey
#' sampling. \emph{Journal of the American Statistical Association}
#' \bold{87}(418), 376--382.
#'
#' Deville, J.-C., Sarndal, C.-E. and Sautory, O. (1993) Generalized raking
#' procedures in survey sampling. \emph{Journal of the American Statistical
#' Association} \bold{88}(423), 1013--1020.
#'
#' Judkins, D.R. (1990) Fay's method for variance estimation.
#' \emph{Journal of Official Statistics} \bold{6}(3), 223--239.
#'
#' Rao, J.N.K., Wu, C.F.J. and Yue, K. (1992) Some recent work on resampling
#' methods for complex surveys. \emph{Survey Methodology} \bold{18}(2),
#' 209--217.
#'
#' Shao, J. and Tu, D. (1995) \emph{The Jackknife and Bootstrap}. Springer.
#'
#' @seealso
#'   [as_survey()] for Taylor series designs,
#'   [as_survey_twophase()] for two-phase designs,
#'   [set_var_label()] to add variable labels
#'
#' @family constructors
#' @export
as_survey_replicate <- function(
  data,
  weights,
  repweights,
  type = c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "Fay",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  ),
  rho = NULL,
  scale = NULL,
  rscales = NULL,
  fpc = NULL,
  fpctype = NULL,
  mse = TRUE,
  calibration = NULL,
  na_weights = c("fail", "warn", "allow")
) {
  call <- match.call()
  type <- .match_arg_typed(
    type,
    eval(formals(as_survey_replicate)$type),
    "type",
    "surveycore_error_type_invalid"
  )
  na_weights <- .match_arg_typed(
    na_weights,
    eval(formals(as_survey_replicate)$na_weights),
    "na_weights",
    "surveycore_error_na_weights_invalid"
  )

  # ── Refuse the column form of a finite population correction ──────────────
  # Issues #251 and #320. A replicate FPC is one value per replicate, which
  # the FPC step below folds into rscales, as survey::svrepdesign() does. A
  # per-row column cannot be applied, so a bare name or a single string that
  # names a column of `data` is refused, even when a variable of that name
  # exists in the calling environment: the column wins, as in data masking,
  # and `.env$f` reaches the variable. fpctype without fpc is refused too.
  # Both run before every other check, as the #251 refusal did.

  fpc_quo <- rlang::enquo(fpc)
  fpc_supplied <- !rlang::quo_is_null(fpc_quo)
  if (!fpc_supplied && !is.null(fpctype)) {
    cli::cli_abort(
      c(
        "x" = "{.arg fpctype} was supplied without {.arg fpc}.",
        "i" = paste0(
          "{.arg fpctype} says how to read {.arg fpc}: {.val fraction} for ",
          "the sampling fraction {.code f}, {.val correction} for ",
          "{.code 1 - f}."
        ),
        "v" = "Remove {.arg fpctype}, or pass {.arg fpc} with it."
      ),
      class = "surveycore_error_replicate_fpc_unsupported"
    )
  }
  fpc_col <- .replicate_fpc_column(fpc_quo, data)
  if (!is.null(fpc_col)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} names the column {.field {fpc_col}}, and ",
          "{.fn as_survey_replicate} does not accept an FPC column."
        ),
        "i" = paste0(
          "No replicate variance formula reads a finite population ",
          "correction column, so a column {.arg fpc} never changed a ",
          "standard error."
        ),
        "i" = paste0(
          "A replicate FPC is one value per replicate: ",
          "{.fn survey::svrepdesign} multiplies {.arg rscales} by ",
          "{.code 1 - f}, where {.code f} is the sampling fraction."
        ),
        "i" = "For a Taylor series design with an FPC, use {.fn as_survey}.",
        "v" = paste0(
          "Pass a number or one value per replicate column, for example ",
          "{.code fpc = 0.05}, or write {.code .env${fpc_col}} to use a ",
          "variable of that name from the calling environment."
        )
      ),
      class = "surveycore_error_replicate_fpc_unsupported"
    )
  }

  # ── Layer 3: data-level validation ─────────────────────────────────────────
  .validate_data_frame(data)

  # Same strip as as_survey(), for the same reason: .validate_weights() below
  # reads this frame, not @data. See R/utils.R for the helper.
  data <- .strip_labelled_columns(data)

  # ── Resolve tidy-select expressions ────────────────────────────────────────

  # weights (must select exactly one column; R function signature already
  # requires it — no default, so missing arg is caught by R before we run)
  weights_var <- .resolve_single_col(
    rlang::enquo(weights),
    data,
    "weights",
    class_none = "surveycore_error_weights_not_found",
    class_multi = "surveycore_error_weights_multiple"
  )

  # repweights (must select at least one column)
  repweights_quo <- rlang::enquo(repweights)
  repweights_cols <- .eval_select_typed(repweights_quo, data, "repweights")
  if (length(repweights_cols) == 0L) {
    cli::cli_abort(
      c("x" = "{.arg repweights} must select at least one column"),
      class = "surveycore_error_repweights_empty"
    )
  }
  repweights_vars <- names(repweights_cols)
  n_rep <- length(repweights_vars)

  # ── Missing weights (issue #413) ────────────────────────────────────────────
  # Same rule as as_survey(). A dropped row takes its replicate weights with
  # it, so .validate_repweights() below sees only the rows that remain.

  data <- .apply_na_weights(data, weights_var, na_weights)

  # ── Business-rule validations ───────────────────────────────────────────────

  # Validate weights column (all zero / non-positive check via Layer 2)
  .validate_weights(weights_var, data)

  # Validate repweights columns are numeric (Layer 2)
  .validate_repweights(repweights_vars, data)

  # Error 17: rscales length must match number of replicates (Layer 2)
  .validate_rscales(rscales, n_rep)

  # ── JKn requires rscales (issue #255) ───────────────────────────────────────
  # JKn replicate weights are combined weights, so the stratum factor
  # (n_h - 1) / n_h reaches the variance only through rscales. This check
  # runs before the rho step, so a JKn call that also passes rho raises this
  # error and no rho warning.

  if (identical(type, "JKn") && is.null(rscales)) {
    cli::cli_abort(
      c(
        "x" = "{.code type = \"JKn\"} requires {.arg rscales}.",
        "i" = paste0(
          "JKn replicate weights are combined weights, so the stratum factor ",
          "{.code (n_h - 1) / n_h} reaches the variance only through ",
          "{.arg rscales}. {.fn survey::svrepdesign} refuses the same input."
        ),
        "v" = paste0(
          "Pass {.arg rscales} with one entry per replicate column: ",
          "{.code (n_h - 1) / n_h}, where {.code n_h} is the number of PSUs ",
          "in the stratum the replicate drops a PSU from."
        )
      ),
      class = "surveycore_error_stratified_jk_rscales_unset"
    )
  }

  # ── Fay shrinkage factor (issue #243) ───────────────────────────────────────
  # These rules run after every existing check, so an empty frame or a bad
  # rscales length raises its own error first. For Fay the scale always
  # comes from rho: a supplied `scale` is discarded with no condition, as
  # survey::svrepdesign() does.

  fay <- .resolve_fay_rho(type, rho, scale, n_rep)
  rho <- fay$rho
  scale <- fay$scale

  # ── Numeric finite population correction (issue #320) ─────────────────────
  # survey::svrepdesign() applies a replicate FPC by multiplying rscales by
  # 1 - f (svrepdesign.default lines 132-147), for JK1, JKn and "other" only.
  # This step copies that rule. It runs after the rscales checks above, so
  # .validate_rscales() sees the caller's rscales and JKn without rscales
  # still raises its own error. A NULL rscales starts from rep(1, R), as
  # survey's does. The record keys say where the correction went.

  fpc_applied <- NULL
  fpc_fraction <- NULL
  if (fpc_supplied) {
    if (!type %in% c("JK1", "JKn", "other")) {
      type_bullet <- if (identical(type, "bootstrap")) {
        paste0(
          "A bootstrap FPC belongs in the replicate weights, built in when ",
          "the weights are drawn. {.fn survey::svrepdesign} also refuses a ",
          "separate one."
        )
      } else {
        paste0(
          "The design has type {.val {type}}, and ",
          "{.fn survey::svrepdesign} refuses {.arg fpc} for it too."
        )
      }
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg fpc} applies to {.code type = \"JK1\"}, {.code \"JKn\"} ",
            "and {.code \"other\"} only."
          ),
          "i" = type_bullet,
          "v" = "Remove {.arg fpc}."
        ),
        class = "surveycore_error_replicate_fpc_type_unsupported"
      )
    }
    fpc_vals <- .resolve_replicate_fpc(fpc_quo, fpctype, n_rep)
    rscales <- (if (is.null(rscales)) rep(1, n_rep) else rscales) *
      fpc_vals$correction
    fpc_applied <- "rscales"
    fpc_fraction <- fpc_vals$fraction
  }

  # ── Discard arguments survey::svrepdesign() ignores (issue #255) ────────────
  # A supplied scale for BRR, JK2, ACS or successive-difference is discarded,
  # and the switch below stores the type's own value. The value is not
  # checked: any non-NULL scale counts as supplied. Fay is in the predicate's
  # set but is excluded here, because the Fay step above has already set
  # scale from rho and discards a supplied scale silently. A supplied rscales
  # for JK2, ACS or successive-difference is discarded too, and the design
  # stores NULL. .validate_rscales() has already checked it above. One
  # warning names every discarded argument, "scale" before "rscales".

  ignored <- character(0)
  if (
    .replicate_ignores_scale(type) &&
      !identical(type, "Fay") &&
      !is.null(scale)
  ) {
    ignored <- c(ignored, "scale")
  }
  if (.replicate_ignores_rscales(type) && !is.null(rscales)) {
    ignored <- c(ignored, "rscales")
  }
  if (length(ignored) > 0L) {
    n_ignored <- length(ignored)
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg {ignored}} {?has/have} no effect for this replicate type ",
          "and {?was/were} ignored."
        ),
        "i" = paste0(
          "For type {.val {type}}, the design stores the type's own ",
          "{cli::qty(n_ignored)}value{?s}, as {.fn survey::svrepdesign} does."
        ),
        "v" = "Remove {.arg {ignored}} from the call."
      ),
      class = "surveycore_warning_replicate_arg_ignored"
    )
    if ("scale" %in% ignored) {
      scale <- NULL
    }
    if ("rscales" %in% ignored) {
      rscales <- NULL
    }
  }

  # ── Compute default scale based on type and n_rep ───────────────────────────
  # No Fay entry: the Fay scale is set above from rho, whatever `scale` held.

  if (is.null(scale)) {
    scale <- switch(
      type,
      JK1 = (n_rep - 1L) / n_rep,
      # JK2 is the paired jackknife: each replicate is a half sample, so the
      # per-stratum factor is already inside the replicate weights. It is not
      # in `rscales` and not in the overall scale. The (R-1)/R delete-one
      # jackknife factor does not apply.
      # survey::svrepdesign() fixes scale = 1 for JK2, and
      # as_survey_nonprob() already agrees with it (issue #242).
      JK2 = 1,
      # JKn is the stratified delete-one jackknife. Its per-stratum factor
      # belongs in `rscales`, not in the overall scale. (R-1)/R is the
      # factor of the unstratified jackknife and names "JK1" only.
      # survey::svrepdesign() fixes scale = 1 for JKn; @param scale carries
      # the formula and its with-replacement condition (issue #253).
      JKn = 1,
      # BRR variance formula: (1/R) * sum((theta_r - theta)^2). The survey
      # package hardcodes this same formula internally (scale= is ignored for
      # BRR). Oracle test in test-variance-replicate.R verifies agreement.
      BRR = 1 / n_rep,
      # survey::svrepdesign() computes bootstrap.average / (R - 1).
      # surveycore has no bootstrap.average argument, so this line is
      # always 1 / (R - 1). as_survey_nonprob() keeps 1 / R by decision
      # D1; @param scale carries the rest (issue #253).
      bootstrap = 1 / (n_rep - 1L),
      ACS = 4 / n_rep,
      `successive-difference` = 4 / n_rep,
      other = 1
    )
  }

  # ── Build @variables list ───────────────────────────────────────────────────

  variables <- list(
    weights = weights_var,
    repweights = repweights_vars,
    type = type,
    scale = scale,
    rscales = rscales,
    # No column is ever named: a numeric fpc is recorded in the two keys
    # below. from_svydesign() stores the same two values.
    fpc = NULL,
    fpctype = "fraction",
    fpc_applied = fpc_applied,
    fpc_fraction = fpc_fraction,
    mse = isTRUE(mse),
    rho = rho,
    visible_vars = NULL
  )

  # ── Read column and data frame metadata ─────────────────────────────────────

  metadata <- .metadata_from_data(data)
  data <- .remove_promoted_attrs(data)

  # ── Validate calibration argument ──────────────────────────────────────────

  .validate_calibration_arg(calibration, nrow(data))

  # ── Construct and return survey_replicate object ────────────────────────────

  # `call` is set after construction: S7 1.0.0 drops it when passed to the
  # constructor (RConsortium/S7#798). See .set_call() in R/utils.R.
  design <- survey_replicate(
    data = data,
    metadata = metadata,
    variables = variables,
    calibration = calibration
  )
  .set_call(design, call)
}


# ── as_survey_twophase ────────────────────────────────────────────────────────

#' Create a Two-Phase Survey Design
#'
#' Creates a two-phase (double) sampling design from an existing
#' `survey_taylor` Phase 1 object. Phase 1 covers all rows; Phase 2 is a
#' strict subset indicated by a logical column. Uses a tidy-select interface
#' for all Phase 2 design variable arguments.
#'
#' @param phase1 A survey design object (inheriting from `survey_base`)
#'   representing the Phase 1 design. Accepts a `survey_taylor` object.
#'   A `survey_replicate` object is refused: the phase-1 variance for a
#'   replicate design is not implemented.
#'   Its `@data` must contain ALL rows from both phases, plus a logical
#'   indicator column for Phase 2 membership. Create with [as_survey()].
#' @param ids2 <[`tidy-select`][tidyselect::language]> Phase 2 cluster ID
#'   column: a single column, such as `ids2 = psu2`. Omit if Phase 2 has no
#'   within-stratum clustering. Without `probs2` or `fpc2`, the Phase 2
#'   inclusion probability is the fraction of clusters selected within each
#'   Phase 2 stratum, not the fraction of rows.
#'
#'   Multi-stage Phase 2 is not supported. The two-phase variance uses one
#'   Phase 2 sampling stage, so selecting more than one column, such as
#'   `ids2 = c(psu2, ssu2)`, is an error
#'   (`surveycore_error_twophase_multistage_phase2`) rather than a standard
#'   error that silently ignores the later stages.
#' @param strata2 <[`tidy-select`][tidyselect::language]> Phase 2
#'   stratification column (a single column; more than one is an error, as
#'   Phase 2 has one sampling stage). Optional.
#' @param probs2 <[`tidy-select`][tidyselect::language]> Phase 2 inclusion
#'   probability column (a single column, values in (0, 1]). Optional.
#' @param fpc2 <[`tidy-select`][tidyselect::language]> Phase 2 finite
#'   population correction column (a single column; more than one is an
#'   error, as Phase 2 has one sampling stage). Optional. Give either the
#'   Phase 2 population size of each stratum or its sampling fraction. As in
#'   `survey`, a column whose Phase 2 values are all at most 1 is read as
#'   sampling fractions, and any other column as population sizes.
#' @param subset <[`tidy-select`][tidyselect::language]> Single logical column
#'   in `phase1@data`. `TRUE` = row selected into Phase 2;
#'   `FALSE` = Phase 1 only. Required. Must contain both `TRUE` and `FALSE`
#'   values (non-degenerate).
#' @param method Character. Variance estimation method for combining Phase 1
#'   and Phase 2 variability. One of `"full"` (default), `"approx"`, or
#'   `"simple"`. Case-sensitive. See Details.
#'
#'   `"full"` and `"approx"` both match `survey::twophase()`, and both can give
#'   standard errors that are too large (conservative) for some designs:
#'
#'   * `"full"` without an `fpc` on the Phase 1 design treats the Phase 1
#'     sampling units (clusters, or rows when Phase 1 is unclustered) as
#'     Poisson-sampled. For a fixed-size Phase 1 sample that is very
#'     conservative for totals: in a simulation of a stratified cluster
#'     sample, about 13 times the true variance, or 3.7 times the standard
#'     error, and an unclustered, unstratified Phase 1 was overstated by a
#'     similar amount. Means are much less affected when Phase 1 is
#'     unstratified, but are still overstated when it is stratified. Supply
#'     `fpc` to [as_survey()] for Phase 1; a weighted Phase 1 with no `fpc`
#'     raises a warning; see Details.
#'   * `"approx"` (and so `"simple"`) is conservative when Phase 1 is
#'     clustered and Phase 2 subsamples rows within the Phase 1 clusters,
#'     that is, when `ids2` is absent or finer than the Phase 1 cluster: in a
#'     simulation, about 2.4 times the true variance, or 1.55 times the
#'     standard error. It is close to unbiased when Phase 2 draws whole Phase 1
#'     clusters or Phase 1 is unclustered. For the first kind of design,
#'     `method = "full"` with a Phase 1 `fpc` is the alternative.
#'
#' @details
#' ## Variance methods
#'
#' * `"full"` — Full two-phase variance formula: the double-expansion
#'   Horvitz-Thompson estimator of `survey::twophase(method = "full")`
#'   (Breslow and Chatterjee, 1999). Accounts for variability in both phases,
#'   using the Phase 1 weights as inclusion probabilities, and treats a
#'   Phase 1 with no weights, strata or `fpc` as an iid sample. Supply the
#'   Phase 2 design (`probs2`, `ids2`, `strata2`) when Phase 2 is not a
#'   simple random subsample. With none of the three, it treats Phase 2 as a
#'   simple random sample of the Phase 1 rows, drawn at `n2 / n1`, or at the
#'   `fpc2` rate when `fpc2` is given, as `survey::twophase()` does.
#'
#' * `"approx"` — The two-phase variance formula from survey 3.14 and
#'   earlier: a Phase 1 term plus a Phase 2 term. Needs less memory than
#'   `"full"`, and is exact for some special cases, most importantly Phase 1
#'   simple random sampling with stratified random sampling at Phase 2.
#'
#' * `"simple"` — The same method as `"approx"`, as in
#'   `survey::twophase()`. The design records `"simple"`, and every
#'   estimate and standard error equals the `"approx"` one.
#'
#' ## Phase 1 fpc and `method = "full"`
#'
#' The `"full"` variance needs the Phase 1 sampling probabilities and, for a
#' fixed-size sample, the Phase 1 population sizes. Without a Phase 1 `fpc` it
#' treats each Phase 1 sampling unit as drawn independently with probability
#' `1 / weight` (Poisson sampling), so it never centres the unit totals. For
#' a fixed-size Phase 1 sample the resulting standard error of a total can be
#' several times too large, whether or not Phase 1 is clustered or
#' stratified. With an `fpc`, the variance is that of a fixed-size sample in
#' each Phase 1 stratum, and is close to unbiased.
#'
#' `as_survey_twophase()` raises a warning of class
#' `surveycore_warning_twophase_full_no_fpc` when all three hold:
#' `method = "full"`, the Phase 1 design has no `fpc`, and the Phase 1
#' weights are not all 1. Phase 1 weights of all 1 mean the design was built
#' with no weights, which `"full"` treats as an iid sample, or is a census,
#' which contributes no Phase 1 variance; neither is overstated. The warning
#' fires once, when the design is built. [from_svydesign()] raises the same
#' warning for a `twophase2` object under the same rule.
#'
#' @return A `survey_twophase` object. Columns imported with `haven`-style
#'   value labels are stored as their underlying type: the `label` and `labels`
#'   attributes are kept, and the value labels are also recorded in the
#'   metadata system, but the `haven_labelled` class is not stored. Use
#'   `survey_data(x, haven_class = TRUE)` to read the data back with that class
#'   rebuilt.
#'
#' @examples
#' # Minimal two-phase design: Phase 1 = a sample of 20 from 40, Phase 2 =
#' # random subset. The Phase 1 fpc gives method = "full" the population size.
#' df <- data.frame(
#'   id = 1:20,
#'   wt = rep(2, 20),
#'   pop = rep(40, 20),
#'   in_phase2 = c(rep(TRUE, 10), rep(FALSE, 10)),
#'   y = rnorm(20)
#' )
#' phase1 <- as_survey(df, ids = id, weights = wt, fpc = pop)
#' d2 <- as_survey_twophase(phase1, subset = in_phase2)
#'
#' # With Phase 2 stratification and inclusion probabilities
#' df2 <- data.frame(
#'   id = 1:30,
#'   wt = rep(3, 30),
#'   pop = rep(90, 30),
#'   in_phase2 = c(rep(TRUE, 15), rep(FALSE, 15)),
#'   arm = rep(c("A", "B", "C"), 10),
#'   subsamprate = rep(c(0.5, 0.7, 0.3), 10),
#'   y = rnorm(30)
#' )
#' phase1b <- as_survey(df2, ids = id, weights = wt, fpc = pop)
#' d2b <- as_survey_twophase(
#'   phase1b,
#'   strata2 = arm,
#'   probs2 = subsamprate,
#'   subset = in_phase2,
#'   method = "full"
#' )
#' @references
#' Sarndal, C-E., Swensson, B. and Wretman, J. (1992)
#' \emph{Model Assisted Survey Sampling}. Springer.
#'
#' Breslow, N.E. and Chatterjee, N. (1999) Design and analysis of two-phase
#' studies with binary outcome applied to Wilms tumour prognosis.
#' \emph{Applied Statistics} \bold{48}, 457--468.
#'
#' Breslow, N., Lumley, T., Ballantyne, C.M., Chambless, L.E. and Kulick, M.
#' (2009) Improved Horvitz-Thompson estimation of model parameters from
#' two-phase stratified samples: applications in epidemiology.
#' \emph{Statistics in Biosciences}.
#' \doi{10.1007/s12561-009-9001-6}
#'
#' @seealso
#'   [as_survey()] for Taylor series designs
#'
#' @family constructors
#' @export
as_survey_twophase <- function(
  phase1,
  ids2 = NULL,
  strata2 = NULL,
  probs2 = NULL,
  fpc2 = NULL,
  subset,
  method = c("full", "approx", "simple")
) {
  call <- match.call()
  method <- .match_arg_typed(
    method,
    eval(formals(as_survey_twophase)$method),
    "method",
    "surveycore_error_method_invalid"
  )

  # ── Error 19: phase1 must be a survey design object ─────────────────────────

  if (!S7::S7_inherits(phase1, survey_base)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg phase1} must be a survey design object ",
          "({.cls survey_base}), not {.cls {class(phase1)[[1L]]}}."
        ),
        "i" = "Create it first with {.fn as_survey}."
      ),
      class = "surveycore_error_phase1_class"
    )
  }

  # ── Error TP-1: phase1 must not be a replicate design ───────────────────────
  # The phase-1 variance code reads only the phase-1 strata, ids and fpc keys,
  # so a replicate phase 1 would get a standard error that ignores its
  # replicate weights. This check runs before every subset check.

  if (S7::S7_inherits(phase1, survey_replicate)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn as_survey_twophase} does not accept a {.cls survey_replicate} ",
          "phase 1."
        ),
        "i" = paste0(
          "Phase 1 variance for a replicate design is not implemented, and ",
          "{.pkg survey} has no two-phase design with a replicate phase 1."
        ),
        "v" = paste0(
          "Build phase 1 with {.fn as_survey} from the design's cluster, ",
          "strata and weight columns."
        )
      ),
      class = "surveycore_error_twophase_replicate_phase1"
    )
  }

  data <- phase1@data

  # Defence in depth. `phase1` is a survey_base, so the `data` property setter
  # has already stripped its columns and this call finds nothing. It stays so
  # that a reader of the subset check below need not first work out how
  # `phase1` was built. See R/utils.R for the helper.
  data <- .strip_labelled_columns(data)

  # ── Error 20: subset is required ────────────────────────────────────────────

  subset_quo <- rlang::enquo(subset)
  if (rlang::quo_is_missing(subset_quo)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg subset} is required: a logical column indicating ",
          "Phase 2 membership"
        )
      ),
      class = "surveycore_error_subset_missing"
    )
  }

  subset_cols <- .eval_select_typed(subset_quo, data, "subset")

  # ── Error 21: subset must select exactly one column ─────────────────────────

  if (length(subset_cols) == 0L) {
    cli::cli_abort(
      c("x" = "{.arg subset} matched no columns in {.arg phase1}"),
      class = "surveycore_error_subset_missing"
    )
  }
  if (length(subset_cols) > 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg subset} must select exactly one column, not ",
          "{length(subset_cols)}"
        )
      ),
      class = "surveycore_error_subset_multiple"
    )
  }
  subset_var <- names(subset_cols)

  # ── Error 22: subset column must be logical ─────────────────────────────────

  if (!is.logical(data[[subset_var]])) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg subset} column {.field {subset_var}} must be logical, ",
          "not {.cls {class(data[[subset_var]])}}"
        )
      ),
      class = "surveycore_error_subset_not_logical"
    )
  }

  # ── Error 23: subset must be non-degenerate ─────────────────────────────────

  subset_vals <- data[[subset_var]]

  # Error: NAs in subset column — phase 2 membership must be fully observed.
  n_na <- sum(is.na(subset_vals))
  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg subset} column {.field {subset_var}} contains {n_na} ",
          "NA value(s)."
        ),
        "i" = paste0(
          "The phase 2 membership indicator must be fully observed ",
          "for all phase 1 units."
        ),
        "v" = paste0(
          "Remove rows with missing {.arg subset} values before calling ",
          "{.fn as_survey_twophase}."
        )
      ),
      class = "surveycore_error_subset_na"
    )
  }

  n_true <- sum(subset_vals, na.rm = TRUE)
  n_false <- sum(!subset_vals, na.rm = TRUE)
  if (n_true == 0L || n_false == 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg subset} column {.field {subset_var}} must contain both ",
          "TRUE and FALSE values (non-NA). ",
          "Found {n_true} TRUE and {n_false} FALSE (non-NA) value(s)."
        )
      ),
      class = "surveycore_error_subset_degenerate"
    )
  }

  # ── Resolve optional Phase 2 design columns via tidy-select ─────────────────

  # ids2 is resolved with eval_select() rather than .resolve_single_col() so
  # that a multi-column selection reaches the typed refusal below instead of
  # the generic "must select exactly one column" error.
  ids2_quo <- rlang::enquo(ids2)
  if (rlang::quo_is_null(ids2_quo)) {
    ids2_vars <- NULL
  } else {
    ids2_cols <- .eval_select_typed(ids2_quo, data, "ids2")
    ids2_vars <- if (length(ids2_cols) == 0L) NULL else names(ids2_cols)
  }

  # ── Error TP-3: multi-stage phase 2 is refused (issue #338) ─────────────────
  # The two-phase variance reads one phase 2 stage. strata2 and fpc2 need no
  # check here: .resolve_single_col() below already refuses more than one
  # column for each.

  .abort_twophase_multistage_phase2(
    c(ids2 = length(ids2_vars)),
    fn = "as_survey_twophase"
  )

  strata2_var <- .resolve_single_col(
    rlang::enquo(strata2),
    data,
    "strata2",
    class_none = "surveycore_error_strata_not_found",
    class_multi = "surveycore_error_strata_multiple"
  )
  probs2_var <- .resolve_single_col(
    rlang::enquo(probs2),
    data,
    "probs2",
    class_none = "surveycore_error_weights_not_found",
    class_multi = "surveycore_error_weights_multiple"
  )

  # ── Error TP-4: probs2 must give a finite, positive phase 2 weight ──────────
  # (#414) The survey_twophase validator runs the same check. It runs here
  # too, so the error names as_survey_twophase() and not the validator.

  .validate_probs2(probs2_var, subset_var, data)

  fpc2_var <- .resolve_single_col(
    rlang::enquo(fpc2),
    data,
    "fpc2",
    class_none = "surveycore_error_fpc_not_found",
    class_multi = "surveycore_error_fpc_multiple"
  )

  # ── Build @variables list ───────────────────────────────────────────────────

  phase2_vars <- list(
    ids = ids2_vars,
    strata = strata2_var,
    probs = probs2_var,
    fpc = fpc2_var
  )

  # ── Errors TP-6 to TP-8, CR-6 to CR-10: ids2, strata2 and fpc2 ──────────────
  # The inputs survey refuses (#486, #516, #520, #521, #522). The
  # survey_twophase validator runs the same check. It runs here too, so the
  # error names as_survey_twophase() and not the validator.

  .validate_phase2_fpc_strata(phase2_vars, subset_var, data)

  variables <- list(
    phase1 = phase1@variables,
    phase2 = phase2_vars,
    subset = subset_var,
    method = method,
    visible_vars = NULL
  )

  # ── Inherit metadata from phase1 ────────────────────────────────────────────

  metadata <- phase1@metadata

  # ── Construct and return survey_twophase object ─────────────────────────────

  # `call` is set after construction: S7 1.0.0 drops it when passed to the
  # constructor (RConsortium/S7#798). See .set_call() in R/utils.R.
  design <- survey_twophase(
    data = data,
    metadata = metadata,
    variables = variables
  )
  design <- .set_call(design, call)

  # ── Warning TP-2: method = "full" with a weighted phase 1 and no fpc ────────

  .warn_twophase_full_no_fpc(phase1@variables, data, method)

  design
}


# ── .is_stratified_jk() ──────────────────────────────────────────────────────
#
# Returns TRUE when `type` is a stratified jackknife variant (JK2 or JKn).
# Used by as_survey_nonprob() to gate the rscales requirement check.
# One confirmed call site: as_survey_nonprob().
.is_stratified_jk <- function(type) type %in% c("JK2", "JKn")

# ── as_survey_nonprob() helpers ───────────────────────────────────────────────

# The reference_sample type check (C11). Both branches of
# as_survey_nonprob() call it at the point where each ran it inline, so the
# order of errors is unchanged when more than one input is bad.
#
# @param reference_sample The `reference_sample` argument.
# @param call             The call the error names.
# @return invisible(TRUE) when `reference_sample` is NULL or a survey_taylor.
# @noRd
.check_reference_sample <- function(
  reference_sample,
  call = rlang::caller_env()
) {
  if (
    !is.null(reference_sample) &&
      !S7::S7_inherits(reference_sample, survey_taylor)
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg reference_sample} must be a {.cls survey_taylor} object."
        ),
        "i" = "Got {.cls {class(reference_sample)[[1L]]}}.",
        "v" = paste0(
          "Pass the {.cls survey_taylor} object used to estimate ",
          "propensity scores."
        )
      ),
      class = "surveycore_error_reference_sample_nonprob",
      call = call
    )
  }
  invisible(TRUE)
}

# The replicate-weight branch of as_survey_nonprob(): resolve `repweights`,
# normalise and check `type`, set `scale` and `rscales`, check
# `reference_sample`, then run the provenance checks against `calibration`.
# The steps run in that order.
#
# @param repweights_quo   A quosure for `repweights`; not NULL.
# @param data             The data frame.
# @param type,scale,rscales,calibration,reference_sample The arguments of
#   as_survey_nonprob().
# @param call             The call the errors name.
# @return A list with `repweights` (column names), `type`, `scale` and
#   `rscales`.
# @noRd
.resolve_nonprob_repweights <- function(
  repweights_quo,
  data,
  type,
  scale,
  rscales,
  calibration,
  reference_sample,
  call = rlang::caller_env()
) {
  repweights_cols <- .eval_select_typed(
    repweights_quo,
    data,
    "repweights",
    call = call
  )

  # Error: 0 columns selected
  if (length(repweights_cols) == 0L) {
    cli::cli_abort(
      c("x" = "{.arg repweights} must select at least one column"),
      class = "surveycore_error_repweights_empty",
      call = call
    )
  }

  # Error: exactly 1 column selected (replicate variance needs >= 2)
  if (length(repweights_cols) == 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg repweights} must name at least 2 replicate weight ",
          "columns."
        ),
        "i" = "Replicate variance requires >= 2 replicates. Got {.val 1}."
      ),
      class = "surveycore_error_repweights_single",
      call = call
    )
  }

  repweights_vars <- names(repweights_cols)
  n_rep <- length(repweights_vars)

  # Step 8: normalize "jackknife" alias to "JK1"
  if (
    is.character(type) &&
      length(type) == 1L &&
      identical(type, "jackknife")
  ) {
    type <- "JK1"
  }

  # Step 9: validate type — must be a single string in the supported set
  valid_types <- c("bootstrap", "JK1", "JK2", "JKn")
  if (
    !is.character(type) ||
      length(type) != 1L ||
      is.na(type) ||
      !type %in% valid_types
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg type} must be one of {.val bootstrap}, {.val JK1},",
          " {.val JK2}, {.val JKn}, or {.val jackknife} for",
          " {.cls survey_nonprob} objects."
        ),
        "i" = "Got {.val {type}}."
      ),
      class = "surveycore_error_type_unsupported_for_nonprob",
      call = call
    )
  }

  # Step 10: rscales guard for stratified JK (JK2/JKn require explicit rscales)
  if (.is_stratified_jk(type) && is.null(rscales)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg type} = {.val {type}} requires explicit {.arg rscales}."
        ),
        "i" = paste0(
          "Stratified jackknife rscales are stratum-specific: ",
          "{.code (n_h - 1) / n_h}. Supplying {.code NULL} would silently ",
          "use {.code rep(1, R)}, which is statistically incorrect for ",
          "JK2/JKn."
        ),
        "v" = paste0(
          "Compute {.code rscales} as {.code (n_h - 1) / n_h} where ",
          "{.code n_h} is the number of units in stratum {.code h}, ",
          "indexed to replicate order."
        )
      ),
      class = "surveycore_error_stratified_jk_rscales_unset",
      call = call
    )
  }

  # Step 11: scale computation
  if (is.null(scale)) {
    scale <- .compute_nonprob_scale(type, n_rep)
  } else if (scale < 0) {
    cli::cli_abort(
      c(
        "x" = "{.arg scale} must be >= 0. Got {.val {scale}}.",
        "i" = paste0(
          "A negative scale factor produces negative variance, ",
          "which is nonsensical."
        ),
        "v" = paste0(
          "Use {.code scale = 0} to exclude a replicate's contribution, ",
          "or omit {.arg scale} to use the type-specific default."
        )
      ),
      class = "surveycore_error_scale_negative",
      call = call
    )
  }

  # Step 12: rscales default
  if (is.null(rscales)) {
    rscales <- rep(1, n_rep)
  }

  # Validate rscales (length mismatch and NA/negative)
  .validate_rscales(rscales, n_rep, call = call)

  # Validate reference_sample type if provided
  .check_reference_sample(reference_sample, call = call)

  # Provenance checks (only when BOTH calibration AND repweights non-NULL)
  if (!is.null(calibration)) {
    .check_nonprob_provenance(calibration, type, n_rep, call = call)
  }

  list(
    repweights = repweights_vars,
    type = type,
    scale = scale,
    rscales = rscales
  )
}

# The provenance checks of as_survey_nonprob(), run when both `calibration`
# and `repweights` are supplied. The bootstrap check fires for type
# "bootstrap" only; the replicate-count check applies to every type.
#
# @param calibration The `calibration` argument; not NULL.
# @param type        Character(1), the checked replicate type.
# @param n_rep       Integer(1), the number of replicate columns.
# @param call        The call the errors name.
# @return invisible(TRUE) when both checks pass.
# @noRd
.check_nonprob_provenance <- function(calibration, type, n_rep, call) {
  # bootstrap provenance check is type-gated: only fires for bootstrap type
  if (type == "bootstrap" && !isTRUE(calibration$bootstrap)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg calibration} indicates the replicate weights were not ",
          "produced by re-running the adjustment procedure."
        ),
        "i" = paste0(
          "{.code calibration$bootstrap} must be {.val TRUE} for ",
          "bootstrap variance to be valid."
        ),
        "v" = paste0(
          "Use {.fn surveywts::create_bootstrap_weights} to produce ",
          "repweights with re-calibration."
        )
      ),
      class = "surveycore_error_provenance_not_bootstrap",
      call = call
    )
  }
  # R mismatch check applies to ALL types (bootstrap and jackknife)
  if (!is.null(calibration$R) && !identical(calibration$R, n_rep)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Provenance records {.val {calibration$R}} replicates but ",
          "{.val {n_rep}} replicate weight columns were found."
        ),
        "i" = paste0(
          "The {.arg calibration} object and {.arg repweights} columns ",
          "must come from the same ",
          "{.fn surveywts::create_bootstrap_weights} call."
        )
      ),
      class = "surveycore_error_provenance_R_mismatch",
      call = call
    )
  }
  invisible(TRUE)
}


# ── as_survey_nonprob ───────────────────────────────────────────────────────

#' Create a Non-probability Survey Design
#'
#' Creates a survey design object for non-probability samples (e.g., online
#' panels, quota samples, volunteer panels). Accepts pre-computed calibration
#' weights (including raking and post-stratification) or inverse probability
#' weighting (IPW) pseudo-weights.
#'
#' @section When to use:
#' Use `as_survey_nonprob()` instead of [as_survey()] when:
#' \itemize{
#'   \item Your data comes from a non-probability sample (online panel, quota
#'     sample, MTurk/Prolific, etc.)
#'   \item You have calibration or raking weights but no probability sampling
#'     design structure (no PSU IDs, strata, etc.)
#'   \item You want to explicitly record the provenance of your calibration
#'     weights for reproducibility
#' }
#'
#' If your data comes from a probability sample with known design structure,
#' use [as_survey()], [as_survey_replicate()], or [as_survey_twophase()]
#' instead.
#'
#' @section Variance estimation:
#' Two modes are available, depending on whether `repweights` is supplied:
#' \describe{
#'   \item{**SRS approximation** (`repweights = NULL`, the default)}{Standard
#'     errors treat the calibrated weights as fixed and assume simple random
#'     sampling. This is a model-assisted approximation that understates
#'     calibration uncertainty. Use this mode only when replicate weights are
#'     unavailable; interpret standard errors with caution (Valliant 2020;
#'     Elliott and Valliant 2017).}
#'   \item{**Bootstrap variance** (`repweights` supplied)}{Each replicate weight
#'     column must contain calibrated weights re-estimated on one bootstrap
#'     draw (i.e., raking or post-stratification was re-applied within each
#'     replicate). This propagates calibration uncertainty into the variance
#'     estimate and is the recommended approach (Chrostowski et al. 2025;
#'     Kolenikov 2014).}
#' }
#' See `vignette("creating-survey-objects")` for guidance on choosing between
#' these modes and on the limitations of SRS-based variance for calibrated
#' non-probability samples.
#'
#' @param data A `data.frame` containing the survey responses with
#'   pre-computed calibration weights. Must have at least two rows and
#'   unique column names.
#' @param weights <[`tidy-select`][tidyselect::language]> Calibration weight
#'   column (a single column, values strictly > 0). Typically produced by
#'   an external raking function (e.g., `anesrake::anesrake()`) or a
#'   \pkg{surveywts} calibration function. Zero weights are refused here
#'   but may appear later, after a \pkg{surveywts} adjustment such as
#'   nonresponse sets some weights to 0.
#' @param repweights <[`tidy-select`][tidyselect::language]> Replicate weight
#'   columns (bootstrap or jackknife; at least 2). Each column must be numeric
#'   and finite (no `NA`, `NaN`, `Inf` or `-Inf`; `0` is allowed), and
#'   represents one set of calibrated weights re-estimated on one replicate
#'   draw (calibration already applied within each replicate). Supply `NULL`
#'   (the default) to use SRS-based variance approximation. See `type` for
#'   supported replicate schemes.
#' @param type Character scalar. Replicate variance type. When
#'   \code{repweights = NULL}, this argument is ignored. Case-sensitive.
#'   Valid values:
#'   \describe{
#'     \item{\code{"bootstrap"}}{Bootstrap variance. Default scale: \code{1/R}.
#'       Default value for \code{type}.}
#'     \item{\code{"JK1"}}{Delete-one jackknife for unclustered nonprob designs.
#'       Default scale: \code{(R-1)/R}. Appropriate when each unit is its own
#'       replication unit. For clustered designs, use \code{"JK2"} or
#'       \code{"JKn"} with explicit \code{rscales}.}
#'     \item{\code{"jackknife"}}{Alias for \code{"JK1"}. Normalized to
#'       \code{"JK1"} before storage — the stored value is always
#'       \code{"JK1"}, never \code{"jackknife"}.}
#'     \item{\code{"JK2"}}{Stratified jackknife. Default scale: \code{1}.
#'       Requires explicit \code{rscales} (stratum-specific scale factors of
#'       the form \code{(n_h - 1) / n_h}). \code{as_survey_replicate()}
#'       accepts \code{"JK2"} with no \code{rscales}, as
#'       \code{survey::svrepdesign()} does; \code{as_survey_nonprob()} keeps
#'       the refusal, because \code{survey} has no non-probability design
#'       class and so is not the reference for this constructor.}
#'     \item{\code{"JKn"}}{Equivalent to \code{"JK2"} for stratified nonprob
#'       designs. Default scale: \code{1}. Requires explicit \code{rscales}.}
#'   }
#' @param scale Numeric scalar. Scaling factor for the replicate variance
#'   formula. Default `NULL`, which sets `scale = 1 / R` (where `R` is the
#'   number of replicate columns). Note: this default differs from
#'   [as_survey_replicate()], which uses type-specific defaults.
#' @param rscales Numeric vector of length `R`. Per-replicate scale factors.
#'   All values must be non-negative and non-NA. Default `NULL`, which sets
#'   `rscales = rep(1, R)`, except for `"JK2"` and `"JKn"`, which require
#'   `rscales`: `rscales = NULL` is refused with
#'   `surveycore_error_stratified_jk_rscales_unset`.
#' @param mse Logical. If `TRUE` (the default), the mean-squared-error form
#'   of the variance estimator is used: `(1/R) * sum((theta_r - theta)^2)`.
#'   If `FALSE`, the centered form is used instead. Default `TRUE`. Note:
#'   this default differs from [as_survey_replicate()] — `mse = TRUE` is
#'   the appropriate default for bootstrap replicates from calibrated
#'   non-probability samples (Wu 2022).
#' @param reference_sample Optional. A [survey_taylor] object representing the
#'   probability-based reference sample used to estimate propensity scores or
#'   calibration targets. Stored in `@reference_sample` for reproducibility.
#'   Supply `NULL` (the default) when no reference sample is available.
#' @param calibration Optional. A calibration provenance object returned by
#'   a \pkg{surveywts} weighting function. Stored in `@calibration` for
#'   reproducibility only — it is not used in variance estimation (unlike
#'   [as_survey()] where `@calibration` drives GREG variance correction).
#'   When `repweights` is also supplied, two consistency checks are applied:
#'   for `type = "bootstrap"`, `calibration$bootstrap` must be `TRUE`; for
#'   all types, `calibration$R` must equal the number of replicate columns
#'   when `calibration$R` is non-`NULL`. Supply `NULL` (the default) when no
#'   provenance metadata is available.
#' @inheritParams as_survey
#'
#' @return A `survey_nonprob` object. Columns imported with `haven`-style value
#'   labels are stored as their underlying type: the `label` and `labels`
#'   attributes are kept, and the value labels are also recorded in the
#'   metadata system, but the `haven_labelled` class is not stored. Use
#'   `survey_data(x, haven_class = TRUE)` to read the data back with that class
#'   rebuilt.
#'   A column's `surveytidy_recode` attribute is copied into the metadata's
#'   transformation records and removed from the column. See the
#'   `transformations` argument of [survey_metadata()] for the format.
#'   A column's `higher_is`, `reverse_coded` and `sata` attributes, which
#'   [set_higher_is()], [set_reverse_coded()] and [set_sata()] write on a data
#'   frame, are copied into the metadata and removed from the column. An
#'   invalid value is not copied, and the constructor warns.
#'
#' @details
#' Unlike probability samples, non-probability samples have no design weights
#' derived from known selection probabilities, which means estimates carry
#' additional uncertainty not captured by standard design-based variance
#' formulas. Per Elliott and Valliant (2017), Valliant, Dever, and Kreuter
#' (2018), and Brick (2015), bootstrap or jackknife replicate weights are the
#' recommended approach for variance estimation — they propagate calibration
#' uncertainty into standard errors. Note, however, that replicate variance
#' addresses calibration uncertainty only; it does not resolve uncertainty about
#' the selection mechanism itself, which requires untestable modeling
#' assumptions about the relationship between sample membership and the survey
#' variables of interest. Without replicate weights, standard errors use a
#' model-assisted SRS approximation that systematically underestimates variance
#' for non-probability samples.
#'
#' When `repweights` is supplied, the variance estimator uses the replicate
#' formula: `V = scale * sum(rscales * (theta_r - theta)^2)`. For bootstrap
#' replicates (`type = "bootstrap"`), the default `scale = 1/R` follows Wu
#' (2022) and Chen et al. (2021). `survey::svrepdesign()` uses `1/(R - 1)`
#' for the bootstrap, and [as_survey_replicate()] matches that value. This
#' constructor keeps `1/R` because `survey` has no non-probability design
#' class and so is not an oracle for one. On the same frame the bootstrap
#' standard error from `as_survey_nonprob()` is therefore smaller than the
#' one from [as_survey_replicate()] by a factor of `sqrt((R - 1)/R)`, a
#' fall of 2.5% at `R = 20`. For jackknife replicates (`type = "JK1"`,
#' `"JK2"`, or `"JKn"`), scale and rscales follow the standard jackknife
#' variance conventions; see `type` for defaults.
#'
#' When `repweights = NULL`, standard errors use an SRS approximation (treating
#' each observation as its own PSU). This understates calibration uncertainty;
#' see `vignette("creating-survey-objects")` for details.
#'
#' @references
#' Valliant, R. (2020). Comparing alternatives for estimation from
#' nonprobability samples. \emph{Journal of Survey Statistics and Methodology}
#' \bold{8}(2), 231--263. \doi{10.1093/jssam/smz003}
#'
#' Elliott, M.R. and Valliant, R. (2017). Inference for nonprobability
#' samples. \emph{Statistical Science} \bold{32}(2), 249--264.
#'
#' Chrostowski, M.J., Guzman, C.A. and Malm, L. (2025). Variance estimation
#' for non-probability surveys. \emph{Journal of Survey Statistics and
#' Methodology} (forthcoming).
#'
#' Brick, J.M. (2015). Compositional model inference. In
#' \emph{Proceedings of the Section on Survey Research Methods}, pp. 299--307.
#' American Statistical Association, Alexandria, VA.
#'
#' Valliant, R., Dever, J.A. and Kreuter, F. (2018).
#' \emph{Practical Tools for Designing and Weighting Survey Samples}, 2nd ed.
#' Springer, New York.
#'
#' Kolenikov, S. (2014). Calibrating variance estimation with proxy variables.
#' \emph{Survey Methodology} \bold{40}(1), 21--38.
#'
#' Wu, C. (2022). Statistical inference with non-probability survey samples.
#' \emph{Survey Methodology} \bold{48}(2), 283--311.
#'
#' Chen, Y., Li, P. and Wu, C. (2021). Doubly robust inference with
#' non-probability survey samples. \emph{Journal of the American Statistical
#' Association} \bold{115}(532), 2011--2021.
#'
#' @examples
#' # Minimal: pre-computed calibration weights, SRS-based variance
#' df <- data.frame(
#'   y = rnorm(200),
#'   age = sample(c("18-34", "35-54", "55+"), 200, replace = TRUE),
#'   cal_wt = runif(200, 0.5, 2.5)
#' )
#' d <- as_survey_nonprob(df, weights = cal_wt)
#'
#' # Bootstrap variance: replicate weights with calibration re-applied in each
#' set.seed(1)
#' R <- 50
#' rep_cols <- setNames(
#'   as.data.frame(
#'     matrix(runif(200 * R, 0.5, 2.5), nrow = 200)
#'   ),
#'   paste0("rep_", seq_len(R))
#' )
#' df_rep <- cbind(df, rep_cols)
#' d_boot <- as_survey_nonprob(
#'   df_rep,
#'   weights = cal_wt,
#'   repweights = starts_with("rep_"),
#'   type = "bootstrap"
#' )
#'
#' # Jackknife variance (JK1): delete-one replicate weights
#' d_jk <- as_survey_nonprob(
#'   df_rep,
#'   weights = cal_wt,
#'   repweights = starts_with("rep_"),
#'   type = "JK1"
#' )
#' @seealso
#'   [as_survey()] for probability designs with Taylor variance,
#'   [as_survey_replicate()] for replicate-weight designs
#'
#' @family constructors
#' @export
as_survey_nonprob <- function(
  data,
  weights,
  repweights = NULL,
  type = "bootstrap",
  scale = NULL,
  rscales = NULL,
  mse = TRUE,
  reference_sample = NULL,
  calibration = NULL,
  na_weights = c("fail", "warn", "allow")
) {
  call <- match.call()
  na_weights <- .match_arg_typed(
    na_weights,
    eval(formals(as_survey_nonprob)$na_weights),
    "na_weights",
    "surveycore_error_na_weights_invalid"
  )

  # ── Layer 3: data-level validation ─────────────────────────────────────────
  .validate_data_frame(data)

  # Same strip as as_survey(), for the same reason: .validate_weights() below
  # reads this frame, not @data. See R/utils.R for the helper.
  data <- .strip_labelled_columns(data)

  # ── Resolve weights (required) ──────────────────────────────────────────────

  weights_quo <- rlang::enquo(weights)

  if (rlang::quo_is_missing(weights_quo)) {
    cli::cli_abort(
      c(
        "x" = "{.arg weights} is required for {.fn as_survey_nonprob}.",
        "i" = paste0(
          "Supply the column name of your calibration weight variable ",
          "(e.g., {.code weights = cal_wt})."
        )
      ),
      class = "surveycore_error_weights_missing"
    )
  }

  weights_var <- .resolve_single_col(
    weights_quo,
    data,
    "weights",
    class_none = "surveycore_error_weights_not_found",
    class_multi = "surveycore_error_weights_multiple"
  )

  # ── Validate weight values ──────────────────────────────────────────────────
  # Missing weights first (issue #413), with the same rule as as_survey().

  data <- .apply_na_weights(data, weights_var, na_weights)
  .validate_weights(weights_var, data)

  # ── Read column and data frame metadata ─────────────────────────────────────

  metadata <- .metadata_from_data(data)
  data <- .remove_promoted_attrs(data)

  # ── Resolve repweights (optional) ──────────────────────────────────────────

  repweights_quo <- rlang::enquo(repweights)

  if (!rlang::quo_is_null(repweights_quo)) {
    rw <- .resolve_nonprob_repweights(
      repweights_quo,
      data,
      type,
      scale,
      rscales,
      calibration,
      reference_sample
    )

    # Build @variables with all 5 repweight keys populated
    variables <- list(
      weights = weights_var,
      repweights = rw$repweights,
      type = rw$type,
      scale = rw$scale,
      rscales = rw$rscales,
      mse = isTRUE(mse),
      probs_provided = FALSE,
      ids = NULL,
      strata = NULL,
      fpc = NULL,
      nest = FALSE,
      visible_vars = NULL
    )
  } else {
    # No repweights — validate reference_sample type if provided
    .check_reference_sample(reference_sample)

    # No-repweights path — all 5 keys present as NULL
    variables <- list(
      weights = weights_var,
      repweights = NULL,
      type = NULL,
      scale = NULL,
      rscales = NULL,
      mse = NULL,
      probs_provided = FALSE,
      ids = NULL,
      strata = NULL,
      fpc = NULL,
      nest = FALSE,
      visible_vars = NULL
    )
  }

  # ── Construct and return survey_nonprob object ───────────────────────────

  # `call` is set after construction: S7 1.0.0 drops it when passed to the
  # constructor (RConsortium/S7#798). See .set_call() in R/utils.R.
  design <- survey_nonprob(
    data = data,
    metadata = metadata,
    variables = variables,
    calibration = calibration,
    reference_sample = reference_sample
  )
  .set_call(design, call)
}


# ── .resolve_collection_groups() ──────────────────────────────────────────────

# The @groups step of as_survey_collection() (Decision 4 / spec
# §IV.behavior.2). With `group` supplied, it resolves against the first
# member's @data, every other member must have those columns, and each
# member's @groups is set to the target, with a warning for a member whose
# non-empty @groups differ. With `group` missing, or selecting no column,
# the members' @groups are adopted when they all agree; otherwise error G2.
#
# @param surveys   Named list of member designs.
# @param group_quo A quosure for `group`.
# @param call      The call the errors name. tidyselect's own error, the
#   parent of the not-found error, names the same frame.
# @return A list with `surveys` (the members, @groups set) and `target`.
# @noRd
.resolve_collection_groups <- function(
  surveys,
  group_quo,
  call = rlang::caller_env()
) {
  group_supplied <- !rlang::quo_is_missing(group_quo)

  if (group_supplied) {
    # Resolve tidy-select against the FIRST member's @data, then verify
    # every other member has those columns.
    first_member <- surveys[[1L]]
    target <- tryCatch(
      tidyselect::eval_select(
        group_quo,
        data = first_member@data,
        env = call,
        error_call = call
      ),
      error = function(e) {
        cli::cli_abort(
          c(
            "x" = paste0(
              "Column (from {.arg group}) not found in member ",
              "{.val {names(surveys)[[1L]]}}."
            ),
            "i" = "Members: {.val {names(surveys)}}.",
            "i" = "Original error: {conditionMessage(e)}"
          ),
          class = "surveycore_error_collection_group_var_not_found",
          parent = e,
          call = call
        )
      }
    )
    target <- names(target)
    # Empty resolution collapses to adopt-from-members branch.
    if (length(target) == 0L) {
      group_supplied <- FALSE
    }
  }

  if (group_supplied) {
    surveys <- .apply_collection_group(surveys, target, call = call)
  } else {
    # Adopt-from-members branch. Scan all member @groups. If identical
    # (including all-empty), adopt. If divergent, error G2.
    target <- surveys[[1L]]@groups
    .check_collection_groups_agree(surveys, target, call = call)
  }

  list(surveys = surveys, target = target)
}

# The explicit-group branch of .resolve_collection_groups(): every member
# after the first must have the `target` columns, then each member's @groups
# is set to `target`. A member with non-empty, different @groups gets a
# warning first.
#
# @param surveys Named list of member designs.
# @param target  Character vector of group columns.
# @param call    The call the error names.
# @return `surveys`, with @groups set.
# @noRd
.apply_collection_group <- function(surveys, target, call) {
  # Validate every OTHER member has all named columns in its @data.
  for (idx in seq_along(surveys)[-1L]) {
    member <- surveys[[idx]]
    member_name <- names(surveys)[[idx]]
    missing_cols <- setdiff(target, names(member@data))
    if (length(missing_cols) > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "Column {.field {missing_cols[[1L]]}} (from {.arg group}) ",
            "not found in member {.val {member_name}}."
          ),
          "i" = "Members: {.val {names(surveys)}}."
        ),
        class = "surveycore_error_collection_group_var_not_found",
        call = call
      )
    }
  }

  # Three sub-cases per member (Decision 4).
  for (idx in seq_along(surveys)) {
    member <- surveys[[idx]]
    member_name <- names(surveys)[[idx]]
    member_groups <- member@groups
    if (length(member_groups) > 0L && !identical(member_groups, target)) {
      # Non-empty divergent: propagate + warn (one per member).
      cli::cli_warn(
        c(
          "!" = paste0(
            "Member {.val {member_name}} had @groups ",
            "{.val {member_groups}}; overriding with {.val {target}}."
          ),
          "i" = paste0(
            "The {.arg group} argument to {.fn as_survey_collection} ",
            "takes precedence over pre-existing member grouping."
          ),
          "i" = paste0(
            "If this was unintentional, call {.fn surveytidy::ungroup} ",
            "on the member first, or omit {.arg group} to adopt from ",
            "members."
          )
        ),
        class = "surveycore_warning_collection_group_overridden"
      )
    }
    # Silent propagate (empty), no-op (identical), or override (warned).
    surveys[[idx]]@groups <- target
  }
  surveys
}

# Error G2: the members' @groups differ and no `group` was supplied.
#
# @param surveys      Named list of member designs.
# @param first_groups The first member's @groups.
# @param call         The call the error names.
# @return invisible(TRUE) when every member has `first_groups`.
# @noRd
.check_collection_groups_agree <- function(surveys, first_groups, call) {
  divergent <- !all(vapply(
    surveys[-1L],
    function(s) identical(s@groups, first_groups),
    logical(1L)
  ))
  if (divergent) {
    # Summarize divergence for the message.
    member_groups_list <- lapply(surveys, function(s) s@groups)
    summary_strs <- vapply(
      seq_along(surveys),
      function(idx) {
        g <- member_groups_list[[idx]]
        if (length(g) == 0L) {
          paste0(names(surveys)[[idx]], ": <empty>")
        } else {
          paste0(names(surveys)[[idx]], ": ", paste(g, collapse = ", "))
        }
      },
      character(1L)
    )
    cli::cli_abort(
      c(
        "x" = paste0(
          "Member surveys have different @groups, and no {.arg group} ",
          "was supplied."
        ),
        "i" = "Found: {.val {summary_strs}}.",
        "v" = paste0(
          "Supply {.arg group} explicitly, or ungroup members first via ",
          "{.fn surveytidy::ungroup}."
        )
      ),
      class = "surveycore_error_collection_group_divergent",
      call = call
    )
  }
  invisible(TRUE)
}


# ── as_survey_collection() ────────────────────────────────────────────────────

#' Create a Collection of Survey Designs
#'
#' Builds a [survey_collection] from one or more survey design objects for
#' comparative analysis across waves, cross-sections, or sub-populations.
#' Each element is stored independently — designs are never combined, and
#' variance estimation is never re-specified.
#'
#' @details
#' Arguments may be passed with explicit names (`"wave1" = d1`) or as bare
#' symbols (`d1`, auto-named to `"d1"`). An unnamed argument that is not a
#' bare symbol (e.g., an inline `as_survey(...)` call) raises
#' `surveycore_error_collection_unnamed_expr` — name such arguments
#' explicitly.
#'
#' Duplicate names are repaired by appending `_1`, `_2`, … to subsequent
#' occurrences (first occurrence preserved). When any rename occurs,
#' a `surveycore_warning_collection_duplicate_name_repaired` warning is
#' emitted showing the `original -> repaired` mapping.
#'
#' @param ... One or more `survey_base` objects, passed with explicit names
#'   or as bare symbols. At least one argument is required.
#' @param group <[`tidy-select`][tidyselect::language]> Grouping variable(s)
#'   to apply uniformly across every member survey. Accepts bare names
#'   (`region`, `c(region, stratum)`), `all_of()`, etc. When supplied and
#'   resolving to a non-empty character vector, the named columns must exist
#'   in every member's `@data`; they are propagated onto each member's
#'   `@groups` and set as `coll@groups`. If a member already carries a
#'   non-empty `@groups` that differs from the resolved target, the target
#'   takes precedence and a
#'   `surveycore_warning_collection_group_overridden` warning is emitted
#'   (one per divergent member). When missing or resolving to an empty
#'   vector (`NULL`, `character(0)`, `c()`, `all_of(character(0))`), the
#'   collection adopts the members' uniform `@groups` if they are all
#'   identical, or errors `surveycore_error_collection_group_divergent`
#'   if they differ. Default: missing (adopt-from-members).
#' @param .id Character(1). Identifier column name used when dispatching
#'   analysis functions across the collection. Default `".survey"`. Stored
#'   on the returned collection's `@id` property and used as the default
#'   by `.dispatch_over_collection()` when a per-call `.id` is not
#'   supplied (i.e., when an analysis function is called with `.id = NULL`).
#'   Mutate via [set_collection_id()].
#' @param .if_missing_var Character(1), one of `c("error", "skip")`.
#'   Default `"error"`. Stored on the returned collection's
#'   `@if_missing_var` property and used as the default by
#'   `.dispatch_over_collection()` when a per-call `.if_missing_var` is
#'   not supplied (i.e., when an analysis function is called with
#'   `.if_missing_var = NULL`). When `"skip"`, member surveys missing
#'   a requested variable are dropped from the dispatched result;
#'   when `"error"`, the dispatcher aborts. Mutate via
#'   [set_collection_if_missing_var()].
#'
#' @return A `survey_collection` object containing the supplied surveys.
#'
#' @examples
#' d1 <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   weights = wtssps,
#'   strata = vstrat,
#'   nest = TRUE
#' )
#' d2 <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   weights = wtssps,
#'   strata = vstrat,
#'   nest = TRUE
#' )
#'
#' # Explicit names
#' coll <- as_survey_collection("2020" = d1, "2024" = d2)
#' names(coll)
#'
#' # Bare-symbol auto-naming
#' coll2 <- as_survey_collection(d1, d2)
#' names(coll2)
#'
#' # Uniform grouping across members
#' coll3 <- as_survey_collection(d1, d2, group = vstrat)
#' names(survey_data(coll3[[1L]]))
#' @seealso [survey_collection], [add_survey()], [remove_survey()]
#' @family collections
#' @export
as_survey_collection <- function(
  ...,
  group,
  .id = ".survey",
  .if_missing_var = "error"
) {
  # Validate the new arguments before resolving anything else, so user-
  # facing errors fire early with the same error classes the S7 validator
  # would raise. Both helpers are pure and cheap; the S7 validator runs
  # them again defensively after construction.
  .validate_collection_id(.id, ".id")
  .validate_collection_if_missing_var(.if_missing_var, ".if_missing_var")

  quosures <- rlang::enquos(...)

  if (length(quosures) == 0L) {
    cli::cli_abort(
      c(
        "x" = "At least one survey must be supplied.",
        "v" = paste0(
          "Call with one or more {.cls survey_base} objects, e.g. ",
          "{.code as_survey_collection(wave1 = d1, wave2 = d2)}."
        )
      ),
      class = "surveycore_error_collection_empty"
    )
  }

  caller_names <- .resolve_caller_names(quosures)
  repair <- .repair_collection_names(caller_names)

  if (length(repair$mapping) > 0L) {
    .warn_duplicate_name_repair(repair$mapping)
  }

  surveys <- lapply(quosures, rlang::eval_tidy)
  names(surveys) <- repair$repaired

  # Resolve target @groups vector (Decision 4 / spec §IV.behavior.2).
  group_quo <- rlang::enquo(group)
  resolved <- .resolve_collection_groups(surveys, group_quo)
  surveys <- resolved$surveys
  target <- resolved$target

  survey_collection(
    surveys = surveys,
    groups = target,
    id = .id,
    if_missing_var = .if_missing_var
  )
}
