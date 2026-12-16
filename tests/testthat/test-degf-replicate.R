# tests/testthat/test-degf-replicate.R
#
# Oracle tests for the degrees of freedom of a survey_replicate design
# (issue #399). survey::degf() on a replicate design returns
# qr(weights(design, "analysis"), tol = 1e-5)$rank - 1, and survey takes it
# again on every reduced design: subset(), the NA drop of
# svyquantile(na.rm = TRUE), and the svyby() groups. svyglm() on a replicate
# design takes it before it drops the rows with NA. surveycore matches each.
#
# Every block compares a surveycore result against an independent survey
# run on the same data, weight column, replicate columns, type and mse.
# `scale` goes to neither side, and `rscales` goes to JKn only, as the same
# literal on both sides (.claude/rules/testing-surveycore.md, oracle rule).
# Tolerances: SE 1e-8, CI bounds 1e-6, p-values as stated per block, df
# exact.
#
# The blocks came from the frozen probes T6 and T6E of the agent-text
# ablation study (plans/agent-text-ablation.md on chore/agent-text-enforce).
# Before the fix, 12 of the 15 T6E blocks and 10 of the 13 T6 blocks failed.
#
# A column named `g` breaks survey::svyglm() on a replicate design
# (svyglm.svyrep.design evaluates its own call object `g` inside the data),
# so the domain column is `dom`.

# ── Fixtures ─────────────────────────────────────────────────────────────────

# R inline replicate columns rw1..rwR (wt times a uniform factor in
# [0.4, 1.6]), a two-level factor `sx`, and a domain `dom` that holds the
# first `n_dom` rows ("a") and the rest ("b").
.rdf_frame <- function(seed, n = 400L, R = 60L, n_dom = 35L) {
  df <- make_survey_data(n = n, n_psu = 40L, n_strata = 4L, seed = seed)
  set.seed(seed)
  for (r in seq_len(R)) {
    df[[paste0("rw", r)]] <- df$wt * stats::runif(n, 0.4, 1.6)
  }
  df$sx <- factor(ifelse(df$y3 == 1L, "yes", "no"))
  df$dom <- factor(ifelse(seq_len(n) <= n_dom, "a", "b"))
  df
}

# True JK1 replicate weights: `n_psu` PSUs, replicate r drops PSU r and
# scales the rest by n_psu / (n_psu - 1). Domain "a" is PSUs 1 to 5.
.rdf_jk1_frame <- function(seed, n = 480L, n_psu = 60L) {
  df <- make_survey_data(n = n, n_psu = n_psu, n_strata = 4L, seed = seed)
  psu_id <- as.integer(sub("psu_", "", df$psu, fixed = TRUE))
  for (r in seq_len(n_psu)) {
    df[[paste0("rw", r)]] <- ifelse(
      psu_id == r,
      0,
      df$wt * n_psu / (n_psu - 1)
    )
  }
  df$sx <- factor(ifelse(df$y3 == 1L, "yes", "no"))
  df$dom <- factor(ifelse(psu_id <= 5L, "a", "b"))
  df
}

# A small replicate frame from make_survey_data(design = "replicate") with
# the replicate columns rebuilt as wt * U(0.4, 1.6). `dup` names replicate
# columns to copy as extra columns; `lincomb` adds a column that is the mean
# of the first two replicates.
.rdf_small_frame <- function(
  seed,
  type = "bootstrap",
  n = 120L,
  n_psu = 12L,
  dup = character(0),
  lincomb = FALSE
) {
  df <- make_survey_data(
    n = n,
    n_psu = n_psu,
    n_strata = 2L,
    design = "replicate",
    type = type,
    seed = seed
  )
  for (r in grep("^repwt_", names(df), value = TRUE)) {
    df[[r]] <- df$wt * stats::runif(n, 0.4, 1.6)
  }
  for (i in seq_along(dup)) {
    df[[paste0("repwt_dup", i)]] <- df[[dup[[i]]]]
  }
  if (lincomb) {
    df$repwt_lin <- (df$repwt_1 + df$repwt_2) / 2
  }
  df$g2 <- factor(ifelse(df$y3 == 1L, "a", "b"))
  df
}

