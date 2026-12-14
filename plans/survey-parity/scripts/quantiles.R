# get_quantiles() against survey::svyquantile() (interval.type = "mean",
# qrule = "math", the survey defaults) / svyby(svyquantile).
# Run from the package root: Rscript plans/survey-parity/scripts/quantiles.R
source("plans/survey-parity/scripts/_harness.R")

q_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = "y1",
    probs = c(0.25, 0.5, 0.75)
  ),
  median = list(
    name = "median",
    kind = "option",
    edge = "none",
    y = "y1",
    probs = 0.5
  ),
  tails = list(
    name = "tails",
    kind = "option",
    edge = "none",
    y = "y1",
    probs = c(0.01, 0.99)
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "y1",
    probs = c(0.25, 0.5, 0.75),
    conf = 0.90
  ),
  na_rm_T = list(
    name = "na_rm_T",
    kind = "edge",
    edge = "na_rm_T",
    y = "yna",
    probs = c(0.25, 0.5, 0.75)
  ),
  na_rm_F = list(
    name = "na_rm_F",
    kind = "edge",
    edge = "na_rm_F",
    y = "yna",
    probs = c(0.25, 0.5, 0.75),
    na.rm = FALSE
  ),
  all_na = list(
    name = "all_na",
    kind = "edge",
    edge = "all_na",
    y = "yallna",
    probs = 0.5
  ),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    y = "y1",
    probs = c(0.25, 0.5, 0.75),
    group_var = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = "y1",
    probs = 0.5,
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = "yconst",
    probs = 0.5
  ),
  logical = list(
    name = "logical",
    kind = "edge",
    edge = "logical",
    y = "yl",
    probs = 0.5,
    sv_y = "yl_num"
  ),
  labelled = list(
    name = "labelled",
    kind = "edge",
    edge = "labelled",
    y = "ylab",
    probs = 0.5,
    sv_y = "ylab_num"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    probs = 0.5,
    small = TRUE
  )
)

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  res <- rlang::inject(get_quantiles(
    pair$sc,
    !!rlang::sym(v$y),
    probs = v$probs,
    group = !!parity_group_arg(spec),
    variance = c("se", "ci"),
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L
  ))
  sv_y <- if (is.null(v$sv_y)) v$y else v$sv_y
  q <- as.numeric(sub("^p", "", res$quantile)) / 100
  lvl <- paste0(sv_y, ".", q)
  g <- if (length(spec$group)) {
    paste0(
      do.call(
        paste,
        c(
          lapply(spec$group, function(cc) {
            as.character(res[[cc]])
          }),
          sep = "."
        )
      ),
      ":"
    )
  } else {
    ""
  }
  out <- data.frame(
    key = paste0(g, lvl),
    est = res$estimate,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high
  )
  out[!grepl("(^|\\.)NA($|\\.|:)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  sv_y <- if (is.null(v$sv_y)) v$y else v$sv_y
  fml <- stats::reformulate(sv_y)
  # One svyquantile() per group cell on a subset() design. confint() on
  # svyby(svyquantile) is a symmetric Wald interval, not the Woodruff
  # interval svyquantile() itself returns, so svyby() is not the reference.
  cells <- parity_sv_cells(pair$sv, spec)
  out <- lapply(names(cells), function(k) {
    r <- svyquantile(
      fml,
      cells[[k]],
      quantiles = v$probs,
      ci = TRUE,
      se = TRUE,
      alpha = 1 - conf,
      na.rm = na_rm
    )
    est <- stats::coef(r)
    # One quantile: survey names the coefficient by the variable alone.
    if (length(v$probs) == 1L) {
      names(est) <- paste0(sv_y, ".", v$probs)
    }
    ci <- stats::confint(r)
    pre <- if (length(spec$group)) paste0(k, ":") else ""
    data.frame(
      key = paste0(pre, names(est)),
      est = as.numeric(est),
      se = as.numeric(SE(r)),
      ci_low = as.numeric(ci[, 1L]),
      ci_high = as.numeric(ci[, 2L])
    )
  })
  do.call(rbind, out)
}

plan <- parity_plan(q_variants)
t0 <- Sys.time()
rows <- parity_run("quantiles", "get_quantiles", plan, q_variants, f_sc, f_sv)
parity_write(rows, "quantiles")
cat(
  "quantiles:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
