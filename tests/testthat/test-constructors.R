# tests/testthat/test-constructors.R
#
# Tests for R/03-constructors.R — as_survey(), as_survey_replicate(),
# and as_survey_twophase().
#
# Coverage (per plans/error-messages.md):
#   Rows 1–15: as_survey() errors and warnings
#   Rows 1–4, 8–10, 16–18: as_survey_replicate() errors and warnings
#   Rows 19–25: as_survey_twophase() errors and warnings
#
# Test structure (per .claude/rules/testing-standards.md):
#   1. Happy paths  (one block per design type)
#   2. Error paths  (one block per error-messages.md row)
#   3. Edge cases   (boundary conditions)
#   4. Tidy-select  (bare names, c(), helpers)

# ── Happy paths ───────────────────────────────────────────────────────────────

test_that("as_survey() creates survey_taylor with NULL ids/strata (no ids or strata)", {
  df <- make_survey_data(n = 100, seed = 1L)
  d <- suppressWarnings(as_survey(df))
  test_invariants(d)
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$ids, NULL)
  expect_identical(d@variables$strata, NULL)
  expect_false(d@variables$probs_provided)
})

test_that("as_survey() creates survey_taylor for weighted SRS (weights only)", {
  df <- make_survey_data(n = 100, seed = 1L)
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$ids, NULL)
  expect_false(d@variables$probs_provided)
})

test_that("as_survey() creates survey_taylor for stratified design", {
  df <- make_survey_data(n = 200, seed = 2L)
  d <- as_survey(df, weights = wt, strata = strata)
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$strata, "strata")
  expect_identical(d@variables$ids, NULL)
})

test_that("as_survey() creates survey_taylor for single-stage cluster design", {
  df <- make_survey_data(n = 200, seed = 3L)
  d <- suppressWarnings(as_survey(df, ids = psu, weights = wt, strata = strata))
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$ids, "psu")
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$strata, "strata")
  expect_false(d@variables$nest)
})

test_that("as_survey() creates survey_taylor for NHANES design (nest = TRUE)", {
  # Filter to MEC-examined respondents: wtmec2yr is 0 for interview-only
  # participants (ridstatr == 1); as_survey() rejects non-positive weights.
  nhanes_mec <- nhanes_2017[nhanes_2017$ridstatr == 2L, ]
  d <- as_survey(
    nhanes_mec,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$ids, "sdmvpsu")
  expect_identical(d@variables$weights, "wtmec2yr")
  expect_identical(d@variables$strata, "sdmvstra")
  expect_true(d@variables$nest)
})

test_that("as_survey() stores call in @call", {
  df <- make_survey_data(n = 50, seed = 4L)
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_false(is.null(d@call))
  expect_true(is.call(d@call))
})

test_that("as_survey() extracts haven metadata when present", {
  df <- make_survey_data(n = 100, with_labels = TRUE, seed = 5L)
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_identical(
    d@metadata@variable_labels[["y1"]],
    "Outcome variable 1 (continuous)"
  )
  expect_identical(d@metadata@value_labels[["y3"]], c("No" = 0L, "Yes" = 1L))
})

test_that("as_survey() returns an empty metadata object when no haven attrs", {
  df <- make_survey_data(n = 50, seed = 6L)
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_identical(length(d@metadata@variable_labels), 0L)
})


# ── Probs argument ─────────────────────────────────────────────────────────────

test_that("as_survey() converts probs to weights (1/probs) stored as ..surveycore_wt..", {
  df <- data.frame(y = 1:5, prob = rep(0.2, 5))
  d <- suppressWarnings(as_survey(df, probs = prob))
  expect_identical(d@variables$weights, surveycore:::.SURVEYCORE_WT_COL)
  expect_true(d@variables$probs_provided)
  expect_equal(d@data[[surveycore:::.SURVEYCORE_WT_COL]], rep(5, 5))
})

# Row 56 (issue #519): weights and probs together are refused, as in
# survey::svydesign(), even when weights == 1 / probs. Until #519 this pair
# built the design with surveycore_inform_probs_weights_consistent.
test_that("as_survey() refuses weights and probs that agree [row 56]", {
  df <- data.frame(
    y = 1:5,
    prob = rep(0.2, 5),
    wt = rep(5, 5), # consistent: 1/0.2 = 5
    strata = c("A", "A", "B", "B", "B")
  )
  expect_error(
    as_survey(df, probs = prob, weights = wt, strata = strata),
    class = "surveycore_error_weights_probs_both"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, probs = prob, weights = wt, strata = strata)
  )
})

test_that("as_survey() stores fpc column name in @variables", {
  df <- make_survey_data(n = 100, seed = 7L)
  d <- suppressWarnings(as_survey(df, weights = wt, fpc = fpc))
  expect_identical(d@variables$fpc, "fpc")
})


# ── Error paths ───────────────────────────────────────────────────────────────

# Row 1: data not a data frame
test_that("as_survey() errors when data is not a data frame [row 1]", {
  expect_error(
    as_survey(list(x = 1:5), weights = x),
    class = "surveycore_error_not_data_frame"
  )
  expect_snapshot(error = TRUE, as_survey(list(x = 1:5), weights = x))
})

test_that("as_survey() errors when data is a matrix [row 1]", {
  expect_error(
    as_survey(matrix(1:6, nrow = 3)),
    class = "surveycore_error_not_data_frame"
  )
})

# Row 2: data has 0 rows
test_that("as_survey() errors when data has 0 rows [row 2]", {
  empty_df <- data.frame(x = numeric(0), w = numeric(0))
  expect_error(
    as_survey(empty_df, weights = w),
    class = "surveycore_error_empty_data"
  )
  expect_snapshot(error = TRUE, as_survey(empty_df, weights = w))
})

# Row 3: duplicate column names
test_that("as_survey() errors when data has duplicate column names [row 3]", {
  df <- data.frame(x = 1:3, y = 4:6)
  names(df) <- c("x", "x") # force duplicate
  expect_error(
    as_survey(df, weights = x),
    class = "surveycore_error_duplicate_names"
  )
  expect_snapshot(
    error = TRUE,
    {
      df2 <- data.frame(x = 1:3, y = 4:6)
      names(df2) <- c("x", "x")
      as_survey(df2, weights = x)
    }
  )
})

# Row 4: data has 1 row (error — matches survey package behavior)
test_that("as_survey() errors when data has 1 row [row 4]", {
  single_row <- data.frame(x = 42, w = 1)
  expect_error(
    as_survey(single_row, weights = w),
    class = "surveycore_error_single_row"
  )
  expect_snapshot(error = TRUE, as_survey(single_row, weights = w))
})

# Row 56 (issue #519): weights and probs that disagree get the same class
# as a pair that agrees. Row 5 (surveycore_error_probs_weights_conflict)
# is retired.
test_that("as_survey() refuses weights and probs that disagree [row 56]", {
  df <- data.frame(
    y = 1:5,
    prob = rep(0.2, 5), # implies weight = 5
    wt = rep(3, 5), # inconsistent
    strata = c("A", "A", "B", "B", "B")
  )
  expect_error(
    as_survey(df, probs = prob, weights = wt, strata = strata),
    class = "surveycore_error_weights_probs_both"
  )
})

# Row 7: SRS warning (no weights/probs/ids)
test_that("as_survey() warns for SRS (no weights, probs, or ids) [row 7]", {
  df <- data.frame(y = 1:10, x = rnorm(10))
  suppressWarnings(
    expect_warning(
      as_survey(df),
      class = "surveycore_warning_srs_no_weights"
    )
  )
})

test_that("as_survey() warns with cluster message when ids given but no weights [row 7]", {
  df <- data.frame(psu = rep(1:5, 2), y = 1:10)
  expect_warning(
    as_survey(df, ids = psu),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_warning(
    as_survey(df, ids = psu),
    regexp = "equal-probability sampling within clusters"
  )
})

# Issue #447: fpc on every stage and no weights or probs derives the weights
test_that("as_survey() derives weights N / n from a population-size fpc", {
  df <- data.frame(y = c(1, 4, 2, 8, 5, 7), pop = 60L)
  expect_warning(
    d <- as_survey(df, fpc = pop),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_identical(d@variables$weights, "..surveycore_wt..")
  expect_equal(d@data[["..surveycore_wt.."]], rep(10, 6))
})

test_that("as_survey() derives weights 1 / f from a fraction fpc", {
  df <- data.frame(y = c(1, 4, 2, 8, 5, 7), frac = 0.25)
  expect_warning(
    d <- as_survey(df, fpc = frac),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_equal(d@data[["..surveycore_wt.."]], rep(4, 6))
})

test_that("as_survey() derives a stratum weight N_h / n_h from fpc", {
  df <- data.frame(
    y = c(1, 4, 2, 8, 5, 7),
    st = rep(c("a", "b"), each = 3),
    popst = rep(c(30L, 90L), each = 3)
  )
  expect_warning(
    d <- as_survey(df, strata = st, fpc = popst),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_equal(d@data[["..surveycore_wt.."]], rep(c(10, 30), each = 3))
})

test_that("as_survey() derives a two-stage weight from both fpc stages", {
  # PSU 1 has 2 of 8 SSUs, PSU 2 has 3 of 6; 2 of 10 PSUs sampled
  df <- data.frame(
    y = 1:5,
    psu = c(1L, 1L, 2L, 2L, 2L),
    ssu = 1:5,
    n1 = 10L,
    n2 = c(8L, 8L, 6L, 6L, 6L)
  )
  expect_warning(
    d <- as_survey(df, ids = c(psu, ssu), fpc = c(n1, n2)),
    class = "surveycore_warning_weights_from_fpc"
  )
  expect_equal(d@data[["..surveycore_wt.."]], c(20, 20, 10, 10, 10))
})

test_that("as_survey() keeps weight 1 when fpc covers fewer stages than ids", {
  df <- data.frame(
    y = 1:6,
    psu = rep(1:3, each = 2),
    ssu = 1:6,
    n1 = 10L
  )
  expect_warning(
    expect_warning(
      d <- as_survey(df, ids = c(psu, ssu), fpc = n1),
      class = "surveycore_warning_srs_no_weights"
    ),
    class = "surveycore_warning_fpc_partial_stages"
  )
  expect_equal(d@data[["..surveycore_wt.."]], rep(1, 6))
})

test_that("as_survey() keeps weight 1 when the fpc is an infinite population", {
  df <- data.frame(y = c(1, 4, 2, 8), pop = Inf)
  expect_warning(
    d <- as_survey(df, fpc = pop),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_equal(d@data[["..surveycore_wt.."]], rep(1, 4))
})

test_that("as_survey() refuses a nested stage-2 population below n", {
  # PSU 1 in stratum B has 3 SSUs sampled out of a population of 2. With
  # nest = TRUE it is a different PSU from PSU 1 in stratum A, whose
  # population is 6.
  df <- data.frame(
    st = rep(c("A", "B"), each = 6),
    psu = rep(rep(1:2, each = 3), 2),
    ssu = rep(1:3, 4),
    y = c(3, 5, 4, 6, 8, 7, 2, 9, 4, 5, 6, 1),
    n1 = 4,
    n2 = rep(c(6, 2), each = 6)
  )
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      strata = st,
      fpc = c(n1, n2),
      nest = TRUE
    ),
    class = "surveycore_error_fpc_smaller_than_n"
  )
})

test_that("as_survey() keeps supplied weights or probs beside fpc", {
  df <- data.frame(y = c(1, 4, 2, 8, 5, 7), wt = 3, p = 1 / 3, pop = 60L)
  expect_no_warning(d_w <- as_survey(df, weights = wt, fpc = pop))
  expect_identical(d_w@variables$weights, "wt")
  expect_equal(d_w@data$wt, rep(3, 6))
  expect_no_warning(d_p <- as_survey(df, probs = p, fpc = pop))
  expect_equal(d_p@data[["..surveycore_wt.."]], rep(3, 6))
})

test_that("as_survey() warns with SRS message when strata given but no ids and no weights [row 7]", {
  df <- data.frame(st = rep(c("A", "B"), 5), y = 1:10, wt = rep(1, 10))
  expect_warning(
    as_survey(df, strata = st),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_warning(
    as_survey(df, strata = st),
    regexp = "No weights or population size provided"
  )
})

test_that("as_survey() creates equal weights (..surveycore_wt..) for SRS [row 7]", {
  df <- data.frame(y = 1:10)
  d <- suppressWarnings(as_survey(df))
  expect_identical(d@data[[surveycore:::.SURVEYCORE_WT_COL]], rep(1L, 10L))
})

# Row 8: weights selects 0 columns
test_that("as_survey() errors when weights helper matches no columns [row 8]", {
  df <- data.frame(y = 1:5, wt = 1:5)
  expect_error(
    suppressWarnings(as_survey(df, weights = starts_with("zzz"))),
    class = "surveycore_error_weights_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = starts_with("zzz"))
  )
})

# Row 9: weights selects >1 column
test_that("as_survey() errors when weights expression selects multiple columns [row 9]", {
  df <- data.frame(y = 1:5, wt1 = 1:5, wt2 = 1:5)
  expect_error(
    suppressWarnings(as_survey(df, weights = starts_with("wt"))),
    class = "surveycore_error_weights_multiple"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = starts_with("wt"))
  )
})

# Row 10: weights all zero
test_that("as_survey() errors when all weights are zero [row 10]", {
  df <- data.frame(x = 1:5, wt = c(0, 0, 0, 0, 0))
  expect_error(
    suppressWarnings(as_survey(df, weights = wt)),
    class = "surveycore_error_weights_all_zero"
  )
})

test_that("as_survey() errors when all weights are NA [row 10]", {
  df <- data.frame(x = 1:5, wt = rep(NA_real_, 5))
  expect_error(
    suppressWarnings(as_survey(df, weights = wt)),
    class = "surveycore_error_weights_all_zero"
  )
})

# Row 33: weights mix non-positive values with positive ones
test_that("as_survey() errors when a weight is non-positive [row 33]", {
  df <- data.frame(x = 1:5, wt = c(1, 0, 2, -1, 3))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = wt)
  )
})

# Row IW-1 (#402): an Inf main weight makes every weighted total infinite.
test_that("as_survey() errors when a weight is Inf [row IW-1]", {
  df <- data.frame(x = 1:5, wt = c(1, Inf, 2, Inf, 3))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_weights_nonfinite"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = wt)
  )
})

test_that("as_survey() errors when every weight is Inf [row IW-1]", {
  df <- data.frame(x = 1:3, wt = rep(Inf, 3))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("as_survey() still raises weights_nonpositive for a -Inf weight", {
  df <- data.frame(x = 1:3, wt = c(1, -Inf, 2))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("as_survey() errors when a probability is 0 [row IW-1]", {
  # probs = 0 gives the weight 1 / 0 = Inf.
  df <- data.frame(x = 1:4, p = c(0.5, 0, 0.25, 0.5))
  expect_error(
    as_survey(df, probs = p),
    class = "surveycore_error_weights_nonfinite"
  )
})

# Row 11: strata selects >1 column
test_that("as_survey() errors when strata expression selects multiple columns [row 11]", {
  df <- data.frame(
    x = 1:5,
    st1 = c("A", "B", "A", "B", "A"),
    st2 = c("X", "Y", "X", "Y", "X"),
    wt = 1:5
  )
  expect_error(
    as_survey(df, weights = wt, strata = starts_with("st")),
    class = "surveycore_error_strata_multiple"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = wt, strata = starts_with("st"))
  )
})

# Row 12: strata has 1 unique value
test_that("as_survey() warns when strata has only one unique value [row 12]", {
  df <- data.frame(x = 1:10, st = rep("A", 10), wt = rep(1, 10))
  expect_warning(
    as_survey(df, weights = wt, strata = st),
    class = "surveycore_warning_single_stratum"
  )
})

# Row 13: fpc selects >1 column (with no ids, n_ids=1 so 2 fpc > 1 stage)
test_that("as_survey() errors when fpc expression selects multiple columns [row 13]", {
  df <- data.frame(
    x = 1:5,
    wt = 1:5,
    fpc1 = rep(1000L, 5),
    fpc2 = rep(2000L, 5)
  )
  expect_error(
    as_survey(df, weights = wt, fpc = starts_with("fpc")),
    class = "surveycore_error_fpc_too_many_stages"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = wt, fpc = starts_with("fpc"))
  )
})

# Row 14: fpc column contains NA
test_that("as_survey() errors when fpc column has NA values [row 14]", {
  df <- data.frame(
    x = 1:5,
    wt = 1:5,
    fpc = c(1000L, NA_integer_, 1000L, 1000L, 1000L)
  )
  expect_error(
    suppressWarnings(as_survey(df, weights = wt, fpc = fpc)),
    class = "surveycore_error_fpc_na"
  )
  expect_snapshot(error = TRUE, as_survey(df, weights = wt, fpc = fpc))
})

# Row 15: nest = TRUE without strata
test_that("as_survey() errors when nest = TRUE and strata is NULL [row 15]", {
  df <- make_survey_data(n = 100, seed = 8L)
  expect_error(
    as_survey(df, ids = psu, weights = wt, nest = TRUE),
    class = "surveycore_error_nest_without_strata"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, weights = wt, nest = TRUE)
  )
})


# ── Edge cases ────────────────────────────────────────────────────────────────

# ── na_weights (issue #413) ───────────────────────────────────────────────────

test_that("as_survey() refuses an NA main weight by default", {
  df <- data.frame(x = 1:5, wt = c(1.0, NA_real_, 2.0, 1.5, NA_real_))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_na_weights"
  )
  expect_snapshot(error = TRUE, as_survey(df, weights = wt))
})

test_that("as_survey() refuses a NaN main weight by default", {
  df <- data.frame(x = 1:5, wt = c(1.0, NaN, 2.0, 1.5, 3.0))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_na_weights"
  )
})

test_that("as_survey() names the probs column when a probs value is missing", {
  df <- data.frame(x = 1:5, p = c(0.5, NA_real_, 0.25, 0.5, 0.1))
  expect_error(
    as_survey(df, probs = p),
    class = "surveycore_error_na_weights"
  )
  expect_snapshot(error = TRUE, as_survey(df, probs = p))
})

test_that("as_survey(na_weights = 'warn') drops rows with a missing weight", {
  df <- data.frame(
    x = 1:6,
    wt = c(1.0, NA_real_, 2.0, NaN, 1.5, 3.0)
  )
  expect_warning(
    d <- as_survey(df, weights = wt, na_weights = "warn"),
    class = "surveycore_warning_na_weights_dropped"
  )
  expect_identical(d@data$x, c(1L, 3L, 5L, 6L))
  expect_identical(d@data$wt, c(1.0, 2.0, 1.5, 3.0))
})

test_that("the na_weights drop warning names the column and both counts", {
  df <- data.frame(x = 1:5, wt = c(1.0, NA_real_, 2.0, 1.5, 3.0))
  expect_snapshot(d <- as_survey(df, weights = wt, na_weights = "warn"))
})

test_that("as_survey(na_weights = 'allow') drops rows with no condition", {
  df <- data.frame(x = 1:5, wt = c(1.0, NA_real_, 2.0, 1.5, 3.0))
  expect_no_condition(
    d <- as_survey(df, weights = wt, na_weights = "allow")
  )
  expect_identical(d@data$x, c(1L, 3L, 4L, 5L))
})

test_that("as_survey(na_weights = 'allow') drops rows with a missing probs", {
  df <- data.frame(x = 1:5, p = c(0.5, NA_real_, 0.25, 0.5, 0.1))
  d <- as_survey(df, probs = p, na_weights = "allow")
  expect_identical(d@data$x, c(1L, 3L, 4L, 5L))
  expect_equal(d@data[[d@variables$weights]], c(2, 4, 2, 10))
})

test_that("as_survey() refuses weights and probs before na_weights acts", {
  # Issue #519: the pair is refused before any row is read, so a missing
  # weight and na_weights do not change the outcome.
  df <- data.frame(
    x = 1:5,
    p = c(0.5, 0.25, 0.25, 0.5, 0.1),
    wt = c(2, NA_real_, 4, 2, 10)
  )
  for (na_weights in c("fail", "warn", "allow")) {
    expect_error(
      as_survey(df, probs = p, weights = wt, na_weights = na_weights),
      class = "surveycore_error_weights_probs_both"
    )
  }
})

test_that("na_weights keeps the column labels on the rows that remain", {
  df_full <- make_survey_data(
    n = 50L,
    n_psu = 10L,
    seed = 3L,
    with_labels = TRUE
  )
  d_full <- as_survey(df_full, weights = wt)
  df <- df_full
  df$wt[c(2L, 7L)] <- NA_real_
  d <- as_survey(df, weights = wt, na_weights = "allow")
  expect_identical(nrow(d@data), 48L)
  expect_identical(
    extract_var_label(d, y1),
    c(y1 = "Outcome variable 1 (continuous)")
  )
  expect_identical(d@metadata, d_full@metadata)
  expect_identical(attributes(d@data$y3), attributes(d_full@data$y3))
})

test_that("na_weights does not change a design with no missing weight", {
  df <- make_survey_data(n = 50L, n_psu = 10L, seed = 4L)
  expect_identical(
    as_survey(df, ids = psu, weights = wt, na_weights = "allow")@data,
    as_survey(df, ids = psu, weights = wt)@data
  )
})

test_that("na_weights = 'allow' still refuses an all-missing weight column", {
  df <- data.frame(x = 1:3, wt = c(NA_real_, NaN, NA_real_))
  expect_error(
    as_survey(df, weights = wt, na_weights = "allow"),
    class = "surveycore_error_weights_all_zero"
  )
})

test_that("na_weights = 'allow' refuses a frame left with one row", {
  df <- data.frame(x = 1:3, wt = c(NA_real_, 2.0, NA_real_))
  expect_error(
    as_survey(df, weights = wt, na_weights = "allow"),
    class = "surveycore_error_single_row"
  )
})

test_that("as_survey_replicate() refuses an NA main weight by default", {
  df <- make_survey_data(
    n = 60L,
    n_psu = 10L,
    design = "replicate",
    seed = 5L
  )
  df$wt[3L] <- NA_real_
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = dplyr::starts_with("repwt_"),
      type = "BRR"
    ),
    class = "surveycore_error_na_weights"
  )
})

