# R/analysis-helpers.R
#
# Shared internal helpers for Phase 1 analysis functions.
# All functions are unexported. Single-use helpers for individual analysis
# functions live at the top of their respective source files.
#
# Contents:
#   .haven_available()      — is the haven namespace installed?
#   Meta-key constants (six character vectors)
#   .extract_var_meta()     — variable/value label lookup for one variable
#   .build_group_meta()     — metadata lookup for all group variables
#   .apply_group_labels()   — convert coded group columns to labelled factors
#   .build_group_cells()    — group value combinations and their rows
#   .slice_cols()           — slice a list of columns as [.data.frame does
#   .cell_mask()            — logical row mask of one group cell
#   .degf_taylor()          — Taylor df formula over a data frame
#   .resolve_groups()       — combine @groups + group= arg
#   .apply_domain()         — extract domain membership mask
#   .build_meta()           — assemble .meta list
#   .make_result_tibble()   — assemble result tibble + attach metadata
#   .validate_shared_args() — validate variance/conf_level/name_style/decimals
#   .apply_decimals()       — round numeric output columns
#   .apply_name_style()     — rename columns for broom compatibility
#   .check_unsupported_class() — throw for non-survey-base objects
#   .add_variance_cols()    — compute requested uncertainty columns
#   .degf()                 — design degrees of freedom over estimate rows
#   .degf_rows()            — the estimate rows of the df columns only
#   .degf_repweights()      — replicate-weight rank minus 1 over given rows
#   .repweights_rank()      — qr() rank of the replicate weights
#   .gram_rank()            — the qr() rank rule on a Gram matrix
#   TAYLOR_SE_BLOCK         — columns per stacked Taylor SE call
#   .cell_context()         — per-call matrices and options for the cells
#   .taylor_cell_se()       — Taylor SEs of influence columns, in blocks
#   .variance_flush_se()    — SEs of one block of buffered Taylor cells
#   .taylor_se_step()       — post-loop Taylor SEs and .vcov (freqs, means,
#                             totals)
#   .score_cell_early()     — the NaN result of a variance or covariance
#                             cell with n < 2
#   .drop_non_numeric()     — drop non-numeric columns with a warning
#   .var_display_names()    — the var1 / var2 display name of each x
#   .pair_plan()            — the pairs and the result rows (corr, covariance)
#   .taylor_se_buffer()     — the block-wise Taylor SE buffer (variance,
#                             covariance)

# ── haven availability ────────────────────────────────────────────────────────

# Is the haven namespace available? Wrapped in a helper so tests can stub it.
# Behaviour is identical to calling requireNamespace() inline.
#' @noRd
.haven_available <- function() {
  requireNamespace("haven", quietly = TRUE)
}


# ── Meta-key constants ────────────────────────────────────────────────────────
#
# Required meta_args keys for each get_*() function. Pass the appropriate
# constant to .make_result_tibble() as required_meta_keys. The nested
# structure uses "group" and "x" (or "numerator"/"denominator" for ratios)
# as top-level keys, replacing the old flat key sets.
# These are the single source of truth for each function's meta_args contract.
# Adding a new meta field requires updating only the constant here.
#
# FAMILY_META_KEYS is the shared base for the seven analysis functions that
# share the "group + x" nested shape. Per-function constants derive from it
# by concatenating additional keys. get_ratios() and get_anova() have
# distinct shapes and are defined independently.

FAMILY_META_KEYS <- c("group", "x")

FREQS_META_KEYS <- FAMILY_META_KEYS
MEANS_META_KEYS <- FAMILY_META_KEYS
TOTALS_META_KEYS <- FAMILY_META_KEYS
VARIANCE_META_KEYS <- FAMILY_META_KEYS
CORR_META_KEYS <- c(FAMILY_META_KEYS, "method")
COVARIANCE_META_KEYS <- c(FAMILY_META_KEYS, "method")
QUANTILES_META_KEYS <- c(FAMILY_META_KEYS, "probs")
T_TEST_META_KEYS <- c(FAMILY_META_KEYS, "by")
PAIRWISE_META_KEYS <- c(FAMILY_META_KEYS, "by", "pval_adj")
EFFECTIVE_N_META_KEYS <- c(FAMILY_META_KEYS, "method")
DIFFS_META_KEYS <- c(
  FAMILY_META_KEYS,
  "treats",
  "covariates",
  "family",
  "link",
  "pval_adj",
  "estimate_method",
  "mean_method",
  "estimate_scale"
)
RATIOS_META_KEYS <- c("group", "numerator", "denominator")
ANOVA_META_KEYS <- c("model", "method", "test", "terms")


#' Extract variable metadata from a survey design
#'
#' Returns a named list with `variable_label`, `question_preface`, and
#' `value_labels` for a single variable. Checks `@metadata` first; falls back
#' to haven-style attributes on the column when `@metadata` has no entry. For
#' factor columns with no haven labels, surfaces `levels()` as `value_labels`
#' in haven format: a named integer vector where names are level strings and
#' values are sequential integers starting at `1L`.
#'
#' @param design   A survey design object.
#' @param var_name Character(1). Column name in `design@data`.
#' @return Named list with keys `variable_label`, `question_preface`,
#'   `value_labels`, `sata`, and `higher_is`.
#' @noRd
.extract_var_meta <- function(design, var_name) {
  col <- design@data[[var_name]]

  variable_label <- design@metadata@variable_labels[[var_name]] %||%
    attr(col, "label", exact = TRUE)

  question_preface <- design@metadata@question_prefaces[[var_name]]

  value_labels <- design@metadata@value_labels[[var_name]] %||%
    attr(col, "labels", exact = TRUE)

  if (is.null(value_labels) && is.factor(col)) {
    lvls <- levels(col)
    value_labels <- stats::setNames(seq_along(lvls), lvls)
    storage.mode(value_labels) <- "integer"
  }

  sata <- isTRUE(design@metadata@sata[[var_name]])

  higher_is <- design@metadata@higher_is[[var_name]] %||% NULL

  list(
    variable_label = variable_label,
    question_preface = question_preface,
    value_labels = value_labels,
    sata = sata,
    higher_is = higher_is
  )
}


#' Build group metadata list for all group variables
#'
#' Returns a named list with one entry per group variable, each being the
#' output of `.extract_var_meta()`. Returns `list()` when `group_vars` is
#' empty or has length 0.
#'
#' @param design     A survey design object.
#' @param group_vars Character vector of group variable names.
#' @return Named list of per-variable metadata lists, named by variable name.
#' @noRd
.build_group_meta <- function(design, group_vars) {
  if (length(group_vars) == 0L) {
    return(list())
  }
  meta <- lapply(group_vars, function(gv) .extract_var_meta(design, gv))
  stats::setNames(meta, group_vars)
}


#' Apply value labels to group combination columns
#'
#' Converts coded group columns in a `group_combos` data frame to labelled
#' factors. When `label_values = FALSE`, returns `group_combos` unchanged.
#'
#' Haven-labelled columns produce a factor whose levels are the label strings
#' ordered by code value (ascending). Plain R factor columns are re-factored
#' using the original `levels()` order exactly. All other column types
#' (unlabelled integer, character, etc.) are returned unchanged.
#'
#' **Important:** must be called *after* `group_combos` is sorted on raw
#' codes. Sorting after label conversion would use factor level order instead
#' of raw numeric order.
#'
#' @param group_combos A data.frame of group variable columns.
#' @param group_vars   Character vector of group variable names. Must be column
#'   names in both `group_combos` and `design@data`.
#' @param design       A survey design object.
#' @param label_values Logical(1). When `FALSE`, returns `group_combos`
#'   unmodified. Default `TRUE`.
#' @return The (possibly modified) `group_combos` data frame, with coded
#'   columns replaced by labelled factors where applicable.
#' @noRd
.apply_group_labels <- function(
  group_combos,
  group_vars,
  design,
  label_values = TRUE
) {
  if (!label_values) {
    return(group_combos)
  }
  for (gv in group_vars) {
    col <- group_combos[[gv]]
    src_col <- design@data[[gv]]

    labels <- design@metadata@value_labels[[gv]] %||%
      attr(src_col, "labels", exact = TRUE)

    if (!is.null(labels)) {
      # labels: c("Male" = 1, "Female" = 2) — names=label strings, values=codes
      # Build a map from regular code (as character) to label string.
      label_map <- stats::setNames(names(labels), as.character(unname(labels)))

      # Build a map from haven tagged-NA tag character to label string.
      # Requires haven at runtime; falls back gracefully when not installed:
      # tagged NAs without a resolvable tag remain NA in the factor output.
      haven_ok <- .haven_available()
      # Tagged NAs are always doubles (special NaN bit patterns). Build a map
      # from tag character to label string by checking double NA entries in
      # labels. Non-double NA entries (integer NA, etc.) are plain NAs.
      tagged_na_map <- list()
      if (haven_ok) {
        for (i in seq_along(labels)) {
          lv <- labels[[i]]
          if (is.na(lv) && is.double(lv)) {
            tag <- haven::na_tag(lv)
            if (!is.na(tag)) tagged_na_map[[tag]] <- names(labels)[[i]]
          }
        }
      }

      labeled_col <- vapply(
        col,
        function(val) {
          if (!is.na(val)) {
            lbl <- label_map[as.character(val)]
            if (is.na(lbl)) NA_character_ else lbl
          } else if (haven_ok && is.double(val)) {
            # Double NA: may be a haven tagged NA — try to resolve to label
            tag <- haven::na_tag(val)
            if (!is.na(tag) && !is.null(tagged_na_map[[tag]])) {
              tagged_na_map[[tag]]
            } else {
              NA_character_
            }
          } else {
            NA_character_
          }
        },
        character(1L)
      )

      # Build factor levels from label names, excluding plain-NA label entries.
      # Tagged-NA label entries (double NAs with a haven tag) ARE included.
      is_plain_na_label <- vapply(
        labels,
        function(x) {
          if (!is.na(x)) {
            return(FALSE)
          }
          if (!haven_ok || !is.double(x)) {
            return(TRUE)
          }
          is.na(haven::na_tag(x))
        },
        logical(1L)
      )
      group_combos[[gv]] <- factor(
        labeled_col,
        levels = names(labels)[!is_plain_na_label]
      )
    } else if (is.factor(src_col)) {
      # Re-factor preserving original level order
      group_combos[[gv]] <- factor(as.character(col), levels = levels(src_col))
    }
    # else: leave unchanged (stays integer/numeric/character as-is)
  }
  group_combos
}


#' Build the group cells of one analysis call
#'
#' Finds the group value combinations among the domain rows of `data`, and
#' the row index of each combination, in one pass with
#' `vctrs::vec_group_loc()`. When `na.rm = TRUE`, rows with an `NA` in any
#' group column belong to no cell.
#'
#' The combinations come in the order `unique()` and `order()` gave before:
#' non-`NA` combinations first,
#' ascending by the leftmost group variable, then `NA`-containing
#' combinations. Only combinations with at least one domain row are cells.
#'
#' @param data data.frame. The full design data (`design@data`).
#' @param group_vars Character vector of group column names.
#' @param domain_mask Logical vector of length `nrow(data)`, with no `NA`.
#' @param na.rm Logical. If `TRUE`, rows with any `NA` in any group column
#'   are left out of every cell.
#' @return List: `combos`, a data.frame with one row per cell and one column
#'   per group variable; `rows`, a list of integer vectors, element `i` the
#'   rows of `data` in cell `i`. Pass `rows[[i]]` to `.cell_mask()`.
#' @noRd
.build_group_cells <- function(
  data,
  group_vars,
  domain_mask,
  # nolint next: object_name_linter.
  na.rm
) {
  dom_rows <- which(domain_mask)
  # The cells are found on the group columns sliced one by one, with no row
  # subset of the data frame: no row names are built for the domain rows
  # and no other column is touched.
  cols <- .slice_cols(data[group_vars], dom_rows)
  domain_data <- vctrs::new_data_frame(cols, n = length(dom_rows))
  if (na.rm) {
    keep <- stats::complete.cases(domain_data)
    dom_rows <- dom_rows[keep]
    cols <- .slice_cols(cols, keep)
    domain_data <- vctrs::new_data_frame(cols, n = length(dom_rows))
  }
  # Groups come in first-appearance order, so the first row of each group
  # gives the rows that unique() keeps, in the same order.
  locs <- vctrs::vec_group_loc(domain_data)$loc
  first <- vapply(locs, `[[`, integer(1L), 1L)
  # One row per cell, taken from `data` itself, so `combos` has the class
  # and column attributes a row subset of `data` gives: a tibble slices its
  # columns with vctrs and keeps attributes that `[` drops.
  combos <- data[dom_rows[first], group_vars, drop = FALSE]
  # Sort: non-NA combos first, NA combos last.
  # Leftmost group variable is the primary sort key.
  # unname() prevents column names from colliding with order()'s named
  # formals (decreasing, method, na.last) if a group var shares a name.
  # rownames reset AFTER subsetting — before would leave non-sequential names.
  sort_vecs <- unname(lapply(names(combos), function(v) combos[[v]]))
  ord <- do.call(order, c(sort_vecs, list(na.last = TRUE)))
  combos <- combos[ord, , drop = FALSE]
  rownames(combos) <- NULL
  rows <- lapply(locs[ord], function(loc) dom_rows[loc])
  list(combos = combos, rows = rows)
}


# The elements `i` of each column in the list `cols`, as `[.data.frame`
# takes them: `x[i, , drop = FALSE]` for a column with two dimensions (a
# matrix or data frame column), `x[i]` for any other.
.slice_cols <- function(cols, i) {
  lapply(cols, function(x) {
    if (length(dim(x)) == 2L) x[i, , drop = FALSE] else x[i]
  })
}


# The logical row mask of one group cell: TRUE on `rows`, FALSE elsewhere.
.cell_mask <- function(rows, n) {
  mask <- logical(n)
  mask[rows] <- TRUE
  mask
}


