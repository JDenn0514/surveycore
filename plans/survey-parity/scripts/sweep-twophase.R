# Two-phase shape sweep: survey_twophase against survey::twophase().
#
# Run from the package root:
#   Rscript plans/survey-parity/scripts/sweep-twophase.R
#
# Writes plans/survey-parity/results/twophase-sweep.csv (one row per output)
# and plans/survey-parity/results/twophase-sweep-cells.csv (one row per
# cell). plans/survey-parity/twophase-sweep.md reads the second file.
#
# A shape is one phase 1 design, one phase 2 design, one method and one
# lonely-PSU option. A cell is one shape, one function and one subset
# (whole, a filter() domain, or a group). The blocks below cross only the
# dimensions that reach different code in R/variance-twophase.R; the
# comments on each block say which code.
#
# Oracle rules (.claude/rules/testing-surveycore.md): both sides get the
# same frame and the same columns. survey's method = "full" refuses
# `weights`, so its phase 1 always gets probs = 1 / weight there. survey's
# twophase() has no `nest`, so a nested shape gives survey the unique PSU
# column, which is the same design.

source("plans/survey-parity/scripts/_harness.R")

SWEEP_DIR <- "plans/survey-parity/scripts"

# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------

# The harness frame with unequal PSU counts per stratum (10, 8, 7, 9), so
# the full-method stratum counts and the fpc forms cannot agree by chance.
sweep_base_frame <- function() {
  df <- parity_frame()
  df <- df[, !grepl("^repwt_", names(df))]
  num <- as.integer(sub("psu_", "", df$psu))
  drop_k <- c(stratum_1 = 0L, stratum_2 = 2L, stratum_3 = 3L, stratum_4 = 1L)
  keep <- rep(TRUE, nrow(df))
  for (s in names(drop_k)) {
    if (drop_k[[s]] > 0L) {
      ps <- sort(unique(num[df$strata == s]))
      keep[df$strata == s & num %in% utils::tail(ps, drop_k[[s]])] <- FALSE
    }
  }
  df <- df[keep, , drop = FALSE]
  rownames(df) <- NULL
  num <- as.integer(sub("psu_", "", df$psu))
  n_h <- ave(num, df$strata, FUN = function(p) length(unique(p)))
  rank_in <- ave(num, df$strata, FUN = function(p) match(p, sort(unique(p))))
  # Phase 2 strata nested in phase 1 PSUs: first half of each stratum's PSUs
  # is A, the second half B.
  df$s2 <- ifelse(rank_in <= n_h / 2, "A", "B")
  df$s3 <- df$s2
  # PSU labels that repeat across strata, for nest = TRUE.
  df$psu_rep <- as.character(rank_in)
  set.seed(20261215L)
  df$sub_rows <- stats::runif(nrow(df)) < 0.45
  ssus <- unique(df$ssu)
  ssu_in <- stats::setNames(stats::runif(length(ssus)) < 0.5, ssus)
  df$sub_ssu <- unname(ssu_in[df$ssu])
  # Every other PSU of each stratum: two or more per stratum and per s2.
  df$sub_psu <- rank_in %% 2L == 1L
  df
}

# Columns that depend on the strata and PSU counts. Called after a lonely
# frame moves rows, so the counts stay true.
sweep_derive <- function(df) {
  n <- nrow(df)
  st <- df$strata
  nunique <- function(p) length(unique(p))
  n_h <- ave(as.numeric(factor(df$psu)), st, FUN = nunique)
  n_pop_h <- c(
    stratum_1 = 60,
    stratum_2 = 50,
    stratum_3 = 70,
    stratum_4 = 45,
    stratum_5 = 12
  )[st]
  df$fpc_sclus_size <- unname(n_pop_h)
  df$fpc_sclus_frac <- unname(n_h / n_pop_h)
  df$fpc_clus_size <- 300
  df$fpc_clus_frac <- length(unique(df$psu)) / 300
  df$fpc_srs_size <- 4000
  df$fpc_srs_frac <- n / 4000
  rows_h <- ave(rep(1, n), st, FUN = length)
  n_pop_rows <- c(
    stratum_1 = 900,
    stratum_2 = 800,
    stratum_3 = 1000,
    stratum_4 = 700,
    stratum_5 = 200
  )[st]
  df$fpc_str_size <- unname(n_pop_rows)
  df$fpc_str_frac <- unname(rows_h / n_pop_rows)
  num <- as.integer(sub("psu_", "", df$psu))
  m_i <- ave(as.numeric(factor(df$ssu)), df$psu, FUN = nunique)
  df$ssu_size <- 5 + num %% 4
  df$ssu_frac <- m_i / df$ssu_size
  df$p_ <- 1 / df$wt
  df
}

