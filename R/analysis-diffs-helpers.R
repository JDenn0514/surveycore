# R/analysis-diffs-helpers.R
#
# Internal helpers for get_diffs(). Single-use helpers specific to
# get_diffs() live here; shared helpers used by multiple analysis
# functions live in R/analysis-helpers.R.
#
# Contents:
#   .stars_pval()               — significance stars from p-values
#   .extract_clean_estimates()  — clean-path estimate extraction
#   .extract_me_estimates()     — ME-path estimate extraction
#   .diffs_is_ref_row(), .diffs_is_comparison_row(), .diffs_same_group()
#                               — NA-safe row predicates for the builder
#   .build_diffs_output()       — unified output row builder; its steps are
#                                 the .diffs_*() helpers that follow it

# -- .stars_pval() ------------------------------------------------------------
#
# Convert p-values to significance star annotations.
#
# Cutpoints (strict inequality — equals goes to the less-significant bucket):
#   p < 0.001  -> "***"
#   p < 0.01   -> "**"
#   p < 0.05   -> "*"
#   p < 0.1    -> "."
#   p >= 0.1   -> ""
#   NA         -> ""
#
# @param p Numeric vector of p-values.
# @return Character vector of the same length as p.
.stars_pval <- function(p) {
  ifelse(
    is.na(p),
    "",
    ifelse(
      p < 0.001,
      "***",
      ifelse(
        p < 0.01,
        "**",
        ifelse(
          p < 0.05,
          "*",
          ifelse(p < 0.1, ".", "")
        )
      )
    )
  )
}

# -- .extract_clean_estimates() -----------------------------------------------
#
# Extract treatment-level estimates, SEs, CIs, p-values, and level means
# from the direct-coefficient (clean) path.
#
# @param fit survey_glm_fit. Fitted survey GLM model.
# @param treats_name character(1). Name of the treatment variable column.
# @param conf_level numeric(1). Confidence level in (0, 1).
#
# @return Named list with 10 keys:
#   result_levels, result_estimates, result_ses, result_ci_lows,
#   result_ci_highs, result_p_values, result_means, result_groups,
#   reference_mean, preds_df
.extract_clean_estimates <- function(
  fit,
  treats_name,
  conf_level,
  call = rlang::caller_env()
) {
  tidy_result <- clean(
    fit,
    conf_level = conf_level,
    include_reference = TRUE,
    n = TRUE,
    statistic = FALSE
  )

  # Identify the intercept row
  intercept_mask <- tidy_result$term == "(Intercept)"
  if (sum(intercept_mask) != 1L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Reference row not found in model output. ",
          "Expected exactly one intercept row."
        )
      ),
      call = call,
      class = "surveycore_error_reference_row_not_found"
    )
  }
  reference_mean <- tidy_result$estimate[intercept_mask]

  # Treatment rows: not intercept, not the reference-level placeholder row
  treat_mask <- !intercept_mask & !tidy_result$reference_row
  treat_df <- tidy_result[treat_mask, , drop = FALSE]

  # Strip the variable name prefix to recover bare level names
  result_levels <- vapply(
    treat_df$term,
    function(t) sub(paste0("^", treats_name), "", t),
    character(1L),
    USE.NAMES = FALSE
  )

  result_estimates <- treat_df$estimate
  result_ses <- treat_df$std_error
  result_ci_lows <- treat_df$conf_low
  result_ci_highs <- treat_df$conf_high
  result_p_values <- treat_df$p_value
  result_means <- reference_mean + result_estimates

  list(
    result_levels = result_levels,
    result_estimates = result_estimates,
    result_ses = result_ses,
    result_ci_lows = result_ci_lows,
    result_ci_highs = result_ci_highs,
    result_p_values = result_p_values,
    result_means = result_means,
    result_groups = NULL,
    reference_mean = reference_mean,
    preds_df = NULL
  )
}