# BRR with a Hadamard matrix padded past the design's need: 5 strata of 2
# PSUs give 8 replicates from survey::brrweights(), but column rank 6.
.rdf_hadamard_frame <- function(seed) {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 5L, seed = seed)
  df$g2 <- factor(ifelse(df$y3 == 1L, "a", "b"))
  fac <- survey::brrweights(
    df$strata,
    df$psu,
    only.weights = TRUE,
    compress = FALSE
  )
  fac <- as.matrix(fac)
  for (r in seq_len(ncol(fac))) {
    df[[paste0("repwt_", r)]] <- df$wt * fac[, r]
  }
  df
}

.rdf_reps <- function(df) {
  grep("^(rw[0-9]+|repwt_.+)$", names(df), value = TRUE)
}

.rdf_sc <- function(df, type, mse, rho = NULL, rscales = NULL) {
  as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(.rdf_reps(df)),
    type = type,
    rho = rho,
    rscales = rscales,
    mse = mse
  )
}

.rdf_sv <- function(df, type, mse, rho = NULL, rscales = NULL) {
  survey::svrepdesign(
    data = df,
    weights = ~wt,
    repweights = df[.rdf_reps(df)],
    type = type,
    rho = rho,
    rscales = rscales,
    mse = mse
  )
}

# survey::svrepdesign() for JK1 warns that it guesses the scale. Assert the
# warning by its text (oracle rule 5) and return the design.
.rdf_sv_jk1 <- function(df, mse) {
  testthat::expect_warning(
    sv <- .rdf_sv(df, "JK1", mse = mse),
    "guessing n=number of replicates",
    fixed = TRUE
  )
  sv
}

# Set a surveycore domain, as surveytidy::filter() does.
.rdf_domain <- function(d, mask) {
  d@data[[SURVEYCORE_DOMAIN_COL]] <- mask
  d
}

.rdf_q_sc <- function(d, group = TRUE) {
  if (group) {
    get_quantiles(
      d,
      y1,
      probs = 0.5,
      group = dom,
      variance = c("se", "ci"),
      min_cell_n = 1L
    )
  } else {
    get_quantiles(
      d,
      y1,
      probs = 0.5,
      variance = c("se", "ci"),
      min_cell_n = 1L
    )
  }
}

.rdf_q_sv <- function(sv) {
  survey::svyquantile(
    ~y1,
    sv,
    quantiles = 0.5,
    ci = TRUE,
    na.rm = TRUE,
    interval.type = "mean"
  )
}

# c(ci_low, ci_high) of one quantile from each side.
.rdf_q_ci_sc <- function(design, p) {
  res <- get_quantiles(design, y1, probs = p)
  as.numeric(c(res$ci_low, res$ci_high))
}

.rdf_q_ci_sv <- function(design, p) {
  ref <- survey::svyquantile(~y1, design, p, ci = TRUE)
  unname(stats::confint(ref)[1L, ])
}

# ── Rank-deficient replicate weights ─────────────────────────────────────────

test_that("BRR median CI with a duplicated replicate column matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(601L, "brr", n = 600L, n_psu = 8L, dup = "repwt_1")
  d <- .rdf_sc(df, "BRR", mse = TRUE)
  test_invariants(d)
  expect_equal(
    .rdf_q_ci_sc(d, 0.5),
    .rdf_q_ci_sv(.rdf_sv(df, "BRR", mse = TRUE), 0.5),
    tolerance = 1e-6
  )
})

test_that("BRR p75 CI with two duplicated replicate columns matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(
    602L,
    "brr",
    n = 600L,
    n_psu = 8L,
    dup = c("repwt_2", "repwt_4")
  )
  expect_equal(
    .rdf_q_ci_sc(.rdf_sc(df, "BRR", mse = TRUE), 0.75),
    .rdf_q_ci_sv(.rdf_sv(df, "BRR", mse = TRUE), 0.75),
    tolerance = 1e-6
  )
})