# Lonely frames.
#   L1  one PSU of stratum_4 moves to a new stratum_5: a phase 1 stratum
#       with one phase 1 PSU, which is in phase 2.
#   L2  stratum_1 keeps one phase 2 PSU (sub_psu): a phase 1 stratum with
#       several phase 1 PSUs and one phase 2 PSU (the #465 shape).
#   L3  one PSU becomes phase 2 stratum C (s3) with one phase 2 row: a
#       lonely phase 2 stratum with no ids2.
sweep_frame <- function(kind = "base", base = sweep_base_frame()) {
  df <- base
  # PSUs in number order, so the padded-label frames pick the same PSU.
  by_number <- function(p) {
    p <- unique(p)
    p[order(as.integer(sub("psu_", "", p)))]
  }
  if (kind == "L1") {
    p <- utils::tail(by_number(df$psu[df$strata == "stratum_4"]), 1L)
    df$strata[df$psu == p] <- "stratum_5"
    df$sub_psu[df$psu == p] <- TRUE
    r <- which(df$psu == p)
    df$sub_rows[r[1:2]] <- TRUE
  }
  if (kind == "L2") {
    ps <- by_number(df$psu[df$strata == "stratum_1" & df$sub_psu])
    df$sub_psu[df$psu %in% ps[-1L]] <- FALSE
  }
  if (kind == "L3") {
    p <- by_number(df$psu[df$strata == "stratum_1" & !df$sub_psu])[1L]
    r <- which(df$psu == p)
    df$s3[r] <- "C"
    df$sub_rows[r] <- FALSE
    df$sub_rows[r[1L]] <- TRUE
  }
  sweep_derive(df)
}

# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------

P2_KINDS <- list(
  r0 = list(sub = "sub_rows", ids2 = NULL, strata2 = NULL),
  rS1 = list(sub = "sub_rows", ids2 = NULL, strata2 = "strata"),
  rS2 = list(sub = "sub_rows", ids2 = NULL, strata2 = "s2"),
  rX = list(sub = "sub_rows", ids2 = NULL, strata2 = "g1"),
  rS3 = list(sub = "sub_rows", ids2 = NULL, strata2 = "s3"),
  c2 = list(sub = "sub_ssu", ids2 = "ssu", strata2 = NULL),
  c2S = list(sub = "sub_ssu", ids2 = "ssu", strata2 = "s2"),
  c1S = list(sub = "sub_psu", ids2 = "psu", strata2 = "s2"),
  c1S1 = list(sub = "sub_psu", ids2 = "psu", strata2 = "strata")
)

FPC_BASE <- c(
  srs = "fpc_srs",
  strat = "fpc_str",
  clus1 = "fpc_clus",
  sclus1 = "fpc_sclus",
  clus2 = "fpc_clus",
  sclus2 = "fpc_sclus"
)

# Phase 1 fpc columns. On a two-stage phase 1, "size" and "frac" give
# stage 1 only; s12size and s12frac give both stages.
sweep_fpc_cols <- function(p1, fpc) {
  b <- FPC_BASE[[p1]]
  switch(
    fpc,
    none = NULL,
    size = paste0(b, "_size"),
    frac = paste0(b, "_frac"),
    s12size = c(paste0(b, "_size"), "ssu_size"),
    s12frac = c(paste0(b, "_frac"), "ssu_frac")
  )
}

shape_row <- function(
  block,
  p1,
  fpc = "none",
  p2 = "rS2",
  fpc2 = "none",
  method = "approx",
  wtype = "weights",
  nest = FALSE,
  frame = "base",
  lonely = "remove"
) {
  data.frame(
    block = block,
    p1 = p1,
    fpc = fpc,
    p2 = p2,
    fpc2 = fpc2,
    method = method,
    wtype = wtype,
    nest = nest,
    frame = frame,
    lonely = lonely
  )
}

