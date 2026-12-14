# get_totals() against survey::svytotal() / svyby(svytotal).
# Three forms of x: a numeric column, a factor (one row per level), and no x
# (the population size, compared with svytotal(~one)).
# Run from the package root: Rscript plans/survey-parity/scripts/totals.R
source("plans/survey-parity/scripts/_harness.R")

totals_variants <- list(
  default = list(name = "default", kind = "default", edge = "none", y = "y1"),
  factor = list(
    name = "factor",
    kind = "option",
    edge = "none",
    y = "f",
    level = TRUE
  ),
  popsize = list(name = "popsize", kind = "option", edge = "none", y = NULL),
  na_rm_T = list(name = "na_rm_T", kind = "edge", edge = "na_rm_T", y = "yna"),
  na_rm_F = list(
    name = "na_rm_F",
    kind = "edge",
    edge = "na_rm_F",
    y = "yna",
    na.rm = FALSE
  ),
  all_na = list(name = "all_na", kind = "edge", edge = "all_na", y = "yallna"),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    y = "y1",
    group_var = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = "y1",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = "yconst"
  ),
  logical = list(
    name = "logical",
    kind = "edge",
    edge = "logical",
    y = "yl",
    sv_y = ~yl_num
  ),
  character = list(
    name = "character",
    kind = "edge",
    edge = "character",
    y = "ych",
    level = TRUE,
    sv_y = ~f
  ),
  factor_unused = list(
    name = "factor_unused",
    kind = "edge",
    edge = "factor_unused",
    y = "f_unused",
    level = TRUE
  ),
  labelled = list(
    name = "labelled",
    kind = "edge",
    edge = "labelled",
    y = "ylab",
    sv_y = ~ylab_num
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    small = TRUE
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "y1",
    conf = 0.90
  ),
  allvar = list(
    name = "allvar",
    kind = "option",
    edge = "none",
    y = "y1",
    variance = c("se", "ci", "var", "deff")
  )
)

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  variance <- if (is.null(v$variance)) c("se", "ci") else v$variance
  if (is.null(v$y)) {
    variance <- setdiff(variance, "deff")
  }
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  x_arg <- if (is.null(v$y)) NULL else rlang::sym(v$y)
  res <- rlang::inject(get_totals(
    pair$sc,
    !!x_arg,
    group = !!parity_group_arg(spec),
    variance = unique(c("se", variance)),
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  ))
  # The survey side names a level "f<level>"; a character outcome is compared
  # with the factor column f, so its prefix is "f" too.
  key <- if (isTRUE(v$level)) {
    parity_key(
      res,
      spec,
      level_col = v$y,
      level_prefix = if (v$y == "ych") "f" else v$y
    )
  } else {
    parity_key(res, spec)
  }
  out <- data.frame(
    key = key,
    est = res$total,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high
  )
  if ("var" %in% names(res)) {
    out$var <- res$var
  }
  if ("deff" %in% names(res)) {
    out$deff <- res$deff
  }
  if (!isTRUE(v$level) && !is.null(v$y)) {
    out$n <- res$n
  }
  out[!grepl("(^|\\.|:)NA($|\\.|:)|fNA$", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  fml <- if (!is.null(v$sv_y)) {
    v$sv_y
  } else if (is.null(v$y)) {
    ~one
  } else {
    stats::reformulate(v$y)
  }
  want_deff <- !is.null(v$variance) && "deff" %in% v$variance && !is.null(v$y)
  out <- parity_sv_std(
    pair$sv,
    spec,
    fml,
    svytotal,
    level = conf,
    deff = want_deff,
    na.rm = na_rm
  )
  if (!is.null(v$variance) && "var" %in% v$variance) {
    out$var <- out$se^2
  }
  if (!isTRUE(v$level) && !is.null(v$y)) {
    d <- pair$sc@data
    p2 <- if (S7::S7_inherits(pair$sc, survey_twophase)) d$subset else NULL
    n <- parity_sv_n(d, spec, if (na_rm) v$y else NULL, phase2 = p2)
    out$n <- if (length(spec$group)) as.numeric(n[out$key]) else n
  }
  out
}

plan <- parity_plan(totals_variants)
t0 <- Sys.time()
rows <- parity_run("totals", "get_totals", plan, totals_variants, f_sc, f_sv)
parity_write(rows, "totals")
cat(
  "totals:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
