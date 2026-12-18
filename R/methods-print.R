# R/methods-print.R
#
# Print and summary S7 methods for survey design objects.
#
# All methods use S7::method() registration — NOT S3 syntax.
# S3 method naming (print.survey_taylor <- ...) is silently ignored
# for S7 objects and must never be used here.
#
# Classes defined in R/core-classes.R:
#   survey_taylor   — Taylor series linearization design
#   survey_replicate — Replicate weights design
#   survey_twophase — Two-phase sampling design
#
# See plans/surveycore-phase0-formal-specification.md Section VIII for
# the full output format specification.

# ── Internal helpers ────────────────────────────────────────────────────────

# Return the subset of @data to display, converted to tibble for printing.
# Respects @variables$visible_vars, which surveytidy's select() sets and a
# direct `@variables` assignment can also set (issue #234). NULL (the
# surveycore default) → all columns shown. `full = TRUE` shows every column
# whatever visible_vars holds, as the hidden-variable note promises.
#' @noRd
.data_for_print <- function(x, full = FALSE) {
  visible <- x@variables[["visible_vars"]]
  data <- if (!is.null(visible) && !full) {
    x@data[, visible, drop = FALSE]
  } else {
    x@data
  }
  tibble::as_tibble(data)
}

# Print a note about design variables that are not in data_shown. Fires
# whenever visible_vars hides a design variable and `full` is FALSE.
#' @noRd
.print_hidden_note <- function(design_vars, data_shown) {
  hidden <- setdiff(design_vars, names(data_shown))
  if (length(hidden) > 0L) {
    cli::cli_text("")
    cli::cli_bullets(c(
      "i" = "Design variables preserved but hidden: {.field {hidden}}.",
      "i" = "Use {.code print(x, full = TRUE)} to show all variables."
    ))
  }
  invisible(NULL)
}

# Format weight distribution as bulleted list lines.
#' @noRd
.print_weight_distribution <- function(wts) {
  wt_min <- round(min(wts, na.rm = TRUE), 2L)
  wt_max <- round(max(wts, na.rm = TRUE), 2L)
  wt_mean <- round(mean(wts, na.rm = TRUE), 2L)
  wt_cv <- if (length(wts[!is.na(wts)]) > 1L) {
    round(stats::sd(wts, na.rm = TRUE) / mean(wts, na.rm = TRUE), 3L)
  } else {
    NA_real_
  }
  cli::cli_bullets(c(
    "*" = "Range: {.val {wt_min}} \u2013 {.val {wt_max}}",
    "*" = "Mean: {.val {wt_mean}}",
    "*" = "CV: {.val {wt_cv}}"
  ))
}

# Prepare one user-supplied dataset-metadata value for display (spec X.5).
# Replaces each newline, carriage return, and tab with a single space, then
# truncates values longer than 60 characters to 57 characters plus "...".
# Shared by .dataset_display_name() and .print_dataset_block(), which apply
# the same rules to every name-bearing line.
#' @noRd
.sanitize_dataset_value <- function(value) {
  out <- gsub("[\n\r\t]", " ", value)
  if (nchar(out) > 60L) {
    out <- paste0(substr(out, 1L, 57L), "...")
  }
  out
}

# Header display name for the "Dataset:" line: data_name when set, else
# survey_name, else NULL (no line). Reads through the guarded reader, so an
# object restored from a pre-1.2.0 file returns NULL.
# @param metadata A survey_metadata object.
# @return A character(1) ready for display, or NULL.
#' @noRd
.dataset_display_name <- function(metadata) {
  dm <- .dataset_metadata_or_empty(metadata)
  name <- dm[["data_name"]]
  if (is.null(name)) {
    name <- dm[["survey_name"]]
  }
  if (is.null(name)) {
    return(NULL)
  }
  .sanitize_dataset_value(name)
}