sweep_shapes <- function() {
  out <- list()
  env <- environment()
  add <- function(...) {
    assign("out", c(out, list(shape_row(...))), envir = env)
  }
  one_stage <- c("srs", "strat", "clus1", "sclus1")
  fpc1 <- c("none", "size", "frac")
  fpc12 <- c(fpc1, "s12size", "s12frac")
  # A: every phase 1 shape and fpc form. Reaches the phase 1 term
  # (.twophase_phase1_var: strata, PSU, fpc and its form) and the full
  # method's phase 1 check matrix (.twophase_full_var).
  for (p1 in c(one_stage, "clus2", "sclus2")) {
    for (f in if (p1 %in% one_stage) fpc1 else fpc12) {
      for (p2 in c("rS2", "c1S")) {
        for (m in c("approx", "full")) {
          add("A", p1, f, p2, "none", m)
        }
      }
    }
  }
  # W: probs in place of weights (the stored weight is the same; the full
  # method and the non-samescale phase 2 score read it).
  for (pf in list(c("sclus1", "size"), c("clus2", "none"), c("srs", "frac"))) {
    for (p2 in c("rS2", "c1S")) {
      for (m in c("approx", "full")) {
        add("W", pf[[1]], pf[[2]], p2, "none", m, wtype = "probs")
      }
    }
  }
  # N: PSU labels that repeat across strata, nest = TRUE (the interaction()
  # key in the phase 1 term, the stratum key in samescale and full).
  for (f in c("none", "size")) {
    for (p2 in c("rS2", "c1S")) {
      for (m in c("approx", "full")) {
        add("N", "sclus1", f, p2, "none", m, nest = TRUE)
      }
    }
  }
  # B: every phase 2 shape (strata2, ids2, fpc2 form, probs2) on four phase
  # 1 shapes. Reaches the phase 2 term (.twophase_phase2_var: samescale,
  # popsize, fpc2 form), usu in the phase 1 term, and the phase 2
  # probabilities (.compute_phase2_probs).
  for (pf in list(
    c("srs", "none"),
    c("sclus1", "none"),
    c("sclus1", "size"),
    c("clus2", "none")
  )) {
    for (p2 in c("r0", "rS1", "rS2", "rX", "c2", "c2S", "c1S")) {
      for (f2 in c("none", "size", "frac", "probs2")) {
        for (m in c("approx", "full")) {
          add("B", pf[[1]], pf[[2]], p2, f2, m)
        }
      }
    }
  }
  # S: method = "simple", which survey and surveycore both run as approx.
  for (pf in list(c("srs", "none"), c("sclus1", "size"), c("clus2", "none"))) {
    for (p2 in c("rS2", "c2S", "c1S")) {
      add("S", pf[[1]], pf[[2]], p2, "none", "simple")
    }
  }
  # L: lonely PSUs under each survey.lonely.psu option.
  for (opt in c("remove", "adjust", "average", "certainty")) {
    for (m in c("approx", "full")) {
      for (f in c("none", "size")) {
        for (p2 in c("rS2", "c1S")) {
          add("L1", "sclus1", f, p2, "none", m, frame = "L1", lonely = opt)
        }
      }
      for (p2 in c("c1S", "c1S1")) {
        add("L2", "sclus1", "none", p2, "none", m, frame = "L2", lonely = opt)
      }
      add("L3", "sclus1", "none", "rS3", "none", m, frame = "L3", lonely = opt)
    }
  }
  s <- do.call(rbind, out)
  s$id <- with(
    s,
    paste(
      p1,
      fpc,
      wtype,
      ifelse(nest, "nest", "uniq"),
      p2,
      fpc2,
      method,
      frame,
      lonely,
      sep = "/"
    )
  )
  s[!duplicated(s$id), , drop = FALSE]
}

# ---------------------------------------------------------------------------
# Paired designs
# ---------------------------------------------------------------------------

sweep_pair <- function(sh, frames) {
  df <- frames[[sh$frame]]
  k <- P2_KINDS[[sh$p2]]
  df$subset <- df[[k$sub]]
  # Phase 2 fpc2 and probs2 from the phase 2 units and strata.
  n <- nrow(df)
  unit2 <- if (is.null(k$ids2)) as.character(seq_len(n)) else df[[k$ids2]]
  st2 <- if (is.null(k$strata2)) rep("1", n) else as.character(df[[k$strata2]])
  nunique <- function(u) length(unique(u))
  n2_pop <- tapply(unit2, st2, nunique)[st2]
  n2 <- tapply(unit2[df$subset], st2[df$subset], nunique)[st2]
  df$fpc2_size <- as.numeric(n2_pop)
  df$fpc2_frac <- as.numeric(n2 / n2_pop)
  df$probs2_ <- as.numeric(n2 / n2_pop)

  psu <- if (isTRUE(sh$nest)) "psu_rep" else "psu"
  two_stage <- sh$p1 %in% c("clus2", "sclus2")
  clustered <- sh$p1 %in% c("clus1", "sclus1", "clus2", "sclus2")
  stratified <- sh$p1 %in% c("strat", "sclus1", "sclus2")
  fpc_cols <- sweep_fpc_cols(sh$p1, sh$fpc)
  sym_or_null <- function(x) if (is.null(x)) NULL else rlang::sym(x)
  c_expr <- function(x) {
    if (is.null(x)) {
      NULL
    } else if (length(x) == 1L) {
      rlang::sym(x)
    } else {
      rlang::expr(c(!!!rlang::syms(x)))
    }
  }
  ids1 <- if (!clustered) {
    NULL
  } else if (two_stage) {
    c(psu, "ssu")
  } else {
    psu
  }
  use_probs <- sh$wtype == "probs"
  ph1 <- rlang::inject(as_survey(
    df,
    ids = !!c_expr(ids1),
    strata = !!(if (stratified) rlang::sym("strata") else NULL),
    weights = !!(if (use_probs) NULL else rlang::sym("wt")),
    probs = !!(if (use_probs) rlang::sym("p_") else NULL),
    fpc = !!c_expr(fpc_cols),
    nest = !!isTRUE(sh$nest)
  ))
  fpc2_col <- switch(
    sh$fpc2,
    none = NULL,
    probs2 = NULL,
    size = "fpc2_size",
    frac = "fpc2_frac"
  )
  probs2_col <- if (sh$fpc2 == "probs2") "probs2_" else NULL
  sc <- rlang::inject(as_survey_twophase(
    ph1,
    ids2 = !!sym_or_null(k$ids2),
    strata2 = !!sym_or_null(k$strata2),
    probs2 = !!sym_or_null(probs2_col),
    fpc2 = !!sym_or_null(fpc2_col),
    subset = subset,
    method = !!sh$method
  ))

  # survey side; the unique PSU column stands in for a nested one.
  ids1_sv <- if (!clustered) {
    NULL
  } else if (two_stage) {
    c("psu", "ssu")
  } else {
    "psu"
  }
  fml <- function(x) if (is.null(x)) NULL else stats::reformulate(x)
  id1 <- if (is.null(ids1_sv)) ~1 else fml(ids1_sv)
  id2 <- if (is.null(k$ids2)) ~1 else fml(k$ids2)
  sv_probs1 <- sh$method == "full" || use_probs
  args <- list(
    id = list(id1, id2),
    strata = list(if (stratified) ~strata else NULL, fml(k$strata2)),
    probs = list(if (sv_probs1) ~p_ else NULL, fml(probs2_col)),
    fpc = list(fml(fpc_cols), fml(fpc2_col)),
    subset = ~subset,
    data = df,
    method = sh$method
  )
  if (!sv_probs1) {
    args$weights <- list(~wt, NULL)
  }
  sv <- do.call(twophase, args)
  list(sc = sc, sv = sv, note = "")
}

