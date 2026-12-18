# R/analysis-freqs-helpers.R
#
# Internal helpers for get_freqs().
#
# Functions:
#   .taylor_freq_cell()      — ratio linearization influence (survey_taylor)
#   .replicate_freq_cell()   — replicate-weight proportion variance
#   .freq_rep_total()        — per-replicate total of a 0/1 indicator
#   .twophase_freq_cell()    — two-phase proportion via .twophasevar()
#   .calibrated_freq_cell()  — HT proportion variance (survey_nonprob)
#   .freq_cell()             — dispatcher
#   .freq_cells()            — the cell step: the engine, else the per-cell
#                              path (.freq_cells_engine(), .freq_var_engine(),
#                              .freq_engine_combine(), .freq_cells_by_cell())

# ── .taylor_freq_cell() ───────────────────────────────────────────────────────
#
# Compute a weighted proportion and its Taylor-linearized influence column for
# one cell using the ratio (domain estimation) approach. The cell runs no
# variance call: get_freqs() takes every live cell's SE from one stacked
# call after the cell loop (.taylor_cell_se()), so `se` is NA_real_ here.
#
# @param design  A survey_taylor object.
# @param num     Numeric vector (0/1): rows in the cell
#                (level AND domain/group).
# @param denom   Numeric vector (0/1): rows in the group/domain (denominator).
# @param mats    The .build_cluster_matrices() list from the call context
#                (ctx$mats).
#
# @return Named list: pct, se (NA_real_), se_srs, n (unweighted cell count),
#   n_weighted, joint (see .joint_vcov()).
.taylor_freq_cell <- function(
  design,
  num,
  denom,
  mats,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  n <- nrow(data)
  w <- data[[vars$weights]]

  N_d <- sum(w * denom)
  n_g <- as.integer(sum(denom)) # unweighted group/domain count

  if (n_g == 0L || N_d <= 0) {
    return(list(
      pct = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  Y <- sum(w * num)
  p <- Y / N_d
  n_cell <- as.integer(sum(num))

  # Linearized influence: u_i = num_i - p * denom_i
  u <- num - p * denom

  infl_mat <- matrix(w * u / N_d, ncol = 1L, dimnames = list(NULL, "prop"))
  infl_mat <- .maybe_apply_calibration(infl_mat, design, call = call)

  # SRS-equivalent SE for deff (.srs_mean_var(), issue #448): the SRS
  # variance of the mean of the level's 0/1 indicator over the group.
  in_grp <- denom > 0
  srs_var <- .srs_mean_var(num[in_grp], w[in_grp])

  list(
    pct = p,
    se = NA_real_,
    se_srs = sqrt(srs_var),
    n = n_cell,
    n_weighted = Y,
    joint = .joint_infl(infl_mat)
  )
}


# ── .replicate_freq_cell() ────────────────────────────────────────────────────
#
# Compute a weighted proportion and its replicate-weight variance for one cell.
#
# @param design      A survey_replicate object, or a survey_nonprob object
#                    with replicate weights.
# @param num         Numeric vector (0/1): cell membership (level AND
#                    domain/group).
# @param denom       Numeric vector (0/1): group/domain membership.
# @param rep_mat     The replicate weight matrix from the call context
#                    (ctx$rep_mat).
# @param rep_N_d     The per-replicate denominator totals of `denom`, from
#                    .freq_rep_total(denom, rep_mat), computed once per group
#                    combination.
#
# @return Named list: pct, se, se_srs, n, n_weighted, joint (see
#   .joint_vcov()).
.replicate_freq_cell <- function(
  design,
  num,
  denom,
  rep_mat,
  # nolint next: object_name_linter.
  rep_N_d,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]] # full-sample base weights

  N_d <- sum(w * denom)
  n_g <- as.integer(sum(denom))

  if (n_g == 0L || N_d <= 0) {
    return(list(
      pct = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  Y <- sum(w * num)
  p <- Y / N_d
  n_cell <- as.integer(sum(num))

  # Per-replicate proportions using BLAS matrix operations
  rep_y <- .freq_rep_total(num, rep_mat) # cell count per replicate
  rep_p <- ifelse(rep_N_d > 0, rep_y / rep_N_d, NA_real_)

  R <- ncol(rep_mat)
  na_dropped <- sum(is.na(rep_p))
  na_frac <- na_dropped / R
  if (
    isTRUE(
      .nonprob_rep_na_warn(design, na_frac, na_dropped, R, vars$scale)
    )
  ) {
    return(list(
      pct = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = n_cell,
      n_weighted = Y,
      joint = .joint_na()
    ))
  }

  v <- .svy_rep_var(
    rep_p,
    scale = vars$scale,
    rscales = if (!is.null(vars$rscales)) vars$rscales else rep(1L, R),
    mse = isTRUE(vars$mse),
    coef = p,
    call = call
  )

  se <- sqrt(max(0, v))
  # SRS-equivalent SE for deff. survey counts every row of a replicate
  # design in n, so n is the group row count here.
  in_grp <- denom > 0
  srs_var <- .srs_mean_var(num[in_grp], w[in_grp], n = n_g)

  list(
    pct = p,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_cell,
    n_weighted = Y,
    joint = .joint_rep(rep_p, p)
  )
}


# ── .freq_rep_total() ─────────────────────────────────────────────────────────
#
# Per-replicate weighted total of a 0/1 indicator: the replicate denominator
# totals rep_N_d (indicator `denom`) and the numerator totals rep_y
# (indicator `num`) of get_freqs(). Sum only the rows where the indicator
# is 1. The dropped terms are exact zeros, because every replicate weight is
# finite: the class validators refuse a non-finite one, and
# .check_unsupported_class() refuses a design saved before that check. Keep
# the sum as a BLAS product; colSums() adds in long double and would move the
# last bit.
#
# @param ind      Numeric vector (0/1), full design length.
# @param rep_mat  The replicate weight matrix (ctx$rep_mat).
# @return Numeric vector, one total per replicate.
.freq_rep_total <- function(ind, rep_mat) {
  idx <- which(ind > 0)
  as.numeric(rep(1, length(idx)) %*% rep_mat[idx, , drop = FALSE])
}


# ── .twophase_freq_cell() ─────────────────────────────────────────────────────
#
# Compute a weighted proportion and its two-phase linearized standard error
# for one cell. Uses calibrated weights and the full .twophasevar() engine.
#
# @param design  A survey_twophase object.
# @param num     Numeric vector (0/1): cell membership (full length, Phase 2
#   rows only have non-zero values).
# @param denom   Numeric vector (0/1): group/domain membership (full length).
# @param dropped Logical vector (full length): rows dropped as NA outcomes,
#   or NULL for none (issue #485).
#
# @return Named list: pct, se, se_srs, n, n_weighted.
.twophase_freq_cell <- function(
  design,
  num,
  denom,
  dropped = NULL,
  call = rlang::caller_env()
) {
  data <- design@data
  ph1_vars <- design@variables$phase1
  subset <- data[[design@variables$subset]] # logical, full length

  w_full <- data[[ph1_vars$weights]]
  pi2_full <- .compute_phase2_probs(design, subset)
  cal_wt <- w_full / pi2_full

  # Restrict to Phase 2 rows
  num_ph2 <- num[subset]
  denom_ph2 <- denom[subset]
  cal_ph2 <- cal_wt[subset]

  n_g <- as.integer(sum(denom_ph2))
  N_d <- sum(cal_ph2 * denom_ph2)

  if (n_g == 0L || N_d <= 0) {
    return(list(
      pct = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0
    ))
  }

  Y <- sum(cal_ph2 * num_ph2)
  p <- Y / N_d
  n_cell <- as.integer(sum(num_ph2))

  # Full-length influence vector (0 for Phase 1-only rows)
  n_total <- nrow(data)
  influence <- numeric(n_total)
  ph2_idx <- which(subset)
  influence[ph2_idx] <- cal_ph2 * (num_ph2 - p * denom_ph2) / N_d

  lonely.psu <- getOption("survey.lonely.psu", "remove")
  v_raw <- .twophasevar(influence, design, lonely.psu, dropped, call = call)
  v_scalar <- if (is.matrix(v_raw)) drop(v_raw)[1L, 1L] else as.numeric(v_raw)

  se <- sqrt(max(0, v_scalar))
  # SRS-equivalent SE for deff, on the phase 2 weights
  in_grp <- denom_ph2 > 0
  srs_var <- .srs_mean_var(num_ph2[in_grp], cal_ph2[in_grp])

  list(
    pct = p,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_cell,
    n_weighted = Y
  )
}


# ── .calibrated_freq_group() ─────────────────────────────────────────────────
#
# The inputs of .calibrated_freq_cell() that are the same for every level of
# one group combination, computed once per combination (#389).
#
# @param w      Numeric vector: the design's weights, full length.
# @param denom  Numeric vector (0/1): group/domain membership (denominator).
#
# @return Named list: idx (the row numbers where denom is 1, ascending),
#   w_sub (w[idx]), n_g (unweighted group count), wt_total (weighted group
#   total), n_full (rows in the design, the count of the variance factor).
.calibrated_freq_group <- function(w, denom) {
  idx <- which(denom > 0)
  list(
    idx = idx,
    w_sub = w[idx],
    n_g = as.integer(sum(denom)),
    wt_total = sum(w * denom),
    n_full = length(w)
  )
}


# ── .calibrated_freq_cell() ──────────────────────────────────────────────────
#
# Compute a weighted proportion and its HT standard error for one cell in a
# calibrated (non-probability) design. Uses the HT variance directly on the
# 0/1 indicator. This keeps survey_nonprob dispatch consistent across all six
# analysis functions (all use the HT variance path rather than Taylor
# linearization).
#
# The work that does not depend on the level comes from `grp`, and every sum
# runs over the group's rows only (#389). get_freqs() builds `num` inside
# `denom`: a level is NA only when na.rm = FALSE, and then denom is the whole
# group. So every row outside the group has num = 0. Its term in each sum is
# an exact zero, and dropping it leaves the sum in the same order, so the
# result is the same to the last bit.
#
# @param grp  The .calibrated_freq_group() list for this cell's group.
# @param num  Numeric vector (0/1): cell membership (level AND domain/group),
#             with num <= denom on every row.
#
# @return Named list: pct, se, se_srs, n (unweighted cell count), n_weighted.
.calibrated_freq_cell <- function(grp, num) {
  n_g <- grp$n_g
  wt_total <- grp$wt_total
  in_cell <- num[grp$idx] # 0/1 indicator within domain
  n_cell <- as.integer(sum(in_cell))
  y_total <- sum(grp$w_sub * in_cell)
  p <- if (wt_total > 0) y_total / wt_total else NA_real_

  if (n_g == 0L || wt_total <= 0) {
    return(list(
      pct = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0
    ))
  }

  # HT variance: n/(n-1) * sum(z_i^2), z_i = w_i*(I_i - p)/N_d.
  # Only rows in the denominator domain contribute to the sum, but n is the
  # FULL sample size, never the group size (issue #437). Outside the group
  # z_i is 0, and those zeros are still terms of the sum, as in
  # survey::svymean() on a subset design and .calibrated_mean_cell().
  # A one-row group gives se = 0, as survey reports: its row has I_i = p.
  n_full <- grp$n_full
  z <- grp$w_sub * (in_cell - p) / wt_total
  var_p <- (n_full / (n_full - 1L)) * sum(z^2)
  se <- sqrt(max(0, var_p))

  # SRS-equivalent SE for deff (.srs_mean_var(), issue #448), over the
  # group's rows. One row has no sample variance, so se_srs and deff are NA,
  # as in get_means().
  srs_var <- .srs_mean_var(in_cell, grp$w_sub)

  list(
    pct = p,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_cell,
    n_weighted = y_total
  )
}


# ── .freq_cell()──────────────────────────────────────────────────────────────
#
# Dispatch to the correct per-cell proportion estimator by design class.
#
# @param design   Any survey design object.
# @param num      Numeric 0/1 vector: cell membership (full length).
# @param denom    Numeric 0/1 vector: group/domain membership (full length).
# @param ctx      The call context (.cell_context()). ctx$taylor and
#                 ctx$replicate pick the route. ctx$mats goes to the Taylor
#                 cell; ctx$rep_mat goes to the replicate cell.
# @param rep_n_d  The replicate denominator totals (.freq_rep_total()), or
#                 NULL off the replicate route. Goes to the replicate cell.
# @param np_grp   The .calibrated_freq_group() list, or NULL off the route of
#                 a survey_nonprob design with no replicate weights. Goes to
#                 the calibrated cell.
#
# The route flags are computed once per call, so a cell runs no
# S7::S7_inherits() test on the Taylor, replicate and nonprob routes (#389).
# ctx$replicate is TRUE for a survey_replicate design and for a
# survey_nonprob design with replicate weights.
#
# @return Named list: pct, se, se_srs, n, n_weighted.
.freq_cell <- function(
  design,
  num,
  denom,
  ctx,
  rep_n_d,
  np_grp = NULL,
  dropped = NULL,
  call = rlang::caller_env()
) {
  if (isTRUE(ctx$taylor)) {
    .taylor_freq_cell(design, num, denom, ctx$mats, call = call)
  } else if (isTRUE(ctx$replicate)) {
    .replicate_freq_cell(design, num, denom, ctx$rep_mat, rep_n_d, call = call)
  } else if (!is.null(np_grp)) {
    .warn_nonprob_srs_fallback()
    .calibrated_freq_cell(np_grp, num)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    .twophase_freq_cell(design, num, denom, dropped, call = call)
  } else {
    cli::cli_abort(
      c(
        "x" = "Unsupported design class {.cls {class(design)[[1L]]}} in",
        "i" = "{.fn get_freqs} does not support this design type."
      ),
      call = call,
      class = "surveycore_error_unsupported_class"
    )
  }
}

# ── .warn_mixed_prefaces() ────────────────────────────────────────────────────
#
# get_freqs() with two or more variables: warn, class
# surveycore_warning_mixed_prefaces, when the variables carry more than one
# distinct question preface.
.warn_mixed_prefaces <- function(design, var_names) {
  n_vars <- length(var_names)
  non_null_prefaces <- Filter(
    Negate(is.null),
    lapply(var_names, function(vn) design@metadata@question_prefaces[[vn]])
  )
  unique_prefaces <- unique(unlist(non_null_prefaces))
  if (length(unique_prefaces) > 1L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{length(unique_prefaces)} different question prefaces found ",
          "across {n_vars} variables."
        ),
        "i" = paste0(
          "Variables with different prefaces may not belong in the same ",
          "{.fn get_freqs} call."
        ),
        "i" = paste0(
          "Prefaces stored in ",
          "{.code meta(result)$question_prefaces}."
        ),
        "v" = paste0(
          "Consider splitting into separate {.fn get_freqs} calls, ",
          "one per preface."
        )
      ),
      class = "surveycore_warning_mixed_prefaces"
    )
  }
  invisible(NULL)
}

# ── .warn_all_na_freqs() ──────────────────────────────────────────────────────
#
# get_freqs() with na.rm = TRUE: warn, class surveycore_warning_all_na_freqs,
# for a variable with no non-NA value in the domain. It adds no row.
.warn_all_na_freqs <- function(vn) {
  cli::cli_warn(
    c(
      "!" = paste0(
        "All values of {.field {vn}} are {.code NA} with ",
        "{.arg na.rm = TRUE}. Returning 0 rows."
      )
    ),
    class = "surveycore_warning_all_na_freqs"
  )
}

# The display name of a variable in the names_to column of a get_freqs()
# call with two or more variables: its label when label_vars is TRUE and it
# has one, else its name.
.freq_var_display <- function(vn, x_meta, label_vars) {
  if (label_vars && !is.null(x_meta$variable_label)) {
    x_meta$variable_label
  } else {
    vn
  }
}

# ── .freq_cells() ─────────────────────────────────────────────────────────────
#
# The cell step of get_freqs(), the `compute` of .run_cells(). The cell
# engine (.cell_engine_setup() in analysis-helpers.R) computes every cell and
# level in one pass when it covers the call; otherwise .freq_cells_by_cell()
# runs one cell and level at a time.
#
# @param cells        The .group_cells_or_all() list.
# @param design       A survey design object.
# @param var_names    Character vector of the analysis variables.
# @param x_meta_list  Named list of their .extract_var_meta() lists.
# @param na.rm, label_vars, label_values  As in get_freqs().
# @param call         The get_freqs() frame, for errors.
# @return Named list: cell, small_ns; focal (the level display, or the
#   variable display when there are two or more variables), value (the level
#   display; two or more variables only), pct, se, se_srs, n, n_weighted,
#   joint, and v (the vcov matrix; NULL on the per-cell path off the Taylor
#   route).
.freq_cells <- function(
  cells,
  design,
  var_names,
  x_meta_list,
  # nolint next: object_name_linter.
  na.rm,
  label_vars,
  label_values,
  call = rlang::caller_env()
) {
  out <- .freq_cells_engine(
    cells,
    design,
    var_names,
    x_meta_list,
    na.rm,
    label_vars,
    label_values,
    call = call
  )
  out %||%
    .freq_cells_by_cell(
      cells,
      design,
      var_names,
      x_meta_list,
      na.rm,
      label_vars,
      label_values,
      call = call
    )
}

# ── .freq_cells_engine() ──────────────────────────────────────────────────────
#
# Every cell and level of every variable on the cell engine. One setup serves
# all the variables; .cell_engine_keep() restricts it to each variable's
# non-NA rows. The Taylor variance is one .svy_onestage() call on the PSU
# totals of every (variable, cell, level) column, and the replicate variance
# one .cell_engine_rep_se() call on every column, so the vcov holds the
# covariances across variables, as on the per-cell path.
#
# Returns NULL before it raises any condition when the engine does not cover
# the call (.cell_engine_setup() refuses it), when a variable column is not
# atomic (.get_levels() can fail on it, and the per-cell path raises the
# all-NA warning of an earlier variable first), when no variable has a
# level, when a value matches no level (.freq_var_engine()), when an
# influence value is not finite, or when a replicate column of a live cell
# is NA in every replicate (the per-cell path aborts on it inside its loop,
# before the all-NA warning of a later variable).
#
# Then, in variable order, the all-NA warning of each variable with no level,
# then the variance step, which raises the lonely-PSU and all-NA replicate
# conditions. The per-cell path raises them in the same order.
#
# @return NULL, or the .freq_cells() list.
.freq_cells_engine <- function(
  cells,
  design,
  var_names,
  x_meta_list,
  # nolint next: object_name_linter.
  na.rm,
  label_vars,
  label_values,
  call = rlang::caller_env()
) {
  atomic <- vapply(var_names, function(vn) is.atomic(design@data[[vn]]), TRUE)
  if (!all(atomic)) {
    return(NULL)
  }
  levels_list <- lapply(var_names, function(vn) {
    .get_levels(design@data[[vn]][cells$domain_mask], na.rm)
  })
  has_lvls <- lengths(levels_list) > 0L
  eng <- if (any(has_lvls)) .cell_engine_setup(design, cells, NULL, na.rm)
  if (is.null(eng)) {
    return(NULL)
  }
  is_multi <- length(var_names) >= 2L
  parts <- vector("list", length(var_names))
  for (i in which(has_lvls)) {
    vn <- var_names[[i]]
    x_col <- design@data[[vn]]
    part <- .freq_var_engine(
      .cell_engine_keep(eng, !is.na(x_col)),
      x_col,
      levels_list[[i]]
    )
    if (is.null(part)) {
      return(NULL)
    }
    disp <- .freq_level_display(
      levels_list[[i]],
      .value_label_map(x_meta_list[[vn]]$value_labels, x_col),
      label_values
    )[part$level]
    if (is_multi) {
      part$value <- disp
      disp <- rep(
        .freq_var_display(vn, x_meta_list[[vn]], label_vars),
        length(disp)
      )
    }
    part$focal <- disp
    parts[[i]] <- part
  }
  for (vn in var_names[!has_lvls]) {
    .warn_all_na_freqs(vn)
  }
  .freq_engine_combine(eng, parts[has_lvls], cells$min_cell_n, call = call)
}

# The display string of each level, as .freq_cells_by_cell() builds it: a
# for loop over the levels, which drops a class such as Date from each one.
.freq_level_display <- function(levels_vn, vl_map, label_values) {
  out <- character(length(levels_vn))
  i <- 0L
  for (lvl in levels_vn) {
    i <- i + 1L
    out[[i]] <- .level_display(lvl, vl_map, label_values)
  }
  out
}

# ── .freq_var_engine() ────────────────────────────────────────────────────────
#
# The proportions of one variable on the cell engine, one column per (cell,
# level), cell by cell with the levels inside. A row's proportion in its cell
# is w_sum(cell, level) / w_sum(cell). Its Taylor influence value in column
# (cell, level) is w * (indicator - p) / w_sum(cell), as .taylor_freq_cell()
# computes it, and the replicate estimate is the replicate total of the level
# over the replicate total of the cell (NA when that is not positive).
#
# @param eng        The .cell_engine_setup() list, restricted to the rows
#                   where the variable is not NA.
# @param x_col      The variable (full length).
# @param levels_vn  Its .get_levels() levels (na.rm = TRUE), at least one.
# @return NULL (a value matches no level, an explicit NA factor level, an
#   influence value is not finite, or a live column is NA in every
#   replicate), or a named list, one element
#   per column: cell, level, live, pct, se_srs, n, n_weighted; plus tot (the
#   n_psus x columns PSU totals, Taylor) or theta (R x columns, replicate).
.freq_var_engine <- function(eng, x_col, levels_vn) {
  n_lvls <- length(levels_vn)
  x <- x_col[eng$rows]
  # An explicit NA factor level (addNA()) matches no level: the per-cell path
  # compares with ==, which never matches NA, so its rows count in the
  # denominator only. incomparables = NA sends that input to the per-cell
  # path, which keeps its result.
  lvl <- if (is.factor(x)) {
    match(levels(x), levels_vn, incomparables = NA)[as.integer(x)]
  } else {
    match(x, levels_vn, incomparables = NA)
  }
  if (anyNA(lvl)) {
    return(NULL)
  }
  g <- eng$g
  n_keys <- eng$n_cells * n_lvls
  key <- (g - 1L) * n_lvls + lvl
  gk <- rep(seq_len(eng$n_cells), each = n_lvls)
  live <- eng$live[gk]
  y_tot <- .cell_engine_sums(eng$w, key, n_keys)[, 1L]
  p <- y_tot / eng$w_sum[gk]
  # The 0/1 indicator of each level, one column per level
  ind <- matrix(0, length(lvl), n_lvls)
  ind[cbind(seq_along(lvl), lvl)] <- 1
  out <- list(
    cell = gk,
    level = rep(seq_len(n_lvls), eng$n_cells),
    live = live,
    pct = ifelse(live, p, NA_real_),
    se_srs = ifelse(
      live,
      sqrt(as.vector(t(.cell_engine_srs_var(eng, ind)))),
      NA_real_
    ),
    n = ifelse(live, tabulate(key, nbins = n_keys), 0L),
    n_weighted = ifelse(live, y_tot, 0)
  )
  if (eng$route == "taylor") {
    p_cell <- matrix(p, eng$n_cells, n_lvls, byrow = TRUE)
    infl <- eng$w * (ind - p_cell[g, , drop = FALSE]) / eng$w_sum[g]
    if (!all(eng$live)) {
      infl[!eng$live[g], ] <- 0
    }
    if (!all(is.finite(infl))) {
      return(NULL)
    }
    out$tot <- .cell_engine_psu_totals(eng, infl)
  } else {
    rep_n_d <- .cell_engine_rep_sums(eng, ones = TRUE)[[1L]][, gk, drop = FALSE]
    rep_y <- .cell_engine_rep_sums(
      eng,
      ones = TRUE,
      key = key,
      n_keys = n_keys
    )[[1L]]
    theta <- rep_y / rep_n_d
    theta[!(rep_n_d > 0)] <- NA_real_
    if (any(colSums(!is.na(theta[, live, drop = FALSE])) == 0L)) {
      return(NULL)
    }
    out$theta <- theta
  }
  out
}

# ── .freq_engine_combine() ────────────────────────────────────────────────────
#
# The variance step of .freq_cells_engine() over the columns of every
# variable, and the .freq_cells() list.
#
# @param eng    The .cell_engine_setup() list (any restriction: the PSU frame
#               and the replicate settings are the same).
# @param parts  List of .freq_var_engine() lists with focal (and value) set,
#               one per variable with a level, in variable order.
# @return The .freq_cells() list.
.freq_engine_combine <- function(
  eng,
  parts,
  min_cell_n,
  call = rlang::caller_env()
) {
  col <- function(field) unlist(lapply(parts, `[[`, field), use.names = FALSE)
  live <- col("live")
  pct <- col("pct")
  var <- if (eng$route == "taylor") {
    tot <- do.call(cbind, lapply(parts, `[[`, "tot"))
    .cell_engine_taylor_se(eng, tot, live, call = call)
  } else {
    theta <- do.call(cbind, lapply(parts, `[[`, "theta"))
    .cell_engine_rep_se(eng, theta, pct, live, call = call)
  }
  n <- col("n")
  list(
    cell = col("cell"),
    small_ns = .cell_engine_small(n, min_cell_n),
    focal = col("focal"),
    value = c(character(0), col("value")),
    pct = pct,
    se = var$se,
    se_srs = col("se_srs"),
    n = n,
    n_weighted = col("n_weighted"),
    joint = NULL,
    v = var$v
  )
}

# ── .freq_cells_by_cell() ─────────────────────────────────────────────────────
#
# The per-cell path of .freq_cells(). For each variable in turn: the all-NA
# checks, then one row per cell and level from .cell_loop(). A variable with
# no level under na.rm = TRUE warns and adds no row. Then the Taylor SE step:
# one stacked .svy_recvar() call over every live cell gives the .vcov matrix
# and each live cell's SE. It runs before any post-loop condition, so a
# lonely-PSU abort fires there.
#
# @return Named list: cell, small_ns (from .cell_loop()); focal, value, pct,
#   se, se_srs, n, n_weighted, joint, and v (the .taylor_se_step() matrix, or
#   NULL).
.freq_cells_by_cell <- function(
  cells,
  design,
  var_names,
  x_meta_list,
  # nolint next: object_name_linter.
  na.rm,
  label_vars,
  label_values,
  call = rlang::caller_env()
) {
  is_multi <- length(var_names) >= 2L

  # Work shared by every cell, done once per call: the cluster matrices
  # (Taylor) and the replicate matrix (replicate).
  ctx <- .cell_context(design)
  # A survey_nonprob design with no replicate weights takes the calibrated
  # route. Its weights are read once per call, not once per cell (#389).
  np_srs <- S7::S7_inherits(design, survey_nonprob) && !ctx$replicate
  np_w <- if (np_srs) design@data[[design@variables$weights]]

  loop <- NULL
  for (vn in var_names) {
    x_col <- design@data[[vn]]
    vl <- x_meta_list[[vn]]$value_labels # named vector or NULL
    vl_map <- .value_label_map(vl, x_col)

    # domain-only x values for level detection
    x_domain <- x_col[cells$domain_mask]

    # ── All-NA check ──────────────────────────────────────────────────────────
    if (!na.rm) {
      if (all(is.na(x_domain))) {
        cli::cli_abort(
          c(
            "x" = "All values of {.field {vn}} are {.code NA}.",
            "i" = paste0(
              "Cannot compute estimate with {.arg na.rm = FALSE}. ",
              "Set {.arg na.rm = TRUE} to exclude {.code NA} values."
            )
          ),
          call = call,
          class = "surveycore_error_all_na"
        )
      }
    }

    # ── Get levels ────────────────────────────────────────────────────────────
    levels_vn <- .get_levels(x_domain, na.rm)

    if (na.rm && length(levels_vn) == 0L) {
      .warn_all_na_freqs(vn)
      next # skip this variable; contributes 0 rows
    }

    # ── Display name for multi-var names_to column ────────────────────────────
    if (is_multi) {
      vn_display <- .freq_var_display(vn, x_meta_list[[vn]], label_vars)
    }

    loop <- .cell_loop(
      cells,
      function(mask) {
        # ── Build denominator ────────────────────────────────────────────────
        # Denominator: in the cell AND (not NA if na.rm)
        if (na.rm) {
          denom <- as.numeric(mask & !is.na(x_col))
        } else {
          denom <- as.numeric(mask)
        }

        # Replicate denominator totals, computed once for every level of
        # this combination.
        rep_n_d <- if (ctx$replicate) {
          .freq_rep_total(denom, ctx$rep_mat)
        }
        # Calibrated route: the group's rows, weights and totals, computed
        # once for every level of this combination.
        np_grp <- if (np_srs) .calibrated_freq_group(np_w, denom)

        # ── Loop over levels ─────────────────────────────────────────────────
        rows <- vector("list", length(levels_vn))
        check_n <- NULL
        li <- 0L
        for (lvl in levels_vn) {
          li <- li + 1L
          # Build numerator: in the cell AND matches this level
          if (is.na(lvl)) {
            num <- as.numeric(mask & is.na(x_col))
          } else {
            num <- as.numeric(mask & !is.na(x_col) & (x_col == lvl))
          }

          cell <- .freq_cell(
            design,
            num,
            denom,
            ctx,
            rep_n_d,
            np_grp,
            dropped = if (na.rm) is.na(x_col),
            call = call
          )
          check_n <- c(check_n, cell$n)

          # ── Level display value ──────────────────────────────────────────
          lvl_display <- .level_display(lvl, vl_map, label_values)
          if (is_multi) {
            cell$focal <- vn_display
            cell$value <- lvl_display
          } else {
            cell$focal <- lvl_display
          }
          rows[[li]] <- cell
        }
        list(rows = rows, check_n = check_n)
      },
      acc = loop
    )
  }

  joint <- .cell_col(loop, "joint", list())
  se_step <- .taylor_se_step(
    design,
    joint,
    .cell_col(loop, "se", numeric(0)),
    ctx,
    call = call
  )
  list(
    cell = loop$cell,
    small_ns = loop$small_ns,
    focal = .cell_col(loop, "focal", character(0)),
    value = .cell_col(loop, "value", character(0)),
    pct = .cell_col(loop, "pct", numeric(0)),
    se = se_step$se,
    se_srs = .cell_col(loop, "se_srs", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0)),
    joint = joint,
    v = se_step$v
  )
}
