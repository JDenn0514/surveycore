# test-variance-replicate.R
# Tests for the replicate-weight variance engine: .svy_rep_var(),
# .replicate_estimate(), .replicate_mean(), .replicate_total().
#
# Numerical tolerance: 1e-10 for point estimates, 1e-8 for SE/variance.
# Oracle tests skip if the 'survey' package is not installed.

# ---------------------------------------------------------------------------
# Block 10: Replicate weight variance — numerical comparison
# ---------------------------------------------------------------------------

test_that("get_means() replicate SE matches survey::svymean() — BRR design", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 7
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE
  )
  test_invariants(sc)

  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "BRR",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1 / length(repwt_cols), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() replicate SE matches survey::svytotal() — BRR design", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 7
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "BRR",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1 / length(repwt_cols), tolerance = 1e-8)

  sc_total <- get_totals(sc, y1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y1, sv, na.rm = TRUE)

  expect_equal(sc_total$total, coef(sv_total)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

test_that("get_means() replicate SE matches survey::svymean() — JK1 design", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK1",
    mse = TRUE
  )

  # survey has no JK1 default: with combined weights it guesses (R-1)/R and
  # says so. Match the fragment, not the full text, which carries "(n-1)/n"
  # and reads as a regular-expression group; and not "JK1" alone, which also
  # matches the "rho not relevant to JK1 design" branch on four other types.
  jk1_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JK1",
      mse = TRUE,
      data = d
    )
  )
  expect_length(jk1_warnings, 1L)
  expect_match(
    jk1_warnings,
    "guessing n=number of replicates",
    fixed = TRUE
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, (n_rep - 1) / n_rep, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() replicate SE matches survey::svymean() — JK2 design", {
  skip_if_not_installed("survey")

  # survey::svrepdesign() fixes scale = 1 and rscales = rep(1, R) for JK2 and
  # warns that it ignores both arguments. The constructor left scale at the
  # delete-one factor (R-1)/R, so every JK2 design built without an explicit
  # scale reported a standard error low by sqrt((R-1)/R) (issue #242).
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK2",
    mse = TRUE
  )
  expect_equal(sc@variables$scale, 1, tolerance = 1e-8)

  # survey warns for JK2 unconditionally, even when the caller supplies
  # neither scale nor rscales, so the block asserts the warning instead of
  # hiding it.
  jk2_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JK2",
      mse = TRUE,
      data = d
    )
  )
  expect_length(jk2_warnings, 1L)
  expect_match(
    jk2_warnings,
    "with type JK2 scale= and rscales= are not needed",
    fixed = TRUE
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() agrees between the two JK2 constructors", {
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc_rep <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK2"
  )
  sc_np <- as_survey_nonprob(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK2",
    rscales = rep(1, length(repwt_cols))
  )

  m_rep <- get_means(sc_rep, y1, variance = "se")
  m_np <- get_means(sc_np, y1, variance = "se")

  expect_equal(m_rep$mean, m_np$mean, tolerance = 1e-10)
  expect_equal(m_rep$se, m_np$se, tolerance = 1e-8)
})

test_that("get_means() replicate: mse=FALSE matches survey with mse=FALSE", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 22
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "BRR",
      mse = FALSE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1 / length(repwt_cols), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() and get_totals() work for survey_replicate (return structure)", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    design = "replicate",
    type = "brr",
    seed = 3
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR"
  )

  m <- get_means(sc, y1, variance = "se")
  test_result_invariants(m, "survey_means")
  expect_identical(names(meta(m)$x), "y1")
  expect_true(is.finite(m$mean[[1L]]))
  expect_gte(m$se[[1L]], 0)

  t <- get_totals(sc, y1, variance = "se")
  test_result_invariants(t, "survey_totals")
  expect_true(is.finite(t$total[[1L]]))
  expect_gte(t$se[[1L]], 0)
})

test_that("get_means() BRR scale formula 1/n_rep is correct for n_rep != 4", {
  # Verifies that scale = 1/n_rep (not 1/4) is the correct BRR formula.
  # With n_psu = 20, n_rep = 10 (half-samples from 20 PSUs).
  # If 1/n_rep is correct, surveycore and survey::svrepdesign agree at 1e-8.
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 99
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols) # should be 10 (n_psu / 2)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE
  )
  # survey hardcodes scale = 1/R for BRR internally; the scale= argument is
  # ignored. Both packages independently compute (1/n_rep) * sum((theta_r - theta)^2).
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "BRR",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1 / n_rep, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})


# ---------------------------------------------------------------------------
# Block 11: successive-difference and ACS scale factor oracle tests
# ---------------------------------------------------------------------------

test_that("as_survey_replicate() stores scale = 4/n_rep for successive-difference", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    design = "replicate",
    type = "brr",
    seed = 200
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "successive-difference"
  )

  expect_equal(sc@variables$scale, 4 / n_rep, tolerance = 1e-8)
})

test_that("as_survey_replicate() stores scale = 4/n_rep for ACS", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    design = "replicate",
    type = "brr",
    seed = 201
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "ACS"
  )

  expect_equal(sc@variables$scale, 4 / n_rep, tolerance = 1e-8)
})

