# get_corr(method = "pearson") against the nearest survey reference.
# survey has no correlation function. The reference is svyvar(~y1 + y2):
# r = cov / sqrt(var1 * var2), and its SE is svycontrast()'s delta method on
# svyvar's coefficients and their variance. The CI reference is the Wald
# interval r +/- z * se. The statistic, p-value and df have no survey
# counterpart and are not compared here. Polychoric and polyserial have no
# survey counterpart at all.
# Run from the package root: Rscript plans/survey-parity/scripts/corr.R
source("plans/survey-parity/scripts/_harness.R")

corr_variants <- list(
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

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  res <- rlang::inject(get_corr(
    pair$sc,
    c(!!!rlang::syms(v$y)),
    group = !!parity_group_arg(spec),
    variance = c("se", "ci"),
    conf_level = conf,
    min_cell_n = 0L
  ))
  out <- data.frame(
    key = parity_key(res, spec),
    est = res$r,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high,
    n = res$n
  )
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  y <- if (is.null(v$sv_y)) v$y else v$sv_y
  z <- stats::qnorm((1 + conf) / 2)
  cells <- parity_sv_cells(pair$sv, spec)
  rows <- lapply(names(cells), function(k) {
    d <- cells[[k]]
    vv <- parity_sv_vars(d)
    keep <- stats::complete.cases(vv[, y])
    d <- subset(d, keep)
    s <- svyvar(stats::reformulate(y), d, na.rm = TRUE)
    cf <- stats::coef(s)
    vc <- attr(s, "var")
    # svyvar's coefficients are the 2 x 2 matrix in column order:
    # v11, v21, v12, v22.
    cc <- c(v11 = cf[[1]], v12 = cf[[2]], v22 = cf[[4]])
    vcc <- vc[c(1, 2, 4), c(1, 2, 4)]
    dimnames(vcc) <- list(names(cc), names(cc))
    st <- structure(cc, var = vcc, class = "svystat")
    r <- svycontrast(st, quote(v12 / sqrt(v11 * v22)))
    est <- as.numeric(stats::coef(r))
    se <- as.numeric(SE(r))
    # The CI reference is a Fisher-z interval with the delta-method SE of
    # atanh(r), which is se / (1 - r^2).
    # deriv() has no rule for atanh(), so the transform is written out.
    zr <- svycontrast(
      st,
      quote(
        0.5 *
          log(
            (1 + v12 / sqrt(v11 * v22)) /
              (1 - v12 / sqrt(v11 * v22))
          )
      )
    )
    zse <- as.numeric(SE(zr))
    data.frame(
      key = k,
      est = est,
      se = se,
      ci_low = tanh(atanh(est) - z * zse),
      ci_high = tanh(atanh(est) + z * zse)
    )
  })
  out <- do.call(rbind, rows)
  # n: rows in the domain, the group and phase 2 with both values present.
  d <- pair$sc@data
  m <- stats::complete.cases(d[, v$y])
  if (!is.null(spec$dom)) {
    m <- m & d[[spec$dom]]
  }
  if (S7::S7_inherits(pair$sc, survey_twophase)) {
    m <- m & d$subset
  }
  if (length(spec$group)) {
    key <- do.call(paste, c(lapply(spec$group, function(g) d[[g]]), sep = "."))
    out$n <- as.numeric(tapply(m, key, sum)[out$key])
  } else {
    out$n <- sum(m)
  }
  out
}

plan <- parity_plan(corr_variants)
t0 <- Sys.time()
rows <- parity_run("corr", "get_corr", plan, corr_variants, f_sc, f_sv)
parity_write(rows, "corr")
cat(
  "corr:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
