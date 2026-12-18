# Tests for the cell engine of get_means(), get_totals() and get_ratios():
# "The cell engine" in R/analysis-helpers.R, and .mean_cells(),
# .total_cells() and .ratio_cells() in the three -helpers.R files.
#
# Four kinds of block:
#   1. Routes: which inputs the engine takes and which keep the per-cell
#      path.
#   2. and 3. Engine against the per-cell path, Taylor then replicate: each
#      call runs twice, once as it is and once with .cell_engine_setup()
#      mocked to NULL, which forces the per-cell path. The two results agree
#      to 1e-12 and raise the same warnings.
#   4. Oracle: grouped results against survey::svyby().

# ── Fixtures ──────────────────────────────────────────────────────────────────

engine_frame <- function(seed = 7L) {
  df <- make_survey_data(n = 600, n_psu = 60, n_strata = 6, seed = seed)
  withr::with_seed(seed, {
    df$g2 <- sample(c("u", "v"), nrow(df), replace = TRUE)
    df$cat <- factor(
      sample(c("lo", "mid", "hi"), nrow(df), replace = TRUE),
      levels = c("lo", "mid", "hi", "unused")
    )
    df$chr <- sample(c("x", "y"), nrow(df), replace = TRUE)
    na_rows <- sample.int(nrow(df), 30L)
  })
  df$y1_na <- df$y1
  df$y1_na[na_rows] <- NA
  df$y_allna <- NA_real_
  df$group_na <- df$group
  df$group_na[na_rows[1:10]] <- NA
  df$single <- "only"
  df$y3p1 <- df$y3 + 1
  df$p <- 1 / df$wt
  df
}

engine_taylor <- function(df = engine_frame()) {
  as_survey(
    df,
    ids = psu,
    strata = strata,
    fpc = fpc,
    weights = wt,
    nest = TRUE
  )
}

engine_replicate <- function(type = "bootstrap", mse = TRUE, seed = 7L) {
  df <- make_survey_data(
    n = 600,
    n_psu = 60,
    n_strata = 6,
    design = "replicate",
    type = type,
    seed = seed
  )
  withr::with_seed(seed, {
    df$g2 <- sample(c("u", "v"), nrow(df), replace = TRUE)
    df$cat <- factor(sample(c("lo", "mid", "hi"), nrow(df), replace = TRUE))
  })
  df$y3p1 <- df$y3 + 1
  as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = switch(type, bootstrap = "bootstrap", brr = "BRR", jk1 = "JK1"),
    mse = mse
  )
}

# Group "a" holds one repeated value of y (0.7) and of rating (5), and
# y2 = 0.3 * x. The weights have many digits, so a sum of w * y in double
# precision is not exact: a mean of 0.7 then comes out 0.7 plus rounding
# noise, and the deff of the cell is noise over noise.
engine_constant_frame <- function() {
  df <- withr::with_seed(3L, {
    data.frame(
      st = rep(1:3, each = 100),
      psu = rep(1:30, each = 10),
      wt = stats::rlnorm(300, 2, 0.8),
      g = sample(c("a", "b", "c"), 300, replace = TRUE),
      x = stats::runif(300, 1, 5),
      noise = stats::rnorm(300)
    )
  })
  in_a <- df$g == "a"
  df$y <- ifelse(in_a, 0.7, df$noise)
  df$rating <- ifelse(in_a, 5, round(df$x))
  df$y2 <- ifelse(in_a, 0.3 * df$x, df$noise)
  df
}

# A Taylor design with one stratum that holds a single PSU.
engine_lonely <- function() {
  df <- engine_frame()
  df$strata[df$psu == "psu_1"] <- "stratum_lonely"
  as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
}

# The cells and the engine setup of one call.
engine_setup_of <- function(design, group = character(0), keep = NULL) {
  cells <- .group_cells_or_all(
    design,
    group,
    .apply_domain(design),
    TRUE,
    30L
  )
  .cell_engine_setup(design, cells, keep, TRUE)
}