test_that("get_means() successive-difference SE matches survey::svymean()", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 300
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "successive-difference",
    mse = TRUE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "successive-difference",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 4 / length(repwt_cols), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() successive-difference SE matches survey::svytotal()", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 301
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "successive-difference",
    mse = TRUE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "successive-difference",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 4 / length(repwt_cols), tolerance = 1e-8)

  sc_total <- get_totals(sc, y1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y1, sv, na.rm = TRUE)

  expect_equal(sc_total$total, coef(sv_total)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

test_that("get_means() ACS SE matches survey::svymean()", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 302
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "ACS",
    mse = TRUE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "ACS",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 4 / length(repwt_cols), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() ACS SE matches survey::svytotal()", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 303
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "ACS",
    mse = TRUE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "ACS",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 4 / length(repwt_cols), tolerance = 1e-8)

  sc_total <- get_totals(sc, y1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y1, sv, na.rm = TRUE)

  expect_equal(sc_total$total, coef(sv_total)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 12: na.rm = FALSE paths
# ---------------------------------------------------------------------------

test_that("get_means() na.rm = FALSE on replicate design covers .replicate_mean FALSE path", {
  df <- make_survey_data(
    n = 50L,
    n_psu = 10L,
    design = "replicate",
    type = "brr",
    seed = 200L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR"
  )
  # na.rm = FALSE on NA-free data exercises the else branch and returns a valid estimate
  result <- get_means(sc, y1, variance = "se", na.rm = FALSE)
  expect_true(is.finite(result$mean[[1L]]))
  expect_true(is.finite(result$se[[1L]]))
})

test_that("get_totals() na.rm = FALSE on replicate design covers .replicate_total FALSE path", {
  df <- make_survey_data(
    n = 50L,
    n_psu = 10L,
    design = "replicate",
    type = "brr",
    seed = 201L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR"
  )
  # na.rm = FALSE on NA-free data exercises the else branch and returns a valid estimate
  result <- get_totals(sc, y1, variance = "se", na.rm = FALSE)
  expect_true(is.finite(result$total[[1L]]))
  expect_true(is.finite(result$se[[1L]]))
})


# ---------------------------------------------------------------------------
# Block 16: .svy_rep_var() with NA replicates (lines 317–323)
# ---------------------------------------------------------------------------

test_that(".svy_rep_var() skips NA replicates and returns finite variance [direct]", {
  thetas <- c(1.2, 1.3, NA_real_, 1.1, 1.4)
  rscales <- rep(1L, 5L)
  v <- surveycore:::.svy_rep_var(
    thetas,
    scale = 0.2,
    rscales = rscales,
    mse = TRUE,
    coef = 1.25
  )
  expect_true(is.finite(v))
  expect_gte(v, 0)
})

test_that(".svy_rep_var() errors when all replicates are NA [direct]", {
  thetas <- rep(NA_real_, 5L)
  rscales <- rep(1L, 5L)
  expect_error(
    surveycore:::.svy_rep_var(
      thetas,
      scale = 0.2,
      rscales = rscales,
      mse = TRUE,
      coef = 1.25
    ),
    class = "surveycore_error_all_replicates_na"
  )
})

# ---------------------------------------------------------------------------
# Block 22: Direct .replicate_mean() and .replicate_total() calls
# ---------------------------------------------------------------------------

test_that(".replicate_mean() returns finite mean and se for BRR design", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 50
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  result <- surveycore:::.replicate_mean(sc, "y1")
  expect_true(is.finite(result$mean))
  expect_true(is.finite(result$se))
  expect_gte(result$se, 0)
  expect_true(is.finite(result$var))
})

test_that(".replicate_mean() na.rm = FALSE errors when all replicates produce NA", {
  d <- make_survey_data(
    n = 60,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 51
  )
  d$y1[[1L]] <- NA_real_
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  expect_error(
    surveycore:::.replicate_mean(sc, "y1", na.rm = FALSE),
    class = "surveycore_error_all_replicates_na"
  )
})

test_that(".replicate_total() returns finite total and se for BRR design", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 52
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  result <- surveycore:::.replicate_total(sc, "y1")
  expect_true(is.finite(result$total))
  expect_true(is.finite(result$se))
  expect_gte(result$se, 0)
})

test_that(".replicate_total() na.rm = FALSE errors when all replicates produce NA", {
  d <- make_survey_data(
    n = 60,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 53
  )
  d$y1[[2L]] <- NA_real_
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  expect_error(
    surveycore:::.replicate_total(sc, "y1", na.rm = FALSE),
    class = "surveycore_error_all_replicates_na"
  )
})

# ---------------------------------------------------------------------------
# Block 23: get_corr() with replicate design — covers .vcov_pair_replicate()
# ---------------------------------------------------------------------------

