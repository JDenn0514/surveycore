# R/analysis-quantiles-helpers.R
#
# Internal helpers for get_quantiles().
#
# Functions:
#   .last()                     — index of last TRUE (vendored from survey)
#   .wtd_qs()                   — weighted quantile via sorted ECDF (vendored)
#   .get_quantile_weights()     — effective weights (handles twophase)
#   .quantile_woodruff_cell()   — Woodruff SE + CI for one (domain, prob) cell
#   .check_probs()              — the probs argument check of get_quantiles()
#   .quantile_variance_cols()   — the variance columns from the Woodruff CI
#   .store_quantile_inference() — the df and Woodruff bounds for confint()
#
# Vendoring note:
#   .last() and .wtd_qs() are derived from survey (GPL-2/GPL-3):
#   survey:::.last() and survey:::qs() (Thomas Lumley, 2004-2024).
#   Renamed and lightly edited for integration with surveycore internals.
#   See VENDORED.md for the full attribution.

# ── .check_probs() ────────────────────────────────────────────────────────────
#
# Aborts with surveycore_error_invalid_probs, naming `call` (the
# get_quantiles() frame), unless probs is a non-empty numeric vector with
# every value in (0, 1).
.check_probs <- function(probs, call = rlang::caller_env()) {
  if (
    !is.numeric(probs) ||
      length(probs) == 0L ||
      any(is.na(probs)) ||
      any(probs <= 0 | probs >= 1)
  ) {
    bad_probs <- probs[is.na(probs) | probs <= 0 | probs >= 1]
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg probs} must be a non-empty numeric vector with all values ",
          "in (0, 1)."
        ),
        "i" = "Invalid value{?s}: {.val {bad_probs}}."
      ),
      call = call,
      class = "surveycore_error_invalid_probs"
    )
  }
  invisible(TRUE)
}

# ── .quantile_variance_cols() ─────────────────────────────────────────────────
#
# The variance columns of get_quantiles(), in .add_variance_cols() order.
# The Woodruff interval is asymmetric and the SE comes from it, so the
# interval and moe use the stored bounds, not estimate -/+ t * se. deff needs
# an SRS quantile variance (a density estimate at the quantile), which is
# not implemented: the column is NA. See PR 8 in
# plans/audit-remediation-plan.md for the implementation path.
.quantile_variance_cols <- function(variance, estimate, se, ci_low, ci_high) {
  out <- list()
  if (is.null(variance)) {
    return(out)
  }
  if ("se" %in% variance) {
    out$se <- se
  }
  if ("var" %in% variance) {
    out$var <- se^2
  }
  if ("cv" %in% variance) {
    out$cv <- .cv_col(se, estimate)
  }
  if ("ci" %in% variance) {
    out$ci_low <- ci_low
    out$ci_high <- ci_high
  }
  if ("moe" %in% variance) {
    out$moe <- (ci_high - ci_low) / 2
  }
  if ("deff" %in% variance) {
    out$deff <- rep(NA_real_, length(estimate))
  }
  out
}

# ── .store_quantile_inference() ───────────────────────────────────────────────
#
# Stores what confint() reads on a get_quantiles() result. Taylor and
# two-phase designs: each cell's Woodruff df. Every design: the Woodruff
# bounds and conf_level. The interval cannot be rebuilt from the SE, so
# confint() returns these bounds, as confint() on a svyquantile() result
# does (#458). They are stored whether or not `variance` shows them, and
# keyed by coefficient name, so a filtered or reordered result finds its own
# rows.
.store_quantile_inference <- function(result, design, run, conf_level) {
  is_taylor_like <- S7::S7_inherits(design, survey_taylor) ||
    S7::S7_inherits(design, survey_twophase)
  sr <- attr(result, ".survey_result")
  if (is_taylor_like) {
    sr$df <- run$df
  }
  sr$ci <- matrix(
    c(run$ci_low, run$ci_high),
    ncol = 2L,
    dimnames = list(names(stats::coef(result)), c("ci_low", "ci_high"))
  )
  sr$conf_level <- conf_level
  attr(result, ".survey_result") <- sr
  result
}

# ── .last() ───────────────────────────────────────────────────────────────────
#
# Return the index of the last TRUE element in a logical vector, or 1 if none
# are TRUE. Vendored from survey:::.last().
#
# @param a Logical vector.
# @return Integer(1).
#' @noRd
.last <- function(a) {
  if (any(a)) max(which(a)) else 1L
}


