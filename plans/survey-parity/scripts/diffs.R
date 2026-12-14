# get_diffs() against a reference built from survey::svyglm().
# Run from the package root: Rscript plans/survey-parity/scripts/diffs.R
#
# survey has no get_diffs(). The reference fits the same model with svyglm()
# (y ~ treats [* group] [+ covariates]) and computes each difference by hand
# from that fit:
#
#   est   the weighted average, over the rows used in the fit (within each
#         group), of mu(treats = k) - mu(treats = ref), where mu is the
#         linear predictor (scale = "link", or any gaussian model) or the
#         inverse link of it (scale = "ame"). For a gaussian model with no
#         covariates and no group this is the svyglm coefficient.
#   se    the delta method with analytic derivatives and vcov(svyglm), so the
#         variance is survey's design-based one.
#   p, ci t with svyglm's df.residual (degf - p + 1).
#   pct_change  est / the weighted mean of the fitted values of the rows
#         observed at the reference level (within each group).
#   n     rows used in the fit, per level and group, with a positive weight.
#   df    attr(result, ".survey_result")$df against svyglm's df.residual.
#
# The weights in the averages are svyglm's prior weights. They are survey's
# weights rescaled to mean 1, and an average does not depend on the scale.
source("plans/survey-parity/scripts/_models.R")

DF <- models_frame()

diffs_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = "y1",
    treats = "f"
  ),
  covariates = list(
    name = "covariates",
    kind = "option",
    edge = "none",
    y = "y1",
    treats = "f",
    cov = "y2"
  ),
  ref_b = list(
    name = "ref_b",
    kind = "option",
    edge = "none",
    y = "y1",
    treats = "f",
    ref = "b"
  ),
  holm = list(
    name = "holm",
    kind = "option",
    edge = "none",
    y = "y1",
    treats = "f",
    padj = "holm"
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "y1",
    treats = "f",
    conf = 0.90
  ),
  pct = list(
    name = "pct",
    kind = "option",
    edge = "none",
    y = "y1",
    treats = "f",
    pct = TRUE
  ),
  binom_ame = list(
    name = "binom_ame",
    kind = "option",
    edge = "none",
    y = "y3",
    treats = "f",
    fam = "quasibinomial",
    scale = "ame"
  ),
  binom_link = list(
    name = "binom_link",
    kind = "option",
    edge = "none",
    y = "y3",
    treats = "f",
    fam = "quasibinomial",
    scale = "link"
  ),
  binom_ame_cov = list(
    name = "binom_ame_cov",
    kind = "option",
    edge = "none",
    y = "y3",
    treats = "f",
    fam = "quasibinomial",
    scale = "ame",
    cov = "y2"
  ),
  na_y = list(
    name = "na_y",
    kind = "edge",
    edge = "na_outcome",
    y = "yna",
    treats = "f"
  ),
  na_treats = list(
    name = "na_treats",
    kind = "edge",
    edge = "na_treats",
    y = "y1",
    treats = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = "y1",
    treats = "f",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = "yconst",
    treats = "f"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    treats = "f",
    small = TRUE
  )
)

v_fam <- function(v) {
  if (is.null(v$fam)) stats::gaussian() else get(v$fam, asNamespace("stats"))()
}

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  extra <- if (is.null(v$fam)) list() else list(family = v_fam(v))
  res <- rlang::inject(get_diffs(
    pair$sc,
    !!rlang::sym(v$y),
    !!rlang::sym(v$treats),
    group = !!parity_group_arg(spec),
    covariates = !!v$cov,
    ref_level = !!v$ref,
    pval_adj = !!v$padj,
    show_pct_change = !!isTRUE(v$pct),
    scale = !!(if (is.null(v$scale)) "ame" else v$scale),
    variance = c("se", "ci"),
    conf_level = !!conf,
    min_cell_n = 0L,
    label_values = FALSE,
    !!!extra
  ))
  ref <- if (is.null(v$ref)) {
    levels(factor(pair$sc@data[[v$treats]]))[1L]
  } else {
    v$ref
  }
  lev <- as.character(res[[v$treats]])
  keep <- lev != ref
  key <- parity_key(res[keep, ], spec, whole_key = "", level_col = v$treats)
  out <- rbind(
    lng("est", key, res$estimate[keep]),
    lng("se", key, res$se[keep]),
    lng("ci_low", key, res$ci_low[keep]),
    lng("ci_high", key, res$ci_high[keep]),
    lng("p", key, res$p_value[keep]),
    lng("n", key, res$n[keep]),
    lng("df", "all", unique(attr(res, ".survey_result")$df))
  )
  if ("pct_change" %in% names(res)) {
    out <- rbind(out, lng("pct_change", key, res$pct_change[keep]))
  }
  out
}

