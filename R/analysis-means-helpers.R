# R/analysis-means-helpers.R
#
# Internal helpers for get_means().
#
# Functions:
#   .mean_domain_vec()      — build na-aware active-domain vector
#   .taylor_mean_cell()     — Taylor domain-estimation mean
#   .replicate_mean_cell()  — replicate-weight domain mean
#   .twophase_mean_cell()   — two-phase domain mean
#   .calibrated_mean_cell() — calibrated domain mean
#   .mean_cell()            — dispatcher
#
# Note: .mean_domain_vec() is also used by get_totals() in
# analysis-totals.R for the NA-aware domain vector.

# ── .mean_domain_vec() ────────────────────────────────────────────────────────
#
# Build the domain indicator vector for a continuous variable. Each element
# is 1 if the row is in the active group/domain AND the variable is non-NA
# (when na.rm = TRUE), else 0. All downstream cell functions treat a 0 entry
# as zero influence.
#
# @param active_mask   Logical vector (full length): TRUE for rows in the
#                      current group/domain combination.
# @param y_col        Atomic vector: the focal variable column.
# @param na.rm        Logical.
# @return Numeric 0/1 vector of the same length as active_mask.
.mean_domain_vec <- function(active_mask, y_col, na.rm) {
  if (na.rm) {
    as.numeric(active_mask & !is.na(y_col))
  } else {
    as.numeric(active_mask)
  }
}


# ── .taylor_mean_cell() ───────────────────────────────────────────────────────
#
# Domain estimation of a weighted mean using Taylor linearization. Uses the
# full cluster/strata structure — domain rows have influence, non-domain rows
# have zero influence. This gives correct SEs for subpopulation means (wider
# than physical subsetting).
#
# @param design      A survey_taylor object. The SRS path of survey_nonprob
#                    without repweights goes to .calibrated_mean_cell(), not
#                    here.
# @param y_col       Character: name of the numeric variable column. Names
#                    the influence column.
# @param y_all       Numeric vector (full length): the values of y_col.
# @param domain      Numeric 0/1 vector (full length): 1 = in domain and
#                    non-NA.
# @param mats        The .build_cluster_matrices() list (ctx$mats). Read
#                    only when compute_se is TRUE.
# @param compute_se  TRUE runs this cell's own .svy_recvar() call. FALSE
#                    skips it and returns se = NA_real_; the caller takes
#                    the SE from the joint influence column (.taylor_cell_se()).
# @return Named list: mean, se, se_srs, n, n_weighted, joint (see
#   .joint_vcov()), and df on a calibrated design only. An uncalibrated
#   design returns no df; get_means() stores Inf for it.
.taylor_mean_cell <- function(
  design,
  y_col,
  y_all,
  domain,
  mats,
  compute_se = TRUE,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]

  N_d <- sum(w * domain)
  n_d <- as.integer(sum(domain))

  if (n_d == 0L || N_d <= 0) {
    return(list(
      mean = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  # Replace out-of-domain NAs with 0 so arithmetic is safe
  y_safe <- ifelse(domain > 0, y_all, 0)
  ybar <- sum(w * domain * y_safe) / N_d

  # Linearized influence: u_i = domain_i * (y_i - ybar)
  # Out-of-domain rows contribute 0; in-domain rows contribute (y_i - ybar)
  u <- domain * (y_safe - ybar)

  infl_mat <- matrix(w * u / N_d, ncol = 1L, dimnames = list(NULL, y_col))
  infl_mat <- .maybe_apply_calibration(infl_mat, design, call = call)

  se <- NA_real_
  if (compute_se) {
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

  # Calibration-adjusted degrees of freedom, over the cell's rows, not the
  # full design (issue #326). Only a calibrated design reads it, so an
  # uncalibrated design skips the call and returns no df. .degf_taylor()
  # reads only the first ids column and the strata column, so the frame
  # passed to it holds only those.
  df_final <- NULL
  if (!is.null(design@calibration) && length(design@calibration) > 0L) {
    df_cols <- c(vars$ids[1L], vars$strata)
    df_design <- max(
      1L,
      .degf_taylor(data[domain > 0, df_cols, drop = FALSE], vars)
    )
    df_final <- df_design - .get_calibration_df_reduction(design)
    if (df_final <= 0L) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "Calibration reduces design df ({df_design}) to {df_final}."
          ),
          "i" = "CIs and p-values may be invalid.",
          "v" = paste0(
            "Reduce the number of calibration columns or use a larger design."
          )
        ),
        class = "surveycore_warning_zero_df_after_calibration"
      )
      df_final <- max(1L, df_final)
    }
  }

  # SRS-equivalent SE for deff (.srs_mean_var(), issue #448)
  srs_var <- .srs_mean_var(y_all[domain > 0], w[domain > 0])

  out <- list(
    mean = ybar,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_d,
    n_weighted = N_d
  )
  # Assigning NULL adds no element, so an uncalibrated cell has no df.
  out$df <- df_final
  out$joint <- .joint_infl(infl_mat)
  out
}


