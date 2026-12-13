# tests/testthat/test-constructor-transformations.R
#
# Issue #386: the constructors that take a data frame copy each column's
# `surveytidy_recode` record into @metadata@transformations, then remove the
# attribute from @data. as_survey_twophase() and as_survey_collection() take
# built designs, so they keep the records those designs hold.
#
# Coverage (per plans/error-messages.md): TR-1.

# A column with the record that surveytidy 0.6.2 writes: fn, var, description.
.with_recode <- function(x, fn = "make_rev", var = "y1", description = NULL) {
  attr(x, "surveytidy_recode") <- list(
    fn = fn,
    var = var,
    description = description
  )
  x
}

test_that("as_survey() copies a column record into @transformations", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1, description = "Reversed y1")
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  test_invariants(d)
  expect_identical(
    d@metadata@transformations,
    list(
      y1_rev = list(
        fn = "make_rev",
        source_cols = "y1",
        expr = "y1_rev",
        output_type = "vector",
        description = "Reversed y1"
      )
    )
  )
})

test_that("as_survey() removes the surveytidy_recode attribute from @data", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_null(attr(d@data$y1_rev, "surveytidy_recode", exact = TRUE))
  expect_identical(as.numeric(d@data$y1_rev), -df$y1)
})

test_that("as_survey() keeps the other column attributes", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1)
  attr(df$y1_rev, "label") <- "Reversed y1"
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(attr(d@data$y1_rev, "label", exact = TRUE), "Reversed y1")
  expect_identical(d@metadata@variable_labels$y1_rev, "Reversed y1")
})

test_that("as_survey() leaves @transformations empty with no record", {
  df <- make_survey_data(n = 100, seed = 1L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@transformations, list())
})

test_that("as_survey_replicate() copies a column record", {
  df <- make_survey_data(n = 100, design = "replicate", seed = 4L)
  df$y1_rev <- .with_recode(-df$y1)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = "BRR"
  )
  test_invariants(d)
  expect_identical(d@metadata@transformations$y1_rev$fn, "make_rev")
  expect_null(attr(d@data$y1_rev, "surveytidy_recode", exact = TRUE))
})

test_that("as_survey_nonprob() copies a column record", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1)
  d <- as_survey_nonprob(df, weights = wt)
  test_invariants(d)
  expect_identical(d@metadata@transformations$y1_rev$fn, "make_rev")
  expect_null(attr(d@data$y1_rev, "surveytidy_recode", exact = TRUE))
})

test_that("as_survey_twophase() keeps the records of its phase 1 design", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 7L)
  df$y1_rev <- .with_recode(-df$y1)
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
  expect_identical(
    d@metadata@transformations,
    phase1@metadata@transformations
  )
  expect_identical(d@metadata@transformations$y1_rev$fn, "make_rev")
})

test_that("as_survey_collection() keeps the records of each member design", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1)
  d1 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d2 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  coll <- as_survey_collection(a = d1, b = d2)
  expect_identical(
    coll@surveys$a@metadata@transformations,
    d1@metadata@transformations
  )
  expect_identical(
    coll@surveys$b@metadata@transformations$y1_rev$fn,
    "make_rev"
  )
})

test_that("the constructor copies all five fields of a full record as given", {
  df <- make_survey_data(n = 100, seed = 1L)
  rec <- list(
    fn = "case_when",
    source_cols = c("y1", "y2"),
    expr = c("case_when(y1 > 0 ~ 1,", "  .default = 0)"),
    output_type = "factor",
    description = "Positive y1"
  )
  df$flag <- df$y1 > 0
  attr(df$flag, "surveytidy_recode") <- rec
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@transformations$flag, rec)
})

test_that("the constructor reads source_cols before the older var field", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- -df$y1
  attr(df$y1_rev, "surveytidy_recode") <- list(
    fn = "make_rev",
    var = "y2",
    source_cols = "y1"
  )
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@transformations$y1_rev$source_cols, "y1")
})

test_that("the constructor stores a NULL var as character(0) source columns", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$flag <- .with_recode(as.integer(df$y1 > 0), fn = "case_when", var = NULL)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(
    d@metadata@transformations$flag$source_cols,
    character(0)
  )
})

test_that("the constructor sets output_type to factor for a factor column", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$flag <- .with_recode(factor(df$y1 > 0), fn = "case_when", var = NULL)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@transformations$flag$output_type, "factor")
})

test_that("the constructor keeps a NULL description as a NULL field", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- .with_recode(-df$y1)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  rec <- d@metadata@transformations$y1_rev
  expect_identical(
    names(rec),
    c("fn", "source_cols", "expr", "output_type", "description")
  )
  expect_null(rec$description)
})

test_that("the constructor copies the record of an all-NA column", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y_na <- .with_recode(rep(NA_real_, nrow(df)))
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_identical(d@metadata@transformations$y_na$fn, "make_rev")
})

test_that("the constructor drops a record that is not a list and warns", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$y1_rev <- -df$y1
  attr(df$y1_rev, "surveytidy_recode") <- "make_rev"
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_transformation_dropped"
  )
  expect_identical(d@metadata@transformations, list())
  expect_null(attr(d@data$y1_rev, "surveytidy_recode", exact = TRUE))
})

test_that("the constructor warns on a record whose fn is not one string", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$a <- .with_recode(-df$y1, fn = NULL)
  df$b <- .with_recode(-df$y2, fn = c("x", "y"))
  df$c <- .with_recode(-df$y3, fn = NA_character_)
  df$ok <- .with_recode(-df$y1)
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_transformation_dropped"
  )
  expect_identical(names(d@metadata@transformations), "ok")
})

test_that("the constructor drops a record with a malformed optional field", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$a <- .with_recode(-df$y1, var = 1L)
  df$b <- .with_recode(-df$y1, description = c("x", "y"))
  df$c <- -df$y1
  attr(df$c, "surveytidy_recode") <- list(fn = "f", expr = NA_character_)
  df$d <- -df$y1
  attr(df$d, "surveytidy_recode") <- list(fn = "f", output_type = "matrix")
  expect_warning(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    class = "surveycore_warning_transformation_dropped"
  )
  expect_identical(d@metadata@transformations, list())
})

test_that("the dropped-record warning names every malformed column once", {
  df <- make_survey_data(n = 100, seed = 1L)
  df$a <- .with_recode(-df$y1, fn = NULL)
  df$b <- .with_recode(-df$y2, fn = 3)
  expect_snapshot(
    d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  )
})

test_that("as_survey_nonprob() keeps the record of a surveytidy recode", {
  skip_if_not_installed("surveytidy")
  df <- tibble::tibble(a = c(1, 2, 3, 4), b = c(2, 2, 1, 1), w = 1)
  df <- surveytidy::mutate(df, a_rev = surveytidy::make_rev(a))
  x <- as_survey_nonprob(df, weights = w)
  expect_identical(names(x@metadata@transformations), "a_rev")
  expect_identical(x@metadata@transformations$a_rev$source_cols, "a")
})