#' Compute Taylor series degrees of freedom
#'
#' Computes design-based degrees of freedom from a data frame and variables
#' list using the Taylor series rules. Callers pass only the rows that enter
#' an estimate; `.degf()` is the usual entry point.
#'
#' Rules applied, in order:
#' 1. Stratified cluster: `Σ_h(n_h - 1)` = total PSUs − number of strata.
#' 2. Unstratified cluster: `n_psus - 1`.
#' 3. Stratified, no PSUs: `n_obs - n_strata`.
#' 4. No structure (SRS): `n - 1`.
#'
#' The function reads only two columns: the one named by `vars$ids[[1L]]` and
#' the one named by `vars$strata`. Every other column of `data` is ignored, so
#' a caller may pass a frame that holds only those two columns
#' (`.taylor_mean_cell()` does). The rows still count. `vars$nest` does not
#' change the result, because PSUs are counted within each stratum.
#'
#' @param data A data.frame (the survey design's `@data`).
#' @param vars A named list with `ids` and `strata` keys, taken from the
#'   design's `@variables`.
#' @return Numeric(1). Degrees of freedom (non-negative integer).
#' @noRd
.degf_taylor <- function(data, vars) {
  ids_var <- vars$ids
  strata_var <- vars$strata

  if (!is.null(strata_var) && !is.null(ids_var)) {
    # Stratified cluster: Σ(n_h - 1) = total_psus - n_strata. A PSU is a
    # distinct (stratum, PSU id) pair, so `nest` does not change the count:
    # nesting only makes the ids unique across strata.
    strata_col <- data[[strata_var]]
    pairs <- vctrs::new_data_frame(
      list(s = strata_col, p = data[[ids_var[[1L]]]])
    )
    vctrs::vec_unique_count(pairs) - vctrs::vec_unique_count(strata_col)
  } else if (!is.null(ids_var)) {
    # Unstratified cluster: n_psus - 1
    vctrs::vec_unique_count(data[[ids_var[[1L]]]]) - 1L
  } else if (!is.null(strata_var)) {
    # Stratified but no PSUs: n_obs - n_strata
    nrow(data) - vctrs::vec_unique_count(data[[strata_var]])
  } else {
    # No design structure (SRS): n - 1
    nrow(data) - 1L
  }
}


#' Resolve the active grouping variables for a get_*() call
#'
#' Combines grouping variables from `design@groups` (set by
#' `surveytidy::group_by()`) with the `group =` argument supplied directly to
#' the analysis function. Both sources are applied simultaneously (AND
#' semantics). Returns a deduplicated character vector of group variable names,
#' or `character(0)` when no groups are active.
#'
#' @param design     A survey design object.
#' @param group_expr A quosure from `rlang::enquo(group)`.
#' @return Character vector of group variable names, with duplicates removed.
#' @noRd
.resolve_groups <- function(design, group_expr) {
  from_groups_prop <- design@groups
  from_arg <- .resolve_tidy_select(group_expr, design@data)
  unique(c(from_groups_prop, from_arg))
}


#' Extract the active domain membership mask
#'
#' Returns a logical vector indicating which rows of `design@data` belong to
#' the active estimation domain. When no domain column is present, all rows are
#' considered in-domain (all `TRUE`).
#'
#' Domain rows are **not** physically removed from the data — the full design
#' is retained for correct variance estimation; only the estimation sum is
#' restricted to in-domain rows.
#'
#' A stored `NA` marker resolves to `FALSE`. Thirteen call sites index
#' `design@data` with the returned vector, and an `NA` element selects a row of
#' all `NA` values. In a grouped call that phantom row becomes a group
#' combination that no real row supports. The `survey_base` validator
#' guarantees the stored column is logical, so this helper does one job and
#' adds no coercion.
#'
#' @param design A survey design object.
#' @return Logical vector of length `nrow(design@data)`, holding no `NA`.
#'   `TRUE` for in-domain rows; `FALSE` for a row whose stored marker is
#'   `FALSE` or `NA`.
#' @noRd
.apply_domain <- function(design) {
  if (SURVEYCORE_DOMAIN_COL %in% names(design@data)) {
    stored <- design@data[[SURVEYCORE_DOMAIN_COL]]
    stored[is.na(stored)] <- FALSE
    stored
  } else {
    rep(TRUE, nrow(design@data))
  }
}


#' Assemble the structured .meta list for a result tibble
#'
#' Assembles the `.meta` attribute that is attached to all `survey_result`
#' tibbles. Derives `design_type` and `n_respondents` automatically from the
#' design object, then prepends them to `meta_args`.
#'
#' Valid `design_type` strings: `"taylor"`, `"replicate"`, `"twophase"`,
#' `"nonprob"`. Downstream code that reads `.meta` branches on these exact
#' strings.
#'
#' @param design    A survey design object.
#' @param meta_args Named list of function-supplied metadata. Must include the
#'   common fields (`conf_level`, `call`, `group_names`, `group_labels`) plus
#'   all function-specific fields defined in the relevant `*_META_KEYS`
#'   constant.
#' @return Named list representing the full `.meta` structure, with
#'   `design_type` and `n_respondents` prepended.
#' @noRd
.build_meta <- function(design, meta_args, call = rlang::caller_env()) {
  design_type <-
    if (S7::S7_inherits(design, survey_taylor)) {
      "taylor"
    } else if (S7::S7_inherits(design, survey_replicate)) {
      "replicate"
    } else if (S7::S7_inherits(design, survey_twophase)) {
      "twophase"
    } else if (S7::S7_inherits(design, survey_nonprob)) {
      "nonprob"
    } else {
      cli::cli_abort(
        c("x" = "Unrecognized design class {.cls {class(design)[1L]}}."),
        call = call,
        class = "surveycore_error_unsupported_class"
      )
    }

  c(
    list(
      design_type = design_type,
      n_respondents = as.integer(nrow(design@data))
    ),
    meta_args
  )
}


#' Build the .survey_result attribute for a result tibble
#'
#' Internal helper. Constructs the structured metadata list that is attached as
#' `attr(result, ".survey_result")`. Called by `.make_result_tibble()` when
#' `estimate_cols` is supplied.
#'
#' Programmer-error guards (via `stopifnot()`):
#' - `length(estimate_cols) >= 1L`
#' - `length(statistic) == 1L`
#' - `!is.na(statistic)`
#'
#' @param estimate_cols Character vector. Column name(s) of the point
#'   estimate(s) in the result tibble. Length >= 1.
#' @param group_cols Character vector. Column names of the grouping variables.
#'   `character(0)` when no groups.
#' @param statistic Character(1). Short label for the statistic (e.g.,
#'   `"mean"`, `"total"`, `"freq"`).
#' @param cell_df Numeric vector. Per-parameter degrees of freedom of length
#'   `p`. For non-calibrated designs, pass `rep(Inf, p)`. For calibrated Taylor,
#'   pass the per-cell df vector already computed by the `get_*()` function.
#' @return Named list with elements `estimate_cols`, `group_cols`, `statistic`,
#'   `df`.
#' @noRd
.build_survey_result_attr <- function(
  estimate_cols,
  group_cols,
  statistic,
  cell_df
) {
  stopifnot(
    length(estimate_cols) >= 1L,
    length(statistic) == 1L,
    !is.na(statistic)
  )
  list(
    estimate_cols = estimate_cols,
    group_cols = group_cols,
    statistic = statistic,
    df = cell_df
  )
}


#' Assemble a survey_result tibble with a .meta attribute
#'
#' Builds a `survey_result` tibble from pre-computed column vectors, attaches
#' the `.meta` attribute via `.build_meta()`, and assigns the S3 class. Uses
#' column-by-column list accumulation to avoid a `vctrs` or `dplyr` runtime
#' dependency.
#'
#' When `estimate_cols` is non-`NULL`, also attaches `attr(result,
#' ".survey_result")` via `.build_survey_result_attr()`. This attribute
#' enables `coef()`, `vcov()`, `SE()`, and `confint()` dispatch on result
#' objects.
#'
#' @param col_vecs Named list. One named vector per result column (e.g.,
#'   `mean`, `se`, `ci_low`, `ci_high`, `n`). Vectors must be the same length.
#' @param groups_df data.frame of group variable columns to prepend. Pass
#'   `data.frame()` when there are no grouping variables.
#' @param class_name Character(1). S3 sub-class name for the result object,
#'   e.g., `"survey_means"` or `"survey_freqs"`.
#' @param design A survey design object passed to `.build_meta()`.
#' @param meta_args Named list of metadata for the `.meta` attribute.
#' @param required_meta_keys Character vector of required function-specific
#'   keys that must be present in `meta_args`. Always pass the relevant
#'   `*_META_KEYS` constant; omitting this argument is a programmer error.
#' @param estimate_cols Character vector or `NULL`. Column name(s) of the point
#'   estimate(s) in `col_vecs`. When non-`NULL`,
#'   `.build_survey_result_attr()` is called and the result is attached as
#'   `attr(result, ".survey_result")`. Default `NULL`.
#' @param statistic Character(1) or `NULL`. Short statistic label forwarded to
#'   `.build_survey_result_attr()`. Required when `estimate_cols` is non-`NULL`;
#'   programmer error if one is supplied without the other. Default `NULL`.
#' @param cell_df Numeric vector or `NULL`. Per-parameter df vector of length
#'   `p`. When `NULL` and `estimate_cols` is non-`NULL`, defaults to
#'   `rep(Inf, p)` (non-calibrated designs). Default `NULL`.
#' @return A tibble with class
#'   `c(class_name, "survey_result", "tbl_df", "tbl", "data.frame")` and a
#'   `.meta` attribute. When `estimate_cols` is non-`NULL`, also carries a
#'   `.survey_result` attribute.
#' @noRd
.make_result_tibble <- function(
  col_vecs,
  groups_df,
  class_name,
  design,
  meta_args,
  required_meta_keys,
  estimate_cols = NULL,
  statistic = NULL,
  cell_df = NULL
) {
  stopifnot(all(required_meta_keys %in% names(meta_args)))
  stopifnot(
    "Both 'estimate_cols' and 'statistic' must be supplied together, or both must be NULL." = is.null(
      estimate_cols
    ) ==
      is.null(statistic)
  )

  result <- tibble::as_tibble(c(as.list(groups_df), col_vecs))
  attr(result, ".meta") <- .build_meta(design, meta_args)
  class(result) <- c(class_name, "survey_result", "tbl_df", "tbl", "data.frame")

  if (!is.null(estimate_cols)) {
    group_cols <- names(groups_df)
    p <- nrow(result) * length(estimate_cols)
    if (is.null(cell_df)) {
      cell_df <- rep(Inf, p)
    }
    attr(result, ".survey_result") <- .build_survey_result_attr(
      estimate_cols = estimate_cols,
      group_cols = group_cols,
      statistic = statistic,
      cell_df = cell_df
    )
  }

  result
}


#' Validate shared arguments across all get_*() functions
#'
#' Validates the cross-cutting arguments that appear on every `get_*()`
#' function: `variance`, `conf_level`, `name_style`, `decimals`, and `na.rm`.
#' Must be called as the **first action** in every `get_*()` function, before
#' any tidy-select resolution or estimation logic. This is the single canonical
#' source for these validation errors — never duplicate the checks inside
#' individual `get_*()` functions.
#'
#' Error classes raised (see `plans/error-messages.md`):
#' - `surveycore_error_na_rm_not_logical`
#' - `surveycore_error_invalid_variance_arg`
#' - `surveycore_error_invalid_conf_level`
#' - `surveycore_error_invalid_name_style`
#' - `surveycore_error_invalid_decimals`
#'
#' @param variance `NULL` or a character vector of variance type names.
#' @param conf_level Numeric scalar strictly between 0 and 1.
#' @param name_style `"surveycore"` (default) or `"broom"`.
#' @param decimals `NULL` or a non-negative whole number.
#' @param na.rm Logical(1). Must be exactly `TRUE` or `FALSE`.
#' @param valid_variance Character vector of accepted variance type names.
#'   Default covers all supported types: `"se"`, `"ci"`, `"var"`, `"cv"`,
#'   `"moe"`, `"deff"`.
#' @param call Caller environment for error attribution, passed to
#'   `cli::cli_abort()`.
#' @return `invisible(TRUE)` on success; errors otherwise.
#' @noRd
.validate_shared_args <- function(
  variance,
  conf_level,
  name_style,
  decimals = NULL,
  na.rm = TRUE,
  valid_variance = c("se", "ci", "var", "cv", "moe", "deff"),
  call = rlang::caller_env()
) {
  # Sync note: spec §V is authoritative — keep in sync if validation logic
  # changes.
  if (!isTRUE(na.rm) && !isFALSE(na.rm)) {
    cli::cli_abort(
      c(
        "x" = "{.arg na.rm} must be {.code TRUE} or {.code FALSE}.",
        "i" = "Got {.obj_type_friendly {na.rm}}."
      ),
      class = "surveycore_error_na_rm_not_logical",
      call = call
    )
  }
  if (!is.null(variance)) {
    bad_vals <- setdiff(variance, valid_variance)
    if (length(bad_vals) > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg variance} values must be from ",
            "{.or {.val {valid_variance}}}."
          ),
          "i" = "Unknown value{?s}: {.val {bad_vals}}."
        ),
        class = "surveycore_error_invalid_variance_arg",
        call = call
      )
    }
  }
  if (
    !is.numeric(conf_level) ||
      length(conf_level) != 1L ||
      conf_level <= 0 ||
      conf_level >= 1
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg conf_level} must be a single number ",
          "strictly between 0 and 1."
        ),
        "i" = "Got {.val {conf_level}}."
      ),
      class = "surveycore_error_invalid_conf_level",
      call = call
    )
  }
  .validate_decimals_namestyle(decimals, name_style, call = call)
  invisible(TRUE)
}

# Validate `decimals` and `name_style` arguments.
#
# Shared between `.validate_shared_args()` (for the `get_*()` family) and
# `get_anova()` (which does not use `variance`, `conf_level`, or `na.rm`).
# Error classes `surveycore_error_invalid_decimals` and
# `surveycore_error_invalid_name_style` are reused from rows 45b and 46 of
# `plans/error-messages.md`.
#
# @param decimals Integer(1) or `NULL`.
# @param name_style Character(1) — one of `"surveycore"`, `"broom"`.
# @param call Caller environment for error attribution.
# @return `invisible(TRUE)` on success; errors otherwise.
# @keywords internal
# @noRd
.validate_decimals_namestyle <- function(
  decimals,
  name_style,
  call = rlang::caller_env()
) {
  if (!name_style %in% c("surveycore", "broom")) {
    cli::cli_abort(
      c(
        "x" = paste0(
          '{.arg name_style} must be {.val "surveycore"} ',
          'or {.val "broom"}.'
        ),
        "i" = "Got {.val {name_style}}."
      ),
      class = "surveycore_error_invalid_name_style",
      call = call
    )
  }
  if (!is.null(decimals)) {
    if (
      !is.numeric(decimals) ||
        length(decimals) != 1L ||
        decimals < 0 ||
        decimals != round(decimals)
    ) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "{.arg decimals} must be a non-negative whole number or ",
            "{.code NULL}."
          ),
          "i" = "Got {.val {decimals}}."
        ),
        class = "surveycore_error_invalid_decimals",
        call = call
      )
    }
  }
  invisible(TRUE)
}


