# R/analysis-variance-helpers.R
#
# Internal helpers for get_variance().
#
# Functions:
#   .score_variance()         — build the score z_i = a_i * (y_i - ybar)^2 * n/(n-1)
#   .variance_cell_early()    — the NaN result of a cell with n < 2
#   .score_se_srs()           — the SRS SE of the score, for the design effect
#   .taylor_variance_cell()   — Taylor domain-estimation variance of variance
#   .replicate_variance_cell() — replicate-weight domain variance
#   .twophase_variance_cell() — two-phase domain variance
#   .nonprob_variance_cell()  — non-probability (SRS) domain variance
#   .variance_cell()          — dispatcher
#   .taylor_se_buffer()       — the block-wise Taylor SE buffer
#   .variance_cells()         — the compute step of get_variance()
#   .variance_row()           — one result row of get_variance()
#   .warn_variance_vars()     — the per-variable warnings

# ── .score_variance() ─────────────────────────────────────────────────────────
#
# Build the score vector z_i used by get_variance():
#     z_i = a_i * (y_i - ybar_d)^2 * n_d / (n_d - 1)
# where ybar_d and n_d are computed on the in-domain, non-NA-in-y, positive-
# weight subset.
#
# Out-of-domain / NA / non-positive-weight rows contribute z_i = 0. Returns
# the score vector along with the plug-in point estimate and sufficient
# statistics the dispatch branches need.
#
# @param y_col    Numeric vector of the focal variable (full length).
# @param w        Numeric vector of weights (full length).
# @param domain   Numeric 0/1 vector of "active" membership (full length).
# @return Named list:
#   score     — numeric(n_full): z_i with 0 on inactive rows.
#   v_hat     — plug-in variance estimate (scalar).
#   ybar      — plug-in domain mean of y (scalar, NaN if n_d = 0).
#   W         — sum(w * a) domain weight total (scalar).
#   n_d       — integer unweighted count of active rows.
#   active    — logical(n_full): TRUE for in-domain, non-NA-y, w > 0 rows.
#
# Notes:
#   - When n_d = 0L or W <= 0, returns v_hat = NaN, ybar = NaN, score all-zero.
#   - When n_d = 1L, n/(n-1) = Inf and (y - ybar)^2 = 0, so score contains NaN
#     (from 0 * Inf); v_hat = NaN. Caller is responsible for the
#     insufficient-n warning.
.score_variance <- function(y_col, w, domain) {
  n_full <- length(y_col)
  active <- (domain > 0) & !is.na(y_col) & (w > 0)
  n_d <- as.integer(sum(active))
  score <- numeric(n_full)

  if (n_d == 0L) {
    return(list(
      score = score,
      v_hat = NaN,
      ybar = NaN,
      W = 0,
      n_d = 0L,
      active = active
    ))
  }

  W <- sum(w[active])
  if (W <= 0) {
    return(list(
      score = score,
      v_hat = NaN,
      ybar = NaN,
      W = 0,
      n_d = n_d,
      active = active
    ))
  }

  ybar <- sum(w[active] * y_col[active]) / W

  if (n_d < 2L) {
    # n/(n-1) is undefined; point estimate is NaN, score is NaN for active
    # rows (caller emits surveycore_warning_variance_insufficient_n).
    score[active] <- NaN
    return(list(
      score = score,
      v_hat = NaN,
      ybar = ybar,
      W = W,
      n_d = n_d,
      active = active
    ))
  }

  kish <- n_d / (n_d - 1L)
  sq_dev <- (y_col[active] - ybar)^2
  # Snap squared deviations to exact 0 when they are numerically
  # indistinguishable from 0 (arises with constant variables where the
  # weighted mean has trailing floating-point noise).
  scale_sq <- (abs(ybar) + 1)^2
  sq_dev[sq_dev < scale_sq * .Machine$double.eps] <- 0
  score_active <- kish * sq_dev
  score[active] <- score_active

  v_hat <- sum(w[active] * score_active) / W

  list(
    score = score,
    v_hat = v_hat,
    ybar = ybar,
    W = W,
    n_d = n_d,
    active = active
  )
}