# The hand reference from one svyglm fit.
sv_diffs <- function(sv, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  scale <- if (is.null(v$scale)) "ame" else v$scale
  fam <- v_fam(v)
  rhs <- v$treats
  if (length(spec$group)) {
    rhs <- paste(c(v$treats, spec$group), collapse = " * ")
  }
  if (!is.null(v$cov)) {
    rhs <- paste(c(rhs, v$cov), collapse = " + ")
  }
  fit <- do.call(
    svyglm,
    list(
      formula = stats::reformulate(rhs, v$y),
      design = sv,
      family = fam
    )
  )
  mf <- stats::model.frame(fit)
  w <- as.numeric(fit$prior.weights)
  tt <- stats::delete.response(stats::terms(fit))
  lv <- fit$xlevels[[v$treats]]
  ref <- if (is.null(v$ref)) lv[1L] else v$ref
  b <- stats::coef(fit)
  V <- stats::vcov(fit)
  link_only <- scale == "link" || fam$family == "gaussian"
  pieces <- function(k) {
    m <- mf
    m[[v$treats]] <- factor(rep(k, nrow(m)), levels = lv)
    X <- stats::model.matrix(
      tt,
      m,
      contrasts.arg = fit$contrasts,
      xlev = fit$xlevels
    )
    eta <- drop(X %*% b)
    if (link_only) {
      list(mu = eta, d = X)
    } else {
      list(mu = fam$linkinv(eta), d = X * fam$mu.eta(eta))
    }
  }
  pr <- pieces(ref)
  gkey <- if (length(spec$group)) {
    do.call(
      paste,
      c(
        lapply(spec$group, function(g) {
          as.character(mf[[g]])
        }),
        sep = "."
      )
    )
  } else {
    rep("", nrow(mf))
  }
  dfr <- fit$df.residual
  q <- stats::qt((1 + conf) / 2, dfr)
  obs <- as.character(mf[[v$treats]])
  fitted_v <- stats::fitted(fit)
  out <- list()
  for (g in sort(unique(gkey[w > 0]))) {
    ing <- gkey == g & w > 0
    ref_mean <- sum((w * fitted_v)[ing & obs == ref]) /
      sum(w[ing & obs == ref])
    rows <- list()
    for (k in setdiff(lv, ref)) {
      pk <- pieces(k)
      est <- sum(w[ing] * (pk$mu[ing] - pr$mu[ing])) / sum(w[ing])
      dd <- pk$d[ing, , drop = FALSE] - pr$d[ing, , drop = FALSE]
      grad <- colSums(w[ing] * dd) / sum(w[ing])
      se <- sqrt(drop(t(grad) %*% V %*% grad))
      key <- if (g == "") k else paste0(g, ":", k)
      rows[[k]] <- data.frame(
        key = key,
        est = est,
        se = se,
        n = sum(ing & obs == k),
        pct = est / ref_mean
      )
    }
    r <- do.call(rbind, rows)
    r$p <- 2 * stats::pt(-abs(r$est / r$se), dfr)
    if (!is.null(v$padj)) {
      r$p <- stats::p.adjust(r$p, v$padj)
    }
    out[[g]] <- r
  }
  r <- do.call(rbind, out)
  res <- rbind(
    lng("est", r$key, r$est),
    lng("se", r$key, r$se),
    lng("ci_low", r$key, r$est - q * r$se),
    lng("ci_high", r$key, r$est + q * r$se),
    lng("p", r$key, r$p),
    lng("n", r$key, r$n),
    lng("df", "all", dfr)
  )
  if (isTRUE(v$pct)) {
    res <- rbind(res, lng("pct_change", r$key, r$pct))
  }
  res
}