test_that("as_survey_replicate(na_weights = 'warn') drops the whole row", {
  df <- make_survey_data(
    n = 60L,
    n_psu = 10L,
    design = "replicate",
    seed = 5L
  )
  df$wt[c(3L, 9L)] <- c(NA_real_, NaN)
  expect_warning(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = dplyr::starts_with("repwt_"),
      type = "BRR",
      na_weights = "warn"
    ),
    class = "surveycore_warning_na_weights_dropped"
  )
  kept <- df[-c(3L, 9L), ]
  expect_identical(nrow(d@data), 58L)
  expect_identical(d@data$repwt_1, kept$repwt_1)
  expect_identical(d@data$y1, kept$y1)
})

test_that("as_survey_nonprob() refuses an NA main weight by default", {
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, NA, 2, 1, 2))
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_na_weights"
  )
})

test_that("as_survey_nonprob(na_weights = 'allow') drops the excluded units", {
  # A raked panel can give excluded units an NA weight. na_weights = "allow"
  # builds the design from the other units.
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, NA, 2, 1, NaN))
  d <- as_survey_nonprob(df, weights = w, na_weights = "allow")
  expect_true(S7::S7_inherits(d, survey_nonprob))
  expect_identical(d@data$y, c(1, 3, 4))
})

test_that("as_survey() with tibble input (inherits data.frame)", {
  skip_if_not_installed("tibble")
  tb <- tibble::tibble(y = 1:10, wt = runif(10, 0.5, 2))
  d <- suppressWarnings(as_survey(tb, weights = wt))
  expect_true(S7::S7_inherits(d, survey_taylor))
})

test_that("as_survey() populates all expected @variables keys", {
  df <- make_survey_data(n = 100, seed = 9L)
  d <- suppressWarnings(as_survey(df, weights = wt))
  expected_keys <- c(
    "ids",
    "weights",
    "strata",
    "fpc",
    "nest",
    "probs_provided"
  )
  expect_true(all(expected_keys %in% names(d@variables)))
})

test_that("as_survey() sets NULL for unspecified design vars", {
  df <- data.frame(x = 1:5, wt = rep(1, 5))
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_null(d@variables$ids)
  expect_null(d@variables$strata)
  expect_null(d@variables$fpc)
})

test_that("as_survey() refuses a PSU in two strata with nest = FALSE (#518)", {
  # PSU 1 appears in both stratum A and B
  df <- data.frame(
    psu = c(1, 1, 2, 2, 3, 3),
    strata = c("A", "B", "A", "A", "B", "B"),
    wt = rep(1, 6)
  )
  expect_error(
    as_survey(df, ids = psu, weights = wt, strata = strata),
    class = "surveycore_error_psu_multi_strata"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, weights = wt, strata = strata)
  )
})

test_that("as_survey() accepts a PSU in two strata with nest = TRUE", {
  # nest = TRUE makes PSU ids local to each stratum
  df <- data.frame(
    psu = c(1, 1, 2, 2),
    strata = c("A", "B", "A", "B"),
    wt = rep(1, 4)
  )
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  expect_true(d@variables$nest)
})


# ── Tidy-select interface ─────────────────────────────────────────────────────

test_that("as_survey() accepts bare name for weights", {
  df <- data.frame(y = 1:5, weight_col = rep(1, 5))
  d <- suppressWarnings(as_survey(df, weights = weight_col))
  expect_identical(d@variables$weights, "weight_col")
})

test_that("as_survey() accepts bare name for strata", {
  df <- data.frame(y = 1:10, wt = rep(1, 10), region = rep(c("N", "S"), 5))
  d <- as_survey(df, weights = wt, strata = region)
  expect_identical(d@variables$strata, "region")
})

test_that("as_survey() accepts c() for multi-stage cluster ids", {
  df <- data.frame(
    psu = rep(1:5, each = 4),
    ssu = rep(1:4, 5),
    wt = rep(1, 20)
  )
  d <- as_survey(df, ids = c(psu, ssu), weights = wt)
  expect_identical(d@variables$ids, c("psu", "ssu"))
})

test_that("as_survey() accepts single bare name for ids", {
  df <- make_survey_data(n = 100, seed = 10L)
  d <- suppressWarnings(as_survey(df, ids = psu, weights = wt, strata = strata))
  expect_identical(d@variables$ids, "psu")
})

test_that("as_survey() ids = NULL means SRS (no cluster)", {
  df <- data.frame(y = 1:10, wt = rep(1, 10))
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_null(d@variables$ids)
})


# ==============================================================================
# as_survey_replicate()
# ==============================================================================

# ── Happy paths ───────────────────────────────────────────────────────────────

test_that("as_survey_replicate() creates survey_replicate for BRR design (starts_with)", {
  df <- make_survey_data(n = 200, n_psu = 20L, design = "replicate", seed = 1L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  test_invariants(d)
  expect_true(S7::S7_inherits(d, survey_replicate))
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$type, "BRR")
  expect_true(length(d@variables$repweights) > 0L)
  expect_true(all(startsWith(d@variables$repweights, "repwt_")))
})

test_that("as_survey_replicate() creates survey_replicate for JK1 design (bare names)", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jk1",
    seed = 2L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_true(S7::S7_inherits(d, survey_replicate))
  expect_identical(d@variables$type, "JK1")
})

test_that("as_survey_replicate() creates survey_replicate for bootstrap design", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "bootstrap",
    seed = 3L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "bootstrap"
  )
  expect_true(S7::S7_inherits(d, survey_replicate))
  expect_identical(d@variables$type, "bootstrap")
})

test_that("as_survey_replicate() stores call in @call", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 4L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_false(is.null(d@call))
  expect_true(is.call(d@call))
})

test_that("as_survey_replicate() extracts haven metadata when present", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    with_labels = TRUE,
    seed = 5L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_identical(
    d@metadata@variable_labels[["y1"]],
    "Outcome variable 1 (continuous)"
  )
})

test_that("as_survey_replicate() returns empty metadata when no haven attrs", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 6L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_identical(length(d@metadata@variable_labels), 0L)
})

test_that("as_survey_replicate() accepts explicit rscales of correct length", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "jk1",
    seed = 7L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    rscales = rep(1, n_rep)
  )
  expect_identical(length(d@variables$rscales), n_rep)
})

test_that("as_survey_replicate() accepts explicit scale argument", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 8L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    scale = 0.5
  )
  expect_equal(d@variables$scale, 0.5)
})

test_that("as_survey_replicate() computes BRR default scale = 1/R", {
  # BRR scale = 1/R (matching survey::svrepdesign() default)
  # n_psu = 20 → R = 10 BRR replicates → scale = 1/10 = 0.1
  df <- make_survey_data(n = 200, n_psu = 20L, design = "replicate", seed = 9L)
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  expect_equal(d@variables$scale, 1 / n_rep)
})

test_that("as_survey_replicate() computes JK1 default scale = (R-1)/R", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "jk1",
    seed = 10L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_equal(d@variables$scale, (n_rep - 1L) / n_rep)
})

test_that("as_survey_replicate() computes JK2 default scale = 1", {
  # JK2 is the paired jackknife: each replicate is a half sample, so the
  # per-stratum factor is already inside the replicate weights and the overall
  # scale stays at 1. survey::svrepdesign() fixes it at 1 and
  # as_survey_nonprob() already agreed; the replicate constructor used the
  # delete-one factor (R-1)/R and was low by sqrt((R-1)/R) (issue #242).
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    seed = 10L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK2"
  )
  expect_equal(d@variables$scale, 1)
  expect_false(isTRUE(all.equal(d@variables$scale, (n_rep - 1L) / n_rep)))
})

test_that("as_survey_replicate() and as_survey_nonprob() agree on JK2 scale", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    seed = 10L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK2"
  )
  d_np <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JK2",
    rscales = rep(1, length(repwt_cols))
  )
  expect_equal(d_rep@variables$scale, d_np@variables$scale)
})

test_that("as_survey_replicate() computes bootstrap default scale = 1/(R-1)", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "bootstrap",
    seed = 11L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "bootstrap"
  )
  expect_equal(d@variables$scale, 1 / (n_rep - 1))
})

test_that("as_survey_replicate() JKn and bootstrap defaults rise by R/(R-1)", {
  # Both changed defaults multiply the variance by R/(R-1), so each stored
  # value is its old value times that ratio (issue #253).
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 253L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  expect_identical(n_rep, 20L)

  expect_no_condition(
    d_jkn <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn",
      rscales = rep(1, n_rep)
    )
  )
  expect_no_condition(
    d_boot <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap"
    )
  )

  jkn_old <- (n_rep - 1L) / n_rep
  boot_old <- 1 / n_rep

  expect_equal(d_jkn@variables$scale, 1)
  expect_equal(d_boot@variables$scale, 1 / (n_rep - 1L))

  expect_false(isTRUE(all.equal(d_jkn@variables$scale, jkn_old)))
  expect_false(isTRUE(all.equal(d_boot@variables$scale, boot_old)))

  expect_gt(d_jkn@variables$scale, jkn_old)
  expect_gt(d_boot@variables$scale, boot_old)

  expect_equal(
    d_jkn@variables$scale / jkn_old,
    n_rep / (n_rep - 1L),
    tolerance = 1e-8
  )
  expect_equal(
    d_boot@variables$scale / boot_old,
    n_rep / (n_rep - 1L),
    tolerance = 1e-8
  )
})

test_that("as_survey_replicate() JKn scale stays 1 with non-uniform rscales", {
  # The per-stratum factor lives in rscales. The constructor folds no part of
  # it into scale and normalises nothing (spec E6).
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 254L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  rsc <- seq(0.5, 0.95, length.out = n_rep)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JKn",
    rscales = rsc
  )
  expect_equal(d@variables$scale, 1)
  expect_equal(d@variables$rscales, rsc)
  expect_identical(length(d@variables$rscales), n_rep)
})

test_that("as_survey_replicate() scale at one and two replicate columns", {
  # 1/(R-1) is 1 at R = 2 and Inf at R = 1. The constructor stores Inf and
  # raises nothing, which is what survey::svrepdesign() does (spec E1, E2).
  # JKn does not depend on R, so R = 1 stores 1 as well (spec E3).
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "bootstrap",
    seed = 255L
  )

  d_two <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(c("repwt_1", "repwt_2")),
    type = "bootstrap"
  )
  expect_equal(d_two@variables$scale, 1)

  expect_no_condition(
    d_one <- as_survey_replicate(
      df,
      weights = wt,
      repweights = all_of("repwt_1"),
      type = "bootstrap"
    )
  )
  expect_true(is.infinite(d_one@variables$scale))
  expect_equal(d_one@variables$scale, Inf)

  d_jkn_one <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of("repwt_1"),
    type = "JKn",
    rscales = 1
  )
  expect_equal(d_jkn_one@variables$scale, 1)
})

test_that("as_survey_replicate() stores an explicit scale verbatim", {
  # An explicit scale skips the switch. It is the route back to the
  # pre-change numbers for both changed types (spec E4).
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    type = "jkn",
    seed = 256L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  d_jkn <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JKn",
    scale = (n_rep - 1L) / n_rep,
    rscales = rep(1, n_rep)
  )
  d_boot <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "bootstrap",
    scale = 1 / n_rep
  )
  expect_equal(d_jkn@variables$scale, (n_rep - 1L) / n_rep)
  expect_equal(d_boot@variables$scale, 1 / n_rep)
})

test_that("as_survey_replicate() refuses JKn with no rscales", {
  # JKn replicate weights are combined weights, so the stratum factor
  # (n_h - 1) / n_h reaches the variance only through rscales. A NULL
  # rscales would drop it silently; survey::svrepdesign() refuses the same
  # input (issue #255).
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn"
    ),
    class = "surveycore_error_stratified_jk_rscales_unset"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn"
    )
  )
})

test_that("as_survey_replicate() refuses JKn with no rscales before the rho warning", {
  # The JKn refusal runs before the rho step, so a JKn call that also
  # supplies rho raises the error and no rho warning.
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_no_warning(
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = "JKn",
        rho = 0.3
      ),
      class = "surveycore_error_stratified_jk_rscales_unset"
    )
  )
})

test_that("as_survey_replicate() stores both changed defaults on a two-row frame", {
  # The default depends on `type` and R alone and on nothing in the data, so
  # the smallest frame the constructor accepts stores the same two values as
  # the 200-row, 20-column frame above: 1 for JKn and 1/19 at R = 20.
  # Two rows and not one: .validate_data() refuses a single-row frame, and
  # the block below asserts that refusal.
  small <- data.frame(
    y1 = c(41.7, 38.2),
    wt = c(2.5, 3.1)
  )
  for (i in 1:20) {
    small[[paste0("repwt_", i)]] <- small$wt * (0.9 + i / 100)
  }
  n_rep <- 20L
  expect_identical(nrow(small), 2L)

  expect_no_condition(
    d_jkn <- as_survey_replicate(
      small,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn",
      rscales = rep(1, n_rep)
    )
  )
  expect_no_condition(
    d_boot <- as_survey_replicate(
      small,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap"
    )
  )

  expect_identical(length(d_jkn@variables$repweights), n_rep)
  expect_equal(d_jkn@variables$scale, 1)
  expect_equal(d_boot@variables$scale, 1 / (n_rep - 1L))
})

test_that("as_survey_replicate() refuses five frames before the scale switch", {
  # Every validator runs ahead of the default-scale switch, so each frame
  # below raises its own class and none of them reaches a stored scale
  # (spec E7). Each frame is built inline because the frame content is the
  # thing each assertion is about.
  base_df <- data.frame(
    y1 = c(41.7, 38.2, 44.1, 39.9, 42.6),
    wt = c(2.5, 3.1, 2.8, 2.2, 3.4)
  )
  for (i in 1:4) {
    base_df[[paste0("repwt_", i)]] <- base_df$wt * (0.9 + i / 100)
  }

  expect_error(
    as_survey_replicate(
      base_df[0, , drop = FALSE],
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn"
    ),
    class = "surveycore_error_empty_data"
  )

  # .validate_data() raises Error 4 ahead of the switch, so the single-row
  # refusal does not depend on `type`. The JK1 block below reaches the same
  # guard and the same lines, so this assertion adds no line coverage. It is
  # here to complete the refusal inventory for the two types whose default
  # this work changed, beside the four refusals above.
  expect_error(
    as_survey_replicate(
      base_df[1, , drop = FALSE],
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap"
    ),
    class = "surveycore_error_single_row"
  )

  expect_error(
    as_survey_replicate(
      base_df,
      weights = wt,
      repweights = starts_with("no_such_prefix_"),
      type = "JKn"
    ),
    class = "surveycore_error_repweights_empty"
  )

  zero_wt <- base_df
  zero_wt$wt <- 0
  expect_error(
    as_survey_replicate(
      zero_wt,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap"
    ),
    class = "surveycore_error_weights_all_zero"
  )

  expect_error(
    as_survey_replicate(
      base_df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn",
      rscales = c(1, 1)
    ),
    class = "surveycore_error_rscales_length"
  )
})

test_that("as_survey_replicate() stores the default scale of all nine types, Fay with rho", {
  # One frame, one design per type, no `scale` argument. The nine values are
  # the After column of the default scale table in the spec. Two of them
  # moved in issue #253; the other seven are pinned here, so a later edit to
  # any one of the nine turns exactly one assertion red. Fay needs `rho`
  # (issue #243), so its line passes rho = 0.3 and expects the Fay scale.
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  expect_identical(n_rep, 20L)

  stored <- function(ty, rho = NULL, rscales = NULL) {
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = ty,
      rho = rho,
      rscales = rscales
    )@variables$scale
  }

  expect_equal(stored("JK1"), (n_rep - 1L) / n_rep)
  expect_equal(stored("JK2"), 1)
  expect_equal(stored("JKn", rscales = rep(1, 20)), 1)
  expect_equal(stored("BRR"), 1 / n_rep)
  expect_equal(
    stored("Fay", rho = 0.3),
    1 / (n_rep * (1 - 0.3)^2),
    tolerance = 1e-8
  )
  expect_equal(stored("bootstrap"), 1 / (n_rep - 1L))
  expect_equal(stored("ACS"), 4 / n_rep)
  expect_equal(stored("successive-difference"), 4 / n_rep)
  expect_equal(stored("other"), 1)
})

test_that("as_survey_replicate() takes rho as the fifth formal, after type", {
  expect_identical(
    names(formals(as_survey_replicate)),
    c(
      "data",
      "weights",
      "repweights",
      "type",
      "rho",
      "scale",
      "rscales",
      "fpc",
      "fpctype",
      "mse",
      "calibration",
      "na_weights"
    )
  )
})

test_that("as_survey_replicate() stores rho and the Fay scale for type = \"Fay\"", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  n_rep <- sum(startsWith(names(df), "repwt_"))
  expect_identical(n_rep, 20L)

  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3
  )

  expect_equal(d@variables$rho, 0.3, tolerance = 1e-10)
  expect_equal(d@variables$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)
  expect_identical(d@variables$type, "Fay")
})

test_that("as_survey_replicate() refuses type = \"Fay\" with no rho", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  cnd <- expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay"
    ),
    class = "surveycore_error_fay_rho_missing"
  )
  expect_match(conditionMessage(cnd), "rho", fixed = TRUE)
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay"
    )
  )
})

test_that("as_survey_replicate() refuses type = \"Fay\" with rho = 1.5", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = 1.5
    ),
    class = "surveycore_error_fay_rho_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = 1.5
    )
  )
})

test_that("as_survey_replicate() warns and discards rho for the eight other types", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (ty in types) {
    expect_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = ty,
        rho = 0.3,
        rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
      ),
      class = "surveycore_warning_rho_ignored"
    )
    d_plain <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = ty,
      rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
    )
    expect_null(d@variables$rho)
    expect_identical(d@variables$scale, d_plain@variables$scale)
  }
})

test_that("as_survey_replicate() warning for rho with type = \"BRR\" shows the FR-3 text", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_snapshot(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      rho = 0.3
    )
  )
})

test_that("as_survey_replicate() stores the rho key for every type", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (ty in types) {
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = ty,
      rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
    )
    expect_true("rho" %in% names(d@variables))
    expect_identical(d@variables$rho, NULL)
  }
  d_fay <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3
  )
  expect_true("rho" %in% names(d_fay@variables))
})

test_that("as_survey_replicate() binds a positional fifth argument to rho", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(df, wt, starts_with("repwt_"), "Fay", 0.3)
  expect_equal(d@variables$rho, 0.3, tolerance = 1e-10)
  expect_equal(d@variables$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)
})

test_that("as_survey_replicate() refuses type = \"Fay\" with rho = NULL passed explicitly", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = NULL
    ),
    class = "surveycore_error_fay_rho_missing"
  )
})

test_that("as_survey_replicate() invalid-rho message names the class and at most five values", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = "0.5"
    ),
    class = "surveycore_error_fay_rho_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = "0.5"
    )
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = numeric(0)
    )
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = c(0.1, 0.2, 0.3, 0.4, 0.5, 0.6)
    )
  )
})

test_that("as_survey_replicate() refuses every rho that is not one finite number in [0, 1)", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  bad_rho <- list(
    -0.1,
    1,
    NA,
    NA_real_,
    NaN,
    Inf,
    -Inf,
    numeric(0),
    c(0.1, 0.2),
    TRUE,
    factor("0.5"),
    list(0.5),
    matrix(0.3),
    array(0.3, c(1, 1, 1))
  )
  expect_identical(length(bad_rho), 14L)
  for (bad in bad_rho) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "Fay",
        rho = bad
      ),
      class = "surveycore_error_fay_rho_invalid"
    )
  }
})

test_that("as_survey_replicate() raises no warning for the eight other types with no rho", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (ty in types) {
    expect_no_warning(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = ty,
        rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
      )
    )
  }
})

test_that("as_survey_replicate() warns and does not check rho = \"a\" for type = \"BRR\"", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_no_error(
    expect_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "BRR",
        rho = "a"
      ),
      class = "surveycore_warning_rho_ignored"
    )
  )
  expect_null(d@variables$rho)
})

test_that("as_survey_replicate() accepts rho = 0 for Fay, stores the BRR scale and keeps type \"Fay\"", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0
  )
  expect_equal(d@variables$rho, 0, tolerance = 1e-10)
  expect_equal(d@variables$scale, 1 / 20, tolerance = 1e-8)
  expect_identical(d@variables$type, "Fay")
})

test_that("as_survey_replicate() stores an integer rho = 0L as the double 0", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0L
  )
  expect_identical(d@variables$rho, 0)
})

test_that("as_survey_replicate() stores a named rho = c(a = 0.3) unnamed", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = c(a = 0.3)
  )
  expect_null(names(d@variables$rho))
  expect_equal(d@variables$rho, 0.3, tolerance = 1e-10)
})

test_that("as_survey_replicate() accepts rho = 0.999 for Fay and stores its scale", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.999
  )
  expect_equal(
    d@variables$scale,
    1 / (20 * (1 - 0.999)^2),
    tolerance = 1e-8
  )
})

test_that("as_survey_replicate() discards a supplied scale for Fay with no warning", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_no_warning(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rho = 0.3,
      scale = 99
    )
  )
  expect_equal(d@variables$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)
})

test_that("as_survey_replicate() keeps rscales for Fay and still stores the Fay scale", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3,
    rscales = rep(2, 20)
  )
  expect_identical(d@variables$rscales, rep(2, 20))
  expect_equal(d@variables$scale, 1 / (20 * (1 - 0.3)^2), tolerance = 1e-8)
})

test_that("as_survey_replicate() accepts mse = FALSE for Fay", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3,
    mse = FALSE
  )
  expect_identical(d@variables$mse, FALSE)
})

test_that("as_survey_replicate() builds Fay with one replicate column and stores scale 4 at rho = 0.5", {
  df <- data.frame(
    y = c(2.1, 3.4, 1.8, 4.0),
    wt = c(1, 2, 3, 4),
    rep1 = c(1.5, 1, 4.5, 2)
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = rep1,
    type = "Fay",
    rho = 0.5
  )
  expect_identical(d@variables$repweights, "rep1")
  expect_equal(d@variables$scale, 1 / (1 - 0.5)^2, tolerance = 1e-8)
  expect_equal(d@variables$scale, 4, tolerance = 1e-8)
})

