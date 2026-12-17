# Round-2 cell engine: the per-cell loops of get_means(), get_totals(),
# get_ratios() and get_freqs() replaced by one pass over the rows for all
# cells at once. A measurement aid, not a proposed diff.
#
# Source after round2-setup.R. Every function here runs in the surveycore
# namespace (environment set at the end), so it calls the package helpers
# directly.
#
# The idea, Taylor route. A cell's influence column is zero outside the cell.
# .svy_onestage() first sums each column by PSU. So the PSU x cell totals can
# be made with one rowsum() over the domain rows, keyed by (cell, PSU), and
# the variance step then runs on a P x G matrix in place of an n x G one.
# Inside one PSU, rowsum() adds the same nonzero values in the same row order
# as the package does, so the PSU totals are the same bits.
#
# The idea, replicate route. The per-replicate totals of every cell are one
# rowsum() of the replicate matrix by cell id, in place of one n x R
# crossprod() per cell.

# ── Cells ────────────────────────────────────────────────────────────────────

# The cells of .build_group_cells(), as one integer id per row (0 = in no
# cell) and the sorted combos. No data-frame row subset, so no row-name
# duplicate check.
pr_cells <- function(data, group_vars, domain_mask, na.rm) {
  n <- length(domain_mask)
  dom_rows <- which(domain_mask)
  cols <- lapply(group_vars, function(v) data[[v]][dom_rows])
  names(cols) <- group_vars
  if (na.rm) {
    bad <- Reduce(`|`, lapply(cols, is.na))
    if (any(bad)) {
      keep <- !bad
      dom_rows <- dom_rows[keep]
      cols <- lapply(cols, function(cl) cl[keep])
    }
  }
  key <- vctrs::new_data_frame(cols)
  gid <- vctrs::vec_group_id(key)
  first <- vctrs::vec_unique_loc(gid)
  ccols <- lapply(cols, function(cl) cl[first])
  ord <- do.call(order, c(unname(ccols), list(na.last = TRUE)))
  rank <- integer(length(ord))
  rank[ord] <- seq_along(ord)
  combos <- vctrs::new_data_frame(lapply(ccols, function(cl) cl[ord]))
  combos <- as.data.frame(combos)
  id <- integer(n)
  id[dom_rows] <- rank[gid]
  list(combos = combos, id = id, G = length(ord))
}

# ── Taylor: PSU frame and PSU x cell totals ────────────────────────────────

# One row per stage-1 PSU: its stratum, sampsize and popsize. NULL when the
# design has a later stage that .svy_multistage() recurses into (popsize
# present and more than one stage); the caller then falls back.
pr_psu_frame <- function(mats) {
  if (!is.null(mats$fpcs$popsize) && ncol(mats$clusters_mat) > 1L) {
    return(NULL)
  }
  psu <- mats$clusters_mat[, 1L]
  n <- length(psu)
  P <- max(psu)
  first <- integer(P)
  first[rev(psu)] <- rev(seq_len(n))
  list(
    psu = psu,
    P = P,
    strata = mats$strata_mat[first, 1L],
    nPSU = mats$fpcs$sampsize[first, 1L],
    fpc = if (!is.null(mats$fpcs$popsize)) mats$fpcs$popsize[first, 1L]
  )
}

# P x K matrix of the sums of `vals` (vector or matrix with K columns of one
# value per selected row, or one column keyed by `cell`) by PSU and cell.
# rows: the selected rows; cell: their cell id 1..K.
pr_psu_cell_totals <- function(vals, rows, cell, pf, K) {
  P <- pf$P
  # Option round2.psu_method = "c2": the key is formed inside the C loop.
  if (identical(getOption("round2.psu_method"), "c2")) {
    return(.Call("psu_cell_sums", as.double(vals), as.integer(rows),
      as.integer(cell), as.integer(pf$psu), as.integer(P), as.integer(K),
      PACKAGE = "round2_kernels"))
  }
  key <- (cell - 1L) * P + pf$psu[rows]
  # Option round2.psu_method = "c": the dense key needs no hash; one C pass
  # (group_sums) adds each row into its slot, in row order as rowsum() does.
  if (identical(getOption("round2.psu_method"), "c")) {
    s <- .Call("group_sums", as.double(vals), as.integer(key),
      as.integer(P * K), PACKAGE = "round2_kernels")
    return(matrix(s, P, K))
  }
  # Pad with one zero for each key so rowsum() returns every key in order.
  s <- rowsum(c(vals, numeric(P * K)), c(key, seq_len(P * K)), reorder = TRUE)
  matrix(s, P, K)
}