test_that("get_corr() works for survey_replicate (BRR) design", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 54
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  result <- get_corr(sc, x = c(y1, y2), variance = "se")
  test_result_invariants(result, "survey_corr")
  expect_identical(as.character(result$var1[[1L]]), "y1")
  expect_identical(as.character(result$var2[[1L]]), "y2")
  expect_true(is.finite(result$r[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_corr() replicate returns NA for domain with fewer than 2 paired obs", {
  d <- make_survey_data(
    n = 60,
    n_psu = 10,
    n_strata = 2,
    design = "replicate",
    type = "brr",
    seed = 55
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )
  # Only 1 row in domain → n_d < 2 → NA r
  sc@data[[surveycore::SURVEYCORE_DOMAIN_COL]] <- seq_len(nrow(d)) == 1L

  expect_warning(
    result <- get_corr(sc, x = c(y1, y2), variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  expect_true(is.na(result$r[[1L]]))
})

# ---------------------------------------------------------------------------
# Block 24: Oracle blocks for the remaining replicate types
# ---------------------------------------------------------------------------

test_that("get_means() JKn SE matches survey::svymean() — issue #253", {
  skip_if_not_installed("survey")

  # Both sides store scale = 1 for JKn, so the standard error and both
  # confidence bounds agree. surveycore stored (R-1)/R until issue #253
  # moved the default to 1; the three assertions below ran wrapped in
  # testthat::expect_failure() until that change landed.
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jkn",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols)

  # survey refuses JKn with combined weights and no rscales ("Must provide
  # rscales for combined JKn weights"), so this is the one block in the file
  # that supplies the argument to svrepdesign(). The literal is written out
  # twice, once per side; neither copy is read off a design.
  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JKn",
    mse = TRUE,
    rscales = rep(1, n_rep)
  )

  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JKn",
      mse = TRUE,
      rscales = rep(1, n_rep),
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  # The point estimate agrees exactly: the scale enters the variance only.
  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)

  # The scale enters the variance, so these three carry the comparison.
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() bootstrap SE matches survey::svymean() — issue #253", {
  skip_if_not_installed("survey")

  # Both sides store scale = 1/(R-1) for the bootstrap, so the standard
  # error and both confidence bounds agree. surveycore stored 1/R until
  # issue #253 moved the default; the three assertions below ran wrapped
  # in testthat::expect_failure() until that change landed.
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "bootstrap",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  n_rep <- length(repwt_cols)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "bootstrap",
    mse = TRUE
  )

  # survey's bootstrap.average has no surveycore equivalent, so neither side
  # passes it (plans/issue-cleanup.md D5).
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "bootstrap",
      mse = TRUE,
      data = d
    )
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1 / (n_rep - 1), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  # The point estimate agrees exactly: the scale enters the variance only.
  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)

  # The scale enters the variance, so these three carry the comparison.
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() replicate SE matches survey::svymean() — other design", {
  skip_if_not_installed("survey")

  # The generator has no "other" mode, so the block builds type = "other" on
  # the jk1 replicate columns, the way the JK2 block builds on them.
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "other",
    mse = TRUE
  )

  # survey warns for type "other" when the caller supplies neither scale nor
  # rscales, and it raises the same warning when a scale IS supplied. So
  # supplying one silences nothing and still feeds survey a number this side
  # computed; the block supplies neither and asserts the warning instead.
  # capture_warnings() plus expect_length() counts them, because a fragment
  # match alone passes when a second, unexpected warning fires alongside —
  # including the "Data do not look like combined weights" warning that means
  # the fixture moved.
  other_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "other",
      mse = TRUE,
      data = d
    )
  )
  expect_length(other_warnings, 1L)
  expect_match(
    other_warnings,
    "scale or rscales not specified, set to 1",
    fixed = TRUE
  )

  # Guards survey's default; a failure means survey changed, not surveycore; SE/variance row, 1e-8.
  expect_equal(sv$scale, 1, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("survey::svrepdesign() refuses Fay without rho — Fay design", {
  skip_if_not_installed("survey")

  # survey refuses type = "Fay" without a rho before it builds anything.
  # This block asserts what another package refuses to do, so it guards
  # survey's behaviour and not surveycore's. A failure here most likely
  # means survey changed its message or dropped the requirement — read it
  # that way before reading it as a surveycore regression. The Fay oracle
  # comparisons that follow pass rho to both sides.
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # The error is a bare stop(), so it carries no class but simpleError, and
  # the message text is the only thing that names the branch.
  expect_error(
    survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "Fay",
      data = d
    ),
    "With type='Fay' you must supply the correct rho",
    fixed = TRUE
  )
})

test_that("survey::svrepdesign() refuses JKn combined weights with no rscales", {
  skip_if_not_installed("survey")

  # survey refuses type = "JKn" on combined weights when no rscales is
  # supplied. as_survey_replicate() mirrors this refusal for JKn (issue #255).
  # This block guards survey's behaviour and not surveycore's: a failure here
  # means survey changed its message or dropped the requirement.
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # The error is a bare stop(), so it carries no class but simpleError, and
  # the message text is the only thing that names the branch.
  expect_error(
    survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JKn",
      mse = TRUE,
      data = d
    ),
    "Must provide rscales for combined JKn weights",
    fixed = TRUE
  )
})

# ---------------------------------------------------------------------------
# Block 24b: Fay oracle comparisons against survey::svrepdesign(type = "Fay")
# ---------------------------------------------------------------------------
#
# Every Fay comparison builds both sides from the same frame, weight column
# and replicate columns. Both sides get mse and rho as the same literal, and
# neither side gets scale. Each side's stored scale is asserted on its own
# against the literal 1 / (10 * (1 - rho)^2): the fay mode of the generator
# returns n_psu %/% 2 = 10 replicate columns here.
#
# Degrees of freedom: the confidence bounds agree only while both packages
# build the interval from the normal approximation. surveycore uses infinite
# degrees of freedom on the replicate path, and survey's confint() defaults
# to df = Inf. A move to design-based degrees of freedom on either side
# moves every bound while the mean and the SE stay. Read that failure as a
# degrees-of-freedom change, not a scale defect, and revisit these blocks in
# the same PR.

