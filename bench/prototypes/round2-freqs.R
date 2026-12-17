# Prototype get_freqs(): the group x level cell loop replaced by one rowsum()
# keyed by (group, level, PSU) on the Taylor route and by (group, level) on
# the replicate route. One variable, na.rm = TRUE; other calls go to the
# package function. Every check, warning and error class of the
# single-variable path is kept.
#
# Source after round2-engine.R.

# Taylor: every (group, level) proportion, SE and the joint vcov.
# rows: the denominator rows; g: their group; l: their level code 1..L.
pr_freqs_taylor <- function(design, rows, g, l, G, L, ctx) {
  if (!is.null(design@calibration) && length(design@calibration) > 0L) {
    return(NULL)
  }
  pf <- pr_psu_frame(ctx$mats)
  if (is.null(pf)) {
    return(NULL)
  }
  K <- G * L
  w <- design@data[[design@variables$weights]][rows]
  k <- (g - 1L) * L + l
  A_psu <- pr_psu_cell_totals(w, rows, k, pf, K) # P x K
  B_psu <- A_psu %*% kronecker(diag(G), matrix(1, L, 1L)) # P x G
  A <- colSums(A_psu)
  B <- colSums(B_psu)
  gk <- rep(seq_len(G), each = L)
  n_grp <- tabulate(g, nbins = G)
  n_cell <- tabulate(k, nbins = K)
  live_g <- n_grp > 0L & B > 0
  live <- live_g[gk]
  p <- ifelse(live, A / B[gk], NA_real_)
  Z <- (A_psu - sweep(B_psu[, gk, drop = FALSE], 2L, p, `*`))
  Z <- sweep(Z, 2L, B[gk], `/`)
  v_all <- matrix(NA_real_, K, K)
  if (any(live)) {
    if (!all(is.finite(Z[, live]))) {
      return(NULL)
    }
    v_all[live, live] <- pr_taylor_v(Z[, live, drop = FALSE], pf,
      ctx$lonely.psu)
  }
  se <- rep(NA_real_, K)
  se[live] <- sqrt(pmax(0, diag(v_all)[live]))
  # .srs_mean_var() of the level indicator over the group, closed form.
  n_nz <- tabulate(g[w != 0], nbins = G)[gk]
  ss <- A * (1 - p)^2 + (B[gk] - A) * p^2
  srs <- n_nz / (n_nz - 1) * ss / B[gk] / n_nz
  srs[n_nz < 2L] <- NA_real_
  list(
    pct = p,
    se = se,
    se_srs = ifelse(live, sqrt(srs), NA_real_),
    n = ifelse(live, n_cell, 0L),
    n_weighted = ifelse(live, A, 0),
    v = v_all
  )
}

# Replicate: every (group, level) proportion from one rowsum() of the
# replicate matrix over the denominator rows.
pr_freqs_rep <- function(design, rows, g, l, G, L) {
  vars <- design@variables
  K <- G * L
  w <- design@data[[vars$weights]][rows]
  k <- (g - 1L) * L + l
  gk <- rep(seq_len(G), each = L)
  R <- length(vars$repweights)
  Ar <- pr_rep_rowsum(design, rows, k, K)
  Br <- rowsum(Ar, gk, reorder = TRUE)[gk, , drop = FALSE]
  sums <- matrix(0, K, 1L)
  s1 <- rowsum(w, k, reorder = TRUE)
  sums[as.integer(rownames(s1)), ] <- s1
  A <- sums[, 1L]
  B <- rowsum(A, gk, reorder = TRUE)[gk, 1L]
  n_grp <- tabulate(g, nbins = G)[gk]
  n_cell <- tabulate(k, nbins = K)
  live <- n_grp > 0L & B > 0
  p <- ifelse(live, A / B, NA_real_)
  theta <- ifelse(Br > 0, Ar / Br, NA_real_)
  if (anyNA(theta[live, , drop = FALSE])) {
    return(NULL)
  }
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1, R)
  centre <- if (isTRUE(vars$mse)) p else rowMeans(theta[, rscales > 0,
    drop = FALSE])
  dev <- theta - centre
  se <- sqrt(pmax(0, as.vector((dev^2) %*% rscales) * vars$scale))
  v_all <- matrix(NA_real_, K, K)
  dl <- dev[live, , drop = FALSE]
  v_all[live, live] <- (dl %*% (t(dl) * rscales)) * vars$scale
  ss <- A * (1 - p)^2 + (B - A) * p^2
  srs <- n_grp / (n_grp - 1) * ss / B / n_grp
  srs[n_grp < 2L] <- NA_real_
  list(
    pct = p,
    se = ifelse(live, se, NA_real_),
    se_srs = ifelse(live, sqrt(srs), NA_real_),
    n = ifelse(live, n_cell, 0L),
    n_weighted = ifelse(live, A, 0),
    v = v_all
  )
}

