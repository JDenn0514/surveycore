# Tests for the vectorised .svy_onestage() in R/variance-taylor.R.
#
# Two references: survey::svyrecvar() on the same influence matrix and the
# same design, and .svy_onestage_loop(), the vendored loop over strata that
# .svy_onestage() replaced and still calls for the inputs it does not
# vectorise.

# The variance of `x` from surveycore's codes and from survey's design.
# survey's multistage step reads the survey.lonely.psu option, not the
# argument, so the option is set too.
onestage_vs_survey <- function(sc, sv, x, lonely) {
  withr::local_options(survey.lonely.psu = lonely)
  mats <- surveycore:::.build_cluster_matrices(survey_data(sc), sc@variables)
  v_sc <- surveycore:::.svy_recvar(
    x,
    mats$clusters_mat,
    mats$strata_mat,
    mats$fpcs,
    lonely.psu = lonely
  )
  v_sv <- survey::svyrecvar(
    x,
    sv$cluster,
    sv$strata,
    sv$fpc,
    lonely.psu = lonely
  )
  list(sc = unname(v_sc), sv = unname(as.matrix(v_sv)))
}

# The new kernel and the loop on the same inputs.
onestage_vs_loop <- function(x, strata, clusters, n_psu, fpc, lonely) {
  list(
    new = surveycore:::.svy_onestage(
      x,
      strata,
      clusters,
      n_psu,
      fpc,
      lonely.psu = lonely,
      stage = 1L
    ),
    old = surveycore:::.svy_onestage_loop(
      x,
      strata,
      clusters,
      n_psu,
      fpc,
      lonely.psu = lonely,
      stage = 1L
    )
  )
}

# The kernel's matrix, or the message of its lonely-PSU error.
onestage_value_or_message <- function(fn, x, strata, clusters, n_psu, fpc, lp) {
  out <- NULL
  cnd <- rlang::catch_cnd(
    out <- fn(x, strata, clusters, n_psu, fpc, lonely.psu = lp, stage = 1L),
    classes = "surveycore_error_lonely_psu"
  )
  if (is.null(cnd)) out else conditionMessage(cnd)
}

# 20 PSUs in 5 strata, then strata 1 and 3 cut to one PSU each.
make_onestage_lonely_data <- function(seed = 501L) {
  df <- make_survey_data(n = 300L, n_psu = 20L, n_strata = 5L, seed = seed)
  cut <- df$psu %in% c("psu_2", "psu_3", "psu_4", "psu_10", "psu_11", "psu_12")
  df[!cut, , drop = FALSE]
}

onestage_influence <- function(df) {
  cbind(
    a = (df$y1 - mean(df$y1)) * df$wt / sum(df$wt),
    b = (df$y2 - mean(df$y2)) * df$wt / sum(df$wt)
  )
}

for (lonely in c("remove", "adjust", "certainty", "average")) {
  test_that(
    paste0(
      ".svy_onestage() matches survey::svyrecvar() with single-PSU strata",
      " under lonely.psu = '",
      lonely,
      "'"
    ),
    {
      skip_if_not_installed("survey")
      df <- make_onestage_lonely_data()
      sc <- as_survey(
        df,
        ids = psu,
        strata = strata,
        weights = wt,
        fpc = fpc,
        nest = TRUE
      )
      if (lonely == "remove") {
        test_invariants(sc)
      }
      sv <- survey::svydesign(
        ids = ~psu,
        strata = ~strata,
        weights = ~wt,
        fpc = ~fpc,
        data = df,
        nest = TRUE
      )
      res <- onestage_vs_survey(sc, sv, onestage_influence(df), lonely)
      expect_equal(res$sc, res$sv, tolerance = 1e-8)
    }
  )
}

test_that(".svy_onestage() names the first single-PSU stratum under 'fail'", {
  df <- make_onestage_lonely_data()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  mats <- surveycore:::.build_cluster_matrices(survey_data(sc), sc@variables)
  x <- onestage_influence(df)
  args <- list(
    x,
    mats$strata_mat[, 1L],
    mats$clusters_mat[, 1L],
    mats$fpcs$sampsize[, 1L],
    NULL,
    lonely.psu = "fail",
    stage = 1L
  )
  cnd_new <- expect_error(
    do.call(surveycore:::.svy_onestage, args),
    class = "surveycore_error_lonely_psu"
  )
  cnd_old <- expect_error(
    do.call(surveycore:::.svy_onestage_loop, args),
    class = "surveycore_error_lonely_psu"
  )
  expect_identical(conditionMessage(cnd_new), conditionMessage(cnd_old))
})