# Builds the Fay fixture and both designs at one rho and one mse. Neither
# constructor may raise a warning; the call passes each literal to both
# sides and reads nothing off the surveycore design.
make_fay_oracle_pair <- function(rho, mse) {
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = all_of(repwt_cols),
      type = "Fay",
      rho = rho,
      mse = mse
    )
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "Fay",
      rho = rho,
      mse = mse,
      data = d
    )
  )
  list(sc = sc, sv = sv)
}

test_that("get_means() Fay SE matches survey::svymean() at rho = 0.3", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.3, mse = TRUE)

  # Stored scale, each side against the literal; SE/variance row, 1e-8.
  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.3)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.3)^2), tolerance = 1e-8)

  sc_mean <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() Fay SE matches survey::svymean() at rho = 0", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0, mse = TRUE)

  # rho = 0 shrinks by nothing, so the literal is the BRR scale 1 / 10.
  expect_equal(pair$sc@variables$scale, 1 / 10, tolerance = 1e-8)
  expect_equal(pair$sv$scale, 1 / 10, tolerance = 1e-8)

  sc_mean <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() Fay SE matches survey::svymean() at rho = 0.5", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.5, mse = TRUE)

  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.5)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.5)^2), tolerance = 1e-8)

  sc_mean <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() Fay SE matches survey::svymean() at rho = 0.9", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.9, mse = TRUE)

  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.9)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.9)^2), tolerance = 1e-8)

  sc_mean <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() Fay SE matches survey::svymean() with mse = FALSE", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.3, mse = FALSE)

  # mse moves the centre of the replicate deviations, not the scale.
  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.3)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.3)^2), tolerance = 1e-8)

  sc_mean <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_totals() Fay SE matches survey::svytotal() at rho = 0.3", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.3, mse = TRUE)

  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.3)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.3)^2), tolerance = 1e-8)

  sc_total <- get_totals(pair$sc, y1, variance = c("se", "ci"))
  sv_total <- survey::svytotal(~y1, pair$sv)

  expect_equal(sc_total$total, coef(sv_total)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
  expect_equal(sc_total$ci_low, confint(sv_total)[1], tolerance = 1e-6)
  expect_equal(sc_total$ci_high, confint(sv_total)[2], tolerance = 1e-6)
})

test_that("get_means() grouped Fay SE matches survey::svyby() per group", {
  skip_if_not_installed("survey")

  pair <- make_fay_oracle_pair(rho = 0.3, mse = TRUE)

  expect_equal(
    pair$sc@variables$scale,
    1 / (10 * (1 - 0.3)^2),
    tolerance = 1e-8
  )
  expect_equal(pair$sv$scale, 1 / (10 * (1 - 0.3)^2), tolerance = 1e-8)

  sc_by <- get_means(pair$sc, y1, group = group, variance = c("se", "ci"))
  sv_by <- survey::svyby(~y1, ~group, pair$sv, survey::svymean)
  sv_ci <- confint(sv_by)

  # Rows are matched by group level, not by position.
  idx <- match(sc_by$group, sv_by$group)
  expect_identical(sort(sc_by$group), sort(as.character(sv_by$group)))
  expect_false(anyNA(idx))

  expect_equal(sc_by$mean, sv_by$y1[idx], tolerance = 1e-10)
  expect_equal(sc_by$se, sv_by$se[idx], tolerance = 1e-8)
  expect_equal(sc_by$ci_low, unname(sv_ci[idx, 1]), tolerance = 1e-6)
  expect_equal(sc_by$ci_high, unname(sv_ci[idx, 2]), tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Block 24c: Fay against BRR and rscales — surveycore only
# ---------------------------------------------------------------------------

test_that("Fay at rho = 0 gives the BRR SE and the BRR scale", {
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  fay <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "Fay",
    rho = 0,
    mse = TRUE
  )
  brr <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE
  )

  expect_equal(fay@variables$scale, 1 / 10, tolerance = 1e-8)
  expect_equal(brr@variables$scale, 1 / 10, tolerance = 1e-8)

  fay_se <- get_means(fay, y1, variance = "se")$se
  brr_se <- get_means(brr, y1, variance = "se")$se
  expect_equal(fay_se, brr_se, tolerance = 1e-8)
})

test_that("Fay at rho = 0.5 gives twice the BRR SE and the same mean", {
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  fay <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "Fay",
    rho = 0.5,
    mse = TRUE
  )
  brr <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE
  )

  fay_res <- get_means(fay, y1, variance = "se")
  brr_res <- get_means(brr, y1, variance = "se")

  # 1 / (1 - 0.5)^2 = 4 on the variance, so 2 on the SE.
  expect_equal(fay_res$se / brr_res$se, 2, tolerance = 1e-8)
  expect_equal(fay_res$mean, brr_res$mean, tolerance = 1e-10)
})

test_that("Fay rscales = rep(2, 10) multiplies the SE by sqrt(2)", {
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  with_rscales <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "Fay",
    rho = 0.3,
    rscales = rep(2, 10),
    mse = TRUE
  )
  without_rscales <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "Fay",
    rho = 0.3,
    mse = TRUE
  )

  se_with <- get_means(with_rscales, y1, variance = "se")$se
  se_without <- get_means(without_rscales, y1, variance = "se")$se
  expect_equal(se_with / se_without, sqrt(2), tolerance = 1e-8)
})

