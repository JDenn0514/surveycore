# Round-2 helper patches for get_corr(), survey_glm(), get_diffs() and
# get_anova(). Each is a changed internal helper swapped into the loaded
# namespace with patch_ns() (round2-setup.R), so the exported function runs
# unchanged around it. Measurement aids, not proposed diffs. Every patch
# keeps the conditions of the helper it replaces; where an input is outside
# what it covers, it calls the original.
#
# Source after round2-engine.R.

orig <- list(
  degf = sc_ns$.degf,
  vcov_pair_taylor = sc_ns$.vcov_pair_taylor,
  vcov_pair_replicate = sc_ns$.vcov_pair_replicate,
  glm_replicate_vcov = sc_ns$.glm_replicate_vcov,
  survey_glm = sc_ns$survey_glm,
  glm_fit_weighted = sc_ns$.glm_fit_weighted,
  anova_sequential = sc_ns$.anova_sequential,
  taylor_var_score_matrix = sc_ns$.taylor_var_score_matrix
)

# ── .degf(): no data-frame subset of every column ────────────────────────────
# Taylor: only the first ids column and the strata column, as vectors.
# Replicate: the replicate columns as a matrix, rows sliced from it.
pr_degf <- function(design, rows = .apply_domain(design)) {
  if (S7::S7_inherits(design, survey_taylor)) {
    vars <- design@variables
    cols <- c(vars$ids[1L], vars$strata)
    idx <- which(rows)
    est <- vctrs::new_data_frame(
      lapply(design@data[cols], function(cl) cl[idx]),
      n = length(idx)
    )
    return(max(1, .degf_taylor(est, vars)))
  }
  if (S7::S7_inherits(design, survey_replicate)) {
    W <- as.matrix(design@data[design@variables$repweights])
    if (!all(rows)) W <- W[rows, , drop = FALSE]
    return(max(1, .repweights_rank(W) - 1))
  }
  orig$degf(design, rows)
}

# ── .vcov_pair_taylor(): PSU totals first ────────────────────────────────────
# Same sums over the pair's rows (a sum over the rows equals the package's sum
# over all n with zeros, bit for bit), influence on the pair rows only, then
# one rowsum() to PSU and .svy_onestage() on the P x 3 totals.
pr_psu_sum_matrix <- function(vals, rows, pf) {
  P <- pf$P
  s <- rowsum(
    rbind(vals, matrix(0, P, ncol(vals))),
    c(pf$psu[rows], seq_len(P)),
    reorder = TRUE
  )
  unname(s)
}

pr_vcov_pair_taylor <- function(design, x_col, y_col, domain, na.rm, mats,
  call = rlang::caller_env()) {
  pf <- pr_psu_frame(mats)
  if (is.null(pf) || (!is.null(design@calibration) &&
    length(design@calibration) > 0L)) {
    return(orig$vcov_pair_taylor(design, x_col, y_col, domain, na.rm, mats,
      call = call))
  }
  data <- design@data
  w <- data[[design@variables$weights]]
  x_all <- data[[x_col]]
  y_all <- data[[y_col]]
  sel <- domain > 0
  if (na.rm) sel <- sel & !is.na(x_all) & !is.na(y_all)
  rows <- which(sel)
  n_d <- length(rows)
  ws <- w[rows]
  W_d <- sum(ws)
  if (n_d < 2L || W_d <= 0 || anyNA(x_all[rows]) || anyNA(y_all[rows])) {
    return(orig$vcov_pair_taylor(design, x_col, y_col, domain, na.rm, mats,
      call = call))
  }
  xs <- x_all[rows]
  ys <- y_all[rows]
  xbar <- sum(ws * xs) / W_d
  ybar <- sum(ws * ys) / W_d
  cx <- xs - xbar
  cy <- ys - ybar
  a <- sum(ws * cx^2) / W_d
  b <- sum(ws * cx * cy) / W_d
  c_val <- sum(ws * cy^2) / W_d
  infl <- cbind(
    ws * (cx^2 - a) / W_d,
    ws * (cx * cy - b) / W_d,
    ws * (cy^2 - c_val) / W_d
  )
  if (!all(is.finite(infl))) {
    return(orig$vcov_pair_taylor(design, x_col, y_col, domain, na.rm, mats,
      call = call))
  }
  Z <- pr_psu_sum_matrix(infl, rows, pf)
  sigma <- pr_taylor_v(Z, pf, getOption("survey.lonely.psu", "remove"))
  dimnames(sigma) <- list(c("a", "b", "c"), c("a", "b", "c"))
  list(a = a, b = b, c = c_val, sigma = sigma, n = n_d, n_weighted = W_d)
}

