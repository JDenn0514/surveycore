# Round-2 second pass: get_corr() through the cell engine.
#
# Today get_corr() loops over cells and, in each, over pairs; every (cell,
# pair) makes its own pass over the rows, its own PSU frame and its own
# .svy_onestage() call. Here (pr_corr_try()):
#   - per pair, the cell sums and the centred second moments come from dense
#     keyed sums over all cells at once (pr_dense_sums());
#   - Taylor: the three influence columns of every (cell, pair) go into one
#     PSU x (3 x pairs x cells) matrix, and one .svy_onestage() call gives
#     every 3 x 3 block;
#   - replicate with the replicate pattern: the six product totals of every
#     (cell, pair) come from one sum by (cell, pattern) and a Q x R product.
# A (cell, pair) with fewer than 2 rows, no weight or a non-finite value
# goes through the package's .corr_vcov_pair(), as today. Other designs,
# calibration and non-Pearson methods run the package loop unchanged.
#
# pr_build_group_cells() is .build_group_cells() without the data-frame row
# subset: the group columns are sliced as vectors. Its output is identical
# (checked in 30-corr-engine.R).
#
# pr_make_get_corr(cells, engine) returns get_corr() with the two calls
# swapped in, each optional.

pr_build_group_cells <- function(data, group_vars, domain_mask, na.rm) {
  dom_rows <- which(domain_mask)
  cols <- lapply(data[group_vars], function(cl) cl[dom_rows])
  if (!all(vapply(cols, function(cl) is.atomic(cl) && is.null(dim(cl)),
    logical(1L)))) {
    return(.build_group_cells(data, group_vars, domain_mask, na.rm))
  }
  if (na.rm) {
    keep <- Reduce(`&`, lapply(cols, function(cl) !is.na(cl)))
    dom_rows <- dom_rows[keep]
    cols <- lapply(cols, function(cl) cl[keep])
  }
  dd <- vctrs::new_data_frame(cols, n = length(dom_rows))
  locs <- vctrs::vec_group_loc(dd)$loc
  first <- vapply(locs, `[[`, integer(1L), 1L)
  combos <- vctrs::new_data_frame(lapply(cols, function(cl) cl[first]),
    n = length(first))
  ord <- do.call(order, c(unname(as.list(combos)), list(na.last = TRUE)))
  combos <- vctrs::new_data_frame(lapply(combos, function(cl) cl[ord]),
    n = length(ord))
  combos <- as.data.frame(combos)
  rows <- lapply(locs[ord], function(loc) dom_rows[loc])
  list(combos = combos, rows = rows)
}

# Third pass: the group cells from the factor codes, with no hash. When
# every group column is a factor, the cell key is the mixed-radix number of
# the codes (leftmost column most significant), so the keys present, in
# ascending order, are the cells in the package's sort order. The rows of
# each cell come from one split() on the dense cell id (a counting pass);
# split() keeps row order, as vec_group_loc() does. Other column types, or
# NA codes with na.rm = FALSE, use pr_build_group_cells().
pr_build_group_cells_codes <- function(data, group_vars, domain_mask,
  na.rm) {
  dom_rows <- which(domain_mask)
  cols <- lapply(data[group_vars], function(cl) cl[dom_rows])
  if (!all(vapply(cols, is.factor, logical(1L)))) {
    return(pr_build_group_cells(data, group_vars, domain_mask, na.rm))
  }
  codes <- lapply(cols, unclass)
  if (na.rm) {
    keep <- Reduce(`&`, lapply(codes, function(cd) !is.na(cd)))
    if (!all(keep)) {
      dom_rows <- dom_rows[keep]
      cols <- lapply(cols, function(cl) cl[keep])
      codes <- lapply(codes, function(cd) cd[keep])
    }
  } else if (any(vapply(codes, anyNA, logical(1L)))) {
    return(pr_build_group_cells(data, group_vars, domain_mask, na.rm))
  }
  nl <- vapply(cols, nlevels, integer(1L))
  span <- prod(as.numeric(nl))
  if (span > 1e7) {
    return(pr_build_group_cells(data, group_vars, domain_mask, na.rm))
  }
  key <- rep(1L, length(dom_rows))
  stride <- 1L
  for (j in rev(seq_along(codes))) {
    key <- key + (as.integer(codes[[j]]) - 1L) * stride
    stride <- stride * nl[[j]]
  }
  present <- which(tabulate(key, nbins = as.integer(span)) > 0L)
  lut <- integer(span)
  lut[present] <- seq_along(present)
  g <- lut[key]
  G <- length(present)
  rows <- split(dom_rows, structure(g, levels = as.character(seq_len(G)),
    class = "factor"))
  names(rows) <- NULL
  # The first row of each cell: write positions in reverse, so the first
  # write that remains is the first row.
  n_d <- length(g)
  pos <- integer(G)
  pos[g[n_d:1L]] <- n_d:1L
  combos <- vctrs::new_data_frame(lapply(cols, function(cl) cl[pos]),
    n = length(pos))
  list(combos = as.data.frame(combos), rows = rows)
}

