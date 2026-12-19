# R/utils.R
#
# Utility functions used across two or more source files.
# Single-use helpers live at the top of their respective source files.
# See .claude/rules/code-style.md Section 4 for placement rules.
#
# Note: .update_design_var_names() and .rename_metadata_keys() live in
# R/02-validators.R because they were first needed by the validator test
# infrastructure and are co-located with their associated validation logic.

# ── .surveycore_session ───────────────────────────────────────────────────────
#
# Package-level session state (#388). The environment is created each time
# the namespace is loaded, so a new session or devtools::load_all() starts
# with the flag clear. Key nonprob_srs_warned: FALSE means no copy of
# surveycore_warning_nonprob_srs_fallback was raised since the package was
# loaded; TRUE means a copy was raised, or a caller marked it as raised.
#
# Key glm_skip_variance: TRUE while get_anova() refits a reduced model whose
# variance nothing reads (.refit_drop_terms() in R/glm-anova.R). survey_glm()
# then stores an NA vcov and skips the variance step.
.surveycore_session <- new.env(parent = emptyenv())
.surveycore_session$nonprob_srs_warned <- FALSE
.surveycore_session$glm_skip_variance <- FALSE

# ── .reset_nonprob_srs_fallback() ─────────────────────────────────────────────
#
# Sets the session flag nonprob_srs_warned and returns its previous value
# invisibly, so a caller can restore it. warned = FALSE re-arms the warning;
# warned = TRUE marks it as raised. Internal: the test helper
# local_nonprob_srs_armed() and tests/testthat/setup-nonprob-srs.R call it
# with literal TRUE/FALSE only, so it does not validate `warned`.
.reset_nonprob_srs_fallback <- function(warned = FALSE) {
  old <- .surveycore_session$nonprob_srs_warned
  .surveycore_session$nonprob_srs_warned <- warned
  invisible(old)
}

# ── .warn_nonprob_srs_fallback() ──────────────────────────────────────────────
#
# Raises surveycore_warning_nonprob_srs_fallback once per session. The seven
# design-class dispatchers call it in their survey_nonprob branch with no
# replicate weights. The flag check comes first, so a later call formats
# nothing. The flag is set before the signal, so a muffled copy, or one that
# options(warn = 2) turns into an error, still uses the session's copy.
.warn_nonprob_srs_fallback <- function() {
  if (isTRUE(.surveycore_session$nonprob_srs_warned)) {
    return(invisible(NULL))
  }
  .surveycore_session$nonprob_srs_warned <- TRUE
  cli::cli_warn(
    c(
      "!" = .nonprob_srs_bullet(),
      "i" = paste0(
        "Run {.fn surveywts::create_bootstrap_weights} on this ",
        "design for correct SEs."
      ),
      "i" = "This warning is displayed once per session."
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  invisible(NULL)
}

# ── .nonprob_has_repweights() ─────────────────────────────────────────────────
#
# TRUE when a survey_nonprob design carries replicate weights. Every
# survey_nonprob branch routes on this test (issue #246): TRUE picks the
# replicate estimator, FALSE the SRS approximation. The caller has already
# checked the class.
.nonprob_has_repweights <- function(design) {
  !is.null(design@variables$repweights)
}

# ── .nonprob_srs_bullet() ─────────────────────────────────────────────────────
#
# The "!" bullet that both nonprob SRS warnings share (issue #246):
# surveycore_warning_nonprob_srs_fallback from .warn_nonprob_srs_fallback()
# and surveycore_warning_nonprob_srs_conversion from as_svydesign(). The
# other bullets differ between the two warnings and stay at each site.
.nonprob_srs_bullet <- function() {
  paste0(
    "{.cls survey_nonprob} object has no bootstrap replicate ",
    "weights. Standard errors use an SRS approximation that ",
    "underestimates calibration uncertainty."
  )
}

# ── .check_survey_object() ────────────────────────────────────────────────────
#
# Raises surveycore_error_not_survey_object when x is not a survey_base
# object. as_svydesign(), as_tbl_svy(), survey_data() and
# survey_weighting_history() call it (issue #246). The metadata functions
# use .check_is_survey() in R/core-metadata.R, which raises a different class
# with different text.
.check_survey_object <- function(x, call = rlang::caller_env()) {
  if (!S7::S7_inherits(x, survey_base)) {
    cli::cli_abort(
      c(
        "x" = "{.arg x} must be a survey design object.",
        "i" = "Got {.cls {class(x)[[1L]]}}."
      ),
      class = "surveycore_error_not_survey_object",
      call = call
    )
  }
  invisible(NULL)
}

# ── .check_not_collection() ───────────────────────────────────────────────────
#
# Raises surveycore_error_collection_not_supported_by_fn when x is a
# survey_collection. survey_glm() and get_anova() call it first. `fn_name` is
# the exported function the message names; `call` is that function's frame,
# so the error names it and not this helper. .check_collection_arg() in
# R/survey-collection.R is the opposite check: it aborts unless x is one.
.check_not_collection <- function(x, fn_name, call = rlang::caller_env()) {
  if (S7::S7_inherits(x, survey_collection)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.fn {fn_name}} does not yet support ",
          "{.cls survey_collection} inputs."
        ),
        "i" = paste0(
          "Run {.fn {fn_name}} on each survey individually, or see ",
          "{.topic survey_collection} for the current dispatch coverage."
        )
      ),
      call = call,
      class = "surveycore_error_collection_not_supported_by_fn"
    )
  }
  invisible(NULL)
}

# ── .check_numeric_variable() ─────────────────────────────────────────────────
#
# Raises surveycore_error_non_numeric_variable when col is not numeric.
# get_means(), get_quantiles(), get_ratios() and get_variance() call it
# (issue #246). `var` is the column name, `arg` the argument that named it,
# and `fn` the exported function's name, without parentheses.
#
# get_diffs(), get_t_test() and get_totals() raise the same class with their
# own text, which their snapshots pin, so they keep their own guard.
# get_totals() also accepts a factor or a character column.
.check_numeric_variable <- function(
  col,
  var,
  fn,
  arg = "x",
  call = rlang::caller_env()
) {
  if (!is.numeric(col)) {
    cli::cli_abort(
      c(
        "x" = "{.arg {arg}} must be numeric, not {.cls {class(col)}}.",
        "i" = "Column {.field {var}} cannot be used with {.fn {fn}}."
      ),
      class = "surveycore_error_non_numeric_variable",
      call = call
    )
  }
  invisible(NULL)
}

# ── .glm_confint() ────────────────────────────────────────────────────────────
#
# Shared CI helper for survey_glm_fit. Called by both confint.survey_glm_fit()
# (in glm-methods.R) and clean() (in glm-clean.R). Single implementation
# guarantees numerical identity between the two callers.
#
# Formula: estimate ± qt((1 + level) / 2, df = degf_design - (n_coef - 1)) * se
#
# @param estimates   Named numeric vector of coefficient estimates.
# @param se          Numeric vector of standard errors (same length).
# @param degf_design Design degrees of freedom (model@degf). Finite value.
# @param n_coef      Total number of coefficients p = length(estimates).
# @param level       Confidence level in (0, 1). Validated upstream.
# @param parm        Character or integer index to subset; NULL = all.
# @return Two-column numeric matrix with columns "lower" and "upper".
#' @noRd
.glm_confint <- function(
  estimates,
  se,
  degf_design,
  n_coef,
  level,
  parm = NULL
) {
  if (!is.null(parm)) {
    estimates <- estimates[parm]
    se <- se[parm]
  }
  df_res <- .glm_resid_df(degf_design, n_coef)
  half_w <- stats::qt((1 + level) / 2, df = df_res) * se
  matrix(
    c(estimates - half_w, estimates + half_w),
    ncol = 2L,
    dimnames = list(names(estimates), c("lower", "upper"))
  )
}

# ── .glm_resid_df() ───────────────────────────────────────────────────────────
#
# The design residual df of a survey_glm_fit, degf - (p - 1), clamped at 1,
# as survey::svyglm() stores it (#455). `degf` is the fit's @degf and
# `n_coef` the number of coefficients p. .glm_confint(), clean(), summary(),
# df.residual() and get_diffs()' marginal-effects route use it.
.glm_resid_df <- function(degf, n_coef) {
  max(1, degf - (n_coef - 1L))
}

# ── haven labelled class strip ────────────────────────────────────────────────
#
# A survey design object stores base types. The haven labelled class puts
# `vctrs_vctr` in the class vector, and vctrs then refuses arithmetic and
# coercion on the column unless the haven namespace is loaded, which breaks
# estimation on a freshly imported .sav file. These two helpers remove the
# class and keep every other attribute, so the `label` string, the `labels`
# value-label vector and the SPSS `na_values` and `na_range` vectors all stay
# on the column. They serve the survey_data() contract, which is why they live
# beside it.

# Remove the haven labelled class from one vector, keeping every other
# attribute. Returns x unchanged when x does not carry the class.
#' @noRd
.strip_labelled_class <- function(x) {
  if (inherits(x, "haven_labelled")) {
    attr(x, "class") <- NULL
  }
  x
}

# Remove the haven labelled class from every column of a data frame.
# Returns data unchanged, with no copy, when no column carries the class.
#
# The early return and the single inherits() call per column are both load
# bearing: this runs on every write to the `data` property, so the cost of the
# common case — nothing matches — is one attribute read per column and nothing
# else. Do not replace inherits() with class() or with a %in% test; those
# allocate.
#' @noRd
.strip_labelled_columns <- function(data) {
  hit <- which(vapply(data, inherits, logical(1L), "haven_labelled"))
  if (length(hit) == 0L) {
    return(data)
  }
  for (j in hit) {
    data[[j]] <- .strip_labelled_class(data[[j]])
  }
  data
}

