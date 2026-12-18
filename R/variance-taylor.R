# ---------------------------------------------------------------------------
# R/variance-taylor.R
# ---------------------------------------------------------------------------
# Taylor series variance estimation for survey_taylor designs.
#
# ATTRIBUTION — VENDORED CODE:
# The functions .svy_onestrat(), .svy_onestage(), .svy_multistage(), and
# .svy_recvar() are adapted from the survey package by Thomas Lumley
# (https://cran.r-project.org/package=survey), licensed under GPL-2 | GPL-3.
# Modifications: integrated with S7 classes; RCPP dispatch removed; error
# messages converted to cli format; .svy_onestage() rewritten with no loop
# over strata, and the vendored loop kept as .svy_onestage_loop().
# ---------------------------------------------------------------------------

# ===========================================================================
# Section 1: Vendored linearization helpers
# (adapted from survey package, Thomas Lumley, GPL-2/GPL-3)
# ===========================================================================

# Variance estimator within one stratum.
# Adapted from survey:::onestrat.
.svy_onestrat <- function(
  x,
  cluster,
  nPSU,
  fpc,
  lonely.psu = "remove",
  stratum = NULL,
  stage = 1L,
  call = rlang::caller_env()
) {
  stratum_center <- attr(x, "recentering")
  if (is.null(stratum_center)) {
    stratum_center <- 0
  } # nocov — always set by .svy_onestage

  if (is.null(fpc)) {
    f <- rep(1, NROW(x))
  } else {
    f <- ifelse(fpc == Inf, 1, (fpc - nPSU) / fpc)
  }

  scale <- if (nPSU > 1L) f * nPSU / (nPSU - 1L) else f

  if (all(f < 1e-7)) {
    return(matrix(0, NCOL(x), NCOL(x)))
  }

  scale <- scale[!duplicated(cluster)]
  x <- rowsum(x, cluster)
  nsubset <- nrow(x)

  # nocov start — sampsize computed post-na.rm filter, so nsubset == nPSU always
  if (nsubset < nPSU) {
    x <- rbind(x, matrix(0, ncol = ncol(x), nrow = nPSU - nsubset))
    scale <- rep(scale[[1L]], NROW(x))
  }
  # nocov end

  if (lonely.psu != "adjust" || nsubset > 1L) {
    stratum_center <- colMeans(x)
  }
  x <- sweep(x = x, MARGIN = 2L, STATS = stratum_center, FUN = "-")

  # nocov start — by construction nsubset == nPSU, so nsubset == 1 implies
  # nPSU == 1
  if (nsubset == 1L && nPSU > 1L) {
    if (lonely.psu == "average") scale <- NA_real_
  }
  # nocov end

  if (nPSU > 1L) {
    return(crossprod(x * sqrt(scale)))
  }

  switch(
    lonely.psu,
    certainty = crossprod(x * sqrt(scale)),
    remove = crossprod(x * sqrt(scale)),
    adjust = crossprod(x * sqrt(scale)),
    average = NA_real_ * crossprod(x),
    fail = cli::cli_abort(
      c("x" = "Stratum {.val {stratum}} has only one PSU at stage {stage}."),
      call = call,
      class = "surveycore_error_lonely_psu"
    ),
    cli::cli_abort(
      c("x" = "Unknown {.arg lonely.psu} value: {.val {lonely.psu}}."),
      call = call,
      class = "surveycore_error_lonely_psu_unknown_option"
    )
  )
}

