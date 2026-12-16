# R/core-validators.R
#
# Layer 2 validator helpers for the surveycore package.
#
# These functions are called by constructors (Layer 3) and update_design()
# to validate input BEFORE creating S7 objects. All return invisible(TRUE)
# on success; call cli_abort() or cli_warn() on failure.
#
# The 3-layer validator architecture (per phase-0-implementation-plan-v2.md):
#   Layer 1 — S7 class validators    (R/core-classes.R)
#   Layer 2 — these helpers          (R/core-validators.R)  <-- this file
#   Layer 3 — constructor validation (R/core-constructors.R)
#
# No logic from one layer is duplicated in another. Where Layer 1 needs a
# Layer 2 rule, it calls the helper here (the row-count guards, issue #248).
# Error classes match plans/error-messages.md exactly.
# All functions are internal (not exported), prefixed with `.`.

#' Internal Validator Helpers
#'
#' Layer 2 reusable validation helpers called by constructors and
#' `update_design()` to validate input before creating S7 objects.
#' Return `invisible(TRUE)` on success; call [cli::cli_abort()] or
#' [cli::cli_warn()] on failure.
#'
#' @noRd
NULL


# ── .validate_data_frame ──────────────────────────────────────────────────────

# Validates the `data` argument shared by as_survey(), as_survey_replicate(),
# and
# as_survey_nonprob() (Layer 3, errors 1–4 from error-messages.md).
# Returns invisible(TRUE) on success; calls cli_abort()/cli_warn() otherwise.
#' @noRd
.validate_data_frame <- function(data, call = rlang::caller_call()) {
  # Error 1: data must be a data frame
  if (!is.data.frame(data)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg data} must be a data frame, not ",
          "{.cls {class(data)[[1L]]}}"
        )
      ),
      class = "surveycore_error_not_data_frame",
      call = call
    )
  }

  # Error 2: data must have at least one row
  .validate_not_empty(data, call = call)

  # Error 3: column names must be unique
  if (anyDuplicated(names(data)) > 0L) {
    dupes <- unique(names(data)[duplicated(names(data))])
    cli::cli_abort(
      c(
        "x" = paste0(
          "Column names in {.arg data} must be unique. ",
          "Duplicates: {.field {dupes}}"
        )
      ),
      class = "surveycore_error_duplicate_names",
      call = call
    )
  }

  # Error 4: single-row data cannot support variance estimation
  .validate_not_single_row(data, call = call)

  invisible(TRUE)
}


# ── Row-count guards ──────────────────────────────────────────────────────────

# The two row-count rules, shared by .validate_data_frame() (Layer 2, before
# construction) and the four design-class validators in R/core-classes.R
# (Layer 1, on construction and on every `@data <-` write). One rule, one
# implementation (issue #248). They stay two functions, not one, so that
# .validate_data_frame() keeps its order: 0 rows, then duplicate names, then
# 1 row. The class validators pass `call = NULL`.
#' @noRd
.validate_not_empty <- function(data, call = rlang::caller_call()) {
  if (nrow(data) == 0L) {
    cli::cli_abort(
      c("x" = "{.arg data} must have at least one row"),
      class = "surveycore_error_empty_data",
      call = call
    )
  }
  invisible(TRUE)
}

#' @noRd
.validate_not_single_row <- function(data, call = rlang::caller_call()) {
  if (nrow(data) == 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg data} has only 1 row. A survey design requires ",
          "at least 2 observations."
        )
      ),
      class = "surveycore_error_single_row",
      call = call
    )
  }
  invisible(TRUE)
}


# ── Missing main weights (issue #413) ─────────────────────────────────────────

# Refuses a missing value (NA or NaN, so is.na()) in the main weight column.
# Two callers: .apply_na_weights() below, when na_weights = "fail", and
# .check_unsupported_class() in R/analysis-helpers.R, for a design that holds a
# missing weight because it was saved before issue #413 or written to after
# construction. `col_label` is the column the user named: as_survey() passes
# its probs column when it derived the weights from it. A missing, absent or
# non-numeric column is left to the checks that own those cases.
#' @noRd
.validate_weights_not_na <- function(
  data,
  weights_var,
  col_label = weights_var,
  call = rlang::caller_env()
) {
  if (is.null(weights_var) || !weights_var %in% names(data)) {
    return(invisible(TRUE))
  }
  wt_col <- data[[weights_var]]
  if (!is.numeric(wt_col)) {
    return(invisible(TRUE))
  }
  n_na <- sum(is.na(wt_col))
  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Column {.field {col_label}} has {n_na} missing ",
          "weight{?s} ({.code NA} or {.code NaN})."
        ),
        "i" = "Every row of a survey design needs a weight.",
        "v" = paste0(
          "Remove those rows, or build the design with ",
          "{.code na_weights = \"warn\"} to drop them."
        )
      ),
      class = "surveycore_error_na_weights",
      call = call
    )
  }
  invisible(TRUE)
}

