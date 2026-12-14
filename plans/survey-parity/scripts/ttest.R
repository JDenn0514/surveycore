# get_t_test() against survey::svyttest(), and get_pairwise() against one
# svyttest() per pair with stats::p.adjust().
# Run from the package root: Rscript plans/survey-parity/scripts/ttest.R
#
# get_t_test(): one svyttest(y ~ by) per group, on subset() of the design.
#   se = estimate / statistic; the CI is svyttest's conf.int at 0.95 and
#   est +- qt(df) * se at other levels; n is the count of rows with y and by
#   observed, per level.
# get_pairwise(): get_pairwise() runs one t-test per pair on the pair's rows,
#   so the reference is svyttest(y ~ I(by == b)) on subset(by %in% c(a, b)),
#   then p.adjust() within each group. The variant "ref_fullglm" uses the
#   other common reference instead: one svyglm(y ~ by) on all levels and
#   svycontrast() for each pair, with svyglm's df.residual.
source("plans/survey-parity/scripts/_models.R")

DF <- models_frame()

# A call `g1 == "A" & g2 == "u"` for subset().
group_call <- function(groups, vals) {
  Reduce(
    function(a, b) call("&", a, b),
    lapply(seq_along(groups), function(j) {
      call("==", as.name(groups[j]), vals[[j]])
    })
  )
}

# Group combinations present in the domain, as a data frame (one row with no
# columns when there is no group).
domain_groups <- function(pair, spec, need) {
  d <- pair$sc@data
  m <- rep(TRUE, nrow(d))
  if (!is.null(spec$dom)) {
    m <- m & d[[spec$dom]]
  }
  if (S7::S7_inherits(pair$sc, survey_twophase)) {
    m <- m & d$subset
  }
  for (cc in need) {
    m <- m & !is.na(d[[cc]])
  }
  if (length(spec$group) == 0L) {
    return(list(mask = m, combos = data.frame(row.names = 1L)))
  }
  cmb <- unique(d[m, spec$group, drop = FALSE])
  cmb <- cmb[do.call(order, cmb), , drop = FALSE]
  rownames(cmb) <- NULL
  list(mask = m, combos = cmb)
}

sv_group <- function(sv, spec, cmb, i) {
  if (length(spec$group) == 0L) {
    return(list(design = sv, key = "all"))
  }
  vals <- as.list(cmb[i, , drop = FALSE])
  list(
    design = do.call(subset, list(sv, group_call(spec$group, vals))),
    key = paste(unlist(lapply(vals, as.character)), collapse = ".")
  )
}

# ---------------------------------------------------------------------------
# get_t_test()
# ---------------------------------------------------------------------------

tt_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = "y1",
    by = "g2"
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "y1",
    by = "g2",
    conf = 0.90
  ),
  logical_by = list(
    name = "logical_by",
    kind = "option",
    edge = "logical_by",
    y = "y1",
    by = "yl"
  ),
  na_y = list(
    name = "na_y",
    kind = "edge",
    edge = "na_outcome",
    y = "yna",
    by = "g2"
  ),
  na_by = list(
    name = "na_by",
    kind = "edge",
    edge = "na_by",
    y = "y1",
    by = "g2na"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = "y1",
    by = "g2",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = "yconst",
    by = "g2"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    by = "g2",
    small = TRUE
  )
)

tt_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  res <- rlang::inject(get_t_test(
    pair$sc,
    !!rlang::sym(v$y),
    !!rlang::sym(v$by),
    group = !!parity_group_arg(spec),
    conf_level = !!conf,
    variance = c("se", "ci"),
    min_cell_n = 0L,
    label_values = FALSE
  ))
  key <- parity_key(res, spec)
  rbind(
    lng("est", key, res$estimate),
    lng("se", key, res$se),
    lng("ci_low", key, res$ci_low),
    lng("ci_high", key, res$ci_high),
    lng("stat", key, res$t_stat),
    lng("df", key, res$df),
    lng("p", key, res$p_value),
    lng("n", c(paste0(key, "|a"), paste0(key, "|b")), c(res$n_a, res$n_b))
  )
}