# One stage of the multistage variance calculation, with no loop over strata.
# Gives the matrix .svy_onestage_loop() gives, summed in another order.
#
# Stratum h has m_h = nPSU (its first row's value), k_h observed PSUs with
# totals z_i, and the scale s_h of .svy_onestrat(). The stratum term is
#   s_h * (sum_i (z_i - c_h)(z_i - c_h)' + (m_h - k_h)_+ c_h c_h'),
# where c_h = sum_i z_i / max(k_h, m_h): the zero rows that .svy_onestrat()
# adds when k_h < m_h each add c_h c_h'. Under "adjust", a stratum with one
# observed PSU is centred on the stage mean in place of c_h. One crossprod()
# sums every term: the PSU rows, plus one row sqrt(pad * s_h) * c_h for each
# padded stratum.
#
# `strata` and `clusters` are the integer codes of .build_cluster_matrices()
# (or of the two-phase and recursive callers). A code that is a positive
# whole number no larger than 2n + 16 indexes a bin directly, so no code is
# made again; other values are recoded with .group_codes(), which sorts as
# factor() sorts.
#
# These inputs go to .svy_onestage_loop(), the vendored code kept unchanged:
#   - a non-finite value in `x` (the loop drops a stratum element by element;
#     see .taylor_cell_se());
#   - strata or nPSU that are not whole numbers or hold NA (factor() merges
#     near-equal doubles, and the loop pads a fractional count down);
#   - a lonely.psu value outside the five known ones (the loop errors only
#     when it reaches a stratum with one PSU);
#   - NA in the finite population correction, or a correction
#     that is not constant within a stratum (the loop pairs per-PSU scales
#     in first-appearance order with rowsum() totals in sorted order).
.svy_onestage <- function(
  x,
  strata,
  clusters,
  nPSU,
  fpc,
  lonely.psu = "remove",
  stage = 0L,
  call = rlang::caller_env()
) {
  n <- NROW(x)
  if (n == 0L) {
    return(matrix(0, NCOL(x), NCOL(x)))
  } # nocov — empty subsets excluded before call

  x_tot <- colSums(x)
  f <- if (is.null(fpc)) 1 else ifelse(fpc == Inf, 1, (fpc - nPSU) / fpc)
  use_loop <- !all(is.finite(x_tot)) ||
    !.onestage_whole(strata) ||
    !(is.character(lonely.psu) && length(lonely.psu) == 1L) ||
    !(lonely.psu %in% c("remove", "adjust", "certainty", "average", "fail")) ||
    !.onestage_whole(nPSU) ||
    anyNA(f)
  if (use_loop) {
    return(.svy_onestage_loop(
      x,
      strata,
      clusters,
      nPSU,
      fpc,
      lonely.psu = lonely.psu,
      stage = stage,
      call = call
    ))
  }

  s <- .onestage_bins(strata, n)
  n_s <- max(s)
  # First row of each stratum: assigning in reverse leaves the first value
  m_h <- numeric(n_s)
  m_h[rev(s)] <- rev(nPSU)
  f_h <- numeric(n_s)
  f <- rep_len(f, n)
  f_h[rev(s)] <- rev(f)
  if (!all(f == f_h[s])) {
    return(.svy_onestage_loop(
      x,
      strata,
      clusters,
      nPSU,
      fpc,
      lonely.psu = lonely.psu,
      stage = stage,
      call = call
    ))
  }

  # PSU index: the cluster code when each cluster lies in one stratum,
  # otherwise a code for each (stratum, cluster) pair, as the loop counts a
  # cluster once in each stratum it appears in.
  u <- if (is.numeric(clusters) && !anyNA(clusters)) {
    .onestage_bins(clusters, n)
  } else {
    NULL
  }
  if (!is.null(u)) {
    psu_stratum <- integer(max(u))
    psu_stratum[u] <- s
    if (!all(psu_stratum[u] == s)) u <- NULL
  }
  if (is.null(u)) {
    u <- .group_codes(clusters, s)
    psu_stratum <- integer(max(u))
    psu_stratum[u] <- s
  }

  z <- rowsum(x, u, reorder = TRUE)
  st <- psu_stratum[tabulate(u, nbins = length(psu_stratum)) > 0L]
  present <- tabulate(s, nbins = n_s) > 0L
  k_h <- tabulate(st, nbins = n_s)
  sums <- matrix(0, n_s, NCOL(x))
  sums[present, ] <- rowsum(z, st, reorder = TRUE)

  scale_h <- ifelse(m_h > 1, f_h * m_h / (m_h - 1), f_h)
  pad_h <- pmax(m_h - k_h, 0)
  centre <- sums / pmax(k_h, m_h)
  if (lonely.psu == "adjust") {
    n_psus_all <- sum(m_h[present])
    adj <- present & k_h == 1L
    centre[adj, ] <- rep(x_tot / n_psus_all, each = sum(adj))
  }

  zero_h <- f_h < 1e-7
  lonely_h <- present & !zero_h & m_h <= 1
  if (lonely.psu == "fail" && any(lonely_h)) {
    h <- which(lonely_h)[[1L]]
    stratum <- strata[[match(h, s)]]
    cli::cli_abort(
      c("x" = "Stratum {.val {stratum}} has only one PSU at stage {stage}."),
      call = call,
      class = "surveycore_error_lonely_psu"
    )
  }
  na_h <- if (lonely.psu == "average") {
    present & !zero_h & (m_h <= 1 | (k_h == 1L & m_h > 1))
  } else {
    logical(n_s)
  }
  use_h <- present & !zero_h & !na_h

  keep <- use_h[st]
  dev <- (z[keep, , drop = FALSE] - centre[st[keep], , drop = FALSE]) *
    sqrt(scale_h[st[keep]])
  padded <- use_h & pad_h > 0
  if (any(padded)) {
    dev <- rbind(
      dev,
      centre[padded, , drop = FALSE] * sqrt(pad_h[padded] * scale_h[padded])
    )
  }
  v <- crossprod(dev)
  dimnames(v) <- NULL
  v * sum(present) / sum(present & !na_h)
}

