# Prototype get_quantiles(): every (cell, probability) pair from one sort of
# the domain rows and one rowsum() for the Woodruff CDF totals.
#
#   - One order(cell, y) in place of nine order() calls per cell (three
#     probabilities, three .wtd_qs() calls each). Within a cell, order() is
#     stable as the package's is, so the cumulative weights are the same bits.
#   - The CDF indicator I(y <= q_p) of every probability is a bucket b per
#     row (how many of the sorted probabilities' quantiles lie below y), so
#     one rowsum() keyed by (PSU, cell, b) or (cell, b) gives every Woodruff
#     total. The package runs one variance call per (cell, probability).
#   - Taylor df per cell from the stored codes, not from a data-frame subset
#     of every column. Replicate df per cell from a matrix row slice, not a
#     data-frame subset.
#
# na.rm = TRUE, Taylor and replicate designs; other calls go to the package.
# Source after round2-engine.R and round2-linear.R.

# .wtd_qs() on sorted values `ys` with their cumulative weights `cw`.
pr_wtd_qs_sorted <- function(ys, cw, p) {
  n <- length(ys)
  sw <- cw[n]
  pos <- findInterval(p * sw, cw)
  pos[pos == 0L] <- 1L
  wlow <- p - cw[pos] / sw
  ifelse(wlow <= 0 | pos == n, ys[pos], ys[pmin(pos + 1L, n)])
}

# Taylor df of each cell from codes: distinct (stratum, PSU) pairs minus
# distinct strata, as .degf_taylor() counts them.
pr_degf_taylor_cells <- function(design, mats, rows, g, G) {
  vars <- design@variables
  s <- mats$strata_mat[rows, 1L]
  n_g <- tabulate(g, nbins = G)
  count_unique <- function(key) {
    k2 <- (g - 1) * (max(key) + 1) + key
    tabulate(g[!duplicated(k2)], nbins = G)
  }
  out <- if (!is.null(vars$strata) && !is.null(vars$ids)) {
    p <- mats$clusters_mat[rows, 1L]
    count_unique((s - 1) * (max(p) + 1) + p) - count_unique(s)
  } else if (!is.null(vars$ids)) {
    count_unique(mats$clusters_mat[rows, 1L]) - 1L
  } else if (!is.null(vars$strata)) {
    n_g - count_unique(s)
  } else {
    n_g - 1L
  }
  pmax(1, out)
}