# Print the dataset block of the Metadata section (spec X.2): Survey:,
# Vendor:, and Field dates:, in that order, each value passed to cli as a
# data variable. Prints nothing when no dataset metadata is stored.
# @param metadata A survey_metadata object.
# @param header_name The value .dataset_display_name() printed, or NULL. The
#   Survey: line is suppressed when the header already showed that string.
# @return invisible(NULL)
#' @noRd
.print_dataset_block <- function(metadata, header_name) {
  dm <- .dataset_metadata_or_empty(metadata)
  if (length(dm) == 0L) {
    return(invisible(NULL))
  }

  survey_name <- dm[["survey_name"]]
  data_name <- dm[["data_name"]]

  # The header prints data_name whenever it is set, so Survey: adds a line
  # only when a distinct survey_name exists. One string never appears twice.
  show_survey <- !is.null(survey_name) &&
    !is.null(data_name) &&
    !is.null(header_name) &&
    !identical(survey_name, data_name)
  if (show_survey) {
    survey_text <- .sanitize_dataset_value(survey_name)
    cli::cli_text("Survey: {survey_text}")
  }

  vendor <- dm[["vendor"]]
  if (!is.null(vendor)) {
    vendor_text <- .sanitize_dataset_value(vendor)
    cli::cli_text("Vendor: {vendor_text}")
  }

  field_start <- dm[["field_start"]]
  field_end <- dm[["field_end"]]
  field_period <- dm[["field_period"]]
  period_text <- if (!is.null(field_period)) {
    .sanitize_dataset_value(field_period)
  } else {
    NULL
  }

  dates_text <- NULL
  if (!is.null(field_start) || !is.null(field_end)) {
    # A missing half of the range shows as "?", so a one-sided range stays
    # readable and the gap is visible.
    start_text <- if (!is.null(field_start)) format(field_start) else "?"
    end_text <- if (!is.null(field_end)) format(field_end) else "?"
    dates_text <- paste0(start_text, " to ", end_text)
    if (!is.null(period_text)) {
      dates_text <- paste0(dates_text, " (", period_text, ")")
    }
  } else if (!is.null(period_text)) {
    dates_text <- period_text
  }

  if (!is.null(dates_text)) {
    cli::cli_text("Field dates: {dates_text}")
  }

  invisible(NULL)
}

# Print a domain membership line when SURVEYCORE_DOMAIN_COL is present in @data.
# For survey_twophase, uses Phase 2 row counts to match what analysis computes.
# Does nothing when the column is absent (no filter applied via surveytidy).
# @param x Any survey_base subclass.
# @return invisible(NULL)
# @noRd
.print_domain_info <- function(x) {
  if (!SURVEYCORE_DOMAIN_COL %in% names(x@data)) {
    return(invisible(NULL))
  }

  if (S7::S7_inherits(x, survey_twophase)) {
    ph2_mask <- x@data[[x@variables$subset]]
    n_domain <- sum(x@data[[SURVEYCORE_DOMAIN_COL]][ph2_mask], na.rm = TRUE)
    n_total <- sum(ph2_mask, na.rm = TRUE)
    cli::cli_text("Domain: {.val {n_domain}} of {.val {n_total}} Phase 2 rows")
  } else {
    n_domain <- sum(x@data[[SURVEYCORE_DOMAIN_COL]], na.rm = TRUE)
    n_total <- nrow(x@data)
    cli::cli_text("Domain: {.val {n_domain}} of {.val {n_total}} row{?s}")
  }
  invisible(NULL)
}


# Print the FPC line of a survey_replicate design (issue #320). The state
# comes from @variables$fpc_applied: "rscales", "repweights" and "none" say
# where the correction went; NULL with a recorded column means the design
# does not record it. The subject is the column when one is recorded, else
# the fraction range from @variables$fpc_fraction, else nothing. [[ ]] reads
# a missing key as NULL, which is how a design saved before #320 reads.
# @param x A survey_replicate object.
# @param style "bullet" for print(), "text" for summary().
# @param none_text Line printed when the design has no FPC, or NULL for none.
# @return invisible(NULL)
# @noRd
.print_replicate_fpc <- function(x, style, none_text = NULL) {
  fpc_var <- x@variables[["fpc"]]
  applied <- x@variables[["fpc_applied"]]
  fraction <- x@variables[["fpc_fraction"]]

  where <- if (is.null(applied)) {
    if (!is.null(fpc_var)) "application not recorded" else NULL
  } else {
    switch(
      applied,
      rscales = "applied in replicate scales",
      repweights = "applied in replicate weights",
      none = "not applied"
    )
  }

  line <- if (is.null(where)) {
    none_text
  } else if (!is.null(fpc_var)) {
    "FPC: {.field {fpc_var}} ({where})"
  } else if (!is.null(fraction)) {
    f_range <- format(range(fraction), digits = 4L)
    f_txt <- if (f_range[[1L]] == f_range[[2L]]) {
      paste0("f = ", f_range[[1L]])
    } else {
      paste0("f = ", f_range[[1L]], " to ", f_range[[2L]])
    }
    "FPC: {f_txt} ({where})"
  } else {
    "FPC: {where}"
  }

  if (!is.null(line)) {
    .print_line(line, style)
  }
  invisible(NULL)
}