# Rebuild the haven labelled class on one vector. `labels` and `label` are
# the design's metadata entries for the column, either one NULL when the
# metadata holds none. Each one is written onto the vector, and the column's
# own attribute is the fallback. Returns x unchanged when neither store holds
# value labels, and returns it with the two attributes but no new class when it
# carries a class of its own. Restores the SPSS variant when either SPSS
# missing-value attribute is present.
#
# The metadata comes first because it is the store a design writes. On a
# design, set_val_labels() writes @metadata@value_labels and set_var_label()
# writes @metadata@variable_labels; neither touches the column. Reading the
# attribute alone returned the labels the import set, so a corrected label
# came back stale and a label created on the design never appeared at all
# (issue #205). .extract_var_meta() resolves the same two stores the same way.
#
# Value labels, from either store, are the whole class test. There is no
# record of which columns the strip took the class from, so a column that
# never carried the class gets it here — an sjlabelled column, or one
# labelled by set_val_labels(). Issue #207 decided this on purpose: the
# attribute is what the helper can see, and provenance would cost new state on
# every write to the `data` property. The documented contract matches, so do
# not add a provenance test without reopening that decision.
#
# One limit follows from the same decision: set_val_labels(d, v = NULL) clears
# the metadata entry and leaves the column's attribute in place, so the
# fallback rebuilds the class from that attribute. Telling a cleared entry
# from one that was never set needs the provenance state #207 refused.
#
# The class chain is written with base R, so this needs no haven at runtime.
# A haven_labelled vector is attributes plus a class vector, and typeof(x)
# supplies the base-type marker, so double-, integer- and character-backed
# columns need no special case. Do not replace this with a call to
# haven::labelled(): haven is in Suggests, and survey_data(haven_class = TRUE)
# must work on a machine that does not have it.
#' @noRd
.restore_haven_class <- function(x, labels = NULL, label = NULL) {
  if (!is.null(label)) {
    attr(x, "label") <- label
  }
  if (is.null(labels)) {
    labels <- attr(x, "labels", exact = TRUE)
    if (is.null(labels)) {
      return(x)
    }
  } else {
    attr(x, "labels") <- labels
  }
  # A column that carries a class of its own has nothing to rebuild, and the
  # write below would destroy what it has: `attr(x, "class") <- ...` replaces
  # the whole class vector, so a factor came back as its level codes and a
  # Date as its day count (issue #206). The strip only ever removes
  # `haven_labelled`, so a classed column reaching here never carried it. The
  # label and the value labels above still follow the metadata, the way X-24
  # already has them follow it for a column that gets no class.
  if (is.object(x)) {
    return(x)
  }

  spss <- !is.null(attr(x, "na_values", exact = TRUE)) ||
    !is.null(attr(x, "na_range", exact = TRUE))
  attr(x, "class") <- if (spss) {
    c("haven_labelled_spss", "haven_labelled", "vctrs_vctr", typeof(x))
  } else {
    c("haven_labelled", "vctrs_vctr", typeof(x))
  }
  x
}


# ── Exported accessor ─────────────────────────────────────────────────────────

#' Access the Data Component of a Survey Design Object
#'
#' Returns the underlying data frame stored in a survey design object.
#' This is a thin accessor for `x@data` that provides a stable public name
#' independent of the S7 property structure.
#'
#' @details
#' `nrow()` and `dim()` report the stored row count, not the in-domain
#' count. A domain filter keeps every row of the design and marks
#' membership in a flag column, so the two counts differ after a filter.
#' Printing a filtered design shows both, on the `Domain: n of N rows`
#' line.
#'
#' To get the in-domain count, call [get_effective_n()] and read its `n`
#' column. That function honours the domain flag, takes a `group`
#' argument, and accepts a `survey_collection`.
#'
#' `ncol()` counts the full stored width. The count includes the weight
#' column, the cluster and stratum ids, `fpc`, the domain flag when
#' present, and every replicate-weight column. It is not a count of
#' analysis variables, and it is not comparable across design classes.
#'
#' `nrow()` is the unweighted count of sample rows. It is not a
#' population estimate.
#'
#' @param x A `survey_taylor`, `survey_replicate`, `survey_twophase`, or
#'   `survey_nonprob` object.
#' @param haven_class Rebuild the `haven_labelled` class on every column that
#'   has value labels. The design's metadata is read first, and the column's
#'   `labels` attribute is the fallback, so labels set by [set_val_labels()]
#'   on the design reach the returned column. The variable label follows the
#'   same order, so [set_var_label()] on the design reaches the returned
#'   column's `label` attribute. Value labels are the whole class test, not a
#'   record of which columns arrived as `haven_labelled`: a column that never
#'   carried the class is promoted too, so a column labelled by `sjlabelled`
#'   comes back with the class on it. A column that carries a class of its own
#'   is left alone: a `factor` keeps its levels and a `Date` keeps its
#'   calendar, whatever attributes they hold. `FALSE`, the default,
#'   returns base types, which is
#'   what every arithmetic and modelling operation needs. `TRUE` returns
#'   columns that `haven` and `labelled` recognise, so that
#'   `haven::as_factor()` and `labelled::to_factor()` give the label strings
#'   instead of the codes, and so that `haven::write_sav()` writes the
#'   labels the design holds. `haven` does not need to be installed for either
#'   value. Two known limits: `haven::write_sav()` raises on a column holding
#'   a tagged `NA` — that is a `.sav` format limit inside `haven`, and a
#'   column built by `haven` itself fails the same way. And
#'   `set_val_labels(x, v = NULL)` clears the metadata entry without touching
#'   the column, so the fallback rebuilds the class from the column's own
#'   attribute.
#' @return A `data.frame` with all variables, including design variables. It is
#'   a tibble when the design stores a tibble.
#'
#'   With `haven_class = FALSE`, the default, no column carries the
#'   `haven_labelled` or `haven_labelled_spss` class. A survey design object
#'   stores base types. Every attribute the import set — the `label` string,
#'   the `labels` value-label vector, and the SPSS `na_values` and `na_range`
#'   vectors — stays on the column, and the value labels are also available
#'   through [extract_val_labels()]. In a printed tibble a previously labelled
#'   column shows the type token for its own type — `<dbl>`, `<int>` or
#'   `<chr>` — in place of the labelled token.
#'
#'   With `haven_class = TRUE`, every column that has value labels and no class
#'   of its own is returned with its `haven_labelled` class rebuilt, and a
#'   column that also carries `na_values` or `na_range` is returned as
#'   `haven_labelled_spss`. A `factor`, a `Date`, and any other classed column
#'   keep the class they have. The
#'   `labels` and `label` attributes on the returned column hold what the
#'   design's metadata holds, which is what [extract_val_labels()] and
#'   [extract_var_label()] report. Values are unchanged, and the printed type
#'   token reads as the labelled token again — `<dbl+lbl>` for a
#'   double-backed column when the `haven` namespace is loaded, since `haven`
#'   supplies the method that renders it.
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' head(survey_data(d))
#'
#' # Read the data back with the labelled class rebuilt. gss_2024 carries
#' # value labels, so the class comes back on the columns that had one.
#' g <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   weights = wtssps,
#'   strata = vstrat,
#'   nest = TRUE
#' )
#' class(survey_data(g)$happy)
#' class(survey_data(g, haven_class = TRUE)$happy)
#'
#' # Value labels set on the design reach the rebuilt column, so an export
#' # carries the labels the analyst set rather than the labels the file had.
#' g <- set_val_labels(g, happy = c(Happy = 1, `So-so` = 2, Unhappy = 3))
#' attr(survey_data(g, haven_class = TRUE)$happy, "labels")
#' @family accessors
#' @export
survey_data <- function(x, haven_class = FALSE) {
  .check_survey_object(x)

  if (
    !is.logical(haven_class) ||
      length(haven_class) != 1L ||
      is.na(haven_class)
  ) {
    cli::cli_abort(
      c(
        "x" = "{.arg haven_class} must be {.code TRUE} or {.code FALSE}.",
        "i" = "Got {.obj_type_friendly {haven_class}}."
      ),
      class = "surveycore_error_haven_class_not_logical"
    )
  }

  data <- x@data
  if (!haven_class) {
    return(data)
  }
  val_labels <- x@metadata@value_labels
  var_labels <- x@metadata@variable_labels
  col_names <- names(data)
  for (j in seq_along(data)) {
    nm <- col_names[[j]]
    data[[j]] <- .restore_haven_class(
      data[[j]],
      labels = val_labels[[nm]],
      label = var_labels[[nm]]
    )
  }
  data
}


#' Extract the Weighting History from a Survey Object
#'
#' Returns the list of weighting operations recorded on a survey design object.
#' Each entry is appended by surveywts after a calibration or nonresponse
#' adjustment step. Returns an empty list when no history has been recorded.
#'
#' @param x A survey design object (any class inheriting from `survey_base`).
#' @return A `list` of history entries, or `list()` if no history is present.
#'
#' @examples
#' d <- as_survey(
#'   nhanes_2017,
#'   ids = sdmvpsu,
#'   weights = wtint2yr,
#'   strata = sdmvstra,
#'   nest = TRUE
#' )
#' survey_weighting_history(d) # list() — no weighting history
#' @family metadata
#' @export
survey_weighting_history <- function(x) {
  .check_survey_object(x)
  x@metadata@weighting_history
}


# ── Exported constants ────────────────────────────────────────────────────────

#' Internal Domain Column Name Constant
#'
#' The name of the logical column added to `@data` by `filter()` (from
#' `surveytidy`) to mark domain membership. Exposed here so that sibling
#' packages (`surveytidy`, `surveywts`) can reference it without
#' using `:::`.
#'
#' @export
SURVEYCORE_DOMAIN_COL <- "..surveycore_domain.."


# ── Internal constants ────────────────────────────────────────────────────────

# Name of the synthetic weight column added to @data when the user supplies
# neither weights nor probs (SRS fallback) or when probs are converted to
# weights internally. Using a named constant prevents typos and makes a
# sentinel rename safe.
.SURVEYCORE_WT_COL <- "..surveycore_wt.."


# TRUE when a two-phase design's Phase 1 carries no design information: no
# weights or probs (the SRS fallback weight), no strata, no fpc, and no
# repeated first-stage cluster. survey::twophase2() then treats Phase 1 as an
# iid sample (its phase1_is_iid) rather than as a census, so the method =
# "full" variance and the as_svydesign() conversion both need to know.
#' @noRd
.twophase_phase1_is_iid <- function(design) {
  ph1 <- design@variables$phase1
  ids <- if (!is.null(ph1$ids)) design@data[[ph1$ids[[1L]]]] else NULL

  identical(ph1$weights, .SURVEYCORE_WT_COL) &&
    !isTRUE(ph1$probs_provided) &&
    is.null(ph1$strata) &&
    is.null(ph1$fpc) &&
    !anyDuplicated(ids)
}