# -- .extract_me_estimates() --------------------------------------------------
#
# Extract treatment-level estimates and level means via
# marginaleffects::avg_slopes() and marginaleffects::avg_predictions().
# Handles both the grouped and non-grouped cases.
#
# @param fit survey_glm_fit. Fitted survey GLM model.
# @param treats_name character(1). Treatment variable column name.
# @param group_names character. Group variable names; character(0) for none.
# @param ref_level character(1). Reference level name.
# @param scale character(1). "ame" or "link".
# @param suppress_mean logical(1). If TRUE, skip avg_predictions() call.
# @param conf_level numeric(1). Confidence level for every interval
#   marginaleffects returns.
#
# @return Named list with 10 keys matching .extract_clean_estimates() return.
.extract_me_estimates <- function(
  fit,
  treats_name,
  group_names,
  ref_level,
  scale,
  suppress_mean,
  conf_level
) {
  p <- length(stats::coef(fit))
  res_df <- max(1, fit@degf - (p - 1L))
  me_type <- if (scale == "link") "link" else "response"

  # marginaleffects cannot find the training data of a survey_glm_fit, so it
  # rebuilt it from the model frame and warned (#452). Attach the design
  # rows the fit used, in fit order, so they line up with fit@weights. The
  # raw columns keep a covariate such as log(x) as x, which marginaleffects
  # needs to vary.
  model_data <- fit@design@data[
    .glm_used_rows(fit),
    all.vars(fit@formula),
    drop = FALSE
  ]
  fit <- marginaleffects::set_modeldata(fit, model_data)
  has_group <- length(group_names) > 0L

  # avg_slopes — by argument genuinely absent in the no-group case
  if (has_group) {
    slopes <- marginaleffects::avg_slopes(
      fit,
      variables = treats_name,
      by = group_names,
      type = me_type,
      wts = fit@weights,
      df = res_df,
      conf_level = conf_level
    )
  } else {
    slopes <- marginaleffects::avg_slopes(
      fit,
      variables = treats_name,
      type = me_type,
      wts = fit@weights,
      df = res_df,
      conf_level = conf_level
    )
  }
  slopes_df <- as.data.frame(slopes)

  # avg_predictions — by argument always present (treats_name is required)
  preds_df <- NULL
  if (!suppress_mean) {
    if (has_group) {
      preds <- marginaleffects::avg_predictions(
        fit,
        by = c(treats_name, group_names),
        type = me_type,
        wts = fit@weights,
        df = res_df,
        conf_level = conf_level
      )
    } else {
      preds <- marginaleffects::avg_predictions(
        fit,
        by = treats_name,
        type = me_type,
        wts = fit@weights,
        df = res_df,
        conf_level = conf_level
      )
    }
    preds_df <- as.data.frame(preds)
  }

  # Parse level names from "X - ref" contrast format.
  # Use fixed = TRUE so ref_level metacharacters (e.g. "(Control)", "A.B")
  # are treated as literal strings, not regex patterns.
  ref_suffix <- paste0(" - ", ref_level)
  result_levels <- sub(
    ref_suffix,
    "",
    as.character(slopes_df$contrast),
    fixed = TRUE
  )
  result_estimates <- slopes_df$estimate
  result_ses <- slopes_df$std.error
  result_ci_lows <- slopes_df$conf.low
  result_ci_highs <- slopes_df$conf.high
  result_p_values <- slopes_df$p.value

  # Group columns from slopes output
  result_groups <- if (has_group) {
    slopes_df[, group_names, drop = FALSE]
  } else {
    NULL
  }

  # Populate result_means
  if (is.null(preds_df)) {
    result_means <- NULL
  } else if (!has_group) {
    # No-group: look up means by level name
    pred_means <- stats::setNames(
      preds_df$estimate,
      as.character(preds_df[[treats_name]])
    )
    result_means <- unname(pred_means[result_levels])
  } else {
    # With groups: composite-key lookup
    result_means <- numeric(nrow(slopes_df))
    for (i in seq_len(nrow(slopes_df))) {
      lvl <- result_levels[[i]]
      pred_match <- preds_df[[treats_name]] == lvl
      for (gn in group_names) {
        pred_match <- pred_match &
          (preds_df[[gn]] == slopes_df[[gn]][[i]])
      }
      result_means[[i]] <- preds_df$estimate[pred_match][[1L]]
    }
  }

  list(
    result_levels = result_levels,
    result_estimates = result_estimates,
    result_ses = result_ses,
    result_ci_lows = result_ci_lows,
    result_ci_highs = result_ci_highs,
    result_p_values = result_p_values,
    result_means = result_means,
    result_groups = result_groups,
    reference_mean = NULL,
    preds_df = preds_df
  )
}