# ── Shared sections ─────────────────────────────────────────────────────────
# print() and summary() of the four design classes print the same sections.
# Each helper below prints one of them, so the classes cannot drift apart.

# Print one line as a bullet ("bullet", for print()) or as plain text
# ("text", for summary()). The glue fields in `line` resolve in `.envir`,
# which is the caller's frame by default.
# @return invisible(NULL)
#' @noRd
.print_line <- function(line, style, .envir = parent.frame()) {
  if (identical(style, "bullet")) {
    cli::cli_bullets(c("*" = line), .envir = .envir)
  } else {
    cli::cli_text(line, .envir = .envir)
  }
  invisible(NULL)
}

# Print a blank line and a level-2 heading: the start of every section.
#' @noRd
.print_section_heading <- function(title) {
  cli::cli_text("")
  cli::cli_h2(title)
  invisible(NULL)
}

# Print the "Dataset:" line when the design has a display name. Returns the
# name, which .print_metadata_section() passes to .print_dataset_block().
# @param x Any survey_base subclass.
# @return The display name or NULL, invisibly.
#' @noRd
.print_dataset_line <- function(x) {
  display_name <- .dataset_display_name(x@metadata)
  if (!is.null(display_name)) {
    cli::cli_text("Dataset: {display_name}")
  }
  invisible(display_name)
}

# Print the sample size: one line, or for survey_twophase the Phase 1 line and,
# when the subset column is present, the Phase 2 line.
#' @noRd
.print_sample_size <- function(x) {
  if (!S7::S7_inherits(x, survey_twophase)) {
    cli::cli_text("Sample size: {.val {nrow(x@data)}}")
    return(invisible(NULL))
  }
  n_total <- nrow(x@data)
  subset_var <- x@variables$subset
  cli::cli_text("Phase 1 sample size: {.val {n_total}}")
  if (!is.null(subset_var) && subset_var %in% names(x@data)) {
    n_phase2 <- sum(x@data[[subset_var]], na.rm = TRUE)
    cli::cli_text("Phase 2 sample size: {.val {n_phase2}}")
  }
  invisible(NULL)
}

# Print the "Groups:" line when @groups is set. Also used by survey_collection.
#' @noRd
.print_groups_line <- function(x) {
  if (length(x@groups) > 0L) {
    cli::cli_text("Groups: {.field {x@groups}}")
  }
  invisible(NULL)
}

# Print the "Weighted N:" line for a weight vector.
#' @noRd
.print_weighted_n <- function(wts) {
  weighted_n <- round(sum(wts, na.rm = TRUE))
  cli::cli_text("Weighted N: {.val {weighted_n}}")
  invisible(NULL)
}

# Print the lines under the class line of print(): Dataset, sample size,
# domain, groups and, when `weights_info` is TRUE, Weighted N.
# @param x Any survey_base subclass. With weights_info = TRUE it must record
#   @variables$weights.
# @return The display name or NULL, invisibly.
#' @noRd
.print_header <- function(x, weights_info) {
  display_name <- .print_dataset_line(x)
  .print_sample_size(x)
  .print_domain_info(x)
  .print_groups_line(x)
  if (weights_info) {
    .print_weighted_n(x@data[[x@variables$weights]])
  }
  invisible(display_name)
}

# Print the IDs line: the cluster variables and the count of first-stage PSUs.
# @param ids Character vector of cluster variables, or NULL.
# @param none_text Line printed when there are no IDs, or NULL for none.
#' @noRd
.print_ids_line <- function(x, ids, style, none_text = NULL) {
  if (!is.null(ids) && length(ids) > 0L) {
    n_psus <- length(unique(x@data[[ids[[1L]]]]))
    .print_line("IDs: {.field {ids}} ({n_psus} PSUs)", style)
  } else if (!is.null(none_text)) {
    .print_line(none_text, style)
  }
  invisible(NULL)
}

# Print the Strata line: the strata variable and its count of strata.
# @param strata Strata variable name, or NULL.
# @param none_text Line printed when there are no strata, or NULL for none.
#' @noRd
.print_strata_line <- function(x, strata, style, none_text = NULL) {
  if (!is.null(strata)) {
    n_strata <- length(unique(x@data[[strata]]))
    .print_line("Strata: {.field {strata}} ({n_strata} strata)", style)
  } else if (!is.null(none_text)) {
    .print_line(none_text, style)
  }
  invisible(NULL)
}