test_that("get_means() on an all-NA outcome agrees for Fay and BRR", {
  # Inline edge-case frame: 8 rows, 4 Fay replicate columns built with
  # rho = 0.3, so each half-sample is multiplied by 1.7 or 0.3.
  df <- data.frame(
    wt = c(1, 2, 3, 4, 1.5, 2.5, 3.5, 4.5),
    y1 = rep(NA_real_, 8)
  )
  half <- list(
    c(1.7, 0.3, 1.7, 0.3, 1.7, 0.3, 1.7, 0.3),
    c(1.7, 1.7, 0.3, 0.3, 1.7, 1.7, 0.3, 0.3),
    c(1.7, 0.3, 0.3, 1.7, 1.7, 0.3, 0.3, 1.7),
    c(1.7, 1.7, 1.7, 1.7, 0.3, 0.3, 0.3, 0.3)
  )
  for (r in 1:4) {
    df[[paste0("repwt_", r)]] <- df$wt * half[[r]]
  }

  fay <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(paste0("repwt_", 1:4)),
    type = "Fay",
    rho = 0.3,
    mse = TRUE
  )
  brr <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(paste0("repwt_", 1:4)),
    type = "BRR",
    mse = TRUE
  )

  # Both return; neither raises. The NA positions match.
  fay_res <- get_means(fay, y1, variance = c("se", "ci"))
  brr_res <- get_means(brr, y1, variance = c("se", "ci"))

  expect_identical(is.na(fay_res$mean), is.na(brr_res$mean))
  expect_identical(is.na(fay_res$se), is.na(brr_res$se))
  expect_identical(fay_res$n, brr_res$n)
})

# ---------------------------------------------------------------------------
# Block 25: One bootstrap replicate column — the infinite scale in the engine
# ---------------------------------------------------------------------------

test_that("one bootstrap replicate: a moving estimate gives an infinite SE", {
  skip_if_not_installed("survey")

  # type = "bootstrap" at R = 1 stores 1 / (R - 1), which is 1 / 0 and so
  # Inf, and the constructor raises nothing (issue #253). The infinite scale
  # reaches the variance, and the replicate deviation decides what arrives
  # there. This frame gives the one replicate column its own weights, so the
  # deviation is not zero and the product is infinite. The old default gave
  # 1 / R = 1 at R = 1, which is finite, so this outcome is new.
  set.seed(253)
  n <- 40
  d <- data.frame(
    y1 = rnorm(n, 10, 2),
    wt = runif(n, 0.5, 2),
    repwt_1 = runif(n, 0.5, 2)
  )

  # The premise. On the same frame an explicit scale = 1 gives a finite,
  # positive standard error, so the infinity below comes from the scale and
  # from nothing else in the data.
  sc_one <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of("repwt_1"),
    type = "bootstrap",
    mse = TRUE,
    scale = 1
  )
  m_one <- get_means(sc_one, y1, variance = c("se", "ci"), min_cell_n = 1L)
  expect_true(is.finite(m_one$se))
  expect_gt(m_one$se, 0)

  # The conclusion.
  expect_no_condition(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = all_of("repwt_1"),
      type = "bootstrap",
      mse = TRUE
    )
  )
  expect_true(is.infinite(sc@variables$scale))

  expect_no_condition(
    sc_mean <- get_means(sc, y1, variance = c("se", "ci"), min_cell_n = 1L)
  )
  expect_true(is.infinite(sc_mean$se))
  expect_true(is.infinite(sc_mean$ci_low))
  expect_true(is.infinite(sc_mean$ci_high))

  # survey reaches the same outcome from the same inputs. Each side is
  # asserted against its own literal and never against the other side.
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, "repwt_1", drop = FALSE],
      type = "bootstrap",
      mse = TRUE,
      data = d
    )
  )
  expect_true(is.infinite(sv$scale))

  expect_no_condition(sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE))
  expect_true(is.infinite(as.numeric(survey::SE(sv_mean))))
  expect_true(is.infinite(confint(sv_mean)[1]))
  expect_true(is.infinite(confint(sv_mean)[2]))
})

test_that("one bootstrap replicate: an equal estimate gives a NaN SE", {
  skip_if_not_installed("survey")

  # E1's other outcome. The one replicate column is a copy of the base
  # weight column, so the replicate estimate equals the full-sample estimate,
  # the deviation is exactly zero, and Inf * 0 is NaN under IEEE 754.
  #
  # The values are whole numbers on purpose. The full-sample path sums
  # y * w and the replicate path takes a BLAS dot product, so the two
  # summation orders agree bit for bit only while every partial sum is
  # exact. With real-valued weights the deviation lands one ulp from zero,
  # the product is Inf, and the block would assert the wrong outcome.
  set.seed(7)
  n <- 40
  d <- data.frame(
    y1 = as.numeric(sample(2:30, n, replace = TRUE)),
    wt = as.numeric(sample(1:9, n, replace = TRUE))
  )
  d$repwt_1 <- d$wt

  # The premise. At an explicit scale = 1 the standard error is exactly 0.
  # That is the ordinary degenerate design and not an error state; the NaN
  # below comes from the infinite scale meeting that zero.
  sc_one <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of("repwt_1"),
    type = "bootstrap",
    mse = TRUE,
    scale = 1
  )
  m_one <- get_means(sc_one, y1, variance = c("se", "ci"), min_cell_n = 1L)
  expect_equal(m_one$se, 0, tolerance = 0)

  # The conclusion.
  expect_no_condition(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = all_of("repwt_1"),
      type = "bootstrap",
      mse = TRUE
    )
  )
  expect_true(is.infinite(sc@variables$scale))

  expect_no_condition(
    sc_mean <- get_means(sc, y1, variance = c("se", "ci"), min_cell_n = 1L)
  )
  expect_true(is.nan(sc_mean$se))
  expect_true(is.nan(sc_mean$ci_low))
  expect_true(is.nan(sc_mean$ci_high))

  # survey reaches the same outcome from the same inputs. Each side is
  # asserted against its own literal and never against the other side.
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, "repwt_1", drop = FALSE],
      type = "bootstrap",
      mse = TRUE,
      data = d
    )
  )
  expect_true(is.infinite(sv$scale))

  expect_no_condition(sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE))
  expect_true(is.nan(as.numeric(survey::SE(sv_mean))))
  expect_true(is.nan(confint(sv_mean)[1]))
  expect_true(is.nan(confint(sv_mean)[2]))
})