tt_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  dg <- domain_groups(pair, spec, c(v$y, v$by))
  d <- pair$sc@data
  out <- list()
  for (i in seq_len(max(1L, nrow(dg$combos)))) {
    sg <- sv_group(pair$sv, spec, dg$combos, i)
    tt <- svyttest(stats::reformulate(v$by, v$y), sg$design)
    est <- unname(tt$estimate)
    se <- est / unname(tt$statistic)
    dfv <- unname(tt$parameter)
    ci <- if (conf == 0.95) {
      as.numeric(tt$conf.int)
    } else {
      est + c(-1, 1) * stats::qt((1 + conf) / 2, dfv) * se
    }
    gm <- dg$mask
    if (length(spec$group)) {
      for (j in seq_along(spec$group)) {
        gm <- gm & d[[spec$group[j]]] %in% dg$combos[i, j]
      }
    }
    lv <- sort(unique(d[[v$by]][gm]))
    out[[i]] <- rbind(
      lng("est", sg$key, est),
      lng("se", sg$key, se),
      lng("ci_low", sg$key, ci[1L]),
      lng("ci_high", sg$key, ci[2L]),
      lng("stat", sg$key, tt$statistic),
      lng("df", sg$key, dfv),
      lng("p", sg$key, tt$p.value),
      lng(
        "n",
        paste0(sg$key, c("|a", "|b")),
        c(sum(gm & d[[v$by]] == lv[1L]), sum(gm & d[[v$by]] == lv[2L]))
      )
    )
  }
  do.call(rbind, out)
}

# ---------------------------------------------------------------------------
# get_pairwise()
# ---------------------------------------------------------------------------

pw_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = "y1",
    by = "f",
    padj = "holm"
  ),
  none = list(
    name = "none",
    kind = "option",
    edge = "none",
    y = "y1",
    by = "f",
    padj = "none"
  ),
  bonferroni = list(
    name = "bonferroni",
    kind = "option",
    edge = "none",
    y = "y1",
    by = "f",
    padj = "bonferroni"
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "y1",
    by = "f",
    padj = "holm",
    conf = 0.90
  ),
  ref_fullglm = list(
    name = "ref_fullglm",
    kind = "option",
    edge = "none",
    y = "y1",
    by = "f",
    padj = "holm",
    fullglm = TRUE
  ),
  na_y = list(
    name = "na_y",
    kind = "edge",
    edge = "na_outcome",
    y = "yna",
    by = "f",
    padj = "holm"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    by = "f",
    padj = "holm",
    small = TRUE
  )
)

pw_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  res <- rlang::inject(get_pairwise(
    pair$sc,
    !!rlang::sym(v$y),
    !!rlang::sym(v$by),
    group = !!parity_group_arg(spec),
    pval_adj = !!v$padj,
    conf_level = !!conf,
    variance = c("se", "ci"),
    min_cell_n = 0L,
    label_values = FALSE
  ))
  g <- parity_key(res, spec, whole_key = "")
  key <- paste0(
    ifelse(g == "", "", paste0(g, ":")),
    res$level_a,
    "-",
    res$level_b
  )
  rbind(
    lng("est", key, res$estimate),
    lng("se", key, res$se),
    lng("ci_low", key, res$ci_low),
    lng("ci_high", key, res$ci_high),
    lng("stat", key, res$t_stat),
    lng("df", key, res$df),
    lng("p", key, res$p_value)
  )
}

pw_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  dg <- domain_groups(pair, spec, v$by)
  d <- pair$sc@data
  lv_all <- levels(factor(d[[v$by]]))
  # Active levels: present in the domain (get_pairwise counts by alone).
  act <- lv_all[lv_all %in% d[[v$by]][dg$mask]]
  pairs <- utils::combn(act, 2L, simplify = FALSE)
  out <- list()
  for (i in seq_len(max(1L, nrow(dg$combos)))) {
    sg <- sv_group(pair$sv, spec, dg$combos, i)
    pre <- if (length(spec$group)) paste0(sg$key, ":") else ""
    rows <- list()
    if (isTRUE(v$fullglm)) {
      fit <- svyglm(stats::reformulate(v$by, v$y), sg$design)
      b <- stats::coef(fit)
      dfv <- fit$df.residual
      for (pp in pairs) {
        cvec <- stats::setNames(numeric(length(b)), names(b))
        nb <- paste0(v$by, pp[2L])
        na <- paste0(v$by, pp[1L])
        if (nb %in% names(b)) {
          cvec[nb] <- 1
        }
        if (na %in% names(b)) {
          cvec[na] <- -1
        }
        sc <- svycontrast(fit, cvec)
        rows[[length(rows) + 1L]] <- data.frame(
          key = paste0(pre, pp[1L], "-", pp[2L]),
          est = as.numeric(sc),
          se = as.numeric(SE(sc)),
          df = dfv
        )
      }
    } else {
      for (pp in pairs) {
        sub <- do.call(subset, list(sg$design, call("%in%", as.name(v$by), pp)))
        fml <- stats::as.formula(sprintf(
          "%s ~ I(%s == '%s')",
          v$y,
          v$by,
          pp[2L]
        ))
        tt <- svyttest(fml, sub)
        est <- unname(tt$estimate)
        rows[[length(rows) + 1L]] <- data.frame(
          key = paste0(pre, pp[1L], "-", pp[2L]),
          est = est,
          se = est / unname(tt$statistic),
          df = unname(tt$parameter)
        )
      }
    }
    r <- do.call(rbind, rows)
    r$stat <- r$est / r$se
    r$p <- stats::p.adjust(2 * stats::pt(-abs(r$stat), r$df), v$padj)
    q <- stats::qt((1 + conf) / 2, r$df)
    out[[i]] <- rbind(
      lng("est", r$key, r$est),
      lng("se", r$key, r$se),
      lng("ci_low", r$key, r$est - q * r$se),
      lng("ci_high", r$key, r$est + q * r$se),
      lng("stat", r$key, r$stat),
      lng("df", r$key, r$df),
      lng("p", r$key, r$p)
    )
  }
  do.call(rbind, out)
}