test_that(".svy_onestage() skips 'fail' for a certainty stratum with one PSU", {
  # f = 0 in stratum 2: the loop returns a zero term before it checks the PSU
  # count, so no error.
  x <- matrix(c(1, 2, 3, 4, 5), ncol = 1L)
  strata <- c(1L, 1L, 1L, 2L, 2L)
  clusters <- c(1L, 2L, 3L, 4L, 4L)
  n_psu <- c(3, 3, 3, 1, 1)
  fpc <- c(10, 10, 10, 1, 1)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, fpc, "fail")
  expect_equal(res$new, res$old, tolerance = 1e-8)
})

test_that(".svy_onestage() matches svyrecvar() with sampling fractions", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 300L, n_psu = 20L, n_strata = 5L, seed = 502L)
  df$frac <- 4 / (df$fpc / 10)
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = wt,
    fpc = frac,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    fpc = ~frac,
    data = df,
    nest = TRUE
  )
  res <- onestage_vs_survey(sc, sv, onestage_influence(df), "remove")
  expect_equal(res$sc, res$sv, tolerance = 1e-8)
})

test_that(".svy_onestage() matches survey::svyrecvar() with a census stratum", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 300L, n_psu = 20L, n_strata = 5L, seed = 503L)
  # stratum_2 holds every PSU of its population: f = 0
  df$fpc[df$strata == "stratum_2"] <- 4L
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = wt,
    fpc = fpc,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    fpc = ~fpc,
    data = df,
    nest = TRUE
  )
  res <- onestage_vs_survey(sc, sv, onestage_influence(df), "adjust")
  expect_equal(res$sc, res$sv, tolerance = 1e-8)
})

test_that(".svy_multistage() matches svyrecvar() with FPC at two stages", {
  skip_if_not_installed("survey")
  df <- make_survey_data(
    n = 300L,
    n_psu = 20L,
    n_ssu = 3L,
    n_strata = 5L,
    seed = 504L
  )
  sc <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    weights = wt,
    fpc = c(fpc, fpc2),
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~ psu + ssu,
    strata = ~strata,
    weights = ~wt,
    fpc = ~ fpc + fpc2,
    data = df,
    nest = TRUE
  )
  res <- onestage_vs_survey(sc, sv, onestage_influence(df), "remove")
  expect_equal(res$sc, res$sv, tolerance = 1e-8)
})

test_that(".svy_onestage() matches survey::svyrecvar() with one stratum", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 200L, n_psu = 12L, n_strata = 1L, seed = 505L)
  sc <- as_survey(df, ids = psu, weights = wt, fpc = fpc)
  sv <- survey::svydesign(ids = ~psu, weights = ~wt, fpc = ~fpc, data = df)
  res <- onestage_vs_survey(sc, sv, onestage_influence(df), "adjust")
  expect_equal(res$sc, res$sv, tolerance = 1e-8)
})

test_that(".svy_onestage() gives zero variance for an all-zero column", {
  skip_if_not_installed("survey")
  df <- make_onestage_lonely_data(seed = 506L)
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  x <- onestage_influence(df)
  x[, "b"] <- 0
  res <- onestage_vs_survey(sc, sv, x, "adjust")
  expect_equal(res$sc, res$sv, tolerance = 1e-8)
  expect_identical(res$sc[2L, ], c(0, 0))
})

test_that(".taylor_mean() matches survey::svymean() when NA empties a PSU", {
  skip_if_not_installed("survey")
  # Dropping the NA rows leaves stratum_1 with fewer observed PSUs than its
  # sampsize, so .svy_onestage() pads it with zero PSU totals.
  df <- make_survey_data(n = 300L, n_psu = 20L, n_strata = 5L, seed = 507L)
  df$y1[df$psu == "psu_1"] <- NA_real_
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = wt,
    fpc = fpc,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    fpc = ~fpc,
    data = df,
    nest = TRUE
  )
  sc_mean <- surveycore:::.taylor_mean(sc, "y1")
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
})