# Print the "Weight distribution" section of print().
#' @noRd
.print_weight_section <- function(x) {
  .print_section_heading("Weight distribution")
  .print_weight_distribution(x@data[[x@variables$weights]])
  invisible(NULL)
}

# Print the "Metadata" section of print(): the dataset block and the count of
# labelled variables.
# @param display_name The value .print_header() returned.
#' @noRd
.print_metadata_section <- function(x, display_name) {
  n_labeled <- length(x@metadata@variable_labels)
  .print_section_heading("Metadata")
  .print_dataset_block(x@metadata, display_name)
  cli::cli_text("{n_labeled} variable(s) labeled")
  invisible(NULL)
}

# Print the data preview of print() and the note on hidden design variables.
# @param design_vars The design variables the hidden-variable note checks.
# @param ... Passed to tibble print.
#' @noRd
.print_data_section <- function(x, n, full, design_vars, ...) {
  cli::cli_text("")
  data_shown <- .data_for_print(x, full = full)
  print(data_shown, n = n, ...)
  .print_hidden_note(design_vars, data_shown)
  invisible(NULL)
}

# Print the "Weights:" line and the weight distribution of summary().
#' @noRd
.print_summary_weights <- function(x) {
  wts_var <- x@variables$weights
  cli::cli_text("Weights: {.field {wts_var}}")
  .print_weight_distribution(x@data[[wts_var]])
  invisible(NULL)
}

# Print the last lines of summary(): a blank line, Dataset, and the count of
# labelled variables out of all columns.
#' @noRd
.print_summary_footer <- function(x) {
  cli::cli_text("")
  .print_dataset_line(x)
  n_labeled <- length(x@metadata@variable_labels)
  n_total <- ncol(x@data)
  cli::cli_text("Metadata: {n_labeled} of {n_total} variable(s) labeled")
  invisible(NULL)
}

# ── print.survey_taylor ────────────────────────────────────────────────────

# Print a Taylor Series Survey Design
#
# @param x A survey_taylor object.
# @param n Maximum number of data rows to print. Default 10L.
# @param design_info Show design specification section?
# @param weights_info Show weight distribution statistics?
# @param strata_info Currently bundled into design_info.
# @param cluster_info Currently bundled into design_info.
# @param metadata_info Show metadata summary?
# @param full If TRUE, show all sections and every data column,
#   including any that visible_vars hides.
# @param ... Passed to tibble print.
# @return x, invisibly.
# Class defined in R/core-classes.R
S7::method(print, survey_taylor) <- function(
  x,
  n = 10L,
  design_info = FALSE,
  weights_info = FALSE,
  strata_info = FALSE,
  cluster_info = FALSE,
  metadata_info = FALSE,
  full = FALSE,
  ...
) {
  if (full) {
    design_info <- weights_info <- strata_info <-
      cluster_info <- metadata_info <- TRUE
  }

  # The design variables: listed by the design section and checked by the
  # hidden-variable note.
  design_vars <- unique(c(
    x@variables$ids,
    x@variables$weights,
    x@variables$strata,
    x@variables$fpc
  ))

  # ── Header ────────────────────────────────────────────────────────────────
  cli::cli_h1("Survey Design")
  cli::cli_text("{.cls survey_taylor} (Taylor series linearization)")
  display_name <- .print_header(x, weights_info)

  # ── Design specification ──────────────────────────────────────────────────
  if (design_info) {
    .print_section_heading("Design specification")
    .print_ids_line(x, x@variables$ids, "bullet")
    .print_strata_line(x, x@variables$strata, "bullet")

    wts_var <- x@variables$weights
    cli::cli_bullets(c("*" = "Weights: {.field {wts_var}}"))

    # Show "Weights provided as:" unless this is a pure SRS auto-weight design
    # (..surveycore_wt.. AND probs_provided = FALSE).
    # When probs are provided and converted to ..surveycore_wt.., still show
    # the "sampling probabilities (converted)" indicator.
    is_srs_auto <- identical(wts_var, .SURVEYCORE_WT_COL) &&
      !isTRUE(x@variables$probs_provided)
    if (!is_srs_auto) {
      wt_source <- if (isTRUE(x@variables$probs_provided)) {
        "sampling probabilities (converted)"
      } else {
        "sampling weights"
      }
      cli::cli_bullets(c("*" = "Weights provided as: {wt_source}"))
    }

    fpc_var <- x@variables$fpc
    if (!is.null(fpc_var)) {
      if (length(fpc_var) == 1L) {
        cli::cli_bullets(c("*" = "FPC: {.field {fpc_var}}"))
      } else {
        for (j in seq_along(fpc_var)) {
          cli::cli_bullets(c(
            "*" = "FPC (stage {j}): {.field {fpc_var[[j]]}}"
          ))
        }
      }
    } else {
      cli::cli_bullets(c("*" = "FPC: not specified"))
    }

    cli::cli_bullets(c("*" = "Nesting: {.val {isTRUE(x@variables$nest)}}"))

    cli::cli_text("")
    cli::cli_text("Design variables: {.field {design_vars}}")
  }

  # ── Weight distribution ───────────────────────────────────────────────────
  if (weights_info) {
    .print_weight_section(x)
  }

  # ── Metadata ──────────────────────────────────────────────────────────────
  if (metadata_info) {
    .print_metadata_section(x, display_name)
  }

  # ── Data ──────────────────────────────────────────────────────────────────
  .print_data_section(x, n, full, design_vars, ...)

  invisible(x)
}