# Warn when a method = "full" two-phase design has a weighted Phase 1 with no
# fpc (issue #340). Without a Phase 1 fpc, the full variance (survey's
# twophase2var) puts 1 - p on each Phase 1 unit and nothing off the
# diagonal: Poisson sampling of units. Each unit's expanded total is never
# centred, so the variance of a total runs many times the true one, whether
# Phase 1 is clustered, stratified, both or neither. A Phase 1 whose weights
# are all 1 is the iid fallback or a census and gets no warning. Called once
# at construction by as_survey_twophase() and from_svydesign().
#' @noRd
.warn_twophase_full_no_fpc <- function(phase1_vars, data, method) {
  if (!identical(method, "full") || !is.null(phase1_vars$fpc)) {
    return(invisible(FALSE))
  }
  if (isTRUE(all(data[[phase1_vars$weights]] == 1))) {
    return(invisible(FALSE))
  }
  cli::cli_warn(
    c(
      "!" = paste0(
        "Phase 1 has no {.arg fpc}, so {.code method = \"full\"} treats its ",
        "sampling units as Poisson-sampled."
      ),
      "i" = paste0(
        "Standard errors are then conservative, often several times too ",
        "large for a total."
      ),
      "i" = paste0(
        "With an {.arg fpc} on the phase 1 design, the variance is that of ",
        "a fixed-size sample."
      )
    ),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
  invisible(TRUE)
}


# ── .abort_twophase_multistage_phase2() ──────────────────────────────────────
#
# Refuses a two-phase design whose phase 2 has more than one sampling stage
# (issue #338). The two-phase variance in R/variance-twophase.R reads one
# phase 2 cluster column, one strata column and one fpc column, so every
# later stage would drop out of the standard error with no condition.
#
# `stages` is a named integer vector of stage counts, named by the argument
# the caller's user wrote: `ids2` for as_survey_twophase(), `id`, `strata`
# and `fpc` for from_svydesign(), the @variables$phase2 keys for the
# survey_twophase validator. Aborts when any count exceeds 1, naming those
# arguments; returns invisible(TRUE) otherwise. Three call sites:
# as_survey_twophase(), .from_svydesign_twophase() and the survey_twophase
# validator.
.abort_twophase_multistage_phase2 <- function(
  stages,
  fn,
  call = rlang::caller_env()
) {
  multi <- names(stages)[stages > 1L]
  if (length(multi) == 0L) {
    return(invisible(TRUE))
  }
  cli::cli_abort(
    c(
      "x" = "{.fn {fn}} does not support a multi-stage phase 2.",
      "i" = paste0(
        "{.arg {multi}} {cli::qty(length(multi))}{?names/name} more than one ",
        "phase 2 sampling stage, and the two-phase variance uses only the ",
        "first, so the standard error would be wrong."
      ),
      "v" = paste0(
        "Use a single-stage phase 2: one cluster, one strata and one fpc ",
        "column. Multi-stage phase 2 is not supported."
      )
    ),
    class = "surveycore_error_twophase_multistage_phase2",
    call = call
  )
}


# ── Internal tidy-select resolvers ───────────────────────────────────────────

# Resolve a tidy-select quosure against a data frame.
# Returns a character vector of selected column names, or NULL when expr is a
# NULL quosure. Count validation is left to callers — error classes differ by
# argument (weights, strata, fpc, etc.).
# Used by constructors and by surveytidy dplyr verbs.
#
# @param expr  A quosure (from rlang::enquo()). NULL quosure → returns NULL.
# @param data  A data.frame to evaluate the selection against.
# @return Character vector of column names, or NULL.
#' @noRd
.resolve_tidy_select <- function(expr, data) {
  if (rlang::quo_is_null(expr)) {
    return(NULL)
  }
  tryCatch(
    names(tidyselect::eval_select(expr, data)),
    vctrs_error_subscript_oob = function(cnd) {
      missing <- cnd$i
      if (is.null(missing)) {
        missing <- conditionMessage(cnd)
      }
      have <- names(data)
      cli::cli_abort(
        c(
          "x" = "Variable{?s} {.val {missing}} not found in survey data.",
          "i" = "Available: {.val {have}}."
        ),
        class = "surveycore_error_variable_not_found"
      )
    }
  )
}

# tidyselect::eval_select() with a surveycore class for a column that is not
# in `data` (issue #523). tidyselect raises vctrs_error_subscript_oob, a class
# no surveycore caller can name. This raises
# surveycore_error_variable_not_found (row C10) with tidyselect's error as
# `parent`, so the message still names the missing column. The constructors
# call it for every tidy-select argument, through .resolve_single_col() or
# directly.
#
# @param expr   A quosure (from rlang::enquo()).
# @param data   A data.frame to evaluate the selection against.
# @param arg_nm Character(1). Argument name shown in the error message.
# @return The named integer vector tidyselect::eval_select() returns.
#' @noRd
.eval_select_typed <- function(
  expr,
  data,
  arg_nm,
  call = rlang::caller_env()
) {
  tryCatch(
    tidyselect::eval_select(expr, data),
    vctrs_error_subscript_oob = function(cnd) {
      # tidyselect's call is this helper's frame, an internal name; the
      # message names the user's function once, in the outer error.
      cnd$call <- NULL
      cli::cli_abort(
        c("x" = "{.arg {arg_nm}} selects a column that is not in {.arg data}."),
        class = "surveycore_error_variable_not_found",
        parent = cnd,
        call = call
      )
    }
  )
}

# match.arg() with a typed error (issue #524). The same rules: `arg` left at
# its default vector, or NULL, gives the first choice; one string matches a
# choice exactly or by a unique prefix. Anything else raises `class`, with
# the valid choices in the message.
#
# @param arg     The argument value.
# @param choices Character vector of valid values.
# @param arg_nm  Character(1). Argument name shown in the error message.
# @param class   Character(1). Error class.
# @return Character(1), the matched choice.
#' @noRd
.match_arg_typed <- function(
  arg,
  choices,
  arg_nm,
  class,
  call = rlang::caller_env()
) {
  if (is.null(arg) || identical(arg, choices)) {
    return(choices[[1L]])
  }
  if (.is_one_string(arg)) {
    i <- pmatch(arg, choices, nomatch = 0L)
    if (i > 0L) {
      return(choices[[i]])
    }
  }
  cli::cli_abort(
    c(
      "x" = "{.arg {arg_nm}} must be one of {.or {.val {choices}}}.",
      "i" = "Got {.val {arg}}."
    ),
    class = class,
    call = call
  )
}

# Resolve a tidy-select quosure that must select EXACTLY ONE column.
# Returns the single column name on success, or NULL if expr is a NULL
# quosure (i.e., the argument was omitted / defaulted to NULL).
#
# Fires typed errors when 0 or > 1 columns are selected, so callers can
# pass argument-specific error classes rather than inlining the 12-line
# boilerplate for every single-column argument.
#
# @param expr        A quosure (from rlang::enquo()).
# @param data        A data.frame to evaluate the selection against.
# @param arg_nm      Character(1). Argument name shown in error messages.
# @param required    Logical(1). If TRUE, a NULL quosure → abort (missing).
#                    If FALSE (default), a NULL quosure → return NULL.
# @param class_none  Error class when 0 columns selected.
# @param class_multi Error class when > 1 column selected.
# @return Character(1) column name, or NULL.
#' @noRd
.resolve_single_col <- function(
  expr,
  data,
  arg_nm,
  required = FALSE,
  class_none = "surveycore_error_design_var_missing",
  class_multi = "surveycore_error_design_var_missing",
  call = rlang::caller_call()
) {
  if (rlang::quo_is_null(expr)) {
    if (required) {
      cli::cli_abort(
        c("x" = "{.arg {arg_nm}} is required but was not provided."),
        class = class_none,
        call = call
      )
    }
    return(NULL)
  }

  cols <- .eval_select_typed(expr, data, arg_nm, call = call)

  if (length(cols) == 0L) {
    cli::cli_abort(
      c("x" = "{.arg {arg_nm}} matched no columns in {.arg data}"),
      class = class_none,
      call = call
    )
  }

  if (length(cols) > 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg {arg_nm}} must select exactly one column, ",
          "not {length(cols)}"
        )
      ),
      class = class_multi,
      call = call
    )
  }

  names(cols)
}


# ── Internal design-variable helpers ─────────────────────────────────────────

#' Get design variable column names
#'
#' Returns a flat character vector of all design-variable column names
#' (ids, weights, strata, fpc) for any survey design class. `NULL` entries
#' are dropped; names are unique. Exported for use by extension packages
#' (e.g., `surveytidy`); not intended for end users.
#'
#' @param design A survey design object (`survey_base` subclass).
#' @return A character vector of column names.
#' @export
.get_design_vars_flat <- function(design) {
  if (S7::S7_inherits(design, survey_taylor)) {
    unique(c(
      design@variables$ids,
      design@variables$weights,
      design@variables$strata,
      design@variables$fpc
    ))
  } else if (S7::S7_inherits(design, survey_replicate)) {
    unique(c(
      design@variables$weights,
      design@variables$repweights
    ))
  } else if (S7::S7_inherits(design, survey_twophase)) {
    p1 <- design@variables$phase1
    p2 <- design@variables$phase2
    p2_cols <- if (!is.null(p2)) {
      unlist(p2[!vapply(p2, is.null, logical(1L))], use.names = FALSE)
    } else {
      # nocov — p2 is always a list (both constructors initialize it)
      character(0L)
    }
    unique(c(
      p1$ids,
      p1$weights,
      p1$strata,
      p1$fpc,
      p2_cols,
      design@variables$subset
    ))
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    unique(c(design@variables$weights))
  } else {
    character(0L) # nocov — defensive: all known types handled above
  }
}

# Return a named list mapping slot names to column name(s).
# Slots whose value is NULL are omitted from the result.
# unlist()ing the result gives all design variable names.
# Used by surveytidy dplyr verbs (rename, select) for slot-level granularity
# and by conversion methods to identify which role each column plays.
#' @noRd
.get_design_vars <- function(design) {
  if (S7::S7_inherits(design, survey_taylor)) {
    Filter(
      Negate(is.null),
      list(
        ids = design@variables$ids,
        weights = design@variables$weights,
        strata = design@variables$strata,
        fpc = design@variables$fpc
      )
    )
  } else if (S7::S7_inherits(design, survey_replicate)) {
    Filter(
      Negate(is.null),
      list(
        weights = design@variables$weights,
        repweights = design@variables$repweights
      )
    )
  } else if (S7::S7_inherits(design, survey_twophase)) {
    p1 <- design@variables$phase1
    p2 <- design@variables$phase2
    raw <- list(
      ids = p1$ids,
      weights = p1$weights,
      strata = p1$strata,
      fpc = p1$fpc,
      ids2 = if (!is.null(p2)) p2$ids else NULL,
      strata2 = if (!is.null(p2)) p2$strata else NULL,
      probs2 = if (!is.null(p2)) p2$probs else NULL,
      fpc2 = if (!is.null(p2)) p2$fpc else NULL,
      subset = design@variables$subset
    )
    Filter(Negate(is.null), raw)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    Filter(
      Negate(is.null),
      list(weights = design@variables$weights)
    )
  } else {
    list() # nocov — defensive: all known types handled above
  }
}


# ── Internal: constructor attribute promotion ────────────────────────────────

# Promote a weighting_history attribute from a data frame to a metadata object.
# Called by .metadata_from_data() below. Returns the metadata object unchanged
# when the attribute is absent or is not a non-empty list.
#
# @param data     A data.frame (may or may not have "weighting_history" attr).
# @param metadata A survey_metadata object (already populated by
#                 .extract_haven_metadata()).
# @return The survey_metadata object, with @weighting_history set if present.
#' @noRd
.promote_weighting_history <- function(data, metadata) {
  history <- attr(data, "weighting_history", exact = TRUE)
  if (is.list(history) && length(history) > 0L) {
    metadata@weighting_history <- history
  }
  metadata
}


# Build the metadata of a new design from a data frame. The three
# constructors that take a data frame (as_survey, as_survey_replicate,
# as_survey_nonprob) call this one helper, so they read the same attributes.
# as_survey_twophase() and as_survey_collection() take built designs and keep
# the metadata those designs hold.
#
# The call does not change `data`. The constructor removes the copied
# attributes afterwards with .remove_promoted_attrs().
#
# @param data A data.frame.
# @return A survey_metadata object.
#' @noRd
.metadata_from_data <- function(data) {
  metadata <- .extract_haven_metadata(data)
  metadata <- .promote_weighting_history(data, metadata)
  metadata <- .promote_dataset_metadata(data, metadata)
  metadata <- .promote_transformations(data, metadata)
  .promote_column_flags(data, metadata)
}


# The column attribute that holds one transformation record. surveytidy's
# recode functions write it when they run on a plain data frame. surveycore
# reads it by name, so it needs no dependency on surveytidy (issue #386).
# The record format is documented under `transformations` in survey_metadata
# (R/core-classes.R).
.transformation_attr <- "surveytidy_recode"