#' Round numeric columns in a survey_result tibble
#'
#' Rounds all `double`-typed columns in a `survey_result` tibble to
#' `decimals` decimal places. Integer columns (e.g., `n`) and non-numeric
#' columns (group variables, character columns) are left unchanged. The `.meta`
#' attribute and S3 class are preserved across the rounding operation.
#'
#' @param result   A `survey_result` tibble.
#' @param decimals A non-negative whole number specifying decimal places.
#' @return The result tibble with all `double` columns rounded to `decimals`
#'   places.
#' @noRd
.apply_decimals <- function(result, decimals) {
  saved_meta <- attr(result, ".meta")
  saved_class <- class(result)
  for (i in seq_along(result)) {
    if (is.double(result[[i]])) {
      result[[i]] <- round(result[[i]], decimals)
    }
  }
  attr(result, ".meta") <- saved_meta
  class(result) <- saved_class
  result
}


#' Rename result columns for broom compatibility
#'
#' Renames columns in a `survey_result` tibble according to `name_style`.
#' No-op when `name_style = "surveycore"` (the default). Preserves the `.meta`
#' attribute and S3 class across the rename.
#'
#' Broom rename mapping (only columns that are present are renamed):
#' - `se` → `std.error`
#' - `ci_low` → `conf.low`
#' - `ci_high` → `conf.high`
#' - `p_value` → `p.value`
#' - `mean`, `total`, `pct`, `r`, `ratio`, `estimate` → `estimate`
#' - `df` → `parameter`
#' - `statistic` is unchanged
#'
#' @param result     A `survey_result` tibble.
#' @param name_style `"surveycore"` (no-op) or `"broom"`.
#' @param exclude    Character vector of column names to exclude from renaming,
#'   or `NULL`.
#' @return The (possibly renamed) result tibble with S3 class and `.meta`
#'   attribute preserved.
#' @noRd
.apply_name_style <- function(result, name_style, exclude = NULL) {
  if (name_style == "surveycore") {
    return(result)
  }

  broom_map <- c(
    se = "std.error",
    ci_low = "conf.low",
    ci_high = "conf.high",
    p_value = "p.value",
    mean = "estimate",
    total = "estimate",
    pct = "estimate",
    r = "estimate",
    ratio = "estimate",
    variance = "estimate",
    covariance = "estimate",
    estimate = "estimate",
    df = "parameter"
  )

  cols_present <- names(result)
  to_rename <- intersect(names(broom_map), cols_present)
  if (!is.null(exclude)) {
    to_rename <- setdiff(to_rename, exclude)
  }

  if (length(to_rename) > 0L) {
    saved_meta <- attr(result, ".meta")
    saved_class <- class(result)
    names(result)[match(to_rename, names(result))] <- broom_map[to_rename]
    attr(result, ".meta") <- saved_meta
    class(result) <- saved_class
  }

  result
}


#' Check that a design object is a supported survey class
#'
#' Throws `surveycore_error_unsupported_class` when `design` does not inherit
#' from `survey_base`. Must be called at the very start of every `get_*()`
#' and `survey_glm()` function, before any other validation or tidy-select
#' resolution.
#'
#' All four concrete design classes (`survey_taylor`, `survey_replicate`,
#' `survey_twophase`, `survey_nonprob`) and the abstract `survey_base` are
#' accepted. `survey_collection` is not accepted and is rejected by
#' upstream dispatch logic before `.check_unsupported_class()` is called.
#' Only objects that do not inherit from `survey_base` at all trigger the error.
#'
#' On a `survey_replicate` design, or a `survey_nonprob` design with
#' replicate weights, it also runs `.validate_repweights_finite()` and throws
#' `surveycore_error_repweights_nonfinite` on an `NA`, `NaN`, `Inf` or `-Inf`
#' replicate weight. The class validators refuse these values, but
#' `readRDS()` does not run the validators, so a design saved before #401
#' can still hold one (#403).
#'
#' On every design class it also runs `.validate_weights_not_na()` and throws
#' `surveycore_error_na_weights` on an `NA` or `NaN` main weight (#413). On a
#' `survey_twophase` design the main weight is the phase 1 weight.
#'
#' @param design  The first argument passed to a `get_*()` or fitting function.
#' @param fn_name Character(1). Calling function name, used in error messages.
#' @return `invisible(NULL)` on success.
#' @noRd
.check_unsupported_class <- function(
  design,
  fn_name,
  call = rlang::caller_env()
) {
  if (!S7::S7_inherits(design, survey_base)) {
    cli::cli_abort(
      c(
        "x" = "{.fn {fn_name}} requires a survey design object.",
        "i" = "Got {.cls {class(design)[[1L]]}}."
      ),
      call = call,
      class = "surveycore_error_unsupported_class"
    )
  }
  if (
    S7::S7_inherits(design, survey_replicate) ||
      S7::S7_inherits(design, survey_nonprob)
  ) {
    .validate_repweights_finite(
      design@data,
      design@variables$repweights,
      call = rlang::caller_env()
    )
  }
  # A missing main weight (issue #413). The constructors refuse or drop one,
  # so a design reaches here holding one only if it was saved before #413 or
  # written to after construction.
  weights_var <- if (S7::S7_inherits(design, survey_twophase)) {
    design@variables$phase1$weights
  } else {
    design@variables$weights
  }
  .validate_weights_not_na(
    design@data,
    weights_var,
    call = rlang::caller_env()
  )
  invisible(NULL)
}


#' Pre-check that requested variables are present in `design@data`
#'
#' Called in each `get_*()` after tidy-select resolution but before any
#' data-frame subsetting. Raises `surveycore_error_variable_not_found` (C10)
#' when one or more resolved variable names are absent from
#' `names(design@data)`. Gives `.dispatch_over_collection()` a stable,
#' surveycore-owned error class to `tryCatch` on, so per-survey missing-variable
#' behavior can be governed by `.if_missing_var`.
#'
#' The pre-check covers every declared NSE argument (spec §III.4), not only
#' the focal `x`. The full set of args resolved into `var_names` for each
#' function is enumerated in spec §4.2.
#'
#' @param design    A `survey_base` object.
#' @param var_names Character vector of column names that must be present.
#'   Typically built from the tidy-select resolutions of every NSE arg the
#'   function declares. `NULL` entries are the caller's responsibility —
#'   drop them before passing.
#' @return `invisible(TRUE)` on success. Otherwise raises
#'   `surveycore_error_variable_not_found` with `parent = NULL` (see
#'   `plans/error-messages.md` row C10).
#' @noRd
.precheck_vars_present <- function(design, var_names) {
  if (length(var_names) == 0L) {
    return(invisible(TRUE))
  }
  missing <- var_names[!var_names %in% names(design@data)]
  if (length(missing) == 0L) {
    return(invisible(TRUE))
  }
  have <- names(design@data)
  cli::cli_abort(
    c(
      "x" = "Variable{?s} {.val {missing}} not found in survey data.",
      "i" = "Available: {.val {have}}."
    ),
    class = "surveycore_error_variable_not_found"
  )
}


#' Compute and add requested uncertainty columns to a result list
#'
#' Computes uncertainty measures from a vector of standard errors and returns
#' only the columns requested in `variance`. Called after the point estimate
#' and SE are computed in each `get_*()` function. Columns are returned in
#' this order when requested: `se`, `var`, `cv`, `ci_low`, `ci_high`, `moe`,
#' `deff`.
#'
#' @param se_vec       Numeric vector of standard errors. Length equals the
#'   number of estimation cells.
#' @param estimate_vec Numeric vector of point estimates. Same length as
#'   `se_vec`.
#' @param se_srs_vec   Numeric vector of SRS-equivalent standard errors, used
#'   to compute the design effect as `(se / se_srs)^2`. Pass `NULL` when
#'   `"deff"` is not in `variance`. For SRS designs, the calling function
#'   always passes `se_srs_vec = se_vec`.
#' @param conf_level   Numeric scalar in (0, 1). Confidence level for CIs and
#'   margin of error.
#' @param degf         Degrees of freedom for `stats::qt()`. Scalar or vector.
#'   Pass `Inf` for a normal approximation (matching `survey::svymean()`
#'   default).
#' @param variance     `NULL` or a character vector of requested variance types.
#'   Supported values: `"se"`, `"var"`, `"cv"`, `"ci"`, `"moe"`, `"deff"`.
#'   Returns `list()` when `NULL`.
#' @return Named list of numeric vectors. Only the columns named in `variance`
#'   are included.
#' @noRd
.add_variance_cols <- function(
  se_vec,
  estimate_vec,
  se_srs_vec = NULL,
  conf_level,
  degf,
  variance
) {
  if (is.null(variance)) {
    return(list())
  }

  out <- list()

  if ("se" %in% variance) {
    out$se <- se_vec
  }

  if ("var" %in% variance) {
    out$var <- se_vec^2
  }

  if ("cv" %in% variance) {
    out$cv <- .cv_col(se_vec, estimate_vec)
  }

  # Compute t_crit once — reused for both ci and moe
  if ("ci" %in% variance || "moe" %in% variance) {
    t_crit <- stats::qt((1 + conf_level) / 2, df = degf)
    ci_low <- estimate_vec - t_crit * se_vec
    ci_high <- estimate_vec + t_crit * se_vec
    if ("ci" %in% variance) {
      out$ci_low <- ci_low
      out$ci_high <- ci_high
    }
    if ("moe" %in% variance) {
      out$moe <- (ci_high - ci_low) / 2
    }
  }

  if ("deff" %in% variance) {
    if (is.null(se_srs_vec) || all(se_srs_vec == 0, na.rm = TRUE)) {
      out$deff <- rep(NA_real_, length(se_vec))
    } else {
      out$deff <- (se_vec / se_srs_vec)^2
    }
  }

  out
}


#' Compute design-based degrees of freedom
#'
#' Returns the design-based degrees of freedom over the rows that enter an
#' estimate. `get_quantiles()` uses it for the Woodruff t critical value,
#' `survey_glm()` for its residual df, and the calibrated Taylor cells for
#' their per-cell df. `get_means()`, `get_totals()` and the other Phase 1
#' functions use `Inf` (normal approximation, matching `survey::svymean()`
#' defaults) and do **not** call `.degf()`, so that `confint()` agrees with
#' their `ci_low`/`ci_high` columns (issue #271).
#'
#' Only rows in `rows` are counted, so a PSU or stratum with no row in the
#' estimate adds nothing (issue #326). This is what `survey::degf()` returns
#' on the design `survey` analyses: one restricted by `subset()`, by the
#' NA removal of `na.rm = TRUE`, by a `svyby()` group, or to the complete
#' cases of `svyglm()`. The variance itself still sums over every PSU; only
#' the df is restricted.
#'
#' Design-specific formulas:
#' - Taylor: `Σ_h(n_h - 1)` over the PSUs and strata holding a row in `rows`.
#' - Replicate: the column rank of the replicate weight matrix over the rows
#'   in `rows`, minus 1. The rank is `qr(w, tol = 1e-5)$rank`, as
#'   `survey::degf()` computes it on `weights(design, "analysis")`. It is
#'   less than `R`, the number of replicate columns, when columns are
#'   duplicated or collinear, when a Hadamard matrix is padded, or when the
#'   rows are fewer than the replicates (#399).
#' - Twophase: phase-2 clusters minus phase-2 strata over the phase-2 rows in
#'   `rows`, as `survey::degf()` takes `degf(design$phase2)`. With no `ids2`
#'   each phase-2 row is its own cluster; with no `strata2` there is one
#'   stratum. Phase-1 clustering does not enter.
#' - Non-probability (`survey_nonprob`): the df `survey` uses on the design
#'   built from the same weights (issues #443 and #451). With replicate
#'   weights it is the replicate rank over `rows`, minus 1, as for a
#'   `survey_replicate` design and `svrepdesign()`. Without them it is the
#'   rows in `rows` with a nonzero weight, minus 1, as `survey::degf()`
#'   returns for `svydesign(ids = ~1, weights = ~wt)`. The constructor
#'   refuses a weight of 0, and a row with an `NA` weight is not stored.
#'
#' @param design A survey design object inheriting from `survey_base`.
#' @param rows Logical vector of length `nrow(design@data)`: the rows that
#'   enter the estimate. Defaults to the active domain.
#' @return Numeric(1). Design-based degrees of freedom, always ≥ 1.
#' @noRd
.degf <- function(design, rows = .apply_domain(design)) {
  if (!S7::S7_inherits(design, survey_base)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Cannot compute degrees of freedom for ",
          "{.cls {class(design)[1L]}}."
        )
      ),
      class = "surveycore_error_unsupported_class"
    )
  }
  if (S7::S7_inherits(design, survey_taylor)) {
    vars <- design@variables
    est_data <- .degf_rows(design@data, c(vars$ids[1L], vars$strata), rows)
    max(1, .degf_taylor(est_data, vars))
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .degf_repweights(design, rows)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    subset <- design@data[[design@variables$subset]]
    p2 <- design@variables$phase2
    ph2_data <- .degf_rows(
      design@data,
      c(p2$ids[1L], p2$strata),
      subset & rows
    )
    n_clusters <- if (length(p2$ids) > 0L) {
      length(unique(ph2_data[[p2$ids[[1L]]]]))
    } else {
      nrow(ph2_data)
    }
    n_strata <- if (!is.null(p2$strata)) {
      length(unique(ph2_data[[p2$strata]]))
    } else {
      min(1L, nrow(ph2_data))
    }
    max(1, n_clusters - n_strata)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      return(.degf_repweights(design, rows))
    }
    w <- design@data[[design@variables$weights]]
    max(1, sum(rows & !is.na(w) & w != 0) - 1)
  } else {
    max(1L, sum(rows) - 1L)
  }
}