test_that("bootstrap p25 CI with a collinear replicate column matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(603L, n = 600L, n_psu = 4L, lincomb = TRUE)
  expect_equal(
    .rdf_q_ci_sc(.rdf_sc(df, "bootstrap", mse = TRUE), 0.25),
    .rdf_q_ci_sv(.rdf_sv(df, "bootstrap", mse = TRUE), 0.25),
    tolerance = 1e-6
  )
})

test_that("BRR median CI from a padded Hadamard matrix matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_hadamard_frame(604L)
  expect_equal(
    .rdf_q_ci_sc(.rdf_sc(df, "BRR", mse = TRUE), 0.5),
    .rdf_q_ci_sv(.rdf_sv(df, "BRR", mse = TRUE), 0.5),
    tolerance = 1e-6
  )
})

test_that("survey_glm() slope CI from a padded Hadamard BRR matches svyglm()", {
  skip_if_not_installed("survey")
  df <- .rdf_hadamard_frame(605L)
  fit <- survey_glm(.rdf_sc(df, "BRR", mse = TRUE), y1 ~ y2)
  ref <- survey::svyglm(y1 ~ y2, .rdf_sv(df, "BRR", mse = TRUE))
  expect_equal(
    unname(stats::confint(fit)["y2", ]),
    unname(stats::confint(ref)["y2", ]),
    tolerance = 1e-6
  )
})

test_that("survey_glm() slope p-value with a duplicated bootstrap column matches svyglm()", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(606L, n = 100L, n_psu = 8L, dup = "repwt_5")
  fit <- survey_glm(.rdf_sc(df, "bootstrap", mse = TRUE), y1 ~ y2)
  ref <- survey::svyglm(y1 ~ y2, .rdf_sv(df, "bootstrap", mse = TRUE))
  expect_equal(
    unname(summary(fit)$coefficients["y2", "Pr(>|t|)"]),
    unname(summary(ref)$coefficients["y2", "Pr(>|t|)"]),
    tolerance = 1e-8
  )
})

test_that("get_t_test() df with two duplicated Fay columns matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(607L, type = "fay", dup = c("repwt_1", "repwt_2"))
  res <- get_t_test(
    .rdf_sc(df, "Fay", mse = TRUE, rho = 0.5),
    y1,
    by = g2,
    min_cell_n = 1L
  )
  ref <- survey::svyttest(
    y1 ~ g2,
    .rdf_sv(df, "Fay", mse = TRUE, rho = 0.5)
  )
  expect_identical(as.numeric(res$df), as.numeric(ref$parameter))
})

test_that("get_t_test() ci_low with a duplicated JKn column matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(
    608L,
    type = "jkn",
    n = 100L,
    n_psu = 8L,
    dup = "repwt_3"
  )
  res <- get_t_test(
    .rdf_sc(df, "JKn", mse = TRUE, rscales = rep(0.875, 9L)),
    y1,
    by = g2,
    min_cell_n = 1L
  )
  ref <- survey::svyttest(
    y1 ~ g2,
    .rdf_sv(df, "JKn", mse = TRUE, rscales = rep(0.875, 9L))
  )
  expect_equal(as.numeric(res$ci_low), ref$conf.int[[1L]], tolerance = 1e-6)
})

test_that("survey_glm() intercept CI with a collinear successive-difference column matches svyglm()", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(609L, n = 100L, n_psu = 8L, lincomb = TRUE)
  fit <- survey_glm(.rdf_sc(df, "successive-difference", mse = TRUE), y1 ~ y2)
  ref <- survey::svyglm(
    y1 ~ y2,
    .rdf_sv(df, "successive-difference", mse = TRUE)
  )
  expect_equal(
    unname(stats::confint(fit)["(Intercept)", ]),
    unname(stats::confint(ref)["(Intercept)", ]),
    tolerance = 1e-6
  )
})