# ── .variance_cell_early() ────────────────────────────────────────────────────
#
# The result of a cell that stops before its variance step: no active row or
# no positive weight total (n = 0), or one active row (n = 1). Every
# estimate is NaN.
#
# @param sc  The .score_variance() list.
# @return The NaN result list, or NULL when the cell has n >= 2.
.variance_cell_early <- function(sc) {
  if (sc$n_d == 0L || !is.finite(sc$W) || sc$W <= 0) {
    return(list(
      variance = NaN,
      se = NaN,
      se_srs = NaN,
      n = 0L,
      n_weighted = 0
    ))
  }
  if (sc$n_d < 2L) {
    return(list(
      variance = NaN,
      se = NaN,
      se_srs = NaN,
      n = sc$n_d,
      n_weighted = sc$W
    ))
  }
  NULL
}


# ── .score_se_srs() ───────────────────────────────────────────────────────────
#
# SRS-equivalent SE for the design effect: the score taken as an ordinary
# variable under SRS sampling of size n_d. The cells call it only when
# n_d >= 2.
#
# @param score_active  The score on the active rows.
# @param n_d           The number of active rows.
.score_se_srs <- function(score_active, n_d) {
  score_mean <- mean(score_active)
  s2 <- sum((score_active - score_mean)^2) / (n_d - 1L)
  sqrt(s2 / n_d)
}


# ── .taylor_variance_cell() ───────────────────────────────────────────────────
#
# Taylor-linearization domain variance of variance. The point estimate is
# the weighted mean of the score z_i = a_i * (y_i - ybar)^2 * n/(n-1), and
# the variance of that estimate is the plugged-in weighted-mean influence
# function run through the stratified-clustered recursive variance engine.
#
# The cell does not run its own variance call. A cell that reaches the
# variance step returns its influence column in `infl` and se = NA_real_;
# get_variance() takes the SE from a stacked call (.taylor_cell_se()). A cell
# that returns early has no `infl` and keeps its NaN SE.
#
# @param design  A survey_taylor object.
# @param y_col   Character: column name.
# @param domain  Numeric 0/1 vector (full length).
# @param mats    The .build_cluster_matrices() list (ctx$mats). Not read
#                here; the caller passes it to .taylor_cell_se().
# @return Named list: variance, se, se_srs, n, n_weighted, and infl (an
#   unnamed numeric vector of length nrow(design@data)) when the cell
#   reaches the variance step.
.taylor_variance_cell <- function(
  design,
  y_col,
  domain,
  mats,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]
  y_all <- data[[y_col]]

  sc <- .score_variance(y_all, w, domain)
  early <- .variance_cell_early(sc)
  if (!is.null(early)) {
    return(early)
  }

  v_hat <- sc$v_hat
  W <- sc$W
  score <- sc$score
  active_num <- as.numeric(sc$active)

  # Influence function of the weighted mean of the score:
  #   u_i = w_i * a_i * (score_i - v_hat) / W   (out-of-domain rows = 0)
  u <- w * active_num * (score - v_hat) / W
  u <- .project_finite_influence(matrix(u, ncol = 1L), design, call = call)[,
    1L
  ]

  list(
    variance = v_hat,
    se = NA_real_,
    se_srs = .score_se_srs(score[sc$active], sc$n_d),
    n = sc$n_d,
    n_weighted = W,
    infl = unname(u)
  )
}