# The k x k Taylor variance of P x k PSU totals: .svy_onestage() on the PSU
# frame. Each PSU is one row, so its own rowsum() by PSU changes nothing.
pr_taylor_v <- function(Z, pf, lonely.psu) {
  v <- .svy_onestage(
    Z,
    pf$strata,
    seq_len(pf$P),
    pf$nPSU,
    pf$fpc,
    lonely.psu = lonely.psu,
    stage = 1L
  )
  v
}

# .srs_mean_var() of every cell at once. y, w: values on the selected rows;
# g: their cell id 1..G; n_rule: "nonzero" counts rows with w != 0 (Taylor),
# "rows" counts every row (replicate).
# G x k sums of the columns of x by dense key g (1..G), every key present.
# Option round2.psu_method = "c": the C group_sums() pass, no hash.
# Otherwise rowsum() and a fill, as before.
pr_dense_sums <- function(x, g, G) {
  if (getOption("round2.psu_method", "") %in% c("c", "c2")) {
    x <- if (is.matrix(x)) x else matrix(x, ncol = 1L)
    storage.mode(x) <- "double"
    return(.Call("group_sums", x, as.integer(g), as.integer(G),
      PACKAGE = "round2_kernels"))
  }
  s <- rowsum(x, g, reorder = TRUE)
  out <- matrix(0, G, NCOL(x))
  out[as.integer(rownames(s)), ] <- s
  out
}

pr_srs_var <- function(y, w, g, G, n_rule = "nonzero") {
  # Option round2.srs_method = "c": both passes in C, no temporaries.
  if (identical(getOption("round2.srs_method"), "c")) {
    return(.Call("srs_var_cells", as.double(y), as.double(w), as.integer(g),
      as.integer(G), n_rule == "nonzero", PACKAGE = "round2_kernels"))
  }
  n_g <- if (n_rule == "nonzero") {
    tabulate(g[w != 0], nbins = G)
  } else {
    tabulate(g, nbins = G)
  }
  sums <- pr_dense_sums(cbind(w, w * y), g, G)
  W <- sums[, 1L]
  WY <- sums[, 2L]
  ybar <- WY / W
  dev <- w * (y - ybar[g])^2
  S <- pr_dense_sums(dev, g, G)[, 1L]
  out <- n_g / (n_g - 1) * S / W / n_g
  out[n_g < 2L] <- NA_real_
  out
}

# ── Means, Taylor ──────────────────────────────────────────────────────────

# Every cell's mean, SE, SRS SE, n, weighted n and the joint vcov on a
# Taylor design. id: cell id per row (0 = none), already domain-restricted.
# Returns NULL when the input needs the package path (calibration,
# non-finite values, a recursed stage).
pr_means_taylor <- function(design, y_all, id, G, ctx, na.rm) {
  if (!is.null(design@calibration) && length(design@calibration) > 0L) {
    return(NULL)
  }
  pf <- pr_psu_frame(ctx$mats)
  if (is.null(pf)) {
    return(NULL)
  }
  w_all <- design@data[[design@variables$weights]]
  sel <- id > 0L
  if (na.rm) {
    sel <- sel & !is.na(y_all)
  }
  rows <- which(sel)
  g <- id[rows]
  y <- y_all[rows]
  w <- w_all[rows]
  n_g <- tabulate(g, nbins = G)
  sums <- pr_dense_sums(cbind(w, w * y), g, G)
  N_g <- sums[, 1L]
  ybar <- sums[, 2L] / N_g
  live <- n_g > 0L & N_g > 0
  mean <- ifelse(live, ybar, NA_real_)
  infl <- w * (y - ybar[g]) / N_g[g]
  if (!all(is.finite(infl[live[g]]))) {
    return(NULL)
  }
  Z <- pr_psu_cell_totals(infl, rows, g, pf, G)
  v_all <- matrix(NA_real_, G, G)
  if (any(live)) {
    v <- pr_taylor_v(Z[, live, drop = FALSE], pf, ctx$lonely.psu)
    v_all[live, live] <- v
  }
  se <- rep(NA_real_, G)
  se[live] <- sqrt(pmax(0, diag(v_all)[live]))
  srs <- pr_srs_var(y, w, g, G)
  list(
    mean = mean,
    se = se,
    se_srs = ifelse(live, sqrt(srs), NA_real_),
    n = n_g,
    n_weighted = ifelse(live, N_g, 0),
    v = v_all,
    live = live
  )
}