test_that("as_survey_replicate() raises the empty-data error before the missing-rho error", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df[0, ],
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay"
    ),
    class = "surveycore_error_empty_data"
  )
})

test_that("as_survey_replicate() raises the single-row error before the missing-rho error", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df[1, ],
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay"
    ),
    class = "surveycore_error_single_row"
  )
})

test_that("as_survey_replicate() raises the rscales-length error before the missing-rho error", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "Fay",
      rscales = rep(1, 3)
    ),
    class = "surveycore_error_rscales_length"
  )
})

# ── Discarded scale (issue #255) ──────────────────────────────────────────────
# BRR, JK2, ACS and successive-difference take their scale from the type, as
# survey::svrepdesign() does. A supplied scale is discarded with a warning.

test_that("as_survey_replicate() discards a supplied scale for BRR, JK2, ACS and successive-difference", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  own_scale <- c(
    "BRR" = 1 / 20,
    "JK2" = 1,
    "ACS" = 4 / 20,
    "successive-difference" = 4 / 20
  )
  for (ty in names(own_scale)) {
    expect_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        scale = 0.6
      ),
      class = "surveycore_warning_replicate_arg_ignored"
    )
    expect_no_warning(
      d_plain <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty
      )
    )
    expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
    expect_identical(d@variables, d_plain@variables)
  }
})

test_that("as_survey_replicate() warns for a supplied BRR scale equal to the default", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_warning(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "BRR",
      scale = 1 / 20
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
})

test_that("as_survey_replicate() discards a non-numeric scale without checking it", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  own_scale <- c(
    "BRR" = 1 / 20,
    "JK2" = 1,
    "ACS" = 4 / 20,
    "successive-difference" = 4 / 20
  )
  for (ty in names(own_scale)) {
    expect_no_error(
      expect_warning(
        d <- as_survey_replicate(
          df,
          weights = wt,
          repweights = tidyselect::all_of(repwt_cols),
          type = ty,
          scale = "a"
        ),
        class = "surveycore_warning_replicate_arg_ignored"
      )
    )
    expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
  }
})

test_that("as_survey_replicate() discard warning names scale alone", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_snapshot(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "BRR",
      scale = 0.6
    )
  )
})

test_that("as_survey_replicate() never checks a discarded scale", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  own_scale <- c(
    "BRR" = 1 / 20,
    "JK2" = 1,
    "ACS" = 4 / 20,
    "successive-difference" = 4 / 20
  )
  values <- list(NA_real_, Inf, -1, 0, rep(0.6, 20))
  for (value in values) {
    for (ty in names(own_scale)) {
      expect_warning(
        d <- as_survey_replicate(
          df,
          weights = wt,
          repweights = tidyselect::all_of(repwt_cols),
          type = ty,
          scale = value
        ),
        class = "surveycore_warning_replicate_arg_ignored"
      )
      d_plain <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty
      )
      expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
      expect_identical(d@variables, d_plain@variables)
    }
    expect_no_condition(
      d_fay <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = "Fay",
        rho = 0.3,
        scale = value
      )
    )
    expect_equal(
      d_fay@variables$scale,
      1 / (20 * (1 - 0.3)^2),
      tolerance = 1e-8
    )
  }
})

test_that("as_survey_replicate() discards a supplied scale at one replicate column", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  own_scale <- c("BRR" = 1, "ACS" = 4, "successive-difference" = 4)
  for (ty in names(own_scale)) {
    expect_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of("repwt_1"),
        type = ty,
        scale = 0.6
      ),
      class = "surveycore_warning_replicate_arg_ignored"
    )
    expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
  }
  expect_no_condition(
    d_jkn <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of("repwt_1"),
      type = "JKn",
      rscales = 1
    )
  )
  expect_equal(d_jkn@variables$scale, 1, tolerance = 1e-8)
})

test_that("as_survey_replicate() discards a supplied scale on an all-NA outcome frame", {
  wt <- c(2.5, 3.1, 2.8, 2.2, 3.4, 2.9, 3.6, 2.4, 3.0, 2.7)
  df <- data.frame(y1 = rep(NA_real_, 10), wt = wt)
  for (i in 1:8) {
    df[[paste0("repwt_", i)]] <- wt * (0.9 + i / 100)
  }
  repwt_cols <- paste0("repwt_", 1:8)
  expect_warning(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK2",
      scale = 0.6
    ),
    class = "surveycore_warning_replicate_arg_ignored"
  )
  expect_equal(d@variables$scale, 1, tolerance = 1e-8)
  expect_true(all(is.na(d@data$y1)))
})

test_that("as_survey_replicate() keeps a supplied scale for JK1, JKn, bootstrap and other", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  for (ty in c("JK1", "JKn", "bootstrap", "other")) {
    expect_no_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        scale = 0.6,
        rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
      )
    )
    expect_equal(d@variables$scale, 0.6, tolerance = 1e-8)
  }
})

test_that("as_survey_replicate() raises no warning on any type when scale and rscales are not supplied", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "Fay",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (ty in types) {
    expect_no_warning(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        rho = if (identical(ty, "Fay")) 0.3 else NULL,
        rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
      )
    )
  }
})

test_that("as_survey_replicate() treats an explicit NULL scale and rscales as not supplied", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  for (ty in c("BRR", "JK2", "ACS", "successive-difference")) {
    expect_no_warning(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        scale = NULL,
        rscales = NULL
      )
    )
  }
})

test_that("as_survey_replicate() builds JKn with rscales and stores scale 1", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_no_condition(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn",
      rscales = rep(1, 20)
    )
  )
  expect_equal(d@variables$scale, 1, tolerance = 1e-8)
})

test_that("as_survey_replicate() discards a supplied rscales for JK2, ACS and successive-difference", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  for (ty in c("JK2", "ACS", "successive-difference")) {
    expect_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        rscales = rep(0.5, 20)
      ),
      class = "surveycore_warning_replicate_arg_ignored"
    )
    d_plain <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = ty
    )
    expect_null(d@variables$rscales)
    expect_identical(d@variables, d_plain@variables)
    expect_equal(
      get_means(d, y1, variance = "se")$se,
      get_means(d_plain, y1, variance = "se")$se,
      tolerance = 1e-8
    )
  }
})

test_that("as_survey_replicate() discard warning names scale and rscales together", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_snapshot(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK2",
      scale = 0.6,
      rscales = rep(0.5, 20)
    )
  )
})

test_that("as_survey_replicate() discard warning names rscales alone", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_snapshot(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "ACS",
      rscales = rep(0.5, 20)
    )
  )
})

test_that("as_survey_replicate() raises one discard warning for scale and rscales together", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  own_scale <- c(
    "JK2" = 1,
    "ACS" = 4 / 20,
    "successive-difference" = 4 / 20
  )
  for (ty in names(own_scale)) {
    w <- testthat::capture_warnings(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        scale = 0.6,
        rscales = rep(0.5, 20)
      )
    )
    expect_length(w, 1L)
    expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
    expect_null(d@variables$rscales)
  }
})

test_that("as_survey_replicate() discards scale and rscales by the closed type sets", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  build <- function(ty) {
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = ty,
      rho = if (identical(ty, "Fay")) 0.3 else NULL,
      scale = 0.6,
      rscales = rep(0.5, 20)
    )
  }
  kept <- rep(0.5, 20)
  expected <- list(
    "JK1" = list(warns = FALSE, scale = 0.6, rscales = kept),
    "JK2" = list(warns = TRUE, scale = 1, rscales = NULL),
    "JKn" = list(warns = FALSE, scale = 0.6, rscales = kept),
    "BRR" = list(warns = TRUE, scale = 1 / 20, rscales = kept),
    "Fay" = list(
      warns = FALSE,
      scale = 1 / (20 * (1 - 0.3)^2),
      rscales = kept
    ),
    "bootstrap" = list(warns = FALSE, scale = 0.6, rscales = kept),
    "ACS" = list(warns = TRUE, scale = 4 / 20, rscales = NULL),
    "successive-difference" = list(
      warns = TRUE,
      scale = 4 / 20,
      rscales = NULL
    ),
    "other" = list(warns = FALSE, scale = 0.6, rscales = kept)
  )
  for (ty in names(expected)) {
    want <- expected[[ty]]
    if (want$warns) {
      expect_warning(
        d <- build(ty),
        class = "surveycore_warning_replicate_arg_ignored"
      )
    } else {
      expect_no_warning(d <- build(ty))
    }
    expect_equal(d@variables$scale, want$scale, tolerance = 1e-8)
    if (is.null(want$rscales)) {
      expect_null(d@variables$rscales)
    } else {
      expect_identical(d@variables$rscales, want$rscales)
    }
  }
})

test_that("as_survey_replicate() rho warning carries the replicate_arg_ignored class", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  build <- function(ty) {
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = ty,
      rho = 0.3,
      rscales = if (identical(ty, "JKn")) rep(1, 20) else NULL
    )
  }
  types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (ty in types) {
    expect_warning(
      d <- build(ty),
      class = "surveycore_warning_replicate_arg_ignored"
    )
    expect_warning(
      build(ty),
      class = "surveycore_warning_rho_ignored"
    )
    expect_null(d@variables$rho)
  }
})

test_that("as_survey_replicate() raises the rho warning before the discard warning", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_snapshot(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "BRR",
      rho = 0.3,
      scale = 0.6
    )
  )
  w <- testthat::capture_warnings(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "BRR",
      rho = 0.3,
      scale = 0.6
    )
  )
  expect_length(w, 2L)
  expect_equal(d@variables$scale, 1 / 20, tolerance = 1e-8)
})

test_that("as_survey_replicate() raises the rho warning and one discard warning for scale, rscales and rho together", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  own_scale <- c(
    "JK2" = 1,
    "ACS" = 4 / 20,
    "successive-difference" = 4 / 20
  )
  for (ty in names(own_scale)) {
    w <- testthat::capture_warnings(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        scale = 0.6,
        rscales = rep(0.5, 20),
        rho = 0.3
      )
    )
    expect_length(w, 2L)
    expect_match(w[[1L]], "applies only to", fixed = TRUE)
    expect_match(
      w[[2L]],
      "have no effect for this replicate type",
      fixed = TRUE
    )
    expect_equal(d@variables$scale, own_scale[[ty]], tolerance = 1e-8)
    expect_null(d@variables$rscales)
    expect_null(d@variables$rho)
  }
})

test_that("as_survey_replicate() keeps a supplied rscales for JK1, JKn, BRR, Fay, bootstrap and other", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  for (ty in c("JK1", "JKn", "BRR", "Fay", "bootstrap", "other")) {
    expect_no_warning(
      d <- as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = ty,
        rho = if (identical(ty, "Fay")) 0.3 else NULL,
        rscales = rep(0.5, 20)
      )
    )
    expect_identical(d@variables$rscales, rep(0.5, 20))
  }
})

test_that("as_survey_replicate() builds JK2 with no rscales and raises nothing", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_no_condition(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JK2"
    )
  )
  expect_null(d@variables$rscales)
  expect_equal(d@variables$scale, 1, tolerance = 1e-8)
})

test_that("as_survey_replicate() checks rscales length before discarding it", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_no_warning(
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = "JK2",
        rscales = c(1, 1)
      ),
      class = "surveycore_error_rscales_length"
    )
  )
})

test_that("as_survey_replicate() checks rscales values before discarding them", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_no_warning(
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = tidyselect::all_of(repwt_cols),
        type = "ACS",
        rscales = c(NA_real_, rep(1, 19))
      ),
      class = "surveycore_error_rscales_na"
    )
  )
})

test_that("as_survey_replicate() refuses JKn with rscales = NULL passed explicitly", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn",
      rscales = NULL
    ),
    class = "surveycore_error_stratified_jk_rscales_unset"
  )
})

test_that("as_survey_replicate() refuses a one-row JKn frame before the JKn refusal", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "jk1",
    seed = 15
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  expect_error(
    as_survey_replicate(
      df[1, ],
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = "JKn"
    ),
    class = "surveycore_error_single_row"
  )
})

test_that("update_design() keeps the stored rho of a Fay design when the weights change", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    design = "replicate",
    type = "jkn",
    seed = 259L
  )
  df$wt2 <- df$wt * 1.05
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3
  )
  d2 <- suppressMessages(update_design(d, weights = wt2))
  expect_identical(d2@variables$weights, "wt2")
  expect_equal(d2@variables$rho, 0.3, tolerance = 1e-10)
})

test_that("as_survey_nonprob() matches as_survey_replicate() on JKn", {
  # Cross-constructor. Both defaults are 1 for JKn, so the two designs
  # return the same mean and the same standard error on one frame. Each
  # stored value is asserted against the literal 1 and never against the
  # other side (.claude/rules/testing-surveycore.md).
  #
  # The overlap with the nine-type table block above is deliberate. That
  # block pins the replicate JKn value on its own (`:1001` at this PR's
  # base). This block asserts the relationship between the two
  # constructors, which no single-side block can state.
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    n_strata = 4L,
    design = "replicate",
    type = "jkn",
    seed = 31L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  n_rep <- length(repwt_cols)
  rs <- rep(1, n_rep)

  d_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JKn",
    mse = TRUE,
    rscales = rs
  )
  d_np <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "JKn",
    mse = TRUE,
    rscales = rs
  )

  # SE/variance row, 1e-8.
  expect_equal(d_rep@variables$scale, 1, tolerance = 1e-8)
  expect_equal(d_np@variables$scale, 1, tolerance = 1e-8)

  m_rep <- get_means(d_rep, y1, variance = "se", min_cell_n = 1L)
  m_np <- get_means(d_np, y1, variance = "se", min_cell_n = 1L)

  expect_equal(m_np$mean, m_rep$mean, tolerance = 1e-10)
  expect_equal(m_np$se, m_rep$se, tolerance = 1e-8)
})

test_that("as_survey_nonprob() keeps 1/R where as_survey_replicate() moved", {
  # Cross-constructor. as_survey_replicate() moved to 1/(R-1) with issue
  # #253; as_survey_nonprob() keeps 1/R by decision D1, because survey has
  # no non-probability design class and so is not an oracle for one. On the
  # same frame the nonprob standard error is the smaller of the two, by
  # sqrt((R-1)/R). Each stored value is asserted against its own literal
  # and never against the other side.
  #
  # The overlap with two existing blocks is deliberate. The nine-type table
  # block above pins the replicate bootstrap value alone, and the block
  # titled "as_survey_nonprob() computes default scale = 1/R and rscales =
  # rep(1, R)" (`:2484` at this PR's base) pins the nonprob value alone.
  # Neither can state the relationship between the two constructors.
  df <- make_survey_data(
    n = 200,
    n_psu = 20L,
    n_strata = 4L,
    design = "replicate",
    type = "bootstrap",
    seed = 32L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  n_rep <- length(repwt_cols)

  d_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "bootstrap",
    mse = TRUE
  )
  d_np <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = all_of(repwt_cols),
    type = "bootstrap",
    mse = TRUE
  )

  # SE/variance row, 1e-8.
  expect_equal(d_rep@variables$scale, 1 / (n_rep - 1L), tolerance = 1e-8)
  expect_equal(d_np@variables$scale, 1 / n_rep, tolerance = 1e-8)

  m_rep <- get_means(d_rep, y1, variance = "se", min_cell_n = 1L)
  m_np <- get_means(d_np, y1, variance = "se", min_cell_n = 1L)

  # The scale enters the variance only, so the point estimates agree.
  expect_equal(m_np$mean, m_rep$mean, tolerance = 1e-10)
  expect_equal(
    m_np$se / m_rep$se,
    sqrt((n_rep - 1L) / n_rep),
    tolerance = 1e-8
  )
})

test_that("as_survey_replicate() builds on an all-NA outcome column", {
  # The default depends on `type` and R alone, so a column that is NA in
  # every row stores the same scale as any other frame. Both constructions
  # raise no condition and store the supplied rscales unchanged (spec E7).
  na_df <- data.frame(
    y1 = rep(NA_real_, 10),
    wt = c(2.5, 3.1, 2.8, 2.2, 3.4, 2.9, 3.6, 2.4, 3.0, 2.7)
  )
  for (i in 1:8) {
    na_df[[paste0("repwt_", i)]] <- na_df$wt * (0.9 + i / 100)
  }
  n_rep <- 8L
  rsc <- seq(0.5, 0.95, length.out = n_rep)

  expect_no_condition(
    d_jkn <- as_survey_replicate(
      na_df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn",
      rscales = rsc
    )
  )
  expect_no_condition(
    d_boot <- as_survey_replicate(
      na_df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap",
      rscales = rsc
    )
  )

  expect_true(all(is.na(d_jkn@data$y1)))
  expect_equal(d_jkn@variables$scale, 1)
  expect_equal(d_boot@variables$scale, 1 / (n_rep - 1L))
  expect_equal(d_jkn@variables$rscales, rsc)
  expect_equal(d_boot@variables$rscales, rsc)
})

test_that("as_survey_replicate() refuses a weight column mixing zeros with positives", {
  # .validate_weights() refuses any non-NA weight that is not strictly
  # positive, and it runs ahead of the scale switch, so neither type stores
  # a scale on this frame. A wholly zero column takes the other class
  # (spec E7).
  mixed <- data.frame(
    y1 = c(41.7, 38.2, 44.1, 39.9, 42.6, 40.3),
    wt = c(0, 3.1, 2.8, 0, 3.4, 2.9)
  )
  for (i in 1:4) {
    mixed[[paste0("repwt_", i)]] <- 2.5 * (0.9 + i / 100)
  }

  expect_error(
    as_survey_replicate(
      mixed,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn"
    ),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_error(
    as_survey_replicate(
      mixed,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap"
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("as_survey_replicate() stores repweights as column names (not matrix)", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 12L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  # repweights must be a character vector, not a matrix
  expect_true(is.character(d@variables$repweights))
  expect_true(all(d@variables$repweights %in% names(d@data)))
})

test_that("as_survey_replicate() stores mse as logical", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 13L)
  d1 <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    mse = TRUE
  )
  d2 <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    mse = FALSE
  )
  expect_true(d1@variables$mse)
  expect_false(d2@variables$mse)
})

# ── Replicate FPC: the column form is refused (RF-1, RF-1b) ──────────────────
# Issues #251 and #320. A bare name or a single string that names a column of
# `data` is a column, whatever the calling environment holds.

test_that("as_survey_replicate() refuses an fpc column [RF-1]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() reads a bare column name as the column when a variable shares it [RF-1]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  # A numeric variable of the same name, valid as a numeric fpc, exists in
  # this frame. The column still wins.
  fpc <- 0.1
  expect_true("fpc" %in% names(df))
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() refuses a string that names a column [RF-1]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  cnd <- expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = "fpc",
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_match(conditionMessage(cnd), "names the column", fixed = TRUE)
})

test_that("as_survey_replicate() accepts .env$ for a variable that shares a column's name", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  fpc <- 0.1
  d_env <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = .env$fpc,
    fpctype = "fraction"
  )
  d_lit <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = 0.1,
    fpctype = "fraction"
  )
  expect_identical(d_env@variables, d_lit@variables)
  expect_identical(d_env@variables$fpc_applied, "rscales")
})

test_that("as_survey_replicate() points the column refusal at a number and .env [RF-1]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  cnd <- expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_match(conditionMessage(cnd), "fpc = 0.05", fixed = TRUE)
  expect_match(conditionMessage(cnd), ".env$fpc", fixed = TRUE)
})

test_that("as_survey_replicate() refuses fpctype on its own [RF-1b]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      fpctype = "correction"
    )
  )
})

test_that("as_survey_replicate() refuses the column form before checking the type [RF-1]", {
  # The column refusal runs first, so a column fpc with a type that refuses
  # any fpc, and an fpctype alongside, still raises RF-1 and names the column.
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  cnd <- expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      fpc = fpc,
      fpctype = "correction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_match(conditionMessage(cnd), "names the column", fixed = TRUE)
})

test_that("as_survey_replicate() refuses an NA-holding fpc column before reading it [RF-1]", {
  # The refusal does not read the column: a column holding NA raises RF-1
  # and not a column-level fpc error. A name that matches no column, or a
  # tidyselect helper, is not a column: it is evaluated, and fails [RF-3c].
  df <- data.frame(
    y = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    fpc1 = c(1000L, NA_integer_, 1000L, 1000L, 1000L)
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = c(r1, r2),
      type = "JK1",
      fpc = fpc1,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_unsupported"
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = c(r1, r2),
      type = "JK1",
      fpc = no_such_column,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_invalid"
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = c(r1, r2),
      type = "JK1",
      fpc = starts_with("fpc"),
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_invalid"
  )
})

test_that("as_survey_replicate() reports a non-data-frame before reading fpc [row 1]", {
  # The column check reads names(data) only for a data frame, so a list
  # with an fpc element still raises the data-frame error first.
  expect_error(
    as_survey_replicate(
      list(x = 1:5, fpc = rep(0.1, 5)),
      weights = x,
      repweights = starts_with("r"),
      type = "JK1",
      fpc = fpc,
      fpctype = "fraction"
    ),
    class = "surveycore_error_not_data_frame"
  )
})

test_that("as_survey_replicate() accepts an explicit fpc = NULL", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_no_error(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = NULL,
      fpctype = NULL
    )
  )
  expect_null(d@variables$fpc)
  expect_null(d@variables$fpc_applied)
})

# ── Replicate FPC: a numeric fpc is folded into rscales (issue #320) ──────────

test_that("as_survey_replicate() records a numeric fpc in rscales and the two keys", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  n_rep <- 5L
  f <- seq(0.05, 0.25, length.out = n_rep)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = f,
    fpctype = "fraction"
  )
  expect_identical(length(d@variables$repweights), n_rep)
  expect_equal(d@variables$rscales, 1 - f)
  expect_identical(d@variables$fpc_applied, "rscales")
  expect_identical(d@variables$fpc_fraction, f)
  # No column is named, and the overall scale is the JK1 default.
  expect_null(d@variables$fpc)
  expect_identical(d@variables$fpctype, "fraction")
  expect_equal(d@variables$scale, (n_rep - 1) / n_rep)
})

test_that("as_survey_replicate() recycles a scalar fpc to every replicate", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "other",
    fpc = 0.1,
    fpctype = "fraction"
  )
  expect_identical(d@variables$fpc_fraction, rep(0.1, 5L))
  expect_equal(d@variables$rscales, rep(0.9, 5L))
})