# ── .degf_rows() ──────────────────────────────────────────────────────────────
#
# The rows `rows` of the columns `cols` of `data`, as a data frame. A df
# formula reads at most two columns and the row count, so .degf() slices
# those columns alone, not every column of `data`. Each column is sliced
# with `[`, as `data[rows, , drop = FALSE]` slices it, so the counts match.
#
# @param data A data.frame, the design's @data.
# @param cols Character, the columns to keep; NULL or duplicates allowed.
# @param rows Logical, full length: the rows to keep.
# @return A data.frame with `sum(rows)` rows and the unique `cols`.
#' @noRd
.degf_rows <- function(data, cols, rows) {
  # `[` keeps a row for an NA in `rows` too.
  n <- sum(rows | is.na(rows))
  vctrs::new_data_frame(.slice_cols(data[unique(cols)], rows), n = n)
}


# ── .degf_repweights() ────────────────────────────────────────────────────────
#
# survey::degf.svyrep.design(): the rank of the analysis weights, tol 1e-5,
# minus 1. The replicate columns are combined weights, so they are the
# analysis weights. survey removes the rows outside a subset from a replicate
# design, so only the rows in `rows` count (#399). Used by .degf() for a
# survey_replicate design and for a survey_nonprob design with replicate
# weights (#443, #451).
#
# @param design A design whose @variables$repweights names the columns.
# @param rows   Logical, full length: the rows that count.
# @return Numeric(1), at least 1.
#' @noRd
.degf_repweights <- function(design, rows) {
  # The columns as a matrix first, then the rows: a row subset of the data
  # frame would give the matrix row names, one string per row.
  rep_mat <- as.matrix(design@data[design@variables$repweights])
  if (!isTRUE(all(rows))) {
    rep_mat <- rep_mat[rows, , drop = FALSE]
  }
  max(1, .repweights_rank(rep_mat) - 1)
}


# ── .repweights_rank() ────────────────────────────────────────────────────────
#
# qr(rep_mat, tol = 1e-5)$rank, the rank survey uses, without qr() on the
# n x R matrix (plans/speed-profile.md, hotspot 2). qr() costs about
# 2 n R^2 flops in unblocked LINPACK code.
#
# LINPACK dqrdc2, the code behind qr(), takes the columns left to right. It
# keeps a column when the norm of its part orthogonal to the kept columns is
# at least tol times the column's own norm, and drops it otherwise.
# .gram_rank() makes the same decisions from a Gram matrix and proves each
# one. Three routes; the first that proves every decision gives the rank:
#   1. With at least 40 R rows, the Gram matrix of 20 R rows spread over the
#      data. Cost: about 20 R^3 flops plus n R per proof.
#   2. The Gram matrix of all rows, when n > R. Cost: about n R^2 flops.
#   3. qr() itself: when n <= R, when a squared column norm is outside 1e-200
#      to 1e200 (where the squares can underflow or overflow), or when
#      a decision cannot be proved.
#
# @param rep_mat Numeric matrix, the replicate weights over the rows that
#   count.
# @param tol     The relative tolerance of qr().
# @return Integer(1), the rank.
#' @noRd
.repweights_rank <- function(rep_mat, tol = 1e-5) {
  n <- nrow(rep_mat)
  n_rep <- ncol(rep_mat)
  if (n > n_rep) {
    # Integer weights would overflow in the squares.
    storage.mode(rep_mat) <- "double"
    col_sq <- colSums(rep_mat * rep_mat)
    # dqrdc2 scales its norms; these squares do not. Outside 1e-200 to 1e200
    # a square can underflow or overflow, so those weights take qr().
    zero <- col_sq == 0
    in_range <- all(is.finite(col_sq)) &&
      all(col_sq[!zero] > 1e-200 & col_sq[!zero] < 1e200) &&
      !any(rep_mat[, zero, drop = FALSE] != 0)
    if (in_range) {
      if (n >= 40L * n_rep) {
        sub_rows <- unique(round(seq(1, n, length.out = 20L * n_rep)))
        rank <- .gram_rank(rep_mat, col_sq, tol, sub_rows)
        if (!is.na(rank)) {
          return(rank)
        }
      }
      rank <- .gram_rank(rep_mat, col_sq, tol)
      if (!is.na(rank)) {
        return(rank)
      }
    }
  }
  qr(rep_mat, tol = tol)$rank
}


# ── .gram_rank() ──────────────────────────────────────────────────────────────
#
# The dqrdc2 rule of .repweights_rank() on the Gram matrix of `gram_rows`.
# Each column is scaled by its norm over all rows, sqrt(col_sq). A column
# with col_sq 0 is zero, and dqrdc2 never keeps it. For column j, `proj`
# holds its inner products with an orthonormal basis of the kept columns, so
# corr[j, j] - sum(proj^2) is its squared relative residual over
# `gram_rows`. `upper` is the Cholesky factor of the kept columns, and
# `coef` holds the coefficients of column j on them.
#
# A keep is proved on the Gram matrix. More rows never lower a residual sum
# of squares, so a residual over `gram_rows` is a lower bound for the
# residual over all rows. The squared residual must pass tol^2 by more than
# its error bound, noise * (1 + sum(|coef|))^2: the first-order effect of a
# perturbation of size `noise` in the scaled Gram matrix. `noise` is 100
# times (sqrt(n) + R) units of rounding; sqrt(n) units is the usual size of
# the rounding error of an n-term inner product.
#
# A drop is proved over all rows. Any coefficients give a residual at least
# as large as the least-squares residual, so when x_j - X_K coef, computed
# over all rows, is below tol times the norm of x_j by more than its
# rounding error, dqrdc2 drops column j too.
#
# @param rep_mat   Numeric matrix, n x R, with finite column totals.
# @param col_sq    Numeric(R), the squared column norms of `rep_mat`.
# @param tol       The relative tolerance of qr().
# @param gram_rows Integer row indices for the Gram matrix, or NULL for all
#   rows.
# @return Integer(1), the rank, or NA_integer_ when a decision cannot be
#   proved.
#' @noRd
.gram_rank <- function(rep_mat, col_sq, tol, gram_rows = NULL) {
  gram <- if (is.null(gram_rows)) {
    crossprod(rep_mat)
  } else {
    crossprod(rep_mat[gram_rows, , drop = FALSE])
  }
  fit <- .gram_decide(gram, col_sq, tol, nrow(rep_mat))
  if (is.null(fit)) {
    return(NA_integer_)
  }
  kept <- fit$kept
  dropped <- fit$dropped
  if (length(dropped) > 0L) {
    n <- nrow(rep_mat)
    nonzero <- fit$nonzero
    col_norm <- fit$col_norm
    coef_d <- fit$drop_coef[kept, dropped, drop = FALSE] / col_norm[kept]
    resid <- rep_mat[, nonzero[dropped], drop = FALSE] *
      rep(1 / col_norm[dropped], each = n) -
      rep_mat[, nonzero[kept], drop = FALSE] %*% coef_d
    rel_resid <- sqrt(colSums(resid * resid))
    err <- fit$noise *
      (1 + colSums(abs(fit$drop_coef[, dropped, drop = FALSE])))
    if (any(rel_resid + err >= tol)) {
      return(NA_integer_)
    }
  }
  length(kept)
}


# ── .gram_decide() ────────────────────────────────────────────────────────────
#
# The keep and drop decisions of .gram_rank() on a Gram matrix. A keep is
# proved here; a drop is only a candidate, and the caller proves it over all
# rows.
#
# @param gram    R x R Gram matrix of some rows of the replicate weights.
# @param col_sq  Numeric(R), the squared column norms over all n rows.
# @param tol     The relative tolerance of qr().
# @param n       The number of rows of the whole matrix (for the noise).
# @return NULL when a decision cannot be proved, else a named list: kept and
#   dropped (positions in `nonzero`), drop_coef, nonzero, col_norm, noise.
#' @noRd
.gram_decide <- function(gram, col_sq, tol, n) {
  nonzero <- which(col_sq > 0)
  col_norm <- sqrt(col_sq[nonzero])
  corr <- gram[nonzero, nonzero, drop = FALSE] / tcrossprod(col_norm)
  noise <- 100 * (sqrt(n) + ncol(gram)) * .Machine$double.eps
  n_col <- length(nonzero)
  upper <- matrix(0, n_col, n_col)
  drop_coef <- matrix(0, n_col, n_col)
  kept <- integer(0)
  dropped <- integer(0)
  for (j in seq_len(n_col)) {
    k <- length(kept)
    if (k == 0L) {
      proj <- numeric(0)
      coef <- numeric(0)
    } else {
      upper_k <- upper[seq_len(k), seq_len(k), drop = FALSE]
      proj <- backsolve(upper_k, corr[kept, j], transpose = TRUE)
      coef <- backsolve(upper_k, proj)
    }
    resid2 <- corr[j, j] - sum(proj^2)
    if (resid2 > tol^2 + noise * (1 + sum(abs(coef)))^2) {
      upper[seq_len(k), k + 1L] <- proj
      upper[k + 1L, k + 1L] <- sqrt(resid2)
      kept <- c(kept, j)
    } else if (resid2 < tol^2) {
      drop_coef[kept, j] <- coef
      dropped <- c(dropped, j)
    } else {
      return(NULL)
    }
  }
  list(
    kept = kept,
    dropped = dropped,
    drop_coef = drop_coef,
    nonzero = nonzero,
    col_norm = col_norm,
    noise = noise
  )
}


# ── .repweights_rank_cells() ──────────────────────────────────────────────────
#
# .repweights_rank() of the replicate rows of every cell, without a copy of
# a large cell's rows of the matrix. For a cell of at least 40 R rows (route
# 1 of .repweights_rank()), the squared column norms come from one pass over
# the columns, and the Gram matrix from the cell's 20 R spread rows. Each
# norm is sum() over the cell's rows in row order, the bits of colSums() on
# the cell's rows, so the decisions are the ones .repweights_rank() makes.
# A cell this cannot settle calls .repweights_rank() on its own rows: fewer
# than 40 R rows, a norm that is 0 or outside 1e-200 to 1e200, a candidate
# drop (its proof reads every row), or a decision not proved. A single cell
# that holds every row of rep_mat goes to .repweights_rank() as it is.
#
# @param rep_mat  Numeric (double) matrix, the replicate weights of every
#   data row.
# @param rows     Integer, the data rows in a cell, ascending.
# @param g        Integer, the cell of each of `rows` (1..n_cells).
# @param n_cells  The number of cells.
# @param tol      The relative tolerance of qr().
# @return Integer(n_cells), the rank of each cell (0 for a cell with no row).
#' @noRd
.repweights_rank_cells <- function(rep_mat, rows, g, n_cells, tol = 1e-5) {
  if (n_cells == 1L && length(rows) == nrow(rep_mat)) {
    return(.repweights_rank(rep_mat, tol))
  }
  counts <- tabulate(g, nbins = n_cells)
  # order() is stable, so each cell's rows stay ascending
  by_cell <- rows[order(g)]
  last <- cumsum(counts)
  first <- last - counts + 1L
  vapply(
    seq_len(n_cells),
    function(cell) {
      cell_rows <- by_cell[seq_len(counts[[cell]]) + first[[cell]] - 1L]
      rank <- .repweights_rank_spread(rep_mat, cell_rows, tol)
      if (is.na(rank)) {
        rank <- .repweights_rank(rep_mat[cell_rows, , drop = FALSE], tol)
      }
      rank
    },
    integer(1L)
  )
}

# The rank of rep_mat[cell_rows, ] by route 1 of .repweights_rank(), read
# from rep_mat in place, or NA_integer_ when route 1 does not settle it
# (see .repweights_rank_cells()). The norms are taken one column at a time:
# two copies of n_c values per column, not one n_c x R copy.
.repweights_rank_spread <- function(rep_mat, cell_rows, tol) {
  n <- length(cell_rows)
  n_rep <- ncol(rep_mat)
  if (n < 40L * n_rep) {
    return(NA_integer_)
  }
  sq <- vapply(
    seq_len(n_rep),
    function(j) {
      x <- rep_mat[cell_rows, j]
      sum(x * x)
    },
    numeric(1L)
  )
  if (!all(sq > 1e-200 & sq < 1e200)) {
    return(NA_integer_)
  }
  sub <- cell_rows[unique(round(seq(1, n, length.out = 20L * n_rep)))]
  fit <- .gram_decide(crossprod(rep_mat[sub, , drop = FALSE]), sq, tol, n)
  if (is.null(fit) || length(fit$dropped) > 0L) {
    return(NA_integer_)
  }
  length(fit$kept)
}


# ── .get_levels() ─────────────────────────────────────────────────────────────
#
# Return unique levels for a variable column, preserving factor level order
# (or ascending sort for non-factors). When na.rm = FALSE, NA is appended last
# regardless of factor ordering. When na.rm = TRUE, only non-NA values are
# returned, and factor levels absent from the data are dropped.
#
# @param x_col  Atomic vector (factor or plain vector).
# @param na.rm  Logical. If FALSE, NA is appended as a level.
# @return Atomic vector of levels (same type as x_col, except NA is always
#   NA_character_ for factors since factor levels are character).
.get_levels <- function(x_col, na.rm) {
  has_na <- anyNA(x_col)

  if (is.factor(x_col)) {
    # Factor: use declared level order; drop levels not present in data
    all_lvls <- levels(x_col)
    present <- unique(as.character(x_col[!is.na(x_col)]))
    kept_lvls <- all_lvls[all_lvls %in% present]
    if (!na.rm && has_na) {
      c(kept_lvls, NA_character_)
    } else {
      kept_lvls
    }
  } else {
    # Non-factor: sort unique non-NA values ascending
    non_na <- sort(unique(x_col[!is.na(x_col)]))
    if (!na.rm && has_na) {
      c(non_na, NA)
    } else {
      non_na
    }
  }
}


# ── .level_display() ──────────────────────────────────────────────────────────
#
# Display string for one level of a categorical focal variable. With
# label_values = TRUE and a value-label map, a numeric code is replaced by its
# label; a factor level is already its label string and falls through.
#
# @param lvl           One element of .get_levels() output.
# @param vl_map        Named character vector (labels named by code) or NULL.
# @param label_values  Logical.
# @return Character(1); NA_character_ for the NA level.
.level_display <- function(lvl, vl_map, label_values) {
  if (is.na(lvl)) {
    return(NA_character_)
  }
  key <- as.character(lvl)
  if (label_values && !is.null(vl_map) && key %in% names(vl_map)) {
    vl_map[[key]]
  } else {
    key
  }
}


