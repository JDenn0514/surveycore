# test-variance-taylor.R
# Tests for the Taylor series variance engine: .svy_recvar(), .taylor_build_inputs(),
# .taylor_mean(), .taylor_total().
#
# Numerical tolerance: 1e-10 for point estimates, 1e-8 for SE/variance.
# All oracle tests skip if the 'survey' package is not installed.

# ---------------------------------------------------------------------------
# Block 1: Taylor Series — NHANES stratified cluster design
# ---------------------------------------------------------------------------

test_that("get_means() Taylor SE matches survey::svymean() — NHANES", {
  skip_if_not_installed("survey")

  # Filter to complete-case examination respondents (wtmec2yr > 0)
  d <- nhanes_2017[nhanes_2017$ridstatr == 2, ]

  sc <- as_survey(
    d,
    ids = sdmvpsu,
    strata = sdmvstra,
    weights = wtmec2yr,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    strata = ~sdmvstra,
    weights = ~wtmec2yr,
    data = d,
    nest = TRUE
  )

  sc_mean <- get_means(sc, bpxsy1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~bpxsy1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["bpxsy1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() Taylor SE matches survey::svytotal() — NHANES", {
  skip_if_not_installed("survey")

  d <- nhanes_2017[nhanes_2017$ridstatr == 2, ]

  sc <- as_survey(
    d,
    ids = sdmvpsu,
    strata = sdmvstra,
    weights = wtmec2yr,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    strata = ~sdmvstra,
    weights = ~wtmec2yr,
    data = d,
    nest = TRUE
  )

  sc_total <- get_totals(sc, bpxsy1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~bpxsy1, sv, na.rm = TRUE)

  expect_equal(sc_total$total, coef(sv_total)[["bpxsy1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 3: Stratified design (no clusters)
# ---------------------------------------------------------------------------

test_that("get_means() matches survey::svymean() for stratified design", {
  skip_if_not_installed("survey")

  set.seed(99)
  df <- data.frame(
    strat = rep(c("A", "B", "C"), each = 30),
    wt = c(runif(30, 1, 2), runif(30, 2, 4), runif(30, 0.5, 1.5)),
    y = rnorm(90)
  )

  sc <- as_survey(df, strata = strat, weights = wt)
  sv <- survey::svydesign(ids = ~1, strata = ~strat, weights = ~wt, data = df)

  sc_mean <- get_means(sc, y, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() matches survey::svytotal() for stratified design", {
  skip_if_not_installed("survey")

  set.seed(77)
  df <- data.frame(
    strat = rep(c("X", "Y"), each = 20),
    wt = c(runif(20, 1, 3), runif(20, 2, 5)),
    y = rnorm(40)
  )

  sc <- as_survey(df, strata = strat, weights = wt)
  sv <- survey::svydesign(ids = ~1, strata = ~strat, weights = ~wt, data = df)

  sc_total <- get_totals(sc, y, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y, sv, na.rm = TRUE)

  expect_equal(sc_total$total, coef(sv_total)[["y"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 4: Clustered design without stratification
# ---------------------------------------------------------------------------

test_that("get_means() matches survey::svymean() for cluster-only design", {
  skip_if_not_installed("survey")

  set.seed(55)
  df <- data.frame(
    psu = rep(1:10, each = 5),
    wt = rep(runif(10, 1, 4), each = 5),
    y = rnorm(50)
  )

  sc <- as_survey(df, ids = psu, weights = wt)
  sv <- survey::svydesign(ids = ~psu, weights = ~wt, data = df)

  sc_mean <- get_means(sc, y, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 5: Design with FPC
# ---------------------------------------------------------------------------

test_that("get_means() matches survey::svymean() with population-size FPC", {
  skip_if_not_installed("survey")

  set.seed(8)
  df <- data.frame(
    psu = rep(1:4, each = 5),
    st = rep(c("A", "B"), each = 10),
    wt = rep(c(100, 150, 200, 250), each = 5),
    fpc = rep(c(8L, 8L, 12L, 12L), each = 5), # population PSU count
    y = rnorm(20)
  )

  sc <- as_survey(df, ids = psu, strata = st, weights = wt, fpc = fpc)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~st,
    weights = ~wt,
    fpc = ~fpc,
    data = df,
    nest = TRUE
  )

  expect_warning(
    sc_mean <- get_means(sc, y, variance = c("se", "ci")),
    class = "surveycore_warning_small_cell"
  )
  sv_mean <- survey::svymean(~y, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 6: na.rm behaviour
# ---------------------------------------------------------------------------

test_that("get_means() na.rm = TRUE matches survey::svymean() with NAs", {
  skip_if_not_installed("survey")

  set.seed(321)
  df <- data.frame(
    psu = rep(1:5, each = 4),
    st = rep(c("A", "B", "A", "B", "A"), each = 4),
    wt = rep(runif(5, 1, 3), each = 4),
    y = c(rnorm(10), rep(NA_real_, 2), rnorm(8))
  )

  sc <- as_survey(df, ids = psu, strata = st, weights = wt)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~st,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  expect_warning(
    sc_mean <- get_means(sc, y, variance = c("se", "ci"), na.rm = TRUE),
    class = "surveycore_warning_small_cell"
  )
  sv_mean <- survey::svymean(~y, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 13: Fraction FPC (sampling fraction path in .taylor_build_inputs)
# ---------------------------------------------------------------------------

test_that("get_means() Taylor: fraction FPC (values <= 1) converts to population sizes", {
  skip_if_not_installed("survey")
  set.seed(42)
  n <- 100L
  # Add psu column (each row its own PSU) so as_survey() uses the Taylor path,
  # not the SRS fallback.  This test verifies .taylor_build_inputs() FPC conversion.
  df <- data.frame(
    psu = seq_len(n),
    y = rnorm(n),
    w = runif(n, 0.5, 2),
    fpc_frac = rep(0.1, n) # sampling fraction
  )
  sc <- as_survey(df, ids = psu, weights = w, fpc = fpc_frac)
  sv <- survey::svydesign(ids = ~psu, weights = ~w, fpc = ~fpc_frac, data = df)
  sc_est <- get_means(sc, y, variance = c("se", "ci"))
  sv_est <- survey::svymean(~y, sv, na.rm = TRUE)
  expect_equal(sc_est$mean, coef(sv_est)[["y"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 14: Lonely PSU — 1-PSU stratum covers .svy_onestrat switch (lines 62-74)
# ---------------------------------------------------------------------------

# Shared fixture: design where stratum B has exactly 1 PSU
make_lonely_design <- function() {
  set.seed(42)
  data.frame(
    y = rnorm(30),
    w = runif(30, 0.5, 2),
    strata = c(rep("A", 20), rep("B", 10)),
    psu = c(rep(1L, 10), rep(2L, 10), rep(3L, 10))
  )
}

test_that("get_means() works with lonely PSU (lonely.psu = 'remove', default)", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "remove")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  result <- get_means(sc, y)
  expect_true(is.finite(result$mean))
})

test_that("get_means() works with lonely PSU (lonely.psu = 'certainty')", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "certainty")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  result <- get_means(sc, y)
  expect_true(is.finite(result$mean))
})

test_that("get_means() works with lonely PSU (lonely.psu = 'average')", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "average")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  result <- get_means(sc, y)
  # Mean is still finite; SE may be NA due to NA variance contribution
  expect_true(is.finite(result$mean))
})

test_that("get_means() works with lonely PSU (lonely.psu = 'adjust')", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "adjust")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  # suppressWarnings: base R "NAs introduced by coercion" is expected for 'adjust'
  result <- suppressWarnings(get_means(sc, y))
  expect_true(is.finite(result$mean))
})

test_that("get_means() errors with lonely PSU (lonely.psu = 'fail')", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "fail")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  expect_error(
    get_means(sc, y),
    class = "surveycore_error_lonely_psu"
  )
})

test_that("get_means() errors with unknown lonely.psu option — surveycore_error_lonely_psu_unknown_option", {
  old_opt <- getOption("survey.lonely.psu")
  options(survey.lonely.psu = "bogus_option")
  on.exit(options(survey.lonely.psu = old_opt), add = TRUE)
  df <- make_lonely_design()
  sc <- as_survey(df, ids = psu, weights = w, strata = strata, nest = TRUE)
  expect_error(
    get_means(sc, y),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, get_means(sc, y))
})

# ---------------------------------------------------------------------------
# Block 15: Complete census FPC (f ≈ 0) — .svy_onestrat line 37
# ---------------------------------------------------------------------------

test_that("get_means() returns zero SE when FPC indicates complete census (fpc = nPSU)", {
  # fpc == nPSU for each stratum → f = (fpc-nPSU)/fpc = 0 → variance is 0
  df <- data.frame(
    y = rnorm(20),
    w = rep(1, 20),
    strata = rep(c("A", "B"), each = 10),
    psu = rep(1:5, 4), # 5 unique PSUs per stratum
    fpc = rep(5L, 20) # fpc == nPSU
  )
  sc <- as_survey(
    df,
    ids = psu,
    weights = w,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_warning(
    result <- get_means(sc, y, variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  expect_equal(result$se, 0, tolerance = 1e-10)
})

# ---------------------------------------------------------------------------
# Block 14: Direct .taylor_mean() and .taylor_total() coverage
# ---------------------------------------------------------------------------

test_that(".taylor_mean() returns finite result for stratified cluster design", {
  df <- make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 60)
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )

  result <- surveycore:::.taylor_mean(sc, "y1")
  expect_true(is.finite(result$mean))
  expect_true(is.finite(result$se))
  expect_gte(result$se, 0)
  expect_true(is.finite(result$var))
})

test_that(".taylor_mean() na.rm = FALSE propagates NA when y has NA", {
  df <- make_survey_data(n = 60, n_psu = 10, n_strata = 2, seed = 61)
  df$y1[[1L]] <- NA_real_
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- surveycore:::.taylor_mean(sc, "y1", na.rm = FALSE)
  expect_true(is.na(result$mean))
})

test_that(".taylor_total() returns finite result for stratified cluster design", {
  df <- make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 62)
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )

  result <- surveycore:::.taylor_total(sc, "y1")
  expect_true(is.finite(result$total))
  expect_true(is.finite(result$se))
  expect_gte(result$se, 0)
})

test_that(".taylor_total() na.rm = FALSE propagates NA", {
  df <- make_survey_data(n = 60, n_psu = 10, n_strata = 2, seed = 63)
  df$y1[[2L]] <- NA_real_
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- surveycore:::.taylor_total(sc, "y1", na.rm = FALSE)
  expect_true(is.na(result$total))
})

test_that(".taylor_build_inputs() FPC fraction path: popsize_mat built from fractions", {
  # FPC values in (0,1] are fractions → converted to N/n
  set.seed(64)
  n_psu <- 10L
  n_strata <- 2L
  df <- make_survey_data(n = 100, n_psu = n_psu, n_strata = n_strata, seed = 64)
  # Replace integer FPC with sampling fractions
  df$fpc_frac <- df$fpc / (df$fpc * 3) # fraction < 1
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc_frac,
    nest = TRUE
  )

  result <- surveycore:::.taylor_mean(sc, "y1")
  expect_true(is.finite(result$mean))
  expect_true(is.finite(result$se))
})

test_that(".taylor_build_inputs() nest=TRUE path makes PSU IDs globally unique", {
  # Two strata each using PSU IDs 1-5: without nest=TRUE these would collide.
  # .taylor_build_inputs() should create unique IDs via interaction().
  set.seed(65)
  df <- make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 65)
  sc_nest <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  sc_flat <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = FALSE
  )

  # Both should give finite results; with nest=TRUE SE may differ
  r_nest <- surveycore:::.taylor_mean(sc_nest, "y1")
  r_flat <- surveycore:::.taylor_mean(sc_flat, "y1")
  expect_equal(r_nest$mean, r_flat$mean, tolerance = 1e-14)
  expect_true(is.finite(r_nest$se))
  expect_true(is.finite(r_flat$se))
})

# ---------------------------------------------------------------------------
# Block 15: get_corr() with Taylor + nest=TRUE + FPC fraction
# ---------------------------------------------------------------------------

test_that("get_corr() with nest=TRUE covers .vcov_pair_taylor() nest branch", {
  df <- make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 66)
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  test_result_invariants(result, "survey_corr")
  expect_true(is.finite(result$r[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_corr() with FPC fraction covers .vcov_pair_taylor() FPC fraction path", {
  set.seed(67)
  df <- make_survey_data(n = 100, n_psu = 10, n_strata = 2, seed = 67)
  df$fpc_frac <- df$fpc / (df$fpc * 3) # fractions in (0,1)
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc_frac,
    nest = TRUE
  )
  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  expect_true(is.finite(result$r[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

# ---------------------------------------------------------------------------
# Additional coverage: .taylor_build_inputs() no-strata / no-ids branches;
# .vcov_pair_taylor() corresponding branches
# ---------------------------------------------------------------------------

test_that(".taylor_mean() with ids-only design covers no-strata branch (line 199)", {
  # ids but no strata → strata_id = rep(1L, n)
  set.seed(901)
  df <- data.frame(
    psu = rep(1:5, each = 10),
    y = rnorm(50),
    wt = runif(50, 0.5, 2)
  )
  sc <- as_survey(df, ids = psu, weights = wt) # no strata → survey_taylor
  result <- surveycore:::.taylor_mean(sc, "y")
  expect_true(is.finite(result$mean))
})

test_that(".taylor_total() with strata-only design covers no-ids branch (line 210)", {
  # strata but no ids → psu_id = seq_len(n)
  set.seed(902)
  df <- data.frame(
    strata = rep(c("A", "B"), each = 25),
    y = rnorm(50),
    wt = runif(50, 0.5, 2)
  )
  sc <- as_survey(df, weights = wt, strata = strata) # no ids → survey_taylor
  result <- surveycore:::.taylor_total(sc, "y")
  expect_true(is.finite(result$total))
})

test_that("get_corr() taylor with ids but no strata covers .vcov_pair_taylor() no-strata branch", {
  set.seed(903)
  df <- data.frame(
    psu = rep(1:10, each = 8),
    y1 = rnorm(80),
    y2 = rnorm(80),
    wt = runif(80, 0.5, 2)
  )
  sc <- as_survey(df, ids = psu, weights = wt) # no strata
  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  test_result_invariants(result, "survey_corr")
  expect_true(is.finite(result$r[[1L]]))
})

test_that("get_corr() taylor with strata but no ids covers .vcov_pair_taylor() no-ids branch", {
  set.seed(904)
  df <- data.frame(
    strata = rep(c("A", "B"), each = 40),
    y1 = rnorm(80),
    y2 = rnorm(80),
    wt = runif(80, 0.5, 2)
  )
  sc <- as_survey(df, weights = wt, strata = strata) # no ids
  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  test_result_invariants(result, "survey_corr")
  expect_true(is.finite(result$r[[1L]]))
})

test_that("get_corr() taylor nest=FALSE covers raw_ids branch in .vcov_pair_taylor()", {
  set.seed(905)
  df <- make_survey_data(n = 80, n_psu = 10, n_strata = 2, seed = 905)
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = FALSE)
  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  test_result_invariants(result, "survey_corr")
  expect_true(is.finite(result$r[[1L]]))
})

# ---------------------------------------------------------------------------
# .build_cluster_matrices() unit tests
# ---------------------------------------------------------------------------

test_that(".build_cluster_matrices() returns n x 1 matrices for single-stage design [unit]", {
  df <- make_survey_data(n = 100, n_psu = 10, seed = 1)
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  test_invariants(sc)
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  expect_identical(dim(mats$clusters_mat), c(100L, 1L))
  expect_identical(dim(mats$strata_mat), c(100L, 1L))
  expect_identical(dim(mats$fpcs$sampsize), c(100L, 1L))
  expect_identical(dim(mats$fpcs$popsize), c(100L, 1L))
})

test_that(".build_cluster_matrices() returns n x 2 matrices for 2-stage design [unit]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  vars <- list(
    ids = c("psu", "ssu"),
    weights = "wt",
    strata = "strata",
    fpc = c("fpc", "fpc2"),
    nest = TRUE
  )
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  expect_identical(dim(mats$clusters_mat), c(200L, 2L))
  expect_identical(dim(mats$strata_mat), c(200L, 2L))
  expect_identical(dim(mats$fpcs$sampsize), c(200L, 2L))
  expect_identical(dim(mats$fpcs$popsize), c(200L, 2L))
})

test_that(".build_cluster_matrices() returns n x 3 matrices for 3-stage design [unit]", {
  df <- make_survey_data(
    n = 300,
    n_psu = 10,
    n_ssu = 5,
    n_unit = 3,
    seed = 1
  )
  vars <- list(
    ids = c("psu", "ssu", "unit"),
    weights = "wt",
    strata = "strata",
    fpc = NULL,
    nest = FALSE
  )
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  expect_identical(dim(mats$clusters_mat), c(300L, 3L))
  expect_null(mats$fpcs$popsize)
})

test_that(".build_cluster_matrices() assigns each row its own PSU when ids is NULL [unit]", {
  df <- make_survey_data(n = 50, seed = 1)
  vars <- list(
    ids = NULL,
    weights = "wt",
    strata = NULL,
    fpc = NULL,
    nest = FALSE
  )
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  expect_identical(mats$clusters_mat[, 1L], seq_len(50L))
})

test_that(".build_cluster_matrices() applies nest adjustment only at stage 1 [unit]", {
  # Construct data where PSU IDs are NOT globally unique across strata
  # (same numeric IDs 1-5 appear in both strata A and B).
  # Only nest = TRUE should disambiguate them.

  df <- data.frame(
    psu = rep(1:5, each = 10), # IDs 1-5 repeated across strata
    ssu = rep(1:2, 25),
    strata = rep(c("A", "B"), each = 25),
    wt = rep(1, 50)
  )
  vars_nest <- list(
    ids = c("psu", "ssu"),
    weights = "wt",
    strata = "strata",
    fpc = NULL,
    nest = TRUE
  )
  vars_no_nest <- list(
    ids = c("psu", "ssu"),
    weights = "wt",
    strata = "strata",
    fpc = NULL,
    nest = FALSE
  )
  mats_nest <- surveycore:::.build_cluster_matrices(df, vars_nest)
  mats_no_nest <- surveycore:::.build_cluster_matrices(df, vars_no_nest)
  # Stage 1 differs (nest interaction changes PSU IDs)
  expect_false(
    identical(mats_nest$clusters_mat[, 1L], mats_no_nest$clusters_mat[, 1L])
  )
  # nest = TRUE should produce more unique PSU IDs than nest = FALSE
  expect_gt(
    length(unique(mats_nest$clusters_mat[, 1L])),
    length(unique(mats_no_nest$clusters_mat[, 1L]))
  )
})

test_that(".build_cluster_matrices() fills Inf for stages beyond n_fpc [unit]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  vars <- list(
    ids = c("psu", "ssu"),
    weights = "wt",
    strata = "strata",
    fpc = "fpc",
    nest = FALSE # only stage-1 FPC
  )
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  expect_true(all(mats$fpcs$popsize[, 2L] == Inf))
})

test_that(".build_cluster_matrices() sampsize matches PSU/SSU counts [unit]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  vars <- list(
    ids = c("psu", "ssu"),
    weights = "wt",
    strata = "strata",
    fpc = NULL,
    nest = FALSE
  )
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  # Col 2: each row gets the number of unique SSUs in its PSU
  psu_col <- mats$clusters_mat[, 1L]
  ssu_col <- mats$clusters_mat[, 2L]
  expected_ssu_n <- tapply(ssu_col, psu_col, function(x) length(unique(x)))
  actual <- mats$fpcs$sampsize[, 2L]
  expect_identical(
    actual,
    as.integer(expected_ssu_n[as.character(psu_col)])
  )
})

test_that(".build_cluster_matrices() codes equal interaction() codes [unit]", {
  # Character strata in mixed case, factor PSU ids with unused levels in a
  # non-sorted order, double SSU ids, and PSU ids that repeat across strata.
  set.seed(11)
  n <- 120L
  df <- data.frame(
    strata = sample(c("b", "B", "a", "A", "c"), n, replace = TRUE),
    psu = factor(
      sample(c("p3", "p1", "p2"), n, replace = TRUE),
      levels = c("p3", "zz", "p1", "p2")
    ),
    ssu = sample(c(2.5, 10, 1), n, replace = TRUE)
  )
  old_codes <- function(...) as.integer(interaction(..., drop = TRUE))
  for (nest in c(TRUE, FALSE)) {
    vars <- list(ids = c("psu", "ssu"), strata = "strata", nest = nest)
    mats <- surveycore:::.build_cluster_matrices(df, vars)
    psu_old <- if (nest) old_codes(df$strata, df$psu) else old_codes(df$psu)
    ssu_old <- old_codes(psu_old, df$ssu)
    strata_old <- old_codes(df$strata)
    expect_identical(
      mats$clusters_mat,
      cbind(psu_old, ssu_old, deparse.level = 0)
    )
    expect_identical(
      mats$strata_mat,
      cbind(strata_old, psu_old, deparse.level = 0)
    )
    n_old <- cbind(
      as.integer(tapply(psu_old, strata_old, function(x) length(unique(x)))[
        as.character(strata_old)
      ]),
      as.integer(tapply(ssu_old, psu_old, function(x) length(unique(x)))[
        as.character(psu_old)
      ])
    )
    expect_identical(mats$fpcs$sampsize, n_old)
  }
})

test_that(".build_cluster_matrices() returns 0-row matrices on 0 rows [unit]", {
  df <- data.frame(psu = integer(0), strata = character(0))
  vars <- list(ids = "psu", strata = "strata", nest = TRUE)
  mats <- surveycore:::.build_cluster_matrices(df, vars)
  expect_identical(dim(mats$clusters_mat), c(0L, 1L))
  expect_identical(dim(mats$fpcs$sampsize), c(0L, 1L))
})

# ---------------------------------------------------------------------------
# Block 16: Multi-stage Taylor refactor — regression oracle + shape tests
# ---------------------------------------------------------------------------

test_that(
  paste(
    "get_means() on single-stage NHANES matches survey::svymean()",
    "[regression oracle]"
  ),
  {
    skip_if_not_installed("survey")
    d <- nhanes_2017[nhanes_2017$ridstatr == 2, ]
    sc <- as_survey(
      d,
      ids = sdmvpsu,
      weights = wtmec2yr,
      strata = sdmvstra,
      nest = TRUE
    )
    sv <- survey::svydesign(
      id = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = d,
      nest = TRUE
    )
    sc_result <- get_means(sc, bpxsy1, variance = "se")
    sv_result <- survey::svymean(~bpxsy1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["bpxsy1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    ".taylor_build_inputs() returns n x 1 matrices for",
    "current single-stage design [shape]"
  ),
  {
    df <- make_survey_data(n = 100, n_psu = 10, seed = 70)
    sc <- as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = fpc
    )
    inp <- surveycore:::.taylor_build_inputs(sc, "y1")
    expect_identical(ncol(inp$clusters), 1L)
    expect_identical(ncol(inp$stratas), 1L)
    expect_identical(ncol(inp$fpcs$sampsize), 1L)
  }
)

test_that(
  paste(
    ".taylor_build_inputs() returns n x 2 matrices for",
    "2-stage design without FPC [shape]"
  ),
  {
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 1
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    inp <- surveycore:::.taylor_build_inputs(sc, "y1")
    expect_identical(ncol(inp$clusters), 2L)
    expect_identical(ncol(inp$stratas), 2L)
    expect_identical(ncol(inp$fpcs$sampsize), 2L)
  }
)

test_that(
  paste(
    ".taylor_build_inputs() computes sampsize from full dataset",
    "before na.rm filtering [semantics]"
  ),
  {
    df <- make_survey_data(n = 100, n_psu = 10, seed = 71)
    # Add NAs to y1
    df$y1[1:10] <- NA_real_
    sc <- as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = fpc
    )
    inp_narm <- surveycore:::.taylor_build_inputs(
      sc,
      "y1",
      na.rm = TRUE
    )
    inp_full <- surveycore:::.taylor_build_inputs(
      sc,
      "y1",
      na.rm = FALSE
    )
    # After na.rm, we have fewer rows, but sampsize values should
    # reflect full-data PSU counts — matching survey package semantics.
    n_narm <- length(inp_narm$y)
    n_full <- length(inp_full$y)
    expect_lt(n_narm, n_full)
    # sampsize values in na.rm output should come from the full
    # dataset's PSU counts
    expect_true(
      all(
        unique(inp_narm$fpcs$sampsize[, 1L]) %in%
          unique(inp_full$fpcs$sampsize[, 1L])
      )
    )
  }
)

test_that(
  paste(
    "get_means() on 2-stage design (no FPC) matches",
    "survey::svymean() [multi-stage oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 72
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      strata = ~strata,
      weights = ~wt,
      data = df
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_totals() on 2-stage design (no FPC) matches",
    "survey::svytotal() [multi-stage oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 73
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      strata = ~strata,
      weights = ~wt,
      data = df
    )
    sc_result <- get_totals(sc, y1, variance = "se")
    sv_result <- survey::svytotal(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$total,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() on 2-stage design with NAs matches survey",
    "[multi-stage na.rm oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 74
    )
    # Introduce NAs
    df$y1[c(1, 50, 100, 200)] <- NA_real_
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      strata = ~strata,
      weights = ~wt,
      data = df
    )
    sc_result <- get_means(sc, y1, variance = "se", na.rm = TRUE)
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

# ---------------------------------------------------------------------------
# Block 17: Multi-stage analysis helpers — full oracle suite (PR 5)
# ---------------------------------------------------------------------------

test_that(
  paste(
    "get_means() matches survey::svymean() for 2-stage,",
    "FPC at stage 1 only [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    expect_warning(
      sc <- as_survey(
        df,
        ids = c(psu, ssu),
        weights = wt,
        strata = strata,
        fpc = fpc
      ),
      class = "surveycore_warning_fpc_partial_stages"
    )
    # survey pkg needs one FPC column per stage; use Inf for
    # stages without FPC (= infinite population, no correction)
    df$fpc2_inf <- Inf
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      fpc = ~ fpc + fpc2_inf,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() matches survey::svymean() for 2-stage,",
    "FPC at both stages [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata,
      fpc = c(fpc, fpc2)
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      fpc = ~ fpc + fpc2,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_freqs() matches survey::svymean() for 2-stage",
    "binary variable [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    # y3 is numeric 0/1; create a factor for freqs
    df$y3_fac <- factor(df$y3, levels = c(0L, 1L))
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_freqs(sc, y3_fac, variance = "se")
    sv_result <- survey::svymean(~y3_fac, sv, na.rm = TRUE)
    # Compare proportion for level "1" (row 2 in output)
    sc_p1 <- sc_result$pct[2L]
    sv_p1 <- coef(sv_result)[["y3_fac1"]]
    expect_equal(sc_p1, sv_p1, tolerance = 1e-10)
    sc_se1 <- sc_result$se[2L]
    sv_se1 <- as.numeric(survey::SE(sv_result))[2L]
    expect_equal(sc_se1, sv_se1, tolerance = 1e-8)
  }
)

test_that(
  paste(
    "get_totals() matches survey::svytotal() for 2-stage",
    "design, seed 42 [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_totals(sc, y1, variance = "se")
    sv_result <- survey::svytotal(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$total,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_corr() matches cov2cor(survey::svyvar()) for",
    "2-stage design [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_corr(sc, x = c(y1, y2), variance = "se")
    sv_var <- survey::svyvar(~ y1 + y2, sv, na.rm = TRUE)
    sv_cor_mat <- cov2cor(as.matrix(sv_var))
    expect_equal(
      sc_result$r[[1L]],
      sv_cor_mat["y1", "y2"],
      tolerance = 1e-10
    )
  }
)

test_that(
  paste(
    "get_quantiles() matches survey::svyquantile() for",
    "2-stage design [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_quantiles(sc, y1, probs = 0.5, variance = "se")
    sv_result <- survey::svyquantile(
      ~y1,
      sv,
      quantiles = 0.5,
      na.rm = TRUE
    )
    expect_equal(
      sc_result$estimate[[1L]],
      as.numeric(coef(sv_result)),
      tolerance = 1e-6
    )
  }
)

test_that(
  paste(
    "get_ratios() matches survey::svyratio() for",
    "2-stage design [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    # Ensure positive denominator
    df$y2_pos <- abs(df$y2) + 1
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_ratios(
      sc,
      numerator = y1,
      denominator = y2_pos,
      variance = "se"
    )
    sv_result <- survey::svyratio(~y1, ~y2_pos, sv, na.rm = TRUE)
    expect_equal(
      sc_result$ratio[[1L]],
      as.numeric(coef(sv_result)),
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se[[1L]],
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() matches survey::svymean() for 3-stage,",
    "no FPC [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 10,
      n_ssu = 5,
      n_unit = 3,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu, unit),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu + unit,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() matches survey::svymean() for 3-stage,",
    "FPC at stage 1 only [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 10,
      n_ssu = 5,
      n_unit = 3,
      seed = 42
    )
    expect_warning(
      sc <- as_survey(
        df,
        ids = c(psu, ssu, unit),
        weights = wt,
        strata = strata,
        fpc = fpc
      ),
      class = "surveycore_warning_fpc_partial_stages"
    )
    # survey pkg needs one FPC column per stage; use Inf for
    # stages without FPC (= infinite population, no correction)
    df$fpc2_inf <- Inf
    df$fpc3_inf <- Inf
    sv <- survey::svydesign(
      id = ~ psu + ssu + unit,
      weights = ~wt,
      strata = ~strata,
      fpc = ~ fpc + fpc2_inf + fpc3_inf,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() matches survey::svymean() for 3-stage,",
    "FPC at all stages [oracle]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 10,
      n_ssu = 5,
      n_unit = 3,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu, unit),
      weights = wt,
      strata = strata,
      fpc = c(fpc, fpc2, fpc3)
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu + unit,
      weights = ~wt,
      strata = ~strata,
      fpc = ~ fpc + fpc2 + fpc3,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

# ---------------------------------------------------------------------------
# Block 18: Multi-stage edge cases (PR 5)
# ---------------------------------------------------------------------------

test_that(
  paste(
    "get_means() 2-stage with nest = TRUE matches",
    "survey [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    # PSU IDs reused across strata
    set.seed(100)
    df <- data.frame(
      psu = rep(1:5, each = 20),
      ssu = rep(1:4, 25),
      strata = rep(c("A", "B"), each = 50),
      wt = runif(100, 1, 3),
      y1 = rnorm(100, 50, 10)
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata,
      nest = TRUE
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() 2-stage, single SSU per PSU matches",
    "survey [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    # Each PSU has exactly 1 SSU — lonely PSU at stage 2
    set.seed(101)
    n_psu <- 20L
    df <- data.frame(
      psu = rep(seq_len(n_psu), each = 5),
      ssu = rep(seq_len(n_psu), each = 5), # 1 SSU per PSU
      strata = rep(c("A", "B"), each = 50),
      wt = runif(100, 1, 3),
      y1 = rnorm(100, 50, 10)
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata,
      nest = TRUE
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() 2-stage with na.rm = TRUE, all-NA PSU",
    "matches survey [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 102
    )
    # Set all y1 values in first PSU to NA
    first_psu <- df$psu[[1L]]
    df$y1[df$psu == first_psu] <- NA_real_
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se", na.rm = TRUE)
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() 2-stage with domain estimation matches",
    "survey [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    skip_if_not_installed("surveytidy")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 103
    )
    df$domain <- ifelse(
      df$strata %in% unique(df$strata)[1:3],
      1L,
      0L
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sc_dom <- surveytidy::filter(sc, domain == 1L)
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc_dom, y1, variance = "se")
    sv_result <- survey::svymean(
      ~y1,
      subset(sv, domain == 1L),
      na.rm = TRUE
    )
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() 2-stage domain + na.rm = TRUE",
    "matches survey [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    skip_if_not_installed("surveytidy")
    df <- make_survey_data(
      n = 300,
      n_psu = 30,
      n_ssu = 5,
      seed = 104
    )
    df$domain <- ifelse(
      df$strata %in% unique(df$strata)[1:3],
      1L,
      0L
    )
    df$y1[c(1, 50, 100)] <- NA_real_
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sc_dom <- surveytidy::filter(sc, domain == 1L)
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(
      sc_dom,
      y1,
      variance = "se",
      na.rm = TRUE
    )
    sv_result <- survey::svymean(
      ~y1,
      subset(sv, domain == 1L),
      na.rm = TRUE
    )
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

test_that(
  paste(
    "get_means() 2-stage grouped estimate matches",
    "survey::svyby() [edge case]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(
      n = 500,
      n_psu = 50,
      n_ssu = 10,
      seed = 42
    )
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata
    )
    sv <- survey::svydesign(
      id = ~ psu + ssu,
      weights = ~wt,
      strata = ~strata,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, group = strata, variance = "se")
    sv_result <- survey::svyby(
      ~y1,
      ~strata,
      sv,
      survey::svymean,
      na.rm = TRUE
    )
    # Compare each stratum
    for (st in unique(df$strata)) {
      sc_row <- sc_result[sc_result$strata == st, ]
      sv_row <- sv_result[sv_result$strata == st, ]
      expect_equal(
        sc_row$mean,
        sv_row$y1,
        tolerance = 1e-10
      )
      expect_equal(
        sc_row$se,
        sv_row$se,
        tolerance = 1e-8
      )
    }
  }
)

test_that(
  paste(
    "get_means() single-stage output unchanged after",
    "analysis helper refactor [regression]"
  ),
  {
    skip_if_not_installed("survey")
    df <- make_survey_data(n = 500, seed = 1)
    sc <- as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = fpc
    )
    sv <- survey::svydesign(
      id = ~psu,
      weights = ~wt,
      strata = ~strata,
      fpc = ~fpc,
      data = df,
      nest = TRUE
    )
    sc_result <- get_means(sc, y1, variance = "se")
    sv_result <- survey::svymean(~y1, sv, na.rm = TRUE)
    expect_equal(
      sc_result$mean,
      coef(sv_result)[["y1"]],
      tolerance = 1e-10
    )
    expect_equal(
      sc_result$se,
      as.numeric(survey::SE(sv_result)),
      tolerance = 1e-8
    )
  }
)

# ── Issue #271: filtered Taylor design CI and confint() against survey ────────
#
# The domain drops stratum_5 entirely and cuts across the PSUs of the other
# four strata. Both sides are built from the same frame, ids, strata and
# weights; survey restricts with subset(), surveycore with the domain column.
# survey's confint() methods default to df = Inf, the df surveycore's CI
# columns and stored .survey_result df use.

make_filtered_oracle_271 <- function() {
  df <- make_survey_data(n = 200L, n_psu = 20L, n_strata = 5L, seed = 271L)
  df$dom <- df$strata != "stratum_5" & seq_len(nrow(df)) %% 3L != 0L
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  sc@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  list(sc = sc, sv = subset(sv, dom))
}

test_that("get_means() CI columns on a filtered Taylor design match survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_means(o$sc, y1, variance = c("se", "ci"))
  sv_result <- survey::svymean(~y1, o$sv)
  sv_ci <- confint(sv_result)
  expect_equal(sc_result$mean, coef(sv_result)[["y1"]], tolerance = 1e-10)
  expect_equal(
    sc_result$se,
    as.numeric(survey::SE(sv_result)),
    tolerance = 1e-8
  )
  expect_equal(sc_result$ci_low, sv_ci[1, 1], tolerance = 1e-6)
  expect_equal(sc_result$ci_high, sv_ci[1, 2], tolerance = 1e-6)
})

test_that("confint() on a filtered get_means() result matches survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_means(o$sc, y1, variance = "se")
  sv_result <- survey::svymean(~y1, o$sv)
  expect_equal(
    unname(confint(sc_result)),
    unname(confint(sv_result)),
    tolerance = 1e-6
  )
})

test_that("get_totals() CI columns on a filtered Taylor design match survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_totals(o$sc, y1, variance = c("se", "ci"))
  sv_result <- survey::svytotal(~y1, o$sv)
  sv_ci <- confint(sv_result)
  expect_equal(sc_result$total, coef(sv_result)[["y1"]], tolerance = 1e-10)
  expect_equal(
    sc_result$se,
    as.numeric(survey::SE(sv_result)),
    tolerance = 1e-8
  )
  expect_equal(sc_result$ci_low, sv_ci[1, 1], tolerance = 1e-6)
  expect_equal(sc_result$ci_high, sv_ci[1, 2], tolerance = 1e-6)
})

test_that("confint() on a filtered get_totals() result matches survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_totals(o$sc, y1, variance = "se")
  sv_result <- survey::svytotal(~y1, o$sv)
  expect_equal(
    unname(confint(sc_result)),
    unname(confint(sv_result)),
    tolerance = 1e-6
  )
})

test_that("get_ratios() CI columns on a filtered Taylor design match survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_ratios(o$sc, y1, y2, variance = c("se", "ci"))
  sv_result <- survey::svyratio(~y1, ~y2, o$sv)
  sv_ci <- confint(sv_result)
  expect_equal(
    sc_result$ratio,
    as.numeric(coef(sv_result)),
    tolerance = 1e-10
  )
  expect_equal(
    sc_result$se,
    as.numeric(survey::SE(sv_result)),
    tolerance = 1e-8
  )
  expect_equal(sc_result$ci_low, sv_ci[1, 1], tolerance = 1e-6)
  expect_equal(sc_result$ci_high, sv_ci[1, 2], tolerance = 1e-6)
})

test_that("confint() on a filtered get_ratios() result matches survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_ratios(o$sc, y1, y2, variance = "se")
  sv_result <- survey::svyratio(~y1, ~y2, o$sv)
  expect_equal(
    unname(confint(sc_result)),
    unname(confint(sv_result)),
    tolerance = 1e-6
  )
})

test_that("get_freqs() CI columns on a filtered Taylor design match survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_freqs(o$sc, group, variance = c("se", "ci"))
  sv_result <- survey::svymean(~group, o$sv)
  sv_ci <- confint(sv_result)
  expect_identical(as.character(sc_result$group), c("A", "B", "C"))
  expect_equal(sc_result$pct, as.numeric(coef(sv_result)), tolerance = 1e-10)
  expect_equal(
    sc_result$se,
    as.numeric(survey::SE(sv_result)),
    tolerance = 1e-8
  )
  expect_equal(sc_result$ci_low, unname(sv_ci[, 1]), tolerance = 1e-6)
  expect_equal(sc_result$ci_high, unname(sv_ci[, 2]), tolerance = 1e-6)
})

test_that("confint() on a filtered get_freqs() result matches survey [numerical]", {
  skip_if_not_installed("survey")
  o <- make_filtered_oracle_271()
  sc_result <- get_freqs(o$sc, group, variance = "se")
  sv_result <- survey::svymean(~group, o$sv)
  expect_equal(
    unname(confint(sc_result)),
    unname(confint(sv_result)),
    tolerance = 1e-6
  )
})

test_that("na_weights = 'warn' matches svydesign(na_weights = 'warn')", {
  # Issue #413. Each side drops the rows with a missing weight itself: survey
  # gets the full frame and its own na_weights argument.
  skip_if_not_installed("survey")
  d <- make_survey_data(seed = 1)
  d$wt[3:5] <- c(NA_real_, NaN, NA_real_)

  expect_warning(
    sc <- as_survey(
      d,
      ids = psu,
      strata = strata,
      weights = wt,
      nest = TRUE,
      na_weights = "warn"
    ),
    class = "surveycore_warning_na_weights_dropped"
  )
  expect_warning(
    sv <- survey::svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      nest = TRUE,
      data = d,
      na_weights = "warn"
    ),
    "missing values in weights; records will be dropped"
  )

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv)
  expect_identical(sc_mean$n, 497L)
  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  sc_total <- get_totals(sc, y1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y1, sv)
  expect_equal(sc_total$total, coef(sv_total)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Weights derived from fpc (issue #447)
# ---------------------------------------------------------------------------
# With fpc and no weights, survey::svydesign() derives the weight from fpc.
# Neither side here is handed a weight: each derives its own from fpc.

# A two-stage stratified frame: 3 strata of 12-30 PSUs with 4-6 sampled, and
# 3-5 SSUs sampled out of 8-20 in each PSU, so the weights vary by PSU.
.fpc_two_stage_frame <- function(seed) {
  set.seed(seed)
  n_psu <- c(4L, 5L, 6L)
  pop_psu <- c(12L, 20L, 30L)
  rows <- lapply(seq_along(n_psu), function(h) {
    psu_rows <- lapply(seq_len(n_psu[[h]]), function(i) {
      n_ssu <- sample(3:5, 1L)
      data.frame(
        strata = h,
        psu = i,
        ssu = seq_len(n_ssu),
        fpc1 = pop_psu[[h]],
        fpc2 = sample(8:20, 1L),
        y = rnorm(n_ssu, mean = 10 * h),
        g = sample(c("a", "b"), n_ssu, replace = TRUE)
      )
    })
    do.call(rbind, psu_rows)
  })
  do.call(rbind, rows)
}

.expect_fpc_oracle <- function(sc, sv) {
  sc_mean <- get_means(sc, y, variance = c("se", "ci"), min_cell_n = 0L)
  sv_mean <- survey::svymean(~y, sv)
  expect_equal(sc_mean$mean, coef(sv_mean)[["y"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  sc_total <- get_totals(sc, y, variance = c("se", "ci"), min_cell_n = 0L)
  sv_total <- survey::svytotal(~y, sv)
  expect_equal(sc_total$total, coef(sv_total)[["y"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
}

test_that("fpc-only SRS, population size, matches survey [oracle]", {
  skip_if_not_installed("survey")
  df <- data.frame(y = c(1, 4, 2, 8, 5, 7), pop = 60L)
  expect_warning(
    sc <- as_survey(df, fpc = pop),
    class = "surveycore_warning_weights_from_fpc"
  )
  sv <- survey::svydesign(ids = ~1, fpc = ~pop, data = df)
  .expect_fpc_oracle(sc, sv)
  # The issue's figure: the total is 270, not the sample total 27
  expect_equal(get_totals(sc, y, min_cell_n = 0L)$total, 270)
})

test_that("fpc-only SRS, fraction, matches survey [oracle]", {
  skip_if_not_installed("survey")
  set.seed(447)
  df <- data.frame(y = rnorm(40), frac = 0.2)
  expect_warning(
    sc <- as_survey(df, fpc = frac),
    class = "surveycore_warning_weights_from_fpc"
  )
  sv <- survey::svydesign(ids = ~1, fpc = ~frac, data = df)
  .expect_fpc_oracle(sc, sv)
})

test_that("fpc-only stratified design matches survey [oracle]", {
  skip_if_not_installed("survey")
  df <- data.frame(
    y = c(1, 4, 2, 8, 5, 7),
    st = rep(c("a", "b"), each = 3),
    popst = rep(c(30L, 90L), each = 3)
  )
  expect_warning(
    sc <- as_survey(df, strata = st, fpc = popst),
    class = "surveycore_warning_weights_from_fpc"
  )
  sv <- survey::svydesign(ids = ~1, strata = ~st, fpc = ~popst, data = df)
  .expect_fpc_oracle(sc, sv)
  # The issue's figures: mean 5.583 and total 670, not 4.5 and 27
  expect_equal(get_means(sc, y, min_cell_n = 0L)$mean, 67 / 12)
  expect_equal(get_totals(sc, y, min_cell_n = 0L)$total, 670)
})

test_that("fpc-only two-stage design matches survey [oracle]", {
  skip_if_not_installed("survey")
  df <- .fpc_two_stage_frame(seed = 4471L)
  expect_warning(
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      strata = strata,
      fpc = c(fpc1, fpc2),
      nest = TRUE
    ),
    class = "surveycore_warning_weights_from_fpc"
  )
  sv <- survey::svydesign(
    ids = ~ psu + ssu,
    strata = ~strata,
    fpc = ~ fpc1 + fpc2,
    data = df,
    nest = TRUE
  )
  expect_equal(
    sc@data[["..surveycore_wt.."]],
    as.numeric(weights(sv)),
    tolerance = 1e-10
  )
  .expect_fpc_oracle(sc, sv)
})

test_that("fpc-only two-stage design matches svyby() by group [oracle]", {
  skip_if_not_installed("survey")
  df <- .fpc_two_stage_frame(seed = 4472L)
  expect_warning(
    sc <- as_survey(
      df,
      ids = c(psu, ssu),
      strata = strata,
      fpc = c(fpc1, fpc2),
      nest = TRUE
    ),
    class = "surveycore_warning_weights_from_fpc"
  )
  sv <- survey::svydesign(
    ids = ~ psu + ssu,
    strata = ~strata,
    fpc = ~ fpc1 + fpc2,
    data = df,
    nest = TRUE
  )
  sc_mean <- get_means(
    sc,
    y,
    group = g,
    variance = c("se", "ci"),
    min_cell_n = 0L
  )
  sv_mean <- survey::svyby(~y, ~g, sv, survey::svymean)
  sc_mean <- sc_mean[order(sc_mean$g), ]
  expect_identical(as.character(sc_mean$g), c("a", "b"))
  expect_equal(sc_mean$mean, unname(coef(sv_mean)), tolerance = 1e-10)
  expect_equal(sc_mean$se, unname(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, unname(confint(sv_mean)[, 1]), tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, unname(confint(sv_mean)[, 2]), tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# .vcov_pair_taylor(): the PSU-total route against the n-length route
#
# The fast route sums the pair rows' influence to one total per stage-1 PSU
# before .svy_onestage(). .pair_full_sigma() is the route it replaces,
# written out: n-length influence (0 outside the pair domain) into
# .svy_recvar(). Both must give the same 3 x 3 meta-vcov.
# ---------------------------------------------------------------------------

.pair_full_sigma <- function(design, x_col, y_col, domain, na_rm = TRUE) {
  data <- design@data
  w <- data[[design@variables$weights]]
  x <- data[[x_col]]
  y <- data[[y_col]]
  mask <- if (na_rm) domain * as.numeric(!is.na(x) & !is.na(y)) else domain
  w_d <- sum(w * mask)
  x0 <- ifelse(mask > 0, x, 0)
  y0 <- ifelse(mask > 0, y, 0)
  cx <- mask * (x0 - sum(w * mask * x0) / w_d)
  cy <- mask * (y0 - sum(w * mask * y0) / w_d)
  a <- sum(w * cx^2) / w_d
  b <- sum(w * cx * cy) / w_d
  cc <- sum(w * cy^2) / w_d
  infl <- cbind(
    a = w * mask * (cx^2 - a) / w_d,
    b = w * mask * (cx * cy - b) / w_d,
    c = w * mask * (cy^2 - cc) / w_d
  )
  mats <- surveycore:::.build_cluster_matrices(data, design@variables)
  surveycore:::.svy_recvar(
    infl,
    mats$clusters_mat,
    mats$strata_mat,
    mats$fpcs,
    lonely.psu = getOption("survey.lonely.psu", "remove")
  )
}

.pair_fast_sigma <- function(design, x_col, y_col, domain) {
  mats <- surveycore:::.build_cluster_matrices(design@data, design@variables)
  surveycore:::.vcov_pair_taylor(
    design,
    x_col,
    y_col,
    domain,
    na.rm = TRUE,
    mats = mats
  )$sigma
}

# 400 rows, 8 strata; stratum 1 holds one PSU and y1 has 5 NA values. Sets
# lonely.psu to "remove" for the calling block, since stratum 1 needs a rule.
.pair_route_frame <- function() {
  withr::local_options(
    list(survey.lonely.psu = "remove"),
    .local_envir = parent.frame()
  )
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 8L, seed = 401L)
  s1 <- df$strata == sort(unique(df$strata))[[1L]]
  df$psu[s1] <- df$psu[s1][[1L]]
  df$y1[c(7L, 70L, 170L, 270L, 370L)] <- NA
  df$grp <- rep(c("a", "b", "c", "d"), length.out = nrow(df))
  df
}

test_that(".vcov_pair_taylor() PSU route equals the row route per lonely.psu", {
  df <- .pair_route_frame()
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  all_rows <- rep(1, nrow(df))
  dom_a <- as.numeric(df$grp == "a")
  # The routes sum in a different order, so macOS differs in the last bit.
  for (lp in c("remove", "adjust", "certainty", "average")) {
    withr::local_options(survey.lonely.psu = lp)
    for (dom in list(all_rows, dom_a)) {
      expect_equal(
        .pair_fast_sigma(sc, "y1", "y2", dom),
        .pair_full_sigma(sc, "y1", "y2", dom),
        label = lp,
        tolerance = 1e-10
      )
    }
  }
})

test_that(".vcov_pair_taylor() PSU route keeps the lonely.psu = 'fail' error", {
  df <- .pair_route_frame()
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    .pair_fast_sigma(sc, "y1", "y2", rep(1, nrow(df))),
    class = "surveycore_error_lonely_psu"
  )
})

test_that(".vcov_pair_taylor() PSU totals equal the row route with an FPC", {
  df <- .pair_route_frame()
  sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  dom <- as.numeric(df$grp == "b")
  expect_equal(
    .pair_fast_sigma(sc, "y2", "y3", dom),
    .pair_full_sigma(sc, "y2", "y3", dom),
    tolerance = 1e-10
  )
})

test_that(".vcov_pair_taylor() PSU route equals rows with no ids or strata", {
  df <- .pair_route_frame()
  dom <- as.numeric(df$grp != "d")
  designs <- list(
    ids_only = as_survey(df, ids = psu, weights = wt),
    strata_only = as_survey(df, weights = wt, strata = strata),
    weights_only = as_survey(df, weights = wt)
  )
  for (nm in names(designs)) {
    expect_equal(
      .pair_fast_sigma(designs[[nm]], "y1", "y3", dom),
      .pair_full_sigma(designs[[nm]], "y1", "y3", dom),
      label = nm,
      tolerance = 1e-10
    )
  }
})

test_that(".vcov_pair_taylor() PSU route names the meta-vcov a, b, c", {
  df <- .pair_route_frame()
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  sigma <- .pair_fast_sigma(sc, "y1", "y2", rep(1, nrow(df)))
  expect_identical(dimnames(sigma), list(c("a", "b", "c"), c("a", "b", "c")))
})

test_that(".pair_psu_frame() refuses a PSU code found in two strata", {
  # The constructors refuse such a design (surveycore_error_psu_multi_strata),
  # so the input is built by hand.
  mats <- list(
    clusters_mat = matrix(c(1L, 1L, 2L, 2L), ncol = 1L),
    strata_mat = matrix(c(1L, 2L, 2L, 2L), ncol = 1L),
    fpcs = list(sampsize = matrix(c(1, 2, 2, 2), ncol = 1L), popsize = NULL)
  )
  expect_null(surveycore:::.pair_psu_frame(mats))
})

test_that(".pair_psu_frame() refuses a later stage with a population size", {
  df <- make_survey_data(n = 200L, n_psu = 20L, n_ssu = 5L, seed = 402L)
  sc <- as_survey(
    df,
    ids = c(psu, ssu),
    weights = wt,
    strata = strata,
    fpc = c(fpc, fpc2),
    nest = TRUE
  )
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  expect_null(surveycore:::.pair_psu_frame(mats))
  # The row route then runs, and its result is today's
  dom <- rep(1, nrow(df))
  expect_identical(
    .pair_fast_sigma(sc, "y1", "y2", dom),
    .pair_full_sigma(sc, "y1", "y2", dom)
  )
})

test_that(".pair_psu_frame() takes stage 1 of a multistage design", {
  df <- make_survey_data(n = 200L, n_psu = 20L, n_ssu = 5L, seed = 403L)
  sc <- as_survey(df, ids = c(psu, ssu), weights = wt, strata = strata)
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  expect_false(is.null(surveycore:::.pair_psu_frame(mats)))
  dom <- rep(1, nrow(df))
  expect_equal(
    .pair_fast_sigma(sc, "y1", "y2", dom),
    .pair_full_sigma(sc, "y1", "y2", dom),
    tolerance = 1e-10
  )
})

test_that(".pair_psu_frame() refuses an NA popsize or one varying by stratum", {
  mats <- list(
    clusters_mat = matrix(c(1L, 1L, 2L, 2L), ncol = 1L),
    strata_mat = matrix(c(1L, 1L, 1L, 1L), ncol = 1L),
    fpcs = list(
      sampsize = matrix(2, 4L, 1L),
      popsize = matrix(c(10, 12, 10, 10), ncol = 1L)
    )
  )
  expect_null(surveycore:::.pair_psu_frame(mats))
  # Constant within each PSU, different between the two PSUs of stratum 1
  mats$fpcs$popsize <- matrix(c(10, 10, 12, 12), ncol = 1L)
  expect_null(surveycore:::.pair_psu_frame(mats))
  mats$fpcs$popsize <- matrix(c(10, 10, NA, NA), ncol = 1L)
  expect_null(surveycore:::.pair_psu_frame(mats))
  mats$fpcs$popsize <- matrix(10, 4L, 1L)
  frame <- surveycore:::.pair_psu_frame(mats)
  expect_identical(frame$popsize, c(10, 10))
  expect_identical(frame$strata, c(1L, 1L))
  expect_identical(frame$n_psu, 2L)
})

test_that(".vcov_pair_taylor() keeps the row route for a non-finite value", {
  df <- .pair_route_frame()
  df$y2[[11L]] <- Inf
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  dom <- rep(1, nrow(df))
  expect_identical(
    .pair_fast_sigma(sc, "y1", "y2", dom),
    .pair_full_sigma(sc, "y1", "y2", dom)
  )
})

test_that(".vcov_pair_taylor() keeps the row route for NA with na.rm = FALSE", {
  df <- .pair_route_frame()
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  out <- surveycore:::.vcov_pair_taylor(
    sc,
    "y1",
    "y2",
    rep(1, nrow(df)),
    na.rm = FALSE,
    mats = mats
  )
  # y1 holds NA, so Var(X) and Cov(X, Y) are NA; Var(Y) is not
  expect_identical(c(out$a, out$b), rep(NA_real_, 2L))
  expect_true(is.finite(out$c))
  expect_identical(
    out$sigma,
    .pair_full_sigma(sc, "y1", "y2", rep(1, nrow(df)), na_rm = FALSE)
  )
  expect_identical(out$n, nrow(df))
})

test_that(".vcov_pair_taylor() returns NA for an empty or all-NA pair domain", {
  df <- .pair_route_frame()
  df$y3 <- NA_real_
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  all_na <- surveycore:::.vcov_pair_taylor(
    sc,
    "y1",
    "y3",
    rep(1, nrow(df)),
    na.rm = TRUE,
    mats = mats
  )
  empty <- surveycore:::.vcov_pair_taylor(
    sc,
    "y1",
    "y2",
    rep(0, nrow(df)),
    na.rm = TRUE,
    mats = mats
  )
  for (out in list(all_na, empty)) {
    expect_identical(out$n, 0L)
    expect_identical(c(out$a, out$b, out$c), rep(NA_real_, 3L))
    expect_identical(out$sigma, matrix(NA_real_, 3L, 3L))
  }
})

test_that(".vcov_pair_taylor() gives a PSU with no pair row a zero total", {
  # Every row of one PSU is outside the domain, so the PSU enters the
  # variance with a zero total, as it does on the row route.
  df <- .pair_route_frame()
  dom <- as.numeric(df$psu != df$psu[[200L]])
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_equal(
    .pair_fast_sigma(sc, "y1", "y2", dom),
    .pair_full_sigma(sc, "y1", "y2", dom),
    tolerance = 1e-10
  )
})

test_that(".vcov_pair_taylor() keeps the row route, FPC varying in a stratum", {
  # For such an FPC .svy_onestage() pairs per-PSU scales in row order with
  # PSU totals in code order, so its result depends on the row order. The
  # PSU-total route would pair them in code order and give another number;
  # the row route keeps today's.
  df <- make_survey_data(seed = 7L)
  n_psu <- tapply(df$psu, df$strata, function(v) length(unique(v)))
  df$pop <- (n_psu * 4)[as.character(df$strata)] +
    (as.integer(factor(df$psu)) %% 3L) * 5
  set.seed(3L)
  df <- df[sample(nrow(df)), ]
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = wt,
    fpc = pop,
    nest = TRUE
  )
  mats <- surveycore:::.build_cluster_matrices(sc@data, sc@variables)
  expect_null(surveycore:::.pair_psu_frame(mats))
  dom <- rep(1, nrow(df))
  expect_identical(
    .pair_fast_sigma(sc, "y1", "y2", dom),
    .pair_full_sigma(sc, "y1", "y2", dom)
  )
})