pr_quantiles_core <- function(design, x_col, cells, probs, conf_level, ctx,
  taylor) {
  vars <- design@variables
  G <- cells$G
  rows <- which(cells$id > 0L & !is.na(x_col))
  g <- cells$id[rows]
  y <- x_col[rows]
  w <- design@data[[vars$weights]][rows]
  if (any(w < 0)) {
    return(NULL)
  }
  P <- length(probs)
  pord <- order(probs)
  sp <- probs[pord]
  ord <- order(g, y)
  ys <- y[ord]
  ws <- w[ord]
  n_g <- tabulate(g, nbins = G)
  ends <- cumsum(n_g)
  starts <- ends - n_g + 1L
  qhat <- matrix(NA_real_, G, P) # in sorted-probability order
  b_sorted <- integer(length(rows))
  cw_list <- vector("list", G)
  for (gi in seq_len(G)) {
    if (n_g[gi] == 0L) next
    idx <- starts[gi]:ends[gi]
    cw <- cumsum(ws[idx])
    cw_list[[gi]] <- cw
    q <- pr_wtd_qs_sorted(ys[idx], cw, sp)
    qhat[gi, ] <- q
    m <- findInterval(q, ys[idx]) # rows with y <= q_p
    j <- seq_along(idx)
    b <- integer(length(idx))
    for (pi in seq_len(P)) b <- b + (j > m[pi])
    b_sorted[idx] <- b
  }
  b_row <- integer(length(rows))
  b_row[ord] <- b_sorted
  K <- G * (P + 1L)
  k <- (g - 1L) * (P + 1L) + b_row + 1L
  # cumulative over b: A_p = sum over b < p; B = sum over all b
  cum_mat <- matrix(0, P + 1L, P)
  for (pi in seq_len(P)) cum_mat[seq_len(pi), pi] <- 1
  N <- numeric(G)
  sN <- rowsum(w, g, reorder = TRUE)
  N[as.integer(rownames(sN))] <- sN
  Tw <- numeric(K)
  sW <- rowsum(w, k, reorder = TRUE)
  Tw[as.integer(rownames(sW))] <- sW
  se_p <- matrix(NA_real_, G, P)
  phat <- matrix(NA_real_, G, P)
  if (taylor) {
    pf <- pr_psu_frame(ctx$mats)
    if (is.null(pf) || (!is.null(design@calibration) &&
      length(design@calibration) > 0L)) {
      return(NULL)
    }
    Tp <- pr_psu_cell_totals(w, rows, k, pf, K) # P_psu x K
    Zs <- vector("list", G)
    for (gi in seq_len(G)) {
      if (n_g[gi] == 0L) next
      blk <- Tp[, (gi - 1L) * (P + 1L) + seq_len(P + 1L), drop = FALSE]
      A <- blk %*% cum_mat
      B <- rowSums(blk)
      ph <- colSums(A) / N[gi]
      phat[gi, ] <- ph
      Zs[[gi]] <- (A - outer(B, ph)) / N[gi]
    }
    live <- which(n_g > 0L)
    Z <- do.call(cbind, Zs[live])
    if (!all(is.finite(Z))) {
      return(NULL)
    }
    v <- pr_taylor_v(Z, pf, ctx$lonely.psu)
    se_p[live, ] <- matrix(sqrt(pmax(0, diag(v))), ncol = P, byrow = TRUE)
    degf <- pr_degf_taylor_cells(design, ctx$mats, rows, g, G)
  } else {
    R <- length(vars$repweights)
    Tr <- pr_rep_rowsum(design, rows, k, K)
    ranks <- pr_cell_ranks(design, rows, g, G)
    rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1, R)
    degf <- numeric(G)
    for (gi in seq_len(G)) {
      if (n_g[gi] == 0L) next
      blk <- Tr[(gi - 1L) * (P + 1L) + seq_len(P + 1L), , drop = FALSE]
      Ar <- crossprod(cum_mat, blk) # P x R
      Nr <- colSums(blk)
      ph <- as.vector(crossprod(cum_mat, Tw[(gi - 1L) * (P + 1L) +
        seq_len(P + 1L)])) / N[gi]
      phat[gi, ] <- ph
      theta <- sweep(Ar, 2L, Nr, function(a, b) ifelse(b > 0, a / b, NA))
      if (anyNA(theta)) {
        return(NULL)
      }
      centre <- if (isTRUE(vars$mse)) ph else rowMeans(theta[, rscales > 0,
        drop = FALSE])
      se_p[gi, ] <- sqrt(pmax(0, as.vector(((theta - centre)^2) %*%
        rscales) * vars$scale))
      degf[gi] <- max(1, ranks[gi] - 1)
    }
  }
  # Woodruff back-transformation, per cell and probability
  est <- ci_low <- ci_high <- se_q <- matrix(NA_real_, G, P)
  for (gi in seq_len(G)) {
    if (n_g[gi] == 0L) next
    idx <- starts[gi]:ends[gi]
    zc <- stats::qt((1 + conf_level) / 2, df = degf[gi])
    est[gi, ] <- qhat[gi, ]
    ok <- !is.na(phat[gi, ]) & !is.na(se_p[gi, ])
    pl <- pmax(0, phat[gi, ] - zc * se_p[gi, ])
    ph <- pmin(1, phat[gi, ] + zc * se_p[gi, ])
    lo <- pr_wtd_qs_sorted(ys[idx], cw_list[[gi]], pl)
    hi <- pr_wtd_qs_sorted(ys[idx], cw_list[[gi]], ph)
    ci_low[gi, ok] <- lo[ok]
    ci_high[gi, ok] <- hi[ok]
    se_q[gi, ok] <- ((hi - lo) / (2 * zc))[ok]
  }
  back <- order(pord) # sorted-probability order back to the user's order
  list(
    est = est[, back, drop = FALSE],
    se = se_q[, back, drop = FALSE],
    ci_low = ci_low[, back, drop = FALSE],
    ci_high = ci_high[, back, drop = FALSE],
    n = n_g,
    N = N,
    degf = degf
  )
}

