# Prototype get_totals() and get_ratios() on the round-2 engine. Numeric
# variables and na.rm = TRUE only; other calls go to the package function.
# Every check, warning and error class of those paths is kept, in the same
# order: on the Taylor route the variance step (where a lonely-PSU abort
# fires) runs before the zero-denominator check, as in the package.
#
# Source after round2-engine.R.

# Linear statistics of every cell on a Taylor design. a, b: values on the
# selected rows (b = NULL means 1). kind "total": estimate sum(w a),
# influence w a. kind "ratio": estimate sum(w a) / sum(w b), influence
# w (a - r b) / sum(w b).
pr_lin_taylor <- function(design, rows, g, G, a, b, kind, ctx) {
  if (!is.null(design@calibration) && length(design@calibration) > 0L) {
    return(NULL)
  }
  pf <- pr_psu_frame(ctx$mats)
  if (is.null(pf)) {
    return(NULL)
  }
  w <- design@data[[design@variables$weights]][rows]
  cols <- if (is.null(b)) cbind(w, w * a) else cbind(w, w * a, w * b)
  s <- rowsum(cols, g, reorder = TRUE)
  sums <- matrix(0, G, ncol(cols))
  sums[as.integer(rownames(s)), ] <- s
  N <- sums[, 1L]
  A <- sums[, 2L]
  B <- if (is.null(b)) N else sums[, 3L]
  n_g <- tabulate(g, nbins = G)
  live <- n_g > 0L & N > 0
  if (kind == "total") {
    est <- A
    infl <- w * a
  } else {
    est <- A / B
    z <- a - est[g] * b
    infl <- (w * z) / B[g]
  }
  if (!all(is.finite(infl[live[g]]))) {
    return(NULL)
  }
  Z <- pr_psu_cell_totals(infl, rows, g, pf, G)
  v_all <- matrix(NA_real_, G, G)
  if (any(live)) {
    v_all[live, live] <- pr_taylor_v(Z[, live, drop = FALSE], pf,
      ctx$lonely.psu)
  }
  se <- rep(NA_real_, G)
  se[live] <- sqrt(pmax(0, diag(v_all)[live]))
  srs_y <- if (kind == "total") a else z
  srs <- pr_srs_var(srs_y, w, g, G)
  list(est = est, se = se, srs = srs, n = n_g, N = N, B = B, v = v_all,
    live = live)
}

# Linear statistics of every cell on a replicate design: per-replicate totals
# from rowsum() of the replicate matrix over the selected rows.
pr_lin_rep <- function(design, rows, g, G, a, b, kind) {
  vars <- design@variables
  w <- design@data[[vars$weights]][rows]
  cols <- if (is.null(b)) cbind(w, w * a) else cbind(w, w * a, w * b)
  s <- rowsum(cols, g, reorder = TRUE)
  sums <- matrix(0, G, ncol(cols))
  sums[as.integer(rownames(s)), ] <- s
  N <- sums[, 1L]
  A <- sums[, 2L]
  B <- if (is.null(b)) N else sums[, 3L]
  n_g <- tabulate(g, nbins = G)
  live <- n_g > 0L & N > 0
  R <- length(vars$repweights)
  Ar <- pr_rep_rowsum(design, rows, g, G, mult = a)
  if (kind == "total") {
    est <- A
    theta <- Ar
  } else {
    est <- A / B
    Br <- pr_rep_rowsum(design, rows, g, G, mult = b)
    theta <- ifelse(abs(Br) > 0, Ar / Br, NA_real_)
  }
  if (anyNA(theta[live, , drop = FALSE])) {
    return(NULL)
  }
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1, R)
  centre <- if (isTRUE(vars$mse)) est else rowMeans(theta[, rscales > 0,
    drop = FALSE])
  dev <- theta - centre
  se <- sqrt(pmax(0, as.vector((dev^2) %*% rscales) * vars$scale))
  v_all <- matrix(NA_real_, G, G)
  dl <- dev[live, , drop = FALSE]
  v_all[live, live] <- (dl %*% (t(dl) * rscales)) * vars$scale
  srs_y <- if (kind == "total") a else a - est[g] * b
  srs <- pr_srs_var(srs_y, w, g, G, n_rule = "rows")
  list(est = est, se = ifelse(live, se, NA_real_), srs = srs, n = n_g,
    N = N, B = B, v = v_all, live = live)
}