# Copy each column's transformation record into metadata@transformations.
# A record that .as_transformation_record() refuses is not copied. One
# warning names every column whose record was refused. Construction never
# fails because of a record.
#
# @param data     A data.frame.
# @param metadata A survey_metadata object.
# @return The survey_metadata object. Unchanged when no column has the
#   attribute.
#' @noRd
.promote_transformations <- function(data, metadata) {
  records <- metadata@transformations
  dropped <- character(0)

  for (col in names(data)) {
    raw <- attr(data[[col]], .transformation_attr, exact = TRUE)
    if (is.null(raw)) {
      next
    }
    record <- .as_transformation_record(raw, data[[col]], col)
    if (is.null(record)) {
      dropped <- c(dropped, col)
    } else {
      records[[col]] <- record
    }
  }

  if (length(dropped) > 0L) {
    n_dropped <- length(dropped)
    cli::cli_warn(
      c(
        "!" = paste0(
          "{n_dropped} transformation record{?s} {?was/were} malformed ",
          "and not copied: {.field {dropped}}."
        ),
        "i" = paste0(
          "A record is a list whose {.field fn} is a single string. The ",
          "optional fields are {.field source_cols} (or {.field var}), ",
          "{.field expr}, {.field output_type} and {.field description}."
        ),
        "v" = paste0(
          "Fix or remove the {.code surveytidy_recode} attribute on ",
          "{cli::qty(n_dropped)}{?that/those} column{?s}."
        )
      ),
      class = "surveycore_warning_transformation_dropped"
    )
  }

  if (length(records) > 0L) {
    metadata@transformations <- records
  }
  metadata
}


# Turn one column attribute into a transformation record with the five fields
# of @transformations, in this order: fn, source_cols, expr, output_type,
# description. surveytidy 0.6.2 writes only fn, var and description, so:
#   - source_cols falls back to the older `var` field, then to character(0);
#   - expr falls back to the column name, because the call that built the
#     column is not known here;
#   - output_type falls back to "factor" or "vector" from the column itself.
# description stays a NULL element when it is not set, as surveytidy's
# mutate() writes it.
#
# Fields are read with [[ ]] so that no partial name matches.
#
# @param raw The attribute value.
# @param x   The column.
# @param col character(1). The column name.
# @return A list, or NULL when the record is malformed.
#' @noRd
.as_transformation_record <- function(raw, x, col) {
  if (!is.list(raw)) {
    return(NULL)
  }

  fn <- raw[["fn"]]
  source_cols <- raw[["source_cols"]] %||% raw[["var"]] %||% character(0)
  expr <- raw[["expr"]] %||% col
  output_type <- raw[["output_type"]] %||%
    (if (is.factor(x)) "factor" else "vector")
  description <- raw[["description"]]

  ok <- .is_one_string(fn) &&
    is.character(source_cols) &&
    !anyNA(source_cols) &&
    is.character(expr) &&
    length(expr) > 0L &&
    !anyNA(expr) &&
    .is_one_string(output_type) &&
    output_type %in% c("factor", "vector") &&
    (is.null(description) || .is_one_string(description))
  if (!ok) {
    return(NULL)
  }

  list(
    fn = fn,
    source_cols = source_cols,
    expr = expr,
    output_type = output_type,
    description = description
  )
}


# TRUE when x is a single non-NA string.
.is_one_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x)
}


# The three column attributes that set_higher_is(), set_reverse_coded() and
# set_sata() write on a plain data frame. Each has a survey_metadata property
# of the same name (issue #425).
.column_flag_attrs <- c("higher_is", "reverse_coded", "sata")


# Copy each column's higher_is, reverse_coded and sata attribute into the
# metadata property of the same name. A valid value is:
#   - higher_is: one of .higher_is_values;
#   - reverse_coded, sata: a single TRUE or FALSE. TRUE is copied. FALSE is
#     not, because an absent key already means "not reverse-coded" or
#     "not SATA", and the setters store no FALSE.
# An invalid value is not copied. One warning names every refused attribute.
# Construction never fails because of a flag, as for the transformation
# records above (issue #386).
#
# @param data     A data.frame.
# @param metadata A survey_metadata object.
# @return The survey_metadata object. Unchanged when no column has a flag.
#' @noRd
.promote_column_flags <- function(data, metadata) {
  dropped <- character(0)

  for (a in .column_flag_attrs) {
    values <- S7::prop(metadata, a)
    for (col in names(data)) {
      raw <- attr(data[[col]], a, exact = TRUE)
      if (is.null(raw)) {
        next
      }
      if (a == "higher_is") {
        ok <- .is_one_string(raw) && raw %in% .higher_is_values
      } else {
        ok <- is.logical(raw) && length(raw) == 1L && !is.na(raw)
      }
      if (!ok) {
        dropped <- c(dropped, paste0(col, " (", a, ")"))
      } else if (!isFALSE(raw)) {
        values[[col]] <- raw
      }
    }
    if (length(values) > 0L) {
      S7::prop(metadata, a) <- values
    }
  }

  if (length(dropped) > 0L) {
    n_dropped <- length(dropped)
    allowed <- .higher_is_values
    cli::cli_warn(
      c(
        "!" = paste0(
          "{n_dropped} column attribute{?s} {?was/were} invalid ",
          "and not copied: {.field {dropped}}."
        ),
        "i" = paste0(
          "{.code higher_is} must be {.or {.val {allowed}}}. ",
          "{.code reverse_coded} and {.code sata} must be {.code TRUE} ",
          "or {.code FALSE}."
        ),
        "v" = paste0(
          "Fix or remove {cli::qty(n_dropped)}{?that/those} ",
          "attribute{?s}."
        )
      ),
      class = "surveycore_warning_column_attr_dropped"
    )
  }

  metadata
}


# The column attributes .metadata_from_data() copies into the metadata: the
# transformation record (issue #386) and the three flags (issue #425).
.promoted_column_attrs <- c(.transformation_attr, .column_flag_attrs)


# Remove the promoted attributes from every column of `data`. The
# constructors call this after .metadata_from_data(), so the metadata holds
# the only copy of each value, and a later surveytidy::mutate() finds
# nothing to copy again (issue #386). An invalid value is removed too. Other
# column attributes, such as `label`, stay.
#
# @param data A data.frame.
# @return `data`, with the attributes removed.
#' @noRd
.remove_promoted_attrs <- function(data) {
  for (j in seq_along(data)) {
    for (a in .promoted_column_attrs) {
      if (!is.null(attr(data[[j]], a, exact = TRUE))) {
        attr(data[[j]], a) <- NULL
      }
    }
  }
  data
}


# The two fixed "expected value" strings the DM-7a message reports. Date keys
# accept a wider set of inputs than the four character keys, so the sentence
# has to differ.
#
# @param key character(1). One of .dataset_metadata_keys.
# @return character(1).
#' @noRd
.dataset_expected_text <- function(key) {
  if (key %in% .dataset_date_keys) {
    return("a Date scalar or an ISO 8601 date string (YYYY-MM-DD)")
  }
  "a single non-NA character string"
}


