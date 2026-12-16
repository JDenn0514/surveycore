# R/analysis-totals-helpers.R
#
# Internal helpers for get_totals().
#
# Functions:
#   .taylor_total_cell()     — Taylor domain-estimation total
#   .replicate_total_cell()  — replicate-weight domain total
#   .twophase_total_cell()   — two-phase domain total
#   .calibrated_total_cell() — calibrated domain total
#   .total_cell()            — dispatcher
#
# Note: .total_cell() is also used by get_ratios() (delta method).
# .quantile_woodruff_cell() uses .mean_cell(), not .total_cell().

# ── .taylor_total_cell() ──────────────────────────────────────────────────────
#
# Domain estimation of a weighted total using Taylor linearization.
#
# @param design      A survey_taylor object. The SRS path of survey_nonprob
#                    without repweights goes to .calibrated_total_cell(), not
#                    here.
# @param y_col       Character: variable name, OR NULL for population size.
# @param domain      Numeric 0/1 vector (full length).
# @param mats        The .build_cluster_matrices() list (ctx$mats), or NULL
#                    to build it here.
# @param compute_se  TRUE runs this cell's own .svy_recvar() call. FALSE
#                    skips it and returns se = NA_real_; the caller takes
#                    the SE from the joint influence column (.taylor_se_step()).
# @return Named list: total, se, se_srs, n, n_weighted,
#   joint (see .joint_vcov()).
.taylor_total_cell <- function(
  design,
  y_col,
  domain,
  mats = NULL,
  compute_se = TRUE,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  n_full <- nrow(data)
  w <- data[[vars$weights]]

  if (is.null(y_col)) {
    # Population size mode: y_i = 1 for all in-domain rows
    y_safe <- domain
    y_all <- rep(1, n_full)
  } else {
    y_all <- data[[y_col]]
    y_safe <- ifelse(domain > 0, y_all, 0)
  }

  N_d <- sum(w * domain)
  n_d <- as.integer(sum(domain))

  if (n_d == 0L || N_d <= 0) {
    return(list(
      total = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = if (is.null(y_col)) NULL else 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  T_hat <- sum(w * domain * y_safe)

  # Influence: u_i = domain_i * y_i  (total linearization)
  u <- domain * y_safe

  lbl <- if (is.null(y_col)) "pop_total" else y_col
  infl_mat <- matrix(w * u, ncol = 1L, dimnames = list(NULL, lbl))
  infl_mat <- .maybe_apply_calibration(infl_mat, design, call = call)

  se <- NA_real_
  if (compute_se) {
    # Build cluster / strata / FPC matrices (full dataset, multi-stage aware)
    if (is.null(mats)) {
      mats <- .build_cluster_matrices(data, vars)
    }
    v <- .svy_recvar(
      infl_mat,
      mats$clusters_mat,
      mats$strata_mat,
      mats$fpcs,
      lonely.psu = getOption("survey.lonely.psu", "remove"),
      call = call
    )
    se <- sqrt(max(0, v[1L, 1L]))
  }

  # SRS-equivalent SE for deff (.srs_mean_var(), issue #448)
  srs_var <- .srs_mean_var(y_safe[domain > 0], w[domain > 0])

  list(
    total = T_hat,
    se = se,
    se_srs = N_d * sqrt(srs_var),
    n = if (is.null(y_col)) NULL else n_d,
    n_weighted = N_d,
    joint = .joint_infl(infl_mat)
  )
}


# ── .replicate_total_cell() ───────────────────────────────────────────────────
#
# Domain estimation of a weighted total using replicate weights.
#
# @param design   A survey_replicate or survey_nonprob object (with
#                 repweights).
# @param y_col    Character: variable name, OR NULL for population size.
# @param domain   Numeric 0/1 vector (full length).
# @param rep_mat  The replicate weight matrix (ctx$rep_mat), or NULL to
#                 convert the replicate columns here.
# @return Named list: total, se, se_srs, n, n_weighted, joint (see
#   .joint_vcov()).
.replicate_total_cell <- function(
  design,
  y_col,
  domain,
  rep_mat = NULL,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]

  if (is.null(y_col)) {
    y_safe <- domain
    y_all <- rep(1, nrow(data))
  } else {
    y_all <- data[[y_col]]
    y_safe <- ifelse(domain > 0, y_all, 0)
  }

  N_d <- sum(w * domain)
  n_d <- as.integer(sum(domain))

  if (n_d == 0L || N_d <= 0) {
    return(list(
      total = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = if (is.null(y_col)) NULL else 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  T_hat <- sum(w * domain * y_safe)

  # Per-replicate domain totals
  if (is.null(rep_mat)) {
    rep_mat <- as.matrix(data[, vars$repweights, drop = FALSE])
  }
  rep_Y <- as.numeric((y_safe * domain) %*% rep_mat)

  R <- ncol(rep_mat)
  na_dropped <- sum(is.na(rep_Y))
  na_frac <- na_dropped / R
  if (
    isTRUE(
      .nonprob_rep_na_warn(design, na_frac, na_dropped, R, vars$scale)
    )
  ) {
    return(list(
      total = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = n_d,
      n_weighted = N_d,
      joint = .joint_na()
    ))
  }

  v <- .svy_rep_var(
    rep_Y,
    scale = vars$scale,
    rscales = if (!is.null(vars$rscales)) vars$rscales else rep(1L, R),
    mse = isTRUE(vars$mse),
    coef = T_hat,
    call = call
  )

  se <- sqrt(max(0, v))

  # SRS-equivalent SE for deff. survey counts every row of a replicate
  # design in n, so n is the domain row count here.
  srs_var <- .srs_mean_var(y_safe[domain > 0], w[domain > 0], n = n_d)

  list(
    total = T_hat,
    se = se,
    se_srs = N_d * sqrt(srs_var),
    n = if (is.null(y_col)) NULL else n_d,
    n_weighted = N_d,
    joint = .joint_rep(rep_Y, T_hat)
  )
}


# ── .twophase_total_cell() ────────────────────────────────────────────────────
#
# Domain estimation of a weighted total for two-phase designs.
#
# @param design  A survey_twophase object.
# @param y_col   Character: variable name, OR NULL for population size.
# @param domain  Numeric 0/1 vector (full length).
# @return Named list: total, se, se_srs, n, n_weighted.
.twophase_total_cell <- function(
  design,
  y_col,
  domain,
  call = rlang::caller_env()
) {
  data <- design@data
  ph1_vars <- design@variables$phase1
  subset <- data[[design@variables$subset]]

  w_full <- data[[ph1_vars$weights]]
  pi2_full <- .compute_phase2_probs(design, subset)
  cal_wt <- w_full / pi2_full

  dom_ph2 <- domain[subset]
  cal_ph2 <- cal_wt[subset]

  if (is.null(y_col)) {
    y_ph2 <- rep(1, sum(subset))
  } else {
    y_ph2 <- data[[y_col]][subset]
  }

  n_d <- as.integer(sum(dom_ph2))
  N_d <- sum(cal_ph2 * dom_ph2)

  if (n_d == 0L || N_d <= 0) {
    return(list(
      total = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = if (is.null(y_col)) NULL else 0L,
      n_weighted = 0
    ))
  }

  y_safe_ph2 <- ifelse(dom_ph2 > 0, y_ph2, 0)
  T_hat <- sum(cal_ph2 * dom_ph2 * y_safe_ph2)

  # Full-length influence vector
  n_total <- nrow(data)
  influence <- numeric(n_total)
  ph2_idx <- which(subset)
  influence[ph2_idx] <- cal_ph2 * dom_ph2 * y_safe_ph2

  lonely.psu <- getOption("survey.lonely.psu", "remove")
  # NA outcomes leave the design as in survey's na.rm = TRUE (issue #485)
  dropped <- if (!is.null(y_col)) is.na(data[[y_col]])
  v_raw <- .twophasevar(influence, design, lonely.psu, dropped, call = call)
  v_scalar <- if (is.matrix(v_raw)) drop(v_raw)[1L] else as.numeric(v_raw)

  se <- sqrt(max(0, v_scalar))

  # SRS-equivalent SE for deff, on the phase 2 weights
  srs_var <- .srs_mean_var(y_safe_ph2[dom_ph2 > 0], cal_ph2[dom_ph2 > 0])

  list(
    total = T_hat,
    se = se,
    se_srs = N_d * sqrt(srs_var),
    n = if (is.null(y_col)) NULL else n_d,
    n_weighted = N_d
  )
}


# ── .calibrated_total_cell() ──────────────────────────────────────────────────
#
# Domain estimation of a weighted total for calibrated designs.
# Uses the HT variance of the domain total over the FULL sample, as
# survey::svytotal() does on subset(svydesign(ids = ~1), dom):
#   z_i = w_i * y_i inside the domain, 0 outside, for all n rows
#   Var(T_hat) = n/(n-1) * sum((z_i - mean(z))^2)
# This is the estimator .taylor_total_cell() uses on an SRS design.
#
# @param design  A survey_nonprob object.
# @param y_col   Character: variable name, OR NULL for population size.
# @param domain  Numeric 0/1 vector (full length).
# @return Named list: total, se, se_srs, n, n_weighted.
.calibrated_total_cell <- function(design, y_col, domain) {
  data <- design@data
  vars <- design@variables

  idx <- domain > 0
  n_d <- as.integer(sum(idx))

  if (n_d == 0L) {
    return(list(
      total = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = if (is.null(y_col)) NULL else 0L,
      n_weighted = 0
    ))
  }

  w_sub <- data[[vars$weights]][idx]

  if (is.null(y_col)) {
    y_sub <- rep(1, n_d)
    T_hat <- sum(w_sub)
  } else {
    y_sub <- data[[y_col]][idx]
    T_hat <- sum(w_sub * y_sub)
  }

  N_d <- sum(w_sub)

  # Full-sample domain estimator (issue #438). Rows outside the domain stay in
  # the sample with z_i = 0, and the mean and the factor n/(n-1) come from all
  # n rows. Treating the domain as its own sample, centred on T_hat / n_d,
  # left out the between-domain variation: the SE read 3.6 times too low on
  # a domain of 5 of 100 rows. A one-row domain has a finite variance here,
  # T_hat^2, as survey reports.
  n_full <- nrow(data)
  z <- numeric(n_full)
  z[idx] <- w_sub * y_sub
  var_total <- (n_full / (n_full - 1L)) * sum((z - mean(z))^2)
  se <- sqrt(max(0, var_total))

  # SRS-equivalent SE for deff (.srs_mean_var(), issue #448). One row has no
  # sample variance, so se_srs is NA and deff is NA.
  srs_var <- .srs_mean_var(y_sub, w_sub)

  list(
    total = T_hat,
    se = se,
    se_srs = N_d * sqrt(srs_var),
    n = if (is.null(y_col)) NULL else n_d,
    n_weighted = N_d
  )
}


# ── .total_cell() ─────────────────────────────────────────────────────────────
#
# Dispatch to the correct per-cell total estimator by design class.
#
# Two callers: get_totals() passes the call context; get_ratios() passes
# none of the optional arguments and gets the base behaviour.
#
# @param design      Any survey design object.
# @param y_col       Character: variable name, OR NULL for population size.
# @param domain      Numeric 0/1 vector (full length).
# @param mats        Taylor route only: ctx$mats, or NULL to build it in the
#                    cell.
# @param compute_se  Taylor route only: FALSE skips the cell's own variance
#                    call (se = NA_real_).
# @param rep_mat     Replicate route only (both replicate classes):
#                    ctx$rep_mat, or NULL to convert in the cell.
# @return Named list: total, se, se_srs, n, n_weighted, and joint on the
#   Taylor and replicate routes.
.total_cell <- function(
  design,
  y_col,
  domain,
  mats = NULL,
  compute_se = TRUE,
  rep_mat = NULL,
  call = rlang::caller_env()
) {
  if (S7::S7_inherits(design, survey_taylor)) {
    .taylor_total_cell(
      design,
      y_col,
      domain,
      mats = mats,
      compute_se = compute_se,
      call = call
    )
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .replicate_total_cell(design, y_col, domain, rep_mat = rep_mat, call = call)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    .twophase_total_cell(design, y_col, domain, call = call)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      .replicate_total_cell(
        design,
        y_col,
        domain,
        rep_mat = rep_mat,
        call = call
      )
    } else {
      .warn_nonprob_srs_fallback()
      .calibrated_total_cell(design, y_col, domain)
    }
  } else {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Unsupported design class {.cls {class(design)[[1L]]}} ",
          "in {.fn get_totals}."
        ),
        "i" = paste0(
          "Use {.fn as_survey}, {.fn as_survey_replicate}, ",
          "or {.fn as_survey_twophase}."
        )
      ),
      call = call,
      class = "surveycore_error_unsupported_class"
    )
  }
}