# Shared tail: small-cell warning, columns, groups, meta, tibble, vcov,
# confint inputs, decimals, name style.
pr_finish <- function(
  design, est_name, est, se, se_srs, n, nw, v, cls, keys, statistic,
  meta_args, cells, group_vars, variance, conf_level, n_weighted, decimals,
  min_cell_n, label_values, name_style
) {
  n_small <- sum(n > 0L & n < min_cell_n)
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
  var_cols <- .add_variance_cols(
    se_vec = se,
    estimate_vec = est,
    se_srs_vec = se_srs,
    conf_level = conf_level,
    degf = Inf,
    variance = variance
  )
  col_vecs <- stats::setNames(list(est), est_name)
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- n
  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- nw
  }
  groups_df <- if (length(group_vars) > 0L) {
    .apply_group_labels(cells$combos, group_vars, design, label_values)
  } else {
    data.frame()
  }
  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    cls,
    design,
    meta_args,
    keys,
    estimate_cols = est_name,
    statistic = statistic
  )
  result <- .attach_joint_vcov(result, design, NULL, v = v)
  result <- .store_confint_inputs(result, est, se)
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}

# The single-level warning loop and the cells, as the package functions do.
pr_group_setup <- function(design, group_vars, domain_mask, na.rm) {
  if (length(group_vars) == 0L) {
    return(list(combos = data.frame(), id = as.integer(domain_mask), G = 1L))
  }
  for (gv in group_vars) {
    gv_vals <- design@data[[gv]][domain_mask]
    uniq_lvls <- unique(gv_vals[!is.na(gv_vals)])
    if (length(uniq_lvls) < 2L) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "Grouping variable {.field {gv}} has only one observed level ",
            if (length(uniq_lvls) == 1L) {
              "({.val {as.character(uniq_lvls[[1L]])}})."
            } else {
              "."
            },
            " Grouped estimates will have a single row."
          )
        ),
        class = "surveycore_warning_single_level"
      )
    }
  }
  pr_cells(design@data, group_vars, domain_mask, na.rm)
}

pr_get_totals <- function(
  design, x, group = NULL, variance = "ci", conf_level = 0.95,
  n_weighted = FALSE, decimals = NULL, min_cell_n = 30L, na.rm = TRUE,
  label_values = TRUE, label_vars = TRUE, name_style = "surveycore"
) {
  .check_unsupported_class(design, "get_totals")
  .validate_shared_args(variance, conf_level, name_style,
    decimals = decimals, na.rm = na.rm)
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)
  fallback <- function() {
    if (isTRUE(getOption("round2.no_fallback"))) stop("fell back")
    get_totals(design, {{ x }}, group = {{ group }}, variance = variance,
      conf_level = conf_level, n_weighted = n_weighted, decimals = decimals,
      min_cell_n = min_cell_n, na.rm = na.rm, label_values = label_values,
      label_vars = label_vars, name_style = name_style)
  }
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate)
  x_names <- .resolve_tidy_select(x_quo, design@data)
  if (length(x_names) != 1L || !na.rm || !(taylor || replicate)) {
    return(fallback())
  }
  x_name <- x_names[[1L]]
  x_col <- design@data[[x_name]]
  if (!is.numeric(x_col) || is.factor(x_col)) {
    return(fallback())
  }
  .check_numeric_variable(x_col, x_name, fn = "get_totals")
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  cells <- pr_group_setup(design, group_vars, domain_mask, na.rm)
  x_meta <- .extract_var_meta(design, x_name)
  rows <- which(cells$id > 0L & !is.na(x_col))
  g <- cells$id[rows]
  res <- if (taylor) {
    pr_lin_taylor(design, rows, g, cells$G, x_col[rows], NULL, "total",
      .cell_context(design))
  } else {
    pr_lin_rep(design, rows, g, cells$G, x_col[rows], NULL, "total")
  }
  if (is.null(res)) {
    return(fallback())
  }
  live <- res$live
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = .build_group_meta(design, group_vars),
    x = stats::setNames(list(x_meta), x_name)
  )
  pr_finish(
    design, "total",
    ifelse(live, res$est, NA_real_),
    ifelse(live, res$se, NA_real_),
    ifelse(live, res$N * sqrt(res$srs), NA_real_),
    res$n, ifelse(live, res$N, 0), res$v,
    "survey_totals", TOTALS_META_KEYS, "total", meta_args, cells,
    group_vars, variance, conf_level, n_weighted, decimals, min_cell_n,
    label_values, name_style
  )
}