# ── print.survey_replicate ─────────────────────────────────────────────────

# Used by print() and summary() for survey_replicate only, so it stays in
# this file. Returns the rho to show for a Fay design with a usable stored
# rho, else NULL.
#' @noRd
.fay_rho_to_print <- function(x) {
  rho <- x@variables[["rho"]]
  if (!identical(x@variables$type, "Fay") || !.is_valid_rho(rho)) {
    return(NULL)
  }
  rho
}

# Print the type line of a survey_replicate design: the type, the replicate
# count and, for a Fay design, rho. `prefix` opens the line and its bracket.
# @param rho The value .fay_rho_to_print() returned.
# @param prefix "{.cls survey_replicate} (" for print(),
#   "Type: replicate weights (" for summary().
#' @noRd
.print_replicate_type_line <- function(x, rho, prefix) {
  n_reps <- length(x@variables$repweights)
  rho_suffix <- if (is.null(rho)) "" else ", rho = {.val {rho}}"
  cli::cli_text(
    paste0(
      prefix,
      "{toupper(x@variables$type)}, ",
      "{n_reps} replicates",
      rho_suffix,
      ")"
    )
  )
  invisible(NULL)
}

# Print the Scale, Rho (Fay only) and MSE lines of a survey_replicate design.
# @param rho The value .fay_rho_to_print() returned.
#' @noRd
.print_replicate_scale <- function(x, rho, style) {
  .print_line("Scale: {.val {x@variables$scale}}", style)
  if (!is.null(rho)) {
    .print_line("Rho: {.val {rho}}", style)
  }
  .print_line("MSE: {.val {isTRUE(x@variables$mse)}}", style)
  invisible(NULL)
}

# Print a Replicate Weights Survey Design
#
# @param x A survey_replicate object.
# @param n Maximum number of data rows to print. Default 10L.
# @param design_info Show design specification section?
# @param weights_info Show weight distribution statistics?
# @param strata_info Reserved.
# @param cluster_info Reserved.
# @param metadata_info Show metadata summary?
# @param full If TRUE, show all sections and every data column,
#   including any that visible_vars hides.
# @param ... Passed to tibble print.
# @return x, invisibly.
# Class defined in R/core-classes.R
S7::method(print, survey_replicate) <- function(
  x,
  n = 10L,
  design_info = FALSE,
  weights_info = FALSE,
  strata_info = FALSE,
  cluster_info = FALSE,
  metadata_info = FALSE,
  full = FALSE,
  ...
) {
  if (full) {
    design_info <- weights_info <- strata_info <-
      cluster_info <- metadata_info <- TRUE
  }

  rho <- .fay_rho_to_print(x)

  # ── Header ────────────────────────────────────────────────────────────────
  cli::cli_h1("Survey Design")
  .print_replicate_type_line(x, rho, "{.cls survey_replicate} (")
  display_name <- .print_header(x, weights_info)

  # ── Design specification ──────────────────────────────────────────────────
  if (design_info) {
    .print_section_heading("Design specification")

    n_reps <- length(x@variables$repweights)
    wts_var <- x@variables$weights
    cli::cli_bullets(c("*" = "Weights: {.field {wts_var}}"))
    cli::cli_bullets(c(
      "*" = paste0(
        "Replicates: {n_reps} {toupper(x@variables$type)} ",
        "replicate weight column(s)"
      )
    ))
    .print_replicate_scale(x, rho, "bullet")

    .print_replicate_fpc(x, "bullet", none_text = "FPC: not specified")
  }

  # ── Weight distribution ───────────────────────────────────────────────────
  if (weights_info) {
    .print_weight_section(x)
  }

  # ── Metadata ──────────────────────────────────────────────────────────────
  if (metadata_info) {
    .print_metadata_section(x, display_name)
  }

  # ── Data ──────────────────────────────────────────────────────────────────
  design_vars <- unique(c(x@variables$weights, x@variables$repweights))
  .print_data_section(x, n, full, design_vars, ...)

  invisible(x)
}