keys <- parity_design_keys()
tt_subsets <- setdiff(SUBSET_KEYS, "grp2")
tt_plan <- rbind(
  models_block(keys, tt_subsets, "default"),
  models_block(keys, c("whole", "dom_col"), c("conf90", "logical_by")),
  do.call(
    rbind,
    lapply(
      c("na_y", "na_by", "zero_wt", "constant", "small_n"),
      function(e) models_block(EDGE_DESIGNS, c("whole", "grp1"), e)
    )
  ),
  models_lonely_block("default")
)
pw_plan <- rbind(
  models_block(keys, SUBSET_KEYS, "default"),
  models_block(
    keys,
    c("whole", "dom_col"),
    c("none", "bonferroni", "conf90", "ref_fullglm")
  ),
  models_block(OPTION_DESIGNS, "grp1", "ref_fullglm"),
  do.call(
    rbind,
    lapply(c("na_y", "small_n"), function(e) {
      models_block(EDGE_DESIGNS, c("whole", "grp1"), e)
    })
  ),
  models_lonely_block("default")
)

t0 <- Sys.time()
rows <- models_rows("ttest", function() {
  rows_tt <- parity_run(
    "ttest",
    "get_t_test",
    tt_plan,
    tt_variants,
    tt_sc,
    tt_sv,
    df = DF
  )
  rows_tt <- rbind(
    rows_tt,
    models_na_rows(
      "ttest",
      "get_t_test",
      "grp2",
      "group = c(g1, g2) contains by = g2"
    )
  )
  rows_pw <- parity_run(
    "ttest",
    "get_pairwise",
    pw_plan,
    pw_variants,
    pw_sc,
    pw_sv,
    df = DF
  )
  rbind(rows_tt, rows_pw)
})
# Root causes (models-findings.md). G1 is the survey_glm() cause found in
# glm.R; T1 and T2 are found here.
tt_pre <- list(
  list(
    cause = "T1 n counts phase-1-only rows of a two-phase design",
    when = function(x) x$output == "n" & startsWith(x$design, "TP_")
  ),
  list(
    cause = paste0(
      "reference choice: get_pairwise df is the pair's own domain df,",
      " not the all-levels model df"
    ),
    when = function(x) {
      x$variant == "ref_fullglm" &
        x$output %in% c("df", "p", "ci_low", "ci_high")
    }
  )
)
tt_post <- list(
  list(
    cause = "G1 calibrated glm vcov skips the calibration projection",
    when = function(x) {
      startsWith(x$design, "CAL_") &
        x$output %in% c("se", "stat", "p", "ci_low", "ci_high")
    }
  ),
  list(cause = "constant outcome: t is 0/0", when = function(x) {
    x$variant == "constant"
  }),
  list(
    cause = "by design: df clamped to 1 where survey has df <= 0",
    when = function(x) x$variant == "small_n" & x$status == "differs"
  ),
  list(
    cause = paste0(
      "by design: zero weights refused",
      " (surveycore_error_weights_nonpositive)"
    ),
    when = function(x) x$status == "design_error" & x$variant == "zero_wt"
  ),
  list(cause = "survey refuses the 8-row two-phase design", when = function(x) {
    x$status == "design_error"
  }),
  list(
    cause = paste0(
      "T2 surveycore raises an untyped contrasts error (survey: same, or",
      " an answer on a calibrated design)"
    ),
    when = function(x) {
      x$status %in%
        c("both_error", "sc_error") &
        grepl("sc:simpleError contrasts", x$detail)
    }
  ),
  list(cause = "both refuse; surveycore error typed", when = function(x) {
    x$status == "both_error"
  })
)
rows <- models_label(rows, c(tt_pre, models_known_rules(), tt_post))
models_write(rows, "ttest")
cat("ttest:", round(as.numeric(Sys.time() - t0, units = "secs")), "s\n")