pr_get_quantiles <- function(
  design, x, probs = c(0.25, 0.5, 0.75), group = NULL, variance = "ci",
  conf_level = 0.95, n_weighted = FALSE, decimals = NULL, min_cell_n = 30L,
  na.rm = TRUE, label_values = TRUE, label_vars = TRUE,
  name_style = "surveycore"
) {
  .check_unsupported_class(design, "get_quantiles")
  .validate_shared_args(variance, conf_level, name_style,
    decimals = decimals, na.rm = na.rm)
  if (!is.numeric(probs) || length(probs) == 0L || any(is.na(probs)) ||
    any(probs <= 0 | probs >= 1)) {
    bad_probs <- probs[is.na(probs) | probs <= 0 | probs >= 1]
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg probs} must be a non-empty numeric vector with all values ",
          "in (0, 1)."
        ),
        "i" = "Invalid value{?s}: {.val {bad_probs}}."
      ),
      class = "surveycore_error_invalid_probs"
    )
  }
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)
  fallback <- function() {
    if (isTRUE(getOption("round2.no_fallback"))) stop("fell back")
    get_quantiles(design, {{ x }}, probs = probs, group = {{ group }},
      variance = variance, conf_level = conf_level, n_weighted = n_weighted,
      decimals = decimals, min_cell_n = min_cell_n, na.rm = na.rm,
      label_values = label_values, label_vars = label_vars,
      name_style = name_style)
  }
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate)
  x_names <- .resolve_tidy_select(x_quo, design@data)
  if (length(x_names) != 1L || !na.rm || !(taylor || replicate)) {
    return(fallback())
  }
  x_name <- x_names[[1L]]
  x_col <- design@data[[x_name]]
  .check_numeric_variable(x_col, x_name, fn = "get_quantiles")
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  if (length(group_vars) > 0L) {
    for (gv in group_vars) {
      gv_vals <- design@data[[gv]][domain_mask]
      if (length(unique(gv_vals[!is.na(gv_vals)])) < 2L) {
        return(fallback()) # the package raises the single-level warning
      }
    }
    cells <- pr_cells(design@data, group_vars, domain_mask, na.rm)
  } else {
    cells <- list(combos = data.frame(), id = as.integer(domain_mask),
      G = 1L)
  }
  x_meta <- .extract_var_meta(design, x_name)
  ctx <- if (taylor) .cell_context(design)
  res <- pr_quantiles_core(design, x_col, cells, probs, conf_level, ctx,
    taylor)
  if (is.null(res)) {
    return(fallback())
  }
  G <- cells$G
  P <- length(probs)
  n_small <- sum(res$n > 0L & res$n < min_cell_n)
  if (n_small > 0L) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "{n_small} cell{?s} {?has/have} fewer than {min_cell_n} unweighted ",
          "observations. Estimates in these cells may be unreliable for ",
          "public reporting (AAPOR guidance)."
        )
      ),
      class = "surveycore_warning_small_cell"
    )
  }
  flat <- function(m) as.vector(t(m)) # cell-major, probability inner
  acc_estimate <- flat(res$est)
  acc_se <- flat(res$se)
  acc_ci_low <- flat(res$ci_low)
  acc_ci_high <- flat(res$ci_high)
  acc_n <- rep(res$n, each = P)
  acc_nw <- rep(ifelse(res$n > 0L, res$N, 0), each = P)
  acc_df <- rep(res$degf, each = P)
  var_cols <- list()
  if (!is.null(variance)) {
    if ("se" %in% variance) var_cols$se <- acc_se
    if ("var" %in% variance) var_cols$var <- acc_se^2
    if ("cv" %in% variance) {
      cv <- acc_se / acc_estimate
      is_undef <- !is.na(acc_estimate) & acc_estimate <= 0
      n_undef <- sum(is_undef)
      if (n_undef > 0L) {
        cv[is_undef] <- NA_real_
        cli::cli_warn(
          c(
            "!" = paste0(
              '{.arg variance = "cv"} is undefined for {n_undef} ',
              "cell{?s} where the estimate is 0 or negative."
            ),
            "i" = "{.code cv} set to {.code NA} for those cells."
          ),
          class = "surveycore_warning_cv_undefined"
        )
      }
      var_cols$cv <- cv
    }
    if ("ci" %in% variance) {
      var_cols$ci_low <- acc_ci_low
      var_cols$ci_high <- acc_ci_high
    }
    if ("moe" %in% variance) var_cols$moe <- (acc_ci_high - acc_ci_low) / 2
    if ("deff" %in% variance) {
      var_cols$deff <- rep(NA_real_, length(acc_estimate))
    }
  }
  col_vecs <- list(
    quantile = rep(paste0("p", round(probs * 100)), times = G),
    estimate = acc_estimate
  )
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- acc_n
  if (isTRUE(n_weighted)) col_vecs$n_weighted <- acc_nw
  groups_df <- if (length(group_vars) > 0L) {
    gd <- cells$combos[rep(seq_len(G), each = P), , drop = FALSE]
    rownames(gd) <- NULL
    .apply_group_labels(gd, group_vars, design, label_values)
  } else {
    data.frame()
  }
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    probs = probs,
    group = .build_group_meta(design, group_vars),
    x = stats::setNames(list(x_meta), x_name)
  )
  result <- .make_result_tibble(col_vecs, groups_df, "survey_quantiles",
    design, meta_args, QUANTILES_META_KEYS, estimate_cols = c("estimate"),
    statistic = "quantile")
  sr <- attr(result, ".survey_result")
  if (taylor) sr$df <- acc_df
  sr$ci <- matrix(c(acc_ci_low, acc_ci_high), ncol = 2L,
    dimnames = list(names(stats::coef(result)), c("ci_low", "ci_high")))
  sr$conf_level <- conf_level
  attr(result, ".survey_result") <- sr
  if (!is.null(decimals)) result <- .apply_decimals(result, decimals)
  .apply_name_style(result, name_style)
}