test_that("as_survey_replicate() stores the same fraction for fpctype \"correction\"", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  correction <- seq(0.95, 0.75, length.out = 5L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = correction,
    fpctype = "correction"
  )
  # The correction is used as given, as survey::svrepdesign() uses it.
  expect_identical(d@variables$rscales, correction)
  expect_equal(d@variables$fpc_fraction, 1 - correction)
  expect_identical(d@variables$fpc_applied, "rscales")
})

test_that("as_survey_replicate() multiplies a supplied rscales by the correction", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  rscales <- c(0.5, 0.6, 0.7, 0.8, 0.9)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JKn",
    rscales = rscales,
    fpc = 0.2,
    fpctype = "fraction"
  )
  expect_equal(d@variables$rscales, rscales * 0.8)
})

test_that("as_survey_replicate() accepts the fpc boundary values 0 and 1", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  d_f0 <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = 0,
    fpctype = "fraction"
  )
  d_c1 <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1",
    fpc = 1,
    fpctype = "correction"
  )
  expect_identical(d_f0@variables$rscales, rep(1, 5L))
  expect_identical(d_c1@variables$rscales, rep(1, 5L))
  expect_identical(d_c1@variables$fpc_fraction, rep(0, 5L))
})

test_that("as_survey_replicate() leaves both FPC keys NULL without an fpc", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_true(all(c("fpc_applied", "fpc_fraction") %in% names(d@variables)))
  expect_null(d@variables$fpc_applied)
  expect_null(d@variables$fpc_fraction)
  expect_null(d@variables$rscales)
})

test_that("as_survey_replicate() still requires rscales for JKn when fpc is given [RS-2]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JKn",
      fpc = 0.1,
      fpctype = "fraction"
    ),
    class = "surveycore_error_stratified_jk_rscales_unset"
  )
})

# Oracle: survey::svrepdesign(fpc = , fpctype = ). Both sides get the same
# data, weights, replicate columns, type and mse, and survey gets the fpc in
# its own form: length R. Neither side gets `scale`; only JKn gets `rscales`,
# the same literal on both sides (.claude/rules/testing-surveycore.md).
fpc_oracle_check <- function(type, rscales = NULL, survey_warning = NULL) {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  n_rep <- length(repwt_cols)
  f_vec <- seq(0.05, 0.4, length.out = n_rep)
  cases <- list(
    list(fpc = 0.15, fpctype = "fraction", sv_fpc = rep(0.15, n_rep)),
    list(fpc = f_vec, fpctype = "fraction", sv_fpc = f_vec),
    list(fpc = 0.85, fpctype = "correction", sv_fpc = rep(0.85, n_rep)),
    list(fpc = 1 - f_vec, fpctype = "correction", sv_fpc = 1 - f_vec)
  )
  for (cs in cases) {
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(repwt_cols),
      type = type,
      rscales = rscales,
      fpc = cs$fpc,
      fpctype = cs$fpctype,
      mse = TRUE
    )
    build_sv <- function() {
      survey::svrepdesign(
        weights = df$wt,
        repweights = df[, repwt_cols],
        type = type,
        rscales = rscales,
        fpc = cs$sv_fpc,
        fpctype = cs$fpctype,
        mse = TRUE,
        combined.weights = TRUE,
        data = df
      )
    }
    # survey's own condition for this type, matched by message text.
    if (is.null(survey_warning)) {
      expect_no_warning(sv <- build_sv())
    } else {
      expect_warning(sv <- build_sv(), survey_warning, fixed = TRUE)
    }

    sc <- get_means(d, y1, variance = c("se", "ci"))
    sv_mean <- survey::svymean(~y1, sv)
    sv_ci <- stats::confint(sv_mean)
    expect_equal(sc$mean[[1L]], coef(sv_mean)[["y1"]], tolerance = 1e-10)
    expect_equal(
      sc$se[[1L]],
      as.numeric(survey::SE(sv_mean)),
      tolerance = 1e-8
    )
    expect_equal(sc$ci_low[[1L]], sv_ci[1L, 1L], tolerance = 1e-6)
    expect_equal(sc$ci_high[[1L]], sv_ci[1L, 2L], tolerance = 1e-6)
  }
}

test_that("as_survey_replicate() with a numeric fpc matches survey's fpc for JK1 [numerical]", {
  skip_if_not_installed("survey")
  fpc_oracle_check(
    "JK1",
    survey_warning = "scale (n-1)/n not provided: guessing n=number of replicates"
  )
})

test_that("as_survey_replicate() with a numeric fpc matches survey's fpc for JKn [numerical]", {
  skip_if_not_installed("survey")
  fpc_oracle_check("JKn", rscales = c(0.8, 0.8, 0.75, 0.75, 0.75))
})

test_that("as_survey_replicate() with a numeric fpc matches survey's fpc for other [numerical]", {
  skip_if_not_installed("survey")
  fpc_oracle_check(
    "other",
    survey_warning = "scale or rscales not specified, set to 1"
  )
})

test_that("as_survey_replicate() with rscales * (1 - f) matches survey's fpc [numerical]", {
  skip_if_not_installed("survey")
  # The by-hand route, still valid: folding the correction into rscales
  # reproduces survey::svrepdesign(fpc = , fpctype = "fraction").
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  n_rep <- length(repwt_cols)
  f <- seq(0.05, 0.4, length.out = n_rep)
  rscales <- rep((n_rep - 1) / n_rep, n_rep)

  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "JKn",
    rscales = rscales * (1 - f)
  )
  sv <- survey::svrepdesign(
    weights = df$wt,
    repweights = df[, repwt_cols],
    type = "JKn",
    rscales = rscales,
    fpc = f,
    fpctype = "fraction",
    mse = TRUE,
    combined.weights = TRUE,
    data = df
  )

  sc <- get_means(d, y1, variance = "se")
  sv_mean <- survey::svymean(~y1, sv)
  expect_equal(sc$mean[[1L]], coef(sv_mean)[["y1"]], tolerance = 1e-10)
  expect_equal(sc$se[[1L]], as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
})

# ── Replicate FPC: types and values refused (RF-2, RF-3) ─────────────────────

test_that("as_survey_replicate() refuses a numeric fpc for every type survey refuses [RF-2]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  types <- c("BRR", "Fay", "JK2", "bootstrap", "ACS", "successive-difference")
  for (ty in types) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = ty,
        rho = if (ty == "Fay") 0.5 else NULL,
        fpc = 0.1,
        fpctype = "fraction"
      ),
      class = "surveycore_error_replicate_fpc_type_unsupported"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      fpc = 0.1,
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() points a bootstrap fpc at the replicate weights [RF-2]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap",
      fpc = 0.1,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_type_unsupported"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "bootstrap",
      fpc = 0.1,
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() requires fpctype with a numeric fpc [RF-3a]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = 0.1
    ),
    class = "surveycore_error_replicate_fpc_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = 0.1
    )
  )
})

test_that("as_survey_replicate() refuses an fpctype that is not exactly one of the two strings [RF-3b]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  bad <- list("frac", c("fraction", "correction"), NA_character_, 1)
  for (ft in bad) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "JK1",
        fpc = 0.1,
        fpctype = ft
      ),
      class = "surveycore_error_replicate_fpc_invalid"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = 0.1,
      fpctype = "frac"
    )
  )
})

test_that("as_survey_replicate() wraps an fpc that fails to evaluate [RF-3c]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  cnd <- expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = no_such_variable,
      fpctype = "fraction"
    ),
    class = "surveycore_error_replicate_fpc_invalid"
  )
  # The evaluation error is kept as the parent.
  expect_true(inherits(cnd$parent, "error"))
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = no_such_variable,
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() refuses a non-numeric fpc [RF-3d]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  bad <- list("0.1", TRUE, factor("a"), matrix(0.1, 5L, 1L), list(0.1))
  for (val in bad) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "JK1",
        fpc = val,
        fpctype = "fraction"
      ),
      class = "surveycore_error_replicate_fpc_invalid"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = "0.1",
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() refuses an fpc of the wrong length [RF-3e]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  for (val in list(numeric(0), c(0.1, 0.2), rep(0.1, 6L))) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "JK1",
        fpc = val,
        fpctype = "fraction"
      ),
      class = "surveycore_error_replicate_fpc_invalid"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = c(0.1, 0.2),
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() refuses an fpc holding NA or a non-finite value [RF-3f]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  for (val in list(NA_real_, NaN, Inf, c(0.1, NA, 0.1, Inf, 0.1))) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "JK1",
        fpc = val,
        fpctype = "fraction"
      ),
      class = "surveycore_error_replicate_fpc_invalid"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = c(0.1, NA, 0.1, Inf, 0.1),
      fpctype = "fraction"
    )
  )
})

test_that("as_survey_replicate() refuses an fpc outside its range [RF-3g]", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 14L)
  cases <- list(
    list(fpc = 1, fpctype = "fraction"),
    list(fpc = -0.1, fpctype = "fraction"),
    list(fpc = 0, fpctype = "correction"),
    list(fpc = 1.2, fpctype = "correction")
  )
  for (cs in cases) {
    expect_error(
      as_survey_replicate(
        df,
        weights = wt,
        repweights = starts_with("repwt_"),
        type = "JK1",
        fpc = cs$fpc,
        fpctype = cs$fpctype
      ),
      class = "surveycore_error_replicate_fpc_invalid"
    )
  }
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = c(0.1, 1, 0.1, 1.5, 0.1),
      fpctype = "fraction"
    )
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1",
      fpc = 0,
      fpctype = "correction"
    )
  )
})

test_that("as_survey_replicate() sets fpc = NULL when not provided", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 15L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_null(d@variables$fpc)
})


# ── Error paths ───────────────────────────────────────────────────────────────

# Row 1: data not a data frame
test_that("as_survey_replicate() errors when data is not a data frame [row 1]", {
  expect_error(
    as_survey_replicate(
      list(x = 1:5),
      weights = x,
      repweights = starts_with("r"),
      type = "JK1"
    ),
    class = "surveycore_error_not_data_frame"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      list(x = 1:5),
      weights = x,
      repweights = starts_with("r"),
      type = "JK1"
    )
  )
})

# Row 2: data has 0 rows
test_that("as_survey_replicate() errors when data has 0 rows [row 2]", {
  empty_df <- data.frame(x = numeric(0), w = numeric(0), r1 = numeric(0))
  expect_error(
    as_survey_replicate(empty_df, weights = w, repweights = r1, type = "JK1"),
    class = "surveycore_error_empty_data"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(empty_df, weights = w, repweights = r1, type = "JK1")
  )
})

# Row 3: duplicate column names
test_that("as_survey_replicate() errors when data has duplicate column names [row 3]", {
  df <- data.frame(x = 1:3, r = 4:6)
  names(df) <- c("x", "x")
  expect_error(
    as_survey_replicate(df, weights = x, repweights = x, type = "JK1"),
    class = "surveycore_error_duplicate_names"
  )
})

# Row 4: data has 1 row (error — matches survey package behavior)
test_that("as_survey_replicate() errors when data has 1 row [row 4]", {
  df <- data.frame(x = 1, w = 1, r1 = 0.9)
  expect_error(
    as_survey_replicate(df, weights = w, repweights = r1, type = "JK1"),
    class = "surveycore_error_single_row"
  )
})

# Row 8: weights selects 0 columns
test_that("as_survey_replicate() errors when weights helper matches no columns [row 8]", {
  df <- make_survey_data(n = 50, n_psu = 10L, design = "replicate", seed = 16L)
  expect_error(
    as_survey_replicate(
      df,
      weights = starts_with("zzz"),
      repweights = starts_with("repwt_"),
      type = "JK1"
    ),
    class = "surveycore_error_weights_not_found"
  )
})

# Row 9: weights selects >1 column
test_that("as_survey_replicate() errors when weights expression selects multiple columns [row 9]", {
  df <- data.frame(
    y = 1:5,
    wt1 = 1:5,
    wt2 = 1:5,
    r1 = rep(1, 5),
    r2 = rep(1, 5)
  )
  expect_error(
    as_survey_replicate(
      df,
      weights = starts_with("wt"),
      repweights = starts_with("r"),
      type = "JK1"
    ),
    class = "surveycore_error_weights_multiple"
  )
})

# Row 10: weights all zero
test_that("as_survey_replicate() errors when all weights are zero [row 10]", {
  df <- data.frame(y = 1:5, wt = c(0, 0, 0, 0, 0), r1 = rep(1, 5))
  expect_error(
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1"),
    class = "surveycore_error_weights_all_zero"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
  )
})

# Row 33: weights mix non-positive values with positive ones. The
# constructor route raises it from .validate_weights(), a Layer 3 abort, so
# it takes the dual pattern.
test_that("as_survey_replicate() errors when a weight is non-positive [row 33]", {
  df <- data.frame(y = 1:5, wt = c(1, 0, 2, -1, 3), r1 = c(1, 1, 2, 1, 3))
  expect_error(
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1"),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
  )
})

test_that("as_survey_replicate() errors when a weight is Inf [row IW-1]", {
  df <- data.frame(y = 1:5, wt = c(1, Inf, 2, 1, 3), r1 = c(1, 1, 2, 1, 3))
  expect_error(
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1"),
    class = "surveycore_error_weights_nonfinite"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
  )
})

# Row 16: repweights matches 0 columns
test_that("as_survey_replicate() errors when repweights matches no columns [row 16]", {
  df <- make_survey_data(n = 50, n_psu = 10L, design = "replicate", seed = 17L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("zzz"),
      type = "JK1"
    ),
    class = "surveycore_error_repweights_empty"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("zzz"),
      type = "JK1"
    )
  )
})

# Row 17: rscales length mismatch
test_that("as_survey_replicate() errors when rscales length doesn't match n_rep [row 17]", {
  df <- make_survey_data(n = 200, n_psu = 20L, design = "replicate", seed = 18L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      rscales = c(1, 2) # wrong length
    ),
    class = "surveycore_error_rscales_length"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      rscales = c(1, 2)
    )
  )
})

# Row 18: invalid type. match.arg() raised an untyped error until issue #524;
# .match_arg_typed() now raises the class of row CR-12.
test_that("as_survey_replicate() errors when type is not a valid replicate method [row 18]", {
  df <- make_survey_data(n = 50, n_psu = 10L, design = "replicate", seed = 19L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "invalid_type"
    ),
    class = "surveycore_error_type_invalid"
  )
})


# ── Edge cases ────────────────────────────────────────────────────────────────

test_that("as_survey_replicate() with tibble input (inherits data.frame)", {
  skip_if_not_installed("tibble")
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 20L)
  tb <- tibble::as_tibble(df)
  d <- as_survey_replicate(
    tb,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_true(S7::S7_inherits(d, survey_replicate))
})

test_that("as_survey_replicate() populates all expected @variables keys", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 21L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expected_keys <- c(
    "weights",
    "repweights",
    "type",
    "scale",
    "rscales",
    "fpc",
    "fpctype",
    "fpc_applied",
    "fpc_fraction",
    "mse"
  )
  expect_true(all(expected_keys %in% names(d@variables)))
})

test_that("as_survey_replicate() stores the fpctype placeholder \"fraction\"", {
  df <- make_survey_data(n = 100, n_psu = 10L, design = "replicate", seed = 22L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  expect_identical(d@variables$fpctype, "fraction")
})


# ── Tidy-select interface ─────────────────────────────────────────────────────

test_that("as_survey_replicate() accepts starts_with() for repweights", {
  df <- make_survey_data(n = 200, n_psu = 20L, design = "replicate", seed = 23L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  expect_true(all(startsWith(d@variables$repweights, "repwt_")))
})

test_that("as_survey_replicate() accepts c() for explicit repweight columns", {
  df <- data.frame(
    y = 1:10,
    wt = rep(1, 10),
    r1 = rep(1, 10),
    r2 = rep(1, 10),
    r3 = rep(1, 10)
  )
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = c(r1, r2, r3),
    type = "JK1"
  )
  expect_identical(d@variables$repweights, c("r1", "r2", "r3"))
})

test_that("as_survey_replicate() accepts bare name for weights", {
  df <- data.frame(
    y = 1:10,
    sampling_weight = rep(1, 10),
    r1 = rep(1, 10),
    r2 = rep(1, 10)
  )
  d <- as_survey_replicate(
    df,
    weights = sampling_weight,
    repweights = starts_with("r"),
    type = "JK1"
  )
  expect_identical(d@variables$weights, "sampling_weight")
})


# ==============================================================================
# as_survey_twophase()
# ==============================================================================

# ── Happy paths ───────────────────────────────────────────────────────────────

test_that("as_survey_twophase() creates survey_twophase for minimal two-phase design", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 1L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  expect_true(S7::S7_inherits(d2, survey_twophase))
  expect_identical(d2@variables$subset, "subset")
  expect_identical(d2@variables$method, "full")
})

test_that("as_survey_twophase() creates survey_twophase with method = 'approx'", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 2L)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  d2 <- as_survey_twophase(phase1, subset = subset, method = "approx")
  expect_identical(d2@variables$method, "approx")
})

test_that("as_survey_twophase() creates survey_twophase with method = 'simple' (no clusters)", {
  # No PSUs in Phase 1 -> no 'simple' warning
  df <- make_survey_data(n = 200, design = "twophase", seed = 3L)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  d2 <- as_survey_twophase(phase1, subset = subset, method = "simple")
  expect_identical(d2@variables$method, "simple")
})

test_that("as_survey_twophase() stores Phase 2 stratification in @variables$phase2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 4L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, strata2 = strata, subset = subset)
  expect_identical(d2@variables$phase2$strata, "strata")
  expect_null(d2@variables$phase2$ids)
  expect_null(d2@variables$phase2$probs)
  expect_null(d2@variables$phase2$fpc)
})

test_that("as_survey_twophase() stores Phase 2 probs in @variables$phase2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 5L)
  # Add a fake probs2 column
  df$subsamprate <- rep(0.4, nrow(df))
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(
    phase1,
    probs2 = subsamprate,
    subset = subset,
    method = "full"
  )
  expect_identical(d2@variables$phase2$probs, "subsamprate")
})

test_that("as_survey_twophase() stores Phase 2 cluster ids in @variables$phase2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 6L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, ids2 = psu, subset = subset)
  expect_identical(d2@variables$phase2$ids, "psu")
})

test_that("as_survey_twophase() stores Phase 2 fpc in @variables$phase2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 7L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, fpc2 = fpc, subset = subset)
  expect_identical(d2@variables$phase2$fpc, "fpc")
})

test_that("as_survey_twophase() stores Phase 1 @variables in @variables$phase1", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 8L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  # Phase 1 variables preserved in nested structure
  expect_identical(d2@variables$phase1$weights, "wt")
  expect_identical(d2@variables$phase1$strata, "strata")
  expect_identical(d2@variables$phase1$ids, "psu")
  expect_true(d2@variables$phase1$nest)
})

test_that("as_survey_twophase() inherits metadata from phase1", {
  df <- make_survey_data(
    n = 200,
    design = "twophase",
    with_labels = TRUE,
    seed = 9L
  )
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  # Metadata inherited from phase1
  expect_identical(
    d2@metadata@variable_labels[["y1"]],
    "Outcome variable 1 (continuous)"
  )
})

test_that("as_survey_twophase() stores call in @call", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 10L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  expect_false(is.null(d2@call))
  expect_true(is.call(d2@call))
})

test_that("as_survey_twophase() uses @data from phase1 (no copy)", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 11L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  # @data should be the same data as phase1@data
  expect_identical(nrow(d2@data), nrow(phase1@data))
  expect_identical(names(d2@data), names(phase1@data))
})

test_that("as_survey_twophase() sets all Phase 2 variables to NULL when not provided", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 12L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  expect_null(d2@variables$phase2$ids)
  expect_null(d2@variables$phase2$strata)
  expect_null(d2@variables$phase2$probs)
  expect_null(d2@variables$phase2$fpc)
})


# ── Warning paths ─────────────────────────────────────────────────────────────

# Row 24 retired (issue #330): method = "simple" is method = "approx"
test_that("as_survey_twophase() does not warn for method = 'simple' with clustered Phase 1", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 13L)
  phase1 <- suppressWarnings(
    as_survey(df, ids = psu, weights = wt, strata = strata)
  )
  expect_no_warning(
    as_survey_twophase(phase1, subset = subset, method = "simple")
  )
})

# Warning TP-2 (issue #340): method = "full" with a weighted phase 1 and no
# fpc. The rule ignores clustering and stratification, so each of the four
# shapes below warns; the four blocks after them are the cases that must not.
test_that("as_survey_twophase() warns for a clustered, stratified phase 1 with no fpc", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 40L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  expect_warning(
    d2 <- as_survey_twophase(phase1, subset = subset, method = "full"),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
  expect_true(S7::S7_inherits(d2, survey_twophase))
  expect_identical(d2@variables$method, "full")
})

test_that("as_survey_twophase() full-no-fpc warning message", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 40L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  expect_snapshot(
    invisible(as_survey_twophase(phase1, subset = subset, method = "full"))
  )
})

test_that("as_survey_twophase() warns for a stratified, unclustered phase 1 with no fpc", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 41L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_warning(
    as_survey_twophase(phase1, subset = subset, method = "full"),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
})

test_that("as_survey_twophase() warns for a clustered, unstratified phase 1 with no fpc", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 42L)
  phase1 <- as_survey(df, ids = psu, weights = wt)
  expect_warning(
    as_survey_twophase(phase1, subset = subset, method = "full"),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
})

test_that("as_survey_twophase() warns for a weighted, unclustered, unstratified phase 1 with no fpc", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 48L)
  phase1 <- as_survey(df, weights = wt)
  expect_warning(
    as_survey_twophase(phase1, subset = subset, method = "full"),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
})

