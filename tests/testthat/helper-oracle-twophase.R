# Fixtures for the two-phase oracle tests (test-oracle-twophase.R and
# test-oracle-twophase-shapes.R).
#
# The frame and the shapes are those of the two-phase shape sweep,
# plans/survey-parity/twophase-sweep.md, which lists every shape and why
# some shapes have no test. Two differences from the sweep:
#
# - PSU and SSU labels are zero-padded (psu_01). survey's approx phase 1
#   term pairs PSU totals sorted by label with phase 2 fractions in row
#   order (#341), so with padded labels its result cannot depend on the
#   label order.
# - Domain and group cells on an approx design compare against survey's
#   whole-design form (the total of y * 1(domain), and its ratio to the
#   total of 1(domain)). survey's subset() of an approx design removes the
#   out-of-domain rows from phase 2 and changes the phase 1 term.

# 337 rows, 34 PSUs in 4 strata (10, 8, 7 and 9 PSUs), 3 SSUs per PSU.
tpo_base_frame <- function() {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_ssu = 3L,
    n_strata = 4L,
    design = "replicate",
    type = "jk1",
    seed = 20261214L
  )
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
  ssu_tail <- sub("^psu_[0-9]+", "", df$ssu)
  df$psu <- sprintf("psu_%02d", num)
  df$ssu <- paste0(df$psu, ssu_tail)
  n_h <- stats::ave(num, df$strata, FUN = function(p) length(unique(p)))
  rank_in <- stats::ave(num, df$strata, FUN = function(p) {
    match(p, sort(unique(p)))
  })
  df$g1 <- df$group
  df$dom <- df$y2 > -0.3
  df$f <- factor(ifelse(df$y1 > 50, "hi", "lo"))
  df$y4 <- df$y1 + 10 * df$y2 + 20
  # Phase 2 strata nested in phase 1 PSUs.
  df$s2 <- ifelse(rank_in <= n_h / 2, "A", "B")
  df$s3 <- df$s2
  # PSU labels that repeat across strata, for nest = TRUE.
  df$psu_rep <- as.character(rank_in)
  set.seed(20261215L)
  df$sub_rows <- stats::runif(nrow(df)) < 0.45
  ssus <- unique(df$ssu)
  ssu_in <- stats::setNames(stats::runif(length(ssus)) < 0.5, ssus)
  df$sub_ssu <- unname(ssu_in[df$ssu])
  df$sub_psu <- rank_in %% 2L == 1L
  df
}

# fpc columns and weights. Population sizes: 60, 50, 70 and 45 PSUs per
# stratum, 300 PSUs unstratified, 4000 rows unstratified, 900, 800, 1000
# and 700 rows per stratum, and 5 to 8 SSUs per PSU.
tpo_derive <- function(df) {
  n <- nrow(df)
  st <- df$strata
  nunique <- function(p) length(unique(p))
  n_h <- stats::ave(as.numeric(factor(df$psu)), st, FUN = nunique)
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
  rows_h <- stats::ave(rep(1, n), st, FUN = length)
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
  m_i <- stats::ave(as.numeric(factor(df$ssu)), df$psu, FUN = nunique)
  df$ssu_size <- 5 + num %% 4
  df$ssu_frac <- m_i / df$ssu_size
  df$p_ <- 1 / df$wt
  df
}

# The base frame or a lonely-PSU frame.
#   L1  a phase 1 stratum (stratum_5) with one PSU, which is in phase 2
#   L2  stratum_1 keeps one phase 2 PSU among its phase 1 PSUs
#   L3  phase 2 stratum C (s3) with one phase 2 row
tpo_frame <- function(kind = "base", base = tpo_base_frame()) {
  df <- base
  in_order <- function(p) {
    p <- unique(p)
    p[order(as.integer(sub("psu_", "", p)))]
  }
  if (kind == "L1") {
    p <- utils::tail(in_order(df$psu[df$strata == "stratum_4"]), 1L)
    df$strata[df$psu == p] <- "stratum_5"
    df$sub_psu[df$psu == p] <- TRUE
    df$sub_rows[which(df$psu == p)[1:2]] <- TRUE
  }
  if (kind == "L2") {
    ps <- in_order(df$psu[df$strata == "stratum_1" & df$sub_psu])
    df$sub_psu[df$psu %in% ps[-1L]] <- FALSE
  }
  if (kind == "L3") {
    p <- in_order(df$psu[df$strata == "stratum_1" & !df$sub_psu])[1L]
    r <- which(df$psu == p)
    df$s3[r] <- "C"
    df$sub_rows[r] <- FALSE
    df$sub_rows[r[1L]] <- TRUE
  }
  tpo_derive(df)
}

