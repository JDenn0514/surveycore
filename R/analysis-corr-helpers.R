# R/analysis-corr-helpers.R
#
# Internal helpers for get_corr().
#
# Functions:
#   .drop_non_numeric()            — drop non-numeric columns with a warning
#   .var_display_names()           — the var1 / var2 display name of each x
#   .pair_plan()                   — the pairs and the result rows
#   .corr_vcov_pair()              — dispatcher: vcov pair by design class
#   .corr_pair_result()            — compute r, SE, CI, t, p from vcov output
#   .corr_build_matrix_col_vecs()  — build r-matrix column vectors (wide helper)
#   .corr_cells()                  — the compute step of get_corr()
#   .corr_wide_result()            — the wide-format result of get_corr()
#   .corr_row_inference()          — statistic, df and p of one long row
#   .corr_long_cols()              — the long-format columns of get_corr()
#   .corr_var_cols()               — the variance columns of the long format
#
# get_covariance() also calls .drop_non_numeric(), .var_display_names() and
# .pair_plan().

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

# ── .corr_vcov_pair() ─────────────────────────────────────────────────────────
#
# Dispatch to the correct per-engine vcov pair estimator by design class.
#
# @param design  Any survey design object.
# @param x_col   Character: first variable name.
# @param y_col   Character: second variable name.
# @param domain  Numeric 0/1 vector (full length): domain membership mask.
# @param na.rm   Logical.
# @param mats    Taylor only: the .build_cluster_matrices() list, or NULL.
# @return Named list: a, b, c, sigma (3x3), n, n_weighted.
.corr_vcov_pair <- function(
  design,
  x_col,
  y_col,
  domain,
  # nolint next: object_name_linter.
  na.rm,
  mats = NULL,
  call = rlang::caller_env()
) {
  if (S7::S7_inherits(design, survey_taylor)) {
    .vcov_pair_taylor(
      design,
      x_col,
      y_col,
      domain,
      na.rm,
      mats = mats,
      call = call
    )
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .vcov_pair_replicate(design, x_col, y_col, domain, na.rm)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    .vcov_pair_twophase(design, x_col, y_col, domain, na.rm, call = call)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      .vcov_pair_replicate(design, x_col, y_col, domain, na.rm)
    } else {
      .warn_nonprob_srs_fallback()
      .vcov_pair_calibrated(design, x_col, y_col, domain, na.rm)
    }
  } else {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Unsupported design class {.cls {class(design)[[1L]]}} ",
          "in {.fn get_corr}."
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


# ── .vcov_pair_calibrated() ───────────────────────────────────────────────────
#
# HT-style variance-covariance pair estimation for survey_nonprob designs.
# Uses SRS-equivalent HT influence functions: infl_j_i = w_i * g_j_i / W_d.
# Meta-vcov is computed as n/(n-1) * crossprod(infl_mat).
#
# @param design  A survey_nonprob object.
# @param x_col   Character: first variable name.
# @param y_col   Character: second variable name.
# @param domain  Numeric 0/1 vector (full length): domain membership mask.
# @param na.rm   Logical.
# @return Named list: a, b, c, sigma (3x3), n, n_weighted.
.vcov_pair_calibrated <- function(design, x_col, y_col, domain, na.rm = TRUE) {
  data <- design@data
  vars <- design@variables
  x_all <- data[[x_col]]
  y_all <- data[[y_col]]

  if (na.rm) {
    idx <- domain > 0 & !is.na(x_all) & !is.na(y_all)
  } else {
    idx <- domain > 0
  }

  n_d <- as.integer(sum(idx))

  if (n_d < 2L) {
    sigma <- matrix(NA_real_, 3L, 3L)
    return(list(
      a = NA_real_,
      b = NA_real_,
      c = NA_real_,
      sigma = sigma,
      n = n_d,
      n_weighted = 0
    ))
  }

  w_sub <- data[[vars$weights]][idx]
  x_sub <- x_all[idx]
  y_sub <- y_all[idx]
  W_d <- sum(w_sub)
  xbar <- sum(w_sub * x_sub) / W_d
  ybar <- sum(w_sub * y_sub) / W_d
  cx <- x_sub - xbar
  cy <- y_sub - ybar
  a <- sum(w_sub * cx^2) / W_d
  b <- sum(w_sub * cx * cy) / W_d
  c_val <- sum(w_sub * cy^2) / W_d

  # HT influence functions: infl_j_i = w_i * g_j_i / W_d
  infl_mat <- cbind(
    w_sub * (cx^2 - a) / W_d,
    w_sub * (cx * cy - b) / W_d,
    w_sub * (cy^2 - c_val) / W_d
  )
  # Meta-vcov: n / (n-1) * t(infl) %*% infl  (HT formula). n is the FULL
  # sample size, not the domain count (issue #437), as survey::svyvar() uses
  # on a subset design.
  n_full <- nrow(data)
  sigma <- (n_full / (n_full - 1L)) * crossprod(infl_mat)

  list(a = a, b = b, c = c_val, sigma = sigma, n = n_d, n_weighted = W_d)
}


# ── .corr_pair_result() ───────────────────────────────────────────────────────
#
# From the vcov pair output, compute r (Pearson correlation), SE via delta
# method, Fisher Z CIs, t-statistic, and two-tailed p-value.
#
# Delta method for r = b / sqrt(a * c):
#   dr/da = -r / (2 * a)
#   dr/db =  1 / sqrt(a * c)
#   dr/dc = -r / (2 * c)
#   SE(r) = sqrt(g' * sigma * g)
#
# Fisher Z CI (built in get_corr()), with se_z = se_r / (1 - r^2), the
# delta-method SE of atanh(r):
#   ci_low  = tanh(atanh(r) - z_crit * se_z)
#   ci_high = tanh(atanh(r) + z_crit * se_z)
#
# @param vcov_out Named list from .corr_vcov_pair().
# @return Named list: r, se_r, se_srs, n, n_weighted. NA when n < 2 or
#   variance-covariance is undefined.
.corr_pair_result <- function(vcov_out) {
  a <- vcov_out$a
  b <- vcov_out$b
  c_val <- vcov_out$c
  sigma <- vcov_out$sigma
  n_d <- vcov_out$n

  if (is.na(a) || is.na(b) || is.na(c_val) || a <= 0 || c_val <= 0) {
    return(list(
      r = NA_real_,
      se_r = NA_real_,
      se_srs = NA_real_,
      n = n_d,
      n_weighted = vcov_out$n_weighted
    ))
  }

  r <- b / sqrt(a * c_val)
  # Clamp to [-1, 1] to guard against floating-point overshoot
  r <- max(-1, min(1, r))

  # Delta method gradient: g = (dr/da, dr/db, dr/dc)
  g <- c(-r / (2 * a), 1 / sqrt(a * c_val), -r / (2 * c_val))
  v <- as.numeric(t(g) %*% sigma %*% g)
  # On a collinear pair (a variable and a rescaled copy) v is 0 in exact
  # arithmetic, and its sign is rounding noise that changes with the BLAS:
  # macOS (Accelerate) lands it below 0 where Linux and Windows land it above.
  # A negative v within sqrt(eps) of the size of its terms is that noise and
  # counts as 0. A larger negative v has no square root and gives NA.
  if (!is.na(v) && v < 0) {
    v_scale <- as.numeric(abs(g) %*% abs(sigma) %*% abs(g))
    if (-v <= sqrt(.Machine$double.eps) * v_scale) {
      v <- 0
    }
  }
  se_r <- if (is.na(v) || v < 0) NA_real_ else sqrt(v)

  # SRS-equivalent SE: (1 - r^2) / sqrt(max(n-3, 1)) (Fisher Z approximation)
  se_srs <- if (n_d >= 4L) {
    (1 - r^2) / sqrt(n_d - 3L)
  } else {
    NA_real_
  }

  list(
    r = r,
    se_r = se_r,
    se_srs = se_srs,
    n = n_d,
    n_weighted = vcov_out$n_weighted
  )
}


# ── .corr_build_matrix_col_vecs() ────────────────────────────────────────────
#
# Build the r-matrix column vectors for one group combo (or the ungrouped case).
# Returns a named list: variable col + one named col per focal variable
# (r values).
# Does NOT call .make_result_tibble() — caller assembles across all combos
# and calls .make_result_tibble() once.
#
# Diagonal: NA when diagonal = FALSE, else 1.
# Upper triangle mirrors lower triangle (symmetric).
#
# @param x_names       Character vector of focal variable names.
# @param display_names Named character vector mapping x_names → display labels.
# @param pairs_i       Integer vector of first-variable indices
#                      (lower triangle).
# @param pairs_j       Integer vector of second-variable indices
#                      (lower triangle).
# @param pair_results  List of per-pair result lists from .corr_pair_result().
# @param diagonal      Logical: include diagonal (r = 1) in matrix.
# @return Named list: list(variable = ..., "ColName1" = ..., ...).
.corr_build_matrix_col_vecs <- function(
  x_names,
  display_names,
  pairs_i,
  pairs_j,
  pair_results,
  diagonal
) {
  p <- length(x_names)
  n_pairs <- length(pairs_i)

  r_mat <- matrix(NA_real_, p, p)
  for (k in seq_len(n_pairs)) {
    i <- pairs_i[[k]]
    j <- pairs_j[[k]]
    r_mat[i, j] <- pair_results[[k]]$r
    r_mat[j, i] <- pair_results[[k]]$r
  }
  if (isTRUE(diagonal)) {
    diag(r_mat) <- 1
  }

  var_col <- display_names[x_names]
  col_vecs <- list(variable = var_col)
  for (k in seq_len(p)) {
    col_vecs[[display_names[[k]]]] <- r_mat[, k]
  }
  col_vecs
}


# ── .corr_cells() ─────────────────────────────────────────────────────────────
#
# The compute step of get_corr() for .run_cells(): every lower-triangle pair
# of every cell, Pearson through .corr_vcov_pair() and .corr_pair_result(),
# polychoric / polyserial through .corr_latent_pair().
#
# @param cells          The .group_cells_or_all() list.
# @param design         The survey design.
# @param x_names        Character: the focal variables.
# @param plan           The .pair_plan() list.
# @param rows_per_cell  The result rows of one cell (wide: p; long: the
#                       rows of the plan).
# @param method         "pearson", "polychoric" or "polyserial".
# @param na.rm          Logical.
# @param conf_level     Numeric, for the latent pair's interval.
# @param self_n         Logical: count each variable's non-NA rows in each
#                       cell, for the diagonal rows of the long format.
# @param call           The get_corr() frame.
# @return Named list for .run_cells(): pairs (the pair results, cell by cell,
#   pair by pair), self_n (per cell, the count of each variable, or NULL),
#   n_failed (the non-converged replicates of the latent pairs), cell (one
#   per result row) and small_ns.
.corr_cells <- function(
  cells,
  design,
  x_names,
  plan,
  rows_per_cell,
  method,
  # nolint next: object_name_linter.
  na.rm,
  conf_level,
  self_n,
  call = rlang::caller_env()
) {
  # The cluster matrices do not change between cells or pairs: build them
  # once per call on the Taylor route.
  mats <- if (S7::S7_inherits(design, survey_taylor)) {
    .build_cluster_matrices(design@data, design@variables)
  }
  n_failed <- 0L
  self_counts <- vector("list", cells$n)
  ci <- 0L

  loop <- .cell_loop(cells, function(mask) {
    ci <<- ci + 1L
    if (self_n) {
      self_counts[[ci]] <<- vapply(
        x_names,
        function(nm) as.integer(sum(mask & !is.na(design@data[[nm]]))),
        integer(1L),
        USE.NAMES = FALSE
      )
    }
    active_domain <- as.numeric(mask)
    recs <- vector("list", length(plan$pairs_i))
    for (k in seq_along(recs)) {
      xnm <- x_names[[plan$pairs_i[[k]]]]
      ynm <- x_names[[plan$pairs_j[[k]]]]
      if (identical(method, "pearson")) {
        vco <- .corr_vcov_pair(
          design,
          xnm,
          ynm,
          active_domain,
          na.rm,
          mats = mats,
          call = call
        )
        recs[[k]] <- .corr_pair_result(vco)
      } else {
        # Count the non-converged replicates that PC-12 (replicate partial
        # convergence) warnings report, for meta()$n_failed_replicates_total.
        # The handler does NOT muffle the warning; it observes it and passes
        # through.
        recs[[k]] <- withCallingHandlers(
          .corr_latent_pair(
            design = design,
            x_col = xnm,
            y_col = ynm,
            method = method,
            active_domain = active_domain,
            na.rm = na.rm,
            conf_level = conf_level,
            mats = mats,
            call = call
          ),
          surveycore_warning_polychoric_replicate_convergence = function(cnd) {
            add <- .corr_extract_n_failed_from_condition(cnd)
            if (!is.na(add)) {
              n_failed <<- n_failed + as.integer(add)
            }
          }
        )
      }
    }
    list(rows = recs, check_n = lapply(recs, `[[`, "n"))
  })

  list(
    pairs = loop$rows,
    self_n = self_counts,
    n_failed = n_failed,
    cell = rep(seq_len(cells$n), each = rows_per_cell),
    small_ns = loop$small_ns
  )
}


# ── .corr_wide_result() ───────────────────────────────────────────────────────
#
# The wide-format result of get_corr(): one r-matrix block per cell, stacked.
#
# @param run            The .run_cells() list of .corr_cells().
# @param x_names        Character: the focal variables.
# @param display_names  The .var_display_names() vector.
# @param plan           The .pair_plan() list.
# @param diagonal       Logical: 1 on the diagonal, else NA.
# @param design         The survey design.
# @param meta_args      The meta_args list of get_corr().
# @return A survey_corr tibble.
.corr_wide_result <- function(
  run,
  x_names,
  display_names,
  plan,
  diagonal,
  design,
  meta_args
) {
  n_pairs <- length(plan$pairs_i)
  n_cells <- length(run$pairs) %/% n_pairs
  wide_col_vecs_list <- vector("list", n_cells)
  for (ci in seq_len(n_cells)) {
    wide_col_vecs_list[[ci]] <- .corr_build_matrix_col_vecs(
      x_names,
      display_names,
      plan$pairs_i,
      plan$pairs_j,
      run$pairs[(ci - 1L) * n_pairs + seq_len(n_pairs)],
      diagonal
    )
  }

  # Stack col_vecs across cells. With no cell this indexing fails, as it
  # always has.
  all_col_names <- names(wide_col_vecs_list[[1L]])
  stacked_wide <- lapply(all_col_names, function(nm) {
    unlist(lapply(wide_col_vecs_list, `[[`, nm), use.names = FALSE)
  })
  names(stacked_wide) <- all_col_names

  .make_result_tibble(
    stacked_wide,
    run$groups_df,
    "survey_corr",
    design,
    meta_args,
    CORR_META_KEYS
  )
}


# ── .corr_row_inference() ─────────────────────────────────────────────────────
#
# The test statistic, df and p-value of one off-diagonal long-format row.
#
# @param res        One pair result.
# @param is_latent  Logical.
# @return Named list: statistic, df, p_value.
.corr_row_inference <- function(res, is_latent) {
  if (is_latent) .corr_row_wald_z(res) else .corr_row_t(res)
}

# Latent: the z-scale Wald statistic referred to a standard normal, df NA
# (the MLE is asymptotic). NA when the z-scale estimate or its SE is not
# usable.
.corr_row_wald_z <- function(res) {
  rho_z <- res$rho_z %||% NA_real_
  se_z <- res$se_z %||% NA_real_
  if (!is.na(rho_z) && !is.na(se_z) && is.finite(se_z) && se_z > 0) {
    z_stat <- rho_z / se_z
    return(list(
      statistic = z_stat,
      df = NA_integer_,
      p_value = 2 * stats::pnorm(-abs(z_stat))
    ))
  }
  list(statistic = NA_real_, df = NA_integer_, p_value = NA_real_)
}

# Pearson: the t statistic on n - 2 df when r is known and n >= 3; +/-Inf
# when |r| = 1. NA otherwise.
.corr_row_t <- function(res) {
  r <- res$r
  nn <- res$n
  if (is.na(r) || is.na(nn) || nn < 3L) {
    return(list(statistic = NA_real_, df = NA_integer_, p_value = NA_real_))
  }
  df_t <- nn - 2L
  t_stat <- if (abs(r) < 1) {
    r * sqrt(df_t) / sqrt(1 - r^2)
  } else if (r > 0) {
    Inf
  } else {
    -Inf
  }
  list(
    statistic = t_stat,
    df = df_t,
    p_value = 2 * stats::pt(-abs(t_stat), df = df_t)
  )
}


# ── .corr_long_cols() ─────────────────────────────────────────────────────────
#
# The long-format columns of get_corr(): one row per plan row per cell. A
# diagonal row (i = i) has r = 1 and SE 0; a redundant row (j, i) repeats
# the (i, j) pair.
#
# @param run            The .run_cells() list of .corr_cells().
# @param plan           The .pair_plan() list.
# @param display_names  The .var_display_names() vector.
# @param is_latent      Logical.
# @return Named list of row vectors: var1, var2, r, se, se_srs, p_value,
#   statistic, df, n, n_weighted, ci_low, ci_high (the latent bounds; NA for
#   Pearson).
.corr_long_cols <- function(run, plan, display_names, is_latent) {
  p <- length(display_names)
  n_pairs <- length(plan$pairs_i)
  n_cells <- length(run$pairs) %/% n_pairs
  n_rows_per_cell <- length(plan$row_i)

  # Lookup from (i, j) to the pair index
  pair_idx_map <- matrix(NA_integer_, p, p)
  pair_idx_map[cbind(plan$pairs_i, plan$pairs_j)] <- seq_len(n_pairs)
  pair_idx_map[cbind(plan$pairs_j, plan$pairs_i)] <- seq_len(n_pairs)

  total_rows <- n_cells * n_rows_per_cell
  acc_var1 <- character(total_rows)
  acc_var2 <- character(total_rows)
  acc_r <- numeric(total_rows)
  acc_se <- numeric(total_rows)
  acc_se_srs <- numeric(total_rows)
  acc_pval <- numeric(total_rows)
  acc_stat <- numeric(total_rows)
  acc_df <- integer(total_rows)
  acc_n <- integer(total_rows)
  acc_nw <- numeric(total_rows)
  # The latent path precomputes Fisher-z CI bounds per pair; collect them
  # so the variance-column assembly can consume them directly.
  acc_ci_low <- rep(NA_real_, total_rows)
  acc_ci_high <- rep(NA_real_, total_rows)

  for (ci in seq_len(n_cells)) {
    offset <- (ci - 1L) * n_rows_per_cell
    for (ri in seq_len(n_rows_per_cell)) {
      i <- plan$row_i[[ri]]
      j <- plan$row_j[[ri]]
      out <- offset + ri

      acc_var1[[out]] <- display_names[[i]]
      acc_var2[[out]] <- display_names[[j]]

      if (i == j) {
        # Self-correlation (diagonal = TRUE case). Same for Pearson and
        # latent methods: r = 1 exactly, SE = 0; df / p / statistic are
        # method-aware (Wald reference is standard normal for latent).
        acc_r[[out]] <- 1
        acc_se[[out]] <- 0
        acc_se_srs[[out]] <- 0
        acc_pval[[out]] <- 0
        acc_stat[[out]] <- Inf
        acc_df[[out]] <- if (is_latent) NA_integer_ else 0L
        acc_n[[out]] <- run$self_n[[ci]][[i]]
        acc_nw[[out]] <- 0
        if (is_latent) {
          acc_ci_low[[out]] <- 1
          acc_ci_high[[out]] <- 1
        }
        next
      }

      res <- run$pairs[[(ci - 1L) * n_pairs + pair_idx_map[i, j]]]
      acc_r[[out]] <- res$r
      acc_se[[out]] <- res$se_r
      acc_se_srs[[out]] <- res$se_srs
      acc_n[[out]] <- as.integer(res$n)
      acc_nw[[out]] <- res$n_weighted
      if (is_latent) {
        # CI bounds were pre-computed on the Fisher-z scale by
        # .corr_latent_pair() and truncated to [-1, 1].
        acc_ci_low[[out]] <- res$ci_low %||% NA_real_
        acc_ci_high[[out]] <- res$ci_high %||% NA_real_
      }
      inf <- .corr_row_inference(res, is_latent)
      acc_stat[[out]] <- inf$statistic
      acc_df[[out]] <- inf$df
      acc_pval[[out]] <- inf$p_value
    }
  }

  list(
    var1 = acc_var1,
    var2 = acc_var2,
    r = acc_r,
    se = acc_se,
    se_srs = acc_se_srs,
    p_value = acc_pval,
    statistic = acc_stat,
    df = acc_df,
    n = acc_n,
    n_weighted = acc_nw,
    ci_low = acc_ci_low,
    ci_high = acc_ci_high
  )
}


# ── .corr_var_cols() ──────────────────────────────────────────────────────────
#
# The `variance` columns of a long-format get_corr() result, in the order
# se, var, cv, ci_low, ci_high, moe, deff. The cv warning names the
# correlation, so it does not use .cv_col(). The interval: the latent bounds
# from .corr_long_cols(), or the Fisher-z interval of r for Pearson (#450).
#
# @param cols        The .corr_long_cols() list.
# @param variance    The `variance` argument of get_corr(), or NULL.
# @param conf_level  Numeric.
# @param is_latent   Logical.
# @return Named list of columns.
.corr_var_cols <- function(cols, variance, conf_level, is_latent) {
  r_vec <- cols$r
  se_vec <- cols$se
  sesrs_vec <- cols$se_srs
  var_col_list <- list()
  if (is.null(variance)) {
    return(var_col_list)
  }

  if ("se" %in% variance) {
    var_col_list$se <- se_vec
  }
  if ("var" %in% variance) {
    var_col_list$var <- se_vec^2
  }
  if ("cv" %in% variance) {
    cv <- se_vec / r_vec
    is_undef <- !is.na(r_vec) & r_vec <= 0
    n_undef <- sum(is_undef)
    if (n_undef > 0L) {
      cv[is_undef] <- NA_real_
      cli::cli_warn(
        c(
          "!" = paste0(
            '{.arg variance = "cv"} is undefined for {n_undef} ',
            "cell{?s} where the correlation is 0 or negative."
          ),
          "i" = "{.code cv} set to {.code NA} for those cells."
        ),
        class = "surveycore_warning_cv_undefined"
      )
    }
    var_col_list$cv <- cv
  }
  if ("ci" %in% variance || "moe" %in% variance) {
    if (is_latent) {
      ci_low <- cols$ci_low
      ci_high <- cols$ci_high
    } else {
      # confint() calls the same helper, so it returns these bounds (#458).
      ci <- .corr_fisher_interval(r_vec, se_vec, conf_level)
      ci_low <- ci$ci_low
      ci_high <- ci$ci_high
    }
    if ("ci" %in% variance) {
      var_col_list$ci_low <- ci_low
      var_col_list$ci_high <- ci_high
    }
    if ("moe" %in% variance) {
      var_col_list$moe <- (ci_high - ci_low) / 2
    }
  }
  if ("deff" %in% variance) {
    deff <- (se_vec / sesrs_vec)^2
    deff[is.na(sesrs_vec) | sesrs_vec <= 0] <- NA_real_
    var_col_list$deff <- deff
  }
  var_col_list
}