# Report ONE dropped dataset attribute as a warning. The four message variants
# are rows DM-7a to DM-7d of plans/error-messages.md, and the variant is chosen
# by .read_dataset_attributes(), not here:
#
#   "a" — a canonical attribute whose value is wrong-typed, NA, unparseable, or
#         longer than 1. The message reports what was expected and what came.
#   "b" — a canonical attribute with a zero-length value. Its own variant,
#         because there is no class or length worth reporting back.
#   "c" — the coerced date pair is reversed. ONE warning covers BOTH keys.
#   "d" — the legacy `dates` attribute with any invalid value. It takes
#         precedence over "a" and "b", so the remedy names set_field_period()
#         rather than the rejected legacy name.
#
# @param entry One element of the `dropped` report of
#   .read_dataset_attributes().
# @return Invisibly, NULL. Called for the warning.
#' @noRd
.warn_dataset_metadata_dropped <- function(entry) {
  key <- entry$key
  value <- entry$value

  bullets <- if (identical(entry$variant, "b")) {
    c(
      "!" = paste0(
        "Dataset attribute {.field {key}} has a zero-length value and was ",
        "not promoted."
      ),
      "v" = "Set a single non-NA value, or remove the attribute."
    )
  } else if (identical(entry$variant, "c")) {
    start <- format(entry$start)
    end <- format(entry$end)
    c(
      "!" = paste0(
        "Dataset attributes {.field field_start} and {.field field_end} are ",
        "reversed ({start} is after {end}); neither was promoted."
      ),
      "v" = paste0(
        "Correct the dates on the data frame, or set them later with ",
        "{.fn set_field_dates}."
      )
    )
  } else if (identical(entry$variant, "d")) {
    c(
      "!" = paste0(
        "Legacy dataset attribute {.field dates} has an invalid value and ",
        "was not promoted to {.val field_period}."
      ),
      "v" = "Set the period with {.fn set_field_period}."
    )
  } else {
    expected <- .dataset_expected_text(key)
    c(
      "!" = paste0(
        "Dataset attribute {.field {key}} has an invalid value and was not ",
        "promoted."
      ),
      "i" = paste0(
        "Expected {expected}; got {.cls {class(value)[[1L]]}} of length ",
        "{length(value)}."
      ),
      "v" = paste0(
        "Fix the attribute on the data frame, or set the key later with ",
        "{.fn set_dataset_metadata}."
      )
    )
  }

  cli::cli_warn(
    bullets,
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  invisible(NULL)
}


# Promote the seven recognized whole-data-frame dataset attributes into
# metadata@dataset_metadata. Called by .metadata_from_data() above, after
# .promote_weighting_history().
#
# The attribute read, the value rules, and the drop classification all live in
# .read_dataset_attributes() (further down this file). This function adds
# exactly two things: it writes the surviving values, and it reports each
# dropped key as one warning.
#
# Two hard contracts:
#   - It NEVER errors. Construction must never fail because of a bad label, so
#     every rejected value is skipped and reported as a warning instead. The
#     property write below cannot raise the survey_metadata validator either:
#     the reader returns only coerced values under canonical key names, with
#     unique names and a non-reversed date pair, which is exactly what the
#     validator accepts.
#   - It NEVER modifies `data`. Promotion copies; the original attributes stay
#     on the data frame the constructor stores in @data.
#
# @param data     A data.frame (may carry none, some, or all seven attributes).
# @param metadata A survey_metadata object (already populated by
#                 .extract_haven_metadata()).
# @return The survey_metadata object, with @dataset_metadata set when at least
#   one attribute survived. Returned unchanged when none did, so a data frame
#   with no recognized attribute leaves the object byte-identical.
#' @noRd
.promote_dataset_metadata <- function(data, metadata) {
  found <- .read_dataset_attributes(data)

  for (entry in found$dropped) {
    .warn_dataset_metadata_dropped(entry)
  }

  if (length(found$values) > 0L) {
    metadata@dataset_metadata <- found$values
  }

  metadata
}


# ── Internal: higher_is values ────────────────────────────────────────────────
#
# The three values a higher_is entry may hold. "neutral" marks an ordinal item
# whose higher values have no valence (issue #387). Read by the
# survey_metadata validator (R/core-classes.R) and by set_higher_is()
# (R/core-metadata.R), so it lives here per the 2+-files rule.
.higher_is_values <- c("better", "worse", "neutral")

# ── Internal: dataset-level metadata ──────────────────────────────────────────
#
# The dataset metadata key vocabulary is CLOSED: exactly these six keys are
# valid, and this vector is their canonical order. Read by the survey_metadata
# validator (R/core-classes.R) and by the dataset metadata setters and
# extractors (R/core-metadata.R), so it lives here per the 2+-files rule.
.dataset_metadata_keys <- c(
  "survey_name",
  "data_name",
  "vendor",
  "field_start",
  "field_end",
  "field_period"
)

# The two date-typed keys. The other four keys are character(1).
.dataset_date_keys <- c("field_start", "field_end")

# The pre-1.2.0 attribute name for the prose field period. The attribute reader
# recognizes exactly seven whole-data-frame names: the six canonical keys above,
# then this one. surveycore claims no attribute name beyond those seven — every
# other attribute is ignored entirely, never promoted and never warned about.
.dataset_legacy_period_attr <- "dates"


# Return metadata@dataset_metadata, or list() when the stored S7 class predates
# the property. An object restored from a .rds/.rda file written by surveycore
# <= 1.1.0 carries a frozen copy of the old class, so reading the property
# directly would raise S7's "Can't find property" error. Every read path in the
# package goes through here, so reads on such an object succeed and report no
# dataset metadata.
#
# @param metadata A survey_metadata object.
# @return The stored named list, or list() when the property is absent.
#' @noRd
.dataset_metadata_or_empty <- function(metadata) {
  if (!"dataset_metadata" %in% S7::prop_names(metadata)) {
    return(list())
  }
  metadata@dataset_metadata
}


# Coerce one candidate field-date value to a Date scalar.
#
# Accepts a non-NA Date of length 1, or a character(1) that is strict ISO 8601:
# it must parse with format = "%Y-%m-%d" to a non-NA date AND round-trip
# through format(). The round-trip is what rejects "2026-2-1", which as.Date()
# would otherwise accept. "2026/02/10", timestamps, and the impossible
# "2026-02-30" all fail on the parse.
#
# as.Date() is wrapped in tryCatch(), so no base condition ever surfaces to the
# caller — a bad value is reported by this function's own callers, in the
# surveycore register.
#
# @param value The candidate value.
# @return A Date of length 1 on success, NULL on failure.
#' @noRd
.coerce_field_date <- function(value) {
  if (inherits(value, "Date")) {
    if (length(value) == 1L && !is.na(value)) {
      return(value)
    }
    return(NULL)
  }

  if (!is.character(value) || length(value) != 1L || is.na(value)) {
    return(NULL)
  }

  parsed <- tryCatch(
    as.Date(value, format = "%Y-%m-%d"),
    error = function(cnd) NULL,
    warning = function(cnd) NULL
  )
  if (is.null(parsed) || length(parsed) != 1L || is.na(parsed)) {
    return(NULL)
  }
  if (!identical(format(parsed, "%Y-%m-%d"), value)) {
    return(NULL)
  }
  parsed
}


# Classify why a dataset metadata value failed the canonical value table. The
# three reasons drive the promotion-warning variant a caller reports:
# "zero_length" is its own variant, and the other two share one.
#
# @param value The rejected value.
# @return character(1): "zero_length", "wrong_length", or "wrong_type".
#' @noRd
.dataset_value_reason <- function(value) {
  if (length(value) == 0L) {
    return("zero_length")
  }
  if (length(value) > 1L) {
    return("wrong_length")
  }
  "wrong_type"
}


# The single valid-key value checker for dataset metadata. Every path that
# writes or resolves a dataset metadata value goes through here, so the per-key
# type rules exist in exactly one place.
#
# @param key       character(1). One of .dataset_metadata_keys.
# @param value     The candidate value (never NULL — callers screen NULL first,
#                  because NULL means "delete", not "bad value").
# @param mode      "error" raises the typed error for the key and returns the
#                  coerced value on success. "skip" never raises: it returns
#                  list(value = <coerced value>, reason = NULL) on success and
#                  list(value = NULL, reason = <.dataset_value_reason()>) on
#                  failure, for the warn-and-skip callers (promotion, which
#                  warns on the reason, and the data-frame extract path, which
#                  ignores it).
# @param key_style How the error message names the offender. "val" renders the
#                  key as a value ({.val {key}}); "arg" renders it as a
#                  function argument ({.arg {key}}), which is what a wrapper
#                  whose argument name IS the key needs. Ignored in "skip" mode,
#                  which renders no message.
# @param call      Passed to cli_abort() so the error reports the user-facing
#                  caller rather than this helper.
# @return In "error" mode, the coerced value, or an error. In "skip" mode, a
#         two-element list; see @param mode.
#
# Date branch note: BOTH modes route through .coerce_field_date(), so a
# strict-ISO character(1) is accepted everywhere and stored as a Date. The
# survey_metadata validator narrows to Date on its own side, which is what
# keeps the class layer rejecting a STORED ISO string.
#' @noRd
.check_dataset_key_value <- function(
  key,
  value,
  mode = c("error", "skip"),
  key_style = c("val", "arg"),
  call = rlang::caller_env()
) {
  mode <- match.arg(mode)
  key_style <- match.arg(key_style)
  is_date_key <- key %in% .dataset_date_keys

  coerced <- if (is_date_key) {
    .coerce_field_date(value)
  } else if (.is_one_string(value)) {
    value
  } else {
    NULL
  }

  if (!is.null(coerced)) {
    if (mode == "skip") {
      return(list(value = coerced, reason = NULL))
    }
    return(coerced)
  }

  if (mode == "skip") {
    return(list(value = NULL, reason = .dataset_value_reason(value)))
  }

  if (is_date_key) {
    lead <- if (key_style == "arg") "{.arg {key}}" else "{.val {key}}"
    bullets <- c(
      "x" = paste0(
        lead,
        " must be a Date scalar or an ISO 8601 date string ",
        "(YYYY-MM-DD), not {.cls {class(value)[[1L]]}} of length ",
        "{length(value)}."
      ),
      "i" = "Got {.val {value}}."
    )
    if (length(value) == 1L && is.na(value)) {
      bullets <- c(bullets, "i" = "The value is NA.")
    }
    cli::cli_abort(
      bullets,
      class = "surveycore_error_field_date_invalid",
      call = call
    )
  }

  cli::cli_abort(
    c(
      "x" = paste0(
        "Dataset metadata key {.val {key}} must be a single non-NA ",
        "character string, not {.cls {class(value)[[1L]]}} of length ",
        "{length(value)}."
      ),
      "v" = paste0(
        "Supply a single non-NA character value, or {.code NULL} to ",
        "delete the key."
      )
    ),
    class = "surveycore_error_dataset_metadata_bad_type",
    call = call
  )
}


# Read the seven recognized whole-data-frame attributes and apply the canonical
# value table in warn-and-skip mode. Never errors, never warns, never modifies
# `data`. Promotion reports the `dropped` entries as warnings; the data-frame
# extract path ignores them, because extractors never warn.
#
# Read order is the canonical key order for the six canonical names, then the
# legacy "dates" name, which lands in field_period ONLY when the field_period
# attribute is absent. A present-but-invalid field_period stops the fallback:
# repairing from a legacy name would hide the invalid value.
#
# @param data A data.frame.
# @return list(values = <coerced named list in canonical key order>,
#              dropped = <named report, one entry per skipped key>).
#         Each dropped entry carries `variant`, one of:
#           "a" — a canonical attribute with a wrong-typed, NA, unparseable, or
#                 length > 1 value
#           "b" — a canonical attribute with a zero-length value
#           "c" — the coerced date pair is reversed; BOTH dates were dropped
#           "d" — the legacy "dates" attribute with ANY invalid value
#         plus `key` (the name or names dropped), `reason`, and either the raw
#         `value` or, for variant "c", the coerced `start` and `end`.
#' @noRd
.read_dataset_attributes <- function(data) {
  values <- list()
  dropped <- list()

  # Steps 1-6: the six canonical attribute names, in canonical order.
  for (key in .dataset_metadata_keys) {
    raw <- attr(data, key, exact = TRUE)
    if (is.null(raw)) {
      next
    }
    checked <- .check_dataset_key_value(key, raw, mode = "skip")
    if (is.null(checked$reason)) {
      values[[key]] <- checked$value
      next
    }
    dropped[[key]] <- list(
      variant = if (identical(checked$reason, "zero_length")) "b" else "a",
      key = key,
      value = raw,
      reason = checked$reason
    )
  }

  # Step 7: the legacy "dates" attribute, only when the field_period attribute
  # is absent — absent meaning attr(..., exact = TRUE) returns NULL.
  if (is.null(attr(data, "field_period", exact = TRUE))) {
    raw <- attr(data, .dataset_legacy_period_attr, exact = TRUE)
    if (!is.null(raw)) {
      checked <- .check_dataset_key_value("field_period", raw, mode = "skip")
      if (is.null(checked$reason)) {
        values[["field_period"]] <- checked$value
      } else {
        dropped[[.dataset_legacy_period_attr]] <- list(
          variant = "d",
          key = .dataset_legacy_period_attr,
          value = raw,
          reason = checked$reason
        )
      }
    }
  }

  # The pair rule runs on the COERCED values, so "2026-03-04" and "2026-02-10"
  # are compared as dates. A reversed pair drops both keys, because the
  # validator would reject the pair and promotion must never write it.
  start <- values[["field_start"]]
  end <- values[["field_end"]]
  if (!is.null(start) && !is.null(end) && start > end) {
    dropped[["field_dates"]] <- list(
      variant = "c",
      key = .dataset_date_keys,
      start = start,
      end = end,
      reason = "reversed"
    )
    values[["field_start"]] <- NULL
    values[["field_end"]] <- NULL
  }

  list(
    values = values[intersect(.dataset_metadata_keys, names(values))],
    dropped = dropped
  )
}


# ── Weights from fpc (issue #447) ───────────────────────────────────────────
#
# With no weights or probs, as_survey() derives the weights from fpc when
# fpc covers every ids stage with finite numeric values. The weight is the
# product over stages of population size / sample size, where the sample
# size counts the distinct units of a stage within their stratum (stage 1)
# or parent cluster (later stages). A fraction fpc gives population size =
# sample size / fraction, so its stage weight is 1 / fraction. This is the
# weight survey::svydesign() derives from fpc (survey:::as.fpc() and
# weights.survey_fpc()). survey refuses fpc on fewer stages and an infinite
# population size; surveycore keeps weight 1 there, as before #447.
# Used by as_survey() and update_design().

# TRUE when fpc gives the weights: one finite numeric column per stage.
#' @noRd
.fpc_gives_weights <- function(data, ids_vars, fpc_vars) {
  if (length(fpc_vars) < max(1L, length(ids_vars))) {
    return(FALSE)
  }
  all(vapply(
    fpc_vars,
    function(v) is.numeric(data[[v]]) && all(is.finite(data[[v]])),
    logical(1L)
  ))
}

# The weights fpc gives; the caller has checked .fpc_gives_weights().
#' @noRd
.weights_from_fpc <- function(data, vars) {
  fpcs <- .build_cluster_matrices(data, vars)$fpcs
  stage_weights <- fpcs$popsize / fpcs$sampsize
  apply(stage_weights, 1L, prod)
}

#' @noRd
.warn_weights_from_fpc <- function() {
  cli::cli_warn(
    c(
      "!" = "No weights provided.",
      "i" = paste0(
        "Weights derived from {.arg fpc} as population size / sample ",
        "size at each stage, as {.fn survey::svydesign} does."
      ),
      "v" = "Supply {.arg weights} or {.arg probs} to set the weights."
    ),
    class = "surveycore_warning_weights_from_fpc"
  )
}


# ── .group_codes() ──────────────────────────────────────────────────────────
#
# Dense integer codes 1..G for the distinct rows of one or more vectors of
# the same length. The codes are the codes of
# as.integer(interaction(..., drop = TRUE)): the last vector varies slowest,
# and each vector sorts as factor() sorts it (a factor by its levels, a
# character vector in the locale's order). vctrs hashes the values, so no
# row goes through the as.character() call that factor() makes; only the G
# distinct keys are sorted.
#
# The order matters. .svy_onestage() adds the strata in code order and names
# a lonely stratum by its code, so other codes would change the last digits
# of a variance and the text of the lonely-PSU error.
#' @noRd
.group_codes <- function(...) {
  cols <- list(...)
  key <- if (length(cols) == 1L) {
    cols[[1L]]
  } else {
    vctrs::new_data_frame(
      stats::setNames(cols, paste0("v", seq_along(cols)))
    )
  }
  id <- vctrs::vec_group_id(key)
  # id numbers the groups in order of first appearance; `first` is the row
  # where each group first appears, so key[first] lists the groups by id.
  first <- vctrs::vec_unique_loc(id)
  ord <- do.call(order, rev(lapply(cols, function(col) col[first])))
  code <- integer(length(ord))
  code[ord] <- seq_along(ord)
  code[id]
}


# ── .build_cluster_matrices() ───────────────────────────────────────────────
#
# Build the clusters, strata, and FPC matrices needed by the multi-stage
# Taylor variance engine (.svy_recvar / .svy_multistage) for k >= 1 stages.
#
# Called from the Taylor and two-phase variance code, the analysis helpers,
# glm.R and core-constructors.R, so it lives in utils.R (code-style.md).
#
# @param data A data.frame (the @data from the survey design object).
# @param vars A list (the @variables from the survey design object).
# @return A named list: clusters_mat (integer matrix n x k),
#   strata_mat (integer matrix n x k), fpcs (list with sampsize and
#   popsize matrices). Each column of clusters_mat and strata_mat holds dense
#   codes 1..G, numbered as .group_codes() numbers them, so a caller can use
#   a column as a group index (rowsum(), tabulate()) without recoding it.
#' @noRd
.build_cluster_matrices <- function(data, vars) {
  n <- nrow(data)

  # Step 1: Determine number of stages
  k <- max(1L, if (!is.null(vars$ids)) length(vars$ids) else 0L)

  # Step 2: Build stage-1 stratum vector
  strata_id <- if (!is.null(vars$strata)) {
    data[[vars$strata]]
  } else {
    rep(1L, n)
  }

  # Step 3: Build clusters matrix (k columns)

  # Column 1 — stage-1 PSU IDs (with nest adjustment)
  psu_id <- if (!is.null(vars$ids)) {
    raw_ids <- data[[vars$ids[[1L]]]]
    if (isTRUE(vars$nest) && !is.null(vars$strata)) {
      .group_codes(strata_id, raw_ids)
    } else {
      .group_codes(raw_ids)
    }
  } else {
    seq_len(n) # each row is its own PSU
  }

  # Columns 2..k — sub-unit IDs, made unique within the parent unit
  # IMPORTANT: Never use `2:k` directly. In R, `2:1` evaluates to c(2L, 1L),
  # not an empty vector. The `if (k > 1L)` guard is mandatory.
  extra_cols <- if (k > 1L) {
    cols <- vector("list", k - 1L)
    prev_col <- psu_id
    for (j in seq(2L, k)) {
      cur_col <- .group_codes(prev_col, data[[vars$ids[[j]]]])
      cols[[j - 1L]] <- cur_col
      prev_col <- cur_col
    }
    cols
  } else {
    list()
  }

  clusters_mat <- matrix(
    data = c(psu_id, unlist(extra_cols)),
    nrow = n,
    ncol = k
  )

  # Step 4: Build strata matrix (k columns)
  # Column 1: strata_id (integer-coded)
  # Column j (j = 2..k): parent cluster ID = clusters_mat[, j-1]
  strata_col1 <- .group_codes(strata_id)
  extra_strata <- if (k > 1L) {
    lapply(seq(2L, k), function(j) clusters_mat[, j - 1L])
  } else {
    list()
  }
  strata_mat <- matrix(
    data = c(strata_col1, unlist(extra_strata)),
    nrow = n,
    ncol = k
  )

  # Step 5: Build sampsize matrix (k columns)
  sampsize_cols <- vector("list", k)
  for (j in seq_len(k)) {
    parent_j <- if (j == 1L) {
      strata_col1
    } else {
      clusters_mat[, j - 1L]
    }
    # The first row of each (parent, unit) pair counts that unit once for
    # its parent. The parent codes are dense, so tabulate() counts them.
    first <- vctrs::vec_unique_loc(
      vctrs::new_data_frame(list(p = parent_j, c = clusters_mat[, j]))
    )
    units_per_parent <- tabulate(parent_j[first], nbins = max(0L, parent_j))
    sampsize_cols[[j]] <- units_per_parent[parent_j]
  }
  sampsize_mat <- matrix(
    data = unlist(sampsize_cols),
    nrow = n,
    ncol = k
  )

  # Step 6: Build popsize matrix (k columns or NULL)
  if (is.null(vars$fpc)) {
    popsize_mat <- NULL
  } else {
    n_fpc <- length(vars$fpc)
    popsize_cols <- vector("list", k)
    for (j in seq_len(k)) {
      if (j <= n_fpc) {
        fpc_vals <- data[[vars$fpc[[j]]]]
        if (any(fpc_vals > 1, na.rm = TRUE)) {
          # values > 1 are population sizes
          popsize_cols[[j]] <- as.numeric(fpc_vals)
        } else {
          # values in (0,1] are sampling fractions -> convert
          popsize_cols[[j]] <- as.numeric(
            sampsize_cols[[j]] / fpc_vals
          )
        }
      } else {
        # stages beyond n_fpc get Inf (infinite sub-population)
        popsize_cols[[j]] <- rep(Inf, n)
      }
    }
    popsize_mat <- matrix(
      data = unlist(popsize_cols),
      nrow = n,
      ncol = k
    )
  }

  fpcs <- list(sampsize = sampsize_mat, popsize = popsize_mat)

  # Internal consistency assertion
  stopifnot(
    NCOL(clusters_mat) == k,
    NROW(clusters_mat) == n,
    NCOL(strata_mat) == k,
    NROW(strata_mat) == n,
    NCOL(fpcs$sampsize) == k,
    NROW(fpcs$sampsize) == n,
    is.null(fpcs$popsize) ||
      (NCOL(fpcs$popsize) == k && NROW(fpcs$popsize) == n)
  )

  list(
    clusters_mat = clusters_mat,
    strata_mat = strata_mat,
    fpcs = fpcs
  )
}


# ── Pair variance helpers ────────────────────────────────────────────────────
#
# Shared by .vcov_pair_taylor(), .vcov_pair_replicate() and
# .vcov_pair_twophase(), which give get_corr(), get_covariance() and
# get_variance() the moments (Var(X), Cov(X, Y), Var(Y)) of a pair and their
# 3x3 meta-vcov.

# The pair domain of `x` and `y`: the 0/1 mask (the domain and, with
# na.rm = TRUE, the rows where both values are present), its row count and
# its weight total.
#' @noRd
# nolint next: object_name_linter.
.pair_domain <- function(x, y, w, domain, na.rm) {
  mask <- if (na.rm) domain * as.numeric(!is.na(x) & !is.na(y)) else domain
  list(mask = mask, n = as.integer(sum(mask)), w_d = sum(w * mask))
}

# Weighted moments of a pair over the pair domain: the means, the centred
# values (0 where mask is 0) and Var(X), Cov(X, Y), Var(Y). `mask` is the
# n-length 0/1 pair mask on a full route, or the scalar 1 when `w`, `x`
# and `y` hold the pair rows only. Multiplying by 1 changes no value, so
# both calls give the same moments.
#' @noRd
.pair_moments <- function(w, x, y, mask, w_d) {
  xbar <- sum(w * mask * x) / w_d
  ybar <- sum(w * mask * y) / w_d
  cx <- mask * (x - xbar)
  cy <- mask * (y - ybar)
  list(
    a = sum(w * cx^2) / w_d,
    b = sum(w * cx * cy) / w_d,
    c = sum(w * cy^2) / w_d,
    cx = cx,
    cy = cy
  )
}

# Linearized influence of (Var(X), Cov(X, Y), Var(Y)):
#   infl_j_i = w_i * mask_i * (score_i - estimand_j) / w_d
#' @noRd
.pair_influence <- function(w, mask, m, w_d) {
  cbind(
    a = w * mask * (m$cx^2 - m$a) / w_d,
    b = w * mask * (m$cx * m$cy - m$b) / w_d,
    c = w * mask * (m$cy^2 - m$c) / w_d
  )
}

# The list a .vcov_pair_*() function returns. `sigma` defaults to the all-NA
# 3x3 meta-vcov of a pair with too few rows or no usable replicate.
#' @noRd
.pair_result <- function(
  a,
  b,
  c,
  n,
  n_weighted,
  sigma = matrix(NA_real_, 3L, 3L)
) {
  list(a = a, b = b, c = c, sigma = sigma, n = n, n_weighted = n_weighted)
}

# ── .twophase_var_score_matrix() ──────────────────────────────────────────────
#
# The p × p covariance of the columns of a score or influence matrix on a
# two-phase design: .twophasevar() of each column for the diagonal, then of
# each pair of columns through the polarization identity
# Cov(A,B) = (Var(A+B) - Var(A) - Var(B)) / 2. survey_glm() uses it for the
# meat of the sandwich and .vcov_pair_twophase() for the 3 × 3 covariance of
# (Var(X), Cov(X,Y), Var(Y)). The calls run in a fixed order: the diagonal
# from column 1 to p, then the pairs (1,2), (1,3), ..., (p-1,p).
#
# @param score_matrix n × p matrix, full length (0 for phase-1-only rows).
# @param design       A survey_twophase object.
# @param dropped      Logical full-length: rows dropped as NA, which leave
#                     the design as in survey's na.rm = TRUE (issue #485).
# @return p × p matrix.
#' @noRd
.twophase_var_score_matrix <- function(
  score_matrix,
  design,
  dropped = NULL,
  call = rlang::caller_env()
) {
  lonely_psu <- getOption("survey.lonely.psu", "remove")
  p <- ncol(score_matrix)
  meat <- matrix(0.0, p, p)

  # Diagonal: Var(col j)
  for (j in seq_len(p)) {
    meat[j, j] <- .twophasevar(
      score_matrix[, j],
      design,
      lonely_psu,
      dropped,
      call = call
    )
  }

  # Off-diagonal: use polarization identity
  if (p > 1L) {
    for (j in seq_len(p - 1L)) {
      for (k in (j + 1L):p) {
        sum_jk <- score_matrix[, j] + score_matrix[, k]
        cov_jk <- (.twophasevar(
          sum_jk,
          design,
          lonely_psu,
          dropped,
          call = call
        ) -
          meat[j, j] -
          meat[k, k]) /
          2
        meat[j, k] <- cov_jk
        meat[k, j] <- cov_jk
      }
    }
  }
  meat
}


# ── .get_data_for_select() ────────────────────────────────────────────────────
#
# Returns the data frame to pass to tidyselect::eval_select().
# For data frames, returns x directly. For survey objects, returns x@data.
# Two confirmed call sites: set_sata() and extract_sata().
#' @noRd
.get_data_for_select <- function(x) {
  if (is.data.frame(x)) x else x@data
}

# ── .compute_nonprob_scale() ──────────────────────────────────────────────────
#
# Computes the default variance scale factor for a survey_nonprob design.
# Used by as_survey_nonprob() when scale = NULL.
#
# Args:
#   type: character(1) — one of "bootstrap", "JK1", "JK2", "JKn"
#   R:    integer(1)   — number of replicates
#
# Returns:
#   numeric(1) — the default scale factor for the given type
#     bootstrap: 1/R  (per Wu 2022 / Chen et al. 2021)
#     JK1:       (R-1)/R
#     JK2:       1
#     JKn:       1
#' @noRd
.compute_nonprob_scale <- function(type, R) {
  switch(type, bootstrap = 1 / R, JK1 = (R - 1) / R, JK2 = 1, JKn = 1)
}

# ── .is_valid_rho() ───────────────────────────────────────────────────────────

# Used by R/core-constructors.R and R/methods-conversion.R (issue #243).
# TRUE when rho is one finite number in [0, 1) with no dim attribute;
# FALSE otherwise. Never errors. The dim() test refuses a 1 x 1 matrix and a
# 1 x 1 x 1 array, which pass every other test.
.is_valid_rho <- function(rho) {
  is.numeric(rho) &&
    is.null(dim(rho)) &&
    length(rho) == 1L &&
    is.finite(rho) &&
    rho >= 0 &&
    rho < 1
}

# ── .replicate_ignores_scale() ───────────────────────────────────────────────
#
# Returns TRUE for the replicate types whose scale survey::svrepdesign()
# computes itself and does not take from the caller. Call sites:
# as_survey_replicate() and .as_svydesign_replicate().
.replicate_ignores_scale <- function(type) {
  type %in% c("BRR", "Fay", "JK2", "ACS", "successive-difference")
}

# ── .replicate_ignores_rscales() ─────────────────────────────────────────────
#
# Returns TRUE for the replicate types whose rscales survey::svrepdesign()
# sets to rep(1, R) and does not take from the caller. Call sites:
# as_survey_replicate() and .as_svydesign_replicate().
.replicate_ignores_rscales <- function(type) {
  type %in% c("JK2", "ACS", "successive-difference")
}


# ── .set_call() ───────────────────────────────────────────────────────────────
#
# Stores `call` in the `call` property of an S7 object and returns the object.
# S7 1.0.0 drops a property named `call` that is passed to a class constructor
# or to S7::set_props(): its internal collect_dots() matches `call =` to its
# own formal (RConsortium/S7#798). A property assignment after construction
# stores the value, and the `call` properties are untyped, so the call is
# stored without being evaluated.
#
# `check = FALSE` skips the class validator. The constructor has just run it,
# and a second run would repeat its work and raise any warning twice. S7
# 0.2.2 and 1.0.0 both take the argument.
#
# Remove this helper, and pass `call =` to the constructor again, once
# surveycore requires an S7 version with that fix. Call sites: as_survey(),
# as_survey_replicate(), as_survey_twophase(), as_survey_nonprob() and
# survey_glm().
#' @noRd
.set_call <- function(obj, call) {
  S7::prop(obj, "call", check = FALSE) <- call
  obj
}


# ── .glm_se() ─────────────────────────────────────────────────────────────────
#
# Returns the coefficient standard errors of a survey_glm_fit: the square
# root of the diagonal of `vcov`, with negative entries set to 0 first.
#
# The sandwich vcov cannot have a negative diagonal, but a variance that is
# exactly 0 in theory comes out as a rounding error of either sign. One case
# is the intercept of `y ~ treats` when every reference-level `y` is the same
# value. With a negative entry, sqrt() returns NaN and raises "NaNs
# produced". The sign of the rounding error depends on the BLAS the host
# uses, so the warning came and went between ubuntu CI runs of one commit.
# .taylor_cell_se() in R/analysis-helpers.R clamps the same way.
#
# Call sites: clean() in R/glm-clean.R, and summary() and confint() for
# survey_glm_fit in R/glm-methods.R.
.glm_se <- function(vcov) {
  sqrt(pmax(diag(vcov), 0))
}

# ── .glm_fit_domain() ─────────────────────────────────────────────────────────
#
# The rows of design@data that survey_glm() passes to stats::glm(): the
# in-domain rows, and for a two-phase design only the phase-2 rows. A
# phase-1-only row has no outcome or predictor measurement.
#
# @param design survey_base.
# @return Logical vector, length nrow(design@data).
.glm_fit_domain <- function(design) {
  domain_mask <- .apply_domain(design)
  if (S7::S7_inherits(design, survey_twophase)) {
    domain_mask <- domain_mask & design@data[[design@variables$subset]]
  }
  domain_mask
}

# ── .glm_used_rows() ──────────────────────────────────────────────────────────
#
# The rows of the design data that a survey_glm() fit used: the rows from
# .glm_fit_domain() less the rows that na.action dropped. These are the rows
# an analysis built on the fit counts in its `n` column (#459).
#
# @param fit survey_glm_fit.
# @return Logical vector, length nrow(fit@design@data).
.glm_used_rows <- function(fit) {
  design <- fit@design
  domain_idx <- which(.glm_fit_domain(design))
  na_idx <- attr(stats::model.frame(fit@fit_), "na.action")
  if (!is.null(na_idx)) {
    domain_idx <- domain_idx[-na_idx]
  }
  used <- logical(nrow(design@data))
  used[domain_idx] <- TRUE
  used
}

# ── .corr_fisher_interval() ───────────────────────────────────────────────────
#
# The Fisher-z interval for a correlation, from r and the SE of r. The SE of
# atanh(r) is se / (1 - r^2) by the delta method (#450), and the interval is
# tanh(atanh(r) +/- z * se_z) with z from the standard normal.
#
# At |r| = 1 that is 0 / 0 or x / 0, and the bounds are r. A collinear pair
# (a variable and a rescaled copy) can land a few ulps below 1 with an SE of
# about 1e-9, which would give the interval (-1, 1); within 1e-12 of 1 is the
# same bound case. A missing SE keeps missing bounds.
#
# Call sites: get_corr() for its ci_low / ci_high columns, and
# confint.survey_result() for a get_corr() result, so the two agree (#458).
#
# @param r numeric. Correlations.
# @param se numeric. SEs of r, the same length as r.
# @param conf_level numeric(1) in (0, 1).
# @return list(ci_low, ci_high), each the length of r.
.corr_fisher_interval <- function(r, se, conf_level) {
  z_crit <- stats::qnorm((1 + conf_level) / 2)
  se_z <- se / (1 - r^2)
  ci_low <- tanh(atanh(r) - z_crit * se_z)
  ci_high <- tanh(atanh(r) + z_crit * se_z)
  at_bound <- !is.na(r) & !is.na(se) & 1 - abs(r) < 1e-12
  ci_low[at_bound] <- r[at_bound]
  ci_high[at_bound] <- r[at_bound]
  list(ci_low = ci_low, ci_high = ci_high)
}

# ── .validate_weights_finite() ────────────────────────────────────────────────
#
# Refuses an Inf in the main weight column (#402, plans/error-messages.md row
# IW-1). NA and NaN are left to .apply_na_weights() and
# .validate_weights_not_na() in R/core-validators.R (#413). Callers run their
# sign checks first, so -Inf never reaches this check. .validate_weights() in
# R/core-validators.R and the survey_taylor, survey_replicate and
# survey_nonprob validators in R/core-classes.R call it after those checks.
# The error names the caller's frame, as the sign checks do.
.validate_weights_finite <- function(
  weights_var,
  wt_col,
  call = rlang::caller_env()
) {
  n_bad <- sum(is.infinite(wt_col))
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Weight column {.field {weights_var}} has ",
          "{n_bad} infinite value{?s}."
        ),
        "i" = "All non-NA weights must be finite.",
        "v" = paste0(
          "Remove or replace rows where {.field {weights_var}} ",
          "is {.code Inf}."
        )
      ),
      class = "surveycore_error_weights_nonfinite",
      call = call
    )
  }
  invisible(TRUE)
}