# ── .wtd_qs() ─────────────────────────────────────────────────────────────────
#
# Weighted quantile via sorted cumulative-weight ECDF (lower-quantile rule).
# Vendored from survey:::qs() with survey:::qrule_math logic inlined.
#
# Algorithm:
#   1. Sort x; build cumulative weights.
#   2. pos  = last index where cumulative weight ≤ p * total_weight.
#   3. wlow = p - cumw[pos] / sum(w).
#   4. If wlow ≤ 0 (or pos == n): return x[pos].  Else: return x[pos+1].
#
# @param x Numeric vector of observed values (no NAs).
# @param w Numeric vector of positive weights (same length as x).
# @param p Numeric scalar in [0, 1]: the desired quantile probability.
# @return Numeric(1): the weighted p-th quantile.
#' @noRd
.wtd_qs <- function(x, w, p) {
  n <- length(x)
  ii <- order(x)
  x <- x[ii]
  cumw <- cumsum(w[ii])
  sw <- cumw[n] # sum(w) — last element after cumsum
  pos <- .last(cumw <= p * sw)
  wlow <- p - cumw[pos] / sw
  if (wlow <= 0 || pos == n) x[pos] else x[pos + 1L]
}


# ── .get_quantile_weights() ───────────────────────────────────────────────────
#
# Return the full-length effective weight vector appropriate for weighted
# quantile computation. For twophase designs, this is the calibrated weight
# (phase1_weight / phase2_sampling_probability); for all others, the standard
# survey weight column.
#
# Note: For twophase designs, Phase 1-only rows receive a finite weight:
# .compute_phase2_probs() gives them a placeholder probability of 1. The
# caller must exclude them from the quantile domain; get_quantiles() does so
# by restricting its domain mask to the phase-2 subset (issue #328).
#
# @param design A survey design object.
# @return Numeric vector of length nrow(design@data).
#' @noRd
.get_quantile_weights <- function(design) {
  if (S7::S7_inherits(design, survey_twophase)) {
    .twophase_cal_weights(design)
  } else {
    design@data[[design@variables$weights]]
  }
}


