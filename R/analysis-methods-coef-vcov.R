# R/analysis-methods-coef-vcov.R
#
# S3 methods for extracting model-like summaries from survey_result objects:
#   coef.survey_result()   — named estimate vector
#   vcov.survey_result()   — named variance-covariance matrix (joint when
#                            stored at estimation, else NA off-diagonals)
#   SE()                   — new generic (masks survey::SE)
#   SE.default()           — default method for non-survey_result objects
#   SE.survey_result()     — named SE vector via sqrt(diag(vcov()))
#   confint.survey_result()— CI matrix using t-distribution + stored df
#
# Error/warning classes used (all in plans/error-messages.md):
#   surveycore_error_result_method_unsupported (SCR-1)
#   surveycore_error_invalid_conf_level        (SCR-2, reuses row 45a class)
#   surveycore_error_invalid_df                (SCR-3)
#   surveycore_error_parm_length_mismatch      (SCR-4)
#   surveycore_warning_vcov_incomplete         (SCR-W1)
#   surveycore_warning_parm_na                 (SCR-W3)
#   surveycore_warning_parm_unmatched          (SCR-W4)

# ── Internal helpers ──────────────────────────────────────────────────────────

# Check preconditions shared by all four methods (SCR-1).
# Applied in order: unsupported-class check, absent-attribute check,
# wide-format survey_corr check (Template 4), broom-rename check (Template 3).
# Returns the .survey_result attribute invisibly on success.
.check_result_preconditions <- function(
  object,
  fn_name,
  call = rlang::caller_env()
) {
  # Template 1: unsupported class (survey_t_test / survey_pairwise)
  if (
    inherits(object, "survey_t_test") || inherits(object, "survey_pairwise")
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} is not supported for ",
          "{.cls {class(object)[1L]}} objects."
        ),
        "i" = paste0(
          "These result types have dedicated columns ",
          "({.field estimate}, {.field se}, {.field t_stat}, ",
          "{.field df}, {.field p_value}). Access them directly."
        ),
        "v" = "Use {.code result$estimate}, {.code result$se}, etc."
      ),
      call = call,
      class = "surveycore_error_result_method_unsupported"
    )
  }

  # Template 4: wide-format survey_corr (before the generic absent-attr check)
  if (
    inherits(object, "survey_corr") &&
      is.null(attr(object, ".survey_result"))
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} is not supported for wide-format ",
          "{.cls survey_corr} objects."
        ),
        "i" = paste0(
          "Wide-format correlation results do not have an ",
          "{.code estimate_cols} mapping."
        ),
        "v" = paste0(
          "Use {.code format = \"long\"} in {.fn get_corr} before calling ",
          "{.fn {fn_name}}."
        )
      ),
      call = call,
      class = "surveycore_error_result_method_unsupported"
    )
  }

  sr <- attr(object, ".survey_result")

  # Template 2: absent attribute
  if (is.null(sr)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} requires a {.cls survey_result} built with ",
          "{.fn get_means}, {.fn get_totals}, or another supported ",
          "{.fn get_*} function."
        ),
        "i" = "The {.code .survey_result} metadata attribute is absent."
      ),
      call = call,
      class = "surveycore_error_result_method_unsupported"
    )
  }

  # Template 5: more than one estimate column. Every get_*() function sets
  # one, so only a hand-edited attribute reaches this guard.
  if (length(sr$estimate_cols) > 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} does not support a result with more than one ",
          "estimate column."
        ),
        "i" = paste0(
          "The {.code .survey_result} attribute names ",
          "{length(sr$estimate_cols)} estimate columns: ",
          "{.field {sr$estimate_cols}}."
        )
      ),
      call = call,
      class = "surveycore_error_result_method_unsupported"
    )
  }

  # Template 3: broom-renamed estimate column
  est_col <- sr$estimate_cols[[1L]]
  if (!est_col %in% names(object)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} cannot find estimate column {.field {est_col}} ",
          "in {.cls {class(object)[1L]}}."
        ),
        "i" = paste0(
          "Column was renamed by {.code name_style = \"broom\"}. ",
          "The original column name {.field {est_col}} is stored in ",
          "{.code attr(x, '.survey_result')$estimate_cols}."
        ),
        "v" = paste0(
          "Call {.fn coef} before applying {.code name_style = \"broom\"}, ",
          "or access the estimate directly."
        )
      ),
      call = call,
      class = "surveycore_error_result_method_unsupported"
    )
  }

  invisible(sr)
}