# -- NA-safe row predicates --------------------------------------------------
#
# .build_diffs_output() tells rows apart by their estimate: a reference row
# carries a literal 0, a comparison row carries the model's estimate. These
# predicates make that test NA-safe, so an NA estimate (which no supported
# model returns, but an upstream defect can produce — issue #294) is read as
# "a comparison that could not be estimated" instead of aborting with
# "missing value where TRUE/FALSE needed".
#
# .diffs_is_ref_row(): TRUE only for an estimate of exactly 0; NA is FALSE.
# .diffs_is_comparison_row(): TRUE only for a non-NA, non-zero estimate.
#   An NA-estimate row is neither, so it is excluded from p-value adjustment
#   and gets an NA pct_change.
# .diffs_same_group(): TRUE when a row's group values equal a combo's on
#   every group column. Uses %in%, so an NA group value matches an NA combo
#   value and never yields NA. TRUE when group_names is empty.
.diffs_is_ref_row <- function(r) {
  isTRUE(r$estimate == 0)
}

.diffs_is_comparison_row <- function(r) {
  !is.na(r$estimate) && r$estimate != 0
}

.diffs_same_group <- function(row_groups, combo, group_names) {
  for (gn in group_names) {
    if (!(row_groups[[gn]] %in% combo[[gn]])) {
      return(FALSE)
    }
  }
  TRUE
}

# -- .build_diffs_output() ----------------------------------------------------
#
# Unified replacement for the duplicated non-group and grouped branches of
# Steps 12-17 in get_diffs(). Builds reference and treatment rows, checks
# cell sizes, adjusts p-values, computes stars and pct_change, and assembles
# the final col_vecs + groups_df. Each step is one helper below; the helpers
# take the data inputs as one list (`ctx`) and the display options as another
# (`opts`).
#
# @param result Named list from .extract_clean_estimates() or
#   .extract_me_estimates().
# @param design survey_base. The survey design object.
# @param treats_name character(1). Treatment variable column name.
# @param group_names character. Group variable names; character(0) for none.
# @param ref_level character(1). Reference level name.
# @param used_rows logical. The rows the fit used, from .glm_used_rows(fit):
#   in-domain, phase 2 of a two-phase design, and no NA in the model. The
#   `n` and `n_weighted` columns count these rows (#459).
# @param wt_all numeric. The fit's weight for every row of design@data,
#   from .get_glm_weights(). `n_weighted` sums it over the rows `n`
#   counts (#500).
# @param show_means logical(1). Include reference row and mean column.
# @param use_marginaleffects logical(1). Which estimation path was used.
# @param pval_adj character(1) or NULL. P-value adjustment method.
# @param show_pct_change logical(1). Include pct_change column.
# @param suppress_mean logical(1). Omit mean-related columns.
# @param min_cell_n integer(1). Small-cell warning threshold.
# @param variance character or NULL. Which uncertainty columns to include.
# @param n_weighted logical(1). Include n_weighted column.
#
# @return Named list: list(col_vecs = list, groups_df = data.frame,
#   se = numeric). `se` holds every row's SE, whatever `variance` shows,
#   for confint() (#499).
.build_diffs_output <- function(
  result,
  design,
  treats_name,
  group_names,
  ref_level,
  used_rows,
  wt_all,
  show_means,
  use_marginaleffects,
  pval_adj,
  show_pct_change,
  suppress_mean,
  min_cell_n,
  variance,
  n_weighted
) {
  ctx <- list(
    design = design,
    treats_name = treats_name,
    group_names = group_names,
    ref_level = ref_level,
    used_rows = used_rows,
    wt_all = wt_all
  )
  opts <- list(
    show_means = show_means,
    use_marginaleffects = use_marginaleffects,
    pval_adj = pval_adj,
    show_pct_change = show_pct_change,
    suppress_mean = suppress_mean,
    min_cell_n = min_cell_n,
    variance = variance,
    n_weighted = n_weighted
  )
  has_group <- length(group_names) > 0L

  # The unique group combinations to iterate over. NULL when there is no
  # group: the whole data set is then one implicit combination.
  combos <- NULL
  if (has_group) {
    combos <- unique(result$result_groups[, group_names, drop = FALSE])
  }

  rows <- .diffs_collect_rows(result, ctx, combos, opts)
  .diffs_warn_rows(rows$all_rows, min_cell_n)
  if (!is.null(pval_adj)) {
    rows$all_rows <- .diffs_adjust_rows(rows, combos, ctx, opts)
  }
  ref_means <- NULL
  if (show_pct_change && !suppress_mean) {
    ref_means <- .diffs_ref_means(result, rows, combos, ctx, opts)
  }
  all_rows <- .diffs_stars_pct(rows, combos, ctx, ref_means)

  groups_df <- data.frame()
  if (has_group) {
    groups_df <- do.call(rbind, rows$all_group_rows)
    rownames(groups_df) <- NULL
  }

  list(
    col_vecs = .diffs_col_vecs(all_rows, treats_name, opts),
    groups_df = groups_df,
    se = .diffs_pluck(all_rows, "se", double(1L))
  )
}