# ── .quantile_woodruff_cell() ─────────────────────────────────────────────────
#
# Compute a single quantile estimate plus Woodruff (1952) SE and CI for one
# (active-domain, prob) combination.
#
# Woodruff method:
#   1. qhat   = weighted p-th quantile of y_domain (.wtd_qs).
#   2. z_i    = I(y_i <= qhat) for i in active domain, 0 elsewhere.
#   3. p_hat  = svymean(z) over the domain → P(y <= qhat | domain).
#   4. SE(p_hat) via .mean_cell() (all five design classes reused).
#   5. Back-transform CI for p_hat to quantile scale via .wtd_qs.
#   6. se_q   = (ci_high - ci_low) / (2 * z_crit).
#
# The CDF indicator goes to .mean_cell() as a vector, not as a column of
# design@data. A write to design@data runs the S7 class validators and
# copies the data, once per probability.
#
# @param design        A survey design object.
# @param y_all         Full-length numeric vector: the focal variable column
#                      (may contain NAs; out-of-domain values are ignored).
# @param active_domain Numeric 0/1 vector (full length): 1 = in domain and
#                      non-NA. Built by the caller with na.rm already applied.
# @param prob          Numeric scalar in (0, 1): quantile probability.
# @param conf_level    Numeric scalar in (0, 1): confidence level for Woodruff.
# @param degf_w        Numeric(1): degrees of freedom for the t-critical value.
#                      Use .degf(design, rows) over the cell's non-missing
#                      rows. Finite df gives CI bounds that match
#                      survey::svyquantile() at 1e-6 tolerance.
# @param ctx           The call context from .cell_context(): ctx$mats and
#                      ctx$rep_mat go to .mean_cell(), so a probability does
#                      not build them again.
# @return Named list: estimate, se, ci_low, ci_high, se_srs, n, n_weighted.
#' @noRd
.quantile_woodruff_cell <- function(
  design,
  y_all,
  active_domain,
  prob,
  conf_level,
  degf_w,
  ctx,
  call = rlang::caller_env()
) {
  dom_idx <- active_domain > 0
  n_d <- as.integer(sum(dom_idx))
  w_full <- .get_quantile_weights(design)

  if (n_d == 0L) {
    return(list(
      estimate = NA_real_,
      se = NA_real_,
      ci_low = NA_real_,
      ci_high = NA_real_,
      se_srs = NA_real_,
      n = 0L,
      n_weighted = 0
    ))
  }

  y_domain <- y_all[dom_idx]
  w_domain <- w_full[dom_idx]
  N_d <- sum(w_domain)

  # ── Weighted quantile ────────────────────────────────────────────────────
  qhat <- .wtd_qs(y_domain, w_domain, prob)

  # ── Woodruff: CDF indicator ──────────────────────────────────────────────
  # z_i = I(y_i <= qhat) for in-domain rows; 0 for out-of-domain rows.
  # NAs in y_all are treated as > qhat (z_i = 0).
  z_full <- as.numeric(!is.na(y_all) & dom_idx & (y_all <= qhat))

  # ── SE of the CDF proportion via existing mean cell functions ────────────
  cell <- .mean_cell(
    design,
    "..surveycore_quantile_cdf..",
    z_full,
    active_domain,
    ctx,
    call = call
  )
  p_hat <- cell$mean
  se_p <- cell$se

  if (is.na(p_hat) || is.na(se_p)) {
    return(list(
      estimate = qhat,
      se = NA_real_,
      ci_low = NA_real_,
      ci_high = NA_real_,
      se_srs = NA_real_,
      n = n_d,
      n_weighted = N_d
    ))
  }

  # ── Woodruff back-transformation ─────────────────────────────────────────
  # Use t critical value with design df (finite df matches survey::svyquantile).
  z_crit <- stats::qt((1 + conf_level) / 2, df = degf_w)
  p_low <- max(0, p_hat - z_crit * se_p)
  p_high <- min(1, p_hat + z_crit * se_p)
  ci_low <- .wtd_qs(y_domain, w_domain, p_low)
  ci_high <- .wtd_qs(y_domain, w_domain, p_high)
  se_q <- (ci_high - ci_low) / (2 * z_crit)

  list(
    estimate = qhat,
    se = se_q,
    ci_low = ci_low,
    ci_high = ci_high,
    se_srs = NA_real_, # DEFF for quantiles requires a kernel density
    # estimate at the quantile point (Woodruff SRS
    # approximation; see survey::svyquantile(deff=TRUE)).
    # Not implemented — deff is always NA.
    n = n_d,
    n_weighted = N_d
  )
}

# ── .quantile_cells() ─────────────────────────────────────────────────────────
#
# The cell step of get_quantiles(), the `compute` of .run_cells(): one
# Woodruff quantile per cell and probability. The cell engine
# (.cell_engine_setup() in analysis-helpers.R) computes every cell and
# probability in one pass when it covers the call; otherwise
# .quantile_cells_by_cell() runs one cell at a time.
#
# @param cells       The .group_cells_or_all() list.
# @param design      A survey design object.
# @param x_col       The analysis column.
# @param probs       Numeric vector of probabilities.
# @param conf_level  Numeric(1).
# @param na.rm       Logical.
# @param call        The get_quantiles() frame, for errors.
# @return Named list: cell, small_ns; quantile (the "p25"-style label),
#   estimate, se, ci_low, ci_high, n, n_weighted, and df (each cell's
#   Woodruff df).
.quantile_cells <- function(
  cells,
  design,
  x_col,
  probs,
  conf_level,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  eng <- .cell_engine_setup(design, cells, !is.na(x_col), na.rm)
  out <- if (!is.null(eng)) {
    .quantile_cells_engine(
      eng,
      design,
      x_col,
      probs,
      conf_level,
      cells$min_cell_n,
      call = call
    )
  }
  out %||%
    .quantile_cells_by_cell(
      cells,
      design,
      x_col,
      probs,
      conf_level,
      na.rm,
      call = call
    )
}