test_that("as_survey_twophase() does not warn when phase 1 has an fpc", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 43L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_no_warning(
    as_survey_twophase(phase1, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() does not warn about the phase 1 fpc for method = 'approx'", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 44L)
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  expect_no_warning(
    as_survey_twophase(phase1, subset = subset, method = "approx")
  )
})

test_that("as_survey_twophase() does not warn for an unweighted, unclustered, unstratified phase 1", {
  # No weights: the SRS fallback weight is 1 on every row, which "full"
  # treats as an iid sample
  df <- make_survey_data(n = 200, design = "twophase", seed = 45L)
  expect_warning(
    phase1 <- as_survey(df[c("y1", "subset")]),
    class = "surveycore_warning_srs_no_weights"
  )
  expect_no_warning(
    as_survey_twophase(phase1, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() does not warn for a census phase 1 (weights all 1)", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 46L)
  df$w1 <- 1
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = w1,
    strata = strata,
    nest = TRUE
  )
  expect_no_warning(
    as_survey_twophase(phase1, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() full-no-fpc warning fires at construction, not on estimates", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 47L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_warning(
    d2 <- as_survey_twophase(
      phase1,
      strata2 = strata,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
  expect_no_warning(get_means(d2, y1))
})

# Warning 26 (surveycore_warning_phase2_all_na) is retired (issue #516): an
# all-NA phase 2 design column is now refused, here for ids2 [row CR-6].
test_that("as_survey_twophase() refuses an ids2 that is all NA in the subset", {
  df <- data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    ph2_id = rep(NA_character_, 10), # all NA within phase 2 rows
    y = 1:10,
    stringsAsFactors = FALSE
  )
  phase1 <- as_survey(df, weights = wt)
  expect_error(
    as_survey_twophase(phase1, ids2 = ph2_id, subset = ph2),
    class = "surveycore_error_ids_na"
  )
})


# ── Error paths ───────────────────────────────────────────────────────────────

# Row 19: phase1 is not a survey design object
test_that("as_survey_twophase() errors when phase1 is a data.frame [row 19]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 19L)
  expect_error(
    as_survey_twophase(df, subset = subset),
    class = "surveycore_error_phase1_class"
  )
  expect_snapshot(error = TRUE, as_survey_twophase(df, subset = subset))
})

test_that("as_survey_twophase() errors when phase1 is a plain list [row 19]", {
  expect_error(
    as_survey_twophase(list(a = 1), subset = a),
    class = "surveycore_error_phase1_class"
  )
})

test_that("as_survey_twophase() accepts survey_taylor phase-1 (weights only, no ids/strata)", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 42L)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, fpc = fpc))
  tp <- as_survey_twophase(phase1, subset = subset)
  test_invariants(tp)
  expect_true(S7::S7_inherits(tp, survey_twophase))
})

test_that("as_survey_twophase() refuses a survey_replicate phase-1", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    seed = 20L
  )
  df$in_phase2 <- c(rep(TRUE, 50), rep(FALSE, 50))
  phase_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_error(
    as_survey_twophase(phase_rep, subset = in_phase2),
    class = "surveycore_error_twophase_replicate_phase1"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase_rep, subset = in_phase2)
  )
})

test_that("as_survey_twophase() refuses a replicate phase-1 of all nine types", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    seed = 20L
  )
  df$in_phase2 <- c(rep(TRUE, 50), rep(FALSE, 50))
  other_types <- c(
    "JK1",
    "JK2",
    "JKn",
    "BRR",
    "bootstrap",
    "ACS",
    "successive-difference",
    "other"
  )
  for (rep_type in other_types) {
    phase_rep <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = rep_type,
      rscales = if (identical(rep_type, "JKn")) rep(1, 5) else NULL
    )
    expect_error(
      as_survey_twophase(phase_rep, subset = in_phase2),
      class = "surveycore_error_twophase_replicate_phase1",
      label = rep_type
    )
  }
  phase_fay <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3
  )
  expect_error(
    as_survey_twophase(phase_fay, subset = in_phase2),
    class = "surveycore_error_twophase_replicate_phase1"
  )
})

test_that("as_survey_twophase() refuses a replicate phase-1 before checking subset", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10L,
    design = "replicate",
    seed = 20L
  )
  phase_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_error(
    as_survey_twophase(phase_rep),
    class = "surveycore_error_twophase_replicate_phase1"
  )
})

test_that("as_survey_twophase() refuses a Fay phase-1 with a half-rows subset", {
  df <- make_survey_data(
    n = 200,
    n_psu = 20,
    n_strata = 4,
    design = "replicate",
    type = "fay",
    seed = 15
  )
  df$half <- rep(c(TRUE, FALSE), length.out = nrow(df))
  phase_fay <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "Fay",
    rho = 0.3
  )
  expect_error(
    as_survey_twophase(phase_fay, subset = half),
    class = "surveycore_error_twophase_replicate_phase1"
  )
})

test_that("as_survey_twophase() does not refuse a survey_nonprob phase-1 as replicate", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 42L)
  phase1 <- as_survey_nonprob(df, weights = wt)
  # "approx": a nonprob phase 1 has no fpc, and under "full" it would raise
  # the issue #340 warning, which is not what this block is about
  expect_no_error(
    as_survey_twophase(phase1, subset = subset, method = "approx"),
    class = "surveycore_error_twophase_replicate_phase1"
  )
})

# Row 20: subset not provided
test_that("as_survey_twophase() errors when subset is not provided [row 20]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 21L)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1),
    class = "surveycore_error_subset_missing"
  )
  expect_snapshot(error = TRUE, as_survey_twophase(phase1))
})

# Row 21: subset selects >1 column
test_that("as_survey_twophase() errors when subset selects multiple columns [row 21]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 22L)
  # Add a second logical column with same prefix so starts_with("subset") matches both
  df$subset2 <- runif(nrow(df)) < 0.4
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, subset = starts_with("subset")),
    class = "surveycore_error_subset_multiple"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, subset = starts_with("subset"))
  )
})

# Row 22: subset column is not logical
test_that("as_survey_twophase() errors when subset column is not logical [row 22]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 23L)
  # Replace logical subset with integer
  df$phase2_int <- as.integer(df$subset)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, subset = phase2_int),
    class = "surveycore_error_subset_not_logical"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, subset = phase2_int)
  )
})

# Row 23: subset is all TRUE or all FALSE (degenerate)
test_that("as_survey_twophase() errors when subset is all TRUE [row 23]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 24L)
  df$all_true <- TRUE
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, subset = all_true),
    class = "surveycore_error_subset_degenerate"
  )
  expect_snapshot(error = TRUE, as_survey_twophase(phase1, subset = all_true))
})

test_that("as_survey_twophase() errors when subset is all FALSE [row 23]", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 25L)
  df$all_false <- FALSE
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, subset = all_false),
    class = "surveycore_error_subset_degenerate"
  )
})

# Row 23b: subset column contains NA values (hard error)
test_that("as_survey_twophase() errors for NA in subset column [row 23b]", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 30L
  )
  df$phase2_na <- df$subset
  df$phase2_na[1] <- NA
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(phase1, subset = phase2_na, method = "approx"),
    class = "surveycore_error_subset_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, subset = phase2_na, method = "approx")
  )
})

test_that("as_survey_twophase() degenerate check uses non-NA count in message [row 23]", {
  # All-TRUE case with some NAs — the NA error fires first (row 23b), then if we
  # fix the NA we'd hit degenerate. Test that subset_na error fires before degenerate.
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 31L
  )
  df$all_true <- TRUE
  df$all_true[1] <- NA
  phase1 <- as_survey(df, weights = wt, strata = strata)
  # The NA check fires first (row 23b)
  expect_error(
    as_survey_twophase(phase1, subset = all_true),
    class = "surveycore_error_subset_na"
  )
})

# Issue #414 (row TP-4): a phase 1 design whose probs2 column `p2` is 0.5
# everywhere except `value` in the first phase 2 row, or in the first phase
# 1-only row when `in_phase2 = FALSE`. A character `value` makes the whole
# column character.
probs2_phase1 <- function(value, in_phase2 = TRUE) {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df$p2 <- 0.5
  df$p2[[which(df$subset == in_phase2)[[1L]]]] <- value
  as_survey(df, weights = wt, strata = strata)
}

test_that("as_survey_twophase() refuses probs2 = 0 in phase 2 [row TP-4]", {
  phase1 <- probs2_phase1(0)
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx")
  )
})

test_that("as_survey_twophase() refuses a negative probs2 in a phase 2 row", {
  phase1 <- probs2_phase1(-0.5)
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("as_survey_twophase() refuses an Inf probs2 in a phase 2 row", {
  phase1 <- probs2_phase1(Inf)
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("as_survey_twophase() refuses an NA probs2 in a phase 2 row", {
  phase1 <- probs2_phase1(NA)
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("as_survey_twophase() refuses a NaN probs2 in a phase 2 row", {
  phase1 <- probs2_phase1(NaN)
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("as_survey_twophase() refuses a non-numeric probs2 [row TP-4]", {
  phase1 <- probs2_phase1("0.5")
  expect_error(
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx"),
    class = "surveycore_error_probs2_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx")
  )
})

test_that("as_survey_twophase() accepts a probs2 above 1", {
  phase1 <- probs2_phase1(1.5)
  d2 <- as_survey_twophase(
    phase1,
    probs2 = p2,
    subset = subset,
    method = "approx"
  )
  expect_identical(d2@variables$phase2$probs, "p2")
})

test_that("as_survey_twophase() does not check probs2 in phase 1-only rows", {
  phase1 <- probs2_phase1(0, in_phase2 = FALSE)
  d2 <- as_survey_twophase(
    phase1,
    probs2 = p2,
    subset = subset,
    method = "approx"
  )
  expect_identical(d2@variables$phase2$probs, "p2")
})

test_that("get_means() is finite with probs2 = 0 in a phase 1-only row", {
  phase1 <- probs2_phase1(0, in_phase2 = FALSE)
  d2 <- as_survey_twophase(
    phase1,
    probs2 = p2,
    subset = subset,
    method = "approx"
  )
  result <- get_means(d2, y1)
  expect_true(all(is.finite(c(result$mean, result$ci_low, result$ci_high))))
})

# Issue #486 (rows TP-6 to TP-8): a phase 1 design with a strata2 column `s2`
# (a copy of `strata`) and two fpc2 columns, `N2` (population sizes) and `f2`
# (sampling fractions). `column` is set to `value` in the first phase 2 row,
# or in the first phase 1-only row when `in_phase2 = FALSE`.
phase2_cols_phase1 <- function(column, value, in_phase2 = TRUE) {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df$s2 <- df$strata
  df$N2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = length))
  df$f2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = mean))
  df[[column]][[which(df$subset == in_phase2)[[1L]]]] <- value
  as_survey(df, weights = wt, strata = strata)
}

test_that("as_survey_twophase() refuses NA strata2 in phase 2 [row TP-6]", {
  phase1 <- phase2_cols_phase1("s2", NA)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_strata_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "approx")
  )
})

test_that("as_survey_twophase() refuses an all-NA strata2 in phase 2", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df$s2 <- NA_character_
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_strata_na"
  )
})

test_that("as_survey_twophase() refuses NA fpc2 in phase 2 [row TP-7]", {
  phase1 <- phase2_cols_phase1("N2", NA)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_fpc_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    )
  )
})

test_that("as_survey_twophase() refuses mixed-form fpc2 [row TP-8]", {
  phase1 <- phase2_cols_phase1("N2", 0.5)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_fpc_ambiguous"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    )
  )
})

test_that("as_survey_twophase() refuses one population size among fractions", {
  phase1 <- phase2_cols_phase1("f2", 50)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = f2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_fpc_ambiguous"
  )
})

test_that("as_survey_twophase() does not check fpc2 in phase 1-only rows", {
  for (value in list(NA, 0.5)) {
    phase1 <- phase2_cols_phase1("N2", value, in_phase2 = FALSE)
    d2 <- as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    )
    expect_identical(d2@variables$phase2$fpc, "N2")
  }
})

# Issues #516, #520, #521 and #522 (rows CR-6 to CR-10): the two-phase inputs
# of the constructor refusal sweep. Each block names its row in
# plans/survey-parity/constructor-refusals.md and survey's message.
# phase2_cols_phase1() leaves the `psu` column out of phase 1, so it can serve
# as ids2.

test_that("as_survey_twophase() refuses NA ids2 in phase 2 [row CR-6]", {
  # Sweep row W19. survey: "missing values in `id'".
  phase1 <- phase2_cols_phase1("psu", NA)
  expect_error(
    as_survey_twophase(phase1, ids2 = psu, subset = subset, method = "full"),
    class = "surveycore_error_ids_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, ids2 = psu, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() does not check ids2 in phase 1-only rows", {
  phase1 <- phase2_cols_phase1("psu", NA, in_phase2 = FALSE)
  d2 <- as_survey_twophase(
    phase1,
    ids2 = psu,
    subset = subset,
    method = "approx"
  )
  expect_identical(d2@variables$phase2$ids, "psu")
})

test_that("as_survey_twophase() refuses an empty strata2 stratum [row CR-7]", {
  # Sweep row W06. survey: "Some phase-2 strata have zero sampling fraction".
  phase1 <- phase2_cols_phase1("s2", "zz", in_phase2 = FALSE)
  expect_error(
    as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full"),
    class = "surveycore_error_phase2_stratum_empty"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() refuses an empty strata2 stratum (approx)", {
  phase1 <- phase2_cols_phase1("s2", "zz", in_phase2 = FALSE)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_phase2_stratum_empty"
  )
})

test_that("as_survey_twophase() refuses NA strata2 in a phase 1-only row", {
  # Issue #515. survey: "Some phase-2 strata have zero sampling fraction".
  phase1 <- phase2_cols_phase1("s2", NA, in_phase2 = FALSE)
  expect_error(
    as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full"),
    class = "surveycore_error_strata_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full")
  )
})

test_that("as_survey_twophase() refuses NA in a generated-name strata2", {
  # The validator lets ..surveycore_strata2.. hold NA off phase 2 for
  # from_svydesign() (#515). The constructor refuses it under any name.
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df[["..surveycore_strata2.."]] <- df$strata
  df[["..surveycore_strata2.."]][[which(!df$subset)[[1L]]]] <- NA
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = `..surveycore_strata2..`,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_strata_na"
  )
})

test_that("as_survey_twophase() refuses a zero fpc2 in phase 2 [row CR-8]", {
  # Sweep row W17. survey: "Must have all fpc>=1 or all fpc<=1".
  phase1 <- phase2_cols_phase1("N2", 0)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_fpc_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    )
  )
})

test_that("as_survey_twophase() refuses a negative fpc2 [row CR-8]", {
  # Sweep row W16. survey: "Must have all fpc>=1 or all fpc<=1".
  phase1 <- phase2_cols_phase1("N2", -10)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_fpc_nonpositive"
  )
})

test_that("as_survey_twophase() refuses fpc2 below the count [row CR-9]", {
  # Sweep row W15. survey: "FPC implies >100% sampling in some strata".
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df$s2 <- df$strata
  df$N2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = length))
  df$N2[df$strata == df$strata[[1L]]] <- 2
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_fpc_smaller_than_n"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    )
  )
})

test_that("as_survey_twophase() counts ids2 clusters, not rows, against fpc2", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 41L
  )
  df$s2 <- df$strata
  # The population size is the stratum's count of phase 2 clusters, which is
  # below its count of phase 2 rows.
  n_clusters <- tapply(df$psu[df$subset], df$strata[df$subset], function(p) {
    length(unique(p))
  })
  n_rows <- tapply(df$psu[df$subset], df$strata[df$subset], length)
  expect_true(all(n_clusters < n_rows))
  df$N2 <- as.numeric(n_clusters[as.character(df$strata)])
  phase1 <- as_survey(df, weights = wt, strata = strata)
  d2 <- as_survey_twophase(
    phase1,
    ids2 = psu,
    strata2 = s2,
    fpc2 = N2,
    subset = subset,
    method = "approx"
  )
  expect_identical(d2@variables$phase2$fpc, "N2")
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_fpc_smaller_than_n"
  )
})

test_that("as_survey_twophase() refuses a character fpc2 [row CR-10]", {
  # Sweep row W18. survey: "Weights not supplied and can't be computed from
  # fpc."
  phase1 <- phase2_cols_phase1("N2", "50")
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_fpc_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = s2,
      fpc2 = N2,
      subset = subset,
      method = "full"
    )
  )
})


# ── Edge cases ────────────────────────────────────────────────────────────────

# Issue #338: the two-phase variance reads one phase 2 stage, so a
# multi-stage ids2 used to build and get a standard error from its first stage
# alone. It is now refused. This block replaces the one that asserted a
# two-column ids2 was stored. Phase 1 carries an fpc, so the
# surveycore_warning_twophase_full_no_fpc warning (issue #340) cannot fire.
multistage_phase1 <- function() {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  df$rowid <- seq_len(nrow(df))
  as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
}

test_that("as_survey_twophase() refuses a multi-stage ids2", {
  phase1 <- multistage_phase1()
  expect_error(
    as_survey_twophase(
      phase1,
      ids2 = c(psu, rowid),
      strata2 = strata,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      ids2 = c(psu, rowid),
      strata2 = strata,
      subset = subset,
      method = "full"
    )
  )
})

test_that("as_survey_twophase() refuses a multi-stage ids2 for method = \"approx\"", {
  phase1 <- multistage_phase1()
  expect_error(
    as_survey_twophase(
      phase1,
      ids2 = c(psu, rowid),
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
})

test_that("as_survey_twophase() refuses a multi-stage ids2 selected by tidyselect helper", {
  phase1 <- multistage_phase1()
  expect_error(
    as_survey_twophase(
      phase1,
      ids2 = tidyselect::all_of(c("psu", "rowid")),
      subset = subset
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
})

test_that("as_survey_twophase() still builds with a single-column ids2", {
  d2 <- as_survey_twophase(multistage_phase1(), ids2 = psu, subset = subset)
  expect_identical(d2@variables$phase2$ids, "psu")
})

test_that("as_survey_twophase() preserves all Phase 1 data columns in @data", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 27L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  # All original columns must be in @data (none dropped)
  expect_true(all(names(df) %in% names(d2@data)))
})

test_that("as_survey_twophase() subset with only 1 TRUE row is valid (not degenerate)", {
  df <- data.frame(
    id = 1:20,
    wt = rep(2, 20),
    fpc = rep(20, 20),
    strata = rep(c("A", "B"), 10),
    in_phase2 = c(TRUE, rep(FALSE, 19)),
    y = rnorm(20)
  )
  phase1 <- as_survey(df, weights = wt, strata = strata, fpc = fpc)
  # 1 TRUE and 19 FALSE — not degenerate
  d2 <- as_survey_twophase(phase1, subset = in_phase2)
  expect_true(S7::S7_inherits(d2, survey_twophase))
})

test_that("as_survey_twophase() with method = 'full' and strata2 does not produce unsupported warning", {
  # Providing strata2 is valid Phase 2 design info for method = 'full'
  df <- make_survey_data(n = 200, design = "twophase", seed = 28L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  expect_no_warning(
    as_survey_twophase(
      phase1,
      strata2 = strata,
      subset = subset,
      method = "full"
    )
  )
})

test_that("as_survey_twophase() populates all expected @variables keys", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 29L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  expected_keys <- c("phase1", "phase2", "subset", "method")
  expect_true(all(expected_keys %in% names(d2@variables)))
})


# ── Tidy-select interface ─────────────────────────────────────────────────────

test_that("as_survey_twophase() accepts bare name for subset", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 30L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, subset = subset)
  expect_identical(d2@variables$subset, "subset")
})

test_that("as_survey_twophase() accepts bare name for strata2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 31L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, strata2 = strata, subset = subset)
  expect_identical(d2@variables$phase2$strata, "strata")
})

test_that("as_survey_twophase() accepts bare name for ids2", {
  df <- make_survey_data(n = 200, design = "twophase", seed = 32L)
  phase1 <- suppressWarnings(
    as_survey(df, weights = wt, strata = strata, fpc = fpc)
  )
  d2 <- as_survey_twophase(phase1, ids2 = psu, subset = subset)
  expect_identical(d2@variables$phase2$ids, "psu")
})


# ── Coverage: as_survey() probs error paths ──────────────────────────────────

test_that("as_survey() errors when probs expression matches no columns", {
  df <- data.frame(x = 1:5, wt = 1:5)
  expect_error(
    suppressWarnings(as_survey(
      df,
      probs = tidyselect::starts_with("nonexistent_xyz")
    )),
    class = "surveycore_error_weights_not_found"
  )
})

test_that("as_survey() errors when probs expression selects multiple columns", {
  df <- data.frame(x = 1:5, prob1 = rep(0.1, 5), prob2 = rep(0.2, 5))
  expect_error(
    suppressWarnings(as_survey(df, probs = starts_with("prob"))),
    class = "surveycore_error_weights_multiple"
  )
})


# ── Coverage: as_survey_twophase() additional error paths ────────────────────

test_that("as_survey_twophase() errors when subset matches 0 columns", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 90L)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(
      phase1,
      subset = tidyselect::starts_with("nonexistent_xyz")
    ),
    class = "surveycore_error_subset_missing"
  )
})

test_that("as_survey_twophase() errors when strata2 selects multiple columns", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 91L)
  df$st2a <- df$strata
  df$st2b <- df$strata
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, strata2 = starts_with("st2"), subset = subset),
    class = "surveycore_error_strata_multiple"
  )
})

test_that("as_survey_twophase() errors when probs2 selects multiple columns", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 92L)
  df$prob2a <- runif(nrow(df), 0.3, 0.8)
  df$prob2b <- runif(nrow(df), 0.3, 0.8)
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, probs2 = starts_with("prob2"), subset = subset),
    class = "surveycore_error_weights_multiple"
  )
})

test_that("as_survey_twophase() errors when fpc2 selects multiple columns", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 93L)
  df$fpc2a <- rep(1000L, nrow(df))
  df$fpc2b <- rep(2000L, nrow(df))
  phase1 <- suppressWarnings(as_survey(df, weights = wt, strata = strata))
  expect_error(
    as_survey_twophase(phase1, fpc2 = starts_with("fpc2"), subset = subset),
    class = "surveycore_error_fpc_multiple"
  )
})


# ── Coverage: zero-length guards (bugs fixed) ─────────────────────────────────

test_that("as_survey() errors when strata expression matches no columns", {
  df <- data.frame(x = 1:10, wt = rep(1, 10))
  expect_error(
    as_survey(
      df,
      weights = wt,
      strata = tidyselect::starts_with("nonexistent_xyz")
    ),
    class = "surveycore_error_strata_not_found"
  )
})