# ── .vcov_pair_replicate(): all replicates in one product ───────────────────
# Per-replicate moments from one crossprod() of the pair rows' replicate
# weights with (1, dx, dy, dx^2, dx dy, dy^2), dx and dy centred on the
# full-sample means. The package loops over replicates with full-length
# vectors.
pr_vcov_pair_replicate <- function(design, x_col, y_col, domain,
  na.rm = TRUE) {
  data <- design@data
  vars <- design@variables
  if (!S7::S7_inherits(design, survey_replicate)) {
    return(orig$vcov_pair_replicate(design, x_col, y_col, domain, na.rm))
  }
  w <- data[[vars$weights]]
  x_all <- data[[x_col]]
  y_all <- data[[y_col]]
  sel <- domain > 0
  if (na.rm) sel <- sel & !is.na(x_all) & !is.na(y_all)
  rows <- which(sel)
  n_d <- length(rows)
  ws <- w[rows]
  W_d <- sum(ws)
  if (n_d < 2L || W_d <= 0 || anyNA(x_all[rows]) || anyNA(y_all[rows])) {
    return(orig$vcov_pair_replicate(design, x_col, y_col, domain, na.rm))
  }
  xs <- x_all[rows]
  ys <- y_all[rows]
  xbar <- sum(ws * xs) / W_d
  ybar <- sum(ws * ys) / W_d
  cx <- xs - xbar
  cy <- ys - ybar
  a <- sum(ws * cx^2) / W_d
  b <- sum(ws * cx * cy) / W_d
  c_val <- sum(ws * cy^2) / W_d
  M <- cbind(1, cx, cy, cx^2, cx * cy, cy^2)
  S <- if (exists("pr_pattern_active") && pr_pattern_active()) {
    pat <- getOption("round2.pattern")
    Q <- pat$Q
    A <- rowsum(rbind(ws * M, matrix(0, Q, ncol(M))),
      c(pat$pid[rows], seq_len(Q)), reorder = TRUE)
    crossprod(pat$Fm, A)
  } else if (identical(getOption("round2.rep_method", "plain"), "c")) {
    t(.Call("cols_crossprod", PACKAGE = "round2_kernels", unclass(data[vars$repweights]), rows, M))
  } else {
    W <- as.matrix(data[vars$repweights])
    crossprod(W[rows, , drop = FALSE], M)
  }
  n_rep <- nrow(S)
  Wr <- S[, 1L]
  mx <- S[, 2L] / Wr
  my <- S[, 3L] / Wr
  rep_abc <- cbind(
    S[, 4L] / Wr - mx^2,
    S[, 5L] / Wr - mx * my,
    S[, 6L] / Wr - my^2
  )
  rep_abc[!(Wr > 0), ] <- NA_real_
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1L, n_rep)
  ok <- !apply(rep_abc, 1L, anyNA)
  if (!all(ok)) {
    return(orig$vcov_pair_replicate(design, x_col, y_col, domain, na.rm))
  }
  sigma <- .svy_rep_vcov(rep_abc, vars$scale, rscales, mse = isTRUE(vars$mse),
    coef = c(a, b, c_val))
  list(a = a, b = b, c = c_val, sigma = sigma, n = n_d, n_weighted = W_d)
}

# ── survey_glm(): fit on the formula's columns only ──────────────────────────
# The package fits on design@data[domain_mask, , drop = FALSE]: every column,
# and a row-name duplicate check. This keeps the columns the formula names
# (all of them for a formula with `.`) and skips the row subset when every
# row is in the domain. The swap is made on the function body.
pr_fit_data <- function(design, domain_mask, formula) {
  data <- design@data
  fv <- all.vars(formula)
  cols <- if ("." %in% fv) names(data) else intersect(names(data), fv)
  if (all(domain_mask)) data[cols] else data[domain_mask, cols, drop = FALSE]
}

pr_make_survey_glm <- function() {
  f <- orig$survey_glm
  target <- "fit_data <- design@data[domain_mask, , drop = FALSE]"
  swap <- function(e) {
    if (is.call(e)) {
      if (identical(paste(deparse(e), collapse = ""), target)) {
        return(quote(fit_data <- pr_fit_data(design, domain_mask, formula)))
      }
      for (i in seq_along(e)) {
        if (is.call(e[[i]])) e[[i]] <- swap(e[[i]])
      }
    }
    e
  }
  b <- swap(body(f))
  stopifnot(grepl("pr_fit_data", paste(deparse(b), collapse = "")))
  body(f) <- b
  environment(f) <- list2env(list(pr_fit_data = pr_fit_data), parent = sc_ns)
  environment(pr_fit_data) <<- sc_ns
  f
}

