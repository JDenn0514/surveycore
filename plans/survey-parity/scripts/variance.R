# get_variance() and get_covariance() against survey::svyvar().
# Grouped cells use subset() per group level on the survey side, which is the
# domain estimator svyby() also uses.
# Run from the package root: Rscript plans/survey-parity/scripts/variance.R
source("plans/survey-parity/scripts/_harness.R")

var_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = c("y1", "y2")
  ),
  na_rm_T = list(
    name = "na_rm_T",
    kind = "edge",
    edge = "na_rm_T",
    y = c("yna", "y2")
  ),
  na_rm_F = list(
    name = "na_rm_F",
    kind = "edge",
    edge = "na_rm_F",
    y = c("yna", "y2"),
    na.rm = FALSE
  ),
  listwise = list(
    name = "listwise",
    kind = "option",
    edge = "na_rm_T",
    y = c("yna", "y2"),
    na_handling = "listwise"
  ),
  all_na = list(
    name = "all_na",
    kind = "edge",
    edge = "all_na",
    y = c("yallna", "y2")
  ),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    y = c("y1", "y2"),
    group_var = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = c("y1", "y2"),
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = c("yconst", "y2")
  ),
  logical = list(
    name = "logical",
    kind = "edge",
    edge = "logical",
    y = c("yl", "y2"),
    sv_y = c("yl_num", "y2")
  ),
  labelled = list(
    name = "labelled",
    kind = "edge",
    edge = "labelled",
    y = c("ylab", "y2"),
    sv_y = c("ylab_num", "y2")
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = c("y1", "y2"),
    small = TRUE
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = c("y1", "y2"),
    conf = 0.90
  )
)

# Group cells of a spec as a list of (key, logical mask over sv variables).
.group_cells <- function(vars, spec) {
  if (length(spec$group) == 0L) {
    return(list(all = rep(TRUE, nrow(vars))))
  }
  key <- do.call(paste, c(lapply(spec$group, function(g) vars[[g]]), sep = "."))
  levs <- sort(unique(key[!is.na(key) & !grepl("(^|\\.)NA($|\\.)", key)]))
  stats::setNames(lapply(levs, function(l) !is.na(key) & key == l), levs)
}

.sv_vars <- function(sv) {
  if (inherits(sv, c("twophase", "twophase2"))) {
    sv$phase2$variables
  } else {
    sv$variables
  }
}

# survey side: svyvar over the cells; `pick` chooses the coefficient
# (1 = var of first, 2 = covariance).
.sv_var <- function(pair, spec, v, pick) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  y <- if (is.null(v$sv_y)) v$y else v$sv_y
  fml <- if (pick == 1L) stats::reformulate(y[1L]) else stats::reformulate(y)
  cells <- .group_cells(.sv_vars(pair$sv), spec)
  z <- stats::qnorm((1 + conf) / 2)
  rows <- lapply(names(cells), function(k) {
    m <- cells[[k]]
    d <- if (length(spec$group)) subset(pair$sv, m) else pair$sv
    if (isTRUE(v$na_handling == "listwise")) {
      vv <- .sv_vars(d)
      d <- subset(d, stats::complete.cases(vv[, y]))
    }
    r <- svyvar(fml, d, na.rm = na_rm)
    est <- as.numeric(stats::coef(r))[pick]
    se <- as.numeric(SE(r))[pick]
    data.frame(
      key = k,
      est = est,
      se = se,
      ci_low = est - z * se,
      ci_high = est + z * se
    )
  })
  do.call(rbind, rows)
}

f_sc_var <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  res <- rlang::inject(get_variance(
    pair$sc,
    !!rlang::sym(v$y[1L]),
    group = !!parity_group_arg(spec),
    variance = c("se", "ci"),
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  ))
  out <- data.frame(
    key = parity_key(res, spec),
    est = res$variance,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high
  )
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

f_sc_cov <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  args <- list(
    variance = c("se", "ci"),
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  )
  res <- rlang::inject(get_covariance(
    pair$sc,
    c(!!!rlang::syms(v$y)),
    group = !!parity_group_arg(spec),
    !!!args
  ))
  out <- data.frame(
    key = parity_key(res, spec),
    est = res$covariance,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high
  )
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

plan <- parity_plan(var_variants)
# get_variance() takes one column, so the listwise option only means
# something for get_covariance().
plan_var <- plan[plan$variant != "listwise", ]
t0 <- Sys.time()
rows <- parity_run(
  "variance",
  "get_variance",
  plan_var,
  var_variants,
  f_sc_var,
  function(p, s, v) .sv_var(p, s, v, 1L)
)
parity_write(rows, "variance")
print(table(rows$status))
rows <- parity_run(
  "covariance",
  "get_covariance",
  plan,
  var_variants,
  f_sc_cov,
  function(p, s, v) .sv_var(p, s, v, 2L)
)
parity_write(rows, "covariance")
print(table(rows$status))
cat(
  "variance + covariance in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