test_that("as_survey() errors when fpc expression matches no columns", {
  df <- data.frame(x = 1:10, wt = rep(1, 10))
  expect_error(
    suppressWarnings(as_survey(
      df,
      weights = wt,
      fpc = tidyselect::starts_with("nonexistent_xyz")
    )),
    class = "surveycore_error_fpc_not_found"
  )
})


# ==============================================================================
# as_survey_nonprob() tests
# ==============================================================================

# ── Happy paths ────────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() creates a survey_nonprob object", {
  df <- data.frame(y = rnorm(100), cal_wt = runif(100, 0.5, 2))
  d <- as_survey_nonprob(df, weights = cal_wt)
  test_invariants(d)
  expect_true(S7::S7_inherits(d, survey_nonprob))
  expect_equal(d@variables$weights, "cal_wt")
})

test_that("as_survey_nonprob() stores calibration provenance object", {
  df <- data.frame(y = rnorm(50), w = runif(50, 1, 3))
  cal <- list(targets = list(age = c(0.3, 0.4, 0.3)), method = "raking")
  d <- as_survey_nonprob(df, weights = w, calibration = cal)
  expect_identical(d@calibration, cal)
})

test_that("as_survey_nonprob() calibration is NULL when not supplied", {
  df <- data.frame(y = 1:20, w = rep(1, 20))
  d <- as_survey_nonprob(df, weights = w)
  expect_null(d@calibration)
})

test_that("as_survey_nonprob() stores its unevaluated call in @call", {
  df <- data.frame(y = 1:20, w = rep(1, 20))
  d <- as_survey_nonprob(df, weights = w)
  expect_true(is.call(d@call))
  expect_identical(d@call[[1L]], quote(as_survey_nonprob))
  expect_identical(d@call$weights, quote(w))
})

test_that("as_survey_nonprob() extracts haven variable labels", {
  df <- data.frame(y = 1:50, w = rep(1, 50))
  attr(df$y, "label") <- "Outcome variable"
  d <- as_survey_nonprob(df, weights = w)
  expect_equal(d@metadata@variable_labels[["y"]], "Outcome variable")
})

test_that("as_survey_nonprob() is a subclass of survey_base", {
  df <- data.frame(y = 1:30, w = rep(1.5, 30))
  d <- as_survey_nonprob(df, weights = w)
  expect_true(S7::S7_inherits(d, survey_base))
})

# ── @variables structure ───────────────────────────────────────────────────────

test_that("as_survey_nonprob() @variables has weights and probs_provided keys", {
  df <- data.frame(y = 1:10, w = rep(2, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_true("weights" %in% names(d@variables))
  expect_true("probs_provided" %in% names(d@variables))
})

test_that("as_survey_nonprob() @variables$probs_provided is always FALSE", {
  df <- data.frame(y = 1:10, w = rep(2, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_false(d@variables$probs_provided)
})

# ── Error paths ────────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() rejects non-data-frame input", {
  expect_error(
    as_survey_nonprob(list(y = 1:10, w = rep(1, 10)), weights = w),
    class = "surveycore_error_not_data_frame"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(list(y = 1:10, w = rep(1, 10)), weights = w)
  )
})

test_that("as_survey_nonprob() rejects empty data", {
  empty <- data.frame(y = numeric(0), w = numeric(0))
  expect_error(
    as_survey_nonprob(empty, weights = w),
    class = "surveycore_error_empty_data"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(empty, weights = w)
  )
})

test_that("as_survey_nonprob() rejects duplicate column names", {
  df <- data.frame(y = 1:5, w = rep(1, 5), w = rep(2, 5), check.names = FALSE)
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_duplicate_names"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w)
  )
})

test_that("as_survey_nonprob() rejects missing weights argument", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  expect_error(
    as_survey_nonprob(df),
    class = "surveycore_error_weights_missing"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df)
  )
})

test_that("as_survey_nonprob() rejects weights selecting multiple columns", {
  df <- data.frame(y = 1:10, w1 = rep(1, 10), w2 = rep(1, 10))
  expect_error(
    as_survey_nonprob(df, weights = c(w1, w2)),
    class = "surveycore_error_weights_multiple"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = c(w1, w2))
  )
})

test_that("as_survey_nonprob() rejects non-positive weights", {
  df <- data.frame(y = 1:5, w = c(1, 0, 1, 1, 1))
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w)
  )
})

test_that("as_survey_nonprob() rejects an Inf weight [row IW-1]", {
  df <- data.frame(y = 1:5, w = c(1, 1, Inf, 1, 1))
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_weights_nonfinite"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w)
  )
})

# ── Warning paths ──────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() errors for single-row data", {
  df <- data.frame(y = 1, w = 1)
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_single_row"
  )
})

# ── Estimation ─────────────────────────────────────────────────────────────────

test_that("get_means() returns SRS-based estimate for survey_nonprob", {
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  d <- as_survey_nonprob(df, weights = w)
  expect_warning(
    result <- get_means(d, y, variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  test_result_invariants(result, "survey_means")
  expect_identical(names(meta(result)$x), "y")
  expect_true(is.numeric(result$mean[[1L]]))
  expect_true(is.numeric(result$se[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_totals() returns SRS-based estimate for survey_nonprob", {
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  d <- as_survey_nonprob(df, weights = w)
  expect_warning(
    result <- get_totals(d, y, variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  test_result_invariants(result, "survey_totals")
  expect_identical(names(meta(result)$x), "y")
  expect_true(is.numeric(result$total[[1L]]))
  expect_true(is.numeric(result$se[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

# ── Print ──────────────────────────────────────────────────────────────────────

test_that("print() works for survey_nonprob and returns x invisibly", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  out <- withVisible(print(d))
  expect_false(out$visible)
  expect_true(S7::S7_inherits(out$value, survey_nonprob))
})

test_that("summary() works for survey_nonprob and returns x invisibly", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  out <- withVisible(summary(d))
  expect_false(out$visible)
  expect_true(S7::S7_inherits(out$value, survey_nonprob))
})

# ── Snapshot tests: print() and summary() output ───────────────────────────────

test_that("print() produces correct output for survey_nonprob (default)", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(print(d))
})

test_that("print(d, full = TRUE) produces correct output for survey_nonprob", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(print(d, full = TRUE))
})

test_that("print(d, design_info = TRUE) produces correct output for survey_nonprob", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(print(d, design_info = TRUE))
})

test_that("print(d, weights_info = TRUE) produces correct output for survey_nonprob", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(print(d, weights_info = TRUE))
})

test_that("print(d, metadata_info = TRUE) produces correct output for survey_nonprob", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  attr(df$y, "label") <- "Outcome variable"
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(print(d, metadata_info = TRUE))
})

test_that("summary() produces correct output for survey_nonprob", {
  df <- data.frame(y = 1:10, w = rep(1, 10))
  d <- as_survey_nonprob(df, weights = w)
  expect_snapshot(summary(d))
})

# ── Layer 1 (S7 validator) tests ───────────────────────────────────────────────
# These bypass the constructor and call survey_nonprob() directly to test
# the S7 class validator in isolation.

test_that("survey_nonprob validator rejects missing weight column in @data", {
  expect_error(
    survey_nonprob(
      data = data.frame(y = 1:5),
      variables = list(
        weights = "nonexistent_col",
        probs_provided = FALSE,
        ids = NULL,
        strata = NULL,
        fpc = NULL,
        nest = FALSE,
        visible_vars = NULL
      )
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_nonprob validator rejects all-NA weight column", {
  df <- data.frame(y = 1:5, w = NA_real_)
  expect_error(
    survey_nonprob(
      data = df,
      variables = list(
        weights = "w",
        probs_provided = FALSE,
        ids = NULL,
        strata = NULL,
        fpc = NULL,
        nest = FALSE,
        visible_vars = NULL
      )
    ),
    class = "surveycore_error_weights_all_zero"
  )
})

test_that("survey_nonprob validator rejects negative weights", {
  df <- data.frame(y = 1:5, w = c(1, -1, 1, 1, 1))
  expect_error(
    survey_nonprob(
      data = df,
      variables = list(
        weights = "w",
        probs_provided = FALSE,
        ids = NULL,
        strata = NULL,
        fpc = NULL,
        nest = FALSE,
        visible_vars = NULL
      )
    ),
    class = "surveycore_error_weights_negative"
  )
})

# ── Numerical correctness tests ────────────────────────────────────────────────

test_that("get_means() returns analytically correct weighted mean and SRS SE for survey_nonprob", {
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  d <- as_survey_nonprob(df, weights = w)

  # Weighted mean: sum(y * w) / sum(w)
  expected_mean <- sum(df$y * df$w) / sum(df$w)

  # SRS variance of weighted mean via Taylor linearization (each row = own PSU,
  # one stratum, no FPC): z_i = w_i * (y_i - ybar_w) / sum(w)
  # V = (n / (n-1)) * sum(z_i^2)  [sum(z_i) = 0 so centering is free]
  n <- nrow(df)
  z <- df$w * (df$y - expected_mean) / sum(df$w)
  expected_se <- sqrt((n / (n - 1L)) * sum(z^2))

  expect_warning(
    result <- get_means(d, y, variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  expect_equal(result$mean[[1L]], expected_mean, tolerance = 1e-10)
  expect_equal(result$se[[1L]], expected_se, tolerance = 1e-8)
})

test_that("get_totals() returns analytically correct weighted total and SRS SE for survey_nonprob", {
  df <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  d <- as_survey_nonprob(df, weights = w)

  # Weighted total: sum(y * w)
  expected_total <- sum(df$y * df$w)

  # SRS variance of weighted total via Taylor linearization:
  # z_i = y_i * w_i  (what .svy_recvar receives for the total)
  # V = (n / (n-1)) * sum((z_i - mean(z))^2)
  n <- nrow(df)
  z <- df$y * df$w
  expected_se <- sqrt((n / (n - 1L)) * sum((z - mean(z))^2))

  expect_warning(
    result <- get_totals(d, y, variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  expect_equal(result$total[[1L]], expected_total, tolerance = 1e-10)
  expect_equal(result$se[[1L]], expected_se, tolerance = 1e-8)
})

test_that("get_means() matches survey::svymean() for survey_nonprob [numerical]", {
  skip_if_not_installed("survey")

  set.seed(42)
  df <- data.frame(y = rnorm(200), w = runif(200, 0.5, 2.5))

  d_sc <- as_survey_nonprob(df, weights = w)
  d_sv <- survey::svydesign(ids = ~1, weights = ~w, data = df)

  sc_est <- get_means(d_sc, y, variance = c("se", "ci"))
  sv_est <- survey::svymean(~y, d_sv)

  expect_equal(sc_est$mean[[1L]], coef(sv_est)[["y"]], tolerance = 1e-10)
  expect_equal(
    sc_est$se[[1L]],
    as.numeric(survey::SE(sv_est)),
    tolerance = 1e-8
  )
})

test_that("get_totals() matches survey::svytotal() for survey_nonprob [numerical]", {
  skip_if_not_installed("survey")

  set.seed(42)
  df <- data.frame(y = rnorm(200), w = runif(200, 0.5, 2.5))

  d_sc <- as_survey_nonprob(df, weights = w)
  d_sv <- survey::svydesign(ids = ~1, weights = ~w, data = df)

  sc_est <- get_totals(d_sc, y, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~y, d_sv)

  expect_equal(sc_est$total[[1L]], coef(sv_est)[["y"]], tolerance = 1e-10)
  expect_equal(
    sc_est$se[[1L]],
    as.numeric(survey::SE(sv_est)),
    tolerance = 1e-8
  )
})

# ── Edge cases ─────────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() rejects non-numeric weight column", {
  df <- data.frame(y = 1:5, w = letters[1:5])
  expect_error(
    as_survey_nonprob(df, weights = w),
    class = "surveycore_error_weights_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w)
  )
})

test_that("get_means() with na.rm = FALSE propagates NA for survey_nonprob", {
  df <- data.frame(y = c(1, NA, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  d <- as_survey_nonprob(df, weights = w)
  expect_warning(
    result <- get_means(d, y, variance = "se", na.rm = FALSE),
    class = "surveycore_warning_small_cell"
  )
  expect_true(is.na(result$mean[[1L]]))
  expect_true(is.na(result$se[[1L]]))
})

test_that("get_means() with na.rm = TRUE correctly excludes NA rows for survey_nonprob", {
  df_full <- data.frame(y = c(1, 2, 3, 4, 5), w = c(2, 1, 2, 1, 2))
  df_missing <- data.frame(y = c(1, NA, 3, 4, 5), w = c(2, 1, 2, 1, 2))

  d_full <- as_survey_nonprob(df_full, weights = w)
  d_missing <- as_survey_nonprob(df_missing, weights = w)

  expect_warning(
    result_full <- get_means(d_full, y, variance = NULL, na.rm = TRUE),
    class = "surveycore_warning_small_cell"
  )
  expect_warning(
    result_missing <- get_means(d_missing, y, variance = NULL, na.rm = TRUE),
    class = "surveycore_warning_small_cell"
  )

  # na.rm = TRUE should drop row 2 and compute mean over rows 1, 3, 4, 5
  df_complete <- df_missing[!is.na(df_missing$y), ]
  expected_mean <- sum(df_complete$y * df_complete$w) / sum(df_complete$w)

  expect_equal(result_missing$mean[[1L]], expected_mean, tolerance = 1e-10)
  # Result with NA row excluded must differ from the full-data result
  expect_false(isTRUE(all.equal(
    result_missing$mean[[1L]],
    result_full$mean[[1L]]
  )))
})

test_that("get_means() on survey_nonprob leaves out units with an NA weight", {
  # Issue #413. Raked panels sometimes give excluded units an NA weight.
  # Before #413 the design built and get_means() returned NA. With
  # na_weights = "allow" the units are dropped, so the estimate equals the
  # one from a frame without them.
  df <- data.frame(y = c(1, 2, 3, 4, 5, 6), w = c(2, NA, 2, 1, 2, 3))
  d <- as_survey_nonprob(df, weights = w, na_weights = "allow")
  d_kept <- as_survey_nonprob(df[-2L, ], weights = w)
  res <- get_means(d, y, variance = c("se", "ci"), min_cell_n = 0L)
  ref <- get_means(d_kept, y, variance = c("se", "ci"), min_cell_n = 0L)
  expect_equal(res$mean, (2 * 1 + 2 * 3 + 1 * 4 + 2 * 5 + 3 * 6) / 10)
  expect_equal(res$mean, ref$mean, tolerance = 1e-10)
  expect_equal(res$se, ref$se, tolerance = 1e-8)
  expect_equal(res$ci_low, ref$ci_low, tolerance = 1e-6)
  expect_equal(res$ci_high, ref$ci_high, tolerance = 1e-6)
})


# ==============================================================================
# as_survey_nonprob() — repweights and bootstrap arguments
# ==============================================================================

# ── Happy paths ────────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() with repweights stores 5 keys in @variables", {
  set.seed(1)
  n <- 50
  df <- data.frame(
    y = rnorm(n),
    w = runif(n, 0.5, 2),
    rw1 = runif(n, 0.4, 2.1),
    rw2 = runif(n, 0.4, 2.1),
    rw3 = runif(n, 0.4, 2.1)
  )
  d <- as_survey_nonprob(
    df,
    weights = w,
    repweights = starts_with("rw"),
    type = "bootstrap"
  )
  expect_identical(d@variables$repweights, c("rw1", "rw2", "rw3"))
  expect_identical(d@variables$type, "bootstrap")
  expect_equal(d@variables$scale, 1 / 3)
  expect_identical(d@variables$rscales, rep(1, 3))
  expect_true(isTRUE(d@variables$mse))
})

test_that("as_survey_nonprob() stores reference_sample in @reference_sample", {
  set.seed(2)
  df_np <- data.frame(y = rnorm(30), w = runif(30, 0.5, 2))
  df_ref <- make_survey_data(n = 100, seed = 42)
  d_ref <- as_survey(df_ref, ids = psu, weights = wt, strata = strata)

  d <- as_survey_nonprob(df_np, weights = w, reference_sample = d_ref)
  expect_true(S7::S7_inherits(d@reference_sample, survey_taylor))
})

test_that("as_survey_nonprob() accepts valid calibration provenance + repweights", {
  set.seed(3)
  n <- 40
  df <- data.frame(
    y = rnorm(n),
    w = runif(n, 0.5, 2),
    rw1 = runif(n, 0.4, 2.1),
    rw2 = runif(n, 0.4, 2.1)
  )
  cal <- list(bootstrap = TRUE, R = 2L, method = "bootstrap_raking")
  d <- as_survey_nonprob(
    df,
    weights = w,
    repweights = starts_with("rw"),
    type = "bootstrap",
    calibration = cal
  )
  expect_identical(d@calibration, cal)
  expect_identical(d@variables$repweights, c("rw1", "rw2"))
})

test_that("as_survey_nonprob() computes default scale = 1/R and rscales = rep(1, R)", {
  set.seed(4)
  n <- 40
  df <- data.frame(
    y = rnorm(n),
    w = runif(n, 0.5, 2),
    rw1 = runif(n, 0.4, 2.1),
    rw2 = runif(n, 0.4, 2.1),
    rw3 = runif(n, 0.4, 2.1),
    rw4 = runif(n, 0.4, 2.1)
  )
  d <- as_survey_nonprob(
    df,
    weights = w,
    repweights = starts_with("rw"),
    type = "bootstrap"
  )
  expect_equal(d@variables$scale, 1 / 4)
  expect_identical(d@variables$rscales, rep(1, 4))
})

test_that("as_survey_nonprob() with no repweights has all 5 keys as NULL", {
  df <- data.frame(y = 1:20, w = rep(1, 20))
  d <- as_survey_nonprob(df, weights = w)
  expect_null(d@variables$repweights)
  expect_null(d@variables$type)
  expect_null(d@variables$scale)
  expect_null(d@variables$rscales)
  expect_null(d@variables$mse)
})

test_that("as_survey_nonprob(df, weights = w) still works (backward compat)", {
  df <- data.frame(y = 1:20, w = rep(1.5, 20))
  d <- as_survey_nonprob(df, weights = w)
  expect_true(S7::S7_inherits(d, survey_nonprob))
  expect_identical(d@variables$weights, "w")
})

# ── Error paths ────────────────────────────────────────────────────────────────

test_that("as_survey_nonprob() rejects repweights selecting 0 columns", {
  df <- data.frame(y = 1:20, w = rep(1, 20))
  expect_error(
    as_survey_nonprob(df, weights = w, repweights = starts_with("rw")),
    class = "surveycore_error_repweights_empty"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w, repweights = starts_with("rw"))
  )
})

test_that("as_survey_nonprob() rejects repweights selecting exactly 1 column", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20))
  expect_error(
    as_survey_nonprob(df, weights = w, repweights = rw1),
    class = "surveycore_error_repweights_single"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w, repweights = rw1)
  )
})

test_that("as_survey_nonprob() rejects type != 'bootstrap' (legacy — superseded by NB-1 blocks)", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  expect_error(
    as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), type = "BRR"),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), type = "BRR")
  )
})

test_that("as_survey_nonprob() rejects rscales length mismatch", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  expect_error(
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, 1, 1)
    ),
    class = "surveycore_error_rscales_length"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, 1, 1)
    )
  )
})

test_that("as_survey_nonprob() rejects rscales with NA values", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  expect_error(
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, NA_real_)
    ),
    class = "surveycore_error_rscales_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, NA_real_)
    )
  )
})

test_that("as_survey_nonprob() rejects rscales with negative values", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  expect_error(
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, -0.5)
    ),
    class = "surveycore_error_rscales_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      rscales = c(1, -0.5)
    )
  )
})

test_that("as_survey_nonprob() rejects reference_sample that is not survey_taylor", {
  df <- data.frame(y = 1:20, w = rep(1, 20))
  expect_error(
    as_survey_nonprob(df, weights = w, reference_sample = data.frame(x = 1:5)),
    class = "surveycore_error_reference_sample_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = w, reference_sample = data.frame(x = 1:5))
  )
})

test_that("as_survey_nonprob() rejects calibration$bootstrap = FALSE with repweights", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  cal <- list(bootstrap = FALSE, R = 2L)
  expect_error(
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      calibration = cal
    ),
    class = "surveycore_error_provenance_not_bootstrap"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      calibration = cal
    )
  )
})

test_that("as_survey_nonprob() rejects calibration$R mismatch with repweights count", {
  df <- data.frame(y = 1:20, w = rep(1, 20), rw1 = runif(20), rw2 = runif(20))
  cal <- list(bootstrap = TRUE, R = 5L)
  expect_error(
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      calibration = cal
    ),
    class = "surveycore_error_provenance_R_mismatch"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = w,
      repweights = c(rw1, rw2),
      calibration = cal
    )
  )
})

# ── Task Group 4: calibration conditional (jackknife bypass) ──────────────────

test_that("JK1 with calibration having only R field: no error", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_no_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      calibration = list(R = 4L)
    )
  )
})

test_that("JK1 with calibration$bootstrap = FALSE: no error (field is type-gated)", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_no_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      calibration = list(bootstrap = FALSE, R = 4L)
    )
  )
})

test_that("JK1 with calibration$bootstrap = TRUE: no error", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_no_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      calibration = list(bootstrap = TRUE, R = 4L)
    )
  )
})

test_that("surveycore_error_provenance_not_bootstrap still fires for bootstrap + calibration$bootstrap = FALSE", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "bootstrap",
      calibration = list(bootstrap = FALSE)
    ),
    class = "surveycore_error_provenance_not_bootstrap"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "bootstrap",
      calibration = list(bootstrap = FALSE)
    )
  )
})

test_that("surveycore_error_provenance_R_mismatch fires for JK1 with mismatched calibration$R", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "JK1",
      calibration = list(R = 5L)
    ),
    class = "surveycore_error_provenance_R_mismatch"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "JK1",
      calibration = list(R = 5L)
    )
  )
})

test_that("calibration = list() with type = 'bootstrap' raises surveycore_error_provenance_not_bootstrap", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "bootstrap",
      calibration = list()
    ),
    class = "surveycore_error_provenance_not_bootstrap"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "bootstrap",
      calibration = list()
    )
  )
})

test_that("calibration = list() with type = 'JK1' accepted", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_no_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      calibration = list()
    )
  )
})