# -- .build_diffs_output() helpers --------------------------------------------
#
# `ctx` is the list .build_diffs_output() builds from its data inputs:
# design, treats_name, group_names, ref_level, used_rows, wt_all. `opts` is
# the list it builds from its display options. `combos` is the data frame of
# unique group combinations, or NULL when there is no group. `gc` is one
# combination: a one-row data frame, or NULL when there is no group.

# .diffs_pluck(): one field of every row, as a vector of `type`.
.diffs_pluck <- function(all_rows, field, type) {
  vapply(all_rows, function(r) r[[field]], type)
}

# .diffs_n_combos(): the number of group combinations; 1 with no group.
.diffs_n_combos <- function(combos) {
  if (is.null(combos)) 1L else nrow(combos)
}

# .diffs_combo(): combination `gi` as a one-row data frame; NULL with no
# group.
.diffs_combo <- function(combos, gi) {
  if (is.null(combos)) NULL else combos[gi, , drop = FALSE]
}

# .diffs_level_mask(): the rows of design@data that the fit used, at one
# treatment level, inside one group combination. `n` and `n_weighted`
# count these rows.
.diffs_level_mask <- function(ctx, level, gc) {
  data <- ctx$design@data
  mask <- ctx$used_rows &
    (data[[ctx$treats_name]] == level) &
    !is.na(data[[ctx$treats_name]])
  for (gn in ctx$group_names) {
    mask <- mask &
      !is.na(data[[gn]]) &
      (data[[gn]] == gc[[gn]])
  }
  mask
}

# .diffs_pred_match(): the rows of preds_df (ME path) for the reference
# level inside one group combination.
.diffs_pred_match <- function(preds_df, ctx, gc) {
  pred_match <- preds_df[[ctx$treats_name]] == ctx$ref_level
  for (gn in ctx$group_names) {
    pred_match <- pred_match &
      (preds_df[[gn]] == gc[[gn]])
  }
  pred_match
}

# .diffs_ref_row_mean(): the mean column of the reference row.
.diffs_ref_row_mean <- function(result, ctx, gc, opts) {
  if (opts$suppress_mean) {
    return(NA_real_)
  }
  if (!opts$use_marginaleffects) {
    return(result$reference_mean)
  }
  if (is.null(result$preds_df)) {
    # nocov start
    # Defensive: ME path with show_means=TRUE, suppress_mean=FALSE, but
    # preds_df=NULL. Not reachable via the public API (preds_df is NULL
    # iff suppress_mean=TRUE), but guards against internal state changes.
    return(NA_real_)
    # nocov end
  }
  pred_match <- .diffs_pred_match(result$preds_df, ctx, gc)
  result$preds_df$estimate[pred_match][[1L]]
}