# ---------------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------------

# Loads a family script's f_sc, f_sv and default variant without running
# its grid: source(), parity_plan(), parity_run() and parity_write() are
# stubbed in the script's environment.
family_env <- function(family) {
  env <- new.env(parent = globalenv())
  env$source <- function(...) invisible(NULL)
  env$parity_plan <- function(...) data.frame()
  env$parity_run <- function(...) data.frame(status = character())
  env$parity_write <- function(...) invisible(NULL)
  sys.source(file.path(SWEEP_DIR, paste0(family, ".R")), envir = env)
  env
}

sweep_functions <- function() {
  fam <- function(family, fun, vname, f_sc = "f_sc", f_sv = "f_sv") {
    env <- family_env(family)
    v <- env[[vname]]$default
    list(
      fun = fun,
      f_sc = function(p, spec) env[[f_sc]](p, spec, v),
      f_sv = function(p, spec) {
        if (is.function(f_sv)) f_sv(p, spec, v) else env[[f_sv]](p, spec, v)
      }
    )
  }
  venv <- family_env("variance")
  vv <- venv$var_variants$default
  list(
    means = fam("means", "get_means", "means_variants"),
    totals = fam("totals", "get_totals", "totals_variants"),
    freqs = fam("freqs", "get_freqs", "freqs_variants"),
    ratios = fam("ratios", "get_ratios", "ratios_variants"),
    quantiles = fam("quantiles", "get_quantiles", "q_variants"),
    corr = fam("corr", "get_corr", "corr_variants"),
    variance = list(
      fun = "get_variance",
      f_sc = function(p, spec) venv$f_sc_var(p, spec, vv),
      f_sv = function(p, spec) venv$.sv_var(p, spec, vv, 1L)
    ),
    covariance = list(
      fun = "get_covariance",
      f_sc = function(p, spec) venv$f_sc_cov(p, spec, vv),
      f_sv = function(p, spec) venv$.sv_var(p, spec, vv, 2L)
    ),
    glm = list(
      fun = "survey_glm",
      f_sc = function(p, spec) {
        fit <- survey_glm(p$sc, y1 ~ g1 + y2)
        data.frame(
          key = names(stats::coef(fit)),
          est = unname(stats::coef(fit)),
          se = unname(sqrt(diag(stats::vcov(fit))))
        )
      },
      f_sv = function(p, spec) {
        fit <- svyglm(y1 ~ g1 + y2, p$sv)
        data.frame(
          key = names(stats::coef(fit)),
          est = unname(stats::coef(fit)),
          se = unname(SE(fit))
        )
      }
    )
  )
}

SWEEP_SUBSETS <- list(
  whole = list(dom = NULL, filter = FALSE, group = character()),
  dom = list(dom = "dom", filter = TRUE, group = character()),
  grp = list(dom = NULL, filter = FALSE, group = "g1")
)