test_that("get_t_test() df for a group with fewer rows than replicates matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(610L, n = 60L, n_psu = 40L)
  res <- get_t_test(
    .rdf_sc(df, "bootstrap", mse = TRUE),
    y1,
    by = g2,
    group = group,
    min_cell_n = 1L
  )
  ref <- survey::svyttest(
    y1 ~ g2,
    subset(.rdf_sv(df, "bootstrap", mse = TRUE), group == "B")
  )
  expect_identical(
    as.numeric(res$df[res$group == "B"]),
    as.numeric(ref$parameter)
  )
})

# ── Near-rank-deficient replicate weights ────────────────────────────────────
#
# With more rows than replicates, surveycore takes the rank from the R x R
# crossprod() (plans/speed-profile.md, hotspot 2). These blocks put a column
# near the qr() tolerance of 1e-5, where that route and qr() could disagree.

# .rdf_frame() with 10 replicates, where rw2 is rw1 plus a part orthogonal to
# rw1 of `rel` times the norm of rw1: the relative residual that qr() tests
# against its tolerance.
.rdf_near_frame <- function(seed, rel) {
  df <- .rdf_frame(seed, R = 10L)
  base <- df$rw1
  set.seed(seed)
  u <- stats::rnorm(nrow(df))
  u <- u - base * sum(u * base) / sum(base^2)
  df$rw2 <- base + rel * sqrt(sum(base^2)) * u / sqrt(sum(u^2))
  df
}

.rdf_near_df <- function(df) {
  res <- get_t_test(
    .rdf_sc(df, "bootstrap", mse = TRUE),
    y1,
    by = sx,
    min_cell_n = 1L
  )
  ref <- survey::svyttest(y1 ~ sx, .rdf_sv(df, "bootstrap", mse = TRUE))
  list(sc = as.numeric(res$df), sv = as.numeric(ref$parameter))
}

test_that("get_t_test() df, replicate residual 1e-6, matches svyttest()", {
  skip_if_not_installed("survey")
  out <- .rdf_near_df(.rdf_near_frame(611L, rel = 1e-6))
  expect_identical(out$sc, out$sv)
  expect_identical(out$sc, 7)
})

test_that("get_t_test() df, replicate residual 1e-4, matches svyttest()", {
  skip_if_not_installed("survey")
  out <- .rdf_near_df(.rdf_near_frame(612L, rel = 1e-4))
  expect_identical(out$sc, out$sv)
  expect_identical(out$sc, 8)
})

test_that("get_t_test() df at the qr() tolerance matches svyttest()", {
  skip_if_not_installed("survey")
  out <- .rdf_near_df(.rdf_near_frame(613L, rel = 1e-5))
  expect_identical(out$sc, out$sv)
})

test_that("get_t_test() df for integer replicates above 46340 matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(614L, R = 10L)
  set.seed(614L)
  for (r in 1:10) {
    df[[paste0("rw", r)]] <- as.integer(round(5e4 + 1e4 * stats::runif(400)))
  }
  out <- .rdf_near_df(df)
  expect_identical(out$sc, out$sv)
  expect_identical(out$sc, 8)
})

test_that("get_t_test() df for replicates near 1e-170 matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(615L, R = 10L)
  df$wt <- df$wt * 1e-170
  for (r in 1:10) {
    df[[paste0("rw", r)]] <- df[[paste0("rw", r)]] * 1e-170
  }
  out <- .rdf_near_df(df)
  expect_identical(out$sc, out$sv)
  expect_identical(out$sc, 8)
})

# ── Domains and groups ───────────────────────────────────────────────────────

test_that("quantile SE for a 35-row group under 60 bootstrap replicates matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6101L)
  res <- .rdf_q_sc(.rdf_sc(df, "bootstrap", mse = TRUE))
  sv <- subset(.rdf_sv(df, "bootstrap", mse = TRUE), dom == "a")
  ref <- .rdf_q_sv(sv)
  expect_equal(
    res$se[res$dom == "a"],
    as.numeric(survey::SE(ref)),
    tolerance = 1e-8
  )
})