# ── print.survey_twophase ─────────────────────────────────────────────────

# Used by print() and summary() for survey_twophase only. Prints the
# "Phase 2 design" heading and its Subset, IDs and Strata lines; print() adds
# the Probs and FPC lines after them.
#' @noRd
.print_phase2_design <- function(x, style) {
  subset_var <- x@variables$subset
  p2 <- x@variables$phase2
  .print_section_heading("Phase 2 design")
  .print_line("Subset: {.field {subset_var}}", style)
  if (!is.null(p2$ids) && length(p2$ids) > 0L) {
    .print_line("IDs: {.field {p2$ids}}", style)
  }
  if (!is.null(p2$strata)) {
    .print_line("Strata: {.field {p2$strata}}", style)
  }
  invisible(NULL)
}

# Print a Two-Phase Survey Design
#
# @param x A survey_twophase object.
# @param n Maximum number of data rows to print. Default 10L.
# @param design_info Show phase 1 and phase 2 specification sections?
# @param weights_info Reserved (phase1 weight shown in design_info).
# @param strata_info Reserved.
# @param cluster_info Reserved.
# @param metadata_info Show metadata summary?
# @param full If TRUE, show all sections and every data column,
#   including any that visible_vars hides.
# @param ... Passed to tibble print.
# @return x, invisibly.
# Class defined in R/core-classes.R
S7::method(print, survey_twophase) <- function(
  x,
  n = 10L,
  design_info = FALSE,
  weights_info = FALSE,
  strata_info = FALSE,
  cluster_info = FALSE,
  metadata_info = FALSE,
  full = FALSE,
  ...
) {
  if (full) {
    design_info <- weights_info <- strata_info <-
      cluster_info <- metadata_info <- TRUE
  }

  p1 <- x@variables$phase1
  p2 <- x@variables$phase2

  # ── Header ────────────────────────────────────────────────────────────────
  cli::cli_h1("Survey Design")
  cli::cli_text(
    "{.cls survey_twophase} (method: {x@variables$method})"
  )
  # weights_info is reserved for two-phase designs: no Weighted N line.
  display_name <- .print_header(x, weights_info = FALSE)

  # ── Design specification ──────────────────────────────────────────────────
  if (design_info) {
    .print_section_heading("Phase 1 design")
    .print_ids_line(x, p1$ids, "bullet")
    .print_strata_line(x, p1$strata, "bullet")
    if (!is.null(p1$weights)) {
      cli::cli_bullets(c("*" = "Weights: {.field {p1$weights}}"))
    }

    .print_phase2_design(x, "bullet")
    if (!is.null(p2$probs)) {
      cli::cli_bullets(c("*" = "Probs: {.field {p2$probs}}"))
    }
    if (!is.null(p2$fpc)) {
      cli::cli_bullets(c("*" = "FPC: {.field {p2$fpc}}"))
    }
  }

  # ── Metadata ──────────────────────────────────────────────────────────────
  if (metadata_info) {
    .print_metadata_section(x, display_name)
  }

  # ── Data ──────────────────────────────────────────────────────────────────
  p2_cols <- if (!is.null(p2)) {
    unlist(p2[!vapply(p2, is.null, logical(1L))], use.names = FALSE)
  } else {
    character(0L)
  }
  design_vars <- unique(c(
    p1$ids,
    p1$weights,
    p1$strata,
    p1$fpc,
    p2_cols,
    x@variables$subset
  ))
  .print_data_section(x, n, full, design_vars, ...)

  invisible(x)
}


# ── print.survey_nonprob ───────────────────────────────────────────────

# Used by print() and summary() for survey_nonprob only. Prints whether the
# design stores calibration provenance.
#' @noRd
.print_calibration_line <- function(x, style) {
  cal_label <- if (!is.null(x@calibration)) "stored" else "none stored"
  .print_line("Calibration provenance: {cal_label}", style)
  invisible(NULL)
}