for (lonely in c("remove", "adjust", "certainty", "average")) {
  test_that(
    paste0(
      ".svy_onestage() matches the loop for strata with fewer observed PSUs",
      " than sampsize under lonely.psu = '",
      lonely,
      "'"
    ),
    {
      # Stratum 1 shows 1 of its 3 PSUs, stratum 2 shows 2 of 4.
      x <- cbind(c(0.4, -1.2, 0.3, 2.1, -0.7, 0.9), c(1, 0, 2, 0, 1, 3))
      strata <- c(1L, 1L, 2L, 2L, 3L, 3L)
      clusters <- c(1L, 1L, 2L, 3L, 4L, 5L)
      n_psu <- c(3, 3, 4, 4, 2, 2)
      fpc <- c(30, 30, 40, 40, 20, 20)
      res <- onestage_vs_loop(x, strata, clusters, n_psu, fpc, lonely)
      expect_equal(res$new, res$old, tolerance = 1e-8)
      expect_identical(is.na(res$new), is.na(res$old))
    }
  )
}

test_that(".svy_onestage() counts a cluster once in each stratum it is in", {
  x <- cbind(c(1, 2, 3, 4, 5, 6, 7))
  strata <- c(1L, 1L, 1L, 2L, 2L, 2L, 2L)
  clusters <- c(1L, 2L, 3L, 1L, 2L, 4L, 4L)
  n_psu <- c(3, 3, 3, 3, 3, 3, 3)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, NULL, "remove")
  expect_equal(res$new, res$old, tolerance = 1e-8)
})

test_that(".svy_onestage() recodes character clusters and sparse codes", {
  x <- cbind(c(1, 2, 3, 4, 5, 6), c(0, 1, 0, 1, 1, 0))
  strata <- c(7L, 7L, 7L, 900L, 900L, 900L)
  n_psu <- c(3, 3, 3, 2, 2, 2)
  res_chr <- onestage_vs_loop(
    x,
    strata,
    c("c", "a", "b", "z", "z", "y"),
    n_psu,
    NULL,
    "adjust"
  )
  expect_equal(res_chr$new, res_chr$old, tolerance = 1e-8)
  res_num <- onestage_vs_loop(
    x,
    strata,
    c(1e6, 2e6, 3e6, 4.5, 4.5, 5.5),
    n_psu,
    NULL,
    "adjust"
  )
  expect_equal(res_num$new, res_num$old, tolerance = 1e-8)
})

test_that(".svy_onestage() gives the loop's result for a non-finite column", {
  x <- cbind(c(1, 2, 3, 4, 5, 6), c(1, NA, 0, 1, 1, Inf))
  strata <- c(1L, 1L, 1L, 2L, 2L, 2L)
  clusters <- c(1L, 2L, 3L, 4L, 5L, 6L)
  n_psu <- c(3, 3, 3, 3, 3, 3)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, NULL, "remove")
  expect_identical(res$new, res$old)
})

test_that(".svy_onestage() uses the loop for an FPC that varies in a stratum", {
  x <- cbind(c(1, 2, 3, 4, 5, 6))
  strata <- c(1L, 1L, 1L, 2L, 2L, 2L)
  clusters <- c(1L, 2L, 3L, 4L, 5L, 6L)
  n_psu <- c(3, 3, 3, 3, 3, 3)
  fpc <- c(10, 20, 30, 10, 10, 10)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, fpc, "remove")
  expect_identical(res$new, res$old)
})

test_that(".svy_onestage() gives the loop's result for character strata", {
  x <- cbind(c(1, 2, 3, 4, 5, 6))
  strata <- c("b", "b", "b", "a", "a", "a")
  clusters <- c(1L, 2L, 3L, 4L, 5L, 6L)
  n_psu <- c(3, 3, 3, 3, 3, 3)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, NULL, "remove")
  expect_identical(res$new, res$old)
})