test_that("quantile SE for a Fay group where 11 replicates coincide matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6102L, n_dom = 150L)
  in_a <- df$dom == "a"
  for (r in 2:11) {
    df[[paste0("rw", r)]][in_a] <- df$rw1[in_a]
  }
  res <- .rdf_q_sc(.rdf_sc(df, "Fay", mse = FALSE, rho = 0.5))
  sv <- subset(.rdf_sv(df, "Fay", mse = FALSE, rho = 0.5), dom == "a")
  ref <- .rdf_q_sv(sv)
  expect_equal(
    res$se[res$dom == "a"],
    as.numeric(survey::SE(ref)),
    tolerance = 1e-8
  )
})

test_that("quantile SE for a JK1 group inside 5 of 60 PSUs matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_jk1_frame(6103L)
  res <- .rdf_q_sc(.rdf_sc(df, "JK1", mse = FALSE))
  sv <- subset(.rdf_sv_jk1(df, mse = FALSE), dom == "a")
  ref <- .rdf_q_sv(sv)
  expect_equal(
    res$se[res$dom == "a"],
    as.numeric(survey::SE(ref)),
    tolerance = 1e-8
  )
})

test_that("quantile SE on a 35-row surveycore domain matches survey's subset()", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6104L)
  d <- .rdf_domain(.rdf_sc(df, "bootstrap", mse = FALSE), df$dom == "a")
  res <- .rdf_q_sc(d, group = FALSE)
  sv <- subset(.rdf_sv(df, "bootstrap", mse = FALSE), dom == "a")
  ref <- .rdf_q_sv(sv)
  expect_equal(res$se, as.numeric(survey::SE(ref)), tolerance = 1e-8)
})

test_that("get_t_test() ci_low for a 35-row group under 60 replicates matches svyttest() on the subset", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6105L)
  res <- get_t_test(
    .rdf_sc(df, "bootstrap", mse = TRUE),
    y1,
    by = sx,
    group = dom,
    min_cell_n = 1L
  )
  sv <- subset(.rdf_sv(df, "bootstrap", mse = TRUE), dom == "a")
  ref <- survey::svyttest(y1 ~ sx, sv)
  expect_equal(
    res$ci_low[res$dom == "a"],
    ref$conf.int[[1L]],
    tolerance = 1e-6
  )
})

test_that("get_t_test() df for a JK1 group inside 5 of 60 PSUs matches svyttest() on the subset", {
  skip_if_not_installed("survey")
  df <- .rdf_jk1_frame(6106L)
  res <- get_t_test(
    .rdf_sc(df, "JK1", mse = TRUE),
    y1,
    by = sx,
    group = dom,
    min_cell_n = 1L
  )
  sv <- subset(.rdf_sv_jk1(df, mse = TRUE), dom == "a")
  ref <- survey::svyttest(y1 ~ sx, sv)
  expect_identical(
    as.numeric(res$df[res$dom == "a"]),
    as.numeric(ref$parameter)
  )
})

test_that("survey_glm() CI on a 35-row domain matches svyglm() on the subset", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6107L)
  d <- .rdf_domain(.rdf_sc(df, "bootstrap", mse = TRUE), df$dom == "a")
  fit <- survey_glm(d, y1 ~ sx + y2)
  sv <- subset(.rdf_sv(df, "bootstrap", mse = TRUE), dom == "a")
  ref <- survey::svyglm(y1 ~ sx + y2, sv)
  expect_equal(
    unname(stats::confint(fit)[, 1L]),
    unname(stats::confint(ref)[, 1L]),
    tolerance = 1e-6
  )
})