pr_get_freqs <- function(
  design,
  x,
  group = NULL,
  variance = NULL,
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore"
) {
  .check_unsupported_class(design, "get_freqs")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)
  var_names <- .resolve_tidy_select(x_quo, design@data)
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  fallback <- function() {
    if (isTRUE(getOption("round2.no_fallback"))) stop("fell back")
    get_freqs(
      design,
      {{ x }},
      group = {{ group }},
      variance = variance,
      conf_level = conf_level,
      n_weighted = n_weighted,
      decimals = decimals,
      min_cell_n = min_cell_n,
      na.rm = na.rm,
      label_values = label_values,
      label_vars = label_vars,
      name_style = name_style
    )
  }
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate)
  if (length(var_names) != 1L || !na.rm || !(taylor || replicate)) {
    return(fallback())
  }
  if (length(group_vars) > 0L) {
    for (gv in group_vars) {
      gv_vals <- design@data[[gv]][domain_mask]
      uniq_lvls <- unique(gv_vals[!is.na(gv_vals)])
      if (length(uniq_lvls) < 2L) {
        return(fallback()) # the package raises the single-level warning
      }
    }
    cells <- pr_cells(design@data, group_vars, domain_mask, na.rm)
  } else {
    cells <- list(
      combos = data.frame(),
      id = as.integer(domain_mask),
      G = 1L
    )
  }
  vn <- var_names[[1L]]
  x_meta_list <- stats::setNames(list(.extract_var_meta(design, vn)), vn)
  x_col <- design@data[[vn]]
  vl <- x_meta_list[[vn]]$value_labels
  vl_map <- .value_label_map(vl, x_col)
  x_domain <- x_col[domain_mask]
  levels_vn <- .get_levels(x_domain, na.rm)
  if (length(levels_vn) == 0L) {
    return(fallback()) # the package warns and returns 0 rows
  }
  L <- length(levels_vn)
  lcode_all <- if (is.factor(x_col)) {
    match(levels(x_col), levels_vn)[as.integer(x_col)]
  } else {
    match(x_col, levels_vn)
  }
  sel <- cells$id > 0L & !is.na(x_col)
  rows <- which(sel)
  g <- cells$id[rows]
  l <- lcode_all[rows]
  G <- cells$G
  res <- if (taylor) {
    ctx <- .cell_context(design)
    pr_freqs_taylor(design, rows, g, l, G, L, ctx)
  } else {
    pr_freqs_rep(design, rows, g, l, G, L)
  }
  if (is.null(res)) {
    return(fallback())
  }
  small <- res$n > 0L & res$n < min_cell_n
  n_small <- sum(small)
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
  disp <- vapply(
    levels_vn,
    function(lv) .level_display(lv, vl_map, label_values),
    character(1L)
  )
  focal <- rep(unname(disp), times = G)
  var_cols <- .add_variance_cols(
    se_vec = res$se,
    estimate_vec = res$pct,
    se_srs_vec = res$se_srs,
    conf_level = conf_level,
    degf = Inf,
    variance = variance
  )
  col_vecs <- list()
  col_vecs[[vn]] <- .focal_level_column(focal, vl, label_values)
  col_vecs$pct <- res$pct
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- res$n
  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- res$n_weighted
  }
  groups_df <- if (length(group_vars) > 0L) {
    gd <- cells$combos[rep(seq_len(G), each = L), , drop = FALSE]
    rownames(gd) <- NULL
    .apply_group_labels(gd, group_vars, design, label_values)
  } else {
    data.frame()
  }
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = .build_group_meta(design, group_vars),
    x = x_meta_list
  )
  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    "survey_freqs",
    design,
    meta_args,
    FREQS_META_KEYS,
    estimate_cols = c("pct"),
    statistic = "freq"
  )
  result <- .attach_joint_vcov(result, design, NULL, v = res$v)
  result <- .store_confint_inputs(result, res$pct, res$se)
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}

for (.nm in c("pr_freqs_taylor", "pr_freqs_rep", "pr_get_freqs")) {
  f <- get(.nm)
  environment(f) <- sc_ns
  assign(.nm, f)
}
rm(.nm, f)
