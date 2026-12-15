# tests/testthat/test-update-design.R
#
# Tests for update_design() — R/08-update-design.R
#
# Coverage map (error-messages.md):
#   Row 36: cli_inform fires when at least one design variable changes
#   Row UD-1: repweights that change the replicate count are refused (#300)

# ── Happy path: survey_taylor ──────────────────────────────────────────────────

test_that("update_design() updates weights on survey_taylor", {
  df <- make_survey_data(n = 200L, seed = 1L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  d2 <- suppressMessages(update_design(d, weights = wt2))
  test_invariants(d2)
  expect_identical(d2@variables$weights, "wt2")
})

test_that("update_design() updates strata on survey_taylor", {
  df <- make_survey_data(n = 200L, seed = 2L)
  df$st2 <- df$strata
  d <- as_survey(df, weights = wt, strata = strata)
  d2 <- suppressMessages(update_design(d, strata = st2))
  expect_identical(d2@variables$strata, "st2")
})

test_that("update_design() updates multiple vars on survey_taylor", {
  df <- make_survey_data(n = 200L, seed = 3L)
  df$wt2 <- df$wt * 1.1
  df$st2 <- df$strata
  d <- as_survey(df, weights = wt, strata = strata)
  d2 <- suppressMessages(update_design(d, weights = wt2, strata = st2))
  expect_identical(d2@variables$weights, "wt2")
  expect_identical(d2@variables$strata, "st2")
})

test_that("update_design() updates ids on survey_taylor", {
  df <- make_survey_data(n = 200L, seed = 4L)
  df$psu2 <- paste0("new_", df$psu)
  d <- as_survey(df, ids = psu, weights = wt)
  d2 <- suppressMessages(update_design(d, ids = psu2))
  expect_identical(d2@variables$ids, "psu2")
})

test_that("update_design() updates fpc on survey_taylor", {
  df <- make_survey_data(n = 200L, seed = 5L)
  df$fpc2 <- df$fpc + 10L
  d <- as_survey(df, weights = wt, strata = strata, fpc = fpc)
  d2 <- suppressMessages(update_design(d, fpc = fpc2))
  expect_identical(d2@variables$fpc, "fpc2")
})


# ── Happy path: survey_replicate ───────────────────────────────────────────────

test_that("update_design() updates weights on survey_replicate", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 20L,
    design = "replicate",
    type = "brr",
    seed = 10L
  )
  df$wt2 <- df$wt * 1.05
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt"),
    type = "BRR"
  )
  d2 <- suppressMessages(update_design(d, weights = wt2))
  test_invariants(d2)
  expect_identical(d2@variables$weights, "wt2")
})

test_that("update_design() updates repweights on survey_replicate", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 20L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt"),
    type = "BRR"
  )
  # Copies under new names: same replicate count, so the update is accepted
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  alt_cols <- sub("^repwt_", "alt_", repwt_cols)
  d@data[alt_cols] <- d@data[repwt_cols]
  d2 <- suppressMessages(
    update_design(d, repweights = tidyselect::starts_with("alt_"))
  )
  test_invariants(d2)
  expect_identical(d2@variables$repweights, alt_cols)
  expect_identical(d2@variables$scale, d@variables$scale)
})

test_that("update_design() with same-count repweights matches a fresh build [numerical]", {
  # JK1's default scale (R - 1) / R depends on R; with R unchanged the kept
  # scale is the one as_survey_replicate() would compute (issue #300)
  df <- make_survey_data(
    n = 60L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "jk1",
    seed = 12L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  alt_cols <- sub("^repwt_", "alt_", repwt_cols)
  df[alt_cols] <- lapply(df[repwt_cols], function(w) w * 1.1)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = "JK1",
    mse = TRUE
  )
  d_fresh <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("alt_"),
    type = "JK1",
    mse = TRUE
  )
  d2 <- suppressMessages(
    update_design(d, repweights = tidyselect::starts_with("alt_"))
  )
  test_invariants(d2)
  expect_equal(d2@variables$scale, d_fresh@variables$scale, tolerance = 1e-8)
  expect_equal(
    get_means(d2, y1, variance = "se")$se,
    get_means(d_fresh, y1, variance = "se")$se,
    tolerance = 1e-8
  )
})


# ── Error: repweights count change (issue #300) ────────────────────────────────

test_that("update_design() refuses repweights that select fewer replicate columns", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 20L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt"),
    type = "BRR"
  )
  expect_error(
    update_design(d, repweights = c(repwt_1, repwt_2, repwt_3)),
    class = "surveycore_error_repweights_count_changed"
  )
  expect_snapshot(
    error = TRUE,
    update_design(d, repweights = c(repwt_1, repwt_2, repwt_3))
  )
})

