# R/analysis-ratios-helpers.R
#
# Internal helpers for get_ratios().
#
# Functions:
#   .replicate_ratio_cell() — per-replicate ratio variance
#   .delta_ratio_cell()     — delta-method ratio variance (all other classes)

# ── .replicate_ratio_cell() ───────────────────────────────────────────────────
#
# Compute ratio SE for replicate-weight designs by computing the ratio
# directly for each replicate weight set and using .svy_rep_var().
# Matches survey::svyratio() output exactly for BRR, JK, and bootstrap designs.
#
# @param design     A survey_replicate object.
# @param y_vec      Numeric vector (full length): numerator values.
# @param x_vec      Numeric vector (full length): denominator values.
# @param domain     Numeric 0/1 vector (full length): in-domain indicator.
# @param ratio_est  Numeric scalar: full-sample ratio estimate.
# @param total_x    Numeric scalar: full-sample denominator weighted total.
# @param rep_mat    The replicate weight matrix (ctx$rep_mat).
# @return Named list: se, se_srs, n_weighted, joint (see .joint_vcov()).
#' @noRd
.replicate_ratio_cell <- function(
  design,
  y_vec,
  x_vec,
  domain,
  ratio_est,
  total_x,
  rep_mat,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]

  n_d <- as.integer(sum(domain))
  N_d <- sum(w * domain)

  # Defensive: get_ratios() never calls this for an empty or zero-weight
  # domain. An empty domain gives an NA denominator total, which get_ratios()
  # skips before the SE dispatch; a zero-weight domain gives a zero total,
  # which raises surveycore_error_ratio_zero_denominator first.
  # nocov start
  if (n_d == 0L || N_d <= 0) {
    return(list(
      se = NA_real_,
      se_srs = NA_real_,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }
  # nocov end

  y_safe <- ifelse(domain > 0, y_vec, 0)
  x_safe <- ifelse(domain > 0, x_vec, 0)

  # Per-replicate ratios: ratio_r = total_y_r / total_x_r
  rep_T_y <- as.numeric((y_safe * domain) %*% rep_mat)
  rep_T_x <- as.numeric((x_safe * domain) %*% rep_mat)
  rep_ratio <- ifelse(abs(rep_T_x) > 0, rep_T_y / rep_T_x, NA_real_)

  n_rep <- ncol(rep_mat)
  v <- .svy_rep_var(
    rep_ratio,
    scale = vars$scale,
    rscales = if (!is.null(vars$rscales)) vars$rscales else rep(1L, n_rep),
    mse = isTRUE(vars$mse),
    coef = ratio_est,
    call = call
  )

  se <- sqrt(max(0, v))

  # SRS-equivalent SE for deff: the SRS SE of the total of the linearized
  # variable z = y - ratio * x, over |total_x|, as survey::svyratio(deff =
  # "replace") computes it. survey counts every row of a replicate design in
  # n. The deff numerator here is the ratio's own replicate variance (se
  # above). survey's svyratio.svyrep.design() uses the replicate variance of
  # the total of z instead, so the two deff values differ by the ratio's
  # non-linearity across replicates: 1.3% on the BRR test frame (#448).
  z_dom <- (y_safe - ratio_est * x_safe)[domain > 0]
  srs_var <- .srs_mean_var(z_dom, w[domain > 0], n = n_d)

  list(
    se = se,
    se_srs = N_d * sqrt(srs_var) / abs(total_x),
    n_weighted = N_d,
    joint = .joint_rep(rep_ratio, ratio_est)
  )
}


# ── .delta_ratio_cell() ───────────────────────────────────────────────────────
#
# Compute ratio SE via the delta method (linearization) for Taylor,
# SRS, calibrated, and twophase designs. Injects the linearized variable
# z_i = y_i - ratio * x_i into design@data and delegates SE computation
# to .total_cell(), then divides by |total_x|. With compute_se = FALSE (the
# Taylor route) the z total skips its own variance call, and get_ratios()
# takes the SE from the returned influence column after the cell loop.
#
# @param design     A survey design object (not survey_replicate).
# @param y_vec      Numeric vector (full length): numerator values.
# @param x_vec      Numeric vector (full length): denominator values.
# @param domain     Numeric 0/1 vector (full length): in-domain indicator.
# @param ratio_est  Numeric scalar: full-sample ratio estimate.
# @param total_x    Numeric scalar: full-sample denominator weighted total.
# @param tmp_col    Character(1): temp column name for the linearized variable.
# @param mats       Taylor route: ctx$mats. Other routes: NULL (.total_cell()
#                   passes it to the Taylor cell only).
# @param compute_se TRUE runs the z total's own variance call (nonprob SRS
#                   and two-phase routes). FALSE skips it (Taylor route).
# @return Named list: se, se_srs, n_weighted, joint (see .joint_vcov()), and
#   infl. The ratio's linearization is z / total_x, so the joint element of
#   z's total is divided by total_x (signed: the SE takes abs(), a
#   covariance needs the sign).
#   - compute_se = TRUE: se is the cell's SE, joint$value is the scaled
#     column, and infl is NULL.
#   - compute_se = FALSE: se is NA_real_, infl is the unscaled z influence
#     column after projection, and joint$value is NULL. get_ratios() fills
#     joint$value with infl / total_x in its SE step.
#' @noRd
.delta_ratio_cell <- function(
  design,
  y_vec,
  x_vec,
  domain,
  ratio_est,
  total_x,
  tmp_col,
  mats,
  compute_se,
  call = rlang::caller_env()
) {
  y_safe <- ifelse(domain > 0, y_vec, 0)
  x_safe <- ifelse(domain > 0, x_vec, 0)

  # Linearized variable: z_i = y_i - ratio * x_i  (0 outside domain)
  z_lin <- domain * (y_safe - ratio_est * x_safe)

  # On a two-phase design a row with an NA in y or x leaves the design, as in
  # survey's na.rm = TRUE; .twophase_total_cell() reads the NA (issue #485)
  if (S7::S7_inherits(design, survey_twophase)) {
    z_lin[is.na(y_vec) | is.na(x_vec)] <- NA
  }

  design@data[[tmp_col]] <- z_lin
  cell_z <- .total_cell(
    design,
    tmp_col,
    domain,
    mats = mats,
    compute_se = compute_se,
    call = call
  )

  se <- cell_z$se / abs(total_x)
  se_srs <- cell_z$se_srs / abs(total_x)

  joint <- cell_z$joint
  infl <- NULL
  if (!is.null(joint)) {
    if (compute_se) {
      joint$value <- joint$value / total_x
    } else {
      # Keep one column per cell: the unscaled one, until the SE step
      infl <- joint$value
      joint["value"] <- list(NULL)
    }
    joint$est <- joint$est / total_x
  }

  list(
    se = se,
    se_srs = se_srs,
    n_weighted = cell_z$n_weighted,
    joint = joint,
    infl = infl
  )
}

# ── .ratio_cells() ────────────────────────────────────────────────────────────
#
# The cell step of get_ratios(), the `compute` of .run_cells(). The cell
# engine (.cell_engine_setup() in analysis-helpers.R) computes every cell in
# one pass when it covers the call; otherwise .ratio_cells_by_cell() runs
# one cell at a time.
#
# @param cells       The .group_cells_or_all() list.
# @param design      A survey design object.
# @param num_name, denom_name  Character(1). The two variables.
# @param y_col, x_col  Their columns.
# @param na.rm       Logical.
# @param call        The get_ratios() frame, for errors.
# @return Named list: cell, small_ns; ratio, se, se_srs, n, n_weighted,
#   joint, and v (the vcov matrix; NULL on the per-cell path off the Taylor
#   route).
.ratio_cells <- function(
  cells,
  design,
  num_name,
  denom_name,
  y_col,
  x_col,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  eng <- .cell_engine_setup(design, cells, !is.na(y_col) & !is.na(x_col), na.rm)
  out <- if (!is.null(eng)) {
    .ratio_cells_engine(eng, y_col, x_col, cells$min_cell_n, call = call)
  }
  out %||%
    .ratio_cells_by_cell(
      cells,
      design,
      num_name,
      denom_name,
      y_col,
      x_col,
      na.rm,
      call = call
    )
}

# ── .ratio_cells_engine() ─────────────────────────────────────────────────────
#
# Every cell's ratio on the cell engine. Taylor: the influence value of a
# row is w * (y - ratio * x) / total_x in its cell. Replicate: the ratio of
# the replicate totals, NA where the denominator total is 0.
#
# Returns NULL, before any condition, when a value or an influence value is
# not finite, or when a cell's denominator total is zero: the per-cell path
# then raises surveycore_error_ratio_zero_denominator in its own order
# (after the cell's lonely-PSU checks on the Taylor route).
#
# @param eng         The .cell_engine_setup() list.
# @param y_col, x_col  The numerator and denominator columns (full length).
# @param min_cell_n  The small-cell threshold.
# @return NULL, or the .ratio_cells() list. A cell with no rows or a weight
#   total that is not positive gets NA estimates and an NA n_weighted; its n
#   still counts its rows, as on the per-cell path.
.ratio_cells_engine <- function(
  eng,
  y_col,
  x_col,
  min_cell_n,
  call = rlang::caller_env()
) {
  y <- as.double(y_col[eng$rows])
  x <- as.double(x_col[eng$rows])
  if (!all(is.finite(y)) || !all(is.finite(x))) {
    return(NULL)
  }
  g <- eng$g
  live <- eng$live
  sums <- .cell_engine_sums(cbind(eng$w * y, eng$w * x), g, eng$n_cells)
  total_y <- sums[, 1L]
  total_x <- sums[, 2L]
  if (any(live & total_x == 0)) {
    return(NULL)
  }
  ratio <- total_y / total_x
  z <- y - ratio[g] * x
  if (eng$route == "taylor") {
    infl <- eng$w * z / total_x[g]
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
    tot <- .cell_engine_rep_sums(eng, cbind(y, x))
    theta <- tot[[1L]] / tot[[2L]]
    theta[!(abs(tot[[2L]]) > 0)] <- NA_real_
    var <- .cell_engine_rep_se(eng, theta, ratio, live, call = call)
  }
  srs <- .cell_engine_srs_var(eng, ifelse(live[g], z, 0))[, 1L]
  list(
    cell = seq_len(eng$n_cells),
    small_ns = .cell_engine_small(eng$n_g, min_cell_n),
    ratio = ifelse(live, ratio, NA_real_),
    se_srs = ifelse(live, eng$w_sum * sqrt(srs) / abs(total_x), NA_real_),
    n = eng$n_g,
    n_weighted = ifelse(live, eng$w_sum, NA_real_),
    se = var$se,
    joint = NULL,
    v = var$v
  )
}

# ── .ratio_cells_by_cell() ────────────────────────────────────────────────────
#
# The per-cell path of .ratio_cells(): one ratio per cell, then the Taylor
# SE step.
#
# In each cell the denominator total comes first, with its own variance
# call: on the Taylor route the lonely-PSU aborts fire there, before the
# zero-denominator abort. A cell with an NA denominator total (an empty
# cell, or NAs under na.rm = FALSE) gives an NA row.
#
# Taylor SE step: the live cells' unscaled z columns go to
# .taylor_cell_se() in blocks of at most TAYLOR_SE_BLOCK, and each SE is
# divided by |total_x|. Each block then writes the scaled column z / total_x
# to joint$value and drops the unscaled one, so a cell holds one column at a
# time. infl[j] <- list(NULL) keeps the positions; infl[[j]] <- NULL would
# delete the element and shift every later cell. The .vcov matrix comes from
# one stacked call over the scaled columns. Runs before any post-loop
# condition.
#
# @param cells       The .group_cells_or_all() list.
# @param design      A survey design object.
# @param num_name, denom_name  Character(1). The two variables.
# @param y_col, x_col  Their columns.
# @param na.rm       Logical.
# @param call        The get_ratios() frame, for errors.
# @return Named list: cell, small_ns (from .cell_loop()); ratio, se, se_srs,
#   n, n_weighted, joint, and v (the Taylor .joint_vcov() matrix, or NULL).
.ratio_cells_by_cell <- function(
  cells,
  design,
  num_name,
  denom_name,
  y_col,
  x_col,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  tmp_col <- "..surveycore_ratio_lin.."

  # Work shared by every cell, done once per call: the cluster matrices
  # (Taylor) and the replicate matrix (replicate, also survey_nonprob with
  # repweights). ctx$replicate selects the replicate SE dispatch below.
  ctx <- .cell_context(design)

  loop <- .cell_loop(cells, function(mask) {
    # n: count of rows where BOTH numerator AND denominator are non-NA
    na_either <- is.na(y_col) | is.na(x_col)
    n_cell <- as.integer(sum(mask & !na_either))

    # Build 0/1 domain vector based on na.rm setting
    if (na.rm) {
      domain_vec <- as.numeric(mask & !na_either)
    } else {
      domain_vec <- as.numeric(mask)
    }

    # Compute denominator total (for zero check + ratio point estimate).
    # Calls 1 and 2 keep their own variance call: on the Taylor route the
    # lonely-PSU aborts fire in call 1, before the zero-denominator check.
    cell_x <- .total_cell(
      design,
      denom_name,
      domain_vec,
      mats = ctx$mats,
      compute_se = TRUE,
      rep_mat = ctx$rep_mat,
      call = call
    )
    total_x <- cell_x$total

    # All denominator values zero → error
    if (!is.na(total_x) && total_x == 0 && n_cell > 0L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "All values of the denominator ({.field {denom_name}}) are zero. ",
            "Cannot compute ratio."
          ),
          "i" = paste0(
            "Provide a denominator variable with at least ",
            "one non-zero value."
          )
        ),
        call = call,
        class = "surveycore_error_ratio_zero_denominator"
      )
    }

    # Empty cell or NA propagation (na.rm = FALSE with NAs present)
    if (is.na(total_x)) {
      row <- list(
        ratio = NA_real_,
        se = NA_real_,
        se_srs = NA_real_,
        n = n_cell,
        n_weighted = NA_real_,
        joint = .joint_na(),
        infl = NULL,
        total_x = NA_real_
      )
      return(list(rows = list(row), check_n = n_cell))
    }

    # Compute numerator total and ratio estimate
    cell_y <- .total_cell(
      design,
      num_name,
      domain_vec,
      mats = ctx$mats,
      compute_se = TRUE,
      rep_mat = ctx$rep_mat,
      call = call
    )
    total_y <- cell_y$total
    ratio_est <- total_y / total_x

    # SE dispatch: replicate uses direct per-replicate ratios;
    # all other classes use the delta method via .total_cell(). On the
    # Taylor route the cell skips its own variance call; the SE step below
    # fills its SE. Nonprob SRS and two-phase keep the per-cell SE.
    if (ctx$replicate) {
      se_result <- .replicate_ratio_cell(
        design,
        y_col,
        x_col,
        domain_vec,
        ratio_est,
        total_x,
        rep_mat = ctx$rep_mat,
        call = call
      )
    } else {
      se_result <- .delta_ratio_cell(
        design,
        y_col,
        x_col,
        domain_vec,
        ratio_est,
        total_x,
        tmp_col,
        mats = ctx$mats,
        compute_se = !ctx$taylor,
        call = call
      )
    }

    row <- list(
      ratio = ratio_est,
      se = se_result$se,
      se_srs = se_result$se_srs,
      n = n_cell,
      n_weighted = cell_x$n_weighted,
      joint = se_result$joint,
      infl = se_result$infl,
      total_x = total_x
    )
    list(rows = list(row), check_n = n_cell)
  })

  out <- list(
    cell = loop$cell,
    small_ns = loop$small_ns,
    ratio = .cell_col(loop, "ratio", numeric(0)),
    se_srs = .cell_col(loop, "se_srs", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0))
  )
  acc_se <- .cell_col(loop, "se", numeric(0))
  acc_joint <- .cell_col(loop, "joint", list())
  acc_infl <- .cell_col(loop, "infl", list())
  acc_total_x <- .cell_col(loop, "total_x", numeric(0))
  # Drop the records, so the SE step below frees each unscaled column.
  rm(loop)

  v_all <- NULL
  if (ctx$taylor) {
    live <- which(!vapply(acc_infl, is.null, logical(1L)))
    for (start in seq_len(ceiling(length(live) / TAYLOR_SE_BLOCK))) {
      first <- (start - 1L) * TAYLOR_SE_BLOCK + 1L
      blk <- live[first:min(length(live), first + TAYLOR_SE_BLOCK - 1L)]
      vals <- do.call(cbind, acc_infl[blk])
      acc_se[blk] <- .taylor_cell_se(
        vals,
        ctx$mats,
        ctx$lonely.psu,
        call = call
      ) /
        abs(acc_total_x[blk])
      for (j in blk) {
        acc_joint[[j]]$value <- acc_infl[[j]] / acc_total_x[[j]]
        acc_infl[j] <- list(NULL)
      }
    }
    v_all <- .joint_vcov(design, acc_joint, mats = ctx$mats, call = call)
  }

  out$se <- acc_se
  out$joint <- acc_joint
  out$v <- v_all
  out
}