# ── .quantile_cells_engine() ──────────────────────────────────────────────────
#
# Every cell and probability of get_quantiles() on the cell engine. The
# steps are those of .quantile_woodruff_cell(), for all cells at once:
#   1. One stable sort of the values by (cell, value), and the cumulative
#      weights of each cell (.quantile_engine_sort()). Inside a cell the
#      order is .wtd_qs()'s, and each cumsum() runs on the cell's own
#      weights, so the quantiles have the per-cell bits.
#   2. The CDF indicator I(y <= qhat) of every probability, one column each,
#      and its weighted mean in each cell from .cell_engine_sums().
#   3. Its SE: Taylor, the influence values w * (z - p) / N summed by PSU
#      and one .cell_engine_taylor_se() call; replicate, the replicate means
#      from .cell_engine_rep_sums() and .cell_engine_rep_se().
#   4. The df of each cell: .degf() over the cell's rows (Taylor), or the
#      replicate rank from .repweights_rank_cells() (replicate).
#   5. The Woodruff bounds from the sorted values of step 1.
#
# Returns NULL, before any condition, when a value or an influence value is
# not finite. The only conditions are those of the variance helpers (a
# lonely-PSU abort, an all-NA replicate abort), raised in the per-cell order:
# cell by cell, probability inside.
#
# @param eng         The .cell_engine_setup() list.
# @param design      The survey design (for the Taylor df).
# @param x_col       The analysis column (full length).
# @param probs       Numeric vector of probabilities.
# @param conf_level  Numeric(1).
# @param min_cell_n  The small-cell threshold.
# @return NULL, or the .quantile_cells() list. A cell with no rows gets NA
#   estimates, n 0, n_weighted 0 and df 1, as on the per-cell path.
.quantile_cells_engine <- function(
  eng,
  design,
  x_col,
  probs,
  conf_level,
  min_cell_n,
  call = rlang::caller_env()
) {
  y <- as.double(x_col[eng$rows])
  if (!all(is.finite(y))) {
    return(NULL)
  }
  n_cells <- eng$n_cells
  n_p <- length(probs)
  g <- eng$g
  live <- eng$live
  srt <- .quantile_engine_sort(eng, y)
  qhat <- .quantile_engine_qs(srt, matrix(probs, n_cells, n_p, byrow = TRUE))

  # The CDF indicator of every probability, and its weighted cell mean
  z <- y <= qhat[g, , drop = FALSE]
  storage.mode(z) <- "double"
  p_hat <- .cell_engine_sums(eng$w * z, g, n_cells) / eng$w_sum
  est <- as.vector(t(p_hat))
  col_live <- rep(live, each = n_p)
  if (eng$route == "taylor") {
    infl <- eng$w * (z - p_hat[g, , drop = FALSE]) / eng$w_sum[g]
    infl[!live[g], ] <- 0
    if (!all(is.finite(infl))) {
      return(NULL)
    }
    var <- .cell_engine_taylor_se(
      eng,
      .cell_engine_psu_totals(eng, infl),
      col_live,
      call = call
    )
    df <- .quantile_engine_degf_taylor(design, eng)
  } else {
    theta <- .quantile_engine_rep_theta(eng, z, n_p)
    var <- .cell_engine_rep_se(eng, theta, est, col_live, call = call)
    rank <- .repweights_rank_cells(eng$rep_mat, eng$rows, g, n_cells)
    df <- pmax(1, rank - 1)
  }

  ci <- .quantile_engine_woodruff(srt, p_hat, var$se, df, conf_level, live)
  n <- ifelse(live, eng$n_g, 0L)
  list(
    cell = rep(seq_len(n_cells), each = n_p),
    small_ns = .cell_engine_small(n, min_cell_n),
    quantile = rep(paste0("p", round(probs * 100)), times = n_cells),
    estimate = as.vector(t(qhat)),
    se = ci$se,
    ci_low = ci$ci_low,
    ci_high = ci$ci_high,
    n = rep(n, each = n_p),
    n_weighted = rep(ifelse(live, eng$w_sum, 0), each = n_p),
    df = rep(df, each = n_p)
  )
}

# ── .quantile_engine_sort() ───────────────────────────────────────────────────
#
# The engine rows sorted by (cell, value), with each cell's cumulative
# weights. order() is stable, so tied values keep their row order, as in
# .wtd_qs(); cumsum() runs on each cell's weights alone.
#
# @param eng  The .cell_engine_setup() list.
# @param y    Numeric, the value of each of eng$rows.
# @return Named list: y (sorted values), cw (cumulative weights, restarting
#   in each cell), counts, first and last (each cell's span in y).
.quantile_engine_sort <- function(eng, y) {
  ord <- order(eng$g, y)
  ws <- eng$w[ord]
  counts <- eng$n_g
  last <- cumsum(counts)
  first <- last - counts + 1L
  cw <- numeric(length(ws))
  for (cell in which(counts > 0L)) {
    span <- first[[cell]]:last[[cell]]
    cw[span] <- cumsum(ws[span])
  }
  list(y = y[ord], cw = cw, counts = counts, first = first, last = last)
}