# Applies the `na_weights` argument of as_survey(), as_survey_replicate() and
# as_survey_nonprob(), and returns `data`. The rule copies the `na_weights`
# argument of survey::svydesign() (survey 4.5): "fail" refuses a missing
# weight, "warn" drops those rows with a warning, "allow" drops them with no
# condition. A column with no non-missing value is returned unchanged, so
# .validate_weights() raises surveycore_error_weights_all_zero for it in every
# mode. After a drop the frame can hold one row, which is refused as at entry.
#' @noRd
.apply_na_weights <- function(
  data,
  weights_var,
  na_weights,
  col_label = weights_var,
  call = rlang::caller_env()
) {
  wt_col <- data[[weights_var]]
  if (!is.numeric(wt_col)) {
    return(data)
  }
  missing_wt <- is.na(wt_col)
  n_na <- sum(missing_wt)
  if (n_na == 0L || n_na == length(wt_col)) {
    return(data)
  }
  if (identical(na_weights, "fail")) {
    .validate_weights_not_na(data, weights_var, col_label, call = call)
  }
  if (identical(na_weights, "warn")) {
    n_kept <- length(wt_col) - n_na
    cli::cli_warn(
      c(
        "!" = paste0(
          "Dropped {n_na} row{?s} with a missing weight in column ",
          "{.field {col_label}}."
        ),
        "i" = "The design keeps the other {n_kept} row{?s}."
      ),
      class = "surveycore_warning_na_weights_dropped",
      call = call
    )
  }
  data <- .drop_rows_keep_attributes(data, !missing_wt)
  .validate_not_single_row(data, call = call)
  data
}

# Returns data[keep, ] with every column attribute kept. `[.data.frame` drops
# a plain column's attributes, such as `label` and `labels`, and the
# constructors read those after this point to build the metadata. A tibble
# keeps them already, and the frame's own attributes survive in both cases.
#' @noRd
.drop_rows_keep_attributes <- function(data, keep) {
  out <- data[keep, , drop = FALSE]
  skip <- c("names", "dim", "dimnames")
  for (nm in names(data)) {
    old <- attributes(data[[nm]])
    lost <- setdiff(names(old), c(skip, names(attributes(out[[nm]]))))
    for (a in lost) {
      attr(out[[nm]], a) <- old[[a]]
    }
  }
  out
}


# ── .validate_weights ─────────────────────────────────────────────────────────

# Validates that `weights_var` column exists in `data`, is numeric, and has
# all non-NA values strictly positive (with the all-zero/all-missing case
# caught first for a more actionable error).
#
# Stricter than the survey_nonprob class validator on purpose. That validator
# accepts a zero weight (it refuses negatives and an all-zero column) because
# surveywts's adjust_nonresponse() writes zero nonrespondent weights into
# `@data` after construction. Every constructor, as_survey_nonprob() included,
# stays strict here so that zeros never come from input data. Recorded in
# archive/nonprob-zero-weights/ (#80) and plans/error-messages.md rows 33 and
# 101; confirmed as intended in issue #248.
#' @noRd
.validate_weights <- function(weights_var, data, call = rlang::caller_env()) {
  # Existence check
  if (!weights_var %in% names(data)) {
    cli::cli_abort(
      c(
        "x" = "Weight column {.field {weights_var}} not found in {.arg data}.",
        "i" = "Available columns: {.field {names(data)}}."
      ),
      call = call,
      class = "surveycore_error_design_var_missing"
    )
  }

  wt_col <- data[[weights_var]]

  # Numeric check
  if (!is.numeric(wt_col)) {
    cli::cli_abort(
      c(
        "x" = "Weight column {.field {weights_var}} must be numeric.",
        "i" = "Got {.cls {class(wt_col)}}.",
        "v" = "Convert with {.code as.numeric({.field {weights_var}})}."
      ),
      call = call,
      class = "surveycore_error_weights_not_numeric"
    )
  }

  # All zero or all missing → no valid weights at all
  non_na <- wt_col[!is.na(wt_col)]
  if (length(non_na) == 0L || all(non_na == 0)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "All values in weight column {.field {weights_var}} ",
          "are zero or missing."
        ),
        "i" = "No valid (non-NA, positive) weights found.",
        "v" = paste0(
          "Check {.field {weights_var}} for data issues or ",
          "supply a different column."
        )
      ),
      call = call,
      class = "surveycore_error_weights_all_zero"
    )
  }

  # Non-positive check (some bad weights mixed with good ones)
  n_bad <- sum(non_na <= 0)
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Weight column {.field {weights_var}} has ",
          "{n_bad} non-positive value(s)."
        ),
        "i" = "All non-NA weights must be strictly greater than 0.",
        "v" = paste0(
          "Remove or replace rows where {.field {weights_var}} ",
          "is 0 or negative."
        )
      ),
      call = call,
      class = "surveycore_error_weights_nonpositive"
    )
  }

  # Inf check (#402). -Inf was refused above as non-positive.
  .validate_weights_finite(weights_var, wt_col, call = call)

  invisible(TRUE)
}