# .diffs_ref_row(): the reference row of one group combination.
.diffs_ref_row <- function(result, ctx, gc, opts) {
  ref_mask <- .diffs_level_mask(ctx, ctx$ref_level, gc)
  list(
    level = ctx$ref_level,
    estimate = 0,
    mean = .diffs_ref_row_mean(result, ctx, gc, opts),
    n = as.integer(sum(ref_mask)),
    n_weighted = sum(ctx$wt_all[ref_mask], na.rm = TRUE),
    se = NA_real_,
    ci_low = NA_real_,
    ci_high = NA_real_,
    p_value = NA_real_,
    stars = ""
  )
}

# .diffs_treat_idx(): the indices into result$result_levels that belong to
# one group combination; all of them with no group.
.diffs_treat_idx <- function(result, ctx, gc) {
  if (length(ctx$group_names) == 0L) {
    return(seq_along(result$result_levels))
  }
  group_match <- rep(TRUE, nrow(result$result_groups))
  for (gn in ctx$group_names) {
    group_match <- group_match &
      (result$result_groups[[gn]] == gc[[gn]])
  }
  which(group_match)
}

# .diffs_treat_row(): the row for treatment estimate `i`.
.diffs_treat_row <- function(result, i, ctx, gc) {
  lvl <- result$result_levels[[i]]
  lvl_mask <- .diffs_level_mask(ctx, lvl, gc)
  list(
    level = lvl,
    estimate = result$result_estimates[[i]],
    mean = if (!is.null(result$result_means)) {
      result$result_means[[i]]
    } else {
      NA_real_
    },
    n = as.integer(sum(lvl_mask)),
    n_weighted = sum(ctx$wt_all[lvl_mask], na.rm = TRUE),
    se = result$result_ses[[i]],
    ci_low = result$result_ci_lows[[i]],
    ci_high = result$result_ci_highs[[i]],
    p_value = result$result_p_values[[i]],
    stars = ""
  )
}

# .diffs_collect_rows(): every output row, combination by combination: the
# reference row first (when opts$show_means), then the treatment rows.
# all_group_rows holds each row's group combination; an empty data frame
# with no group.
.diffs_collect_rows <- function(result, ctx, combos, opts) {
  all_rows <- list()
  all_group_rows <- list()
  for (gi in seq_len(.diffs_n_combos(combos))) {
    gc <- .diffs_combo(combos, gi)
    group_row <- if (is.null(gc)) data.frame() else gc
    if (opts$show_means) {
      all_rows <- c(all_rows, list(.diffs_ref_row(result, ctx, gc, opts)))
      all_group_rows <- c(all_group_rows, list(group_row))
    }
    for (i in .diffs_treat_idx(result, ctx, gc)) {
      all_rows <- c(all_rows, list(.diffs_treat_row(result, i, ctx, gc)))
      all_group_rows <- c(all_group_rows, list(group_row))
    }
  }
  list(all_rows = all_rows, all_group_rows = all_group_rows)
}

# .diffs_warn_rows(): the NA-estimate warning, then one small-cell warning
# per row under min_cell_n.
.diffs_warn_rows <- function(all_rows, min_cell_n) {
  na_est_levels <- unique(vapply(
    Filter(function(r) is.na(r$estimate), all_rows),
    function(r) r$level,
    character(1L)
  ))
  if (length(na_est_levels) > 0L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "The difference for treatment level{?s} {.val {na_est_levels}} ",
          "could not be estimated and is reported as {.code NA}."
        ),
        "i" = paste0(
          "Rows with an {.code NA} estimate are excluded from p-value ",
          "adjustment and have an {.code NA} percentage change."
        )
      ),
      class = "surveycore_warning_diffs_na_estimate"
    )
  }

  for (r in all_rows) {
    if (!is.na(r$n) && r$n > 0L && r$n < min_cell_n) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "Treatment level {.val {r$level}} has only ",
            "{r$n} observation{?s} (threshold: {min_cell_n})."
          )
        ),
        class = "surveycore_warning_small_cell"
      )
    }
  }
  invisible(NULL)
}

