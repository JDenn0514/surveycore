# tests/testthat/test-constructor-column-flags.R
#
# Issue #425: the constructors that take a data frame copy each column's
# `higher_is`, `reverse_coded` and `sata` attributes into @metadata, then
# remove the attributes from @data. An invalid value is not copied and raises
# surveycore_warning_column_attr_dropped. as_survey_twophase() takes a built
# design, so it keeps the flags that design holds.
#
# Coverage (per plans/error-messages.md): CA-1.

# The issue's reproduction: one flag of each kind, set by the exported
# setters on a plain data frame.
.flagged_data <- function(...) {
  df <- make_survey_data(...)
  df <- set_higher_is(df, y1 = "better")
  df <- set_reverse_coded(df, y2)
  set_sata(df, y3)
}

.expect_flags_removed <- function(d) {
  for (v in c("y1", "y2", "y3")) {
    for (a in c("higher_is", "reverse_coded", "sata")) {
      expect_null(attr(d@data[[v]], a, exact = TRUE))
    }
  }
}

# ── as_survey() ───────────────────────────────────────────────────────────────

test_that("as_survey() copies the three column flags into @metadata", {
  df <- .flagged_data(n = 100, seed = 1L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  test_invariants(d)
  expect_identical(extract_higher_is(d, y1), c(y1 = "better"))
  expect_identical(extract_reverse_coded(d, y2), c(y2 = TRUE))
  expect_identical(extract_sata(d, y3), c(y3 = TRUE))
  expect_identical(d@metadata@higher_is, list(y1 = "better"))
  expect_identical(d@metadata@reverse_coded, list(y2 = TRUE))
  expect_identical(d@metadata@sata, list(y3 = TRUE))
})

test_that("as_survey() removes the three column flags from @data", {
  df <- .flagged_data(n = 100, seed = 1L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  .expect_flags_removed(d)
  expect_identical(as.numeric(d@data$y1), as.numeric(df$y1))
})

test_that("as_survey() copies the higher_is values worse and neutral", {
  df <- make_survey_data(n = 100, seed = 1L)
  df <- set_higher_is(df, y1 = "worse", y2 = "neutral")
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@higher_is, list(y1 = "worse", y2 = "neutral"))
})

test_that("as_survey() keeps the other column attributes", {
  df <- .flagged_data(n = 100, seed = 1L)
  attr(df$y1, "label") <- "Outcome 1"
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(attr(d@data$y1, "label", exact = TRUE), "Outcome 1")
  expect_identical(d@metadata@variable_labels$y1, "Outcome 1")
})

test_that("as_survey() leaves the flag lists empty with no flag attribute", {
  df <- make_survey_data(n = 100, seed = 1L)
  expect_no_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  )
  expect_identical(d@metadata@higher_is, list())
  expect_identical(d@metadata@reverse_coded, list())
  expect_identical(d@metadata@sata, list())
})

test_that("as_survey() warns on an invalid higher_is and skips it", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y1, "higher_is") <- "up"
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@higher_is, list())
  expect_identical(extract_higher_is(d, y1), c(y1 = NA_character_))
  expect_null(attr(d@data$y1, "higher_is", exact = TRUE))
})

test_that("as_survey() warns on an invalid reverse_coded and skips it", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y2, "reverse_coded") <- "yes"
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@reverse_coded, list())
  expect_null(attr(d@data$y2, "reverse_coded", exact = TRUE))
})

test_that("as_survey() warns on an invalid sata and skips it", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y3, "sata") <- NA
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@sata, list())
  expect_null(attr(d@data$y3, "sata", exact = TRUE))
})

test_that("as_survey() refuses a higher_is that is not one string", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y1, "higher_is") <- c("better", "worse")
  attr(df$y2, "higher_is") <- NA_character_
  attr(df$y3, "higher_is") <- 1
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@higher_is, list())
})

test_that("as_survey() refuses a flag that is not one TRUE or FALSE", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y1, "sata") <- c(TRUE, TRUE)
  attr(df$y2, "reverse_coded") <- 1
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@sata, list())
  expect_identical(d@metadata@reverse_coded, list())
})

test_that("as_survey() accepts a FALSE flag, copies nothing and removes it", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y2, "reverse_coded") <- FALSE
  attr(df$y3, "sata") <- FALSE
  expect_no_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  )
  expect_identical(d@metadata@reverse_coded, list())
  expect_identical(d@metadata@sata, list())
  expect_null(attr(d@data$y2, "reverse_coded", exact = TRUE))
  expect_null(attr(d@data$y3, "sata", exact = TRUE))
})

test_that("as_survey() copies the valid flags next to an invalid one", {
  df <- .flagged_data(n = 100, seed = 1L)
  attr(df$y2, "higher_is") <- "up"
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@higher_is, list(y1 = "better"))
  expect_identical(d@metadata@reverse_coded, list(y2 = TRUE))
  expect_identical(d@metadata@sata, list(y3 = TRUE))
})

test_that("the dropped-flag warning names every invalid attribute once", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y1, "higher_is") <- "up"
  attr(df$y2, "sata") <- "yes"
  expect_snapshot(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  )
})

# ── as_survey_replicate() ─────────────────────────────────────────────────────

test_that("as_survey_replicate() copies the three column flags", {
  df <- .flagged_data(n = 100, design = "replicate", seed = 4L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = "BRR"
  )
  test_invariants(d)
  expect_identical(extract_higher_is(d, y1), c(y1 = "better"))
  expect_identical(extract_reverse_coded(d, y2), c(y2 = TRUE))
  expect_identical(extract_sata(d, y3), c(y3 = TRUE))
  .expect_flags_removed(d)
})

test_that("as_survey_replicate() warns on an invalid flag and skips it", {
  df <- make_survey_data(n = 100, design = "replicate", seed = 4L)
  attr(df$y1, "higher_is") <- "up"
  expect_warning(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::starts_with("repwt_"),
      type = "BRR"
    ),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@higher_is, list())
  expect_null(attr(d@data$y1, "higher_is", exact = TRUE))
})

# ── as_survey_nonprob() ───────────────────────────────────────────────────────

test_that("as_survey_nonprob() copies the three column flags", {
  df <- .flagged_data(n = 100, seed = 1L)
  d <- as_survey_nonprob(df, weights = wt)
  test_invariants(d)
  expect_identical(extract_higher_is(d, y1), c(y1 = "better"))
  expect_identical(extract_reverse_coded(d, y2), c(y2 = TRUE))
  expect_identical(extract_sata(d, y3), c(y3 = TRUE))
  .expect_flags_removed(d)
})

test_that("as_survey_nonprob() warns on an invalid flag and skips it", {
  df <- make_survey_data(n = 100, seed = 1L)
  attr(df$y2, "reverse_coded") <- "yes"
  expect_warning(
    d <- as_survey_nonprob(df, weights = wt),
    class = "surveycore_warning_column_attr_dropped"
  )
  expect_identical(d@metadata@reverse_coded, list())
  expect_null(attr(d@data$y2, "reverse_coded", exact = TRUE))
})

# ── as_survey_twophase() ──────────────────────────────────────────────────────

test_that("as_survey_twophase() keeps the flags of its phase 1 design", {
  df <- .flagged_data(n = 200, design = "twophase", seed = 7L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d <- as_survey_twophase(phase1, subset = subset, method = "approx")
  test_invariants(d)
  expect_identical(d@metadata@higher_is, list(y1 = "better"))
  expect_identical(d@metadata@reverse_coded, list(y2 = TRUE))
  expect_identical(d@metadata@sata, list(y3 = TRUE))
  .expect_flags_removed(d)
})