# ── .replicate_mean_cell() ────────────────────────────────────────────────────
#
# Domain estimation of a weighted mean using replicate weights.
#
# @param design   A survey_replicate object, or a survey_nonprob object with
#                 replicate weights.
# @param y_all    Numeric vector (full length): the variable's values.
# @param domain   Numeric 0/1 vector (full length).
# @param rep_mat  The replicate weight matrix (ctx$rep_mat).
# @return Named list: mean, se, se_srs, n, n_weighted, joint (see
#   .joint_vcov()).
.replicate_mean_cell <- function(
  design,
  y_all,
  domain,
  rep_mat,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]

  y_safe <- ifelse(domain > 0, y_all, 0)

  N_d <- sum(w * domain)
  n_d <- as.integer(sum(domain))

  if (n_d == 0L || N_d <= 0) {
    return(list(
      mean = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }

  ybar <- sum(w * domain * y_safe) / N_d

  # Per-replicate domain means. One product gives both totals: column 1 is
  # the weighted domain size per replicate, column 2 the weighted sum. Keep
  # it a BLAS product; colSums() or sum() would add in long double and move
  # the last bit.
  rep_tot <- crossprod(rep_mat, cbind(domain, y_safe * domain))
  rep_N_d <- as.numeric(rep_tot[, 1L])
  rep_Y <- as.numeric(rep_tot[, 2L])
  rep_p <- ifelse(rep_N_d > 0, rep_Y / rep_N_d, NA_real_)

  R <- ncol(rep_mat)
  na_dropped <- sum(is.na(rep_p))
  na_frac <- na_dropped / R
  if (
    isTRUE(
      .nonprob_rep_na_warn(design, na_frac, na_dropped, R, vars$scale)
    )
  ) {
    return(list(
      mean = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = n_d,
      n_weighted = N_d,
      joint = .joint_na()
    ))
  }

  v <- .svy_rep_var(
    rep_p,
    scale = vars$scale,
    rscales = if (!is.null(vars$rscales)) vars$rscales else rep(1L, R),
    mse = isTRUE(vars$mse),
    coef = ybar,
    call = call
  )

  se <- sqrt(max(0, v))

  # SRS-equivalent SE for deff. survey counts every row of a replicate
  # design in n, so n is the domain row count here.
  srs_var <- .srs_mean_var(y_all[domain > 0], w[domain > 0], n = n_d)

  list(
    mean = ybar,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_d,
    n_weighted = N_d,
    joint = .joint_rep(rep_p, ybar)
  )
}


# ── .twophase_mean_cell() ─────────────────────────────────────────────────────
#
# Domain estimation of a weighted mean for two-phase designs. Computes
# calibrated weights and builds the full-length influence vector for the
# domain, then calls .twophasevar().
#
# @param design  A survey_twophase object.
# @param y_all   Numeric vector (full length): the variable's values.
# @param domain  Numeric 0/1 vector (full length): 1 = in domain and non-NA.
# @return Named list: mean, se, se_srs, n, n_weighted.
.twophase_mean_cell <- function(
  design,
  y_all,
  domain,
  call = rlang::caller_env()
) {
  data <- design@data
  ph1_vars <- design@variables$phase1
  subset <- data[[design@variables$subset]] # logical, full length

  w_full <- data[[ph1_vars$weights]]
  pi2_full <- .compute_phase2_probs(design, subset)
  cal_wt <- w_full / pi2_full

  # Restrict to Phase 2 rows
  dom_ph2 <- domain[subset]
  cal_ph2 <- cal_wt[subset]
  y_ph2 <- y_all[subset]

  n_d <- as.integer(sum(dom_ph2))
  N_d <- sum(cal_ph2 * dom_ph2)

  if (n_d == 0L || N_d <= 0) {
    return(list(
      mean = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0
    ))
  }

  y_safe_ph2 <- ifelse(dom_ph2 > 0, y_ph2, 0)
  ybar <- sum(cal_ph2 * dom_ph2 * y_safe_ph2) / N_d

  # Full-length influence vector (0 for Phase 1-only rows)
  n_total <- nrow(data)
  influence <- numeric(n_total)
  ph2_idx <- which(subset)
  influence[ph2_idx] <- cal_ph2 * dom_ph2 * (y_safe_ph2 - ybar) / N_d

  lonely.psu <- getOption("survey.lonely.psu", "remove")
  # NA outcomes leave the design as in survey's na.rm = TRUE (issue #485)
  dropped <- is.na(y_all)
  v_raw <- .twophasevar(influence, design, lonely.psu, dropped, call = call)
  v_scalar <- if (is.matrix(v_raw)) drop(v_raw)[1L] else as.numeric(v_raw)

  se <- sqrt(max(0, v_scalar))

  # SRS-equivalent SE for deff, on the phase 2 weights
  srs_var <- .srs_mean_var(y_ph2[dom_ph2 > 0], cal_ph2[dom_ph2 > 0])

  list(
    mean = ybar,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_d,
    n_weighted = N_d
  )
}


# ── .calibrated_mean_cell() ───────────────────────────────────────────────────
#
# Domain estimation of a weighted mean for calibrated (non-probability) designs.
# Uses the HT Taylor linearization variance
# (matching survey::svydesign(ids=~1)):
#   z_i = w_i * (y_i - ybar_w) / N_hat
#   Var(ybar_w) = n/(n-1) * sum(z_i^2)
#              = n/(n-1) * sum(w_i^2 * (y_i - ybar_w)^2) / N_hat^2
#
# @param design  A survey_nonprob object.
# @param y_all   Numeric vector (full length): the variable's values.
# @param domain  Numeric 0/1 vector (full length).
# @return Named list: mean, se, se_srs, n, n_weighted.
.calibrated_mean_cell <- function(design, y_all, domain) {
  data <- design@data
  vars <- design@variables

  idx <- domain > 0
  n_d <- as.integer(sum(idx))

  if (n_d == 0L) {
    return(list(
      mean = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0
    ))
  }

  w_sub <- data[[vars$weights]][idx]
  y_sub <- y_all[idx]
  N_d <- sum(w_sub)
  ybar <- sum(w_sub * y_sub) / N_d

  # HT Taylor linearization: n/(n-1) * sum(z_i^2), z_i = w_i*(y_i-ybar)/N_hat.
  # n is the FULL sample size, never the domain size. survey keeps each
  # retained row's recorded stratum sample size when a design is subset, so
  # survey::svydesign(ids = ~1) takes this factor from the full sample on a
  # domain too, and .taylor_mean_cell() agrees. Taking it from the domain
  # inflated every domain SE by sqrt((n_d/(n_d-1)) / (n/(n-1))): 1.3% on a
  # domain of 20 of 40 rows, 10.4% on a domain of 5 of 40.
  n_full <- nrow(data)
  var_ybar <- (n_full / (n_full - 1L)) * sum(w_sub^2 * (y_sub - ybar)^2) / N_d^2
  # A one-row domain gives se = 0, as survey::svymean() does (issue #265):
  # its single row equals the domain mean, so z_i is 0 up to rounding.
  se <- sqrt(max(0, var_ybar))

  # SRS-equivalent SE for deff. One row has no sample variance, so se_srs is
  # NA and deff is NA, as survey::svymean(deff = TRUE) reports.
  srs_var <- .srs_mean_var(y_sub, w_sub)

  list(
    mean = ybar,
    se = se,
    se_srs = sqrt(srs_var),
    n = n_d,
    n_weighted = N_d
  )
}


# ── .mean_cell() ──────────────────────────────────────────────────────────────
#
# Dispatch to the correct per-cell mean estimator by design class.
#
# Two callers: get_means() passes its variable and compute_se = FALSE;
# get_quantiles() passes the Woodruff indicator as y_all.
#
# @param design      Any survey design object.
# @param y_col       Character: variable name. Names the Taylor influence
#                    column.
# @param y_all       Numeric vector (full length): the values to average.
#                    A vector costs no write to design@data: each S7
#                    property write runs the class validators and copies
#                    the data.
# @param domain      Numeric 0/1 vector (full length).
# @param ctx         The call context (.cell_context()). ctx$mats goes to
#                    the Taylor cell; ctx$rep_mat goes to the replicate cell
#                    (both replicate classes).
# @param compute_se  Taylor route only: FALSE skips the cell's own variance
#                    call (se = NA_real_).
# @return Named list: mean, se, df (calibrated Taylor path only), se_srs, n,
#   n_weighted.
.mean_cell <- function(
  design,
  y_col,
  y_all,
  domain,
  ctx,
  compute_se = TRUE,
  call = rlang::caller_env()
) {
  if (S7::S7_inherits(design, survey_taylor)) {
    .taylor_mean_cell(
      design,
      y_col,
      y_all,
      domain,
      mats = ctx$mats,
      compute_se = compute_se,
      call = call
    )
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .replicate_mean_cell(
      design,
      y_all,
      domain,
      rep_mat = ctx$rep_mat,
      call = call
    )
  } else if (S7::S7_inherits(design, survey_twophase)) {
    .twophase_mean_cell(design, y_all, domain, call = call)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      .replicate_mean_cell(
        design,
        y_all,
        domain,
        rep_mat = ctx$rep_mat,
        call = call
      )
    } else {
      .warn_nonprob_srs_fallback()
      .calibrated_mean_cell(design, y_all, domain)
    }
  } else {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Unsupported design class {.cls {class(design)[[1L]]}} ",
          "in {.fn get_means}."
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

# ── .mean_cells() ─────────────────────────────────────────────────────────────
#
# The cell step of get_means(), the `compute` of .run_cells(). The cell
# engine (.cell_engine_setup() in analysis-helpers.R) computes every cell in
# one pass when it covers the call; otherwise .mean_cells_by_cell() runs one
# cell at a time.
#
# @param cells   The .group_cells_or_all() list.
# @param design  A survey design object.
# @param x_name  Character(1). The analysis variable.
# @param x_col   Its column.
# @param na.rm   Logical.
# @param call    The get_means() frame, for errors.
# @return Named list: cell, small_ns; mean, se, se_srs, n, n_weighted, df
#   (Inf unless the cell sets one), joint, and v (the vcov matrix; NULL on
#   the per-cell path off the Taylor route).
.mean_cells <- function(
  cells,
  design,
  x_name,
  x_col,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  eng <- .cell_engine_setup(design, cells, !is.na(x_col), na.rm)
  out <- if (!is.null(eng)) {
    .mean_cells_engine(eng, x_col, cells$min_cell_n, call = call)
  }
  out %||% .mean_cells_by_cell(cells, design, x_name, x_col, na.rm, call = call)
}

# ── .mean_cells_engine() ──────────────────────────────────────────────────────
#
# Every cell's mean on the cell engine. The influence value of a row is
# w * (y - ybar) / w_sum in its cell. Returns NULL, before any condition, when a
# value or an influence value is not finite.
#
# @param eng         The .cell_engine_setup() list.
# @param x_col       The analysis column (full length).
# @param min_cell_n  The small-cell threshold.
# @return NULL, or the .mean_cells() list. A cell with no rows or a weight
#   total that is not positive gets NA estimates, n 0 and n_weighted 0, as
#   on the per-cell path.
.mean_cells_engine <- function(
  eng,
  x_col,
  min_cell_n,
  call = rlang::caller_env()
) {
  y <- as.double(x_col[eng$rows])
  if (!all(is.finite(y))) {
    return(NULL)
  }
  g <- eng$g
  live <- eng$live
  w_sum <- eng$w_sum
  ybar <- .cell_engine_sums(eng$w * y, g, eng$n_cells)[, 1L] / w_sum
  if (eng$route == "taylor") {
    infl <- eng$w * (y - ybar[g]) / w_sum[g]
    infl[!live[g]] <- 0
    if (!all(is.finite(infl))) {
      return(NULL)
    }
    var <- .cell_engine_taylor_se(
      eng,
      .cell_engine_psu_totals(eng, infl),
      live,
      call = call
    )
  } else {
    tot <- .cell_engine_rep_sums(eng, y, ones = TRUE)
    theta <- tot[[2L]] / tot[[1L]]
    theta[!(tot[[1L]] > 0)] <- NA_real_
    var <- .cell_engine_rep_se(eng, theta, ybar, live, call = call)
  }
  n <- ifelse(live, eng$n_g, 0L)
  srs <- .cell_engine_srs_var(eng, y)[, 1L]
  list(
    cell = seq_len(eng$n_cells),
    small_ns = .cell_engine_small(n, min_cell_n),
    mean = ifelse(live, ybar, NA_real_),
    se = var$se,
    se_srs = ifelse(live, sqrt(srs), NA_real_),
    n = n,
    n_weighted = ifelse(live, w_sum, 0),
    df = rep(Inf, eng$n_cells),
    joint = NULL,
    v = var$v
  )
}

# ── .mean_cells_by_cell() ─────────────────────────────────────────────────────
#
# The per-cell path of .mean_cells(): one mean per cell, then the Taylor SE
# step. Taylor cells skip their own variance call; the SE step fills their
# SE from one stacked .svy_recvar() call over every live cell, which also
# gives the .vcov matrix. The SE step runs before any post-loop condition,
# so a lonely-PSU abort fires there.
#
# @return Named list: cell, small_ns (from .cell_loop()); mean, se, se_srs,
#   n, n_weighted, df (Inf unless the cell sets one), joint, and v (the
#   .taylor_se_step() matrix, or NULL).
.mean_cells_by_cell <- function(
  cells,
  design,
  x_name,
  x_col,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  # Work shared by every cell, done once per call: the cluster matrices
  # (Taylor) and the replicate matrix (replicate).
  ctx <- .cell_context(design)

  loop <- .cell_loop(cells, function(mask) {
    domain <- .mean_domain_vec(mask, x_col, na.rm)
    cell <- .mean_cell(
      design,
      x_name,
      x_col,
      domain,
      ctx,
      compute_se = FALSE,
      call = call
    )
    cell$df <- cell$df %||% Inf
    list(rows = list(cell), check_n = cell$n)
  })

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
    mean = .cell_col(loop, "mean", numeric(0)),
    se = se_step$se,
    se_srs = .cell_col(loop, "se_srs", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0)),
    df = .cell_col(loop, "df", numeric(0)),
    joint = joint,
    v = se_step$v
  )
}