# Build coefficient names from a survey_result object.
# Returns a character vector of length nrow(object).
.build_coef_names <- function(object, sr) {
  meta <- attr(object, ".meta")
  statistic <- sr$statistic
  group_cols <- sr$group_cols

  has_groups <- length(group_cols) > 0L
  n_rows <- nrow(object)

  if (n_rows == 0L) {
    # nocov start
    # Defensive: coef.survey_result() returns early for zero-row objects before
    # calling .build_coef_names(), so this branch is unreachable via public API.
    return(character(0))
    # nocov end
  }

  # Build the row identifier (intra-row label) for each row
  row_id <- switch(
    statistic,
    "mean" = ,
    "total" = {
      # Variable name from .meta$x; "N" in no-variable mode. A categorical
      # get_totals() result carries a focal column named after the variable
      # and is named variable.level, as for get_freqs().
      x_names <- names(meta$x)
      if (is.null(x_names) || length(x_names) == 0L) {
        rep("N", n_rows)
      } else if (statistic == "total" && x_names[[1L]] %in% names(object)) {
        paste0(x_names[[1L]], ".", as.character(object[[x_names[[1L]]]]))
      } else {
        rep(x_names[[1L]], n_rows)
      }
    },
    "freq" = {
      # variable_name.level — from the focal column
      # In multi-var mode, names_to column is present; use it
      # In single-var mode, use first column not in group_cols
      x_names <- names(meta$x)
      if (
        length(x_names) == 1L &&
          x_names[[1L]] %in% names(object)
      ) {
        # Single-variable mode: focal col is the variable name
        focal_col <- as.character(object[[x_names[[1L]]]])
        paste0(x_names[[1L]], ".", focal_col)
      } else {
        # Multi-variable mode: names_to + values_to columns
        # names_to column: the non-group, non-pct columns
        non_estimate_cols <- setdiff(
          names(object),
          c(
            group_cols,
            sr$estimate_cols,
            "n",
            "se",
            "var",
            "cv",
            "ci_low",
            "ci_high",
            "moe",
            "deff"
          )
        )
        if (length(non_estimate_cols) >= 2L) {
          # names_to is first, values_to is second
          names_to_col <- as.character(object[[non_estimate_cols[[1L]]]])
          values_to_col <- as.character(object[[non_estimate_cols[[2L]]]])
          paste0(names_to_col, ".", values_to_col)
        } else if (length(non_estimate_cols) == 1L) {
          focal_col <- as.character(object[[non_estimate_cols[[1L]]]])
          paste0(non_estimate_cols[[1L]], ".", focal_col)
        } else {
          # Fallback: use row index
          as.character(seq_len(n_rows))
        }
      }
    },
    "quantile" = {
      # variable_name.quantile_label (e.g., "age.p25")
      x_name <- names(meta$x)[[1L]]
      quantile_col <- as.character(object[["quantile"]])
      paste0(x_name, ".", quantile_col)
    },
    "ratio" = {
      # numerator/denominator
      num_name <- meta$numerator$name
      den_name <- meta$denominator$name
      rep(paste0(num_name, "/", den_name), n_rows)
    },
    "corr" = {
      # var1.var2 from the factor columns
      v1 <- as.character(object[["var1"]])
      v2 <- as.character(object[["var2"]])
      paste0(v1, ".", v2)
    },
    "covariance" = {
      # var1.var2 from the factor columns
      v1 <- as.character(object[["var1"]])
      v2 <- as.character(object[["var2"]])
      paste0(v1, ".", v2)
    },
    "diffs" = {
      # "treatment_level - reference_level" from the treats column
      ref_level <- meta$treats$ref_level
      treats_col <- meta$treats$name
      treat_vals <- as.character(object[[treats_col]])
      paste0(treat_vals, " - ", ref_level)
    },
    {
      # Fallback: use row index
      as.character(seq_len(n_rows))
    }
  )

  # Prepend group label for grouped results
  if (has_groups) {
    # Build group label: colon-joined values from group columns
    group_vals <- do.call(
      paste,
      c(
        lapply(group_cols, function(gc) as.character(object[[gc]])),
        list(sep = ":")
      )
    )
    paste0(group_vals, ":", row_id)
  } else {
    row_id
  }
}