# ── .validate_design_vars ─────────────────────────────────────────────────────

# Validates that all column names in `vars` exist in `data` and are atomic
# (not list-columns). Pass `vars = NULL` or `vars = character(0)` to no-op.
#' @noRd
.validate_design_vars <- function(vars, data) {
  if (is.null(vars) || length(vars) == 0L) {
    return(invisible(TRUE))
  }

  # Existence check
  missing_vars <- setdiff(vars, names(data))
  if (length(missing_vars) > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Design variable(s) not found in {.arg data}: ",
          "{.field {missing_vars}}."
        )
      ),
      class = "surveycore_error_design_var_missing"
    )
  }

  # Atomic check (not list-columns)
  for (v in vars) {
    if (!is.atomic(data[[v]])) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "Design variable {.field {v}} is a list-column. ",
            "Design variables must be atomic vectors."
          )
        ),
        class = "surveycore_error_design_var_list"
      )
    }
  }

  invisible(TRUE)
}


# ── .validate_fpc ─────────────────────────────────────────────────────────────

# Validates that `fpc_var` column exists in `data` and contains no NA values.
# Pass `fpc_var = NULL` to no-op.
#' @noRd
.validate_fpc <- function(fpc_var, data, call = rlang::caller_env()) {
  if (is.null(fpc_var)) {
    return(invisible(TRUE))
  }

  # Existence check
  if (!fpc_var %in% names(data)) {
    cli::cli_abort(
      c(
        "x" = "FPC column {.field {fpc_var}} not found in {.arg data}.",
        "i" = "Available columns: {.field {names(data)}}."
      ),
      call = call,
      class = "surveycore_error_design_var_missing"
    )
  }

  fpc_col <- data[[fpc_var]]
  n_na <- sum(is.na(fpc_col))

  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc} column {.field {fpc_var}} contains {n_na} ",
          "NA value(s). FPC must be fully observed."
        ),
        "v" = paste0(
          "Remove rows with missing FPC or set {.arg fpc = NULL} to ",
          "omit the correction."
        )
      ),
      call = call,
      class = "surveycore_error_fpc_na"
    )
  }

  invisible(TRUE)
}


# ── .validate_ids_strata_not_na ───────────────────────────────────────────────

# Refuses a missing value in any `ids` stage column or in the `strata` column,
# as survey::svydesign() does ("missing values in `id'", "missing values in
# `strata'"). Issues #514 and #516. as_survey() (Layer 3) and the
# survey_taylor validator (Layer 1) call it. A column not in `data` is left to
# the existence checks that own that case.
#' @noRd
.validate_ids_strata_not_na <- function(
  ids_vars,
  strata_var,
  data,
  call = rlang::caller_env()
) {
  for (ids_var in ids_vars) {
    if (!ids_var %in% names(data)) {
      next
    }
    n_na <- sum(is.na(data[[ids_var]]))
    if (n_na > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg ids} column {.field {ids_var}} has {n_na} {.code NA} ",
            "value{?s}."
          ),
          "i" = "Every row needs a cluster at every sampling stage.",
          "v" = paste0(
            "Remove or replace the rows where {.field {ids_var}} is ",
            "{.code NA}."
          )
        ),
        class = "surveycore_error_ids_na",
        call = call
      )
    }
  }

  if (!is.null(strata_var) && strata_var %in% names(data)) {
    n_na <- sum(is.na(data[[strata_var]]))
    if (n_na > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg strata} column {.field {strata_var}} has {n_na} ",
            "{.code NA} value{?s}."
          ),
          "i" = "Every row needs a stratum.",
          "v" = paste0(
            "Remove or replace the rows where {.field {strata_var}} is ",
            "{.code NA}."
          )
        ),
        class = "surveycore_error_strata_na",
        call = call
      )
    }
  }

  invisible(TRUE)
}