# ── .taylor_var_score_matrix(): PSU totals first ─────────────────────────────
pr_taylor_var_score_matrix <- function(score_matrix, design,
  call = rlang::caller_env()) {
  mats <- .build_cluster_matrices(design@data, design@variables)
  pf <- pr_psu_frame(mats)
  if (is.null(pf) || !all(is.finite(score_matrix))) {
    return(orig$taylor_var_score_matrix(score_matrix, design, call = call))
  }
  Z <- pr_psu_sum_matrix(score_matrix, seq_len(nrow(score_matrix)), pf)
  v <- pr_taylor_v(Z, pf, getOption("survey.lonely.psu", "remove"))
  dimnames(v) <- list(colnames(score_matrix), colnames(score_matrix))
  v
}

# ── .glm_replicate_vcov(): every gaussian replicate from one product ─────────
# For a gaussian identity-link fit each replicate's coefficients solve
# (X' W_r X) b = X' W_r y. All R cross-product matrices come from one
# crossprod() of the n x p(p+1)/2 column products with the n x R replicate
# matrix (plain R) or from the C kernel cols_crossprod(). Normal equations
# square the condition number, where the package's .lm.fit() QR does not:
# the max relative difference is reported. Other families, a weight that is
# not positive, an offset, or a rank-deficient replicate go to the package
# code.
pr_glm_replicate_vcov <- function(fit, design, row_mask, domain_mask) {
  fam <- stats::family(fit)
  ctl <- fit$control
  use_wls <- identical(fam$family, "gaussian") &&
    identical(fam$link, "identity") && ctl$maxit >= 2L &&
    (is.null(ctl$wtol) || ctl$wtol == 0)
  mf <- stats::model.frame(fit)
  if (!use_wls || !is.null(stats::model.offset(mf)) ||
    !S7::S7_inherits(design, survey_replicate)) {
    return(orig$glm_replicate_vcov(fit, design, row_mask, domain_mask))
  }
  vars <- design@variables
  data <- design@data
  fit_rows <- if (is.null(row_mask)) seq_len(nrow(data)) else row_mask
  if (!is.null(domain_mask)) fit_rows <- fit_rows[domain_mask[fit_rows]]
  x_mat <- stats::model.matrix(fit)
  y_vec <- as.numeric(stats::model.response(mf, "any"))
  p <- ncol(x_mat)
  jj <- which(upper.tri(diag(p), diag = TRUE), arr.ind = TRUE)
  make_prods <- function() {
    cbind(x_mat[, jj[, 1L]] * x_mat[, jj[, 2L]], x_mat * y_vec)
  }
  if (exists("pr_pattern_active") && pr_pattern_active() &&
    identical(getOption("round2.psu_method"), "c")) {
    # Pattern route with the C kernel: the sums by pattern of w times every
    # product column, without building the n x 65 product matrix.
    pat <- getOption("round2.pattern")
    storage.mode(x_mat) <- "double"
    A <- .Call("pattern_prod_sums", x_mat, as.double(y_vec),
      as.double(pat$w[fit_rows]), pat$pid[fit_rows], as.integer(pat$Q),
      PACKAGE = "round2_kernels")
    S <- crossprod(A, pat$Fm)
    neg <- any(pat$Fm < 0) || any(pat$w < 0)
  } else if (exists("pr_pattern_active") && pr_pattern_active()) {
    # Replicate-pattern compression (round2-pattern.R): one rowsum() of
    # w * prods by pattern, then a Q x R product.
    prods <- make_prods()
    pat <- getOption("round2.pattern")
    Q <- pat$Q
    A <- rowsum(rbind(pat$w[fit_rows] * prods, matrix(0, Q, ncol(prods))),
      c(pat$pid[fit_rows], seq_len(Q)), reorder = TRUE)
    S <- crossprod(A, pat$Fm)
    neg <- any(pat$Fm < 0) || any(pat$w < 0)
  } else if (identical(getOption("round2.rep_method", "plain"), "c")) {
    prods <- make_prods()
    S <- .Call("cols_crossprod", PACKAGE = "round2_kernels", unclass(data[vars$repweights]), fit_rows,
      prods)
    neg <- isTRUE(attr(S, "neg"))
  } else {
    prods <- make_prods()
    W <- as.matrix(data[vars$repweights])[fit_rows, , drop = FALSE]
    S <- t(crossprod(W, prods))
    neg <- any(W < 0)
  }
  if (neg) {
    return(orig$glm_replicate_vcov(fit, design, row_mask, domain_mask))
  }
  n_rep <- ncol(S)
  coef_0 <- stats::coef(fit)
  rep_coefs <- matrix(NA_real_, n_rep, p)
  nj <- nrow(jj)
  for (r in seq_len(n_rep)) {
    A <- matrix(0, p, p)
    A[jj] <- S[seq_len(nj), r]
    A[jj[, 2:1]] <- S[seq_len(nj), r]
    rhs <- S[nj + seq_len(p), r]
    ch <- tryCatch(chol(A), error = function(e) NULL)
    if (is.null(ch)) {
      return(orig$glm_replicate_vcov(fit, design, row_mask, domain_mask))
    }
    rep_coefs[r, ] <- backsolve(ch, backsolve(ch, rhs, transpose = TRUE))
  }
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1.0, n_rep)
  center <- if (isTRUE(vars$mse)) coef_0 else colMeans(rep_coefs[rscales > 0,
    , drop = FALSE])
  d <- sweep(rep_coefs, 2L, center)
  crossprod(d * sqrt(rscales)) * vars$scale
}