pr_corr_try <- function(design, x_names, pairs_i, pairs_j, group_vars,
  group_cells, domain_mask, na.rm, mats, method) {
  if (!identical(method, "pearson")) return(NULL)
  taylor <- S7::S7_inherits(design, survey_taylor)
  pattern <- S7::S7_inherits(design, survey_replicate) &&
    exists("pr_pattern_active") && pr_pattern_active()
  if (!taylor && !pattern && S7::S7_inherits(design, survey_replicate) &&
    identical(getOption("round2.rep_method"), "c") && length(group_vars) == 0L) {
    return(pr_corr_rep_c_all(design, x_names, pairs_i, pairs_j, domain_mask,
      na.rm, mats))
  }
  if (!taylor && !pattern) return(NULL)
  if (!is.null(design@calibration) && length(design@calibration) > 0L) {
    return(NULL)
  }
  data <- design@data
  n <- nrow(data)
  grouped <- length(group_vars) > 0L
  if (grouped) {
    G <- length(group_cells$rows)
    cid <- integer(n)
    for (ci in seq_len(G)) cid[group_cells$rows[[ci]]] <- ci
  } else {
    G <- 1L
    cid <- as.integer(domain_mask)
  }
  if (taylor) {
    pf <- pr_psu_frame(mats)
    if (is.null(pf)) return(NULL)
  } else {
    pat <- getOption("round2.pattern")
    vars <- design@variables
  }
  w_all <- data[[design@variables$weights]]
  K <- length(pairs_i)
  stats_k <- vector("list", K)
  Zs <- vector("list", K)
  for (k in seq_len(K)) {
    x_all <- data[[x_names[[pairs_i[[k]]]]]]
    y_all <- data[[x_names[[pairs_j[[k]]]]]]
    sel <- cid > 0L
    if (na.rm) sel <- sel & !is.na(x_all) & !is.na(y_all)
    rows <- which(sel)
    xs <- x_all[rows]
    ys <- y_all[rows]
    if (anyNA(xs) || anyNA(ys)) return(NULL)
    g <- cid[rows]
    ws <- w_all[rows]
    n_d <- tabulate(g, nbins = G)
    S1 <- pr_dense_sums(cbind(ws, ws * xs, ws * ys), g, G)
    W_d <- S1[, 1L]
    xbar <- S1[, 2L] / W_d
    ybar <- S1[, 3L] / W_d
    cx <- xs - xbar[g]
    cy <- ys - ybar[g]
    S2 <- pr_dense_sums(cbind(ws * cx^2, ws * cx * cy, ws * cy^2), g, G)
    a <- S2[, 1L] / W_d
    b <- S2[, 2L] / W_d
    cc <- S2[, 3L] / W_d
    if (taylor) {
      infl <- cbind(
        ws * (cx^2 - a[g]) / W_d[g],
        ws * (cx * cy - b[g]) / W_d[g],
        ws * (cy^2 - cc[g]) / W_d[g]
      )
      fin <- pr_dense_sums(as.numeric(!is.finite(rowSums(infl))), g, G)[, 1L]
      bad <- n_d < 2L | !(W_d > 0) | fin > 0
      infl[!is.finite(infl)] <- 0
      # P x (3 G): columns (j, cell) with j fastest.
      Z <- vapply(seq_len(3L), function(j) {
        pr_psu_cell_totals(infl[, j], rows, g, pf, G)
      }, matrix(0, pf$P, G))
      Zs[[k]] <- matrix(aperm(Z, c(1L, 3L, 2L)), pf$P, 3L * G)
    } else {
      M <- cbind(1, cx, cy, cx^2, cx * cy, cy^2)
      bad <- n_d < 2L | !(W_d > 0) |
        pr_dense_sums(as.numeric(!is.finite(rowSums(M))), g, G)[, 1L] > 0
      M[!is.finite(M)] <- 0
      Q <- pat$Q
      key <- (g - 1L) * Q + pat$pid[rows]
      A <- if (identical(getOption("round2.psu_method"), "c")) {
        .Call("group_sums", ws * M, as.integer(key), as.integer(Q * G),
          PACKAGE = "round2_kernels")
      } else {
        rowsum(rbind(ws * M, matrix(0, Q * G, 6L)),
          c(key, seq_len(Q * G)), reorder = TRUE)
      }
      # For each cell, the R x 6 replicate totals.
      Zs[[k]] <- lapply(seq_len(G), function(ci) {
        crossprod(pat$Fm, A[(ci - 1L) * Q + seq_len(Q), , drop = FALSE])
      })
    }
    stats_k[[k]] <- list(a = a, b = b, c = cc, n = n_d, W = W_d, bad = bad)
  }
  if (taylor) {
    V <- pr_taylor_v(do.call(cbind, Zs), pf,
      getOption("survey.lonely.psu", "remove"))
  } else {
    rscales <- if (!is.null(vars$rscales)) vars$rscales else
      rep(1L, ncol(pat$Fm))
  }
  results <- vector("list", G)
  for (ci in seq_len(G)) {
    res_ci <- vector("list", K)
    for (k in seq_len(K)) {
      st <- stats_k[[k]]
      if (st$bad[ci]) {
        dom <- if (grouped) {
          as.numeric(.cell_mask(group_cells$rows[[ci]], n))
        } else {
          as.numeric(domain_mask)
        }
        vco <- .corr_vcov_pair(design, x_names[[pairs_i[[k]]]],
          x_names[[pairs_j[[k]]]], dom, na.rm, mats = mats)
      } else {
        if (taylor) {
          idx <- (k - 1L) * 3L * G + (ci - 1L) * 3L + seq_len(3L)
          sigma <- V[idx, idx, drop = FALSE]
        } else {
          S <- Zs[[k]][[ci]]
          Wr <- S[, 1L]
          mx <- S[, 2L] / Wr
          my <- S[, 3L] / Wr
          rep_abc <- cbind(S[, 4L] / Wr - mx^2, S[, 5L] / Wr - mx * my,
            S[, 6L] / Wr - my^2)
          rep_abc[!(Wr > 0), ] <- NA_real_
          if (anyNA(rep_abc)) return(NULL)
          sigma <- .svy_rep_vcov(rep_abc, vars$scale, rscales,
            mse = isTRUE(vars$mse), coef = c(st$a[ci], st$b[ci], st$c[ci]))
        }
        dimnames(sigma) <- list(c("a", "b", "c"), c("a", "b", "c"))
        vco <- list(a = st$a[ci], b = st$b[ci], c = st$c[ci], sigma = sigma,
          n = st$n[ci], n_weighted = st$W[ci])
      }
      res_ci[[k]] <- .corr_pair_result(vco)
    }
    results[[ci]] <- res_ci
  }
  results
}