# .diffs_in_combo(): for each row, whether its group combination is `gc`.
# Every row is TRUE with no group.
.diffs_in_combo <- function(all_group_rows, gc, group_names) {
  vapply(
    all_group_rows,
    .diffs_same_group,
    logical(1L),
    combo = gc,
    group_names = group_names
  )
}

# .diffs_adjust_idx(): adjust the p-values of the rows at comp_idx together.
.diffs_adjust_idx <- function(all_rows, comp_idx, pval_adj) {
  if (length(comp_idx) == 0L) {
    return(all_rows)
  }
  pvals <- .diffs_pluck(all_rows[comp_idx], "p_value", double(1L))
  adj_pvals <- stats::p.adjust(pvals, method = pval_adj)
  for (j in seq_along(comp_idx)) {
    all_rows[[comp_idx[[j]]]]$p_value <- adj_pvals[[j]]
  }
  all_rows
}

# .diffs_adjust_rows(): adjust the comparison rows' p-values, across all
# rows with no group and within each group combination otherwise. Reference
# rows and NA-estimate rows are left out.
.diffs_adjust_rows <- function(rows, combos, ctx, opts) {
  all_rows <- rows$all_rows
  is_comp <- vapply(all_rows, .diffs_is_comparison_row, logical(1L))
  if (is.null(combos)) {
    return(.diffs_adjust_idx(all_rows, which(is_comp), opts$pval_adj))
  }
  for (gi in seq_len(nrow(combos))) {
    in_gc <- .diffs_in_combo(
      rows$all_group_rows,
      .diffs_combo(combos, gi),
      ctx$group_names
    )
    all_rows <- .diffs_adjust_idx(
      all_rows,
      which(is_comp & in_gc),
      opts$pval_adj
    )
  }
  all_rows
}

# .diffs_ref_is_zero(): TRUE for a reference mean too close to 0 to divide
# by; FALSE for NA.
.diffs_ref_is_zero <- function(ref_mean) {
  !is.na(ref_mean) && abs(ref_mean) < .Machine$double.eps * 100
}

# .diffs_combo_ref_mean(): the reference mean of one group combination, for
# pct_change. The mean of the combination's reference row when there is one
# (show_means = TRUE). Otherwise the fallback: result$reference_mean on the
# clean path, and the preds_df row of the reference level on the ME path.
.diffs_combo_ref_mean <- function(result, rows, gc, ctx, opts) {
  ref_hit <- which(
    vapply(rows$all_rows, .diffs_is_ref_row, logical(1L)) &
      .diffs_in_combo(rows$all_group_rows, gc, ctx$group_names)
  )
  ref_mean_val <- NA_real_
  if (length(ref_hit) > 0L) {
    ref_mean_val <- rows$all_rows[[ref_hit[[1L]]]]$mean
  }
  if (!is.na(ref_mean_val)) {
    return(ref_mean_val)
  }

  if (!opts$use_marginaleffects && !is.null(result$reference_mean)) {
    ref_mean_val <- result$reference_mean
  } else if (opts$use_marginaleffects && !is.null(result$preds_df)) {
    pred_match <- .diffs_pred_match(result$preds_df, ctx, gc)
    matched <- result$preds_df$estimate[pred_match]
    if (length(matched) > 0L) {
      ref_mean_val <- matched[[1L]]
    }
  }
  ref_mean_val
}