pr_get_ratios <- function(
  design, numerator, denominator, group = NULL, variance = "ci",
  conf_level = 0.95, n_weighted = FALSE, decimals = NULL, min_cell_n = 30L,
  na.rm = TRUE, label_values = TRUE, label_vars = TRUE,
  name_style = "surveycore"
) {
  .check_unsupported_class(design, "get_ratios")
  .validate_shared_args(variance, conf_level, name_style,
    decimals = decimals, na.rm = na.rm)
  num_quo <- rlang::enquo(numerator)
  denom_quo <- rlang::enquo(denominator)
  group_quo <- rlang::enquo(group)
  fallback <- function() {
    if (isTRUE(getOption("round2.no_fallback"))) stop("fell back")
    get_ratios(design, {{ numerator }}, {{ denominator }},
      group = {{ group }}, variance = variance, conf_level = conf_level,
      n_weighted = n_weighted, decimals = decimals, min_cell_n = min_cell_n,
      na.rm = na.rm, label_values = label_values, label_vars = label_vars,
      name_style = name_style)
  }
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate)
  num_names <- .resolve_tidy_select(num_quo, design@data)
  denom_names <- .resolve_tidy_select(denom_quo, design@data)
  if (length(num_names) != 1L || length(denom_names) != 1L || !na.rm ||
    !(taylor || replicate)) {
    return(fallback()) # the package raises the variable-count errors
  }
  num_name <- num_names[[1L]]
  denom_name <- denom_names[[1L]]
  y_col <- design@data[[num_name]]
  x_col <- design@data[[denom_name]]
  .check_numeric_variable(y_col, num_name, fn = "get_ratios",
    arg = "numerator")
  .check_numeric_variable(x_col, denom_name, fn = "get_ratios",
    arg = "denominator")
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)
  cells <- pr_group_setup(design, group_vars, domain_mask, na.rm)
  num_meta <- .extract_var_meta(design, num_name)
  denom_meta <- .extract_var_meta(design, denom_name)
  rows <- which(cells$id > 0L & !is.na(y_col) & !is.na(x_col))
  g <- cells$id[rows]
  res <- if (taylor) {
    pr_lin_taylor(design, rows, g, cells$G, y_col[rows], x_col[rows],
      "ratio", .cell_context(design))
  } else {
    pr_lin_rep(design, rows, g, cells$G, y_col[rows], x_col[rows], "ratio")
  }
  if (is.null(res)) {
    return(fallback())
  }
  live <- res$live
  if (any(live & res$B == 0 & res$n > 0L)) {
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
      class = "surveycore_error_ratio_zero_denominator"
    )
  }
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = .build_group_meta(design, group_vars),
    numerator = c(list(name = num_name), num_meta),
    denominator = c(list(name = denom_name), denom_meta)
  )
  se_srs <- if (taylor) {
    res$N * sqrt(res$srs) / abs(res$B)
  } else {
    res$N * sqrt(res$srs) / abs(res$B)
  }
  pr_finish(
    design, "ratio",
    ifelse(live, res$est, NA_real_),
    ifelse(live, res$se, NA_real_),
    ifelse(live, se_srs, NA_real_),
    res$n, ifelse(live, res$N, NA_real_), res$v,
    "survey_ratios", RATIOS_META_KEYS, "ratio", meta_args, cells,
    group_vars, variance, conf_level, n_weighted, decimals, min_cell_n,
    label_values, name_style
  )
}

for (.nm in c("pr_lin_taylor", "pr_lin_rep", "pr_finish", "pr_group_setup",
  "pr_get_totals", "pr_get_ratios")) {
  f <- get(.nm)
  environment(f) <- sc_ns
  assign(.nm, f)
}
rm(.nm, f)