for (.nm in c("pr_wtd_qs_sorted", "pr_degf_taylor_cells",
  "pr_quantiles_core", "pr_get_quantiles")) {
  f <- get(.nm)
  environment(f) <- sc_ns
  assign(.nm, f)
}
rm(.nm, f)

# ── Per-cell replicate rank without the W[rows, ] copy ───────────────────────
#
# .repweights_rank() per cell copies W[rows_c, ] (n_c x R), squares it for
# the column norms, then builds the Gram matrix of 20 R spread rows. Here:
#   col_sq   all cells at once: rowsum(W * W) ("plain") or one C pass over
#            the columns in place ("c", long double sums as colSums()).
#   gram     crossprod() of the 20 R spread rows only, read from the columns.
# The keep/drop loop is .gram_rank()'s. A cell falls back to
# .repweights_rank(W[rows_c, ]) when n_c < 40 R, when a column norm is zero
# or out of range, when a decision is not proved, or when any column is
# dropped (the drop proof needs every row). Option round2.rank_method:
# "package" (the old per-cell call), "plain" or "c".
pr_gram_keep_rank <- function(gram, col_sq, tol, n) {
  nonzero <- which(col_sq > 0)
  col_norm <- sqrt(col_sq[nonzero])
  corr <- gram[nonzero, nonzero, drop = FALSE] / tcrossprod(col_norm)
  noise <- 100 * (sqrt(n) + ncol(gram)) * .Machine$double.eps
  n_col <- length(nonzero)
  upper <- matrix(0, n_col, n_col)
  kept <- integer(0)
  for (j in seq_len(n_col)) {
    k <- length(kept)
    if (k == 0L) {
      proj <- numeric(0)
      coef <- numeric(0)
    } else {
      upper_k <- upper[seq_len(k), seq_len(k), drop = FALSE]
      proj <- backsolve(upper_k, corr[kept, j], transpose = TRUE)
      coef <- backsolve(upper_k, proj)
    }
    resid2 <- corr[j, j] - sum(proj^2)
    if (resid2 > tol^2 + noise * (1 + sum(abs(coef)))^2) {
      upper[seq_len(k), k + 1L] <- proj
      upper[k + 1L, k + 1L] <- sqrt(resid2)
      kept <- c(kept, j)
    } else {
      return(NA_integer_) # a drop or an unproved decision: full route
    }
  }
  length(kept)
}