# Is `v` numeric, free of NA, and made of whole numbers?
.onestage_whole <- function(v) {
  is.numeric(v) && !anyNA(v) && (is.integer(v) || all(v == trunc(v)))
}

# Integer bins for .svy_onestage(): `v` itself when its values are positive
# whole numbers no larger than 2n + 16, else dense codes in factor() order.
.onestage_bins <- function(v, n) {
  if (.onestage_whole(v)) {
    r <- range(v)
    if (r[[1L]] >= 1 && r[[2L]] <= 2 * n + 16) {
      return(as.integer(v))
    }
  }
  .group_codes(v)
}

# One stage of the multistage variance calculation (iterates over strata).
# Adapted from survey:::onestage. .svy_onestage() calls it for the inputs it
# does not vectorise.
.svy_onestage_loop <- function(
  x,
  strata,
  clusters,
  # nolint next: object_name_linter.
  nPSU,
  fpc,
  # nolint next: object_name_linter.
  lonely.psu = "remove",
  stage = 0L,
  call = rlang::caller_env()
) {
  if (NROW(x) == 0L) {
    return(matrix(0, NCOL(x), NCOL(x)))
  } # nocov — empty subsets excluded before call

  if (!is.null(lonely.psu) && lonely.psu == "adjust") {
    n_psus_all <- sum(
      tapply(X = nPSU, INDEX = as.numeric(strata), FUN = function(v) v[[1L]])
    )
    recentering <- colSums(x) / n_psus_all
  } else {
    recentering <- 0
  }

  stratvars <- tapply(seq_len(NROW(x)), list(factor(strata)), function(index) {
    x_sub <- `attr<-`(x[index, , drop = FALSE], "recentering", recentering)
    fpc_sub <- if (is.null(fpc)) NULL else fpc[index]
    .svy_onestrat(
      x_sub,
      clusters[index],
      nPSU[index][[1L]],
      fpc_sub,
      lonely.psu = lonely.psu,
      stratum = strata[index][[1L]],
      stage = stage,
      call = call
    )
  })

  p <- NCOL(x)
  # Note: factor(strata) in tapply() above already computes unique levels;
  # nlevels(factor(strata)) would avoid the re-scan, but changing vendored code
  # for this micro-optimisation is not worth the maintenance risk.
  nstrat <- length(unique(strata))
  nokstrat <- sum(vapply(stratvars, function(m) !any(is.na(m)), logical(1L)))

  apply(
    array(unlist(stratvars), c(p, p, length(stratvars))),
    1:2,
    sum,
    na.rm = TRUE
  ) *
    nstrat /
    nokstrat
}

# Recursive multistage variance estimator (pure R; no RCPP path).
# Adapted from survey:::multistage.
# nPSUs: per-row PSU count matrix (sampsize); popmat: per-row pop-size matrix.
.svy_multistage <- function(
  x,
  clusters,
  stratas,
  nPSUs,
  popmat,
  lonely.psu = "remove",
  one.stage = FALSE,
  stage = 1L,
  call = rlang::caller_env()
) {
  n <- NROW(x)
  fpc <- if (is.null(popmat)) NULL else popmat[, 1L]

  v <- .svy_onestage(
    x,
    stratas[, 1L],
    clusters[, 1L],
    nPSUs[, 1L],
    fpc,
    lonely.psu = lonely.psu,
    stage = stage,
    call = call
  )

  if (!isTRUE(one.stage) && !is.null(popmat) && NCOL(clusters) > 1L) {
    v.sub <- by(seq_len(n), list(as.numeric(clusters[, 1L])), function(index) {
      .svy_multistage(
        x[index, , drop = FALSE],
        clusters[index, -1L, drop = FALSE],
        stratas[index, -1L, drop = FALSE],
        nPSUs[index, -1L, drop = FALSE],
        popmat[index, -1L, drop = FALSE],
        lonely.psu = lonely.psu,
        one.stage = one.stage - 1L,
        stage = stage + 1L,
        call = call
      ) *
        nPSUs[index[[1L]], 1L] /
        popmat[index[[1L]], 1L]
    })
    for (i in seq_along(v.sub)) {
      v <- v + v.sub[[i]]
    }
  }

  dimnames(v) <- list(colnames(x), colnames(x))
  v
}