# ── Task Group 5: constructor edge-case tests ─────────────────────────────────

test_that("two-row data constructs valid JK1 object (minimum sample size)", {
  df <- data.frame(x = 1:2, wt = c(1, 1), r1 = c(1, 1), r2 = c(1, 1))
  d <- as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JK1")
  expect_true(S7::S7_inherits(d, survey_nonprob))
})

test_that("JK1 with one zero-valued rscale entry accepted", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_no_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      rscales = c(1, 0, 1, 1)
    )
  )
})

test_that("'jackknife' alias not stored: design@variables$type == 'JK1'", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3),
    type = "jackknife"
  )
  expect_identical(d@variables$type, "JK1")
})

test_that("JK1 scale exact value for R = 10: 9/10 exactly", {
  df <- as.data.frame(
    setNames(
      c(
        list(x = 1:10, wt = rep(1, 10)),
        setNames(
          lapply(seq_len(10), function(i) rep(1, 10)),
          paste0("r", seq_len(10))
        )
      ),
      c("x", "wt", paste0("r", seq_len(10)))
    )
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("r"),
    type = "JK1"
  )
  expect_equal(d@variables$scale, 9 / 10)
})

test_that("JK2 default scale = 1 exactly", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4),
    type = "JK2",
    rscales = c(0.5, 0.5, 0.5, 0.5)
  )
  expect_equal(d@variables$scale, 1)
})

test_that("repweights = NULL ignores type = 'jackknife': type NULL in variables", {
  df <- data.frame(x = 1:5, wt = rep(1, 5))
  d <- as_survey_nonprob(df, weights = wt, type = "jackknife")
  expect_null(d@variables$type)
})

test_that("repweights = NULL ignores type = 'BRR': all rep vars NULL in variables", {
  df <- data.frame(x = 1:5, wt = rep(1, 5))
  d <- as_survey_nonprob(df, weights = wt, type = "BRR")
  expect_null(d@variables$type)
  expect_null(d@variables$repweights)
  expect_null(d@variables$scale)
  expect_null(d@variables$rscales)
})

test_that("jackknife alias with explicit non-uniform rscales normalizes to JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4),
    type = "jackknife",
    rscales = c(0.9, 0.8, 0.85, 0.95)
  )
  expect_identical(d@variables$type, "JK1")
  expect_equal(d@variables$rscales, c(0.9, 0.8, 0.85, 0.95))
})

test_that("surveycore_error_rscales_length fires for wrong-length rscales with JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      rscales = c(1, 1)
    ),
    class = "surveycore_error_rscales_length"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      rscales = c(1, 1)
    )
  )
})

test_that("surveycore_error_rscales_na fires for NA in rscales with JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      rscales = c(1, NA_real_, 1, 1)
    ),
    class = "surveycore_error_rscales_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      rscales = c(1, NA_real_, 1, 1)
    )
  )
})

test_that("surveycore_error_reference_sample_nonprob fires for non-taylor reference_sample with JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      reference_sample = data.frame(x = 1:5)
    ),
    class = "surveycore_error_reference_sample_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      reference_sample = data.frame(x = 1:5)
    )
  )
})

# ── weighting_history promotion ───────────────────────────────────────────────

test_that("as_survey() promotes weighting_history attribute from data", {
  df <- make_survey_data(n = 100L, seed = 101L)
  history <- list(list(step = 1L, operation = "raking"))
  attr(df, "weighting_history") <- history
  d <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_identical(d@metadata@weighting_history, history)
})

test_that("as_survey_replicate() promotes weighting_history attribute from data", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    design = "replicate",
    seed = 102L
  )
  history <- list(list(step = 1L, operation = "calibration"))
  attr(df, "weighting_history") <- history
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )
  expect_identical(d@metadata@weighting_history, history)
})

test_that("as_survey() promotes weighting_history for weights-only design", {
  df <- data.frame(y = 1:10, wt = rep(1, 10))
  history <- list(list(step = 1L, operation = "nonresponse_weighting_class"))
  attr(df, "weighting_history") <- history
  d <- suppressWarnings(as_survey(df, weights = wt))
  expect_identical(d@metadata@weighting_history, history)
})

test_that("as_survey() leaves weighting_history as list() for plain data.frame", {
  df <- make_survey_data(n = 100L, seed = 103L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_identical(d@metadata@weighting_history, list())
})

# =============================================================================
# as_survey() multi-stage FPC
# =============================================================================

test_that("as_survey() accepts multi-column fpc and stores as character vector", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  sc <- as_survey(
    df,
    ids = c(psu, ssu),
    weights = wt,
    strata = strata,
    fpc = c(fpc, fpc2)
  )
  expect_identical(sc@variables$fpc, c("fpc", "fpc2"))
})

test_that("as_survey() stores single-column fpc as character(1) [backward compat]", {
  df <- make_survey_data(n = 200, n_psu = 20, seed = 1)
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  expect_identical(sc@variables$fpc, "fpc")
})

test_that("as_survey() errors when fpc has more columns than ID stages", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  # Need a third distinct FPC column to trigger >2 columns for 2-stage ids
  df$fpc3 <- df$fpc2 + 1L
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2, fpc3)
    ),
    class = "surveycore_error_fpc_too_many_stages"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2, fpc3)
    )
  )
})

test_that("as_survey() warns for partial FPC (stage-1 col with 2-stage ids)", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  expect_warning(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      strata = strata,
      fpc = fpc
    ),
    class = "surveycore_warning_fpc_partial_stages"
  )
})

test_that("as_survey() rejects NA in stage-2 FPC column [dual-pattern]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  df$fpc2_bad <- df$fpc2
  df$fpc2_bad[1L] <- NA_integer_
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    ),
    class = "surveycore_error_fpc_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    )
  )
})

test_that("as_survey() rejects nonpositive stage-2 FPC value [dual-pattern]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  df$fpc2_bad <- df$fpc2
  df$fpc2_bad[1L] <- 0L
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    ),
    class = "surveycore_error_fpc_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    )
  )
})

test_that("as_survey() rejects stage-2 FPC smaller than stage-2 cluster count [dual-pattern]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  df$fpc2_bad <- 2L # smaller than actual SSU count per PSU (5)
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    ),
    class = "surveycore_error_fpc_smaller_than_n"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    )
  )
})

test_that("as_survey() rejects non-constant stage-2 FPC fraction within PSU [dual-pattern]", {
  df <- make_survey_data(n = 200, n_psu = 20, n_ssu = 5, seed = 1)
  set.seed(99)
  df$fpc2_bad <- runif(nrow(df), 0.1, 0.9)
  expect_error(
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    ),
    class = "surveycore_error_fpc_not_constant"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(
      df,
      ids = c(psu, ssu),
      weights = wt,
      fpc = c(fpc, fpc2_bad)
    )
  )
})


# =============================================================================
# make_survey_data() extension — multi-stage (n_ssu, n_unit)
# =============================================================================

test_that("make_survey_data() with n_ssu produces ssu and fpc2 columns", {
  df <- make_survey_data(n = 100, n_psu = 10, n_ssu = 5, seed = 1)

  # ssu column exists and is character

  expect_true("ssu" %in% names(df))
  expect_type(df$ssu, "character")

  # fpc2 column exists and is integer

  expect_true("fpc2" %in% names(df))
  expect_type(df$fpc2, "integer")

  # ssu IDs follow format "{psu}_s{j}"
  expect_true(all(grepl("^psu_\\d+_s\\d+$", df$ssu)))

  # ssu IDs are unique within each PSU
  ssu_per_psu <- split(df$ssu, df$psu)
  for (psu_ssus in ssu_per_psu) {
    n_unique_ssu <- length(unique(psu_ssus))
    expect_lte(n_unique_ssu, 5L)
  }

  # fpc2 is constant within each PSU and equals n_ssu * 2L
  fpc2_per_psu <- split(df$fpc2, df$psu)
  for (psu_fpc2 in fpc2_per_psu) {
    expect_identical(unique(psu_fpc2), 10L) # n_ssu * 2L = 5 * 2 = 10
  }
})

test_that("make_survey_data() with n_ssu and n_unit produces unit and fpc3", {
  df <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_ssu = 5,
    n_unit = 3,
    seed = 1
  )

  # unit column exists and is character
  expect_true("unit" %in% names(df))
  expect_type(df$unit, "character")

  # fpc3 column exists and is integer
  expect_true("fpc3" %in% names(df))
  expect_type(df$fpc3, "integer")

  # unit IDs follow format "{ssu}_u{j}"
  expect_true(all(grepl("_s\\d+_u\\d+$", df$unit)))

  # fpc3 is constant within each SSU and equals n_unit * 2L
  fpc3_per_ssu <- split(df$fpc3, df$ssu)
  for (ssu_fpc3 in fpc3_per_ssu) {
    expect_identical(unique(ssu_fpc3), 6L) # n_unit * 2L = 3 * 2 = 6
  }
})

test_that("make_survey_data() errors when n_unit given without n_ssu", {
  expect_error(
    make_survey_data(n_unit = 3),
    regexp = "n_ssu"
  )
})

test_that("make_survey_data() with no n_ssu/n_unit is identical to original", {
  df_old <- make_survey_data(n = 100, n_psu = 10, seed = 42)
  df_new <- make_survey_data(n = 100, n_psu = 10, n_ssu = NULL, seed = 42)

  # Same columns — no ssu, fpc2, unit, fpc3
  expect_false("ssu" %in% names(df_new))
  expect_false("fpc2" %in% names(df_new))
  expect_false("unit" %in% names(df_new))
  expect_false("fpc3" %in% names(df_new))

  # Identical output
  expect_identical(df_old, df_new)
})

# ---------------------------------------------------------------------------
# nonprob-jackknife — NB-1, NB-3, NB-9, NB-10 error classes
# ---------------------------------------------------------------------------

test_that("as_survey_nonprob() rejects type = 'BRR' with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "BRR"
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "BRR"
    )
  )
})

test_that("as_survey_nonprob() rejects type = 'Fay' with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "Fay"
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "Fay"
    )
  )
})

test_that("as_survey_nonprob() rejects type = 'bootstrap2' with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "bootstrap2"
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "bootstrap2"
    )
  )
})

test_that("as_survey_nonprob() rejects type = c('JK1', 'JK2') (vector) with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = c("JK1", "JK2")
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = c("JK1", "JK2")
    )
  )
})

test_that("as_survey_nonprob() rejects type = NA_character_ with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = NA_character_
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = NA_character_
    )
  )
})

test_that("as_survey_nonprob() rejects type = 'jk1' (lowercase) with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "jk1"
    ),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3),
      type = "jk1"
    )
  )
})

test_that("as_survey_nonprob() rejects type = 1 (numeric) with surveycore_error_type_unsupported_for_nonprob", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  # class= only — no snapshot needed for edge-case numeric input
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = 1),
    class = "surveycore_error_type_unsupported_for_nonprob"
  )
})

test_that("surveycore_error_repweights_single message says 'Replicate variance' for JK1", {
  df <- data.frame(x = 1:5, wt = rep(1, 5), r1 = rep(1, 5))
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = r1, type = "JK1"),
    class = "surveycore_error_repweights_single"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt, repweights = r1, type = "JK1")
  )
})

test_that("surveycore_error_repweights_single message says 'Replicate variance' for bootstrap", {
  df <- data.frame(x = 1:5, wt = rep(1, 5), r1 = rep(1, 5))
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = r1, type = "bootstrap"),
    class = "surveycore_error_repweights_single"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt, repweights = r1, type = "bootstrap")
  )
})

# ── NB-9: stratified JK rscales guard ────────────────────────────────────────

test_that("surveycore_error_stratified_jk_rscales_unset fires for JK2 with rscales = NULL", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JK2"),
    class = "surveycore_error_stratified_jk_rscales_unset"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JK2")
  )
})

test_that("surveycore_error_stratified_jk_rscales_unset fires for JKn with rscales = NULL", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JKn"),
    class = "surveycore_error_stratified_jk_rscales_unset"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JKn")
  )
})

# ── NB-10: negative scale guard ──────────────────────────────────────────────

test_that("surveycore_error_scale_negative fires for negative scale with JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      scale = -0.5
    ),
    class = "surveycore_error_scale_negative"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      scale = -0.5
    )
  )
  # Also test very small negative value
  expect_error(
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = c(r1, r2, r3, r4),
      type = "JK1",
      scale = -1e-10
    ),
    class = "surveycore_error_scale_negative"
  )
})

# ── Happy-path scale and rscales defaults ─────────────────────────────────────

test_that("JK1 type stored and scale defaults to (R-1)/R", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4),
    type = "JK1"
  )
  expect_identical(d@variables$type, "JK1")
  expect_equal(d@variables$scale, 3 / 4)
  expect_equal(d@variables$rscales, rep(1, 4))
})

test_that("jackknife alias normalizes to JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3),
    type = "jackknife"
  )
  expect_identical(d@variables$type, "JK1")
  expect_equal(d@variables$scale, 2 / 3)
})

test_that("JK2 with explicit rscales: scale defaults to 1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2),
    type = "JK2",
    rscales = c(0.5, 0.5)
  )
  expect_identical(d@variables$type, "JK2")
  expect_equal(d@variables$scale, 1)
  expect_equal(d@variables$rscales, c(0.5, 0.5))
})

test_that("JKn with explicit rscales: type stored and scale defaults to 1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3),
    type = "JKn",
    rscales = c(0.5, 0.5, 0.5)
  )
  expect_identical(d@variables$type, "JKn")
  expect_equal(d@variables$scale, 1)
})

test_that("Bootstrap unchanged: scale = 1/R, rscales = rep(1, R)", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5),
    r5 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4, r5),
    type = "bootstrap"
  )
  expect_equal(d@variables$scale, 1 / 5)
  expect_equal(d@variables$rscales, rep(1, 5))
})

test_that("Explicit scale overrides default for JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4),
    type = "JK1",
    scale = 0.5
  )
  expect_equal(d@variables$scale, 0.5)
})

test_that("scale = 0 is accepted for JK1", {
  df <- data.frame(
    x = 1:5,
    wt = rep(1, 5),
    r1 = rep(1, 5),
    r2 = rep(1, 5),
    r3 = rep(1, 5),
    r4 = rep(1, 5)
  )
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = c(r1, r2, r3, r4),
    type = "JK1",
    scale = 0
  )
  expect_equal(d@variables$scale, 0)
})


# ── Dataset-level metadata promotion (spec section V) ─────────────────────────
#
# Covers plans/error-messages.md rows DM-7a, DM-7b, DM-7c, and DM-7d.
#
# Construction NEVER fails because of a bad dataset attribute: every bad value
# is skipped and reported as one surveycore_warning_dataset_metadata_dropped.
# Reads go through extract_dataset_metadata(), the guarded public read path —
# never through attr(d@data, ...), which section V.4 keeps as the untouched
# original.
#
# No block here snapshots print() or summary() console output: the display
# contract for a design carrying dataset metadata belongs to a separate PR, so
# capturing it here would encode output that is about to change.