# ── .value_label_map() ────────────────────────────────────────────────────────
#
# Invert a value-label vector (codes named by label) into a lookup of labels
# named by code, for .level_display(). A factor's levels are already its label
# strings, and the labels inferred from a factor are coded 1..k by position,
# so a factor gets no lookup: mapping a level such as "6" through the codes
# would relabel it with whichever level sits sixth.
#
# @param vl     Named vector from .extract_var_meta()$value_labels, or NULL.
# @param x_col  The focal column.
# @return Named character vector, or NULL.
.value_label_map <- function(vl, x_col) {
  if (is.null(vl) || is.factor(x_col)) {
    return(NULL)
  }
  structure(names(vl), names = as.character(vl))
}


# ── .focal_level_column() ─────────────────────────────────────────────────────
#
# Build the focal output column of a one-row-per-level result from the
# accumulated display strings. Returns a factor ordered by the value labels
# when label_values = TRUE and labels exist, else a character vector.
#
# @param acc_focal     Character vector of display strings.
# @param vl            Named vector of value labels, or NULL.
# @param label_values  Logical.
# @return Character vector or factor.
.focal_level_column <- function(acc_focal, vl, label_values) {
  if (label_values && !is.null(vl)) {
    factor(acc_focal, levels = names(vl))
  } else {
    acc_focal
  }
}


# ── Joint covariance across result rows ──────────────────────────────────────
#
# Each cell helper that can contribute to a joint covariance matrix returns a
# `joint` element alongside its scalar SE, built by one of three
# constructors:
#   .joint_infl(infl_mat) — Taylor: the cell's influence column (after any
#                           calibration projection), full design length.
#   .joint_rep(theta, est) — replicate: the cell's R per-replicate estimates
#                           and its full-sample estimate.
#   .joint_na()           — the cell has no variance (empty cell, or too many
#                           NA replicates); its row and column are NA.
# A cell helper with no joint form (two-phase, the SRS fallback for a
# survey_nonprob design without replicate weights) returns no `joint`, so the
# result stores no matrix and vcov() falls back to NA off-diagonals.
#
# Every cell's influence is computed on the full design with zeros outside its
# domain, so one reduction over the stacked columns gives the covariances
# between levels, between groups and across domains: the same matrix as
# survey::svyby(covmat = TRUE).

.joint_infl <- function(infl_mat) {
  list(kind = "infl", value = infl_mat[, 1L], est = NA_real_)
}

.joint_rep <- function(theta, est) {
  list(kind = "rep", value = theta, est = est)
}

.joint_na <- function() {
  list(kind = "na", value = NULL, est = NA_real_)
}


# ── .joint_vcov() ─────────────────────────────────────────────────────────────
#
# Reduce the per-cell `joint` elements of one result to its k x k covariance
# matrix, in row order. The Taylor reduction is .svy_recvar() over the stacked
# columns; its diagonal equals each cell's se^2 only when every live column is
# finite, because one non-finite column makes .svy_onestage() drop a stratum
# for every column. The replicate reduction is .svy_rep_vcov(); its diagonal
# equals each cell's .svy_rep_var() se^2 in exact arithmetic only, because
# the two sum in different orders.
#
# @param design  The design the cells were computed on.
# @param joint   List of length k: each element NULL or a .joint_*() value.
# @param mats    The .build_cluster_matrices() list (ctx$mats), or NULL to
#                build it here. Used on the Taylor route only.
# @return k x k numeric matrix, or NULL when any cell has no joint form.
.joint_vcov <- function(
  design,
  joint,
  mats = NULL,
  call = rlang::caller_env()
) {
  k <- length(joint)
  if (any(vapply(joint, is.null, logical(1L)))) {
    return(NULL)
  }
  kinds <- vapply(joint, function(j) j$kind, character(1L))
  live <- kinds != "na"
  out <- matrix(NA_real_, nrow = k, ncol = k)
  if (!any(live)) {
    return(out)
  }

  vals <- do.call(cbind, lapply(joint[live], function(j) j$value))
  if (all(kinds[live] == "infl")) {
    if (is.null(mats)) {
      mats <- .build_cluster_matrices(design@data, design@variables)
    }
    v <- .svy_recvar(
      vals,
      mats$clusters_mat,
      mats$strata_mat,
      mats$fpcs,
      lonely.psu = getOption("survey.lonely.psu", "remove"),
      call = call
    )
  } else {
    vars <- design@variables
    est <- vapply(joint[live], function(j) j$est, numeric(1L))
    v <- .svy_rep_vcov(
      vals,
      scale = vars$scale,
      rscales = .rep_rscales(vars, nrow(vals)),
      mse = isTRUE(vars$mse),
      coef = est
    )
  }
  out[live, live] <- v
  out
}


# ── .attach_joint_vcov() ──────────────────────────────────────────────────────
#
# Store a result's joint covariance matrix in attr(result, ".vcov"), named by
# names(coef(result)), for vcov.survey_result() to read. Call after
# .make_result_tibble() and before .apply_decimals(), so the names come from
# the unrounded, unrenamed result. Stores nothing when no cell has a joint
# form or the result has no rows.
#
# @param result  A survey_result tibble with its .survey_result attribute.
# @param design  The design the cells were computed on.
# @param joint   List of per-cell `joint` elements, in row order.
# @param v       NULL, or the matrix .joint_vcov() already returned for
#                `joint` (the Taylor SE step). When supplied, it is attached
#                and .joint_vcov() is not called again.
# @return result, possibly with a ".vcov" attribute.
.attach_joint_vcov <- function(
  result,
  design,
  joint,
  v = NULL,
  call = rlang::caller_env()
) {
  if (nrow(result) == 0L) {
    return(result)
  }
  if (is.null(v)) {
    v <- .joint_vcov(design, joint, call = call)
  }
  if (!is.null(v)) {
    nms <- .build_coef_names(result, attr(result, ".survey_result"))
    dimnames(v) <- list(nms, nms)
    attr(result, ".vcov") <- v
  }
  result
}


# ── .store_confint_inputs() ───────────────────────────────────────────────────
#
# Store the unrounded estimate and SE in the result's .survey_result
# attribute, named by names(coef(result)), for confint.survey_result() to
# read. Call before .apply_decimals(). confint() then does not depend on
# `decimals`, on which `variance` columns show, or on the row order of a
# filtered result (#458, #499).
#
# @param result    A survey_result tibble with its .survey_result attribute.
# @param estimate  Numeric vector of point estimates, in row order.
# @param se        Numeric vector of standard errors, in row order.
# @return result, with `estimate` and `se` added to its .survey_result.
.store_confint_inputs <- function(result, estimate, se) {
  sr <- attr(result, ".survey_result")
  nms <- if (nrow(result) == 0L) character(0) else .build_coef_names(result, sr)
  sr$estimate <- stats::setNames(as.numeric(estimate), nms)
  sr$se <- stats::setNames(as.numeric(se), nms)
  attr(result, ".survey_result") <- sr
  result
}


# ── Call context and stacked Taylor SEs ──────────────────────────────────────
#
# TAYLOR_SE_BLOCK is the largest number of influence columns that one
# stacked .svy_recvar() call takes when the caller needs only the diagonal.
# One stacked call builds a k x k matrix per stratum, so its memory grows
# with k^2. Blocks keep it small. For finite columns, entry [j, j] of a
# stacked call equals the one-column result, so the block size does not
# change any SE. The value 32 is the smallest of 16, 32 and 64 whose summed
# time on three large-cell benchmark calls was within 5% of the fastest
# (changelog/refactor-analysis-cell-performance.md).
TAYLOR_SE_BLOCK <- 32L

# ENGINE_PSU_BLOCK is the most columns of the n_b x columns matrix that
# .cell_engine_psu_totals() sums by PSU in one rowsum() call. 32 columns of
# 1e5 rows are 25 MB.
# nolint next: object_name_linter.
ENGINE_PSU_BLOCK <- 32L

# ── .cell_context() ───────────────────────────────────────────────────────────
#
# The work that is the same for every cell of one analysis call, done once
# per call: the cluster matrices on the Taylor route, the replicate weight
# matrix on the replicate route, and the lonely.psu option.
#
# @param design  A survey design object.
# @return Named list: taylor, replicate (logical), mats (the
#   .build_cluster_matrices() list, or NULL), rep_mat (numeric matrix, or
#   NULL), lonely.psu (character).
.cell_context <- function(design) {
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate) ||
    (S7::S7_inherits(design, survey_nonprob) && .nonprob_has_repweights(design))
  mats <- if (taylor) {
    .build_cluster_matrices(design@data, design@variables)
  }
  rep_mat <- if (replicate) {
    as.matrix(design@data[, design@variables$repweights, drop = FALSE])
  }
  list(
    taylor = taylor,
    replicate = replicate,
    mats = mats,
    rep_mat = rep_mat,
    lonely.psu = getOption("survey.lonely.psu", "remove")
  )
}

# ── .taylor_cell_se() ─────────────────────────────────────────────────────────
#
# The Taylor SE of each influence column in `vals`. When every value is
# finite and the caller supplies `v`, each SE comes from the diagonal of `v`.
# When every value is finite and `v` is NULL, the columns go to .svy_recvar()
# in consecutive blocks of at most TAYLOR_SE_BLOCK columns, and each SE comes
# from the block's diagonal. When any value is not finite, each column gets
# its own .svy_recvar() call and `v` is not used: one non-finite column makes
# .svy_onestage() drop a stratum for every column of its call, which would
# move the SE of a clean column.
#
# Applies no calibration projection. Raises only what .svy_recvar() raises.
#
# @param vals        Numeric matrix, n rows, k >= 1 columns: one influence
#                    column per live cell, in result row order.
# @param mats        The .build_cluster_matrices() list (ctx$mats).
# @param lonely.psu  The survey.lonely.psu option value (ctx$lonely.psu).
# @param v           NULL, or the k x k .svy_recvar() matrix of `vals` that
#                    the caller already computed for .vcov.
# @return Unnamed numeric vector of length k: the SE of each column.
.taylor_cell_se <- function(
  vals,
  mats,
  lonely.psu = getOption("survey.lonely.psu", "remove"),
  v = NULL,
  call = rlang::caller_env()
) {
  k <- ncol(vals)
  ok <- all(is.finite(vals))
  if (ok && !is.null(v)) {
    return(unname(sqrt(pmax(0, diag(v)))))
  }
  if (!ok) {
    se <- vapply(
      seq_len(k),
      function(j) {
        v <- .svy_recvar(
          vals[, j, drop = FALSE],
          mats$clusters_mat,
          mats$strata_mat,
          mats$fpcs,
          lonely.psu = lonely.psu,
          call = call
        )
        sqrt(max(0, v[1L, 1L]))
      },
      numeric(1L)
    )
    return(unname(se))
  }

  se <- numeric(k)
  for (start in seq(1L, k, by = TAYLOR_SE_BLOCK)) {
    blk <- start:min(k, start + TAYLOR_SE_BLOCK - 1L)
    v <- .svy_recvar(
      vals[, blk, drop = FALSE],
      mats$clusters_mat,
      mats$strata_mat,
      mats$fpcs,
      lonely.psu = lonely.psu,
      call = call
    )
    se[blk] <- sqrt(pmax(0, diag(v)))
  }
  unname(se)
}


# ── .variance_flush_se() ──────────────────────────────────────────────────────
#
# Flush one block of a Taylor buffer for get_variance() or get_covariance():
# the SE of each buffered cell from .taylor_cell_se(), with NaN for a cell
# under the na.rm = FALSE override. The override cell still joins the stacked
# call, so under survey.lonely.psu = "fail" its variance step can abort.
#
# @param columns   List of influence columns, one per buffered cell.
# @param override  Logical vector, one per buffered cell: TRUE when the
#                  na.rm = FALSE override sets that cell's SE to NaN.
# @param ctx       The call context from .cell_context().
# @return Unnamed numeric vector, one SE per buffered cell.
.variance_flush_se <- function(
  columns,
  override,
  ctx,
  call = rlang::caller_env()
) {
  se <- .taylor_cell_se(
    do.call(cbind, columns),
    ctx$mats,
    ctx$lonely.psu,
    call = call
  )
  se[override] <- NaN
  se
}


# ── .taylor_se_step() ─────────────────────────────────────────────────────────
#
# The SE step after the cell loop of get_freqs(), get_means() and
# get_totals(). On the Taylor route, one stacked .svy_recvar() call over every
# live cell gives the .vcov matrix, and each live cell's SE comes from
# .taylor_cell_se() with that matrix. Cells of kind "na" keep the SE the cell
# set. Off the Taylor route nothing runs. The caller runs this before any
# post-loop condition, so a lonely-PSU abort fires here.
#
# @param design     The design the cells were computed on.
# @param acc_joint  List of the per-cell `joint` elements, in row order. On
#                   the Taylor route every element is non-NULL.
# @param acc_se     Numeric vector of the per-cell SEs, in row order.
# @param ctx        The call context from .cell_context().
# @return Named list: se (acc_se with each live cell's SE filled in) and v
#   (the k x k .joint_vcov() matrix on the Taylor route, else NULL). Pass v
#   to .attach_joint_vcov().
.taylor_se_step <- function(
  design,
  acc_joint,
  acc_se,
  ctx,
  call = rlang::caller_env()
) {
  if (!ctx$taylor) {
    return(list(se = acc_se, v = NULL))
  }
  v_all <- .joint_vcov(design, acc_joint, mats = ctx$mats, call = call)
  kinds <- vapply(acc_joint, function(j) j$kind, character(1L))
  live <- kinds == "infl"
  if (any(live)) {
    vals <- do.call(cbind, lapply(acc_joint[live], function(j) j$value))
    acc_se[live] <- .taylor_cell_se(
      vals,
      ctx$mats,
      ctx$lonely.psu,
      v = v_all[live, live, drop = FALSE],
      call = call
    )
  }
  list(se = acc_se, v = v_all)
}


# ── The cell loop ─────────────────────────────────────────────────────────────
#
# get_means(), get_totals(), get_freqs(), get_ratios() and get_quantiles()
# run one shared skeleton through .run_cells():
#
#   1. .warn_single_level_groups()  warn on a group variable with < 2 levels
#   2. .group_cells_or_all()        build the group cells (one when ungrouped)
#   3. compute(cells, call)         the statistic's own step: it runs
#                                   .cell_loop() and its SE step
#   4. .warn_small_cells()          the AAPOR small-cell warning
#   5. .cell_groups_df()            one groups_df row per result row
#
# compute is a function in the statistic's -helpers.R file (.mean_cells(),
# .total_cells(), .freq_cells(), .ratio_cells(), .quantile_cells()). It
# returns a named list with at least `cell` and `small_ns` from .cell_loop();
# every other element is the statistic's own column and passes through.