# ---------------------------------------------------------------------------
# Block 26: Oracle blocks for a supplied scale — issue #255
# ---------------------------------------------------------------------------

# Every block below builds both sides from the same jk1 frame (R = 20), the
# same weight column, the same 20 replicate columns and the same type, with
# mse = TRUE and scale = 0.6 on both sides. Each side's stored scale is
# asserted against a literal and never against the other side's scale.
#
# The first four types are the ones survey keeps a supplied scale for: JK1,
# JKn, bootstrap and other. The last five are the ones survey discards it
# for and computes its own: BRR, Fay, JK2, ACS and successive-difference.
#
# The confidence bounds agree only while both packages build the interval
# from the normal approximation (see the Block 24b header).

test_that("get_means() SE matches survey::svymean() with a supplied scale kept — JK1", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey keeps a supplied scale for JK1, so
  # each side computes with 0.6 on its own, and the block turns red if
  # surveycore drops or alters it.
  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK1",
      mse = TRUE,
      scale = 0.6
    )
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JK1",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )

  expect_equal(sc@variables$scale, 0.6, tolerance = 1e-8)
  expect_equal(sv$scale, 0.6, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  # The scale multiplies the variance, so the SE moves by the square root of
  # the supplied scale over the JK1 default (R - 1) / R = 19 / 20.
  expect_no_warning(
    sc_default <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK1",
      mse = TRUE
    )
  )
  default_se <- get_means(sc_default, y1, variance = "se")$se
  expect_equal(
    sc_mean$se / default_se,
    sqrt(0.6 / (19 / 20)),
    tolerance = 1e-8
  )
})

test_that("get_means() SE matches survey::svymean() with a supplied scale kept — JKn", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey keeps a supplied scale for JKn, so
  # each side computes with 0.6 on its own, and the block turns red if
  # surveycore drops or alters it. Rule 3: JKn is the one type that gets
  # rscales on the survey side, because survey refuses combined JKn weights
  # without it. The literal rep(1, 20) is written once per side.
  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn",
      mse = TRUE,
      scale = 0.6,
      rscales = rep(1, 20)
    )
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JKn",
      mse = TRUE,
      scale = 0.6,
      rscales = rep(1, 20),
      data = d
    )
  )

  expect_equal(sc@variables$scale, 0.6, tolerance = 1e-8)
  expect_equal(sv$scale, 0.6, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  # The scale multiplies the variance, so the SE moves by the square root of
  # the supplied scale over the JKn default 1.
  expect_no_warning(
    sc_default <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn",
      mse = TRUE,
      rscales = rep(1, 20)
    )
  )
  default_se <- get_means(sc_default, y1, variance = "se")$se
  expect_equal(sc_mean$se / default_se, sqrt(0.6 / 1), tolerance = 1e-8)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale kept — bootstrap", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey keeps a supplied scale for the
  # bootstrap, so each side computes with 0.6 on its own, and the block
  # turns red if surveycore drops or alters it.
  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "bootstrap",
      mse = TRUE,
      scale = 0.6
    )
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "bootstrap",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )

  expect_equal(sc@variables$scale, 0.6, tolerance = 1e-8)
  expect_equal(sv$scale, 0.6, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  # The scale multiplies the variance, so the SE moves by the square root of
  # the supplied scale over the bootstrap default 1 / (R - 1) = 1 / 19.
  expect_no_warning(
    sc_default <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "bootstrap",
      mse = TRUE
    )
  )
  default_se <- get_means(sc_default, y1, variance = "se")$se
  expect_equal(
    sc_mean$se / default_se,
    sqrt(0.6 / (1 / 19)),
    tolerance = 1e-8
  )
})