# Print a Non-Probability Survey Design
#
# @param x A survey_nonprob object.
# @param n Maximum number of data rows to print. Default 10L.
# @param design_info Show design specification section?
# @param weights_info Show weight distribution statistics?
# @param metadata_info Show metadata summary?
# @param full If TRUE, show all sections and every data column,
#   including any that visible_vars hides.
# @param ... Passed to tibble print.
# @return x, invisibly.
# Class defined in R/core-classes.R
S7::method(print, survey_nonprob) <- function(
  x,
  n = 10L,
  design_info = FALSE,
  weights_info = FALSE,
  metadata_info = FALSE,
  full = FALSE,
  ...
) {
  if (full) {
    design_info <- weights_info <- metadata_info <- TRUE
  }

  wts_var <- x@variables$weights

  # ── Header ────────────────────────────────────────────────────────────────
  cli::cli_h1("Survey Design")
  if (.nonprob_has_repweights(x)) {
    R_count <- length(x@variables$repweights)
    type_label <- toupper(x@variables$type)
    cli::cli_text(
      paste0(
        "{.cls survey_nonprob} (non-probability, {type_label}, ",
        "{R_count} replicates) [experimental]"
      )
    )
  } else {
    cli::cli_text(
      "{.cls survey_nonprob} (non-probability) [experimental]"
    )
    cli::cli_bullets(
      c("*" = "Variance: SRS approximation (no bootstrap replicate weights)")
    )
  }
  # The Dataset line sits directly above the sample-size line in both
  # branches: after the variance bullet when there are no replicate weights,
  # after the class line when there are (that branch prints no variance
  # bullet).
  display_name <- .print_header(x, weights_info)

  # ── Design specification ──────────────────────────────────────────────────
  if (design_info) {
    .print_section_heading("Design specification")

    cli::cli_bullets(c("*" = "Weights: {.field {wts_var}}"))

    if (.nonprob_has_repweights(x)) {
      R_count <- length(x@variables$repweights)
      rep_cols <- paste(x@variables$repweights, collapse = ", ")
      cli::cli_bullets(c(
        "*" = "Replicate weights: {R_count} columns ({.field {rep_cols}})"
      ))
      cli::cli_bullets(c("*" = "Type: {.val {x@variables$type}}"))
      cli::cli_bullets(c("*" = "Scale: {.val {x@variables$scale}}"))
    }

    .print_calibration_line(x, "bullet")

    cli::cli_text("")
    cli::cli_text("Design variables: {.field {wts_var}}")
  }

  # ── Weight distribution ───────────────────────────────────────────────────
  if (weights_info) {
    .print_weight_section(x)
  }

  # ── Metadata ──────────────────────────────────────────────────────────────
  if (metadata_info) {
    .print_metadata_section(x, display_name)
  }

  # ── Data ──────────────────────────────────────────────────────────────────
  .print_data_section(x, n, full, wts_var, ...)

  invisible(x)
}


# ── summary.survey_nonprob ─────────────────────────────────────────────

# Summarise a Non-Probability Survey Design
# @param object A survey_nonprob object.
# @return object, invisibly.
# Class defined in R/core-classes.R
S7::method(summary, survey_nonprob) <- function(object, ...) {
  x <- object

  cli::cli_h1("Survey Design Summary")
  if (.nonprob_has_repweights(x)) {
    cli::cli_text(
      "Type: non-probability, {x@variables$type} replicates [experimental]"
    )
  } else {
    cli::cli_text("Type: non-probability [experimental]")
  }
  .print_sample_size(x)
  .print_weighted_n(x@data[[x@variables$weights]])

  .print_section_heading("Design")
  .print_summary_weights(x)
  .print_calibration_line(x, "text")

  .print_summary_footer(x)

  invisible(x)
}


# ── summary.survey_taylor ──────────────────────────────────────────────────

# Summarise a Taylor Series Survey Design
# @param object A survey_taylor object.
# @return object, invisibly.
# Class defined in R/core-classes.R
S7::method(summary, survey_taylor) <- function(object, ...) {
  x <- object

  cli::cli_h1("Survey Design Summary")
  cli::cli_text("Type: Taylor series linearization")
  .print_sample_size(x)
  .print_weighted_n(x@data[[x@variables$weights]])

  .print_section_heading("Design")
  .print_ids_line(x, x@variables$ids, "text", none_text = "IDs: none (SRS)")
  .print_strata_line(x, x@variables$strata, "text", none_text = "Strata: none")
  .print_summary_weights(x)

  fpc_var <- x@variables$fpc
  if (!is.null(fpc_var)) {
    cli::cli_text("FPC: {.field {fpc_var}}")
  }

  .print_summary_footer(x)

  invisible(x)
}