# ── .replicate_variance_cell() ────────────────────────────────────────────────
#
# Replicate-weight domain variance of variance. Recomputes V^{(r)} per
# replicate with per-replicate ybar^{(r)} and runs .svy_rep_var() on the
# replicate estimates.
#
# @param design   A survey_replicate object, or a survey_nonprob with
#                 replicate weights.
# @param y_col    Character: variable name.
# @param domain   Numeric 0/1 vector (full length).
# @param rep_mat  Numeric matrix of the replicate weights (ctx$rep_mat).
# @return Named list: variance, se, se_srs, n, n_weighted.
.replicate_variance_cell <- function(
  design,
  y_col,
  domain,
  rep_mat,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]
  y_all <- data[[y_col]]

  sc <- .score_variance(y_all, w, domain)
  early <- .variance_cell_early(sc)
  if (!is.null(early)) {
    return(early)
  }
  n_d <- sc$n_d

  v_hat <- sc$v_hat
  active <- sc$active

  # Per-replicate recomputation: use replicate weights to recompute ybar^{(r)}
  # and V^{(r)} on the same active rows (n is fixed across replicates).
  n_rep <- ncol(rep_mat)
  kish <- n_d / (n_d - 1L)

  # Restrict rows to active for efficiency; rep_mat rows correspond to data
  # rows, so subset by active directly.
  rep_active <- rep_mat[active, , drop = FALSE]
  y_active <- y_all[active]

  # Per-replicate W and ybar
  rep_W <- colSums(rep_active)
  rep_Y <- colSums(rep_active * y_active)
  rep_ybar <- ifelse(rep_W > 0, rep_Y / rep_W, NA_real_)

  # Per-replicate V: sum_i w_r[i] * (y_i - ybar_r)^2 * n/(n-1) / W_r.
  # Snap sq_dev to exact 0 when numerically indistinguishable from 0 to
  # avoid floating-point drift on constant variables.
  rep_v <- vapply(
    seq_len(n_rep),
    function(r) {
      Wr <- rep_W[[r]]
      if (!is.finite(Wr) || Wr <= 0) {
        return(NA_real_)
      }
      yb_r <- rep_ybar[[r]]
      sq_dev_r <- (y_active - yb_r)^2
      scale_sq_r <- (abs(yb_r) + 1)^2
      sq_dev_r[sq_dev_r < scale_sq_r * .Machine$double.eps] <- 0
      num <- sum(rep_active[, r] * sq_dev_r) * kish
      num / Wr
    },
    numeric(1L)
  )

  if (.nonprob_rep_all_na(design, rep_v)) {
    return(list(
      variance = NA_real_,
      se = NA_real_,
      se_srs = NA_real_,
      n = n_d,
      n_weighted = sc$W
    ))
  }

  list(
    variance = v_hat,
    se = .design_rep_se(design, rep_v, v_hat, call = call),
    se_srs = .score_se_srs(sc$score[active], n_d),
    n = n_d,
    n_weighted = sc$W
  )
}


# ── .twophase_variance_cell() ─────────────────────────────────────────────────
#
# Two-phase domain variance of variance. Builds the score z_i on the Phase 2
# rows (using the calibrated weights w_full / pi2_full) and runs the score's
# weighted-mean influence function through .twophasevar().
#
# Rows that are Phase 1 only (subset = FALSE) contribute zero influence: they
# are excluded from `n`, the weighted mean of the score, and the influence
# vector. This matches .twophase_mean_cell()'s treatment of the mean.
#
# @param design  A survey_twophase object.
# @param y_col   Character: variable name.
# @param domain  Numeric 0/1 vector (full length).
# @return Named list: variance, se, se_srs, n, n_weighted.
.twophase_variance_cell <- function(
  design,
  y_col,
  domain,
  call = rlang::caller_env()
) {
  data <- design@data
  subset <- data[[design@variables$subset]] # logical, full length
  cal_wt_full <- .twophase_cal_weights(design, subset)

  # Restrict to Phase 2 rows
  dom_ph2 <- domain[subset]
  cal_ph2 <- cal_wt_full[subset]
  y_ph2 <- data[[y_col]][subset]

  sc <- .score_variance(y_ph2, cal_ph2, dom_ph2)
  early <- .variance_cell_early(sc)
  if (!is.null(early)) {
    return(early)
  }

  v_hat <- sc$v_hat
  W <- sc$W
  score_ph2 <- sc$score
  active_num_ph2 <- as.numeric(sc$active)

  # Influence of the weighted mean of the score on Phase 2 rows:
  #   u_i = cal_wt_i * active_i * (score_i - v_hat) / W
  # Embed in the full-length vector with 0 on Phase 1-only rows.
  infl_ph2 <- cal_ph2 * active_num_ph2 * (score_ph2 - v_hat) / W
  n_total <- nrow(data)
  influence <- numeric(n_total)
  ph2_idx <- which(subset)
  influence[ph2_idx] <- infl_ph2

  # NA outcomes leave the design as in survey's na.rm = TRUE (issue #485)
  dropped <- is.na(data[[y_col]])

  list(
    variance = v_hat,
    se = .twophase_scalar_se(influence, design, dropped, call = call),
    se_srs = .score_se_srs(score_ph2[sc$active], sc$n_d),
    n = sc$n_d,
    n_weighted = W
  )
}