# ── get_anova(): each deviance refit once per call ───────────────────────────
# In the sequential LRT, the reduced model of step i is the full model of
# step i + 1, so .reg_term_test() refits the same deviance twice. This keeps
# the last results of .glm_fit_weighted() for the length of one
# .anova_sequential() call and returns a stored fit when x, y, weights and
# family are identical. The store is emptied at the start and end of the
# call, so nothing carries over between calls.
pr_memo <- new.env()
pr_glm_fit_weighted <- function(x, y, weights, family) {
  if (isTRUE(pr_memo$on)) {
    for (e in pr_memo$store) {
      if (identical(e$x, x) && identical(e$y, y) &&
        identical(e$w, weights) && identical(e$fam, family$family) &&
        identical(e$link, family$link)) {
        return(e$fit)
      }
    }
  }
  # Option round2.anova_lm: gaussian identity deviance from one weighted
  # least-squares QR (.lm.fit, the QR tolerance glm.fit() uses), since the
  # LRT reads only $deviance. Other families and negative or non-finite
  # weights keep glm.fit().
  fit <- NULL
  if (isTRUE(getOption("round2.anova_lm")) &&
    identical(family$family, "gaussian") &&
    identical(family$link, "identity") &&
    all(is.finite(weights)) && all(weights >= 0) &&
    all(is.finite(x)) && all(is.finite(y))) {
    sw <- sqrt(weights)
    lf <- .lm.fit(x * sw, y * sw, tol = min(1e-07,
      stats::glm.control()$epsilon / 1000))
    fit <- list(deviance = sum(lf$residuals^2))
  }
  if (is.null(fit)) fit <- orig$glm_fit_weighted(x, y, weights, family)
  if (isTRUE(pr_memo$on)) {
    pr_memo$store <- c(pr_memo$store, list(list(x = x, y = y, w = weights,
      fam = family$family, link = family$link, fit = fit)))
  }
  fit
}
pr_anova_sequential <- function(model, method, test, null, tolerance, call) {
  pr_memo$on <- TRUE
  pr_memo$store <- list()
  on.exit({
    pr_memo$on <- FALSE
    pr_memo$store <- list()
  })
  orig$anova_sequential(model, method, test, null, tolerance, call)
}

for (.nm in c("pr_degf", "pr_psu_sum_matrix", "pr_vcov_pair_taylor",
  "pr_vcov_pair_replicate", "pr_taylor_var_score_matrix",
  "pr_glm_replicate_vcov", "pr_glm_fit_weighted", "pr_anova_sequential")) {
  f <- get(.nm)
  environment(f) <- sc_ns
  assign(.nm, f)
}
rm(.nm, f)
environment(pr_glm_fit_weighted) <- list2env(list(pr_memo = pr_memo,
  orig = orig), parent = sc_ns)
environment(pr_anova_sequential) <- environment(pr_glm_fit_weighted)
for (.nm in c("pr_vcov_pair_taylor", "pr_vcov_pair_replicate", "pr_degf",
  "pr_taylor_var_score_matrix", "pr_glm_replicate_vcov")) {
  f <- get(.nm)
  environment(f) <- list2env(list(orig = orig, pr_psu_frame = pr_psu_frame,
    pr_taylor_v = pr_taylor_v, pr_psu_sum_matrix = pr_psu_sum_matrix),
    parent = sc_ns)
  assign(.nm, f)
}
rm(.nm, f)