# Build a taylor design from a frame carrying the requested attributes.
.promo_design <- function(keys) {
  as_survey(
    make_dataset_df(keys = keys),
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
}

test_that("as_survey() promotes all six canonical attributes in canonical order", {
  d <- .promo_design(full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
  expect_identical(names(extract_dataset_metadata(d)), names(full_keys))
})

test_that("as_survey() promotes only the attributes that are present", {
  d <- .promo_design(full_keys[c("vendor", "field_period")])

  expect_identical(
    extract_dataset_metadata(d),
    full_keys[c("vendor", "field_period")]
  )
})

test_that("as_survey() never derives data_name from the survey_name attribute", {
  # Section II.1 independence rule, expressed on the promotion path. Only the
  # `survey_name` attribute is attached, so `data_name` must stay unset.
  # The second assertion is what makes the first one mean anything: the key
  # that WAS set has to survive promotion, otherwise NA_character_ would only
  # prove that nothing at all was promoted.
  d <- .promo_design(full_keys["survey_name"])

  expect_identical(extract_data_name(d), NA_character_)
  expect_identical(extract_survey_name(d), full_keys$survey_name)
  expect_identical(extract_dataset_metadata(d), full_keys["survey_name"])
})

test_that("as_survey() never derives survey_name from the data_name attribute", {
  # The mirror of the block above. Independence runs in both directions, so
  # the reverse derivation needs its own assertion.
  d <- .promo_design(full_keys["data_name"])

  expect_identical(extract_survey_name(d), NA_character_)
  expect_identical(extract_data_name(d), full_keys$data_name)
  expect_identical(extract_dataset_metadata(d), full_keys["data_name"])
})

test_that("as_survey() skips an absent attribute silently", {
  # `survey_name` is absent, `vendor` is set. The absent key must produce no
  # warning at all — silence is reserved for absence (a zero-length value warns).
  expect_no_warning(d <- .promo_design(full_keys["vendor"]))

  expect_identical(extract_dataset_metadata(d), full_keys["vendor"])
})

test_that("as_survey() leaves @dataset_metadata empty when no attribute is set", {
  # Section V.3 last bullet: with nothing to promote the helper returns the
  # metadata object unchanged AND stays silent. Nothing was dropped, so a
  # warning here would report a loss that never happened.
  expect_no_warning(d <- .promo_design(list()))

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("as_survey() coerces a strict-ISO character date attribute to Date", {
  d <- .promo_design(list(field_start = "2026-02-10"))

  got <- extract_dataset_metadata(d)
  expect_identical(got$field_start, as.Date("2026-02-10"))
  expect_s3_class(got$field_start, "Date")
})

test_that("as_survey() promotes the legacy dates attribute as field_period", {
  d <- .promo_design(list(vendor = "Ipsos", dates = "February-March 2026"))

  expect_identical(
    extract_dataset_metadata(d),
    list(vendor = "Ipsos", field_period = "February-March 2026")
  )
})

test_that("as_survey() prefers a present field_period over the legacy dates attribute", {
  # Section V.2 step 7 reads `dates` only when the `field_period` attribute is
  # ABSENT. A present and valid `field_period` means `dates` is never read, so
  # nothing was discarded and the construction must be silent. A warning here
  # would mean the reader treats the unread `dates` as a dropped value.
  expect_no_warning(
    d <- .promo_design(list(
      field_period = "February-March 2026",
      dates = "some other period"
    ))
  )

  expect_identical(
    extract_dataset_metadata(d)$field_period,
    "February-March 2026"
  )
})

test_that("as_survey() ignores an attribute outside the seven recognized names", {
  # surveycore claims no attribute name beyond the seven: an unrecognized name
  # is never promoted AND never warned about.
  expect_no_warning(
    d <- .promo_design(list(vendor = "Ipsos", weight_scheme = "raked"))
  )

  expect_identical(extract_dataset_metadata(d), list(vendor = "Ipsos"))
  expect_false("weight_scheme" %in% names(extract_dataset_metadata(d)))
})


# Row DM-7a — a canonical attribute with a wrong-typed, NA, unparseable, or
# length > 1 value.

test_that("as_survey() warns and drops a wrong-typed canonical attribute", {
  keys <- list(vendor = 42)

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns and drops a canonical attribute of length > 1", {
  keys <- list(vendor = c("Ipsos", "Cint"))

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns and drops an NA canonical attribute", {
  keys <- list(vendor = NA_character_)

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns and drops an unparseable date attribute", {
  # "2026/02/10" is not strict ISO 8601, so .coerce_field_date() rejects it.
  # The message must name the date expectation, not the character one.
  keys <- list(field_start = "2026/02/10")

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns and drops a date attribute that is not date-shaped", {
  # "sometime" does not parse at all. Section II.3 requires
  # .coerce_field_date() to wrap as.Date() in tryCatch(), so no base condition
  # reaches the caller: exactly one warning, ours, and no message.
  keys <- list(field_start = "sometime")

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(extract_dataset_metadata(d), list())

  warnings <- testthat::capture_warnings(
    expect_no_message(d2 <- .promo_design(keys))
  )
  expect_length(warnings, 1L)
  expect_true(S7::S7_inherits(d2, survey_taylor))
})

test_that("as_survey() warns and drops an ISO-shaped date that does not exist", {
  # "2026-02-30" MATCHES format = "%Y-%m-%d" and still yields NA, because
  # February has no 30th. This is the calendar-validity branch, which neither
  # a wrong-separator string nor an unparseable string reaches.
  keys <- list(field_start = "2026-02-30")

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(extract_dataset_metadata(d), list())

  warnings <- testthat::capture_warnings(
    expect_no_message(d2 <- .promo_design(keys))
  )
  expect_length(warnings, 1L)
  expect_true(S7::S7_inherits(d2, survey_taylor))
})

test_that("as_survey() keeps the valid attributes when another one is dropped", {
  # The drop is per key: a bad field_start must not cost the good vendor.
  keys <- list(vendor = "Ipsos", field_start = "not a date")

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list(vendor = "Ipsos"))
})

test_that("as_survey() warns once per dropped attribute", {
  keys <- list(survey_name = 1L, vendor = 2L)

  warnings <- testthat::capture_warnings(d <- .promo_design(keys))
  expect_length(warnings, 2L)
  expect_identical(extract_dataset_metadata(d), list())
})


# Row DM-7b — a canonical attribute with a zero-length value. Loss is
# signalled, never silent: only an ABSENT attribute is skipped quietly.

test_that("as_survey() warns and drops a zero-length canonical attribute", {
  keys <- list(vendor = character(0))

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})


# Row DM-7c — the coerced date pair is reversed; BOTH keys are dropped with
# ONE warning.

test_that("as_survey() warns once and drops both dates when the pair is reversed", {
  keys <- list(
    field_start = as.Date("2026-03-04"),
    field_end = as.Date("2026-02-10")
  )

  warnings <- testthat::capture_warnings(d <- .promo_design(keys))
  expect_length(warnings, 1L)
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() judges the reversed pair on the coerced ISO strings", {
  # Both values are strings, so the comparison only works after coercion.
  keys <- list(field_start = "2026-03-04", field_end = "2026-02-10")

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
})

test_that("as_survey() promotes an equal date pair without warning", {
  # The rule is strictly `start > end`, so a single-day field period is valid.
  keys <- list(
    field_start = as.Date("2026-02-10"),
    field_end = as.Date("2026-02-10")
  )

  expect_no_warning(d <- .promo_design(keys))
  expect_identical(extract_dataset_metadata(d), keys)
})


# Row DM-7d — the legacy `dates` attribute with ANY invalid value. This
# variant takes precedence over DM-7a and DM-7b, so the remedy points at
# set_field_period() rather than at the rejected legacy name.

test_that("as_survey() warns with the legacy variant for a wrong-typed dates attribute", {
  keys <- list(dates = 1L)

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns with the legacy variant for a zero-length dates attribute", {
  # A zero-length value on a canonical name is DM-7b, but on the legacy name
  # the DM-7d variant wins.
  keys <- list(dates = character(0))

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("as_survey() warns with the legacy variant for a dates attribute of length > 1", {
  keys <- list(dates = c("February 2026", "March 2026"))

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})

test_that("haven column labels and dataset attributes both promote", {
  # Section V.1: the per-column haven reader and the whole-object dataset
  # reader are separate helpers running at the same constructor stage. Neither
  # may interfere with the other, so this block asserts both halves at once.
  df <- make_survey_data(
    n = 20L,
    n_psu = 6L,
    n_strata = 2L,
    with_labels = TRUE,
    seed = 42L
  )
  for (key in names(full_keys)) {
    attr(df, key) <- full_keys[[key]]
  }

  expect_no_warning(
    d <- as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = fpc,
      nest = TRUE
    )
  )

  # Per-variable metadata: variable labels and value labels.
  expect_identical(
    extract_var_label(d, y1),
    c(y1 = "Outcome variable 1 (continuous)")
  )
  expect_identical(
    extract_var_label(d, y3, group),
    c(
      y3 = "Outcome variable 3 (binary, 0/1)",
      group = "Demographic group"
    )
  )
  expect_identical(extract_val_labels(d, y3)$y3, c(No = 0L, Yes = 1L))

  # Dataset-level metadata: all six keys, in canonical order.
  expect_identical(extract_dataset_metadata(d), full_keys)
  expect_identical(names(extract_dataset_metadata(d)), names(full_keys))
})


# Round trip and non-destructive promotion (spec section V.4).

test_that("all six keys survive the setter-to-constructor round trip", {
  expect_dataset_roundtrip(full_keys)
})

test_that("a single key survives the round trip", {
  expect_dataset_roundtrip(full_keys["vendor"])
})

test_that("an ISO date string set on a frame round trips as a Date", {
  # The setter coerces on the way in, so the attribute is already a Date and
  # promotion stores a Date, not the string.
  d <- expect_dataset_roundtrip(
    list(field_start = "2026-02-10"),
    expected = list(field_start = as.Date("2026-02-10"))
  )
  expect_s3_class(extract_dataset_metadata(d)$field_start, "Date")
})

test_that("promotion leaves the original attributes on @data", {
  # Promotion COPIES; it never strips. Every one of the six attributes holds a
  # genuine value going in, so a stripping implementation would fail here.
  d <- .promo_design(full_keys)

  for (key in names(full_keys)) {
    expect_identical(
      attr(d@data, key, exact = TRUE),
      full_keys[[key]],
      info = key
    )
  }
})

test_that("promotion leaves the caller's data frame unchanged", {
  df <- make_dataset_df(full_keys)
  before <- attributes(df)

  d <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )

  expect_identical(attributes(df), before)
})

test_that("promotion keeps a dropped attribute on @data even though the key is unset", {
  # The warning reports that the key was not promoted; the attribute itself is
  # still there for the user to inspect and fix.
  keys <- list(vendor = c("Ipsos", "Cint"))

  expect_warning(
    d <- .promo_design(keys),
    class = "surveycore_warning_dataset_metadata_dropped"
  )

  expect_identical(extract_dataset_metadata(d), list())
  expect_identical(attr(d@data, "vendor", exact = TRUE), c("Ipsos", "Cint"))
})

test_that("rebuilding from @data resurrects an edited key", {
  # Documented consequence of section V.4: the design's metadata changed, the
  # data frame's attribute did not, so a rebuild re-promotes the ORIGINAL.
  d <- .promo_design(full_keys)

  d2 <- set_vendor(d, "Cint")
  expect_identical(extract_vendor(d2), "Cint")

  rebuilt <- as_survey(
    d2@data,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_identical(extract_vendor(rebuilt), full_keys$vendor)
  expect_false(identical(extract_vendor(rebuilt), "Cint"))
})

test_that("rebuilding from @data resurrects a deleted key", {
  d <- .promo_design(full_keys)

  d2 <- set_vendor(d, NULL)
  expect_identical(extract_vendor(d2), NA_character_)

  rebuilt <- as_survey(
    d2@data,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_identical(extract_vendor(rebuilt), full_keys$vendor)
})

test_that("column subsetting @data drops the attributes, so a rebuild promotes nothing", {
  # Whole-object attributes are fragile: selecting columns with base `[` builds
  # a new frame without them, so nothing is left to promote. This is why the
  # roxygen advises setting dataset metadata last.
  d <- .promo_design(full_keys)
  expect_identical(extract_vendor(d), full_keys$vendor)

  stripped <- d@data[, names(d@data), drop = FALSE]
  expect_null(attr(stripped, "vendor", exact = TRUE))

  rebuilt <- as_survey(
    stripped,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_identical(extract_dataset_metadata(rebuilt), list())
})

test_that("merge() drops the attributes, so a rebuild promotes nothing", {
  d <- .promo_design(full_keys)

  lookup <- data.frame(strata = unique(d@data$strata))
  lookup$region <- seq_len(nrow(lookup))
  merged <- merge(d@data, lookup, by = "strata")
  expect_null(attr(merged, "vendor", exact = TRUE))

  rebuilt <- as_survey(
    merged,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_identical(extract_dataset_metadata(rebuilt), list())
})

test_that("as_survey() warns once for an invalid field_period and never falls back to dates", {
  # A present-but-invalid field_period stops the legacy fallback: repairing
  # from `dates` would hide the invalid value. So exactly one warning fires,
  # it is the canonical DM-7a variant, and field_period stays unset.
  keys <- list(field_period = 99, dates = "February-March 2026")

  warnings <- testthat::capture_warnings(d <- .promo_design(keys))
  expect_length(warnings, 1L)
  expect_identical(extract_dataset_metadata(d), list())
  expect_snapshot(d2 <- .promo_design(keys))
})


# The other two constructors that accept a raw data frame (spec section V.1).

test_that("as_survey_replicate() promotes the dataset attributes", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    design = "replicate",
    seed = 202L
  )
  for (nm in names(full_keys)) {
    attr(df, nm) <- full_keys[[nm]]
  }

  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "JK1"
  )

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("as_survey_replicate() warns and drops an invalid dataset attribute", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    design = "replicate",
    seed = 203L
  )
  attr(df, "vendor") <- 42

  expect_warning(
    d <- as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "JK1"
    ),
    class = "surveycore_warning_dataset_metadata_dropped"
  )

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("as_survey_nonprob() promotes the dataset attributes", {
  df <- make_survey_data(n = 100L, n_psu = 10L, seed = 204L)
  for (nm in names(full_keys)) {
    attr(df, nm) <- full_keys[[nm]]
  }

  d <- as_survey_nonprob(df, weights = wt)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("as_survey_nonprob() warns and drops an invalid dataset attribute", {
  df <- make_survey_data(n = 100L, n_psu = 10L, seed = 205L)
  attr(df, "vendor") <- 42

  expect_warning(
    d <- as_survey_nonprob(df, weights = wt),
    class = "surveycore_warning_dataset_metadata_dropped"
  )

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("as_survey_nonprob() promotes the weighting_history attribute", {
  # This branch never promoted weighting history, unlike as_survey() and
  # as_survey_replicate(). The missing call is a pre-existing inconsistency,
  # fixed here. `history` holds a genuine non-empty list, so the assertion
  # fails against the unfixed constructor.
  df <- make_survey_data(n = 100L, n_psu = 10L, seed = 206L)
  history <- list(list(step = 1L, operation = "raking"))
  attr(df, "weighting_history") <- history

  d <- as_survey_nonprob(df, weights = wt)

  expect_identical(d@metadata@weighting_history, history)
})

test_that("as_survey_nonprob() leaves weighting_history as list() with no attribute", {
  df <- make_survey_data(n = 100L, n_psu = 10L, seed = 207L)

  d <- as_survey_nonprob(df, weights = wt)

  expect_identical(d@metadata@weighting_history, list())
})

# =============================================================================
# Inputs that survey also refuses: the constructor refusal sweep
# =============================================================================
#
# plans/survey-parity/constructor-refusals.md compares what survey 4.5 and
# surveycore do with each input that survey checks at construction. These
# blocks pin the rows where both packages refuse and no test existed yet.
# Each block names its sweep row and survey's message.

test_that("as_survey() refuses a factor weight column", {
  # Sweep row T07. survey: "non-numeric argument to binary operator".
  df <- data.frame(x = 1:5, wt = factor(c(1, 2, 2, 3, 1)))
  expect_error(
    as_survey(df, weights = wt),
    class = "surveycore_error_weights_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, weights = wt)
  )
})

test_that("as_survey() refuses a stage-1 fpc below the stratum's PSU count", {
  # Sweep row T25. survey: "FPC implies >100% sampling in some strata".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 701L)
  in_first <- df$strata == df$strata[[1L]]
  n_psu_first <- length(unique(df$psu[in_first]))
  # A population of n - 1 is still above 1, so it reads as a size.
  expect_gt(n_psu_first, 2L)
  df$fpc[in_first] <- n_psu_first - 1L
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc),
    class = "surveycore_error_fpc_smaller_than_n"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
  )
})

test_that("as_survey() refuses an fpc that mixes sizes and fractions", {
  # Sweep row T26. survey: "Must have all fpc>=1 or all fpc<=1".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 702L)
  df$fpc[df$strata == df$strata[[1L]]] <- 0.5
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc),
    class = "surveycore_error_fpc_ambiguous"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
  )
})

test_that("as_survey() refuses a zero stage-1 fpc", {
  # Sweep row T27. survey: "Must have all fpc>=1 or all fpc<=1".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 703L)
  df$fpc[df$strata == df$strata[[1L]]] <- 0
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc),
    class = "surveycore_error_fpc_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
  )
})

test_that("as_survey() refuses a negative stage-1 fpc", {
  # Sweep row T28. survey: "Must have all fpc>=1 or all fpc<=1".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 704L)
  df$fpc[df$strata == df$strata[[1L]]] <- -100
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc),
    class = "surveycore_error_fpc_nonpositive"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
  )
})

test_that("as_survey_nonprob() refuses a weight column of zeros", {
  # Sweep row N04: the same refusal as as_survey() (row 10).
  df <- data.frame(x = 1:5, wt = rep(0, 5))
  expect_error(
    as_survey_nonprob(df, weights = wt),
    class = "surveycore_error_weights_all_zero"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt)
  )
})

test_that("as_survey_nonprob() refuses a factor weight column", {
  # Sweep row N07: the same refusal as as_survey() (row T07).
  df <- data.frame(x = 1:5, wt = factor(c(1, 2, 2, 3, 1)))
  expect_error(
    as_survey_nonprob(df, weights = wt),
    class = "surveycore_error_weights_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt)
  )
})

test_that("as_survey_replicate() refuses a character replicate weight column", {
  # Sweep row R09. survey: "missing value where TRUE/FALSE needed".
  df <- data.frame(
    y = 1:5,
    wt = c(1, 2, 2, 1, 3),
    r1 = c("1", "1", "2", "1", "3")
  )
  expect_error(
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1"),
    class = "surveycore_error_repweights_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
  )
})

# =============================================================================
# as_survey() inputs that survey refuses (issues #514, #516, #517, #522)
# =============================================================================
#
# Rows CR-1 to CR-5 of plans/error-messages.md. Before these checks,
# as_survey() built each design, or refused it with an untyped error or a
# class that named the wrong cause. Each block names its sweep row in
# plans/survey-parity/constructor-refusals.md and survey's message.

test_that("as_survey() refuses NA in ids [row CR-1]", {
  # Sweep row T17. survey: "missing values in `id'".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 711L)
  df$psu[[5L]] <- NA
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE),
    class = "surveycore_error_ids_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  )
})

test_that("as_survey() refuses NA in a stage-2 ids column [row CR-1]", {
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 712L)
  df$ssu <- seq_len(nrow(df))
  df$ssu[[7L]] <- NA
  expect_error(
    as_survey(df, ids = c(psu, ssu), weights = wt),
    class = "surveycore_error_ids_na"
  )
})

test_that("as_survey() refuses NA in strata [row CR-2]", {
  # Sweep row T21. survey: "missing values in `strata'".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 713L)
  df$strata[[5L]] <- NA
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE),
    class = "surveycore_error_strata_na"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  )
})

test_that("as_survey() refuses NA in strata with no ids [row CR-2]", {
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 714L)
  df$strata[[9L]] <- NA
  expect_error(
    as_survey(df, strata = strata, weights = wt),
    class = "surveycore_error_strata_na"
  )
})

test_that("as_survey() refuses one PSU with no strata [row CR-3]", {
  # Sweep row T18. survey: "Design has only one primary sampling unit".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 715L)
  df$one <- 1L
  expect_error(
    as_survey(df, ids = one, weights = wt),
    class = "surveycore_error_single_psu"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = one, weights = wt)
  )
})

test_that("as_survey() refuses one PSU under strata, nest = FALSE [row CR-3]", {
  # survey::svydesign() refuses unless nest = TRUE and strata are given.
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 716L)
  df$one <- 1L
  expect_error(
    as_survey(df, ids = one, strata = strata, weights = wt),
    class = "surveycore_error_single_psu"
  )
})

test_that("as_survey() builds one PSU value per stratum when nest = TRUE", {
  # survey::svydesign() accepts this design: with nest = TRUE the clusters
  # are counted within each stratum.
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 717L)
  df$one <- 1L
  d <- as_survey(df, ids = one, strata = strata, weights = wt, nest = TRUE)
  expect_true(S7::S7_inherits(d, survey_taylor))
})

test_that("as_survey() refuses a character probs column [row CR-4]", {
  # Sweep row T14. survey: "invalid 'type' (character) of argument".
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 718L)
  df$p <- as.character(1 / df$wt)
  expect_error(
    as_survey(df, ids = psu, probs = p),
    class = "surveycore_error_probs_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, probs = p)
  )
})

test_that("as_survey() refuses a character fpc column [row CR-5]", {
  # Sweep row T31. survey: "FPC implies >100% sampling in some strata".
  # surveycore raised surveycore_error_fpc_smaller_than_n, a wrong cause.
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 719L)
  df$fpc <- as.character(df$fpc)
  expect_error(
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc),
    class = "surveycore_error_fpc_not_numeric"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
  )
})

test_that("as_survey() refuses a character fpc that would give the weights", {
  # With no weights or probs, the weights come from fpc (issue #447), so the
  # check must run before that derivation reads the column.
  df <- make_survey_data(n = 120L, n_psu = 24L, n_strata = 4L, seed = 720L)
  df$fpc <- as.character(df$fpc)
  expect_error(
    as_survey(df, ids = psu, strata = strata, fpc = fpc),
    class = "surveycore_error_fpc_not_numeric"
  )
})

# =============================================================================
# Constructor error classes (issues #523, #524)
# =============================================================================
#
# Rows CR-11 to CR-14 of plans/error-messages.md. A tidy-select argument that
# names a missing column raised tidyselect's vctrs_error_subscript_oob, and an
# unknown type, method or na_weights raised match.arg()'s untyped error. Each
# block names its sweep row in plans/survey-parity/constructor-refusals.md.

test_that("as_survey() refuses a weights column not in data [row CR-11]", {
  # Sweep row T08. survey: "object 'nope' not found".
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 731L)
  expect_error(
    as_survey(df, ids = psu, weights = nope),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(error = TRUE, as_survey(df, ids = psu, weights = nope))
})

test_that("as_survey() refuses an ids column not in data [row CR-11]", {
  # Sweep row T20.
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 732L)
  expect_error(
    as_survey(df, ids = nope, weights = wt),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(error = TRUE, as_survey(df, ids = nope, weights = wt))
})

test_that("as_survey() refuses a strata column not in data [row CR-11]", {
  # Sweep row T22.
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 733L)
  expect_error(
    as_survey(df, ids = psu, strata = nope, weights = wt),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, strata = nope, weights = wt)
  )
})

test_that("as_survey() refuses an fpc column not in data [row CR-11]", {
  # Sweep row T32.
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 734L)
  expect_error(
    as_survey(df, ids = psu, weights = wt, fpc = nope),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, weights = wt, fpc = nope)
  )
})

test_that("as_survey() still names a selection that matches no column", {
  # The zero-match class stays for a selection with no missing name.
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 735L)
  expect_error(
    as_survey(df, ids = psu, weights = starts_with("zzz")),
    class = "surveycore_error_weights_not_found"
  )
})

test_that("as_survey_replicate() refuses a missing weights name [row CR-11]", {
  # Sweep row R43.
  df <- make_survey_data(n = 60L, design = "replicate", seed = 736L)
  expect_error(
    as_survey_replicate(
      df,
      weights = nope,
      repweights = starts_with("repwt_"),
      type = "BRR"
    ),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = nope,
      repweights = starts_with("repwt_"),
      type = "BRR"
    )
  )
})

test_that("as_survey_replicate() refuses c(repwt_1, nope) [row CR-11]", {
  # Sweep row R45.
  df <- make_survey_data(n = 60L, design = "replicate", seed = 737L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = c(repwt_1, nope),
      type = "BRR"
    ),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = c(repwt_1, nope),
      type = "BRR"
    )
  )
})

test_that("as_survey_twophase() refuses a missing subset column [row CR-11]", {
  # Sweep row W22.
  df <- make_survey_data(n = 100L, design = "twophase", seed = 738L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(phase1, subset = nope, method = "approx"),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, subset = nope, method = "approx")
  )
})

test_that("as_survey_twophase() refuses a missing strata2 column [row CR-11]", {
  # Sweep row W23.
  df <- make_survey_data(n = 100L, design = "twophase", seed = 739L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(
      phase1,
      strata2 = nope,
      subset = subset,
      method = "approx"
    ),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(
      phase1,
      strata2 = nope,
      subset = subset,
      method = "approx"
    )
  )
})

test_that("as_survey_twophase() refuses an ids2 column not in data", {
  df <- make_survey_data(n = 100L, design = "twophase", seed = 740L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(phase1, ids2 = nope, subset = subset, method = "approx"),
    class = "surveycore_error_variable_not_found"
  )
})

test_that("as_survey_nonprob() refuses a missing weights column [row CR-11]", {
  # Sweep row N08.
  df <- data.frame(x = 1:5, wt = c(1, 2, 2, 3, 1))
  expect_error(
    as_survey_nonprob(df, weights = nope),
    class = "surveycore_error_variable_not_found"
  )
  expect_snapshot(error = TRUE, as_survey_nonprob(df, weights = nope))
})

test_that("as_survey_nonprob() refuses a repweights name not in data", {
  df <- data.frame(x = 1:5, wt = c(1, 2, 2, 3, 1), r1 = c(1, 2, 1, 2, 1))
  expect_error(
    as_survey_nonprob(df, weights = wt, repweights = c(r1, nope)),
    class = "surveycore_error_variable_not_found"
  )
})

test_that("as_survey_replicate() refuses an unknown type [row CR-12]", {
  # Sweep row R12. survey refuses with match.arg()'s untyped error.
  df <- make_survey_data(n = 60L, design = "replicate", seed = 741L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "foo"
    ),
    class = "surveycore_error_type_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "foo"
    )
  )
})

test_that("as_survey_twophase() refuses an unknown method [row CR-13]", {
  # Sweep row W20. survey refuses with match.arg()'s untyped error.
  df <- make_survey_data(n = 100L, design = "twophase", seed = 742L)
  phase1 <- as_survey(df, weights = wt, strata = strata)
  expect_error(
    as_survey_twophase(phase1, subset = subset, method = "foo"),
    class = "surveycore_error_method_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_twophase(phase1, subset = subset, method = "foo")
  )
})

test_that("as_survey() refuses an unknown na_weights [row CR-14]", {
  # Sweep row T36. survey refuses with match.arg()'s untyped error.
  df <- make_survey_data(n = 60L, n_psu = 12L, n_strata = 3L, seed = 743L)
  expect_error(
    as_survey(df, ids = psu, weights = wt, na_weights = "foo"),
    class = "surveycore_error_na_weights_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey(df, ids = psu, weights = wt, na_weights = "foo")
  )
})

test_that("as_survey_replicate() refuses an unknown na_weights [row CR-14]", {
  # Sweep row R44. svrepdesign() has no na_weights argument.
  df <- make_survey_data(n = 60L, design = "replicate", seed = 744L)
  expect_error(
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      na_weights = "foo"
    ),
    class = "surveycore_error_na_weights_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_replicate(
      df,
      weights = wt,
      repweights = starts_with("repwt_"),
      type = "BRR",
      na_weights = "foo"
    )
  )
})

test_that("as_survey_nonprob() refuses an unknown na_weights [row CR-14]", {
  # Sweep row N36. survey has no non-probability design.
  df <- data.frame(x = 1:5, wt = c(1, 2, 2, 3, 1))
  expect_error(
    as_survey_nonprob(df, weights = wt, na_weights = "foo"),
    class = "surveycore_error_na_weights_invalid"
  )
  expect_snapshot(
    error = TRUE,
    as_survey_nonprob(df, weights = wt, na_weights = "foo")
  )
})

test_that("constructors still match a unique prefix, as match.arg() did", {
  df <- make_survey_data(n = 60L, design = "replicate", seed = 745L)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "boot"
  )
  expect_identical(d@variables$type, "bootstrap")

  df_na <- data.frame(x = 1:5, wt = c(1, NA, 2, 3, 1))
  expect_warning(
    d2 <- as_survey(df_na, weights = wt, na_weights = "w"),
    class = "surveycore_warning_na_weights_dropped"
  )
  expect_identical(nrow(d2@data), 4L)
})

test_that("constructors refuse a na_weights vector longer than one", {
  df <- data.frame(x = 1:5, wt = c(1, 2, 2, 3, 1))
  expect_error(
    as_survey(df, weights = wt, na_weights = c("fail", "warn")),
    class = "surveycore_error_na_weights_invalid"
  )
})