# Runs fn() with the per-cell path forced.
by_cell <- function(fn) {
  testthat::local_mocked_bindings(.cell_engine_setup = function(...) NULL)
  fn()
}

# Asserts that fn() gives the same result and the same warnings with the
# engine and on the per-cell path. `warn` lists the warning classes, in
# order.
expect_engine_matches <- function(fn, warn = character(0)) {
  n <- length(warn)
  engine <- expect_warning_count(fn(), warn, n)
  cell <- expect_warning_count(by_cell(fn), warn, n)
  expect_equal(engine, cell, tolerance = 1e-12)
  nan_cols <- function(x) {
    lapply(Filter(is.double, as.list(x)), is.nan)
  }
  expect_identical(nan_cols(engine), nan_cols(cell))
  invisible(engine)
}

# ── 1. Routes ─────────────────────────────────────────────────────────────────

test_that("the engine takes an uncalibrated Taylor or replicate design", {
  d_tay <- engine_taylor()
  d_rep <- engine_replicate()
  test_invariants(d_tay)
  test_invariants(d_rep)

  eng_tay <- engine_setup_of(d_tay, "group")
  eng_rep <- engine_setup_of(d_rep, "group")

  expect_identical(eng_tay$route, "taylor")
  expect_identical(eng_rep$route, "replicate")
  expect_identical(eng_tay$n_cells, 3L)
  expect_identical(eng_tay$pf$n_psus, 60L)
  expect_identical(dim(eng_rep$rep_mat), c(600L, 60L))
})

test_that("the engine leaves na.rm = FALSE to the per-cell path", {
  d <- engine_taylor()
  cells <- .group_cells_or_all(d, character(0), .apply_domain(d), FALSE, 30L)
  expect_null(.cell_engine_setup(d, cells, NULL, FALSE))
})

test_that("the engine leaves a calibrated design to the per-cell path", {
  for (name in c("cal", "cal_srs")) {
    d <- cell_golden_design(name)
    expect_null(engine_setup_of(d))
    expect_engine_matches(function() get_means(d, y1, group = group))
  }
})

test_that("a multistage design with an FPC takes the per-cell path", {
  df <- make_survey_data(n = 400, n_psu = 40, n_ssu = 4, seed = 3)
  d <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    fpc = c(fpc, fpc2),
    weights = wt,
    nest = TRUE
  )
  expect_null(engine_setup_of(d))

  # Without a population size only stage 1 enters the variance
  d1 <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    weights = wt,
    nest = TRUE
  )
  expect_identical(engine_setup_of(d1)$route, "taylor")
})

test_that("two-phase and nonprob designs take the per-cell path", {
  tph <- as_survey_twophase(
    as_survey(
      make_survey_data(design = "twophase", seed = 3),
      ids = psu,
      strata = strata,
      weights = wt,
      nest = TRUE
    ),
    subset = subset,
    method = "approx"
  )
  np <- as_survey_nonprob(engine_frame(), weights = wt)
  test_invariants(tph)
  test_invariants(np)
  expect_null(engine_setup_of(tph))
  expect_null(engine_setup_of(np))
})

test_that("an unknown lonely.psu value takes the per-cell path", {
  withr::local_options(survey.lonely.psu = "unknown")
  expect_null(engine_setup_of(engine_taylor()))
})

test_that("an FPC that varies in a stratum or gives NA goes per-cell", {
  d <- engine_taylor()
  mats <- .build_cluster_matrices(d@data, d@variables)
  expect_false(is.null(.cell_engine_psu_frame(mats, "remove")))

  varies <- mats
  varies$fpcs$popsize[1L, 1L] <- varies$fpcs$popsize[1L, 1L] + 7
  expect_null(.cell_engine_psu_frame(varies, "remove"))

  na_fpc <- mats
  na_fpc$fpcs$popsize[5L, 1L] <- NA
  expect_null(.cell_engine_psu_frame(na_fpc, "remove"))
})