# ── Means, replicate ───────────────────────────────────────────────────────

# Per-replicate cell totals: G x R matrices N (weights) and Y (weights * y).
# method:
#   "plain"     as.matrix() of the replicate columns (no row subset), then
#               one crossprod() with (indicator, y) when G = 1, else two
#               rowsum() calls keyed by cell (0 = no cell, dropped).
#   "unlist"    the first version: the selected rows copied column by column
#               with unlist(), then two rowsum() calls. Slower; kept as a
#               measured idea.
#   "crossprod" one BLAS product with an n x 2G indicator matrix.
#   "sparse"    Matrix::crossprod() with a sparse n x 2G indicator matrix.
#   "c"         the C kernel rep_cell_sums(): one pass over each replicate
#               column, read in place, both sums at once.
pr_rep_totals <- function(design, rows, g, y, G, method = "plain") {
  rw <- design@variables$repweights
  n <- nrow(design@data)
  if (method %in% c("plain", "c")) {
    key <- integer(n)
    key[rows] <- g
    ysel <- numeric(n)
    ysel[rows] <- y
    if (method == "c") {
      cols <- unclass(design@data[rw])
      # Option round2.fused_check: the finite check of every replicate value
      # in the same C pass; on a non-finite value the package check runs
      # here and raises its error.
      if (isTRUE(getOption("round2.fused_check"))) {
        tot <- .Call("rep_cell_sums_chk", PACKAGE = "round2_kernels", cols,
          key, as.integer(G), ysel)
        if (isTRUE(attr(tot, "nonfinite"))) {
          orig_validate_repweights_finite(design@data, rw)
        }
      } else {
        tot <- .Call("rep_cell_sums", PACKAGE = "round2_kernels", cols, key,
          as.integer(G), ysel)
      }
      R <- length(rw)
      return(list(N = tot[, seq_len(R), drop = FALSE],
        Y = tot[, R + seq_len(R), drop = FALSE]))
    }
    W <- as.matrix(design@data[rw])
    if (G == 1L) {
      tot <- crossprod(cbind(as.numeric(key > 0L), ysel), W)
      return(list(N = tot[1L, , drop = FALSE], Y = tot[2L, , drop = FALSE]))
    }
    sN <- rowsum(W, key, reorder = TRUE)
    sY <- rowsum(W * ysel, key, reorder = TRUE)
    ids <- as.integer(rownames(sN))
    keep <- ids > 0L
    N <- matrix(0, G, ncol(W))
    Y <- matrix(0, G, ncol(W))
    N[ids[keep], ] <- sN[keep, , drop = FALSE]
    Y[ids[keep], ] <- sY[keep, , drop = FALSE]
    return(list(N = N, Y = Y))
  }
  if (method == "crossprod") {
    W <- as.matrix(design@data[, rw, drop = FALSE])
    M <- matrix(0, nrow(W), 2L * G)
    M[cbind(rows, g)] <- 1
    M[cbind(rows, G + g)] <- y
    tot <- crossprod(M, W)
    return(list(N = tot[seq_len(G), , drop = FALSE], Y = tot[G + seq_len(G), ,
      drop = FALSE]))
  }
  # Only the selected rows, one copy, straight from the columns.
  Wd <- matrix(
    unlist(lapply(design@data[rw], function(cl) cl[rows]), use.names = FALSE),
    nrow = length(rows)
  )
  if (method == "sparse") {
    M <- Matrix::sparseMatrix(
      i = c(seq_along(rows), seq_along(rows)),
      j = c(g, G + g),
      x = c(rep(1, length(rows)), y),
      dims = c(length(rows), 2L * G)
    )
    tot <- as.matrix(Matrix::crossprod(M, Wd))
    return(list(N = tot[seq_len(G), , drop = FALSE], Y = tot[G + seq_len(G), ,
      drop = FALSE]))
  }
  N <- matrix(0, G, ncol(Wd))
  Y <- matrix(0, G, ncol(Wd))
  sN <- rowsum(Wd, g, reorder = TRUE)
  ids <- as.integer(rownames(sN))
  N[ids, ] <- sN
  Y[ids, ] <- rowsum(Wd * y, g, reorder = TRUE)
  list(N = N, Y = Y)
}