test_that("get_means() SE matches survey::svymean() with a supplied scale kept — other", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey keeps a supplied scale for
  # "other", so each side computes with 0.6 on its own, and the block turns
  # red if surveycore drops or alters it. Neither side gets rscales.
  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "other",
      mse = TRUE,
      scale = 0.6
    )
  )

  # survey warns for "other" when the call leaves scale or rscales out, and
  # this call leaves rscales out. Count the warnings so a second one, such as
  # "Data do not look like combined weights", cannot pass unseen.
  other_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "other",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )
  expect_length(other_warnings, 1L)
  expect_match(
    other_warnings,
    "scale or rscales not specified, set to 1",
    fixed = TRUE
  )

  expect_equal(sc@variables$scale, 0.6, tolerance = 1e-8)
  expect_equal(sv$scale, 0.6, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)

  # The scale multiplies the variance, so the SE moves by the square root of
  # the supplied scale over the "other" default 1.
  expect_no_warning(
    sc_default <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "other",
      mse = TRUE
    )
  )
  default_se <- get_means(sc_default, y1, variance = "se")$se
  expect_equal(sc_mean$se / default_se, sqrt(0.6 / 1), tolerance = 1e-8)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale discarded — BRR", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey discards a supplied scale for BRR
  # and computes its own 1 / R, so the block turns red if surveycore keeps
  # 0.6, which is the defect issue #255 reports.
  expect_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "BRR",
      mse = TRUE,
      scale = 0.6
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
  brr_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "BRR",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )
  expect_length(brr_warnings, 1L)
  expect_match(
    brr_warnings,
    "type='BRR' does not use 'scale=' argument",
    fixed = TRUE
  )

  expect_equal(sc@variables$scale, 1 / 20, tolerance = 1e-8)
  expect_equal(sv$scale, 1 / 20, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale discarded — Fay", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey discards a supplied scale for Fay
  # and computes its own 1 / (R * (1 - rho)^2), so the block turns red if
  # surveycore keeps 0.6, which is the defect issue #255 reports. Neither
  # package raises a condition for it. Both sides get rho = 0.3.
  expect_no_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "Fay",
      rho = 0.3,
      mse = TRUE,
      scale = 0.6
    )
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "Fay",
      rho = 0.3,
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )

  expect_equal(sc@variables$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)
  expect_equal(sv$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale discarded — JK2", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey discards a supplied scale for JK2
  # and computes its own 1, so the block turns red if surveycore keeps 0.6,
  # which is the defect issue #255 reports.
  expect_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK2",
      mse = TRUE,
      scale = 0.6
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
  jk2_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "JK2",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )
  expect_length(jk2_warnings, 1L)
  expect_match(
    jk2_warnings,
    "with type JK2 scale= and rscales= are not needed and will be ignored",
    fixed = TRUE
  )

  expect_equal(sc@variables$scale, 1, tolerance = 1e-8)
  expect_equal(sv$scale, 1, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale discarded — ACS", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey discards a supplied scale for ACS
  # and computes its own 4 / R, so the block turns red if surveycore keeps
  # 0.6, which is the defect issue #255 reports.
  expect_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "ACS",
      mse = TRUE,
      scale = 0.6
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
  acs_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "ACS",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )
  expect_length(acs_warnings, 1L)
  expect_match(
    acs_warnings,
    "with type ACS scale= and rscales= are not needed and will be ignored",
    fixed = TRUE
  )

  expect_equal(sc@variables$scale, 4 / 20, tolerance = 1e-8)
  expect_equal(sv$scale, 4 / 20, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("get_means() SE matches survey::svymean() with a supplied scale discarded — successive-difference", {
  skip_if_not_installed("survey")

  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)

  # Oracle rule 2 allows scale = 0.6 on both sides. 0.6 is a caller literal
  # written in this block, not a value read off a design, and it equals none
  # of the nine defaults at R = 20. survey discards a supplied scale for
  # successive-difference and computes its own 4 / R, so the block turns red
  # if surveycore keeps 0.6, which is the defect issue #255 reports.
  expect_warning(
    sc <- as_survey_replicate(
      d,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "successive-difference",
      mse = TRUE,
      scale = 0.6
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
  sd_warnings <- testthat::capture_warnings(
    sv <- survey::svrepdesign(
      weights = d$wt,
      repweights = d[, repwt_cols],
      type = "successive-difference",
      mse = TRUE,
      scale = 0.6,
      data = d
    )
  )
  expect_length(sd_warnings, 1L)
  expect_match(
    sd_warnings,
    paste(
      "with type successive-difference scale= and rscales= are not needed",
      "and will be ignored"
    ),
    fixed = TRUE
  )

  expect_equal(sc@variables$scale, 4 / 20, tolerance = 1e-8)
  expect_equal(sv$scale, 4 / 20, tolerance = 1e-8)

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)

  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

test_that("na_weights = 'allow' BRR SE matches survey on the remaining rows", {
  # Issue #413. svrepdesign() has no na_weights argument, so the survey side
  # gets the frame with the rows removed by hand. The surveycore side gets the
  # full frame and drops them itself.
  skip_if_not_installed("survey")
  d <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "brr",
    seed = 7
  )
  d$wt[c(4L, 50L, 51L)] <- c(NA_real_, NaN, NA_real_)
  repwt_cols <- grep("^repwt_", names(d), value = TRUE)
  kept <- d[!is.na(d$wt), ]

  sc <- as_survey_replicate(
    d,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "BRR",
    mse = TRUE,
    na_weights = "allow"
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = kept$wt,
      repweights = kept[, repwt_cols],
      type = "BRR",
      mse = TRUE,
      data = kept
    )
  )

  sc_mean <- get_means(sc, y1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~y1, sv, na.rm = TRUE)
  expect_identical(sc_mean$n, 197L)
  expect_equal(sc_mean$mean, coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# .vcov_pair_replicate(): one product for all replicates against the loop
#
# .pair_rep_moments_product() gives every replicate's (Var(X), Cov(X,Y),
# Var(Y)) from one crossprod(); .pair_rep_moments_loop() is the loop over
# replicates it replaces. Both must give the same R x 3 matrix, with NA in
# the same rows.
# ---------------------------------------------------------------------------

.pair_rep_both <- function(design, x_col, y_col, domain) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]
  x <- data[[x_col]]
  y <- data[[y_col]]
  mask <- domain * as.numeric(!is.na(x) & !is.na(y))
  w_d <- sum(w * mask)
  rows <- which(mask > 0)
  m <- surveycore:::.pair_moments(w[rows], x[rows], y[rows], 1, w_d)
  list(
    product = surveycore:::.pair_rep_moments_product(
      data,
      vars$repweights,
      rows,
      m
    ),
    loop = surveycore:::.pair_rep_moments_loop(
      as.matrix(data[, vars$repweights, drop = FALSE]),
      mask,
      ifelse(mask > 0, x, 0),
      ifelse(mask > 0, y, 0)
    )
  )
}

.pair_rep_design <- function(type, seed = 501L, ...) {
  df <- make_survey_data(
    n = 300L,
    n_psu = 30L,
    n_strata = 3L,
    design = "replicate",
    type = type,
    seed = seed
  )
  df$grp <- rep(c("a", "b", "c"), length.out = nrow(df))
  rc <- grep("^repwt_", names(df), value = TRUE)
  list(df = df, rc = rc)
}

test_that(".pair_rep_moments_product() equals the replicate loop per type", {
  extra <- list(
    BRR = list(),
    bootstrap = list(),
    JK1 = list(),
    JKn = list(),
    Fay = list(rho = 0.3)
  )
  for (ty in names(extra)) {
    fx <- .pair_rep_design(ty)
    args <- c(
      list(fx$df, weights = quote(wt), repweights = fx$rc, type = ty),
      extra[[ty]]
    )
    if (ty == "JKn") {
      args$rscales <- rep(0.5, length(fx$rc))
    }
    sc <- do.call(as_survey_replicate, args)
    for (dom in list(rep(1, 300L), as.numeric(fx$df$grp == "b"))) {
      both <- .pair_rep_both(sc, "y1", "y2", dom)
      expect_equal(both$product, both$loop, tolerance = 1e-10, label = ty)
    }
  }
})

test_that(".pair_rep_moments_product() gives NA where a weight sum is 0", {
  fx <- .pair_rep_design("bootstrap", seed = 502L)
  in_a <- fx$df$grp == "a"
  for (v in fx$rc[c(2L, 5L)]) {
    fx$df[[v]][in_a] <- 0
  }
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  both <- .pair_rep_both(sc, "y1", "y3", as.numeric(in_a))
  expect_identical(is.na(both$product), is.na(both$loop))
  expect_identical(which(is.na(both$product[, 1L])), c(2L, 5L))
  ok <- !is.na(both$loop)
  expect_equal(both$product[ok], both$loop[ok], tolerance = 1e-10)
})

test_that(".pair_rep_moments_product() equals the loop, zero rep weights", {
  # Base weights of 0 are refused at construction; replicate weights of 0
  # are what a bootstrap draw that skips a PSU gives.
  fx <- .pair_rep_design("bootstrap", seed = 503L)
  for (v in fx$rc) {
    fx$df[[v]][1:20] <- 0
  }
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  both <- .pair_rep_both(sc, "y1", "y2", rep(1, 300L))
  expect_equal(both$product, both$loop, tolerance = 1e-10)
})

test_that(".pair_rep_moments_product() returns NULL for a non-finite moment", {
  fx <- .pair_rep_design("bootstrap", seed = 504L)
  fx$df$y2[[9L]] <- Inf
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  both <- .pair_rep_both(sc, "y1", "y2", rep(1, 300L))
  expect_null(both$product)
})

test_that(".vcov_pair_replicate() keeps the loop for an Inf value", {
  fx <- .pair_rep_design("bootstrap", seed = 505L)
  fx$df$y2[[9L]] <- Inf
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  out <- surveycore:::.vcov_pair_replicate(sc, "y1", "y2", rep(1, 300L))
  # y2 holds Inf, so Var(X) is finite and Cov(X, Y), Var(Y) are not
  expect_true(is.finite(out$a))
  expect_false(is.finite(out$b))
  expect_false(is.finite(out$c))
  expect_true(all(is.na(out$sigma)))
})

test_that(".vcov_pair_replicate() keeps the loop for NA with na.rm = FALSE", {
  fx <- .pair_rep_design("bootstrap", seed = 506L)
  fx$df$y1[c(4L, 40L)] <- NA
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  out <- surveycore:::.vcov_pair_replicate(
    sc,
    "y1",
    "y2",
    rep(1, 300L),
    na.rm = FALSE
  )
  # y1 holds NA, so Var(X) and Cov(X, Y) are NA; Var(Y) is not
  expect_identical(c(out$a, out$b), rep(NA_real_, 2L))
  expect_true(is.finite(out$c))
  expect_identical(out$sigma, matrix(NA_real_, 3L, 3L))
  expect_identical(out$n, 300L)
})

test_that(".vcov_pair_replicate() returns NA for an empty or all-NA domain", {
  fx <- .pair_rep_design("bootstrap", seed = 507L)
  fx$df$y3 <- NA_real_
  sc <- as_survey_replicate(
    fx$df,
    weights = wt,
    repweights = tidyselect::all_of(fx$rc),
    type = "bootstrap"
  )
  all_na <- surveycore:::.vcov_pair_replicate(sc, "y1", "y3", rep(1, 300L))
  empty <- surveycore:::.vcov_pair_replicate(sc, "y1", "y2", rep(0, 300L))
  for (out in list(all_na, empty)) {
    expect_identical(out$n, 0L)
    expect_identical(out$sigma, matrix(NA_real_, 3L, 3L))
  }
})