test_that("an FPC that varies in a stratum gives one result on shuffled rows", {
  df <- engine_frame()
  df$fpc[df$strata == "stratum_1"][1:3] <- df$fpc[df$strata == "stratum_1"][
    1:3
  ] +
    9
  for (seed in 1:3) {
    shuffled <- df[withr::with_seed(seed, sample.int(nrow(df))), ]
    d <- engine_taylor(shuffled)
    expect_null(engine_setup_of(d))
    expect_engine_matches(function() get_means(d, y1, group = group))
    expect_engine_matches(function() get_totals(d, y1, group = group))
    expect_engine_matches(function() get_ratios(d, y1, y3p1, group = group))
  }
})

test_that("PSUs are (stratum, cluster) pairs when a cluster spans strata", {
  mats <- list(
    clusters_mat = matrix(c(1L, 1L, 2L, 2L, 1L, 2L), ncol = 1L),
    strata_mat = matrix(c(1L, 1L, 1L, 1L, 2L, 2L), ncol = 1L),
    fpcs = list(sampsize = matrix(2L, 6L, 1L), popsize = NULL)
  )
  pf <- .cell_engine_psu_frame(mats, "remove")
  expect_identical(pf$n_psus, 4L)
  expect_identical(pf$psu, c(1L, 1L, 2L, 2L, 3L, 4L))
  expect_identical(pf$strata, c(1L, 1L, 2L, 2L))
})

test_that("a non-finite value sends the call to the per-cell path", {
  df <- engine_frame()
  df$y1_inf <- df$y1
  df$y1_inf[[3L]] <- Inf
  d_tay <- engine_taylor(df)
  eng <- engine_setup_of(d_tay, keep = !is.na(df$y1_inf))

  expect_null(.mean_cells_engine(eng, df$y1_inf, 30L))
  expect_null(.total_cells_engine(eng, df$y1_inf, NULL, TRUE, 30L))
  expect_null(.ratio_cells_engine(eng, df$y1_inf, df$y2, 30L))
  expect_null(.ratio_cells_engine(eng, df$y2, df$y1_inf, 30L))

  expect_engine_matches(function() get_means(d_tay, y1_inf, group = group))
  expect_engine_matches(function() get_totals(d_tay, y1_inf))
  expect_engine_matches(function() get_ratios(d_tay, y1_inf, y2))
})

test_that("a weight column the validator refuses takes the per-cell path", {
  expect_true(.cell_engine_weights_valid(c(1, 2.5)))
  expect_true(.cell_engine_weights_valid(c(1, NA)))
  expect_true(.cell_engine_weights_valid(c(1, NaN)))
  expect_true(.cell_engine_weights_valid(c(NA_real_, NA_real_)))
  expect_true(.cell_engine_weights_valid(c(1L, 3L)))
  expect_false(.cell_engine_weights_valid(c(1L, 0L)))
  expect_false(.cell_engine_weights_valid(c(1, 0)))
  expect_false(.cell_engine_weights_valid(c(1, -1)))
  expect_false(.cell_engine_weights_valid(c(1, Inf)))
  expect_false(.cell_engine_weights_valid(c(1, NA, -Inf)))
  expect_false(.cell_engine_weights_valid(c("1", "2")))

  for (d in list(engine_taylor(), engine_replicate())) {
    expect_false(is.null(engine_setup_of(d, "group")))
    df <- survey_data(d)
    # A row outside every cell still counts: the per-cell path's write
    # validates the whole column.
    df$group[1L] <- NA
    df$wt[1L] <- 0
    S7::prop(d, "data", check = FALSE) <- df
    expect_null(engine_setup_of(d, "group"))
  }
})

test_that("a zero denominator total sends get_ratios() to the per-cell path", {
  df <- engine_frame()
  df$x_zero <- df$y3
  df$x_zero[df$group == "B"] <- 0
  d <- engine_taylor(df)
  eng <- engine_setup_of(d, "group")
  expect_null(.ratio_cells_engine(eng, df$y1, df$x_zero, 30L))
  expect_error(
    get_ratios(d, y1, x_zero, group = group),
    class = "surveycore_error_ratio_zero_denominator"
  )
  expect_error(
    by_cell(function() get_ratios(d, y1, x_zero, group = group)),
    class = "surveycore_error_ratio_zero_denominator"
  )
})