test_that(".svy_onestage() uses the loop for doubles that factor() merges", {
  x <- cbind(c(1, 2, 3, 4, 5, 6))
  strata <- c(0.3, 0.3, 0.3, 0.1 + 0.2, 0.1 + 0.2, 0.1 + 0.2)
  clusters <- c(1L, 2L, 3L, 4L, 5L, 6L)
  n_psu <- c(6, 6, 6, 6, 6, 6)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, NULL, "remove")
  expect_identical(res$new, res$old)
})

test_that(".svy_onestage() uses the loop for a fractional sampsize", {
  x <- cbind(c(1, 2, 3, 4, 5, 6))
  strata <- c(1L, 1L, 1L, 2L, 2L, 2L)
  clusters <- c(1L, 2L, 3L, 4L, 5L, 6L)
  n_psu <- c(4.5, 4.5, 4.5, 3, 3, 3)
  res <- onestage_vs_loop(x, strata, clusters, n_psu, NULL, "remove")
  expect_identical(res$new, res$old)
})

test_that(".svy_onestage() raises the unknown-option error through the loop", {
  x <- cbind(c(1, 2, 3))
  expect_error(
    surveycore:::.svy_onestage(
      x,
      c(1L, 1L, 2L),
      c(1L, 2L, 3L),
      c(2, 2, 1),
      NULL,
      lonely.psu = "bogus",
      stage = 1L
    ),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
})

test_that(".svy_onestage() gives NaN when all strata are lonely, 'average'", {
  x <- cbind(c(1, 2, 3))
  res <- onestage_vs_loop(
    x,
    c(1L, 2L, 3L),
    c(1L, 2L, 3L),
    c(1, 1, 1),
    NULL,
    "average"
  )
  expect_identical(res$new, res$old)
  expect_true(is.nan(res$new[[1L]]))
})

test_that(".svy_onestage() matches the loop on 300 random designs", {
  # Random strata, PSU counts, sampsize excess, FPC form and zero columns,
  # under every lonely.psu value. The loop is the reference.
  set.seed(508)
  for (i in seq_len(300L)) {
    n_strata <- sample(1:6, 1L)
    n_per <- sample(1:4, n_strata, replace = TRUE)
    psu_stratum <- rep(seq_len(n_strata), n_per)
    rows <- sample(1:3, length(psu_stratum), replace = TRUE)
    clusters <- rep(seq_along(psu_stratum), rows)
    strata <- psu_stratum[clusters]
    ord <- sample(length(strata))
    clusters <- clusters[ord]
    strata <- strata[ord]
    n <- length(strata)
    extra <- sample(c(0, 0, 1, 2), n_strata, replace = TRUE)
    n_psu <- (n_per + extra)[strata]
    fpc <- switch(
      sample(4L, 1L),
      NULL,
      n_psu + sample(c(0, 1, 5, 50), n_strata, replace = TRUE)[strata],
      rep(Inf, n),
      ifelse(strata %% 2L == 0L, Inf, n_psu * 3)
    )
    if (runif(1L) < 0.25) {
      clusters <- clusters + 1000L
    }
    if (runif(1L) < 0.25) {
      strata <- strata * 3L
    }
    p <- sample(1:3, 1L)
    x <- matrix(stats::rnorm(n * p), n, p)
    if (runif(1L) < 0.2) {
      x[, 1L] <- 0
    }
    for (lonely in c("remove", "adjust", "certainty", "average", "fail")) {
      new <- onestage_value_or_message(
        surveycore:::.svy_onestage,
        x,
        strata,
        clusters,
        n_psu,
        fpc,
        lonely
      )
      old <- onestage_value_or_message(
        surveycore:::.svy_onestage_loop,
        x,
        strata,
        clusters,
        n_psu,
        fpc,
        lonely
      )
      expect_equal(new, old, tolerance = 1e-8)
    }
  }
})

test_that("get_means() ignores survey.adjust.domain.lonely", {
  df <- make_onestage_lonely_data(seed = 509L)
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  withr::local_options(survey.lonely.psu = "average")
  run <- function(flag) {
    withr::local_options(survey.adjust.domain.lonely = flag)
    get_means(sc, y1, group = group)
  }
  expect_identical(run(TRUE), run(FALSE))
})
