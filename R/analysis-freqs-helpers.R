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