test_that("a denominator that cancels to exactly 0 aborts in a group", {
  # sum() adds in extended precision, where cell "a" totals exactly 0. A
  # platform whose long double is a double adds in double precision, where
  # it totals 5.6e-17 on both paths.
  skip_if_not(.Machine$sizeof.longdouble > 8L, "no extended precision")
  df <- data.frame(
    g = rep(c("a", "b"), each = 4L),
    wt = c(3.4, 5.2, 2, 1, 2, 3, 4, 5),
    x = c(0.1, -0.2, 0.2, 0.3, 1, 2, 3, 4),
    y = c(1, 2, 3, 4, 5, 6, 7, 8)
  )
  d <- as_survey(df, weights = wt)
  df$r1 <- df$wt * 1.5
  df$r2 <- df$wt * 0.5
  df$r3 <- df$wt
  d_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = r1:r3,
    type = "bootstrap"
  )
  for (design in list(d, d_rep)) {
    expect_error(
      get_ratios(design, y, x, group = g, min_cell_n = 1L),
      class = "surveycore_error_ratio_zero_denominator"
    )
    expect_error(
      by_cell(function() get_ratios(design, y, x, group = g, min_cell_n = 1L)),
      class = "surveycore_error_ratio_zero_denominator"
    )
  }
})

# ── 2. Engine against the per-cell path: Taylor ───────────────────────────────

test_that("Taylor means agree with the per-cell path, ungrouped and grouped", {
  d <- engine_taylor()
  expect_engine_matches(function() get_means(d, y1))
  expect_engine_matches(function() get_means(d, y1_na, group = c(group, g2)))
  r <- expect_engine_matches(function() {
    get_means(
      d,
      y1,
      group = group,
      variance = c("se", "deff"),
      n_weighted = TRUE
    )
  })
  expect_identical(dim(attr(r, ".vcov")), c(3L, 3L))
})

test_that("Taylor numeric, population and factor totals agree with per-cell", {
  d <- engine_taylor()
  expect_engine_matches(function() get_totals(d, y1, group = c(group, g2)))
  expect_engine_matches(function() get_totals(d, group = group))
  expect_engine_matches(function() get_totals(d))
  r <- expect_engine_matches(function() {
    get_totals(
      d,
      cat,
      group = group,
      n_weighted = TRUE,
      variance = c("se", "deff")
    )
  })
  expect_identical(nrow(r), 9L)
  expect_engine_matches(function() get_totals(d, chr, group = c(group, g2)))
  expect_engine_matches(function() get_totals(d, cat))
})

test_that("Taylor ratios agree with the per-cell path, ungrouped and grouped", {
  d <- engine_taylor()
  expect_engine_matches(function() get_ratios(d, y1, y3p1))
  expect_engine_matches(function() {
    get_ratios(d, y1_na, y3p1, group = c(group, g2), n_weighted = TRUE)
  })
})

test_that("designs with no strata, no clusters or probabilities agree", {
  df <- engine_frame()
  designs <- list(
    srs = as_survey(df, weights = wt),
    strat = as_survey(df, strata = strata, weights = wt),
    clus = as_survey(df, ids = psu, weights = wt),
    probs = as_survey(df, ids = psu, strata = strata, probs = p, nest = TRUE),
    tibble = engine_taylor(tibble::as_tibble(df))
  )
  for (d in designs) {
    expect_engine_matches(function() get_means(d, y1, group = c(group, g2)))
    expect_engine_matches(function() get_totals(d, cat, group = group))
    expect_engine_matches(function() get_ratios(d, y1, y3p1, group = group))
  }
})

test_that("NA group values leave their rows out of every cell", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() get_means(d, y1, group = group_na))
  expect_false(anyNA(r$group_na))
  expect_engine_matches(function() get_totals(d, y1, group = group_na))
  expect_engine_matches(function() get_ratios(d, y1, y3p1, group = group_na))
})