# ── summary.survey_replicate ──────────────────────────────────────────────

# Summarise a Replicate Weights Survey Design
# @param object A survey_replicate object.
# @return object, invisibly.
# Class defined in R/core-classes.R
S7::method(summary, survey_replicate) <- function(object, ...) {
  x <- object

  rho <- .fay_rho_to_print(x)

  cli::cli_h1("Survey Design Summary")
  .print_replicate_type_line(x, rho, "Type: replicate weights (")
  .print_sample_size(x)
  .print_weighted_n(x@data[[x@variables$weights]])

  .print_section_heading("Design")
  .print_summary_weights(x)
  .print_replicate_scale(x, rho, "text")

  .print_replicate_fpc(x, "text")

  .print_summary_footer(x)

  invisible(x)
}


# ── summary.survey_twophase ───────────────────────────────────────────────

# Summarise a Two-Phase Survey Design
# @param object A survey_twophase object.
# @return object, invisibly.
# Class defined in R/core-classes.R
S7::method(summary, survey_twophase) <- function(object, ...) {
  x <- object

  p1 <- x@variables$phase1

  cli::cli_h1("Survey Design Summary")
  cli::cli_text("Type: two-phase sampling (method: {x@variables$method})")
  .print_sample_size(x)

  .print_section_heading("Phase 1 design")
  .print_ids_line(x, p1$ids, "text", none_text = "IDs: none (SRS)")
  .print_strata_line(x, p1$strata, "text", none_text = "Strata: none")
  if (!is.null(p1$weights)) {
    cli::cli_text("Weights: {.field {p1$weights}}")
    .print_weighted_n(x@data[[p1$weights]])
  }

  .print_phase2_design(x, "text")

  .print_summary_footer(x)

  invisible(x)
}


# ── print.survey_collection ────────────────────────────────────────────────
#
# Class defined in R/core-classes.R.
# Format (spec §3.5):
#   A survey_collection with {n} survey{?s}:
#     "{name}": {class_name}, {rows} rows, {vars} variables
# Abbreviation: when length(x) > 20, print first 10 + "  ... and {N} more"
# + last 3.

.fmt_collection_line <- function(nm, s) {
  rows <- format(nrow(s@data), big.mark = ",")
  vars <- format(ncol(s@data), big.mark = ",")
  cls <- sub("^[^:]+::", "", class(s)[[1L]])
  cli::cli_text(
    "  {.val {nm}}: {cls}, {rows} rows, {vars} variables"
  )
}

S7::method(print, survey_collection) <- function(x, ...) {
  surveys <- x@surveys
  n <- length(surveys)
  cli::cli_text("A {.cls survey_collection} with {n} survey{?s}:")

  .print_groups_line(x)

  # Always render the per-call dispatch defaults — even when at their
  # built-in defaults — so users see the resolution rules in effect.
  cli::cli_text("id: {.val {x@id}}")
  cli::cli_text("if_missing_var: {.val {x@if_missing_var}}")

  nms <- names(surveys)
  if (n <= 20L) {
    for (i in seq_len(n)) {
      .fmt_collection_line(nms[[i]], surveys[[i]])
    }
  } else {
    for (i in seq_len(10L)) {
      .fmt_collection_line(nms[[i]], surveys[[i]])
    }
    cli::cli_text("  ... and {n - 13L} more")
    tail_idx <- seq.int(n - 2L, n)
    for (i in tail_idx) {
      .fmt_collection_line(nms[[i]], surveys[[i]])
    }
  }
  invisible(x)
}


# ── [[, length, names methods for survey_collection ──────────────────────────
# Class defined in R/core-classes.R.
#
# Note on `[[<-`: no `[[<-` method is registered. `S7::method("[[<-", ...)`
# registers the method in the S3methods metadata with the function object
# (rather than a character name) in the method column, which trips
# `R CMD check`'s `checkReplaceFuns` coercion path and surfaces as a
# spurious WARNING. Use `add_survey()` / `remove_survey()` to mutate the
# collection instead.

S7::method(`[[`, survey_collection) <- function(x, i) x@surveys[[i]]
S7::method(length, survey_collection) <- function(x) length(x@surveys)
S7::method(names, survey_collection) <- function(x) names(x@surveys)