pr_cell_ranks <- function(design, rows, g, G, tol = 1e-5) {
  rw <- design@variables$repweights
  R <- length(rw)
  method <- getOption("round2.rank_method", "plain")
  rows_by <- split(rows, factor(g, levels = seq_len(G)))
  W <- NULL
  get_W <- function() {
    if (is.null(W)) W <<- as.matrix(design@data[rw])
    W
  }
  if (method == "package") {
    return(vapply(unname(rows_by), function(r) {
      if (length(r) == 0L) return(NA_real_)
      .repweights_rank(get_W()[r, , drop = FALSE])
    }, numeric(1L)))
  }
  cols <- unclass(design@data[rw])
  if (method == "c" && !all(vapply(cols, is.double, logical(1L)))) {
    method <- "plain"
  }
  if (method == "pattern") {
    pat <- getOption("round2.pattern")
    Q <- pat$Q
    key <- (g - 1L) * Q + pat$pid[rows]
    s2 <- rowsum(c(pat$w[rows]^2, numeric(Q * G)), c(key, seq_len(Q * G)),
      reorder = TRUE)
    sq <- crossprod(matrix(s2, Q, G), pat$Fm^2)
  } else if (method == "c") {
    key <- integer(nrow(design@data))
    key[rows] <- g
    sq <- .Call("rep_cell_sumsq", cols, key, G, PACKAGE = "round2_kernels")
  } else {
    Wr <- get_W()[rows, , drop = FALSE]
    sq <- rowsum(Wr * Wr, factor(g, levels = seq_len(G)), reorder = TRUE)
  }
  out <- numeric(G)
  for (gi in seq_len(G)) {
    r <- rows_by[[gi]]
    n <- length(r)
    if (n == 0L) {
      out[gi] <- NA_real_
      next
    }
    col_sq <- sq[gi, ]
    zero <- col_sq == 0
    ok <- n >= 40L * R && !any(zero) && all(is.finite(col_sq)) &&
      all(col_sq > 1e-200 & col_sq < 1e200)
    rank <- NA_integer_
    if (ok) {
      sub <- r[unique(round(seq(1, n, length.out = 20L * R)))]
      Ws <- vapply(cols, function(x) as.double(x[sub]), numeric(length(sub)))
      if (length(sub) == 1L) Ws <- matrix(Ws, nrow = 1L)
      rank <- pr_gram_keep_rank(crossprod(Ws), col_sq, tol, n)
    }
    out[gi] <- if (is.na(rank)) {
      .repweights_rank(get_W()[r, , drop = FALSE])
    } else {
      rank
    }
  }
  out
}
environment(pr_gram_keep_rank) <- sc_ns
environment(pr_cell_ranks) <- sc_ns