test_that("an all-NA variable gives empty cells, as on the per-cell path", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() get_means(d, y_allna, group = group))
  expect_identical(r$n, c(0L, 0L, 0L))
  expect_true(all(is.na(r$mean)))
  expect_engine_matches(function() get_totals(d, y_allna, group = group))
  r <- expect_engine_matches(function() {
    get_ratios(d, y_allna, y3p1, n_weighted = TRUE)
  })
  expect_identical(r$n, 0L)
  expect_true(is.na(r$n_weighted))
})

test_that("a single-level group warns once and agrees with the per-cell path", {
  d <- engine_taylor()
  warn <- "surveycore_warning_single_level"
  expect_engine_matches(function() get_means(d, y1, group = single), warn)
  expect_engine_matches(function() get_totals(d, cat, group = single), warn)
  expect_engine_matches(
    function() get_ratios(d, y1, y3p1, group = single),
    warn
  )
})

test_that("small cells warn once and agree with the per-cell path", {
  d <- engine_taylor()
  warn <- "surveycore_warning_small_cell"
  expect_engine_matches(
    function() get_means(d, y1, group = c(group, g2), min_cell_n = 120L),
    warn
  )
  expect_engine_matches(
    function() get_totals(d, cat, group = group, min_cell_n = 100L),
    warn
  )
  expect_engine_matches(
    function() get_ratios(d, y1, y3p1, group = c(group, g2), min_cell_n = 120L),
    warn
  )
})

test_that("an empty domain and a partial domain agree with the per-cell path", {
  d <- engine_taylor()
  empty <- .testhelper_mark_domain(d, rep(FALSE, 600L))
  part <- .testhelper_mark_domain(d, survey_data(d)$y2 > 0)

  r <- expect_engine_matches(function() get_means(empty, y1))
  expect_identical(r$n, 0L)
  expect_engine_matches(function() get_totals(empty, y1))
  expect_engine_matches(function() get_ratios(empty, y1, y3p1))
  # Grouped on an empty domain there are no cells: the per-cell path runs
  expect_null(engine_setup_of(empty, "group"))
  expect_engine_matches(
    function() get_means(empty, y1, group = group),
    "surveycore_warning_single_level"
  )

  expect_engine_matches(function() get_means(part, y1, group = c(group, g2)))
  expect_engine_matches(
    function() get_totals(part, cat, group = group),
    "surveycore_warning_small_cell"
  )
  expect_engine_matches(function() get_ratios(part, y1, y3p1, group = group))
})

