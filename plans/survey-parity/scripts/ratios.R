# get_ratios() against survey::svyratio() / svyby(svyratio).
# Numerator y1, denominator y4 (positive, mean about 70).
# Run from the package root: Rscript plans/survey-parity/scripts/ratios.R
source("plans/survey-parity/scripts/_harness.R")

ratios_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    num = "y1",
    den = "y4"
  ),
  na_rm_T = list(
    name = "na_rm_T",
    kind = "edge",
    edge = "na_rm_T",
    num = "yna",
    den = "y4"
  ),
  na_rm_F = list(
    name = "na_rm_F",
    kind = "edge",
    edge = "na_rm_F",
    num = "yna",
    den = "y4",
    na.rm = FALSE
  ),
  all_na = list(
    name = "all_na",
    kind = "edge",
    edge = "all_na",
    num = "yallna",
    den = "y4"
  ),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    num = "y1",
    den = "y4",
    group_var = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    num = "y1",
    den = "y4",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    num = "yconst",
    den = "y4"
  ),
  constant_den = list(
    name = "constant_den",
    kind = "edge",
    edge = "constant",
    num = "y1",
    den = "yconst"
  ),
  logical = list(
    name = "logical",
    kind = "edge",
    edge = "logical",
    num = "yl",
    den = "y4",
    sv_num = ~yl_num
  ),
  labelled = list(
    name = "labelled",
    kind = "edge",
    edge = "labelled",
    num = "ylab",
    den = "y4",
    sv_num = ~ylab_num
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    num = "y1",
    den = "y4",
    small = TRUE
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    num = "y1",
    den = "y4",
    conf = 0.90
  ),
  allvar = list(
    name = "allvar",
    kind = "option",
    edge = "none",
    num = "y1",
    den = "y4",
    variance = c("se", "ci", "var", "deff")
  )
)

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  variance <- if (is.null(v$variance)) c("se", "ci") else v$variance
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  res <- rlang::inject(get_ratios(
    pair$sc,
    !!rlang::sym(v$num),
    !!rlang::sym(v$den),
    group = !!parity_group_arg(spec),
    variance = variance,
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  ))
  out <- data.frame(
    key = parity_key(res, spec),
    est = res$ratio,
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
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  num <- if (is.null(v$sv_num)) stats::reformulate(v$num) else v$sv_num
  den <- stats::reformulate(v$den)
  want_deff <- !is.null(v$variance) && "deff" %in% v$variance
  if (length(spec$group) == 0L) {
    r <- svyratio(num, den, pair$sv, na.rm = na_rm, deff = want_deff)
    keys <- "all"
  } else {
    r <- svyby(
      num,
      stats::reformulate(spec$group),
      pair$sv,
      svyratio,
      denominator = den,
      na.rm = na_rm,
      deff = want_deff,
      keep.var = TRUE,
      covmat = FALSE
    )
    keys <- names(stats::coef(r))
  }
  ci <- stats::confint(r, level = conf)
  out <- data.frame(
    key = keys,
    est = as.numeric(stats::coef(r)),
    se = as.numeric(as.matrix(SE(r))),
    ci_low = as.numeric(ci[, 1L]),
    ci_high = as.numeric(ci[, 2L])
  )
  if (!is.null(v$variance) && "var" %in% v$variance) {
    out$var <- out$se^2
  }
  if (want_deff) {
    out$deff <- as.numeric(as.matrix(survey::deff(r)))
  }
  out
}

plan <- parity_plan(ratios_variants)
t0 <- Sys.time()
rows <- parity_run("ratios", "get_ratios", plan, ratios_variants, f_sc, f_sv)
parity_write(rows, "ratios")
cat(
  "ratios:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