f_sv <- function(pair, spec, v) sv_diffs(pair$sv, spec, v)

keys <- parity_design_keys()
opts <- c(
  "covariates",
  "ref_b",
  "holm",
  "conf90",
  "pct",
  "binom_ame",
  "binom_link",
  "binom_ame_cov"
)
edges <- c("na_y", "na_treats", "zero_wt", "constant", "small_n")
plan <- rbind(
  models_block(keys, SUBSET_KEYS, "default"),
  do.call(
    rbind,
    lapply(opts, function(o) {
      models_block(keys, c("whole", "dom_col"), o)
    })
  ),
  models_block(
    OPTION_DESIGNS,
    c("grp1", "grp2"),
    c("covariates", "binom_ame", "holm")
  ),
  do.call(
    rbind,
    lapply(edges, function(e) {
      models_block(EDGE_DESIGNS, c("whole", "dom_col"), e)
    })
  ),
  models_lonely_block("default")
)

t0 <- Sys.time()
rows <- models_rows("diffs", function() {
  parity_run("diffs", "get_diffs", plan, diffs_variants, f_sc, f_sv, df = DF)
})
# Root causes (models-findings.md). G1 and G8 are the survey_glm() causes
# found in glm.R; D1 to D4 are found here.
me_path <- function(x) {
  x$variant %in%
    c("covariates", "binom_ame", "binom_ame_cov") |
    startsWith(x$subset, "grp")
}
diffs_pre <- list(
  list(
    cause = "D2 .survey_result df is the design df, not the residual df",
    when = function(x) x$output == "df"
  ),
  list(cause = "G8 binomial IRLS diverges on raw weights", when = function(x) {
    grepl("surveycore_warning_glm_convergence", x$warnings)
  }),
  list(
    cause = "D3 n counts rows the model drops (NA outcome, phase-1 only)",
    when = function(x) x$output == "n"
  )
)
diffs_post <- list(
  list(
    cause = "G1 calibrated glm vcov skips the calibration projection",
    when = function(x) startsWith(x$design, "CAL_") & x$output != "est"
  ),
  list(
    cause = paste0(
      "D1 marginaleffects forward-difference jacobian (G7 IRLS stop on",
      " binomial)"
    ),
    when = function(x) {
      x$status == "differs" &
        x$diff < 1e-4 &
        (me_path(x) | x$variant == "binom_link")
    }
  ),
  list(
    cause = "G7 IRLS start and stop depend on weight scale",
    when = function(x) {
      x$status == "differs" & x$diff < 1e-6 & startsWith(x$variant, "binom")
    }
  ),
  list(cause = "constant outcome: t is 0/0", when = function(x) {
    x$variant == "constant"
  }),
  list(
    cause = paste0(
      "by design: zero weights refused",
      " (surveycore_error_weights_nonpositive)"
    ),
    when = function(x) x$status == "design_error"
  ),
  list(
    cause = "D4 both refuse; surveycore raises an untyped contrasts error",
    when = function(x) x$subset %in% c("dom_one", "grp_single")
  ),
  list(cause = "both refuse by design (lonely.psu = fail)", when = function(x) {
    x$status == "both_error"
  })
)
rows <- models_label(rows, c(diffs_pre, models_known_rules(), diffs_post))
models_write(rows, "diffs")
cat("diffs:", round(as.numeric(Sys.time() - t0, units = "secs")), "s\n")