# Master variance function (pure R; no post-strata).
# Adapted from survey:::svyrecvar.
# fpcs: list(sampsize = matrix, popsize = matrix or NULL)
.svy_recvar <- function(
  x,
  clusters,
  stratas,
  fpcs,
  lonely.psu = "remove",
  # nolint next: object_name_linter.
  one.stage = FALSE,
  call = rlang::caller_env()
) {
  x <- as.matrix(x)
  .svy_multistage(
    x,
    clusters,
    stratas,
    nPSUs = fpcs[["sampsize"]],
    popmat = fpcs[["popsize"]],
    lonely.psu = lonely.psu,
    one.stage = one.stage,
    stage = 1L,
    call = call
  )
}


# ===========================================================================
# Section 2: Design input extractor for survey_taylor
# ===========================================================================

# Build all inputs needed for .svy_recvar() from a survey_taylor object.
# Returns a list ready for calling the variance functions.
.taylor_build_inputs <- function(design, y_col, na.rm = TRUE) {
  data <- design@data
  vars <- design@variables

  y <- data[[y_col]]

  # Build cluster/strata/FPC matrices from full dataset BEFORE na.rm
  # filtering. sampsize is a design property (number of PSUs per
  # stratum), not an outcome property — it must reflect the full
  # dataset. This matches survey package semantics.
  mats <- .build_cluster_matrices(data, vars)

  # --- Handle na.rm ---
  keep <- if (na.rm) !is.na(y) else seq_along(y)
  y <- y[keep]
  w <- data[[vars$weights]][keep]
  mats$clusters_mat <- mats$clusters_mat[keep, , drop = FALSE]
  mats$strata_mat <- mats$strata_mat[keep, , drop = FALSE]
  mats$fpcs$sampsize <- mats$fpcs$sampsize[keep, , drop = FALSE]
  if (!is.null(mats$fpcs$popsize)) {
    mats$fpcs$popsize <- mats$fpcs$popsize[keep, , drop = FALSE]
  }

  list(
    y = y,
    w = w,
    clusters = mats$clusters_mat,
    stratas = mats$strata_mat,
    fpcs = mats$fpcs
  )
}


# ===========================================================================
# Section 3: Core Taylor series estimation functions (internal)
# ===========================================================================

# Compute weighted mean and its variance for a single numeric variable.
# Returns list(mean, var, se, df).
.taylor_mean <- function(
  design,
  y_col,
  # nolint next: object_name_linter.
  na.rm = TRUE,
  call = rlang::caller_env()
) {
  inp <- .taylor_build_inputs(design, y_col, na.rm = na.rm)
  lonely.psu <- getOption("survey.lonely.psu", "remove")

  x <- matrix(inp$y, ncol = 1L, dimnames = list(NULL, y_col))
  w <- inp$w
  psum <- sum(w)
  average <- drop(crossprod(x, w) / psum) # weighted mean

  x_centered <- sweep(x, 2L, average)
  linearized <- .maybe_apply_calibration(
    x_centered * w / psum,
    design,
    call = call
  )
  cal_df_reduction <- .get_calibration_df_reduction(design)

  v <- .svy_recvar(
    linearized,
    inp$clusters,
    inp$stratas,
    inp$fpcs,
    lonely.psu = lonely.psu,
    call = call
  )

  df_design <- max(1L, .degf_taylor(design@data, design@variables))
  df_final <- df_design - cal_df_reduction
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

  list(
    mean = average[[1L]],
    var = v[[1L, 1L]],
    se = sqrt(v[[1L, 1L]]),
    df = df_final
  )
}