# ── .validate_design_col_numeric ──────────────────────────────────────────────

# Refuses a design column that is not numeric, before any arithmetic reads it
# (issue #522). `arg` is the argument that named the column, for the message.
# as_survey() calls it for `probs` and `fpc`, with the classes
# surveycore_error_probs_not_numeric and surveycore_error_fpc_not_numeric.
#' @noRd
.validate_design_col_numeric <- function(
  vars,
  arg,
  class,
  data,
  call = rlang::caller_env()
) {
  for (v in vars) {
    col <- data[[v]]
    if (!is.numeric(col)) {
      cli::cli_abort(
        c(
          "x" = "{.arg {arg}} column {.field {v}} must be numeric.",
          "i" = "Got {.cls {class(col)}}.",
          "v" = "Convert {.field {v}} to a numeric column."
        ),
        class = class,
        call = call
      )
    }
  }
  invisible(TRUE)
}


# ── .validate_repweights ──────────────────────────────────────────────────────

# Validates that all columns in `repweights_vars` exist in `data` and are
# numeric. Pass `repweights_vars = NULL` or `repweights_vars = character(0)`
# to no-op.
#' @noRd
.validate_repweights <- function(
  repweights_vars,
  data,
  call = rlang::caller_env()
) {
  if (is.null(repweights_vars) || length(repweights_vars) == 0L) {
    return(invisible(TRUE))
  }

  # Existence check
  missing_vars <- setdiff(repweights_vars, names(data))
  if (length(missing_vars) > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Replicate weight column(s) not found in {.arg data}: ",
          "{.field {missing_vars}}."
        )
      ),
      call = call,
      class = "surveycore_error_design_var_missing"
    )
  }

  # Numeric check — collect ALL non-numeric columns before aborting
  # (consistent with .validate_design_vars() which collects all missing vars)
  not_numeric <- repweights_vars[
    !vapply(
      repweights_vars,
      function(rw) is.numeric(data[[rw]]),
      logical(1L)
    )
  ]
  if (length(not_numeric) > 0L) {
    bad_classes <- vapply(
      not_numeric,
      function(rw) class(data[[rw]])[[1L]],
      character(1L)
    )
    cli::cli_abort(
      c(
        "x" = paste0(
          "{length(not_numeric)} replicate weight column(s) are not numeric: ",
          "{.field {not_numeric}}."
        ),
        "i" = "Classes: {.cls {bad_classes}}."
      ),
      call = call,
      class = "surveycore_error_repweights_not_numeric"
    )
  }

  invisible(TRUE)
}


# ── .validate_psu_strata ──────────────────────────────────────────────────────

# Refuses a first-stage PSU id that appears in more than one stratum when
# nest = FALSE, as survey::svydesign() does ("Clusters not nested in strata at
# top level; you may want nest=TRUE."). Issue #518; until then this was the
# warning surveycore_warning_psu_multi_strata. as_survey() (Layer 3) and the
# survey_taylor validator (Layer 1) call it. No-op with no ids, no strata, or
# nest = TRUE, and for a column not in `data`.
#' @noRd
.validate_psu_strata <- function(
  ids,
  strata,
  nest,
  data,
  call = rlang::caller_env()
) {
  if (
    length(ids) == 0L ||
      is.null(strata) ||
      isTRUE(nest) ||
      !all(c(ids[[1L]], strata) %in% names(data))
  ) {
    return(invisible(TRUE))
  }

  psu_col <- as.character(data[[ids[[1L]]]])
  strata_col <- as.character(data[[strata]])

  psu_n_strata <- tapply(strata_col, psu_col, function(s) length(unique(s)))
  multi_strata_psus <- names(psu_n_strata)[psu_n_strata > 1L]

  if (length(multi_strata_psus) > 0L) {
    n_multi <- length(multi_strata_psus)
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.field {ids[[1L]]}} has {n_multi} PSU{?s} in more than one ",
          "stratum: {.val {utils::head(multi_strata_psus, 5L)}}."
        ),
        "i" = paste0(
          "With {.code nest = FALSE}, a PSU id names one cluster in the ",
          "whole design, so it must sit in one stratum."
        ),
        "v" = "Set {.code nest = TRUE} if PSU ids restart within each stratum."
      ),
      class = "surveycore_error_psu_multi_strata",
      call = call
    )
  }

  invisible(TRUE)
}


# ── .validate_rscales ─────────────────────────────────────────────────────────