# ── .nonprob_variance_cell() ──────────────────────────────────────────────────
#
# Non-probability (calibrated) domain variance of variance. Uses the HT
# Taylor linearization of the weighted mean of the score, matching
# survey::svydesign(ids=~1)'s treatment of svyvar():
#   z_i = a_i * (y_i - ybar_d)^2 * n/(n-1)
#   Var(V_hat) = n/(n-1) * sum(w_i^2 * (z_i - V_hat)^2) / W^2
# where W = sum(w_i * a_i) and the sum runs over active rows.
#
# Zero-weight rows are excluded from the reported `n`, the weighted mean, and
# the sum (via .score_variance()'s active-mask which requires w > 0). The
# n/(n-1) factor takes n from every row of the design (issue #437).
#
# @param design  A survey_nonprob object.
# @param y_col   Character: variable name.
# @param domain  Numeric 0/1 vector (full length).
# @return Named list: variance, se, se_srs, n, n_weighted.
.nonprob_variance_cell <- function(design, y_col, domain) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]
  y_all <- data[[y_col]]

  sc <- .score_variance(y_all, w, domain)
  early <- .variance_cell_early(sc)
  if (!is.null(early)) {
    return(early)
  }

  v_hat <- sc$v_hat
  W <- sc$W
  active <- sc$active
  w_sub <- w[active]
  score_sub <- sc$score[active]

  # HT Taylor linearization of the weighted mean:
  #   Var(V_hat) = n/(n-1) * sum(w_i^2 * (z_i - V_hat)^2) / W^2
  # n is the FULL sample size, not the domain count (issue #437), as in
  # survey::svyvar() on a subset design and .calibrated_mean_cell().
  n_full <- nrow(data)
  var_vhat <- (n_full / (n_full - 1L)) *
    sum(w_sub^2 * (score_sub - v_hat)^2) /
    W^2
  se <- sqrt(max(0, var_vhat))

  list(
    variance = v_hat,
    se = se,
    se_srs = .score_se_srs(score_sub, sc$n_d),
    n = sc$n_d,
    n_weighted = W
  )
}


# ── .variance_cell() ──────────────────────────────────────────────────────────
#
# Dispatch to the correct per-cell variance estimator by design class.
# Supports survey_taylor, survey_replicate, survey_twophase, and
# survey_nonprob.
#
# @param design  Any survey design object.
# @param y_col   Character: variable name.
# @param domain  Numeric 0/1 vector (full length).
# @param ctx     The call context from .cell_context(). ctx$mats goes to the
#                Taylor cell, ctx$rep_mat to the replicate cell; the
#                two-phase and nonprob SRS cells take neither.
# @return Named list: variance, se, se_srs, n, n_weighted, and infl from a
#   Taylor cell that reaches the variance step.
.variance_cell <- function(
  design,
  y_col,
  domain,
  ctx,
  call = rlang::caller_env()
) {
  if (S7::S7_inherits(design, survey_taylor)) {
    .taylor_variance_cell(design, y_col, domain, ctx$mats, call = call)
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .replicate_variance_cell(design, y_col, domain, ctx$rep_mat, call = call)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    .twophase_variance_cell(design, y_col, domain, call = call)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      .replicate_variance_cell(design, y_col, domain, ctx$rep_mat, call = call)
    } else {
      .warn_nonprob_srs_fallback()
      .nonprob_variance_cell(design, y_col, domain)
    }
  } else {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Unsupported design class {.cls {class(design)[[1L]]}} ",
          "in {.fn get_variance}."
        )
      ),
      call = call,
      class = "surveycore_error_unsupported_class"
    )
  }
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