test_that("survey_glm() p-values on a Fay domain with coinciding replicates match svyglm()", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6108L, n_dom = 150L)
  in_a <- df$dom == "a"
  for (r in 2:21) {
    df[[paste0("rw", r)]][in_a] <- df$rw1[in_a]
  }
  d <- .rdf_domain(.rdf_sc(df, "Fay", mse = TRUE, rho = 0.3), in_a)
  fit <- survey_glm(d, y1 ~ sx + y2)
  sv <- subset(.rdf_sv(df, "Fay", mse = TRUE, rho = 0.3), dom == "a")
  ref <- survey::svyglm(y1 ~ sx + y2, sv)
  expect_equal(
    unname(summary(fit)$coefficients[, 4L]),
    unname(summary(ref)$coefficients[, 4L]),
    tolerance = 1e-6
  )
})

test_that("get_diffs() ci_low on a 35-row domain matches svyglm() confint on the subset", {
  skip_if_not_installed("survey")
  skip_if_not_installed("marginaleffects")
  df <- .rdf_frame(6109L)
  d <- .rdf_domain(.rdf_sc(df, "bootstrap", mse = FALSE), df$dom == "a")
  res <- get_diffs(d, y1, treats = sx, min_cell_n = 1L)
  sv <- subset(.rdf_sv(df, "bootstrap", mse = FALSE), dom == "a")
  ref <- survey::svyglm(y1 ~ sx, sv)
  expect_equal(
    res$ci_low[res$sx == "yes"],
    unname(stats::confint(ref)["sxyes", 1L]),
    tolerance = 1e-6
  )
})

# ── Missing values and zero replicate weights ────────────────────────────────

test_that("quantile SE with na.rm leaving 40 rows under 60 BRR replicates matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6110L)
  df$y1[41:400] <- NA
  res <- .rdf_q_sc(.rdf_sc(df, "BRR", mse = FALSE), group = FALSE)
  ref <- .rdf_q_sv(.rdf_sv(df, "BRR", mse = FALSE))
  expect_equal(res$se, as.numeric(survey::SE(ref)), tolerance = 1e-8)
})

test_that("JKn quantile SE with NA on the only rows where 10 replicates differ matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6111L)
  keep <- 101:400
  for (r in 2:11) {
    df[[paste0("rw", r)]][keep] <- df$rw1[keep]
  }
  df$y1[1:100] <- NA
  rs <- rep(0.95, 60L)
  res <- .rdf_q_sc(
    .rdf_sc(df, "JKn", mse = TRUE, rscales = rs),
    group = FALSE
  )
  ref <- .rdf_q_sv(.rdf_sv(df, "JKn", mse = TRUE, rscales = rs))
  expect_equal(res$se, as.numeric(survey::SE(ref)), tolerance = 1e-8)
})

test_that("quantile SE for a successive-difference group with 10 zero replicates matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6112L, n_dom = 150L)
  in_a <- df$dom == "a"
  for (r in 1:10) {
    df[[paste0("rw", r)]][in_a] <- 0
  }
  res <- .rdf_q_sc(.rdf_sc(df, "successive-difference", mse = TRUE))
  sv <- subset(
    .rdf_sv(df, "successive-difference", mse = TRUE),
    dom == "a"
  )
  # survey drops the 10 all-zero replicates from the variance and says so.
  expect_warning(
    ref <- .rdf_q_sv(sv),
    "10 replicates gave NA results and were discarded",
    fixed = TRUE
  )
  expect_equal(
    res$se[res$dom == "a"],
    as.numeric(survey::SE(ref)),
    tolerance = 1e-8
  )
})

# A JK1 design of 12 PSUs where every row of PSU 1 misses the outcome.
# Over all rows the replicate weights have rank 12, so survey::degf() is 11.
# Over the complete cases they have rank 11, so a df over complete cases is
# 10. svyglm() and svyttest() take degf() before they drop the NA rows, so
# survey answers from 11.
.rdf_jk1_na_frame <- function(seed) {
  df <- .rdf_jk1_frame(seed, n = 240L, n_psu = 12L)
  psu_id <- as.integer(sub("psu_", "", df$psu, fixed = TRUE))
  df$y1[psu_id == 1L] <- NA
  df
}