# ── .validate_probs2() ────────────────────────────────────────────────────────
#
# Refuses a probs2 column that cannot give a finite, positive phase 2 weight
# (#414, plans/error-messages.md row TP-4). The column must be numeric, and
# in phase 2 rows every value must be finite and greater than 0: NA, NaN, Inf
# and values <= 0 are refused. A value above 1 stays valid, because
# survey::twophase() 4.5 and as_survey(probs = ) accept it. Phase 1-only rows
# are not checked: .compute_phase2_probs() sets them to 1.
# as_survey_twophase() in R/core-constructors.R and the survey_twophase
# validator in R/core-classes.R call it. The validator raises the missing
# column and non-logical subset errors first, so this check skips those cases.
.validate_probs2 <- function(
  probs2_var,
  subset_var,
  data,
  call = rlang::caller_env()
) {
  if (
    is.null(probs2_var) ||
      is.null(subset_var) ||
      !all(c(probs2_var, subset_var) %in% names(data))
  ) {
    return(invisible(TRUE))
  }

  probs2_col <- data[[probs2_var]]
  if (!is.numeric(probs2_col)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg probs2} column {.field {probs2_var}} must be numeric, ",
          "not {.cls {class(probs2_col)}}."
        ),
        "i" = "Phase 2 inclusion probabilities must be numbers.",
        "v" = "Supply a numeric column of phase 2 inclusion probabilities."
      ),
      class = "surveycore_error_probs2_invalid",
      call = call
    )
  }

  probs2_phase2 <- probs2_col[data[[subset_var]] %in% TRUE]
  # !is.finite() is TRUE for NA, so `!is.finite(p) | p <= 0` has no NA.
  n_bad <- sum(!is.finite(probs2_phase2) | probs2_phase2 <= 0)
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg probs2} column {.field {probs2_var}} has {n_bad} ",
          "invalid value{?s} in phase 2 rows."
        ),
        "i" = paste0(
          "Phase 2 inclusion probabilities must be finite and greater ",
          "than 0: no {.code NA}, {.code NaN}, {.code Inf}, 0 or negative ",
          "value."
        ),
        "v" = paste0(
          "Remove or replace the phase 2 rows where {.field {probs2_var}} ",
          "is not a positive number."
        )
      ),
      class = "surveycore_error_probs2_invalid",
      call = call
    )
  }
  invisible(TRUE)
}