# ── .warn_single_level_groups() ───────────────────────────────────────────────
#
# Warn once for each group variable with fewer than two observed non-NA
# levels in the domain. Class surveycore_warning_single_level.
#
# @param design       A survey design object.
# @param group_vars   Character vector of group column names.
# @param domain_mask  Logical vector, one per row of design@data.
# @param style        "row" (means, totals, ratios), "quantile" (the message
#                     ends "per quantile.") or "freqs" (get_freqs()'s own
#                     two messages, one for zero levels and one for one).
# @return NULL, invisibly.
.warn_single_level_groups <- function(
  design,
  group_vars,
  domain_mask,
  style = c("row", "quantile", "freqs")
) {
  style <- match.arg(style)
  tail <- if (style == "quantile") {
    " Grouped estimates will have a single row per quantile."
  } else {
    " Grouped estimates will have a single row."
  }
  for (gv in group_vars) {
    gv_vals <- design@data[[gv]][domain_mask]
    uniq_lvls <- unique(gv_vals[!is.na(gv_vals)])
    if (length(uniq_lvls) >= 2L) {
      next
    }
    if (style == "freqs") {
      .warn_single_level_freqs(gv, uniq_lvls)
      next
    }
    cli::cli_warn(
      c(
        "!" = paste0(
          "Grouping variable {.field {gv}} has only one observed level ",
          if (length(uniq_lvls) == 1L) {
            "({.val {as.character(uniq_lvls[[1L]])}})."
          } else {
            "."
          },
          tail
        )
      ),
      class = "surveycore_warning_single_level"
    )
  }
  invisible(NULL)
}

# get_freqs()'s wording of the single-level warning: one message for a group
# variable with no non-NA level, another for one with one level.
.warn_single_level_freqs <- function(gv, uniq_lvls) {
  if (length(uniq_lvls) == 0L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "Grouping variable {.field {gv}} has no non-{.code NA} ",
          "observed levels. Grouped estimates will have a single row."
        )
      ),
      class = "surveycore_warning_single_level"
    )
  } else {
    lvl_str <- as.character(uniq_lvls[[1L]])
    cli::cli_warn(
      c(
        "!" = paste0(
          "Grouping variable {.field {gv}} has only one observed level ",
          "({.val {lvl_str}}). Grouped estimates will have a single row."
        )
      ),
      class = "surveycore_warning_single_level"
    )
  }
}

# ── .group_cells_or_all() ─────────────────────────────────────────────────────
#
# The cells of one analysis call. Grouped: the .build_group_cells() cells.
# Ungrouped: one cell, the whole domain.
#
# @return Named list: group_vars; grouped (logical); combos (data.frame, one
#   row per cell; zero columns when ungrouped); rows (the .build_group_cells()
#   row lists, or NULL); n (the number of cells); n_data (nrow of the data);
#   domain_mask; min_cell_n (read by .cell_loop()).
.group_cells_or_all <- function(
  design,
  group_vars,
  domain_mask,
  # nolint next: object_name_linter.
  na.rm,
  min_cell_n
) {
  grouped <- length(group_vars) > 0L
  if (grouped) {
    group_cells <- .build_group_cells(
      design@data,
      group_vars,
      domain_mask,
      na.rm
    )
    combos <- group_cells$combos
    rows <- group_cells$rows
    n <- nrow(combos)
  } else {
    combos <- data.frame()
    rows <- NULL
    n <- 1L
  }
  list(
    group_vars = group_vars,
    grouped = grouped,
    combos = combos,
    rows = rows,
    n = n,
    n_data = nrow(design@data),
    domain_mask = domain_mask,
    min_cell_n = min_cell_n
  )
}

# ── .cell_loop() ──────────────────────────────────────────────────────────────
#
# Run cell_fn once per cell, in cell order. cell_fn(mask) gets the cell's
# logical row mask (the domain mask when ungrouped) and returns a list:
#   rows     list of result-row records, one named list per result row;
#   check_n  the unweighted counts the small-cell rule checks (NULL for
#            none). A count is small when it is not NA, above 0 and below
#            cells$min_cell_n.
#
# @param cells    The .group_cells_or_all() list.
# @param cell_fn  function(mask).
# @param acc      NULL, or an earlier .cell_loop() result to append to
#                 (get_freqs() runs the loop once per variable).
# @return Named list: rows (every record, in result row order); cell
#   (integer, the cell of each record); small_ns (the small counts).
.cell_loop <- function(cells, cell_fn, acc = NULL) {
  out <- vector("list", cells$n)
  small_ns <- integer(0)
  for (ci in seq_len(cells$n)) {
    mask <- if (cells$grouped) {
      .cell_mask(cells$rows[[ci]], cells$n_data)
    } else {
      cells$domain_mask
    }
    res <- cell_fn(mask)
    for (n in res$check_n) {
      if (!is.na(n) && n > 0L && n < cells$min_cell_n) {
        small_ns <- c(small_ns, n)
      }
    }
    out[[ci]] <- res$rows
  }
  list(
    rows = c(acc$rows, unlist(out, recursive = FALSE)),
    cell = c(acc$cell, rep(seq_len(cells$n), lengths(out))),
    small_ns = c(acc$small_ns, small_ns)
  )
}

# ── .cell_col() ───────────────────────────────────────────────────────────────
#
# One result column from the .cell_loop() records: the `field` of every
# record, in row order. A record whose field is NULL adds nothing to an
# atomic column and a NULL element to a list column. `proto` (numeric(0),
# integer(0), character(0) or list()) sets the type of an empty column; the
# values combine with c(), so the type is the one a c() accumulator gives.
.cell_col <- function(loop, field, proto) {
  vals <- lapply(loop$rows, `[[`, field)
  if (is.list(proto)) {
    return(c(proto, vals))
  }
  c(proto, unlist(vals))
}

# ── .warn_small_cells() ───────────────────────────────────────────────────────
#
# The AAPOR small-cell warning, class surveycore_warning_small_cell, when
# small_ns is not empty.
.warn_small_cells <- function(small_ns, min_cell_n) {
  n_small <- length(small_ns)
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
  invisible(NULL)
}

# ── .cell_groups_df() ─────────────────────────────────────────────────────────
#
# The group columns of the result: the cell's combination for each result
# row, with group labels applied. An empty data.frame when ungrouped or when
# there are no rows.
.cell_groups_df <- function(cells, cell, design, label_values) {
  if (!cells$grouped || length(cell) == 0L) {
    return(data.frame())
  }
  groups_df <- cells$combos[cell, , drop = FALSE]
  rownames(groups_df) <- NULL
  .apply_group_labels(groups_df, cells$group_vars, design, label_values)
}

# ── .run_cells() ──────────────────────────────────────────────────────────────
#
# The shared skeleton of the five cell functions (see "The cell loop"
# above). Conditions come in this order: single-level warnings, whatever
# compute raises, the small-cell warning.
#
# @param compute  function(cells, call): the statistic's cell step. It must
#                 return a named list with `cell` and `small_ns`.
# @param single_level  Passed to .warn_single_level_groups() as `style`.
# @param call     The caller's frame: compute passes it to every helper that
#                 can abort, so an error names the get_*() function.
# @return compute's list, plus groups_df.
.run_cells <- function(
  design,
  group_vars,
  domain_mask,
  # nolint next: object_name_linter.
  na.rm,
  min_cell_n,
  label_values,
  compute,
  single_level = "row",
  call = rlang::caller_env()
) {
  .warn_single_level_groups(design, group_vars, domain_mask, single_level)
  cells <- .group_cells_or_all(
    design,
    group_vars,
    domain_mask,
    na.rm,
    min_cell_n
  )
  out <- compute(cells, call)
  .warn_small_cells(out$small_ns, min_cell_n)
  out$groups_df <- .cell_groups_df(cells, out$cell, design, label_values)
  out
}


# ── The cell engine ───────────────────────────────────────────────────────────
#
# Every cell of one call in one pass over the rows, in place of one pass per
# cell. A cell's influence column is zero outside the cell, and
# .svy_onestage() first sums each column by PSU. So the engine builds the
# PSU x cell totals first, and the variance step runs on an n_psus x cells
# matrix in place of an n x cells one. Inside one PSU, rowsum() adds the same
# values in the same row order as the per-cell path does. On a
# replicate design, the replicate totals of every cell come from one keyed
# rowsum() of the replicate matrix (one crossprod() when there is one cell).
#
# The engine is plain R and stores nothing on the design. The statistic's
# own step (.mean_cells_engine(), .total_cells_engine(),
# .ratio_cells_engine(), .freq_cells_engine()) builds its values and
# influence columns from these parts:
#
#   .cell_engine_setup()       NULL (the caller keeps the per-cell path) or
#                              the `eng` list below
#   .cell_engine_keep()        the `eng` list restricted to some rows
#   .cell_engine_sums()        cells x k sums by a dense key
#   .cell_engine_psu_totals()  the n_psus x (cells * k) totals of influence
#                              columns (Taylor)
#   .cell_engine_taylor_se()   the variance of those totals: SE and vcov
#   .cell_engine_rep_sums()    the R x cells replicate totals (replicate)
#   .cell_engine_rep_se()      SE and vcov from replicate estimates
#   .cell_engine_srs_var()     the .srs_mean_var() of every cell
#
# A statistic step returns NULL before it raises any condition when its
# values or influence values are not finite; the caller then runs the
# per-cell path, which handles them as before.

# ── .cell_engine_setup() ──────────────────────────────────────────────────────
#
# Decide whether the engine covers the call, and do the work every statistic
# shares: the cell of each row, the weights, and the row count and weight
# total of each cell.
#
# The engine does not cover, and this returns NULL for:
#   - na.rm = FALSE;
#   - a design that is not survey_taylor or survey_replicate;
#   - a design with calibration;
#   - no cells, or a weight that is not finite;
#   - Taylor: what .cell_engine_psu_frame() refuses.
#
# @param design  A survey design object.
# @param cells   The .group_cells_or_all() list.
# @param keep    Logical vector, one per row of design@data, or NULL: the
#                rows whose values can enter a cell (the non-NA rows).
# @param na.rm   Logical.
# @return NULL, or a named list: route ("taylor" or "replicate"); rows (the
#   data rows that enter a cell, ascending); g (the cell of each,
#   1..n_cells); n_cells (the number of cells); w (the weights on rows);
#   n_g (rows per cell); w_sum (weight total per cell); live (n_g > 0 &
#   w_sum > 0, the cells the per-cell path does not return as empty);
#   lonely_psu; vars (the design @variables). Taylor adds pf (the
#   .cell_engine_psu_frame() list) and psu (the PSU of each row). Replicate
#   adds rep_mat (the n x R double matrix of replicate weights).
.cell_engine_setup <- function(
  design,
  cells,
  keep,
  # nolint next: object_name_linter.
  na.rm
) {
  route <- .cell_engine_route(design, na.rm)
  if (is.null(route) || cells$n == 0L) {
    return(NULL)
  }
  vars <- design@variables
  lonely_psu <- getOption("survey.lonely.psu", "remove")
  pf <- NULL
  if (route == "taylor") {
    pf <- .cell_engine_psu_frame(
      .build_cluster_matrices(design@data, vars),
      lonely_psu
    )
    if (is.null(pf)) {
      return(NULL)
    }
  }

  id <- .cell_engine_ids(cells)
  rows <- which(if (is.null(keep)) id > 0L else id > 0L & keep)
  g <- id[rows]
  w <- as.double(design@data[[vars$weights]][rows])
  if (!all(is.finite(w))) {
    return(NULL)
  }
  eng <- list(
    route = route,
    rows = rows,
    g = g,
    n_cells = cells$n,
    w = w,
    lonely_psu = lonely_psu,
    vars = vars
  )
  if (route == "taylor") {
    eng$pf <- pf
    eng$psu <- pf$psu[rows]
  } else {
    eng$rep_mat <- as.matrix(design@data[, vars$repweights, drop = FALSE])
    storage.mode(eng$rep_mat) <- "double"
  }
  .cell_engine_counts(eng)
}

# Sets eng$n_g (rows per cell), eng$w_sum (weight total per cell) and
# eng$live (n_g > 0 & w_sum > 0) from eng$g and eng$w.
.cell_engine_counts <- function(eng) {
  eng$n_g <- tabulate(eng$g, nbins = eng$n_cells)
  eng$w_sum <- .cell_engine_sums(eng$w, eng$g, eng$n_cells)[, 1L]
  eng$live <- eng$n_g > 0L & eng$w_sum > 0
  eng
}

# ── .cell_engine_keep() ───────────────────────────────────────────────────────
#
# The .cell_engine_setup() list restricted to the rows where keep is TRUE,
# with the counts of each cell computed again. get_freqs() builds one setup
# for all its variables (keep = NULL) and restricts it to the non-NA rows of
# each variable, so the PSU frame and the replicate matrix are built once.
#
# @param eng   The .cell_engine_setup() list.
# @param keep  Logical vector, one per row of design@data.
# @return The list, with rows, g, w, psu (Taylor), n_g, w_sum and live for
#   the kept rows only.
.cell_engine_keep <- function(eng, keep) {
  sel <- keep[eng$rows]
  if (all(sel)) {
    return(eng)
  }
  eng$rows <- eng$rows[sel]
  eng$g <- eng$g[sel]
  eng$w <- eng$w[sel]
  if (!is.null(eng$psu)) {
    eng$psu <- eng$psu[sel]
  }
  .cell_engine_counts(eng)
}

# "taylor" or "replicate" when the engine covers the design and na.rm, else
# NULL: na.rm = FALSE, another design class, a design with calibration, or a
# main weight column that the class validator refuses.
# nolint next: object_name_linter.
.cell_engine_route <- function(design, na.rm) {
  route <- if (S7::S7_inherits(design, survey_taylor)) {
    "taylor"
  } else if (S7::S7_inherits(design, survey_replicate)) {
    "replicate"
  }
  if (is.null(route) || !isTRUE(na.rm) || length(design@calibration) > 0L) {
    return(NULL)
  }
  if (!.cell_engine_weights_valid(design@data[[design@variables$weights]])) {
    return(NULL)
  }
  route
}