# ── SE generic ────────────────────────────────────────────────────────────────

#' Extract standard errors from a model or result object
#'
#' A generic function that extracts standard errors. For `survey_result` objects
#' (produced by `get_means()`, `get_totals()`, and other `get_*()` functions),
#' returns a named numeric vector matching `names(coef(object))`.
#'
#' @param object A model or result object.
#' @param ... Additional arguments passed to methods.
#'
#' @return A named numeric vector of standard errors. The exact structure
#'   depends on the method.
#'
#' @note When both `surveycore` and `survey` are loaded, `surveycore::SE`
#'   masks `survey::SE`. The `SE.default()` method handles most `survey`
#'   package objects (`svystat`, `svyby`) via `sqrt(diag(vcov(object, ...)))`.
#'   Exception: `SE.default` is NOT equivalent to `survey::SE.svyby` when
#'   `vartype = "cvpct"` was requested — in that case, qualify the call with
#'   `survey::SE()`.
#'
#' @export
#' @family analysis
SE <- function(object, ...) UseMethod("SE")


#' Default SE method: extracts from vcov diagonal
#'
#' Computes `sqrt(diag(vcov(object, ...)))`. Works for any object with a
#' `vcov()` method, including `lm`, `glm`, and `survey::svystat` objects.
#'
#' @param object An object with a `vcov()` method.
#' @param ... Forwarded to `vcov()`.
#'
#' @return A named numeric vector of standard errors.
#'
#' @note When `surveycore::SE` masks `survey::SE`, this default method covers
#'   `survey::svystat` objects but NOT `survey::svyby` with `vartype = "cvpct"`.
#'   Use `survey::SE()` explicitly in that case.
#'
#' @export
SE.default <- function(object, ...) sqrt(diag(stats::vcov(object, ...)))


# ── coef.survey_result() ─────────────────────────────────────────────────────

#' Extract coefficients from a survey result object
#'
#' Returns a named numeric vector of point estimates from a `survey_result`
#' object (produced by `get_means()`, `get_totals()`, `get_freqs()`,
#' `get_ratios()`, `get_quantiles()`, `get_corr()`, `get_covariance()`,
#' or `get_diffs()`).
#'
#' @param object A `survey_result` object from any supported `get_*()` function.
#' @param ... Unused. Reserved for future extensions.
#'
#' @return A named numeric vector. Names follow variable-major, group-secondary
#'   ordering matching `survey::coef.svyby()`. For grouped results, names are
#'   `"group_value:variable_name"` (e.g., `"A:y1"`, `"B:y1"`). For ungrouped
#'   results, names are the variable name (e.g., `"y1"`). See the spec for
#'   class-specific naming rules.
#'
#' @details
#' Not all `survey_result` subclasses support `coef()`. `survey_t_test` and
#' `survey_pairwise` objects throw `surveycore_error_result_method_unsupported`.
#' Wide-format `survey_corr` objects (from `get_corr(format = "wide")`) also
#' throw this error. For those objects, access columns directly (e.g.,
#' `result$estimate`, `result$se`).
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' result <- get_means(d, ridageyr, variance = "se")
#' coef(result)
#' @export
#' @method coef survey_result
coef.survey_result <- function(object, ...) {
  sr <- .check_result_preconditions(object, "coef")

  n_rows <- nrow(object)
  if (n_rows == 0L) {
    out <- numeric(0)
    names(out) <- character(0)
    return(out)
  }

  est_col <- sr$estimate_cols[[1L]]
  estimates <- as.numeric(object[[est_col]])
  nms <- .build_coef_names(object, sr)
  stats::setNames(estimates, nms)
}


# ── vcov.survey_result() ─────────────────────────────────────────────────────