# Runs one cell and returns one summary row plus the output rows.
sweep_cell <- function(pair, fn, subset_key) {
  spec <- SWEEP_SUBSETS[[subset_key]]
  last <- new.env()
  p2 <- tryCatch(parity_apply_domain(pair, spec), error = function(e) e)
  if (inherits(p2, "error")) {
    rows <- data.frame(
      output = "all",
      diff = NA_real_,
      status = "domain_error",
      detail = conditionMessage(p2),
      warnings = ""
    )
  } else {
    rows <- parity_cell(
      p2,
      function(p) {
        last$sc <- fn$f_sc(p, spec)
        last$sc
      },
      function(p) {
        # survey sets phase2$variables to NULL on both classes; the harness
        # helpers that cut group cells read the phase 2 rows from it.
        if (
          inherits(p$sv, c("twophase", "twophase2")) &&
            is.null(p$sv$phase2$variables)
        ) {
          p$sv$phase2$variables <- p$sv$phase1$sample$variables
        }
        last$sv <- fn$f_sv(p, spec)
        last$sv
      }
    )
  }
  pick <- function(r, col) {
    if (is.null(r) || !col %in% names(r)) NA_real_ else r[[col]][[1L]]
  }
  st <- if (any(rows$status %in% c("sc_error", "sv_error", "both_error"))) {
    rows$status[[1L]]
  } else if (any(rows$status %in% c("domain_error", "differs"))) {
    "differs"
  } else {
    "match"
  }
  bad <- rows$status == "differs"
  summary <- data.frame(
    status = st,
    sc_est = pick(last$sc, "est"),
    sv_est = pick(last$sv, "est"),
    sc_se = pick(last$sc, "se"),
    sv_se = pick(last$sv, "se"),
    se_rel = pick(last$sc, "se") / pick(last$sv, "se") - 1,
    max_diff = suppressWarnings(max(rows$diff, na.rm = TRUE)),
    differs = paste(rows$output[bad], collapse = " "),
    detail = paste(unique(rows$detail[rows$detail != ""]), collapse = " | "),
    warnings = paste(unique(rows$warnings[rows$warnings != ""]), collapse = " ")
  )
  summary$max_diff[!is.finite(summary$max_diff)] <- NA_real_
  list(summary = summary, rows = rows, sc = last$sc)
}