# TRUE when the weight column w passes .validate_class_weights(): numeric,
# no non-NA value of 0 or below, no infinite value. A design that fails it
# can only come from an @data write without validation (a file saved before
# the check). The per-cell path of factor totals and Taylor ratios writes
# columns to @data, which runs the validator and aborts there; sending the
# design to the per-cell path keeps that abort for every statistic. min()
# and max() read the column without a copy; only a column with NA is
# subset first.
.cell_engine_weights_valid <- function(w) {
  if (!is.numeric(w)) {
    return(FALSE)
  }
  if (anyNA(w)) {
    w <- w[!is.na(w)]
  }
  length(w) == 0L || (min(w) > 0 && max(w) < Inf)
}

# The cell of each data row (1..cells$n), 0 for a row in no cell.
.cell_engine_ids <- function(cells) {
  if (!cells$grouped) {
    return(as.integer(cells$domain_mask))
  }
  id <- integer(cells$n_data)
  id[unlist(cells$rows, use.names = FALSE)] <- rep.int(
    seq_len(cells$n),
    lengths(cells$rows)
  )
  id
}

# ── .cell_engine_psu_frame() ──────────────────────────────────────────────────
#
# One row per stage-1 PSU: its stratum code, its stratum's PSU count and its
# population size. The PSU numbering is the one .svy_onestage() uses: the
# cluster code when each cluster lies in one stratum, else a code for each
# (stratum, cluster) pair.
#
# Returns NULL, and the caller keeps the per-cell path, when the variance is
# not one .svy_onestage() fast-path call on the PSU totals:
#   - a later stage with a population size (.svy_multistage() recurses);
#   - a lonely.psu value outside the five known ones;
#   - a population size that gives an NA correction, or a correction that is
#     not constant within a stratum. .svy_onestage() sends these to the
#     vendored per-stratum loop, whose result for a correction that varies
#     within a stratum depends on the row order.
#
# @param mats        The .build_cluster_matrices() list.
# @param lonely_psu  The survey.lonely.psu option value.
# @return NULL, or a named list: psu (the PSU of each data row, 1..n_psus),
#   n_psus, strata, n_psu and fpc (one per PSU; fpc NULL without a population
#   size).
.cell_engine_psu_frame <- function(mats, lonely_psu) {
  popsize <- mats$fpcs$popsize
  if (!is.null(popsize) && ncol(mats$clusters_mat) > 1L) {
    return(NULL)
  }
  s <- mats$strata_mat[, 1L]
  clusters <- mats$clusters_mat[, 1L]
  n_psu <- mats$fpcs$sampsize[, 1L]
  fpc <- if (!is.null(popsize)) popsize[, 1L]
  if (
    !.cell_engine_lonely_known(lonely_psu) || !.cell_engine_f_ok(fpc, n_psu, s)
  ) {
    return(NULL)
  }
  psu_stratum <- integer(max(clusters))
  psu_stratum[clusters] <- s
  psu <- if (all(psu_stratum[clusters] == s)) {
    clusters
  } else {
    .group_codes(clusters, s)
  }
  n_psus <- max(psu)
  # First row of each PSU: assigning in reverse leaves the first row
  first <- integer(n_psus)
  first[rev(psu)] <- rev(seq_along(psu))
  list(
    psu = psu,
    n_psus = n_psus,
    strata = s[first],
    n_psu = n_psu[first],
    fpc = if (!is.null(fpc)) fpc[first]
  )
}

# TRUE when x is one of the five survey.lonely.psu values that the
# .svy_onestage() fast path knows.
.cell_engine_lonely_known <- function(x) {
  is.character(x) &&
    length(x) == 1L &&
    x %in% c("remove", "adjust", "certainty", "average", "fail")
}

# TRUE when there is no population size, or when the stage-1 correction
# (fpc - n) / fpc of every row is known and constant within its stratum s.
.cell_engine_f_ok <- function(fpc, n_psu, s) {
  if (is.null(fpc)) {
    return(TRUE)
  }
  f <- ifelse(fpc == Inf, 1, (fpc - n_psu) / fpc)
  if (anyNA(f)) {
    return(FALSE)
  }
  f_h <- numeric(max(s))
  f_h[rev(s)] <- rev(f)
  all(f == f_h[s])
}

# ── .cell_engine_sums() ───────────────────────────────────────────────────────
#
# The n_cells x k sums of the columns of x by the dense key g (1..n_cells),
# with a zero row for a key that has no row.
#
# Each sum is sum() (or colSums()) over the cell's rows in row order. These
# add in extended precision, as the per-cell path's sum() calls do, so each
# result has the per-cell path's bits. rowsum() adds in double precision: a
# cell whose weighted values cancel to exactly 0, or whose values are all
# one number, then gets a total or a mean off by rounding noise. That noise
# turned a zero ratio denominator into 5.6e-17 (no abort) and the deff of a
# constant cell from NaN into 1.87. With one key every row is in it, so
# colSums() gives the sums directly.
.cell_engine_sums <- function(x, g, n_cells) {
  x <- as.matrix(x)
  if (n_cells == 1L) {
    return(matrix(colSums(x), 1L))
  }
  out <- matrix(0, n_cells, ncol(x))
  counts <- tabulate(g, nbins = n_cells)
  # order() is stable, so the rows of a cell keep their order
  xs <- x[order(g), , drop = FALSE]
  last <- cumsum(counts)
  for (cell in which(counts > 0L)) {
    in_cell <- (last[[cell]] - counts[[cell]] + 1L):last[[cell]]
    out[cell, ] <- colSums(xs[in_cell, , drop = FALSE])
  }
  out
}

# ── .cell_engine_psu_totals() ─────────────────────────────────────────────────
#
# The PSU totals of k influence columns per cell (Taylor).
#
# A rowsum() keyed by (cell, PSU) hashes n_psus x n_cells keys and names as
# many rows: 36 ms for 24 cells on 1e5 rows and 3,000 PSUs. Here each block
# of cells writes its rows' values into an n_b x (cells * k) matrix, zero
# outside a row's own cell, and one rowsum() by PSU sums it: 16 ms. A sum
# with added zeros has the same bits, so each total equals the per-cell
# path's. Blocks of at most ENGINE_PSU_BLOCK columns bound the matrix; every
# row is in one cell, so each row is read once. One column needs no matrix:
# a rowsum() padded with one zero per PSU returns every PSU in order. One
# cell needs no zeros either: its influence matrix is summed by PSU as it is.
#
# @param eng   The .cell_engine_setup() list (route "taylor").
# @param infl  Numeric matrix (or vector, k = 1), one row per eng$rows.
# @return n_psus x (n_cells * k) matrix; column (cell - 1) * k + j holds
#   column j of cell `cell`.
.cell_engine_psu_totals <- function(eng, infl) {
  infl <- as.matrix(infl)
  n_psus <- eng$pf$n_psus
  n_cells <- eng$n_cells
  k <- ncol(infl)
  if (n_cells * k == 1L) {
    s <- rowsum(
      c(infl[, 1L], numeric(n_psus)),
      c(eng$psu, seq_len(n_psus)),
      reorder = TRUE
    )
    return(matrix(s, n_psus, 1L))
  }
  out <- matrix(0, n_psus, n_cells * k)
  per_block <- max(1L, ENGINE_PSU_BLOCK %/% k)
  for (first in seq(1L, n_cells, by = per_block)) {
    blk <- first:min(n_cells, first + per_block - 1L)
    if (n_cells == 1L) {
      # One cell holds every row: infl is the block matrix
      s <- rowsum(infl, eng$psu, reorder = FALSE)
      out[as.integer(rownames(s)), ] <- s
      next
    }
    in_blk <- which(eng$g >= first & eng$g <= max(blk))
    if (length(in_blk) == 0L) {
      next
    }
    # Column of each row's value j within the block
    base <- (eng$g[in_blk] - first) * k
    m <- matrix(0, length(in_blk), length(blk) * k)
    for (j in seq_len(k)) {
      m[cbind(seq_along(in_blk), base + j)] <- infl[in_blk, j]
    }
    s <- rowsum(m, eng$psu[in_blk], reorder = FALSE)
    cols <- (first - 1L) * k + seq_len(length(blk) * k)
    out[as.integer(rownames(s)), cols] <- s
  }
  out
}

# ── .cell_engine_taylor_se() ──────────────────────────────────────────────────
#
# The Taylor variance of PSU totals: one .svy_onestage() call over the live
# columns, as the per-cell path's stacked .svy_recvar() call. A lonely-PSU
# abort fires here, and only when a column is live, as before.
#
# @param eng   The .cell_engine_setup() list (route "taylor").
# @param tot   n_psus x m matrix from .cell_engine_psu_totals(), finite.
# @param live  Logical(m): the columns with a variance.
# @return Named list: se (numeric(m), NA where not live) and v (m x m,
#   NA rows and columns where not live).
.cell_engine_taylor_se <- function(eng, tot, live, call = rlang::caller_env()) {
  m <- ncol(tot)
  v <- matrix(NA_real_, m, m)
  if (any(live)) {
    pf <- eng$pf
    v[live, live] <- .svy_onestage(
      tot[, live, drop = FALSE],
      pf$strata,
      seq_len(pf$n_psus),
      pf$n_psu,
      pf$fpc,
      lonely.psu = eng$lonely_psu,
      stage = 1L,
      call = call
    )
  }
  se <- rep(NA_real_, m)
  se[live] <- sqrt(pmax(0, diag(v)[live]))
  list(se = se, v = v)
}

# ── .cell_engine_rep_sums() ───────────────────────────────────────────────────
#
# Replicate totals: the R x n_keys sums over eng$rows of the replicate weights,
# times one column of `mult` or times 1, by key (1..n_keys). With one key, one
# crossprod() gives every column, as the per-cell path computes them.
#
# @param eng   The .cell_engine_setup() list (route "replicate").
# @param mult  NULL, or a numeric matrix (or vector), one row per eng$rows.
# @param ones  TRUE adds the sums of the replicate weights themselves, first.
# @param key   Integer, one per eng$rows, in 1..n_keys. Default: the cell.
# @param n_keys     The number of keys. Default: the number of cells.
# @return List of R x n_keys matrices: the plain sums when `ones`, then one per
#   column of `mult`.
.cell_engine_rep_sums <- function(
  eng,
  mult = NULL,
  ones = FALSE,
  key = eng$g,
  n_keys = eng$n_cells
) {
  n <- nrow(eng$rep_mat)
  m_sel <- cbind(if (ones) rep(1, length(eng$rows)), mult)
  if (n_keys == 1L) {
    m_full <- matrix(0, n, ncol(m_sel))
    m_full[eng$rows, ] <- m_sel
    tot <- crossprod(eng$rep_mat, m_full)
    return(lapply(seq_len(ncol(m_sel)), function(j) tot[, j, drop = FALSE]))
  }
  key_full <- integer(n)
  key_full[eng$rows] <- key
  lapply(seq_len(ncol(m_sel)), function(j) {
    x <- if (ones && j == 1L) {
      eng$rep_mat
    } else {
      m_full <- numeric(n)
      m_full[eng$rows] <- m_sel[, j]
      eng$rep_mat * m_full
    }
    s <- rowsum(x, key_full, reorder = FALSE)
    ids <- as.integer(rownames(s))
    out <- matrix(0, n_keys, ncol(s))
    out[ids[ids > 0L], ] <- s[ids > 0L, , drop = FALSE]
    t(out)
  })
}

# ── .cell_engine_rep_se() ─────────────────────────────────────────────────────
#
# SE and vcov from replicate estimates. Each live column's SE is its own
# .svy_rep_var() call, in column order, so an NA replicate is dropped and an
# all-NA column aborts as before. The vcov is one .svy_rep_vcov() call.
#
# @param eng    The .cell_engine_setup() list (route "replicate").
# @param theta  R x m matrix of replicate estimates (may hold NA).
# @param est    numeric(m): the full-sample estimates.
# @param live   Logical(m).
# @return Named list: se (numeric(m), NA where not live) and v (m x m).
.cell_engine_rep_se <- function(
  eng,
  theta,
  est,
  live,
  call = rlang::caller_env()
) {
  vars <- eng$vars
  m <- ncol(theta)
  rscales <- .rep_rscales(vars, nrow(theta))
  se <- rep(NA_real_, m)
  for (j in which(live)) {
    vj <- .svy_rep_var(
      theta[, j],
      scale = vars$scale,
      rscales = rscales,
      mse = isTRUE(vars$mse),
      coef = est[[j]],
      call = call
    )
    se[[j]] <- sqrt(max(0, vj))
  }
  v <- matrix(NA_real_, m, m)
  if (any(live)) {
    v[live, live] <- .svy_rep_vcov(
      theta[, live, drop = FALSE],
      scale = vars$scale,
      rscales = rscales,
      mse = isTRUE(vars$mse),
      coef = est[live]
    )
  }
  list(se = se, v = v)
}

# ── .cell_engine_srs_var() ────────────────────────────────────────────────────
#
# .srs_mean_var() of every cell and column at once.
#
# @param eng  The .cell_engine_setup() list.
# @param y    Numeric matrix (or vector), one row per eng$rows.
# @return n_cells x k matrix; NA where the cell's n is below 2. n counts the
#   rows with a nonzero weight on a Taylor design and every row on a replicate
#   design, as .srs_mean_var()'s callers do.
.cell_engine_srs_var <- function(eng, y) {
  y <- as.matrix(y)
  g <- eng$g
  w <- eng$w
  n <- if (eng$route == "taylor") {
    tabulate(g[w != 0], nbins = eng$n_cells)
  } else {
    eng$n_g
  }
  ybar <- .cell_engine_sums(w * y, g, eng$n_cells) / eng$w_sum
  dev <- .cell_engine_sums(w * (y - ybar[g, , drop = FALSE])^2, g, eng$n_cells)
  out <- n / (n - 1) * dev / eng$w_sum / n
  out[n < 2L, ] <- NA_real_
  out
}

# The small-cell counts of the engine: not NA, above 0, below min_cell_n.
.cell_engine_small <- function(n, min_cell_n) {
  n[!is.na(n) & n > 0L & n < min_cell_n]
}