test_that("get_t_test() df with a JK1 PSU missing the outcome matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_jk1_na_frame(6120L)
  res <- get_t_test(.rdf_sc(df, "JK1", mse = TRUE), y1, by = sx)
  ref <- survey::svyttest(y1 ~ sx, .rdf_sv_jk1(df, mse = TRUE))
  expect_identical(as.numeric(res$df), as.numeric(ref$parameter))
})

test_that("get_pairwise() df with a JK1 PSU missing the outcome matches svyttest()", {
  skip_if_not_installed("survey")
  df <- .rdf_jk1_na_frame(6121L)
  res <- get_pairwise(.rdf_sc(df, "JK1", mse = TRUE), y1, by = sx)
  ref <- survey::svyttest(y1 ~ sx, .rdf_sv_jk1(df, mse = TRUE))
  expect_identical(as.numeric(res$df), as.numeric(ref$parameter))
})

test_that("survey_glm() CI with a JK1 PSU missing the outcome matches svyglm()", {
  skip_if_not_installed("survey")
  df <- .rdf_jk1_na_frame(6122L)
  fit <- survey_glm(.rdf_sc(df, "JK1", mse = TRUE), y1 ~ y2)
  ref <- survey::svyglm(y1 ~ y2, .rdf_sv_jk1(df, mse = TRUE))
  expect_equal(
    unname(stats::confint(fit)["y2", ]),
    unname(stats::confint(ref)["y2", ]),
    tolerance = 1e-6
  )
})

# ── Regressions: results that must not move ──────────────────────────────────

test_that("quantile SE on a full-rank bootstrap design matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6114L)
  res <- .rdf_q_sc(.rdf_sc(df, "bootstrap", mse = TRUE), group = FALSE)
  ref <- .rdf_q_sv(.rdf_sv(df, "bootstrap", mse = TRUE))
  expect_equal(res$se, as.numeric(survey::SE(ref)), tolerance = 1e-8)
})

test_that("full-rank BRR median CI matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_small_frame(611L, "brr", n = 600L, n_psu = 8L)
  expect_equal(
    .rdf_q_ci_sc(.rdf_sc(df, "BRR", mse = TRUE), 0.5),
    .rdf_q_ci_sv(.rdf_sv(df, "BRR", mse = TRUE), 0.5),
    tolerance = 1e-6
  )
})

test_that("Taylor quantile SE for a small group matches survey", {
  skip_if_not_installed("survey")
  df <- .rdf_frame(6115L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  test_invariants(d)
  res <- .rdf_q_sc(d)
  sd <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    nest = TRUE,
    data = df
  )
  ref <- .rdf_q_sv(subset(sd, dom == "a"))
  expect_equal(
    res$se[res$dom == "a"],
    as.numeric(survey::SE(ref)),
    tolerance = 1e-8
  )
})

test_that("Taylor survey_glm() slope CI matches svyglm()", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 120L, n_psu = 12L, n_strata = 3L, seed = 612L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  fit <- survey_glm(d, y1 ~ y2)
  sd <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    nest = TRUE,
    data = df
  )
  ref <- survey::svyglm(y1 ~ y2, sd)
  expect_equal(
    unname(stats::confint(fit)["y2", ]),
    unname(stats::confint(ref)["y2", ]),
    tolerance = 1e-6
  )
})

test_that("Taylor median CI matches survey", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 600L, n_psu = 8L, n_strata = 2L, seed = 613L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  sd <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    nest = TRUE,
    data = df
  )
  expect_equal(
    .rdf_q_ci_sc(d, 0.5),
    .rdf_q_ci_sv(sd, 0.5),
    tolerance = 1e-6
  )
})

test_that("get_corr() df on a replicate design stays n - 2 per group", {
  df <- .rdf_frame(6116L)
  res <- get_corr(
    .rdf_sc(df, "bootstrap", mse = TRUE),
    c(y1, y2),
    group = dom,
    min_cell_n = 1L
  )
  expect_equal(as.numeric(res$df), c(33, 363), tolerance = 0)
})