test_that("a zero-weight Taylor cell is empty; writes abort as before", {
  # The constructors refuse a zero weight; a design saved before that check
  # can still hold one, so the data is written without the validators. The
  # engine leaves such a design to the per-cell path.
  d <- engine_taylor()
  df <- survey_data(d)
  df$wt[1:20] <- 0
  df$wt[df$group == "C" & df$g2 == "v"] <- 0
  S7::prop(d, "data", check = FALSE) <- df

  r <- get_means(
    d,
    y1,
    group = c(group, g2),
    n_weighted = TRUE,
    variance = c("se", "deff"),
    min_cell_n = 1L
  )
  zero <- r$group == "C" & r$g2 == "v"
  expect_identical(r$n[zero], 0L)
  expect_identical(r$n_weighted[zero], 0)
  expect_true(is.na(r$mean[zero]))
  r <- get_totals(d, y1, group = c(group, g2), min_cell_n = 1L)
  expect_true(is.na(r$total[r$group == "C" & r$g2 == "v"]))
  # Factor and character totals and Taylor ratios write columns to the
  # design (one indicator per level, the linearized variable). The write
  # runs the weight validator, which refuses the zero weights.
  expect_error(
    get_totals(d, cat, group = c(group, g2)),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_error(
    get_totals(d, chr, group = c(group, g2)),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_error(
    get_ratios(d, y1, y3p1, group = c(group, g2)),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_error(
    get_ratios(d, y1, y3p1),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("a single-PSU stratum agrees under each lonely.psu rule", {
  d <- engine_lonely()
  for (rule in c("remove", "adjust", "average", "certainty")) {
    withr::local_options(survey.lonely.psu = rule)
    expect_engine_matches(function() get_means(d, y1, group = c(group, g2)))
    expect_engine_matches(function() get_totals(d, cat, group = group))
    expect_engine_matches(function() get_ratios(d, y1, y3p1, group = group))
  }
})

test_that("a single-PSU stratum aborts under \"fail\" on both paths", {
  d <- engine_lonely()
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_means(d, y1, group = group),
    class = "surveycore_error_lonely_psu"
  )
  expect_error(
    by_cell(function() get_means(d, y1, group = group)),
    class = "surveycore_error_lonely_psu"
  )
  expect_error(get_ratios(d, y1, y3p1), class = "surveycore_error_lonely_psu")
  expect_error(
    by_cell(function() get_ratios(d, y1, y3p1)),
    class = "surveycore_error_lonely_psu"
  )
})

test_that("more cells than one PSU block agree with the per-cell path", {
  df <- engine_frame()
  df$g40 <- rep_len(seq_len(40L), nrow(df))
  d <- engine_taylor(df)
  expect_engine_matches(function() {
    get_means(d, y1, group = g40, min_cell_n = 1L)
  })
  # 40 cells x 3 levels: one block per 10 cells
  expect_engine_matches(function() {
    get_totals(d, cat, group = g40, min_cell_n = 1L)
  })
})

test_that("a group of one repeated value gets the per-cell mean and deff", {
  df <- engine_constant_frame()
  d <- as_survey(df, ids = psu, strata = st, weights = wt, nest = TRUE)
  stats <- c("se", "deff")
  expect_engine_matches(function() {
    get_means(d, y, group = g, variance = stats)
  })
  expect_engine_matches(function() {
    get_means(d, rating, group = g, variance = stats)
  })
  expect_engine_matches(function() {
    get_totals(d, rating, group = g, variance = stats)
  })
  expect_engine_matches(function() {
    get_ratios(d, y2, x, group = g, variance = stats)
  })
})

# ── 3. Engine against the per-cell path: replicate ────────────────────────────

test_that("replicate means, totals and ratios agree with the per-cell path", {
  for (d in list(
    engine_replicate("bootstrap", mse = TRUE),
    engine_replicate("brr", mse = FALSE)
  )) {
    expect_engine_matches(function() get_means(d, y1))
    expect_engine_matches(function() get_means(d, y1, group = c(group, g2)))
    expect_engine_matches(function() get_totals(d, y1, group = c(group, g2)))
    expect_engine_matches(function() get_totals(d, cat, group = group))
    expect_engine_matches(function() get_totals(d, cat))
    expect_engine_matches(function() get_totals(d, group = group))
    expect_engine_matches(function() get_ratios(d, y1, y3p1))
    expect_engine_matches(function() {
      get_ratios(d, y1, y3p1, group = c(group, g2))
    })
  }
})

test_that("a replicate group of one repeated value gets the per-cell deff", {
  df <- engine_constant_frame()
  for (r in seq_len(30L)) {
    df[[paste0("r", r)]] <- df$wt * ifelse(df$psu == r, 0, 30 / 29)
  }
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = r1:r30,
    type = "JK1"
  )
  stats <- c("se", "deff")
  expect_engine_matches(function() {
    get_means(d, y, group = g, variance = stats)
  })
  expect_engine_matches(function() {
    get_means(d, rating, group = g, variance = stats)
  })
  expect_engine_matches(function() {
    get_ratios(d, y2, x, group = g, variance = stats)
  })
})

test_that("a zero main weight aborts replicate factor totals as before", {
  d <- engine_replicate()
  df <- survey_data(d)
  df$wt[1:20] <- 0
  df$chr <- rep_len(c("x", "y"), nrow(df))
  S7::prop(d, "data", check = FALSE) <- df
  # Means, numeric totals and replicate ratios write no column: they return
  # a result, as before the cell engine.
  expect_s3_class(get_means(d, y1, group = group), "data.frame")
  expect_s3_class(get_totals(d, y1, group = group), "data.frame")
  expect_s3_class(get_ratios(d, y1, y3p1, group = group), "data.frame")
  expect_error(
    get_totals(d, cat, group = group),
    class = "surveycore_error_weights_nonpositive"
  )
  expect_error(
    get_totals(d, chr),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("a replicate with zero weights in a cell is dropped on both paths", {
  d <- engine_replicate()
  df <- survey_data(d)
  df$repwt_3[df$group == "B"] <- 0
  d@data <- df
  r <- expect_engine_matches(function() {
    get_means(d, y1, group = group, variance = "se")
  })
  expect_false(anyNA(r$se))
  expect_engine_matches(function() get_ratios(d, y1, y3p1, group = group))
})

test_that("a cell whose replicate estimates are all NA aborts on both paths", {
  d <- engine_replicate()
  df <- survey_data(d)
  for (col in grep("^repwt_", names(df), value = TRUE)) {
    df[[col]][df$group == "B"] <- 0
  }
  d@data <- df
  expect_error(
    get_means(d, y1, group = group),
    class = "surveycore_error_all_replicates_na"
  )
  expect_error(
    by_cell(function() get_means(d, y1, group = group)),
    class = "surveycore_error_all_replicates_na"
  )
  expect_error(
    get_ratios(d, y1, y3p1, group = group),
    class = "surveycore_error_all_replicates_na"
  )
})

# ── 4. Oracle: grouped results against survey::svyby() ────────────────────────

# survey::svyby() rows come sorted by the group columns, the last fastest;
# surveycore rows sort by the first group column first. Match by key.
engine_svyby_index <- function(sc, sv, groups) {
  key <- function(x) {
    do.call(
      paste,
      c(lapply(groups, function(g) as.character(x[[g]])), sep = "|")
    )
  }
  idx <- match(key(sc), key(sv))
  expect_false(anyNA(idx))
  idx
}

test_that("grouped Taylor statistics with an FPC match svyby() [oracle]", {
  skip_if_not_installed("survey")
  df <- engine_frame()
  sc <- engine_taylor(df)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    fpc = ~fpc,
    weights = ~wt,
    nest = TRUE,
    data = df
  )
  g <- c("group", "g2")

  m <- get_means(sc, y1_na, group = c(group, g2), variance = c("se", "ci"))
  sv_m <- survey::svyby(
    ~y1_na,
    ~ group + g2,
    sv,
    survey::svymean,
    na.rm = TRUE,
    covmat = TRUE
  )
  i <- engine_svyby_index(m, sv_m, g)
  expect_equal(m$mean, sv_m$y1_na[i], tolerance = 1e-10)
  expect_equal(m$se, sv_m$se[i], tolerance = 1e-8)
  expect_equal(m$ci_low, unname(confint(sv_m)[i, 1]), tolerance = 1e-6)
  expect_equal(unname(vcov(m)), unname(vcov(sv_m)[i, i]), tolerance = 1e-8)

  t <- get_totals(sc, y1_na, group = c(group, g2), variance = "se")
  sv_t <- survey::svyby(
    ~y1_na,
    ~ group + g2,
    sv,
    survey::svytotal,
    na.rm = TRUE
  )
  i <- engine_svyby_index(t, sv_t, g)
  expect_equal(t$total, sv_t$y1_na[i], tolerance = 1e-10)
  expect_equal(t$se, sv_t$se[i], tolerance = 1e-8)

  r <- get_ratios(sc, y1_na, y3p1, group = c(group, g2), variance = "se")
  sv_r <- survey::svyby(
    ~y1_na,
    ~ group + g2,
    denominator = ~y3p1,
    sv,
    survey::svyratio,
    na.rm = TRUE
  )
  i <- engine_svyby_index(r, sv_r, g)
  expect_equal(r$ratio, sv_r[["y1_na/y3p1"]][i], tolerance = 1e-10)
  expect_equal(r$se, sv_r[["se.y1_na/y3p1"]][i], tolerance = 1e-8)
})

test_that("grouped means with a lonely PSU match svyby() [oracle]", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  df <- engine_frame()
  df$strata[df$psu == "psu_1"] <- "stratum_lonely"
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    nest = TRUE,
    data = df
  )

  m <- get_means(sc, y1, group = group, variance = "se")
  sv_m <- survey::svyby(~y1, ~group, sv, survey::svymean)
  i <- engine_svyby_index(m, sv_m, "group")
  expect_equal(m$mean, sv_m$y1[i], tolerance = 1e-10)
  expect_equal(m$se, sv_m$se[i], tolerance = 1e-8)
})

test_that("grouped bootstrap totals and ratios match svyby() [oracle]", {
  skip_if_not_installed("survey")
  sc <- engine_replicate("bootstrap", mse = TRUE)
  df <- survey_data(sc)
  expect_no_warning(
    sv <- survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = "repwt_",
      type = "bootstrap",
      combined.weights = TRUE,
      mse = TRUE
    )
  )
  g <- c("group", "g2")

  t <- get_totals(sc, y1, group = c(group, g2), variance = c("se", "ci"))
  sv_t <- survey::svyby(~y1, ~ group + g2, sv, survey::svytotal, covmat = TRUE)
  i <- engine_svyby_index(t, sv_t, g)
  expect_equal(t$total, sv_t$y1[i], tolerance = 1e-10)
  expect_equal(t$se, sv_t$se[i], tolerance = 1e-8)
  expect_equal(t$ci_high, unname(confint(sv_t)[i, 2]), tolerance = 1e-6)
  expect_equal(unname(vcov(t)), unname(vcov(sv_t)[i, i]), tolerance = 1e-8)

  f <- get_totals(sc, cat, group = group, variance = "se")
  sv_f <- survey::svyby(~cat, ~group, sv, survey::svytotal)
  for (lvl in levels(df$cat)) {
    rows <- f$cat == lvl
    i <- match(f$group[rows], sv_f$group)
    expect_equal(
      f$total[rows],
      sv_f[[paste0("cat", lvl)]][i],
      tolerance = 1e-10
    )
    # svyby() names the SE columns se1, se2, ... in level order
    se_col <- paste0("se", match(lvl, levels(df$cat)))
    expect_equal(f$se[rows], sv_f[[se_col]][i], tolerance = 1e-8)
  }

  r <- get_ratios(sc, y1, y3p1, group = c(group, g2), variance = "se")
  sv_r <- survey::svyby(
    ~y1,
    ~ group + g2,
    denominator = ~y3p1,
    sv,
    survey::svyratio
  )
  i <- engine_svyby_index(r, sv_r, g)
  expect_equal(r$ratio, sv_r[["y1/y3p1"]][i], tolerance = 1e-10)
  expect_equal(r$se, sv_r[["se.y1/y3p1"]][i], tolerance = 1e-8)
})

test_that("grouped BRR means with mse = FALSE match survey::svyby() [oracle]", {
  skip_if_not_installed("survey")
  sc <- engine_replicate("brr", mse = FALSE)
  df <- survey_data(sc)
  expect_no_warning(
    sv <- survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = "repwt_",
      type = "BRR",
      combined.weights = TRUE,
      mse = FALSE
    )
  )
  m <- get_means(sc, y1, group = c(group, g2), variance = "se")
  sv_m <- survey::svyby(~y1, ~ group + g2, sv, survey::svymean, covmat = TRUE)
  i <- engine_svyby_index(m, sv_m, c("group", "g2"))
  expect_equal(m$mean, sv_m$y1[i], tolerance = 1e-10)
  expect_equal(m$se, sv_m$se[i], tolerance = 1e-8)
  expect_equal(unname(vcov(m)), unname(vcov(sv_m)[i, i]), tolerance = 1e-8)
})
