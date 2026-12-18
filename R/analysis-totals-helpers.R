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

# ── .expand_level_indicators() ────────────────────────────────────────────────
#
# Step 5b of get_totals(): the levels of a categorical x, each with one 0/1
# indicator. A level total is the total of its indicator (matches
# survey::svytotal() on a factor). This step raises the conditions and finds
# the levels; .add_level_columns() writes the indicators to temporary
# columns for the per-cell path, so every design class reuses the numeric
# .total_cell() path unchanged. The cell engine reads the levels from x
# itself and writes no column.
#
# Aborts with surveycore_error_all_na when every domain value is NA under
# na.rm = FALSE; warns with surveycore_warning_all_na_totals when na.rm = TRUE
# leaves no level.
#
# @return Named list: levels (the .get_levels() levels), cols (the indicator
#   column names), vl_map (the .value_label_map() map).
.expand_level_indicators <- function(
  design,
  x_name,
  x_col,
  x_meta,
  domain_mask,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  x_domain <- x_col[domain_mask]
  if (!na.rm && all(is.na(x_domain))) {
    cli::cli_abort(
      c(
        "x" = "All values of {.field {x_name}} are {.code NA}.",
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
    cli::cli_warn(
      c(
        "!" = paste0(
          "All values of {.field {x_name}} are {.code NA} with ",
          "{.arg na.rm = TRUE}. Returning 0 rows."
        )
      ),
      class = "surveycore_warning_all_na_totals"
    )
  }
  vl_map <- .value_label_map(x_meta$value_labels, x_col)
  ind_cols <- paste0("..surveycore_level_", seq_along(x_levels), "..")
  list(levels = x_levels, cols = ind_cols, vl_map = vl_map)
}

# The per-cell path's half of step 5b: write one 0/1 indicator column per
# level of `ind` (the .expand_level_indicators() list) to design@data.
.add_level_columns <- function(design, x_col, ind) {
  ind_data <- design@data
  for (li in seq_along(ind$levels)) {
    lvl <- ind$levels[[li]]
    ind_data[[ind$cols[[li]]]] <- if (is.na(lvl)) {
      as.numeric(is.na(x_col))
    } else {
      as.numeric(!is.na(x_col) & x_col == lvl)
    }
  }
  design@data <- ind_data
  design
}

# ── .total_cells() ────────────────────────────────────────────────────────────
#
# The cell step of get_totals(), the `compute` of .run_cells(): one total
# per cell (per cell and level for a categorical x). A categorical x first
# goes through step 5b (.expand_level_indicators()), which raises its
# conditions. Then the cell engine (.cell_engine_setup() in
# analysis-helpers.R) computes every cell in one pass when it covers the
# call; otherwise .total_cells_by_cell() runs one cell at a time.
#
# @param cells   The .group_cells_or_all() list.
# @param design  A survey design object.
# @param x_name  Character(1), or NULL for the population size.
# @param x_col   Its column, or NULL.
# @param x_meta  The .extract_var_meta() list of x, or NULL.
# @param na.rm, label_values  As in get_totals().
# @param call    The get_totals() frame, for errors.
# @return Named list: cell, small_ns; focal (the level display of each row;
#   categorical x only), total, se, se_srs, n, n_weighted, joint, and v (the
#   vcov matrix; NULL on the per-cell path off the Taylor route).
.total_cells <- function(
  cells,
  design,
  x_name,
  x_col,
  x_meta,
  # nolint next: object_name_linter.
  na.rm,
  label_values,
  call = rlang::caller_env()
) {
  ind <- NULL
  if (!is.null(x_name) && !is.numeric(x_col)) {
    ind <- .expand_level_indicators(
      design,
      x_name,
      x_col,
      x_meta,
      cells$domain_mask,
      na.rm,
      call = call
    )
  }
  keep <- if (!is.null(x_name)) !is.na(x_col)
  # A categorical x with no level gives no row; the per-cell path builds the
  # empty columns.
  no_level <- !is.null(ind) && length(ind$levels) == 0L
  eng <- if (!no_level) .cell_engine_setup(design, cells, keep, na.rm)
  out <- if (!is.null(eng)) {
    .total_cells_engine(
      eng,
      x_col,
      ind,
      label_values,
      cells$min_cell_n,
      call = call
    )
  }
  out %||%
    .total_cells_by_cell(
      cells,
      design,
      x_name,
      x_col,
      ind,
      na.rm,
      label_values,
      call = call
    )
}

# ── .total_cells_engine() ─────────────────────────────────────────────────────
#
# Every cell's total on the cell engine. Numeric x: one total per cell, the
# influence value w * x. No x: the population size, x = 1. Categorical x:
# one total per cell and level, the influence value w * indicator; the rows
# come cell by cell, levels in .get_levels() order. Returns NULL, before any
# condition, when a value or an influence value is not finite.
#
# @param eng         The .cell_engine_setup() list.
# @param x_col       The column (full length), or NULL.
# @param ind         The .expand_level_indicators() list, or NULL.
# @param label_values, min_cell_n  As in get_totals().
# @return NULL, or the .total_cells() list. As on the per-cell path, a cell
#   with no rows or a weight total that is not positive gets an NA total, n
#   0 and n_weighted 0; a level row's n counts the rows at that level and
#   its n_weighted is its total; the population size has no n.
.total_cells_engine <- function(
  eng,
  x_col,
  ind,
  label_values,
  min_cell_n,
  call = rlang::caller_env()
) {
  n_cells <- eng$n_cells
  g <- eng$g
  if (!is.null(ind)) {
    k <- length(ind$levels)
    lvl <- match(x_col[eng$rows], ind$levels)
    y <- outer(lvl, seq_len(k), `==`) * 1
  } else {
    k <- 1L
    y <- if (is.null(x_col)) rep(1, length(g)) else as.double(x_col[eng$rows])
    y <- matrix(y, ncol = 1L)
  }
  if (!all(is.finite(y))) {
    return(NULL)
  }
  # One output row per (cell, column), cell by cell
  live <- rep(eng$live, each = k)
  est <- as.vector(t(.cell_engine_sums(eng$w * y, g, n_cells)))
  if (eng$route == "taylor") {
    infl <- eng$w * y
    if (!all(is.finite(infl))) {
      return(NULL)
    }
    var <- .cell_engine_taylor_se(
      eng,
      .cell_engine_psu_totals(eng, infl),
      live,
      call = call
    )
  } else if (is.null(ind)) {
    theta <- .cell_engine_rep_sums(eng, y)[[1L]]
    var <- .cell_engine_rep_se(eng, theta, est, live, call = call)
  } else {
    # Indicators: the sum of the replicate weights by (cell, level)
    theta <- .cell_engine_rep_sums(
      eng,
      ones = TRUE,
      key = (g - 1L) * k + lvl,
      n_keys = n_cells * k
    )[[1L]]
    var <- .cell_engine_rep_se(eng, theta, est, live, call = call)
  }
  w_sum <- rep(eng$w_sum, each = k)
  srs <- as.vector(t(.cell_engine_srs_var(eng, y)))
  out <- list(
    cell = rep(seq_len(n_cells), each = k),
    small_ns = integer(0),
    focal = character(0),
    total = ifelse(live, est, NA_real_),
    se = var$se,
    se_srs = ifelse(live, w_sum * sqrt(srs), NA_real_),
    n = integer(0),
    n_weighted = ifelse(live, w_sum, 0),
    joint = NULL,
    v = var$v
  )
  if (!is.null(ind)) {
    out$n <- as.vector(t(.cell_engine_sums(y, g, n_cells)))
    out$n <- as.integer(out$n)
    out$n_weighted <- ifelse(live, est, 0)
    out$focal <- vapply(
      ind$levels,
      .level_display,
      character(1L),
      vl_map = ind$vl_map,
      label_values = label_values,
      USE.NAMES = FALSE
    )[rep(seq_len(k), n_cells)]
  } else if (!is.null(x_col)) {
    out$n <- ifelse(eng$live, eng$n_g, 0L)
  }
  if (!is.null(x_col)) {
    out$small_ns <- .cell_engine_small(out$n, min_cell_n)
  }
  out
}

# ── .total_cells_by_cell() ────────────────────────────────────────────────────
#
# The per-cell path of .total_cells(): one total per cell (per cell and
# level), then the Taylor SE step. Taylor cells skip their own variance
# call; the SE step fills their SE from one stacked .svy_recvar() call over
# every live cell, which also gives the .vcov matrix. The SE step runs
# before any post-loop condition, so a lonely-PSU abort fires there.
#
# @param ind  The .expand_level_indicators() list (categorical x), or NULL.
# @return Named list: cell, small_ns (from .cell_loop()); focal, total, se,
#   se_srs, n, n_weighted, joint, and v (the .taylor_se_step() matrix, or
#   NULL).
.total_cells_by_cell <- function(
  cells,
  design,
  x_name,
  x_col,
  ind,
  # nolint next: object_name_linter.
  na.rm,
  label_values,
  call = rlang::caller_env()
) {
  no_variable <- is.null(x_name)
  is_categorical <- !is.null(ind)
  if (is_categorical) {
    design <- .add_level_columns(design, x_col, ind)
    x_levels <- ind$levels
    ind_cols <- ind$cols
  } else {
    # One pass per group combination, totalling x itself (or the weights)
    x_levels <- list(NULL)
    ind_cols <- list(x_name)
  }

  # Work shared by every cell, done once per call: the cluster matrices
  # (Taylor) and the replicate matrix (replicate). Built after step 5b; the
  # indicator columns are not design columns, so both are the same either
  # way.
  ctx <- .cell_context(design)

  loop <- .cell_loop(cells, function(mask) {
    if (no_variable) {
      # Population size: domain includes all in-mask rows (no NA filtering)
      domain <- as.numeric(mask)
    } else {
      domain <- .mean_domain_vec(mask, x_col, na.rm)
    }
    rows <- vector("list", length(x_levels))
    check_n <- NULL
    for (li in seq_along(x_levels)) {
      cell <- .total_cell(
        design,
        ind_cols[[li]],
        domain,
        mats = ctx$mats,
        compute_se = FALSE,
        rep_mat = ctx$rep_mat,
        call = call
      )
      if (is_categorical) {
        # A level's n and n_weighted count the rows at that level, as in
        # get_freqs(), not the rows of the whole group
        cell$n <- as.integer(sum(domain * design@data[[ind_cols[[li]]]]))
        cell$n_weighted <- if (is.na(cell$total)) 0 else cell$total
        cell$focal <- .level_display(x_levels[[li]], ind$vl_map, label_values)
      }
      if (!no_variable) {
        check_n <- c(check_n, cell$n)
      }
      rows[[li]] <- cell
    }
    list(rows = rows, check_n = check_n)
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
    focal = .cell_col(loop, "focal", character(0)),
    total = .cell_col(loop, "total", numeric(0)),
    se = se_step$se,
    se_srs = .cell_col(loop, "se_srs", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0)),
    joint = joint,
    v = se_step$v
  )
}