# Validates that `rscales` has exactly `n_rep` elements, matching the number
# of replicate weight columns. Pass `rscales = NULL` to no-op.
#' @noRd
.validate_rscales <- function(rscales, n_rep, call = rlang::caller_env()) {
  if (is.null(rscales)) {
    return(invisible(TRUE))
  }

  if (length(rscales) != n_rep) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Length of {.arg rscales} ({length(rscales)}) must equal ",
          "number of replicate weights ({n_rep})."
        )
      ),
      call = call,
      class = "surveycore_error_rscales_length"
    )
  }

  # Check for non-numeric, NA, or negative values.
  n_na <- sum(is.na(rscales))
  n_neg <- sum(rscales[!is.na(rscales)] < 0)
  if (!is.numeric(rscales) || n_na > 0L || n_neg > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg rscales} must be a non-negative numeric vector ",
          "with no NA values."
        ),
        "i" = paste0(
          "Got {n_na} NA value(s) and/or {n_neg} negative value(s)."
        ),
        "v" = paste0(
          "Supply a numeric vector of length {n_rep} with ",
          "all values >= 0."
        )
      ),
      call = call,
      class = "surveycore_error_rscales_na"
    )
  }

  invisible(TRUE)
}


# ── .update_design_var_names ──────────────────────────────────────────────────

# Updates design variable name references in a `@variables` list according to
# `rename_map`. Returns the updated list. Intended for use by rename methods,
# which reconstruct the survey object atomically (new data + new variables in
# a single constructor call) to avoid intermediate S7 validator failures.
#
# `variables`:  the `@variables` list from a survey design object.
# `rename_map`: named character vector where names are old column names and
#               values are the corresponding new names
#               (e.g., c(old_wt = "weight")).
#' @noRd
.update_design_var_names <- function(variables, rename_map) {
  vars <- variables

  # Update scalar design variables (weights, strata, fpc)
  for (slot in c("weights", "strata", "fpc")) {
    if (!is.null(vars[[slot]]) && vars[[slot]] %in% names(rename_map)) {
      vars[[slot]] <- rename_map[[vars[[slot]]]]
    }
  }

  # Update ids (character vector, may have multiple stages)
  if (!is.null(vars$ids)) {
    matched <- vars$ids %in% names(rename_map)
    vars$ids[matched] <- rename_map[vars$ids[matched]]
  }

  # Update replicate weight column names (survey_replicate only)
  if (!is.null(vars$repweights)) {
    matched <- vars$repweights %in% names(rename_map)
    vars$repweights[matched] <- rename_map[vars$repweights[matched]]
  }

  vars
}


# ── .rename_metadata_keys ─────────────────────────────────────────────────────

# Renames keys (variable names) in all metadata list properties to stay in
# sync after a column rename. Called alongside .update_design_var_names().
#
# `rename_map`: same named character vector as .update_design_var_names().
#' @noRd
.rename_metadata_keys <- function(metadata, rename_map) {
  # Renames matched keys in a named list; leaves others unchanged.
  .rename_list_keys <- function(lst, map) {
    if (length(lst) == 0L || is.null(names(lst))) {
      return(lst)
    }
    matched <- names(lst) %in% names(map)
    names(lst)[matched] <- map[names(lst)[matched]]
    lst
  }

  metadata@variable_labels <- .rename_list_keys(
    metadata@variable_labels,
    rename_map
  )
  metadata@value_labels <- .rename_list_keys(metadata@value_labels, rename_map)
  metadata@question_prefaces <- .rename_list_keys(
    metadata@question_prefaces,
    rename_map
  )
  metadata@notes <- .rename_list_keys(metadata@notes, rename_map)
  metadata@var_extra <- .rename_list_keys(metadata@var_extra, rename_map)
  metadata@sata <- .rename_list_keys(metadata@sata, rename_map)
  metadata@transformations <- .rename_list_keys(
    metadata@transformations,
    rename_map
  )

  metadata
}


# ── .delete_metadata_col ──────────────────────────────────────────────────────

# Deletes per-column metadata for `col` from every @metadata slot.
# Used by surveytidy's select() when a column is dropped from a survey design.
# Leaves @metadata@weighting_history untouched — that slot is design-level, not
# per-column.
#
# `design`: a survey_base subclass object.
# `col`:    character(1) — the column name to purge from all metadata slots.
#' @noRd
.delete_metadata_col <- function(design, col) {
  md <- design@metadata
  md@variable_labels[[col]] <- NULL
  md@value_labels[[col]] <- NULL
  md@question_prefaces[[col]] <- NULL
  md@notes[[col]] <- NULL
  md@var_extra[[col]] <- NULL
  md@transformations[[col]] <- NULL
  design@metadata <- md
  design
}