#' Extract variance-covariance matrix from a survey result object
#'
#' Returns a named numeric matrix from a `survey_result` object: the
#' covariance matrix of the estimates in `coef(object)`, with the
#' per-estimate variances on the diagonal.
#'
#' @param object A `survey_result` object from any supported `get_*()` function.
#' @param ... Unused.
#'
#' @return A `p × p` numeric matrix with `rownames` and `colnames` equal to
#'   `names(coef(object))`.
#'
#' @details
#' For [get_freqs()], [get_totals()], [get_means()] and [get_ratios()] on a
#' Taylor or replicate design
#' (including a `survey_nonprob` design with replicate weights), the full
#' covariance matrix is computed when the result is built and stored with it.
#' It covers every pair of rows: two levels of one variable, the same level in
#' two groups, and rows on a filtered design. It is the same matrix
#' `survey::vcov()` returns for `survey::svymean()`, `survey::svytotal()`,
#' `survey::svyratio()` or `survey::svyby(covmat = TRUE)`. Two complementary proportions, for example,
#' have covariance `-var`. The stored matrix is read by name, so `vcov()` still
#' returns the right block after the result's rows are filtered or reordered,
#' and it does not need an `se` column.
#'
#' Every other result holds no joint covariance. `vcov()` then returns the
#' per-estimate variances (`se^2`) on the diagonal and `NA_real_` off it, and
#' emits `surveycore_warning_vcov_incomplete` when `p > 1`. These are results
#' from [get_quantiles()], [get_corr()], [get_covariance()] and [get_diffs()];
#' the four functions above on a two-phase design or on a `survey_nonprob`
#' design without replicate weights; and a stored matrix that no longer
#' matches the result's rows. When the
#' `se` column is absent as well, the matrix is all `NA_real_`, with no
#' warning.
#'
#' @examples
#' d_sex <- as_survey(
#'   transform(nhanes_2017, sex = factor(riagendr, 1:2, c("Male", "Female"))),
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' # Two complementary proportions: the covariance is -var
#' vcov(get_freqs(d_sex, sex))
#'
#' # Means by group: the groups share PSUs, so they covary
#' vcov(get_means(d_sex, ridageyr, group = sex))
#' @export
#' @method vcov survey_result
vcov.survey_result <- function(object, ...) {
  .check_result_preconditions(object, "vcov")

  nms <- names(stats::coef(object))
  p <- length(nms)

  if (p == 0L) {
    return(
      matrix(
        numeric(0),
        nrow = 0L,
        ncol = 0L,
        dimnames = list(character(0), character(0))
      )
    )
  }

  # Joint covariance stored at estimation time, read by name so a filtered
  # or reordered result gets its own block
  stored <- attr(object, ".vcov")
  if (
    !is.null(stored) &&
      !anyDuplicated(nms) &&
      all(nms %in% rownames(stored))
  ) {
    return(stored[nms, nms, drop = FALSE])
  }

  # Check if se column is present
  if (!"se" %in% names(object)) {
    # Return NA matrix — no warning
    mat <- matrix(NA_real_, nrow = p, ncol = p, dimnames = list(nms, nms))
    return(mat)
  }

  # Extract SE values and coerce NaN -> NA
  se_vals <- as.numeric(object[["se"]])
  se_vals[is.nan(se_vals)] <- NA_real_

  # Diagonal = se^2; off-diagonal = NA_real_ (no joint covariance available)
  mat <- matrix(NA_real_, nrow = p, ncol = p, dimnames = list(nms, nms))
  diag(mat) <- se_vals^2

  if (p > 1L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "Off-diagonal elements of {.fn vcov} are {.code NA_real_} for ",
          "this {.cls {class(object)[1L]}} result."
        ),
        "i" = paste0(
          "No joint covariance is stored for it; only the diagonal ",
          "variances are available."
        ),
        "i" = paste0(
          "Use {.code diag(vcov(result))} for the variances, or ",
          "{.code result$se} directly."
        )
      ),
      class = "surveycore_warning_vcov_incomplete"
    )
  }

  mat
}


# ── SE.survey_result() ───────────────────────────────────────────────────────