# .diffs_ref_means(): the reference mean of every group combination, as a
# list. Warns once per combination whose reference mean is 0.
.diffs_ref_means <- function(result, rows, combos, ctx, opts) {
  n_combos <- .diffs_n_combos(combos)
  ref_mean_per_combo <- vector("list", n_combos)
  for (gi in seq_len(n_combos)) {
    ref_mean_per_combo[[gi]] <- .diffs_combo_ref_mean(
      result,
      rows,
      .diffs_combo(combos, gi),
      ctx,
      opts
    )
  }

  for (rmv in ref_mean_per_combo) {
    if (.diffs_ref_is_zero(rmv)) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "Reference group mean is 0; ",
            "percentage change is undefined."
          )
        ),
        class = "surveycore_warning_pct_change_zero_ref"
      )
    }
  }
  ref_mean_per_combo
}

# .diffs_combo_index(): the index of the first group combination that
# matches a row's group values; 1 with no group.
.diffs_combo_index <- function(group_row, combos, group_names) {
  if (is.null(combos)) {
    return(1L)
  }
  combo_idx <- NA_integer_
  for (gi in seq_len(nrow(combos))) {
    if (.diffs_same_group(group_row, .diffs_combo(combos, gi), group_names)) {
      combo_idx <- gi
      break
    }
  }
  combo_idx
}

# .diffs_pct_change(): a row's estimate over its reference mean. NA for a
# reference row, an NA-estimate row, and an NA or zero reference mean.
.diffs_pct_change <- function(r, ref_mean_g) {
  if (!.diffs_is_comparison_row(r)) {
    NA_real_
  } else if (!is.na(ref_mean_g) && !.diffs_ref_is_zero(ref_mean_g)) {
    r$estimate / ref_mean_g
  } else {
    NA_real_
  }
}

# .diffs_stars_pct(): set each row's stars from its p-value, and its
# pct_change when ref_means is not NULL. Returns the rows.
.diffs_stars_pct <- function(rows, combos, ctx, ref_means) {
  all_rows <- rows$all_rows
  for (i in seq_along(all_rows)) {
    r <- all_rows[[i]]
    all_rows[[i]]$stars <- .stars_pval(r$p_value)
    if (!is.null(ref_means)) {
      combo_idx <- .diffs_combo_index(
        rows$all_group_rows[[i]],
        combos,
        ctx$group_names
      )
      ref_mean_g <- ref_means[[combo_idx]]
      all_rows[[i]]$pct_change <- .diffs_pct_change(r, ref_mean_g)
    }
  }
  all_rows
}

# .diffs_col_vecs(): the output columns, in output order.
.diffs_col_vecs <- function(all_rows, treats_name, opts) {
  show_var <- function(v) !is.null(opts$variance) && v %in% opts$variance

  col_vecs <- list()
  col_vecs[[treats_name]] <- .diffs_pluck(all_rows, "level", character(1L))
  col_vecs[["estimate"]] <- .diffs_pluck(all_rows, "estimate", double(1L))
  if (opts$show_pct_change && !opts$suppress_mean) {
    col_vecs[["pct_change"]] <- vapply(
      all_rows,
      function(r) r$pct_change %||% NA_real_,
      double(1L)
    )
  }
  if (opts$show_means && !opts$suppress_mean) {
    col_vecs[["mean"]] <- .diffs_pluck(all_rows, "mean", double(1L))
  }
  col_vecs[["n"]] <- .diffs_pluck(all_rows, "n", integer(1L))
  if (opts$n_weighted) {
    col_vecs[["n_weighted"]] <- .diffs_pluck(all_rows, "n_weighted", double(1L))
  }
  if (show_var("se")) {
    col_vecs[["se"]] <- .diffs_pluck(all_rows, "se", double(1L))
  }
  if (show_var("ci")) {
    col_vecs[["ci_low"]] <- .diffs_pluck(all_rows, "ci_low", double(1L))
    col_vecs[["ci_high"]] <- .diffs_pluck(all_rows, "ci_high", double(1L))
  }
  col_vecs[["p_value"]] <- .diffs_pluck(all_rows, "p_value", double(1L))
  col_vecs[["stars"]] <- .diffs_pluck(all_rows, "stars", character(1L))
  col_vecs
}