# ── .nonprob_rep_na_warn() ────────────────────────────────────────────────────
#
# Issue a warning when >5% of bootstrap replicates produce NA estimates for a
# survey_nonprob domain cell. Returns TRUE (sentinel) when all replicates are
# NA (caller must return NA-filled result). Returns NULL otherwise.
#
# @param design     A survey design object.
# @param na_frac    Fraction of replicates that are NA (0 to 1).
# @param na_dropped Integer count of NA replicates.
# @param R          Total number of replicates.
# @param scale      The scale factor used in the variance formula.
# @return NULL (no action), or TRUE (all-NA sentinel).
# @noRd
.nonprob_rep_na_warn <- function(design, na_frac, na_dropped, R, scale) {
  if (!S7::S7_inherits(design, survey_nonprob)) {
    return(NULL)
  }
  if (na_frac == 0) {
    return(NULL)
  }
  if (na_frac > 0.05) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{na_dropped} of {R} replicates have no observations in ",
          "this domain ({round(100 * na_frac, 1)}% of R)."
        ),
        "i" = paste0(
          "Standard errors for this cell understate variance because the ",
          "scale factor {.code {round(scale, 4)}} was computed for {R} ",
          "replicates but only {R - na_dropped} contribute."
        ),
        "i" = paste0(
          "Consider collapsing small domain categories or increasing R in ",
          "{.fn surveywts::create_bootstrap_weights}."
        )
      ),
      class = "surveycore_warning_domain_replicates_na"
    )
  }
  if (na_frac == 1.0) {
    return(TRUE) # sentinel: caller must return its own NA-filled result shape
  }
  NULL
}

# ── Shared steps of the get_*() skeleton ──────────────────────────────────────
#
# Small blocks that the get_*() functions and their cell helpers repeated
# word for word. Each keeps the text, class and `call` of the copies it
# replaced.

# ── .require_one_var() ────────────────────────────────────────────────────────
#
# Aborts with surveycore_error_wrong_variable_count when `x` resolved to a
# number of columns other than one. `fn` names the get_*() function in the
# message; `call` is that function's frame.
.require_one_var <- function(x_names, fn, call = rlang::caller_env()) {
  if (length(x_names) != 1L) {
    cli::cli_abort(
      c(
        "x" = "{.fn {fn}} requires exactly one variable.",
        "i" = "{.arg x} resolved to {length(x_names)} variable{?s}."
      ),
      call = call,
      class = "surveycore_error_wrong_variable_count"
    )
  }
  invisible(TRUE)
}

# ── .check_all_na_levels() ────────────────────────────────────────────────────
#
# The all-NA checks of a categorical variable, then its levels. With
# na.rm = FALSE and every domain value NA: abort, surveycore_error_all_na.
# With no level left: warn with `warn_class`, which names the calling
# function (surveycore_warning_all_na_freqs, _all_na_totals). Returns the
# .get_levels() levels, of length 0 after the warning.
.check_all_na_levels <- function(
  x_domain,
  name,
  # nolint next: object_name_linter.
  na.rm,
  warn_class,
  call = rlang::caller_env()
) {
  if (!na.rm && all(is.na(x_domain))) {
    cli::cli_abort(
      c(
        "x" = "All values of {.field {name}} are {.code NA}.",
        "i" = paste0(
          "Cannot compute estimate with {.arg na.rm = FALSE}. ",
          "Set {.arg na.rm = TRUE} to exclude {.code NA} values."
        )
      ),
      call = call,
      class = "surveycore_error_all_na"
    )
  }
  x_levels <- .get_levels(x_domain, na.rm)
  if (length(x_levels) == 0L) {
    .warn_all_na_levels(name, warn_class)
  }
  x_levels
}

# The "Returning 0 rows" warning of .check_all_na_levels(), on its own for
# the freqs engine, which finds the levels of every variable first.
.warn_all_na_levels <- function(name, warn_class) {
  cli::cli_warn(
    c(
      "!" = paste0(
        "All values of {.field {name}} are {.code NA} with ",
        "{.arg na.rm = TRUE}. Returning 0 rows."
      )
    ),
    class = warn_class
  )
}

# ── .twophase_cal_weights() ───────────────────────────────────────────────────
#
# The calibrated weight of a two-phase design, phase 1 weight over phase 2
# probability, full length. Phase-1-only rows get their phase 1 weight
# (.compute_phase2_probs() gives them a probability of 1); callers drop them.
.twophase_cal_weights <- function(
  design,
  subset = design@data[[design@variables$subset]]
) {
  pi2_full <- .compute_phase2_probs(design, subset)
  design@data[[design@variables$phase1$weights]] / pi2_full
}

# ── .twophase_scalar_se() ─────────────────────────────────────────────────────
#
# The standard error of one estimate on a two-phase design: .twophasevar() of
# the full-length influence vector under options(survey.lonely.psu), then
# sqrt(max(0, v)). `dropped` marks the NA outcomes (issue #485), or NULL.
# .twophasevar() returns a plain number; a matrix result would be read at
# its first element.
.twophase_scalar_se <- function(
  influence,
  design,
  dropped = NULL,
  call = rlang::caller_env()
) {
  lonely_psu <- getOption("survey.lonely.psu", "remove")
  v_raw <- .twophasevar(influence, design, lonely_psu, dropped, call = call)
  v_scalar <- if (is.matrix(v_raw)) drop(v_raw)[1L] else as.numeric(v_raw)
  sqrt(max(0, v_scalar))
}

# ── .rep_rscales() ────────────────────────────────────────────────────────────
#
# The rscales of a replicate design: the stored vector, or 1 for each of the
# n_rep replicates.
.rep_rscales <- function(vars, n_rep) {
  if (!is.null(vars$rscales)) vars$rscales else rep(1L, n_rep)
}

# ── .design_rep_se() ──────────────────────────────────────────────────────────
#
# The replicate standard error of one estimate from the design's scale,
# rscales and mse: .svy_rep_var() of the replicate estimates `thetas` (one
# per replicate, NA allowed), then sqrt(max(0, v)).
.design_rep_se <- function(design, thetas, coef, call = rlang::caller_env()) {
  vars <- design@variables
  v <- .svy_rep_var(
    thetas,
    scale = vars$scale,
    rscales = .rep_rscales(vars, length(thetas)),
    mse = isTRUE(vars$mse),
    coef = coef,
    call = call
  )
  sqrt(max(0, v))
}

# ── .nonprob_rep_all_na() ─────────────────────────────────────────────────────
#
# The NA gate of a survey_nonprob replicate cell: .nonprob_rep_na_warn() on
# the share of NA replicate estimates. TRUE when every replicate is NA (the
# caller returns its NA result); FALSE otherwise, also for any other class.
.nonprob_rep_all_na <- function(design, thetas) {
  n_rep <- length(thetas)
  na_dropped <- sum(is.na(thetas))
  isTRUE(.nonprob_rep_na_warn(
    design,
    na_dropped / n_rep,
    na_dropped,
    n_rep,
    design@variables$scale
  ))
}

# ── .add_count_cols() ─────────────────────────────────────────────────────────
#
# Adds the n column, then the n_weighted column when the n_weighted argument
# of the get_*() function is TRUE, to col_vecs. `n` and `n_w` are the
# per-row vectors (run$n and run$n_weighted of a .run_cells() result). A
# NULL `n` adds no column.
.add_count_cols <- function(col_vecs, n, n_w, n_weighted) {
  col_vecs$n <- n
  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- n_w
  }
  col_vecs
}

# ── .attach_cell_inference() ──────────────────────────────────────────────────
#
# Stores what vcov() and confint() read on a .run_cells() result: the joint
# vcov (run$v from the SE step, or computed from run$joint by
# .attach_joint_vcov()), then the unrounded estimate and SE by name (#499).
.attach_cell_inference <- function(result, design, run, estimate, se) {
  result <- .attach_joint_vcov(result, design, run$joint, v = run$v)
  .store_confint_inputs(result, estimate, se)
}

# ── .apply_display() ──────────────────────────────────────────────────────────
#
# The last step of a get_*() function: round to `decimals` when it is set,
# then apply the name style.
.apply_display <- function(result, decimals, name_style) {
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}

# ── .cv_col() ─────────────────────────────────────────────────────────────────
#
# The cv column: se / estimate, set to NA with
# surveycore_warning_cv_undefined where the estimate is 0 or negative.
.cv_col <- function(se_vec, estimate_vec) {
  cv <- se_vec / estimate_vec
  is_undef <- !is.na(estimate_vec) & estimate_vec <= 0
  n_undef <- sum(is_undef)
  if (n_undef > 0L) {
    cv[is_undef] <- NA_real_
    cli::cli_warn(
      c(
        "!" = paste0(
          '{.arg variance = "cv"} is undefined for {n_undef} ',
          "cell{?s} where the estimate is 0 or negative."
        ),
        "i" = "{.code cv} set to {.code NA} for those cells."
      ),
      class = "surveycore_warning_cv_undefined"
    )
  }
  cv
}


# ── .score_cell_early() ───────────────────────────────────────────────────────
#
# The result of a variance or covariance cell that stops before its variance
# step: no active row or no positive weight total (n = 0), or one active row
# (n = 1). Every estimate is NaN.
#
# @param sc          The .score_variance() or .score_covariance() list.
# @param nan_fields  Character: the names of the NaN estimates, in result
#   order. `n` and `n_weighted` follow them.
# @return The NaN result list, or NULL when the cell has n >= 2.
.score_cell_early <- function(sc, nan_fields) {
  if (sc$n_d == 0L || !is.finite(sc$W) || sc$W <= 0) {
    n <- 0L
    n_weighted <- 0
  } else if (sc$n_d < 2L) {
    n <- sc$n_d
    n_weighted <- sc$W
  } else {
    return(NULL)
  }
  nan <- rep(list(NaN), length(nan_fields))
  names(nan) <- nan_fields
  c(nan, list(n = n, n_weighted = n_weighted))
}


# ── .drop_non_numeric() ───────────────────────────────────────────────────────
#
# The columns of `x_names` that are numeric in `data`. When any is not, one
# warning lists them all: `message` is the cli bullet vector, which names
# the dropped columns as {dropped}, and `class` is the warning class.
#
# @return Character: the numeric columns, in supply order.
.drop_non_numeric <- function(x_names, data, message, class) {
  is_numeric_col <- vapply(
    x_names,
    function(nm) is.numeric(data[[nm]]),
    logical(1L)
  )
  dropped <- x_names[!is_numeric_col]
  if (length(dropped) > 0L) {
    cli::cli_warn(message, class = class)
  }
  x_names[is_numeric_col]
}


# ── .var_display_names() ──────────────────────────────────────────────────────
#
# The display name of each variable in the var1 and var2 columns: its
# variable label when label_vars is TRUE and the label is not empty, else
# its name.
#
# @return Character, named by x_names.
.var_display_names <- function(x_names, x_meta_list, label_vars) {
  display_names <- if (isTRUE(label_vars)) {
    vapply(
      x_names,
      function(nm) {
        lbl <- x_meta_list[[nm]]$variable_label
        if (!is.null(lbl) && nchar(as.character(lbl)) > 0L) {
          as.character(lbl)
        } else {
          nm
        }
      },
      character(1L)
    )
  } else {
    x_names
  }
  names(display_names) <- x_names
  display_names
}


# ── .pair_plan() ──────────────────────────────────────────────────────────────
#
# The pairs of p variables and the result rows of one cell.
#
# @param p          The number of variables (>= 2).
# @param redundant  Logical: also give the (j, i) row after each (i, j) row.
# @param diagonal   Logical: add the rows (1, 1) to (p, p) at the end.
# @return Named list:
#   pairs_i, pairs_j  the lower-triangle pairs, i < j, in supply order:
#                     (1, 2), (1, 3), ..., (1, p), (2, 3), ...;
#   row_i, row_j      the variable indexes of each result row.
.pair_plan <- function(p, redundant, diagonal) {
  pairs_i <- integer(0)
  pairs_j <- integer(0)
  for (i in seq_len(p - 1L)) {
    pairs_i <- c(pairs_i, rep(i, p - i))
    pairs_j <- c(pairs_j, seq(i + 1L, p))
  }
  if (isTRUE(redundant)) {
    row_i <- as.vector(rbind(pairs_i, pairs_j))
    row_j <- as.vector(rbind(pairs_j, pairs_i))
  } else {
    row_i <- pairs_i
    row_j <- pairs_j
  }
  if (isTRUE(diagonal)) {
    row_i <- c(row_i, seq_len(p))
    row_j <- c(row_j, seq_len(p))
  }
  list(pairs_i = pairs_i, pairs_j = pairs_j, row_i = row_i, row_j = row_j)
}


# ── .taylor_se_buffer() ───────────────────────────────────────────────────────
#
# The Taylor SE buffer of get_variance() and get_covariance(). A Taylor cell
# that reaches its variance step returns its influence column; push() keeps
# the column with its locator (a position the caller chooses) and its
# na.rm = FALSE override flag. Each full block of TAYLOR_SE_BLOCK columns
# takes its SEs from stacked calls (.variance_flush_se()) at once, so the
# call never holds more than one block of columns. finish() flushes the last
# partial block; call it before any post-loop condition.
#
# @param ctx   The call context from .cell_context().
# @param call  The get_*() frame, for the conditions of the variance step.
# @return A list of two functions:
#   push(column, at, override)  adds one column;
#   finish()                     returns list(at, se): every locator and its
#                                SE, in push order.
.taylor_se_buffer <- function(ctx, call) {
  # The buffer state lives in one environment that push() and finish()
  # both change.
  st <- new.env(parent = emptyenv())
  st$columns <- list()
  st$at <- integer(0)
  st$override <- logical(0)
  st$done_at <- integer(0)
  st$done_se <- numeric(0)

  flush <- function() {
    if (length(st$columns) == 0L) {
      return(invisible(NULL))
    }
    se <- .variance_flush_se(st$columns, st$override, ctx, call = call)
    st$done_at <- c(st$done_at, st$at)
    st$done_se <- c(st$done_se, se)
    st$columns <- list()
    st$at <- integer(0)
    st$override <- logical(0)
    invisible(NULL)
  }

  list(
    push = function(column, at, override) {
      st$columns[[length(st$columns) + 1L]] <- column
      st$at <- c(st$at, at)
      st$override <- c(st$override, override)
      if (length(st$columns) == TAYLOR_SE_BLOCK) {
        flush()
      }
      invisible(NULL)
    },
    finish = function() {
      flush()
      list(at = st$done_at, se = st$done_se)
    }
  )
}