# Compute weighted total and its variance for a single numeric variable.
# Returns list(total, var, se, df).
.taylor_total <- function(
  design,
  y_col,
  # nolint next: object_name_linter.
  na.rm = TRUE,
  call = rlang::caller_env()
) {
  inp <- .taylor_build_inputs(design, y_col, na.rm = na.rm)
  lonely.psu <- getOption("survey.lonely.psu", "remove")

  x <- matrix(inp$y, ncol = 1L, dimnames = list(NULL, y_col))
  w <- inp$w
  total <- drop(crossprod(x, w)) # weighted total

  linearized <- .maybe_apply_calibration(x * w, design, call = call)
  cal_df_reduction <- .get_calibration_df_reduction(design)

  v <- .svy_recvar(
    linearized,
    inp$clusters,
    inp$stratas,
    inp$fpcs,
    lonely.psu = lonely.psu,
    call = call
  )

  df_design <- max(1L, .degf_taylor(design@data, design@variables))
  df_final <- df_design - cal_df_reduction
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

  list(
    total = total[[1L]],
    var = v[[1L, 1L]],
    se = sqrt(v[[1L, 1L]]),
    df = df_final
  )
}


# ===========================================================================
# Section 4: Variance-covariance pair estimation for survey_taylor
# (used by get_corr())
# ===========================================================================

# Compute the design-based variance-covariance of two variables and the
# variance-covariance (meta-vcov) of the three estimands
# (Var(X), Cov(X,Y), Var(Y)) via Taylor linearization.
#
# Adapted from the linearization approach used in survey::svyvar().
# For a pair (X, Y), the influence function for Var(X) is:
#   infl_i = w_i * d_i * ((x_i - xbar)^2 - Var(X)) / W_d
# where d_i = pair_mask_i (1 if in domain AND non-NA for both X and Y, else 0)
# and W_d = sum(w_i * d_i). Out-of-domain rows contribute 0 to the influence,
# preserving correct cluster/strata variance estimation.
#
# @param design  A survey_taylor object.
# @param x_col  Character. Name of the first numeric variable.
# @param y_col  Character. Name of the second numeric variable.
# @param domain Numeric 0/1 vector (full length). Domain membership mask
#               (from .apply_domain()); 1 = in-domain row.
# @param na.rm  Logical. If TRUE, exclude rows where x or y is NA.
# @return Named list:
#   $a          Var(X) estimate
#   $b          Cov(X, Y) estimate
#   $c          Var(Y) estimate
#   $sigma      3x3 meta-vcov of (Var(X), Cov(X,Y), Var(Y))
#   $n          Pairwise unweighted count (in-domain, non-NA for both)
#   $n_weighted Pairwise weighted sum
# @param mats  The .build_cluster_matrices() list. get_corr() builds it once
#               per call.
.vcov_pair_taylor <- function(
  design,
  x_col,
  y_col,
  domain,
  # nolint next: object_name_linter.
  na.rm,
  mats,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]
  x_all <- data[[x_col]]
  y_all <- data[[y_col]]

  # Pair mask: domain AND non-NA for both variables
  if (na.rm) {
    pair_mask <- domain * as.numeric(!is.na(x_all) & !is.na(y_all))
  } else {
    pair_mask <- domain
  }

  n_d <- as.integer(sum(pair_mask))
  W_d <- sum(w * pair_mask)

  if (n_d < 2L || W_d <= 0) {
    sigma <- matrix(NA_real_, 3L, 3L)
    return(list(
      a = NA_real_,
      b = NA_real_,
      c = NA_real_,
      sigma = sigma,
      n = n_d,
      n_weighted = W_d
    ))
  }

  lonely.psu <- getOption("survey.lonely.psu", "remove")

  # Fast route: moments and influence on the pair rows only, summed to one
  # total per stage-1 PSU. .svy_recvar() sums the n-length influence by PSU
  # as its first step, and an out-of-pair row adds an exact zero there, so
  # the PSU totals are the same numbers.
  calibrated <- length(design@calibration) > 0L
  frame <- if (!calibrated) .pair_psu_frame(mats)
  if (!is.null(frame)) {
    rows <- which(pair_mask > 0)
    ws <- w[rows]
    m <- .pair_moments(ws, x_all[rows], y_all[rows], 1, W_d)
    infl <- .pair_influence(ws, 1, m, W_d)
    if (all(is.finite(infl))) {
      sigma <- .svy_onestage(
        .psu_totals(infl, frame$psu[rows], frame$n_psu),
        frame$strata,
        seq_len(frame$n_psu),
        frame$sampsize,
        frame$popsize,
        lonely.psu = lonely.psu,
        stage = 1L,
        call = call
      )
      dimnames(sigma) <- list(c("a", "b", "c"), c("a", "b", "c"))
      return(
        list(
          a = m$a,
          b = m$b,
          c = m$c,
          sigma = sigma,
          n = n_d,
          n_weighted = W_d
        )
      )
    }
  }

  # Full route on n-length vectors (0 for rows outside the pair domain), for
  # every case the fast route does not cover.
  x_safe <- ifelse(pair_mask > 0, x_all, 0)
  y_safe <- ifelse(pair_mask > 0, y_all, 0)
  m <- .pair_moments(w, x_safe, y_safe, pair_mask, W_d)
  infl_mat <- .pair_influence(w, pair_mask, m, W_d)
  infl_mat <- .project_finite_influence(infl_mat, design, call = call)
  sigma <- .svy_recvar(
    infl_mat,
    mats$clusters_mat,
    mats$strata_mat,
    mats$fpcs,
    lonely.psu = lonely.psu,
    call = call
  )

  list(a = m$a, b = m$b, c = m$c, sigma = sigma, n = n_d, n_weighted = W_d)
}

