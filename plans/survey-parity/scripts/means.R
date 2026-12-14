# get_means() against survey::svymean() / svyby(svymean).
# Run from the package root: Rscript plans/survey-parity/scripts/means.R
source("plans/survey-parity/scripts/_harness.R")

# Variants. kind = default | edge | option. `y` is the outcome column, `sv_y`
# the formula survey gets for it.
means_variants <- list(
  default = list(name = "default", kind = "default", edge = "none", y = "y1"),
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
  na_group_F = list(
    name = "na_group_F",
    kind = "edge",
    edge = "na_group",
    y = "y1",
    group_var = "gna",
    na.rm = FALSE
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
    y = "ych"
  ),
  factor = list(
    name = "factor",
    kind = "edge",
    edge = "factor_unused",
    y = "f_unused"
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
  ),
  deff_replace = list(
    name = "deff_replace",
    kind = "option",
    edge = "none",
    y = "y1",
    variance = c("se", "ci", "deff"),
    sv_deff = "replace"
  )
)

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  variance <- if (is.null(v$variance)) c("se", "ci") else v$variance
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  res <- rlang::inject(get_means(
    pair$sc,
    !!rlang::sym(v$y),
    group = !!parity_group_arg(spec),
    variance = variance,
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  ))
  # na.rm = FALSE keeps an NA group row; survey's svyby drops it.
  out <- data.frame(
    key = parity_key(res, spec),
    est = res$mean,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high,
    n = res$n
  )
  if ("var" %in% names(res)) {
    out$var <- res$var
  }
  if ("deff" %in% names(res)) {
    out$deff <- res$deff
  }
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  fml <- if (is.null(v$sv_y)) stats::reformulate(v$y) else v$sv_y
  want_deff <- !is.null(v$variance) && "deff" %in% v$variance
  if (want_deff && !is.null(v$sv_deff)) {
    want_deff <- v$sv_deff
  }
  out <- parity_sv_std(
    pair$sv,
    spec,
    fml,
    svymean,
    level = conf,
    deff = want_deff,
    na.rm = na_rm
  )
  if (!is.null(v$variance) && "var" %in% v$variance) {
    out$var <- out$se^2
  }
  d <- pair$sc@data
  p2 <- if (S7::S7_inherits(pair$sc, survey_twophase)) d$subset else NULL
  n <- parity_sv_n(d, spec, if (na_rm) v$y else NULL, phase2 = p2)
  out$n <- if (length(spec$group)) as.numeric(n[out$key]) else n
  out
}

plan <- parity_plan(means_variants)
t0 <- Sys.time()
rows <- parity_run("means", "get_means", plan, means_variants, f_sc, f_sv)
parity_write(rows, "means")
cat(
  "means:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