# ── .validate_phase2_fpc_strata() ─────────────────────────────────────────────
#
# Refuses the ids2, strata2 and fpc2 values that survey::twophase() refuses
# when it builds the phase 2 design from the phase 2 rows. Issue #486: NA in
# strata2, NA in fpc2, and an fpc2 that mixes sampling fractions (< 1) and
# population sizes (> 1), as survey::as.fpc() does. Issue #516: NA in ids2.
# Issue #520: a strata2 value that phase 1 rows hold and no phase 2 row holds.
# Issue #521: an fpc2 of zero or below, and an fpc2 population below the
# stratum's phase 2 unit count. Issue #522: an fpc2 that is not numeric.
# Otherwise rows outside phase 2 are not checked; survey does not read them
# there. strata2 is the exception: issue #515 refuses an NA strata2 on any
# row, as survey::twophase() does ("Some phase-2 strata have zero sampling
# fraction" for a phase 1-only row). as_survey_twophase() and the
# survey_twophase validator both call it.
#
# `strata2_na_phase1_ok = TRUE` checks strata2 for NA on phase 2 rows only.
# The survey_twophase validator sets it when strata2 is the generated column
# ..surveycore_strata2..: from_svydesign() rebuilds a twophase2 object that
# has no stored phase 2 call from the values survey keeps on the phase 2
# rows, and survey keeps no strata2 for the other rows. survey built that
# object, so surveycore does not refuse it. as_survey_twophase() never sets
# it.
#' @noRd
.validate_phase2_fpc_strata <- function(
  phase2_vars,
  subset_var,
  data,
  strata2_na_phase1_ok = FALSE,
  call = rlang::caller_env()
) {
  if (is.null(subset_var) || !subset_var %in% names(data)) {
    return(invisible(TRUE))
  }
  in_ph2 <- data[[subset_var]] %in% TRUE
  .validate_phase2_ids(phase2_vars$ids, data, in_ph2, call)
  .validate_phase2_strata(
    phase2_vars$strata,
    data,
    in_ph2,
    strata2_na_phase1_ok,
    call
  )
  .validate_phase2_fpc(phase2_vars, data, in_ph2, call)
  invisible(TRUE)
}