# ── .quantile_engine_qs() ─────────────────────────────────────────────────────
#
# .wtd_qs() of every cell at the probabilities of its row of p.
#
# @param srt  The .quantile_engine_sort() list.
# @param p    n_cells x k matrix of probabilities (NA for none).
# @return n_cells x k matrix of quantiles; NA where p is NA or the cell has
#   no rows.
.quantile_engine_qs <- function(srt, p) {
  out <- matrix(NA_real_, nrow(p), ncol(p))
  for (cell in which(srt$counts > 0L)) {
    ok <- !is.na(p[cell, ])
    if (any(ok)) {
      span <- srt$first[[cell]]:srt$last[[cell]]
      out[cell, ok] <- .wtd_qs_sorted(srt$y[span], srt$cw[span], p[cell, ok])
    }
  }
  out
}

# ── .wtd_qs_sorted() ──────────────────────────────────────────────────────────
#
# .wtd_qs() on values already sorted, with their cumulative weights, at
# several probabilities. The weights are positive, so cw does not decrease,
# and findInterval() gives the last position where cw <= p * sw (0, where
# .last() gives 1, when there is none).
#
# @param ys  Sorted numeric values.
# @param cw  Their cumulative weights.
# @param p   Numeric vector of probabilities in [0, 1].
# @return Numeric, one quantile per probability.
.wtd_qs_sorted <- function(ys, cw, p) {
  n <- length(ys)
  sw <- cw[[n]]
  pos <- findInterval(p * sw, cw)
  pos[pos == 0L] <- 1L
  wlow <- p - cw[pos] / sw
  ys[ifelse(wlow <= 0 | pos == n, pos, pos + 1L)]
}

# ── .quantile_engine_rep_theta() ──────────────────────────────────────────────
#
# The replicate estimates of the CDF means: R x (n_cells * k), column
# (cell - 1) * k + j for probability j, NA where the replicate's weight total
# in the cell is not positive (as .replicate_mean_cell()).
#
# @param eng  The .cell_engine_setup() list (route "replicate").
# @param z    The n x k CDF indicator matrix, one row per eng$rows.
# @param k    The number of probabilities.
.quantile_engine_rep_theta <- function(eng, z, k) {
  tot <- .cell_engine_rep_sums(eng, z, ones = TRUE)
  n_cells <- eng$n_cells
  # tot[-1] is probability-major; take its columns cell by cell
  num <- do.call(cbind, tot[-1L])
  num <- num[,
    as.vector(t(matrix(seq_len(k * n_cells), n_cells, k))),
    drop = FALSE
  ]
  den <- tot[[1L]][, rep(seq_len(n_cells), each = k), drop = FALSE]
  theta <- num / den
  theta[!(den > 0)] <- NA_real_
  theta
}

# ── .quantile_engine_degf_taylor() ────────────────────────────────────────────
#
# The Woodruff df of each cell on a Taylor design: .degf() over the cell's
# rows, as .quantile_cells_by_cell() computes it. A cell with no rows gets 1.
.quantile_engine_degf_taylor <- function(design, eng) {
  n_data <- nrow(design@data)
  rows_by <- split(eng$rows, factor(eng$g, levels = seq_len(eng$n_cells)))
  vapply(
    rows_by,
    function(r) .degf(design, rows = .cell_mask(r, n_data)),
    numeric(1L),
    USE.NAMES = FALSE
  )
}