test_that("update_design() refuses repweights that select more replicate columns", {
  df <- make_survey_data(
    n = 60L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "jk1",
    seed = 13L
  )
  df$repwt_extra <- df$repwt_1
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::matches("^repwt_[0-9]+$"),
    type = "JK1"
  )
  expect_error(
    update_design(d, repweights = tidyselect::starts_with("repwt_")),
    class = "surveycore_error_repweights_count_changed"
  )
})

test_that("update_design() leaves the design unchanged when it refuses a repweights count change", {
  df <- make_survey_data(
    n = 60L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "jk1",
    seed = 14L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = "JK1"
  )
  vars_before <- d@variables
  expect_error(
    update_design(d, weights = wt, repweights = c(repwt_1, repwt_2)),
    class = "surveycore_error_repweights_count_changed"
  )
  expect_identical(d@variables, vars_before)
})


# ── Inform message (error-messages.md row 36) ──────────────────────────────────

test_that("update_design() emits inform message listing changed vars", {
  df <- make_survey_data(n = 200L, seed = 20L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  expect_message(
    update_design(d, weights = wt2),
    regexp = "Survey design updated"
  )
})

test_that("update_design() inform message names the changed variable", {
  df <- make_survey_data(n = 200L, seed = 21L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  expect_message(
    update_design(d, weights = wt2),
    regexp = "weights"
  )
})

test_that("update_design() emits no message when no args provided", {
  df <- make_survey_data(n = 200L, seed = 22L)
  d <- as_survey(df, weights = wt, strata = strata)
  expect_no_message(update_design(d))
})

test_that("update_design() emits no message when all args are NULL", {
  df <- make_survey_data(n = 200L, seed = 23L)
  d <- as_survey(df, weights = wt, strata = strata)
  expect_no_message(
    update_design(d, ids = NULL, weights = NULL, strata = NULL, fpc = NULL)
  )
})


# ── validate = TRUE / FALSE ───────────────────────────────────────────────────

test_that("update_design() validate=TRUE catches invalid weight column", {
  df <- make_survey_data(n = 200L, seed = 30L)
  d <- as_survey(df, weights = wt, strata = strata)
  df$bad_wt <- -1 # all negative
  d@data <- df
  expect_error(
    suppressMessages(update_design(d, weights = bad_wt, validate = TRUE)),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("update_design() validate=FALSE skips structural validation", {
  df <- make_survey_data(n = 200L, seed = 31L)
  d <- as_survey(df, weights = wt, strata = strata)
  df$bad_wt <- -1 # all negative
  d@data <- df
  # No error even though weight column is invalid
  expect_no_error(
    suppressMessages(update_design(d, weights = bad_wt, validate = FALSE))
  )
})

test_that("update_design() validate=TRUE result passes test_invariants()", {
  df <- make_survey_data(n = 200L, seed = 32L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  d2 <- suppressMessages(update_design(d, weights = wt2, validate = TRUE))
  test_invariants(d2)
})


# ── Error: survey_twophase not supported ──────────────────────────────────────

test_that("update_design() errors for survey_twophase with unsupported class", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 40L)
  phase1 <- as_survey(df, weights = wt, strata = strata, fpc = fpc)
  d2 <- as_survey_twophase(phase1, subset = subset)
  expect_error(
    update_design(d2, weights = wt),
    class = "surveycore_error_unsupported_class"
  )
})

test_that("update_design() errors for non-survey objects", {
  expect_error(
    update_design(data.frame(x = 1)),
    class = "surveycore_error_unsupported_class"
  )
})


# ── Edge cases ────────────────────────────────────────────────────────────────

test_that("update_design() no-op (all NULL) returns object unchanged", {
  df <- make_survey_data(n = 200L, seed = 50L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  d2 <- update_design(d)
  expect_identical(d2@variables$ids, d@variables$ids)
  expect_identical(d2@variables$weights, d@variables$weights)
  expect_identical(d2@variables$strata, d@variables$strata)
  expect_identical(d2@variables$fpc, d@variables$fpc)
})

test_that("update_design() returns invisibly", {
  df <- make_survey_data(n = 200L, seed = 51L)
  d <- as_survey(df, weights = wt, strata = strata)
  result <- withVisible(update_design(d))
  expect_false(result$visible)
})

test_that("update_design() supports tidy-select bare names", {
  df <- make_survey_data(n = 200L, seed = 52L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  d2 <- suppressMessages(update_design(d, weights = wt2))
  expect_identical(d2@variables$weights, "wt2")
})

test_that("update_design() preserves unchanged design vars", {
  df <- make_survey_data(n = 200L, seed = 53L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  d2 <- suppressMessages(update_design(d, weights = wt2))
  # Only weights changed; ids, strata, fpc preserved
  expect_identical(d2@variables$weights, "wt2")
  expect_identical(d2@variables$ids, d@variables$ids)
  expect_identical(d2@variables$strata, d@variables$strata)
  expect_identical(d2@variables$fpc, d@variables$fpc)
})


# ── Coverage: .resolve_update_arg() error when expression selects >1 column ─

test_that("update_design() errors when strata arg selects multiple columns", {
  df <- make_survey_data(n = 200L, seed = 60L)
  df$st2 <- df$strata
  d <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    update_design(d, strata = starts_with("st")),
    class = "surveycore_error_strata_multiple"
  )
})

test_that("update_design() errors when weights arg selects multiple columns", {
  df <- make_survey_data(n = 200L, seed = 61L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    update_design(d, weights = starts_with("wt")),
    class = "surveycore_error_weights_multiple"
  )
})


# ── Coverage: validate = FALSE path for survey_replicate ────────────────────

test_that("update_design() validate=FALSE skips validation for survey_replicate", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 20L,
    design = "replicate",
    type = "brr",
    seed = 70L
  )
  df$bad_wt <- -1
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt"),
    type = "BRR"
  )
  d@data <- df
  expect_no_error(
    suppressMessages(update_design(d, weights = bad_wt, validate = FALSE))
  )
})


# ── Calibration guard ──────────────────────────────────────────────────────────

test_that("update_design() warns when weight column changes on calibrated design [B-6]", {
  df <- make_survey_data(n = 200L, seed = 42L)
  df$wt2 <- df$wt * 1.1
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # Attach a caldata element to simulate a calibrated design
  cd <- as_caldata(df$wt, rep(1.05, nrow(df)), matrix(1, nrow(df), 1))
  d@calibration <- list(cd)

  expect_warning(
    suppressMessages(update_design(d, weights = wt2)),
    class = "surveycore_warning_weight_change_invalidates_calibration"
  )
  # Snapshot verifies the CLI warning message text
  expect_snapshot(
    suppressMessages(update_design(d, weights = wt2))
  )
})

# ── Weights derived from fpc (issue #447) ─────────────────────────────────────

.fpc_strata_frame <- function() {
  set.seed(4473)
  df <- data.frame(
    st = rep(c("A", "B"), c(20, 40)),
    y = stats::rnorm(60, mean = 1000, sd = 100)
  )
  df$N <- ifelse(df$st == "A", 200, 1000)
  df$N2 <- 2 * df$N
  df
}

test_that("update_design() rebuilds fpc-derived weights when fpc changes", {
  skip_if_not_installed("survey")
  df <- .fpc_strata_frame()
  expect_warning(
    d <- as_survey(df, strata = st, fpc = N),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_warning(
    u <- suppressMessages(update_design(d, fpc = N2)),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_equal(u@data[["..surveycore_wt.."]], ifelse(df$st == "A", 20, 50))
  sv <- survey::svydesign(ids = ~1, strata = ~st, fpc = ~N2, data = df)
  sc_total <- get_totals(u, y, variance = c("se", "ci"), min_cell_n = 0L)
  sv_total <- survey::svytotal(~y, sv)
  expect_equal(sc_total$total, coef(sv_total)[["y"]], tolerance = 1e-10)
  expect_equal(sc_total$se, as.numeric(survey::SE(sv_total)), tolerance = 1e-8)
})

test_that("update_design() derives weights when fpc is added to an unweighted design", {
  df <- .fpc_strata_frame()
  expect_warning(
    d <- as_survey(df, strata = st),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_warning(
    u <- suppressMessages(update_design(d, fpc = N)),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_equal(u@data[["..surveycore_wt.."]], ifelse(df$st == "A", 10, 25))
})

test_that("update_design() resets fpc-derived weights to 1 when fpc no longer covers every stage", {
  df <- .fpc_strata_frame()
  df$psu <- seq_len(nrow(df))
  df$ssu <- 1L
  expect_warning(
    d <- as_survey(df, strata = st, fpc = N),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_warning(
    u <- suppressMessages(update_design(d, ids = c(psu, ssu))),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_equal(u@data[["..surveycore_wt.."]], rep(1, nrow(df)))
})

test_that("update_design() keeps supplied weights when fpc changes", {
  df <- .fpc_strata_frame()
  df$wt <- 7
  d <- as_survey(df, strata = st, weights = wt, fpc = N)
  expect_no_warning(u <- suppressMessages(update_design(d, fpc = N2)))
  expect_equal(u@data$wt, rep(7, nrow(df)))
})