# The ids2 check of .validate_phase2_fpc_strata(): no NA in phase 2 rows.
#' @noRd
.validate_phase2_ids <- function(ids2_var, data, in_ph2, call) {
  if (is.null(ids2_var) || !ids2_var %in% names(data)) {
    return(invisible(TRUE))
  }
  n_na <- sum(is.na(data[[ids2_var]][in_ph2]))
  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg ids2} column {.field {ids2_var}} has {n_na} ",
          "{.code NA} value{?s} in phase 2 rows."
        ),
        "i" = "Every phase 2 row needs a phase 2 cluster.",
        "v" = paste0(
          "Remove or replace the phase 2 rows where ",
          "{.field {ids2_var}} is {.code NA}."
        )
      ),
      class = "surveycore_error_ids_na",
      call = call
    )
  }
  invisible(TRUE)
}

# The strata2 checks of .validate_phase2_fpc_strata(): no NA (on phase 2
# rows only under strata2_na_phase1_ok) and no stratum without a phase 2
# row.
#' @noRd
.validate_phase2_strata <- function(
  strata2_var,
  data,
  in_ph2,
  strata2_na_phase1_ok,
  call
) {
  if (is.null(strata2_var) || !strata2_var %in% names(data)) {
    return(invisible(TRUE))
  }
  strata2 <- data[[strata2_var]]
  na_rows <- is.na(strata2)
  if (strata2_na_phase1_ok) {
    na_rows <- na_rows & in_ph2
  }
  n_na <- sum(na_rows)
  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg strata2} column {.field {strata2_var}} has {n_na} ",
          "{.code NA} value{?s}."
        ),
        "i" = paste0(
          "Every row needs a phase 2 stratum, phase 1-only rows ",
          "included."
        ),
        "v" = paste0(
          "Remove or replace the rows where ",
          "{.field {strata2_var}} is {.code NA}."
        )
      ),
      class = "surveycore_error_strata_na",
      call = call
    )
  }

  # survey::twophase(): "Some phase-2 strata have zero sampling fraction".
  # An NA left on a phase 1-only row under strata2_na_phase1_ok is not a
  # stratum.
  empty <- setdiff(
    as.character(unique(strata2[!is.na(strata2)])),
    as.character(unique(strata2[in_ph2]))
  )
  if (length(empty) > 0L) {
    n_empty <- length(empty)
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg strata2} column {.field {strata2_var}} has {n_empty} ",
          "strat{?um/a} with no phase 2 row: {.val {utils::head(empty, 5L)}}."
        ),
        "i" = paste0(
          "Each phase 2 stratum needs a phase 2 row to represent its ",
          "phase 1 rows."
        ),
        "v" = "Merge each empty stratum into one that holds phase 2 rows."
      ),
      class = "surveycore_error_phase2_stratum_empty",
      call = call
    )
  }
  invisible(TRUE)
}

# The fpc2 checks of .validate_phase2_fpc_strata() on phase 2 rows:
# numeric, no NA, positive, not a mix of fractions and population sizes,
# and no population below its stratum's phase 2 unit count. The unit count
# reads ids2 and strata2 from `phase2_vars`.
#' @noRd
.validate_phase2_fpc <- function(phase2_vars, data, in_ph2, call) {
  fpc2_var <- phase2_vars$fpc
  if (is.null(fpc2_var) || !fpc2_var %in% names(data)) {
    return(invisible(TRUE))
  }
  ids2_var <- phase2_vars$ids
  strata2_var <- phase2_vars$strata
  .validate_design_col_numeric(
    fpc2_var,
    "fpc2",
    "surveycore_error_fpc_not_numeric",
    data,
    call = call
  )
  fpc2 <- data[[fpc2_var]][in_ph2]
  n_na <- sum(is.na(fpc2))
  if (n_na > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc2} column {.field {fpc2_var}} has {n_na} ",
          "{.code NA} value{?s} in phase 2 rows."
        ),
        "i" = "Every phase 2 row needs a population size or a fraction.",
        "v" = paste0(
          "Remove or replace the phase 2 rows where ",
          "{.field {fpc2_var}} is {.code NA}."
        )
      ),
      class = "surveycore_error_fpc_na",
      call = call
    )
  }
  n_bad <- sum(fpc2 <= 0)
  if (n_bad > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc2} column {.field {fpc2_var}} has {n_bad} ",
          "non-positive value{?s} in phase 2 rows."
        ),
        "i" = paste0(
          "{.arg fpc2} must be population sizes (> 1) or sampling ",
          "fractions (0 < f \u2264 1)."
        ),
        "v" = paste0(
          "Remove or replace the phase 2 rows where {.field {fpc2_var}} ",
          "is 0 or negative."
        )
      ),
      class = "surveycore_error_fpc_nonpositive",
      call = call
    )
  }
  if (any(fpc2 > 1) && any(fpc2 < 1)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg fpc2} column {.field {fpc2_var}} mixes values above 1 ",
          "(population sizes) and below 1 (sampling fractions) in phase 2 ",
          "rows."
        ),
        "i" = "A column holds population sizes or fractions, not both.",
        "v" = paste0(
          "Use population sizes in every phase 2 row, or sampling ",
          "fractions in every phase 2 row."
        )
      ),
      class = "surveycore_error_fpc_ambiguous",
      call = call
    )
  }

  # Population sizes: each must be at least the stratum's phase 2 unit
  # count, the ids2 clusters or the rows. survey::as.fpc(): "FPC implies
  # >100% sampling in some strata".
  if (any(fpc2 > 1)) {
    stratum <- if (is.null(strata2_var)) {
      rep("1", sum(in_ph2))
    } else {
      as.character(data[[strata2_var]][in_ph2])
    }
    unit <- if (is.null(ids2_var)) {
      seq_len(sum(in_ph2))
    } else {
      as.character(data[[ids2_var]][in_ph2])
    }
    n_units <- tapply(unit, stratum, function(u) length(unique(u)))
    n_bad <- sum(fpc2 < n_units[stratum])
    if (n_bad > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg fpc2} column {.field {fpc2_var}} is below the phase 2 ",
            "unit count of its stratum in {n_bad} phase 2 row{?s}."
          ),
          "i" = paste0(
            "A population size must be at least the number of phase 2 ",
            "units sampled from it."
          ),
          "v" = paste0(
            "Give each stratum's population size in {.field {fpc2_var}}."
          )
        ),
        class = "surveycore_error_fpc_smaller_than_n",
        call = call
      )
    }
  }
  invisible(TRUE)
}

# ── .with_error_call() ────────────────────────────────────────────────────────
#
# Evaluates `expr` and gives any error it raises the call `call`, then raises
# the same condition again. The class, message, parent and backtrace stay as
# they were; only conditionCall() changes. Warnings and messages pass through
# untouched. get_anova() wraps its internal survey_glm() fits in it, so an
# error from a fit names get_anova() and not survey_glm() (#412).
.with_error_call <- function(expr, call) {
  tryCatch(
    expr,
    error = function(cnd) {
      cnd$call <- call
      rlang::cnd_signal(cnd)
    }
  )
}

# ── .srs_mean_var() ───────────────────────────────────────────────────────────
#
# Variance of a weighted mean under a simple random sample of the same size,
# drawn with replacement. The design effect divides the design variance by
# it (issue #448). The formula is the one in
# survey::svymean(deff = "replace"):
#   s2_w  = n / (n - 1) * sum(w * (y - ybar_w)^2) / N_hat   (svyvar())
#   V_srs = s2_w / n
# A total's SRS variance is N_hat^2 * V_srs, and a ratio's is the total's
# SRS variance of the linearized variable over the denominator total
# squared, as in svytotal() and svyratio().
#
# survey's deff = TRUE also multiplies by 1 - n / N_hat. surveycore leaves
# that factor out: on weights that sum to the sample size (gss_2024,
# pew_npors_2025, ns_wave1) it is 0 or near 0, and deff = TRUE is NA or
# inflated many times. On weights scaled to the population it is close to 1.
#
# @param y  Numeric vector: the variable over the cell's rows only.
# @param w  Numeric vector: the analysis weights over the same rows.
# @param n  Integer: the sample size. survey counts the rows with a nonzero
#           weight on a linearization design and every row on a replicate
#           design, so the replicate cells pass length(y).
# @return Numeric scalar: V_srs, or NA_real_ when n < 2 (one row has no
#   sample variance).
.srs_mean_var <- function(y, w, n = sum(w != 0)) {
  if (n < 2L) {
    return(NA_real_)
  }
  w_sum <- sum(w)
  ybar <- sum(w * y) / w_sum
  s2 <- n / (n - 1) * sum(w * (y - ybar)^2) / w_sum
  s2 / n
}