#' Extract standard errors from a survey result object
#'
#' Returns a named numeric vector of standard errors from a `survey_result`
#' object. Values are `sqrt(diag(vcov(object)))`, ensuring consistency between
#' `SE()` and `vcov()`.
#'
#' @param object A `survey_result` object from any supported `get_*()` function.
#' @param ... Unused.
#'
#' @return A named numeric vector. Names are identical to `names(coef(object))`.
#'   `NA` entries propagate from missing `se` column or `NA` in `se`.
#'
#' @note `vcov.survey_result()` emits `surveycore_warning_vcov_incomplete`
#'   when it has no joint covariance for a result with `p > 1`. This warning is
#'   suppressed inside `SE.survey_result()` because the off-diagonal structure
#'   is irrelevant when only standard errors are requested. Call
#'   `vcov(result)` directly to observe this warning.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' result <- get_means(d, ridageyr, variance = "se")
#' SE(result)
#' @export
SE.survey_result <- function(object, ...) {
  # Check here first, so an error names SE() and not vcov() (#501).
  .check_result_preconditions(object, "vcov")
  sqrt(diag(suppressWarnings(stats::vcov(object))))
}


# ── .confint_resolve_parm() ──────────────────────────────────────────────────
#
# Resolves a supplied `parm` to positions in `cf`, the coef() vector:
#   - character: matched by name. NA elements and names not in `cf` are
#     dropped, each with its own warning.
#   - logical: must have length(cf) elements; TRUE selects.
#   - anything else: coerced with as.integer().
# Returns an integer vector, which can be empty. A missing `parm` is
# resolved by the caller. `call` is the frame the abort names.
.confint_resolve_parm <- function(parm, cf, call = rlang::caller_env()) {
  if (is.logical(parm)) {
    p <- length(cf)
    if (length(parm) != p) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "A logical {.arg parm} must have the same length as ",
            "{.code coef(object)}."
          ),
          "i" = paste0(
            "{.arg parm} has length {length(parm)}; {.code coef(object)} has ",
            "length {p}."
          )
        ),
        call = call,
        class = "surveycore_error_parm_length_mismatch"
      )
    }
    return(which(parm))
  }
  if (!is.character(parm)) {
    # Numeric/integer
    return(as.integer(parm))
  }
  # Drop NA elements with warning
  if (any(is.na(parm))) {
    n_na <- sum(is.na(parm))
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg parm} contains {.val {n_na}} {.code NA} element(s)."
        ),
        "i" = "{.code NA} elements are dropped before parameter selection."
      ),
      class = "surveycore_warning_parm_na"
    )
    parm <- parm[!is.na(parm)]
  }
  # Match against names
  m <- match(parm, names(cf))
  if (any(is.na(m))) {
    unmatched <- parm[is.na(m)]
    n_unmatched <- length(unmatched)
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.arg parm} contains {.val {n_unmatched}} name(s) not found ",
          "in {.fn coef} output."
        ),
        "i" = "Unmatched names: {.val {unmatched}}.",
        "i" = paste0(
          "These parameters are dropped. Check {.code names(coef(result))} ",
          "for valid names."
        )
      ),
      class = "surveycore_warning_parm_unmatched"
    )
    m <- m[!is.na(m)]
  }
  m
}


# ── .confint_est_se() ────────────────────────────────────────────────────────
#
# The estimates and SEs at positions `parm_idx`, unnamed. They are the
# unrounded values stored when the result was built, read by coefficient
# name (#458, #499), so `decimals`, the `variance` columns shown and the row
# order do not change the interval. A result built before they were stored,
# or whose names do not identify its rows, uses the estimate column and SE().
.confint_est_se <- function(object, cf, sr, parm_idx) {
  sel_nms <- names(cf)[parm_idx]
  use_stored <- !is.null(sr$estimate) &&
    !is.null(sr$se) &&
    !anyDuplicated(names(cf)) &&
    !anyDuplicated(names(sr$estimate)) &&
    all(sel_nms %in% names(sr$estimate))
  if (use_stored) {
    return(list(
      est = unname(sr$estimate[sel_nms]),
      se = unname(sr$se[sel_nms])
    ))
  }
  list(
    est = unname(cf[parm_idx]),
    se = unname(suppressWarnings(SE(object))[parm_idx])
  )
}


# ── confint.survey_result() ──────────────────────────────────────────────────