# A second reference for a domain or group cell of get_means() or
# get_totals() that does not call survey's subset(): the domain total is the
# total of y * 1(domain) on the whole design, and the domain mean is the
# ratio of that total to the total of 1(domain). Returns "match" when the
# surveycore cell agrees with it, else "differs".
sweep_alt_status <- function(sc_res, pair, spec, fun) {
  if (is.null(sc_res) || !fun %in% c("get_means", "get_totals")) {
    return(NA_character_)
  }
  sv <- pair$sv
  conds <- if (!is.null(spec$dom)) {
    list(all = quote(dom))
  } else {
    levs <- sort(unique(sv$phase1$sample$variables$g1))
    stats::setNames(lapply(levs, function(l) bquote(g1 == .(l))), levs)
  }
  alt <- tryCatch(
    do.call(
      rbind,
      lapply(names(conds), function(k) {
        sv2 <- eval(bquote(update(
          sv,
          yd_ = y1 * (.(conds[[k]])),
          dn_ = as.numeric(.(conds[[k]]))
        )))
        r <- if (fun == "get_means") {
          svyratio(~yd_, ~dn_, sv2)
        } else {
          svytotal(~yd_, sv2)
        }
        data.frame(
          key = k,
          est = as.numeric(stats::coef(r)),
          se = as.numeric(SE(r))
        )
      })
    ),
    error = function(e) NULL
  )
  if (is.null(alt)) {
    return("error")
  }
  cmp <- parity_compare(sc_res[, c("key", "est", "se")], alt)
  if (all(cmp$status %in% c("agrees", "by_design"))) "match" else "differs"
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

# The frames, or the same frames with zero-padded PSU and SSU labels.
# survey's approx phase 1 term pairs rowsum()'s sorted PSU totals with the
# phase 2 fractions in row order (#341). With padded labels the sort order is
# the row order, so a cell that matches only on the padded frames differs by
# that defect alone. surveycore's numbers do not depend on the labels.
sweep_frames <- function(pad = FALSE) {
  base <- sweep_base_frame()
  if (pad) {
    num <- as.integer(sub("psu_", "", base$psu))
    ssu_tail <- sub("^psu_[0-9]+", "", base$ssu)
    base$psu <- sprintf("psu_%02d", num)
    base$ssu <- paste0(base$psu, ssu_tail)
  }
  lapply(
    c(base = "base", L1 = "L1", L2 = "L2", L3 = "L3"),
    sweep_frame,
    base = base
  )
}

sweep_try_pair <- function(sh, frames) {
  tryCatch(
    withCallingHandlers(
      sweep_pair(sh, frames),
      warning = function(w) invokeRestart("muffleWarning")
    ),
    error = function(e) list(error = paste(class(e)[1L], conditionMessage(e)))
  )
}

# E: every other function on three shapes.
SWEEP_E_SHAPES <- c(
  "sclus1/size/weights/uniq/rS2/none/approx/base/remove",
  "sclus1/size/weights/uniq/c1S/none/full/base/remove",
  "clus2/none/weights/uniq/c2S/none/approx/base/remove"
)

sweep_error_result <- function(msg) {
  list(
    summary = data.frame(
      status = "design_error",
      sc_est = NA_real_,
      sv_est = NA_real_,
      sc_se = NA_real_,
      sv_se = NA_real_,
      se_rel = NA_real_,
      max_diff = NA_real_,
      differs = "",
      detail = msg,
      warnings = ""
    ),
    rows = data.frame(
      output = "all",
      diff = NA_real_,
      status = "design_error",
      detail = msg,
      warnings = ""
    ),
    sc = NULL
  )
}

sweep_run <- function() {
  frames <- sweep_frames()
  frames_pad <- sweep_frames(pad = TRUE)
  shapes <- sweep_shapes()
  fns <- sweep_functions()
  summaries <- list()
  outputs <- list()
  for (i in seq_len(nrow(shapes))) {
    sh <- shapes[i, , drop = FALSE]
    old <- options(survey.lonely.psu = sh$lonely)
    pair <- sweep_try_pair(sh, frames)
    pair_pad <- if (sh$method != "full") sweep_try_pair(sh, frames_pad)
    fn_names <- if (sh$id %in% SWEEP_E_SHAPES) {
      names(fns)
    } else {
      c("means", "totals")
    }
    for (fname in fn_names) {
      fn <- fns[[fname]]
      subs <- if (fname == "glm") c("whole", "dom") else names(SWEEP_SUBSETS)
      for (sk in subs) {
        res <- if (!is.null(pair$error)) {
          sweep_error_result(pair$error)
        } else {
          sweep_cell(pair, fn, sk)
        }
        # The two second looks, only where a cell differs on an approx or
        # simple shape: the padded labels, and for a domain or group the
        # reference that does not call subset().
        pad_status <- NA_character_
        alt_status <- NA_character_
        if (
          res$summary$status == "differs" &&
            !is.null(pair_pad) &&
            is.null(pair_pad$error)
        ) {
          pad_status <- sweep_cell(pair_pad, fn, sk)$summary$status
          if (sk != "whole") {
            alt_status <- sweep_alt_status(
              res$sc,
              pair_pad,
              SWEEP_SUBSETS[[sk]],
              fn$fun
            )
          }
        }
        lab <- data.frame(
          shape = sh$id,
          block = sh$block,
          fun = fn$fun,
          subset = sk
        )
        summaries[[length(summaries) + 1L]] <- cbind(
          lab,
          res$summary,
          pad_status = pad_status,
          alt_status = alt_status
        )
        outputs[[length(outputs) + 1L]] <- cbind(lab, res$rows)
      }
    }
    options(old)
  }
  cells <- do.call(rbind, summaries)
  keep <- c(
    "id",
    "p1",
    "fpc",
    "wtype",
    "nest",
    "p2",
    "fpc2",
    "method",
    "frame",
    "lonely"
  )
  cells <- merge(
    cells,
    shapes[, keep],
    by.x = "shape",
    by.y = "id",
    sort = FALSE
  )
  list(cells = cells, rows = do.call(rbind, outputs))
}

# ---------------------------------------------------------------------------
# Causes
# ---------------------------------------------------------------------------

# One cause per cell. A cell that matches is "match". Every other cell takes
# the first rule that holds; a differing cell no rule claims is
# "unexplained". plans/survey-parity/twophase-sweep.md gives the evidence
# for each rule; sweep_evidence() below reruns it.
TWO_STAGE <- c("clus2", "sclus2")

# The fraction-form cell and its population-size twin (with weights; probs
# store the same weight) give surveycore the same SE, because the two columns
# describe one population, and the twin agrees with survey on some look. Then
# survey's fraction form alone moves the cell.
.frac_twin_agrees <- function(x) {
  twin_shape <- vapply(
    strsplit(x$shape, "/", fixed = TRUE),
    function(p) {
      p[[2L]] <- sub("frac", "size", p[[2L]], fixed = TRUE)
      p[[3L]] <- "weights"
      paste(p, collapse = "/")
    },
    ""
  )
  key <- paste(x$shape, x$fun, x$subset)
  twin <- match(paste(twin_shape, x$fun, x$subset), key)
  ok_twin <- x$status[twin] == "match" |
    x$pad_status[twin] %in% "match" |
    x$alt_status[twin] %in% "match"
  same_sc <- abs(x$sc_se / x$sc_se[twin] - 1) < 1e-12
  !is.na(twin) & ok_twin & same_sc
}

SWEEP_RULES <- list(
  list(
    cause = "SV2STAGE",
    class = "no reference",
    when = function(x) {
      x$status == "design_error" & x$method == "full" & x$p1 %in% TWO_STAGE
    }
  ),
  list(
    cause = "TP341",
    class = "survey defect",
    when = function(x) {
      x$method != "full" &
        (x$pad_status %in% "match" | (x$p2 == "rX" & !x$p1 %in% TWO_STAGE))
    }
  ),
  list(
    cause = "TPSUBSET",
    class = "survey defect",
    when = function(x) {
      x$method != "full" & x$subset != "whole" & x$alt_status %in% "match"
    }
  ),
  list(
    cause = "TPFRAC",
    class = "survey defect",
    when = function(x) {
      x$method != "full" &
        x$fpc %in% c("frac", "s12frac") &
        .frac_twin_agrees(x)
    }
  ),
  # survey counts the stage 1 phase 2 fraction in SSUs (#526). Where phase 2
  # takes whole PSUs (c1S) the two counts agree.
  list(
    cause = "TPUSU2",
    class = "survey defect",
    when = function(x) {
      x$p1 %in% TWO_STAGE & x$method != "full" & x$p2 != "c1S"
    }
  ),
  list(
    cause = "TPFULLNH",
    class = "survey defect",
    when = function(x) {
      x$method == "full" &
        x$fpc %in% c("size", "frac") &
        x$p1 %in% c("strat", "sclus1")
    }
  )
)

# Issue for each cause; filled when the issue is filed.
SWEEP_ISSUES <- c(
  SV2STAGE = "",
  TP341 = "#341",
  TPSUBSET = "",
  TPFRAC = "#484",
  TPUSU2 = "#526",
  TPFULLNH = "PR #332"
)

sweep_classify <- function(cells) {
  cells$cause <- NA_character_
  cells$class <- NA_character_
  cells$cause[cells$status == "match"] <- "match"
  cells$class[cells$status == "match"] <- "match"
  for (r in SWEEP_RULES) {
    hit <- is.na(cells$cause) & r$when(cells)
    cells$cause[hit] <- r$cause
    cells$class[hit] <- r$class
  }
  left <- is.na(cells$cause)
  cells$cause[left] <- "unexplained"
  cells$class[left] <- "unexplained"
  cells$issue <- unname(SWEEP_ISSUES[cells$cause])
  cells$issue[is.na(cells$issue)] <- ""
  cells
}

# ---------------------------------------------------------------------------
# Evidence for the rules
# ---------------------------------------------------------------------------

# Prints the checks behind TP341, TPFULLNH and TPUSU2:
#   Rscript plans/survey-parity/scripts/sweep-twophase.R evidence
sweep_evidence <- function() {
  shapes <- sweep_shapes()
  fr <- sweep_frames()
  frp <- sweep_frames(pad = TRUE)
  mean_se <- function(id, frames) {
    pr <- sweep_try_pair(shapes[shapes$id == id, ], frames)
    c(
      sc = get_means(pr$sc, y1, variance = "se")$se,
      sv = SE(svymean(~y1, pr$sv)),
      sc_total = get_totals(pr$sc, y1, variance = "se")$se,
      sv_total = SE(svytotal(~y1, pr$sv))
    )
  }
  cat("TP341: survey's SE moves with the PSU labels; surveycore's does not\n")
  for (id in c(
    "clus1/none/weights/uniq/c1S/none/approx/base/remove",
    "sclus1/none/weights/uniq/c2S/none/approx/base/remove",
    "sclus1/none/weights/uniq/rX/none/approx/base/remove"
  )) {
    a <- mean_se(id, fr)
    b <- mean_se(id, frp)
    cat(sprintf(
      "  %-52s labels: sc %.10g sv %.10g | padded: sc %.10g sv %.10g\n",
      id,
      a[1],
      a[2],
      b[1],
      b[2]
    ))
  }
  cat("TPFULLNH: with equal unit counts per stratum the two agree\n")
  # Equal PSU counts: the harness frame, 10 PSUs in each stratum.
  eq <- parity_frame()
  eq <- eq[, !grepl("^repwt_", names(eq))]
  num <- as.integer(sub("psu_", "", eq$psu))
  rk <- ave(num, eq$strata, FUN = function(p) match(p, sort(unique(p))))
  eq$s2 <- ifelse(rk <= 5L, "A", "B")
  eq$s3 <- eq$s2
  eq$psu_rep <- as.character(rk)
  eq$sub_rows <- eq$subset
  eq$sub_psu <- rk %% 2L == 1L
  eq$sub_ssu <- eq$subset
  # Equal row counts, for the unclustered phase 1, whose units are rows.
  eq_rows <- eq[ave(seq_len(nrow(eq)), eq$strata, FUN = seq_along) <= 80L, ]
  checks <- list(
    list("sclus1/size/weights/uniq/c1S/none/full/base/remove", eq),
    list("sclus1/size/weights/uniq/rS2/none/full/base/remove", eq),
    list("sclus1/size/weights/uniq/rS1/none/full/base/remove", eq),
    list("strat/size/weights/uniq/rS2/none/full/base/remove", eq_rows)
  )
  for (ck in checks) {
    id <- ck[[1L]]
    a <- mean_se(id, fr)
    b <- mean_se(id, list(base = sweep_derive(ck[[2L]])))
    cat(sprintf(
      paste0(
        "  %-52s unequal: mean sc %.10g sv %.10g, total sc %.10g sv %.10g",
        "\n  %-52s   equal: mean sc %.10g sv %.10g, total sc %.10g sv %.10g\n"
      ),
      id,
      a[1],
      a[2],
      a[3],
      a[4],
      "",
      b[1],
      b[2],
      b[3],
      b[4]
    ))
  }
  cat(paste0(
    "TPUSU2: survey's SE with the PSU fraction at stage 1 is surveycore's\n",
    "  (survey's own stage terms; the stage 1 term given PSU fractions)\n"
  ))
  old_lonely <- options(survey.lonely.psu = "remove")
  on.exit(options(old_lonely), add = TRUE)
  for (id in c(
    "clus2/none/weights/uniq/rS2/none/approx/base/remove",
    "clus2/size/weights/uniq/rS2/none/approx/base/remove",
    "clus2/s12size/weights/uniq/rS2/none/approx/base/remove",
    "sclus2/s12size/weights/uniq/rS2/none/approx/base/remove",
    "sclus2/size/weights/uniq/rS2/none/approx/base/remove",
    "clus2/none/weights/uniq/c2S/none/approx/base/remove",
    "clus2/none/weights/uniq/rX/none/approx/base/remove"
  )) {
    pr <- suppressWarnings(sweep_try_pair(shapes[shapes$id == id, ], frp))
    sv <- pr$sv
    d1 <- sv$phase1$sample
    s <- sv$subset
    full <- sv$phase1$full
    s2_var <- pr$sc@variables$phase2$strata
    g_all <- if (is.null(s2_var)) {
      full$strata[, 1L]
    } else {
      full$variables[[s2_var]]
    }
    g <- as.character(g_all[s])
    psu_all <- full$cluster[, 1L]
    nu <- function(z) length(unique(z))
    n2 <- tapply(psu_all[s], g_all[s], nu)
    n1 <- tapply(psu_all, g_all, nu)
    frac <- as.numeric(n2[g] / n1[g])
    frac <- as.numeric(ave(frac, d1$cluster[, 1L], FUN = mean))
    w <- 1 / sv$prob
    y <- full$variables$y1[s]
    x <- w * (y - sum(w * y) / sum(w)) / sum(w)
    n_full <- full$fpc$sampsize[s, , drop = FALSE]
    rv <- function(prob, one_stage) {
      survey:::svyrecvar.phase1(
        x,
        d1$cluster,
        d1$strata,
        d1$fpc,
        ph2prob = prob,
        nPSUfull = n_full,
        one.stage = one_stage
      )
    }
    v1 <- rv(frac, TRUE) + rv(sv$usu, FALSE) - rv(sv$usu, TRUE)
    v2 <- attr(survey:::twophasevar(x, sv), "phases")$phase2
    cat(sprintf(
      "  %-52s sc %.10g sv %.10g sv with PSU fraction %.10g\n",
      id,
      get_means(pr$sc, y1, variance = "se")$se,
      SE(svymean(~y1, sv)),
      sqrt(as.numeric(v1 + v2))
    ))
  }
  cat(paste0(
    "TPUSU2: with no phase 1 fpc, svydesign() gives one SE for ~psu and ",
    "~psu + ssu; twophase() does not\n"
  ))
  set.seed(1)
  d <- data.frame(psu = rep(1:20, each = 6), ssu = rep(1:60, each = 2))
  d$y <- rnorm(120) + d$psu / 5
  d$wt <- 10
  d$sub <- runif(120) < 0.5
  for (ids in c("~psu", "~psu + ssu")) {
    f <- stats::as.formula(ids)
    one <- svydesign(ids = f, weights = ~wt, data = d)
    two <- twophase(
      id = list(f, ~1),
      weights = list(~wt, NULL),
      subset = ~sub,
      data = d,
      method = "approx"
    )
    cat(sprintf(
      "  ids = %-12s svydesign %.7f twophase %.7f\n",
      ids,
      SE(svymean(~y, one)),
      SE(svymean(~y, two))
    ))
  }
  invisible(NULL)
}

if (sys.nframe() == 0L) {
  if (identical(commandArgs(trailingOnly = TRUE), "evidence")) {
    sweep_evidence()
  } else {
    t0 <- Sys.time()
    res <- sweep_run()
    cells <- sweep_classify(res$cells)
    utils::write.csv(
      res$rows,
      "plans/survey-parity/results/twophase-sweep.csv",
      row.names = FALSE
    )
    utils::write.csv(
      cells,
      "plans/survey-parity/results/twophase-sweep-cells.csv",
      row.names = FALSE
    )
    cat(
      "twophase sweep:",
      length(unique(cells$shape)),
      "shapes,",
      nrow(cells),
      "cells in",
      round(as.numeric(Sys.time() - t0, units = "secs")),
      "s\n"
    )
    print(table(cells$cause, cells$class))
    print(parity_env())
  }
}