# ── .quantile_engine_woodruff() ───────────────────────────────────────────────
#
# The Woodruff interval and SE of every cell and probability, as the end of
# .quantile_woodruff_cell(): the quantiles at p_hat -/+ t * se, clamped to
# [0, 1], with t from the cell's df. NA where the cell is empty or p_hat or
# its SE is NA.
#
# @param srt         The .quantile_engine_sort() list.
# @param p_hat       n_cells x k matrix of CDF means.
# @param se_p        Their SEs, cell-major (cell by cell, probability inside).
# @param df          Numeric(n_cells).
# @param conf_level  Numeric(1).
# @param live        Logical(n_cells).
# @return Named list of cell-major vectors: se, ci_low, ci_high.
.quantile_engine_woodruff <- function(srt, p_hat, se_p, df, conf_level, live) {
  k <- ncol(p_hat)
  se_p <- matrix(se_p, nrow(p_hat), k, byrow = TRUE)
  ok <- live & !is.na(p_hat) & !is.na(se_p)
  t_crit <- stats::qt((1 + conf_level) / 2, df = df)
  p_low <- p_hat - t_crit * se_p
  p_high <- p_hat + t_crit * se_p
  p_low[] <- ifelse(ok, pmax(0, p_low), NA_real_)
  p_high[] <- ifelse(ok, pmin(1, p_high), NA_real_)
  ci_low <- .quantile_engine_qs(srt, p_low)
  ci_high <- .quantile_engine_qs(srt, p_high)
  se_q <- (ci_high - ci_low) / (2 * t_crit)
  list(
    se = as.vector(t(se_q)),
    ci_low = as.vector(t(ci_low)),
    ci_high = as.vector(t(ci_high))
  )
}

# ── .quantile_cells_by_cell() ─────────────────────────────────────────────────
#
# The per-cell path of .quantile_cells(): one Woodruff quantile per cell and
# probability. A cell's small-cell count is checked once, not once per
# probability. Under na.rm = FALSE a cell with an NA in x is undefined and
# gives NA rows.
#
# @return The .quantile_cells() list (cell and small_ns from .cell_loop()).
.quantile_cells_by_cell <- function(
  cells,
  design,
  x_col,
  probs,
  conf_level,
  # nolint next: object_name_linter.
  na.rm,
  call = rlang::caller_env()
) {
  # Probability labels: 0.25 → "p25", 0.5 → "p50", etc.
  prob_labels <- paste0("p", round(probs * 100))

  # Work shared by every cell and probability, done once per call: the
  # cluster matrices (Taylor) and the replicate matrix (replicate).
  ctx <- .cell_context(design)

  loop <- .cell_loop(cells, function(mask) {
    # Build active_domain: exclude NAs for quantile computation
    has_na_in_domain <- any(is.na(x_col[mask]))
    active_domain <- as.numeric(mask & !is.na(x_col))
    n_d_combo <- as.integer(sum(active_domain > 0))

    # Woodruff df over the rows this cell's quantile uses, as
    # survey::svyquantile() takes degf() of the subset, na.rm-reduced,
    # svyby() group design (issue #326).
    degf_w <- .degf(design, rows = active_domain > 0)

    rows <- vector("list", length(probs))
    for (pi in seq_along(probs)) {
      prob <- probs[[pi]]

      # na.rm = FALSE with NAs: the cell is undefined
      if (!na.rm && has_na_in_domain) {
        n_in_mask <- as.integer(sum(mask))
        cell <- list(
          estimate = NA_real_,
          se = NA_real_,
          ci_low = NA_real_,
          ci_high = NA_real_,
          se_srs = NA_real_,
          n = n_in_mask,
          n_weighted = NA_real_
        )
      } else {
        cell <- .quantile_woodruff_cell(
          design,
          x_col,
          active_domain,
          prob,
          conf_level,
          degf_w,
          ctx,
          call = call
        )
      }
      cell$label <- prob_labels[[pi]]
      cell$degf <- degf_w
      rows[[pi]] <- cell
    }
    # Small cell check: once per combo (n is the same across all probs)
    list(rows = rows, check_n = n_d_combo)
  })

  list(
    cell = loop$cell,
    small_ns = loop$small_ns,
    quantile = .cell_col(loop, "label", character(0)),
    estimate = .cell_col(loop, "estimate", numeric(0)),
    se = .cell_col(loop, "se", numeric(0)),
    ci_low = .cell_col(loop, "ci_low", numeric(0)),
    ci_high = .cell_col(loop, "ci_high", numeric(0)),
    n = .cell_col(loop, "n", integer(0)),
    n_weighted = .cell_col(loop, "n_weighted", numeric(0)),
    df = .cell_col(loop, "degf", numeric(0))
  )
}