#' Confidence intervals for survey result objects
#'
#' Computes confidence intervals for the parameters of a `survey_result` object
#' using the t-distribution with per-parameter degrees of freedom stored in
#' `attr(object, ".survey_result")$df`.
#'
#' @param object A `survey_result` object from any supported `get_*()` function.
#' @param parm A numeric, integer, or character vector selecting a subset of
#'   parameters, or missing (all parameters). Character `parm` is matched
#'   against `names(coef(object))`.
#' @param level Confidence level, strictly between 0 and 1. Default `0.95`.
#' @param ... Unused.
#'
#' @return A numeric matrix with two columns. Column names are
#'   `"2.5 %"` and `"97.5 %"` for `level = 0.95` (matching
#'   `stats::confint.default()` format). Rownames are
#'   `names(coef(object))[parm]`. Dimensions: `length(parm) × 2`.
#'
#' @details
#' For non-calibrated Taylor, replicate, and nonprob designs, `df = Inf` is
#' stored, so `qt(1 - (1 - level)/2, df = Inf)` equals `qnorm(...)` — a normal
#' approximation. For calibrated Taylor designs, per-cell finite df values are
#' used. Either way the stored df is the one behind the result's `ci_low` and
#' `ci_high` columns, so for `get_means()`, `get_totals()`, `get_freqs()`,
#' `get_ratios()` and `get_covariance()`, `confint(object, level = l)` returns
#' the same interval as those columns when the result was computed at
#' `conf_level = l`. This holds on a filtered (domain) design too.
#'
#' Three result types differ:
#'
#' - `get_diffs()` stores the residual df of the model, the design df minus
#'   the number of coefficients plus one, as [survey::svyglm()] counts it.
#'   The p-values and the `ci_low` and `ci_high` columns use the same df.
#' - `get_corr()` returns the Fisher-z interval,
#'   `tanh(atanh(r) +/- z * se / (1 - r^2))`, with `z` from the standard
#'   normal. It does not read the stored df.
#' - `get_quantiles()` returns the stored Woodruff interval, as `confint()`
#'   on a [survey::svyquantile()] result does. The interval cannot be rebuilt
#'   from the SE. With no `level`, `confint()` returns it at the `conf_level`
#'   of the call. Any other `level` raises
#'   `surveycore_error_confint_level_unavailable`: re-run `get_quantiles()`
#'   with that `conf_level`. A result built by a surveycore version that
#'   stored no interval gets the symmetric t interval on the SE, with
#'   `surveycore_warning_confint_no_stored_interval`.
#'
#' Each result stores the values `confint()` reads, unrounded and named by
#' coefficient: the estimate and SE, or for `get_quantiles()` the interval.
#' So `decimals`, the `variance` columns shown, and filtering or reordering
#' the rows do not change the interval. A `get_covariance()` or `get_diffs()`
#' result has no `se` column by default, and `confint()` still returns its
#' interval.
#'
#' When `SE(object)[i]` is `NA`, the corresponding CI row is `c(NA, NA)`.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' result <- get_means(d, ridageyr, variance = "se")
#' confint(result)
#' confint(result, level = 0.90)
#' @export
#' @method confint survey_result
confint.survey_result <- function(object, parm, level = 0.95, ...) {
  # ── 1. Validate level first ─────────────────────────────────────────────────
  # The length test comes first: the range tests need a single value.
  level_ok <- !isTRUE(is.na(level)) &&
    length(level) == 1L &&
    is.numeric(level) &&
    level > 0 &&
    level < 1
  if (!level_ok) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg level} must be a single number strictly between 0 and 1."
        ),
        "i" = "Got {.val {level}}."
      ),
      class = "surveycore_error_invalid_conf_level"
    )
  }

  # ── 2. Apply preconditions (via coef) ────────────────────────────────────
  # Check here first, so an error names confint() and not coef() (#501).
  .check_result_preconditions(object, "coef")
  cf <- stats::coef(object)
  sr <- attr(object, ".survey_result")
  df_vec <- sr$df # length p

  # A get_quantiles() result stores its Woodruff interval at one level. With
  # no `level`, return that interval; at another level there is none (#458).
  # A result built before #458 stores none: it keeps the t interval on the
  # SE that confint() gave then, with a warning.
  use_stored_ci <- identical(sr$statistic, "quantile") && !is.null(sr$ci)
  if (identical(sr$statistic, "quantile") && is.null(sr$ci)) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "This {.fn get_quantiles} result stores no Woodruff interval, so ",
          "{.fn confint} returns a symmetric interval on the SE."
        ),
        "i" = paste0(
          "The result was built by a surveycore version before the stored ",
          "interval was added. Its {.field ci_low} and {.field ci_high} ",
          "columns can differ."
        ),
        "v" = "Re-run {.fn get_quantiles} to get the Woodruff interval."
      ),
      class = "surveycore_warning_confint_no_stored_interval"
    )
  }
  if (use_stored_ci) {
    stored <- sr$conf_level
    if (missing(level)) {
      level <- stored
    }
    if (!isTRUE(all.equal(level, stored))) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.fn confint} cannot compute a Woodruff interval at ",
            "{.arg level} {.val {level}}."
          ),
          "i" = paste0(
            "A {.fn get_quantiles} result stores the interval at its ",
            "{.arg conf_level}, {.val {stored}}."
          ),
          "v" = paste0(
            "Call {.code confint(result)} with no {.arg level}, or re-run ",
            "{.fn get_quantiles} with {.code conf_level = {level}}."
          )
        ),
        class = "surveycore_error_confint_level_unavailable"
      )
    }
  }

  # Column names matching stats::confint.default() format
  a <- (1 - level) / 2
  pct_lo <- paste0(format(100 * a, trim = TRUE), " %")
  pct_hi <- paste0(format(100 * (1 - a), trim = TRUE), " %")
  col_nms <- c(pct_lo, pct_hi)

  # ── 3. Resolve parm ────────────────────────────────────────────────────────
  parm_idx <- if (missing(parm)) {
    seq_along(cf)
  } else {
    .confint_resolve_parm(parm, cf)
  }
  if (length(parm_idx) == 0L) {
    return(matrix(
      numeric(0),
      nrow = 0L,
      ncol = 2L,
      dimnames = list(character(0), col_nms)
    ))
  }

  # ── 4. Intervals that are not a t interval on the SE (#458) ──────────────
  # get_quantiles(): the stored Woodruff interval, as confint() on a
  # svyquantile() result returns. get_corr(): the Fisher-z interval the
  # ci_low / ci_high columns use. Neither reads the stored df.
  # Both are read by coefficient name, so a filtered or reordered result
  # gets its own rows.
  if (use_stored_ci) {
    m <- match(names(cf)[parm_idx], rownames(sr$ci))
    return(matrix(
      c(sr$ci[m, 1L], sr$ci[m, 2L]),
      nrow = length(parm_idx),
      ncol = 2L,
      dimnames = list(names(cf)[parm_idx], col_nms)
    ))
  }
  sel_nms <- names(cf)[parm_idx]
  est_se <- .confint_est_se(object, cf, sr, parm_idx)
  est_vals <- est_se$est
  se_vals <- est_se$se

  if (identical(sr$statistic, "corr")) {
    ci <- .corr_fisher_interval(est_vals, se_vals, level)
    return(matrix(
      c(ci$ci_low, ci$ci_high),
      nrow = length(parm_idx),
      ncol = 2L,
      dimnames = list(names(cf)[parm_idx], col_nms)
    ))
  }

  # ── 5. Validate df for each resolved parm position ───────────────────────
  for (i in parm_idx) {
    dfi <- df_vec[i]
    if (is.na(dfi) || (is.finite(dfi) && dfi <= 0)) {
      cli::cli_abort(
        c(
          "x" = "Design degrees of freedom must be positive (got {.val {dfi}}).",
          "i" = paste0(
            "The {.code .survey_result} attribute was constructed with ",
            "{.code df = {dfi}}."
          ),
          "v" = "Ensure the survey design has at least one degree of freedom."
        ),
        class = "surveycore_error_invalid_df"
      )
    }
  }

  # ── 6. Compute CI bounds ─────────────────────────────────────────────────
  t_crit <- stats::qt(1 - a, df = df_vec[parm_idx])
  matrix(
    c(est_vals - t_crit * se_vals, est_vals + t_crit * se_vals),
    nrow = length(parm_idx),
    ncol = 2L,
    dimnames = list(sel_nms, col_nms)
  )
}