# Replicate, general weights, ungrouped: the six product columns of every
# pair in one n x (6 pairs) matrix (zero on the rows a pair drops), and one
# C pass over the replicate columns (cols_crossprod) for all pairs, in place
# of one pass per pair.
pr_corr_rep_c_all <- function(design, x_names, pairs_i, pairs_j, domain_mask,
  na.rm, mats) {
  data <- design@data
  vars <- design@variables
  w_all <- data[[vars$weights]]
  rows <- which(domain_mask)
  K <- length(pairs_i)
  M <- matrix(0, length(rows), 6L * K)
  st <- vector("list", K)
  for (k in seq_len(K)) {
    x <- data[[x_names[[pairs_i[[k]]]]]][rows]
    y <- data[[x_names[[pairs_j[[k]]]]]][rows]
    keep <- if (na.rm) !is.na(x) & !is.na(y) else rep(TRUE, length(rows))
    if (anyNA(x[keep]) || anyNA(y[keep])) return(NULL)
    ws <- w_all[rows][keep]
    xs <- x[keep]
    ys <- y[keep]
    W_d <- sum(ws)
    if (sum(keep) < 2L || !(W_d > 0)) return(NULL)
    xbar <- sum(ws * xs) / W_d
    ybar <- sum(ws * ys) / W_d
    cx <- xs - xbar
    cy <- ys - ybar
    st[[k]] <- list(a = sum(ws * cx^2) / W_d, b = sum(ws * cx * cy) / W_d,
      c = sum(ws * cy^2) / W_d, n = sum(keep), W = W_d)
    M[keep, (k - 1L) * 6L + seq_len(6L)] <- cbind(1, cx, cy, cx^2, cx * cy,
      cy^2)
  }
  if (!all(is.finite(M))) return(NULL)
  S_raw <- .Call("cols_crossprod", unclass(data[vars$repweights]), rows, M,
    PACKAGE = "round2_kernels")
  if (isTRUE(attr(S_raw, "neg"))) return(NULL)
  S_all <- t(S_raw)
  rscales <- if (!is.null(vars$rscales)) vars$rscales else
    rep(1L, nrow(S_all))
  res <- vector("list", K)
  for (k in seq_len(K)) {
    S <- S_all[, (k - 1L) * 6L + seq_len(6L), drop = FALSE]
    Wr <- S[, 1L]
    mx <- S[, 2L] / Wr
    my <- S[, 3L] / Wr
    rep_abc <- cbind(S[, 4L] / Wr - mx^2, S[, 5L] / Wr - mx * my,
      S[, 6L] / Wr - my^2)
    rep_abc[!(Wr > 0), ] <- NA_real_
    if (anyNA(rep_abc)) return(NULL)
    sigma <- .svy_rep_vcov(rep_abc, vars$scale, rscales,
      mse = isTRUE(vars$mse), coef = c(st[[k]]$a, st[[k]]$b, st[[k]]$c))
    res[[k]] <- .corr_pair_result(list(a = st[[k]]$a, b = st[[k]]$b,
      c = st[[k]]$c, sigma = sigma, n = st[[k]]$n, n_weighted = st[[k]]$W))
  }
  list(res)
}
environment(pr_corr_rep_c_all) <- sc_ns