# Every cell's replicate mean, SE and joint vcov.
pr_means_rep <- function(design, y_all, id, G, na.rm, method = "plain") {
  vars <- design@variables
  w_all <- design@data[[vars$weights]]
  sel <- id > 0L
  if (na.rm) {
    sel <- sel & !is.na(y_all)
  }
  rows <- which(sel)
  g <- id[rows]
  y <- y_all[rows]
  w <- w_all[rows]
  n_g <- tabulate(g, nbins = G)
  sums <- matrix(0, G, 2L)
  s <- rowsum(cbind(w, w * y), g, reorder = TRUE)
  sums[as.integer(rownames(s)), ] <- s
  N_g <- sums[, 1L]
  ybar <- sums[, 2L] / N_g
  live <- n_g > 0L & N_g > 0
  tot <- pr_rep_totals(design, rows, g, y, G, method)
  theta <- ifelse(tot$N > 0, tot$Y / tot$N, NA_real_) # G x R
  R <- ncol(theta)
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1, R)
  if (anyNA(theta[live, , drop = FALSE])) {
    return(NULL)
  }
  centre <- if (isTRUE(vars$mse)) ybar else rowMeans(theta[, rscales > 0,
    drop = FALSE])
  dev <- theta - centre
  se <- sqrt(pmax(0, as.vector((dev^2) %*% rscales) * vars$scale))
  v_all <- matrix(NA_real_, G, G)
  dl <- dev[live, , drop = FALSE]
  v_all[live, live] <- (dl %*% (t(dl) * rscales)) * vars$scale
  srs <- pr_srs_var(y, w, g, G, n_rule = "rows")
  list(
    mean = ifelse(live, ybar, NA_real_),
    se = ifelse(live, se, NA_real_),
    se_srs = ifelse(live, sqrt(srs), NA_real_),
    n = n_g,
    n_weighted = ifelse(live, N_g, 0),
    v = v_all,
    live = live
  )
}

for (.nm in ls(pattern = "^pr_")) {
  f <- get(.nm)
  if (is.function(f)) {
    environment(f) <- sc_ns
    assign(.nm, f)
  }
}
rm(.nm, f)

# K x R sums of the replicate weights (times `mult` when given) by key k
# (1..K) over `rows`. Uses the method in option round2.rep_method: "plain"
# (as.matrix() of the columns, then rowsum() keyed by row, 0 = dropped) or
# "c" (rep_cell_sums(), the columns read in place).
pr_rep_rowsum <- function(design, rows, k, K, mult = NULL) {
  rw <- design@variables$repweights
  n <- nrow(design@data)
  key <- integer(n)
  key[rows] <- k
  m <- NULL
  if (!is.null(mult)) {
    m <- numeric(n)
    m[rows] <- mult
  }
  if (identical(getOption("round2.rep_method", "plain"), "c")) {
    tot <- .Call("rep_cell_sums", PACKAGE = "round2_kernels", unclass(design@data[rw]), key,
      as.integer(K), m)
    R <- length(rw)
    return(if (is.null(m)) tot else tot[, R + seq_len(R), drop = FALSE])
  }
  W <- as.matrix(design@data[rw])
  if (!is.null(m)) W <- W * m
  s <- rowsum(W, key, reorder = TRUE)
  ids <- as.integer(rownames(s))
  keep <- ids > 0L
  out <- matrix(0, K, ncol(W))
  out[ids[keep], ] <- s[keep, , drop = FALSE]
  out
}
environment(pr_rep_rowsum) <- sc_ns