tpo_p2 <- list(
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

tpo_fpc_base <- c(
  srs = "fpc_srs",
  strat = "fpc_str",
  clus1 = "fpc_clus",
  sclus1 = "fpc_sclus",
  clus2 = "fpc_clus",
  sclus2 = "fpc_sclus"
)

# One shape as a one-row data frame. p1: srs, strat, clus1, sclus1, clus2,
# sclus2. fpc: none, size or frac (stage 1); s12size or s12frac (both stages
# of a two-stage phase 1). p2: a tpo_p2 name. fpc2: none, size, frac or
# probs2.
tpo_shape <- function(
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

tpo_label <- function(sh) {
  paste(
    sh$p1,
    sh$fpc,
    sh$wtype,
    if (isTRUE(sh$nest)) "nest" else "uniq",
    sh$p2,
    sh$fpc2,
    sh$method,
    sh$frame,
    sh$lonely,
    sep = "/"
  )
}

# Does as_survey_twophase() raise surveycore_warning_twophase_full_no_fpc
# for this shape? It does for method = "full" on a weighted phase 1 with no
# fpc; every shape here has phase 1 weights or probs.
tpo_warns_no_fpc <- function(sh) {
  sh$method == "full" && sh$fpc == "none"
}

# The paired designs of one shape: list(sc, sv, ph1), where ph1 is the
# surveycore phase 1 design. Both sides take the same
# frame and columns. survey's method = "full" refuses `weights`, so its
# phase 1 takes probs = 1 / weight there. survey's twophase() has no `nest`,
# so a nested shape gives survey the unique PSU column, the same design.
tpo_pair <- function(sh, df) {
  k <- tpo_p2[[sh$p2]]
  df$subset <- df[[k$sub]]
  n <- nrow(df)
  unit2 <- if (is.null(k$ids2)) as.character(seq_len(n)) else df[[k$ids2]]
  st2 <- if (is.null(k$strata2)) rep("1", n) else as.character(df[[k$strata2]])
  nunique <- function(u) length(unique(u))
  n2_pop <- tapply(unit2, st2, nunique)[st2]
  n2 <- tapply(unit2[df$subset], st2[df$subset], nunique)[st2]
  df$fpc2_size <- as.numeric(n2_pop)
  df$fpc2_frac <- as.numeric(n2 / n2_pop)
  df$probs2_ <- as.numeric(n2 / n2_pop)

  two_stage <- sh$p1 %in% c("clus2", "sclus2")
  clustered <- sh$p1 %in% c("clus1", "sclus1", "clus2", "sclus2")
  stratified <- sh$p1 %in% c("strat", "sclus1", "sclus2")
  fpc_col <- switch(
    sh$fpc,
    none = NULL,
    s12size = c(paste0(tpo_fpc_base[[sh$p1]], "_size"), "ssu_size"),
    s12frac = c(paste0(tpo_fpc_base[[sh$p1]], "_frac"), "ssu_frac"),
    paste0(tpo_fpc_base[[sh$p1]], "_", sh$fpc)
  )
  psu <- if (isTRUE(sh$nest)) "psu_rep" else "psu"
  ids1 <- if (!clustered) {
    NULL
  } else if (two_stage) {
    c(psu, "ssu")
  } else {
    psu
  }
  sym_or_null <- function(x) if (is.null(x)) NULL else rlang::sym(x)
  cols_expr <- function(x) {
    if (length(x) == 2L) rlang::expr(c(!!!rlang::syms(x))) else sym_or_null(x)
  }
  ids_expr <- cols_expr(ids1)
  use_probs <- sh$wtype == "probs"
  ph1 <- rlang::inject(as_survey(
    df,
    ids = !!ids_expr,
    strata = !!(if (stratified) rlang::sym("strata") else NULL),
    weights = !!(if (use_probs) NULL else rlang::sym("wt")),
    probs = !!(if (use_probs) rlang::sym("p_") else NULL),
    fpc = !!cols_expr(fpc_col),
    nest = !!isTRUE(sh$nest)
  ))
  fpc2_col <- switch(
    sh$fpc2,
    size = "fpc2_size",
    frac = "fpc2_frac",
    NULL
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

  ids1_sv <- if (!clustered) {
    NULL
  } else if (two_stage) {
    c("psu", "ssu")
  } else {
    "psu"
  }
  fml <- function(x) if (is.null(x)) NULL else stats::reformulate(x)
  sv_probs1 <- sh$method == "full" || use_probs
  args <- list(
    id = list(
      if (is.null(ids1_sv)) ~1 else fml(ids1_sv),
      if (is.null(k$ids2)) ~1 else fml(k$ids2)
    ),
    strata = list(if (stratified) ~strata else NULL, fml(k$strata2)),
    probs = list(if (sv_probs1) ~p_ else NULL, fml(probs2_col)),
    fpc = list(fml(fpc_col), fml(fpc2_col)),
    subset = ~subset,
    data = df,
    method = sh$method
  )
  if (!sv_probs1) {
    args$weights <- list(~wt, NULL)
  }
  sv <- do.call(survey::twophase, args)
  list(sc = sc, sv = sv, ph1 = ph1)
}

# Does as_survey() raise surveycore_warning_fpc_partial_stages for this
# shape? It does for a two-stage phase 1 with an fpc on stage 1 only, and
# survey's svydesign() then warns too, once for each of the two phase 1
# designs survey::twophase() builds.
tpo_warns_partial_fpc <- function(sh) {
  sh$p1 %in% c("clus2", "sclus2") && sh$fpc %in% c("size", "frac")
}

# Builds a shape's pair inside a test block, asserting the one warning
# surveycore raises at construction for the shape and no other.
tpo_build <- function(sh, frames) {
  df <- frames[[sh$frame]]
  if (tpo_warns_no_fpc(sh)) {
    testthat::expect_warning(
      pair <- tpo_pair(sh, df),
      class = "surveycore_warning_twophase_full_no_fpc"
    )
  } else if (tpo_warns_partial_fpc(sh)) {
    no_fpc_msg <- "stages without fpc were treated as with replacement"
    testthat::expect_warning(
      testthat::expect_warning(
        testthat::expect_warning(
          pair <- tpo_pair(sh, df),
          class = "surveycore_warning_fpc_partial_stages"
        ),
        no_fpc_msg
      ),
      no_fpc_msg
    )
  } else {
    testthat::expect_no_warning(pair <- tpo_pair(sh, df))
  }
  pair
}

# The survey-side cells of get_means() or get_totals(): one row per key
# with est, se, ci_low, ci_high. With no domain or group, svymean() or
# svytotal() on the whole design. With a domain or group, the whole-design
# form: the total of y * 1(cell) and its ratio to the total of 1(cell).
tpo_sv_cells <- function(sv, fun, domain = NULL, group = NULL) {
  stat_row <- function(r, key) {
    ci <- stats::confint(r)
    data.frame(
      key = key,
      est = as.numeric(stats::coef(r)),
      se = as.numeric(survey::SE(r)),
      ci_low = as.numeric(ci[, 1L]),
      ci_high = as.numeric(ci[, 2L])
    )
  }
  if (is.null(domain) && is.null(group)) {
    r <- if (fun == "means") {
      survey::svymean(~y1, sv)
    } else {
      survey::svytotal(~y1, sv)
    }
    return(stat_row(r, "all"))
  }
  conds <- if (!is.null(domain)) {
    list(all = quote(dom))
  } else {
    levs <- sort(unique(sv$phase1$sample$variables$g1))
    stats::setNames(lapply(levs, function(l) bquote(g1 == .(l))), levs)
  }
  rows <- lapply(names(conds), function(k) {
    sv2 <- eval(bquote(stats::update(
      sv,
      yd_ = y1 * (.(conds[[k]])),
      dn_ = as.numeric(.(conds[[k]]))
    )))
    r <- if (fun == "means") {
      survey::svyratio(~yd_, ~dn_, sv2)
    } else {
      survey::svytotal(~yd_, sv2)
    }
    stat_row(r, k)
  })
  do.call(rbind, rows)
}

# surveycore's cells in the same shape.
tpo_sc_cells <- function(sc, fun, domain = FALSE, group = FALSE) {
  if (domain) {
    sc <- surveytidy::filter(sc, dom)
  }
  f <- if (fun == "means") get_means else get_totals
  res <- if (group) {
    f(sc, y1, group = g1, variance = c("se", "ci"), min_cell_n = 0L)
  } else {
    f(sc, y1, variance = c("se", "ci"), min_cell_n = 0L)
  }
  est <- if (fun == "means") res$mean else res$total
  data.frame(
    key = if (group) as.character(res$g1) else "all",
    est = as.numeric(est),
    se = as.numeric(res$se),
    ci_low = as.numeric(res$ci_low),
    ci_high = as.numeric(res$ci_high)
  )
}

# Asserts one cell at the oracle tolerances: estimate 1e-10, SE 1e-8, CI
# bounds 1e-6 (.claude/rules/testing-surveycore.md).
expect_tpo_cell <- function(sc_cells, sv_cells, label) {
  sv_cells <- sv_cells[match(sc_cells$key, sv_cells$key), , drop = FALSE]
  testthat::expect_identical(sc_cells$key, sv_cells$key, label = label)
  testthat::expect_equal(
    sc_cells$est,
    sv_cells$est,
    tolerance = 1e-10,
    label = paste(label, "estimate")
  )
  testthat::expect_equal(
    sc_cells$se,
    sv_cells$se,
    tolerance = 1e-8,
    label = paste(label, "SE")
  )
  testthat::expect_equal(
    sc_cells$ci_low,
    sv_cells$ci_low,
    tolerance = 1e-6,
    label = paste(label, "CI lower")
  )
  testthat::expect_equal(
    sc_cells$ci_high,
    sv_cells$ci_high,
    tolerance = 1e-6,
    label = paste(label, "CI upper")
  )
}

# Builds each shape and asserts the whole-sample mean and total.
expect_tpo_shapes <- function(shapes, frames) {
  for (i in seq_len(nrow(shapes))) {
    sh <- shapes[i, , drop = FALSE]
    withr::local_options(survey.lonely.psu = sh$lonely)
    pair <- tpo_build(sh, frames)
    for (fun in c("means", "totals")) {
      expect_tpo_cell(
        tpo_sc_cells(pair$sc, fun),
        tpo_sv_cells(pair$sv, fun),
        paste(tpo_label(sh), fun)
      )
    }
  }
}