# Weighted moments of a pair over the pair domain: the means, the centred
# values (0 where mask is 0) and Var(X), Cov(X, Y), Var(Y). `mask` is the
# n-length 0/1 pair mask on the full route, or the scalar 1 when `w`, `x`
# and `y` hold the pair rows only. Multiplying by 1 changes no value, so
# both calls give the same moments. .vcov_pair_replicate() calls it too, so
# code-style.md places it in R/utils.R; that file belongs to another step of
# speed round 2, and the move waits for it.
.pair_moments <- function(w, x, y, mask, w_d) {
  xbar <- sum(w * mask * x) / w_d
  ybar <- sum(w * mask * y) / w_d
  cx <- mask * (x - xbar)
  cy <- mask * (y - ybar)
  list(
    a = sum(w * cx^2) / w_d,
    b = sum(w * cx * cy) / w_d,
    c = sum(w * cy^2) / w_d,
    cx = cx,
    cy = cy
  )
}

# Linearized influence of (Var(X), Cov(X, Y), Var(Y)):
#   infl_j_i = w_i * mask_i * (score_i - estimand_j) / w_d
.pair_influence <- function(w, mask, m, w_d) {
  cbind(
    a = w * mask * (m$cx^2 - m$a) / w_d,
    b = w * mask * (m$cx * m$cy - m$b) / w_d,
    c = w * mask * (m$cy^2 - m$c) / w_d
  )
}

# One row per stage-1 PSU for .vcov_pair_taylor()'s fast route: the PSU code
# of every row, the PSU count, and each PSU's stratum, sampsize and
# population size. NULL when the PSU totals would not give the variance
# .svy_recvar() gives on the rows:
#   - a later stage with a population size (.svy_multistage() recurses);
#   - a PSU code in more than one stratum (nest = FALSE with an id repeated
#     across strata; .svy_onestage() counts it once per stratum);
#   - a population size that is NA or not constant within a stratum (the
#     scale then varies within the stratum, and .svy_onestage_loop() pairs
#     the per-PSU scales in row order with the PSU totals in code order, so
#     its result depends on the row order of the data).
.pair_psu_frame <- function(mats) {
  popsize <- mats$fpcs$popsize
  if (!is.null(popsize) && ncol(mats$clusters_mat) > 1L) {
    return(NULL)
  }
  psu <- mats$clusters_mat[, 1L]
  strata <- mats$strata_mat[, 1L]
  n_psu <- max(psu)
  # First row of each PSU: assigning in reverse leaves the first row
  first <- integer(n_psu)
  first[rev(psu)] <- rev(seq_along(psu))
  if (!all(strata[first][psu] == strata)) {
    return(NULL)
  }
  if (!is.null(popsize)) {
    popsize <- popsize[, 1L]
    first_h <- integer(max(strata))
    first_h[rev(strata)] <- rev(seq_along(strata))
    if (!isTRUE(all(popsize[first_h][strata] == popsize))) {
      return(NULL)
    }
    popsize <- popsize[first]
  }
  list(
    psu = psu,
    n_psu = n_psu,
    strata = strata[first],
    sampsize = mats$fpcs$sampsize[first, 1L],
    popsize = popsize
  )
}

# n_psu x k sums of the rows of `infl` by PSU code `psu` (1..n_psu). One zero
# row per code makes rowsum() return every PSU in code order, including a
# PSU with no row here; adding a zero changes no sum.
.psu_totals <- function(infl, psu, n_psu) {
  totals <- rowsum(
    rbind(infl, matrix(0, n_psu, ncol(infl))),
    c(psu, seq_len(n_psu)),
    reorder = TRUE
  )
  unname(totals)
}
