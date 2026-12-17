# Prototype get_means(): the package's get_means() with the cell loop and the
# Taylor SE step replaced by the round-2 engine (round2-engine.R). Every input
# check, warning and error class of the package function is kept; inputs the
# engine does not cover go to the package function.
#
# Source after round2-engine.R.

pr_get_means <- function(
  design,
  x,
  group = NULL,
  variance = "ci",
  conf_level = 0.95,
  n_weighted = FALSE,
  decimals = NULL,
  min_cell_n = 30L,
  na.rm = TRUE,
  label_values = TRUE,
  label_vars = TRUE,
  name_style = "surveycore",
  rep_method = "plain"
) {
  .check_unsupported_class(design, "get_means")
  .validate_shared_args(
    variance,
    conf_level,
    name_style,
    decimals = decimals,
    na.rm = na.rm
  )
  taylor <- S7::S7_inherits(design, survey_taylor)
  replicate <- S7::S7_inherits(design, survey_replicate)
  x_quo <- rlang::enquo(x)
  group_quo <- rlang::enquo(group)
  x_names <- .resolve_tidy_select(x_quo, design@data)
  if (length(x_names) != 1L) {
    cli::cli_abort(
      c(
        "x" = "{.fn get_means} requires exactly one variable.",
        "i" = "{.arg x} resolved to {length(x_names)} variable{?s}."
      ),
      class = "surveycore_error_wrong_variable_count"
    )
  }
  x_name <- x_names[[1L]]
  x_col <- design@data[[x_name]]
  .check_numeric_variable(x_col, x_name, fn = "get_means")
  group_vars <- .resolve_groups(design, group_quo)
  domain_mask <- .apply_domain(design)

  if (length(group_vars) > 0L) {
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
    cells <- pr_cells(design@data, group_vars, domain_mask, na.rm)
  } else {
    cells <- list(
      combos = data.frame(),
      id = as.integer(domain_mask),
      G = 1L
    )
  }
  x_meta <- .extract_var_meta(design, x_name)

  res <- NULL
  if (taylor) {
    ctx <- .cell_context(design)
    res <- pr_means_taylor(design, x_col, cells$id, cells$G, ctx, na.rm)
  } else if (replicate) {
    res <- pr_means_rep(design, x_col, cells$id, cells$G, na.rm, rep_method)
  }
  if (is.null(res) || !na.rm) {
    if (isTRUE(getOption("round2.no_fallback"))) stop("fell back")
    return(get_means(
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
    ))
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

  var_cols <- .add_variance_cols(
    se_vec = res$se,
    estimate_vec = res$mean,
    se_srs_vec = res$se_srs,
    conf_level = conf_level,
    degf = Inf,
    variance = variance
  )
  col_vecs <- list(mean = res$mean)
  col_vecs <- c(col_vecs, var_cols)
  col_vecs$n <- res$n
  if (isTRUE(n_weighted)) {
    col_vecs$n_weighted <- res$n_weighted
  }
  groups_df <- if (length(group_vars) > 0L) {
    .apply_group_labels(cells$combos, group_vars, design, label_values)
  } else {
    data.frame()
  }
  meta_args <- list(
    conf_level = conf_level,
    call = match.call(),
    group = .build_group_meta(design, group_vars),
    x = stats::setNames(list(x_meta), x_name)
  )
  result <- .make_result_tibble(
    col_vecs,
    groups_df,
    "survey_means",
    design,
    meta_args,
    MEANS_META_KEYS,
    estimate_cols = c("mean"),
    statistic = "mean",
    cell_df = NULL
  )
  result <- .attach_joint_vcov(result, design, NULL, v = res$v)
  result <- .store_confint_inputs(result, res$mean, res$se)
  if (!is.null(decimals)) {
    result <- .apply_decimals(result, decimals)
  }
  .apply_name_style(result, name_style)
}
environment(pr_get_means) <- sc_ns