# get_corr() with .build_group_cells() and the cell/pair loop swapped.
pr_make_get_corr <- function(cells = TRUE, engine = TRUE) {
  f <- sc_ns$get_corr
  b <- body(f)
  loop_new <- quote({
    .pr_res <- pr_corr_try(design, x_names, pairs_i, pairs_j, group_vars,
      if (length(group_vars) > 0L) group_cells, domain_mask, na.rm, mats,
      method)
    if (is.null(.pr_res) && isTRUE(getOption("round2.no_fallback"))) {
      stop("round2: the get_corr() engine fell back to the package loop")
    }
    if (!is.null(.pr_res)) {
      for (ci in seq_len(n_combos)) {
        if (length(group_vars) > 0L) {
          all_grp_rows[[ci]] <- group_combos[ci, , drop = FALSE]
          all_active_masks[[ci]] <- .cell_mask(group_cells$rows[[ci]],
            nrow(design@data))
        } else {
          all_active_masks[[ci]] <- domain_mask
        }
        all_pair_results[[ci]] <- .pr_res[[ci]]
        for (res in .pr_res[[ci]]) {
          if (!is.na(res$n) && res$n > 0L && res$n < min_cell_n) {
            small_cell_ns <- c(small_cell_ns, res$n)
          }
        }
      }
    } else {
      LOOP
    }
  })
  done <- FALSE
  swap <- function(e) {
    if (!is.call(e)) return(e)
    if (!isFALSE(cells) && identical(e[[1L]], as.name(".build_group_cells"))) {
      e[[1L]] <- as.name(if (identical(cells, "codes"))
        "pr_build_group_cells_codes" else "pr_build_group_cells")
      return(e)
    }
    if (engine && !done && identical(e[[1L]], as.name("for")) &&
      identical(e[[2L]], as.name("ci")) &&
      any(grepl(".corr_vcov_pair", deparse(e), fixed = TRUE))) {
      done <<- TRUE
      new <- loop_new
      new[[4L]][[4L]][[2L]] <- e
      return(new)
    }
    for (i in seq_along(e)) {
      if (is.call(e[[i]])) e[[i]] <- swap(e[[i]])
    }
    e
  }
  body(f) <- swap(b)
  if (engine && !done) stop("cell/pair loop not found")
  environment(f) <- sc_ns
  f
}
environment(pr_build_group_cells) <- sc_ns
environment(pr_build_group_cells_codes) <- sc_ns
environment(pr_corr_try) <- sc_ns