# ── .variance_cells() ─────────────────────────────────────────────────────────
#
# The compute step of get_variance() for .run_cells(): one result row per
# variable and cell, variable by variable. Conditions come in this order:
# what each cell raises, the Taylor SE flushes, then the all-NA and
# one-observation warnings, once per variable.
#
# @param cells        The .group_cells_or_all() list.
# @param design       The survey design.
# @param var_names    Character: the focal variables.
# @param x_meta_list  Named list of .extract_var_meta() results.
# @param na.rm        Logical.
# @param na_handling  "pairwise" or "listwise".
# @param label_vars   Logical: use the variable label in the name column.
# @param call         The get_variance() frame.
# @return Named list for .run_cells(): name, variance, se, se_srs, n,
#   n_weighted, cell, small_ns.
.variance_cells <- function(
  cells,
  design,
  var_names,
  x_meta_list,
  # nolint next: object_name_linter.
  na.rm,
  na_handling,
  label_vars,
  call = rlang::caller_env()
) {
  # Rows with no NA in any selected variable, for na_handling = "listwise"
  # with na.rm = TRUE; NULL otherwise.
  listwise_nonna <- if (identical(na_handling, "listwise") && isTRUE(na.rm)) {
    !Reduce(`|`, lapply(var_names, function(vn) is.na(design@data[[vn]])))
  }

  ctx <- .cell_context(design)
  buf <- .taylor_se_buffer(ctx, call)
  n_rows <- 0L
  all_na_vars <- character(0)
  insuff_n_vars <- character(0)

  loop <- NULL
  for (vn in var_names) {
    vn_display <- if (
      label_vars && !is.null(x_meta_list[[vn]]$variable_label)
    ) {
      x_meta_list[[vn]]$variable_label
    } else {
      vn
    }

    loop <- .cell_loop(
      cells,
      function(mask) {
        cell <- .variance_row(
          design,
          vn,
          mask,
          ctx,
          na.rm,
          listwise_nonna,
          call
        )
        # All-NA in the active domain: active rows exist but n is 0.
        if (isTRUE(na.rm) && cell$n == 0L && sum(mask) > 0L) {
          all_na_vars <<- c(all_na_vars, vn)
        } else if (isTRUE(na.rm) && cell$n == 1L) {
          insuff_n_vars <<- c(insuff_n_vars, vn)
        }

        n_rows <<- n_rows + 1L
        if (!is.null(cell$infl)) {
          buf$push(cell$infl, n_rows, cell$override)
        }
        cell$infl <- NULL
        cell$override <- NULL
        list(rows = list(c(list(name = vn_display), cell)), check_n = cell$n)
      },
      acc = loop
    )
  }

  se <- .cell_col(loop, "se", numeric(0))
  flushed <- buf$finish()
  se[flushed$at] <- flushed$se
  .warn_variance_vars(all_na_vars, insuff_n_vars)

  list(
    name = .cell_col(loop, "name", character(0)),
    variance = .cell_col(loop, "variance", numeric(0)),
    se = se,
    se_srs = .cell_col(loop, "se_srs", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0)),
    cell = loop$cell,
    small_ns = loop$small_ns
  )
}


# ── .variance_row() ───────────────────────────────────────────────────────────
#
# One result row of get_variance(): the .variance_cell() of variable `vn` on
# the cell's rows. With na.rm = FALSE, n is the size of the active domain
# (pre-NA filter), not the complete-case count, and every estimate is NaN
# when the variable has an NA in the cell.
#
# @param mask            Logical: the cell's rows.
# @param listwise_nonna  Logical, the rows with no NA in any selected
#                        variable, or NULL for pairwise handling.
# @return The .variance_cell() list plus override (TRUE when the NaN rule
#   applied), and infl from a Taylor cell that reaches its variance step.
.variance_row <- function(
  design,
  vn,
  mask,
  ctx,
  # nolint next: object_name_linter.
  na.rm,
  listwise_nonna,
  call
) {
  x_col <- design@data[[vn]]
  domain_vec <- if (!isTRUE(na.rm)) {
    as.numeric(mask)
  } else if (!is.null(listwise_nonna)) {
    as.numeric(mask & listwise_nonna)
  } else {
    as.numeric(mask & !is.na(x_col))
  }
  cell <- .variance_cell(design, vn, domain_vec, ctx, call = call)

  cell$override <- FALSE
  if (!isTRUE(na.rm)) {
    cell$n <- as.integer(sum(mask))
    if (any(is.na(x_col[mask]))) {
      cell$override <- TRUE
      cell$variance <- NaN
      cell$se <- NaN
      cell$se_srs <- NaN
    }
  }
  cell
}


# ── .warn_variance_vars() ─────────────────────────────────────────────────────
#
# The per-variable warnings of get_variance(), once per variable: all values
# NA in the active domain, then one non-NA observation.
.warn_variance_vars <- function(all_na_vars, insuff_n_vars) {
  for (vn in unique(all_na_vars)) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "All values of {.field {vn}} are {.code NA} in the active domain. ",
          "Returning {.code NaN} with {.code n = 0}."
        )
      ),
      class = "surveycore_warning_variance_all_na"
    )
  }
  for (vn in unique(insuff_n_vars)) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{.field {vn}} has 1 non-{.code NA} observation in the active ",
          "domain; variance requires at least 2. Returning {.code NaN}."
        )
      ),
      class = "surveycore_warning_variance_insufficient_n"
    )
  }
  invisible(NULL)
}
