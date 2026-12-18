# Tests for the cell engine of get_quantiles(): .quantile_cells(),
# .quantile_cells_engine() and its helpers in
# R/analysis-quantiles-helpers.R, and .repweights_rank_cells() and
# .gram_decide() in R/analysis-helpers.R.
#
# Four kinds of block, as in test-analysis-freqs-engine.R:
#   1. Routes: which inputs the engine takes and which keep the per-cell
#      path. quantiles_path() reports the path a call took.
#   2. Engine against the per-cell path: expect_engine_matches() runs each
#      call twice, once as it is and once with .cell_engine_setup() mocked
#      to NULL. The two results agree to 1e-12 and raise the same warnings.
#      A quantile is a step function of the weights, so ties, equal weights
#      and probabilities that land on a cumulative weight are tested here.
#   3. The replicate rank of each cell.
#   4. Oracle: grouped quantiles against survey::svyby(svyquantile).
#
# The fixtures are in helper-cell-engine.R.

# Runs fn() and returns the path .quantile_cells() took: "engine" or
# "per-cell".
quantiles_path <- function(fn) {
  path <- "engine"
  per_cell <- .quantile_cells_by_cell
  testthat::local_mocked_bindings(
    .quantile_cells_by_cell = function(...) {
      path <<- "per-cell"
      per_cell(...)
    }
  )
  fn()
  path
}

# A legacy design: the data is written without the validators, as a file
# saved before a check can hold it.
quantiles_legacy <- function(d, df) {
  S7::prop(d, "data", check = FALSE) <- df
  d
}

# An SRS design of 3 groups: "a" has 8 rows of weight 2 with values 1 to 8,
# "b" one row, "c" 5 rows of one value. All weights are equal.
quantiles_steps_design <- function() {
  df <- data.frame(
    g = c(rep("a", 8), "b", rep("c", 5)),
    y = c(1:8, 4, rep(3, 5)),
    wt = 2
  )
  as_survey(df, weights = wt)
}

# A replicate design with R = 10 replicate columns and two cells of 500
# rows, so .repweights_rank_cells() can settle a cell on its spread rows.
quantiles_rank_frame <- function(seed = 5L) {
  withr::with_seed(seed, {
    n <- 1000L
    df <- data.frame(
      g = rep(c("a", "b"), each = n / 2L),
      wt = stats::rlnorm(n, 2, 0.5),
      y = stats::rnorm(n)
    )
    psu <- rep(seq_len(50L), each = n / 50L)
    for (r in seq_len(10L)) {
      df[[paste0("rw_", r)]] <- df$wt * stats::rexp(50L)[psu]
    }
  })
  df
}

quantiles_rank_design <- function(df = quantiles_rank_frame()) {
  as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("rw_"),
    type = "bootstrap",
    mse = TRUE
  )
}

# ── 1. Routes ─────────────────────────────────────────────────────────────────

test_that("get_quantiles() takes the engine on a Taylor or replicate design", {
  d_tay <- engine_taylor()
  d_rep <- engine_replicate()
  test_invariants(d_tay)
  test_invariants(d_rep)
  expect_identical(
    quantiles_path(function() get_quantiles(d_tay, y1)),
    "engine"
  )
  expect_identical(
    quantiles_path(function() get_quantiles(d_tay, y1, group = group)),
    "engine"
  )
  expect_identical(
    quantiles_path(function() get_quantiles(d_rep, y1)),
    "engine"
  )
  expect_identical(
    quantiles_path(function() get_quantiles(d_rep, y1, group = group)),
    "engine"
  )
})

test_that("get_quantiles() with na.rm = FALSE takes the per-cell path", {
  d <- engine_taylor()
  expect_identical(
    quantiles_path(function() {
      get_quantiles(d, y1_na, group = group, na.rm = FALSE)
    }),
    "per-cell"
  )
  r <- expect_engine_matches(function() {
    get_quantiles(d, y1_na, group = group, na.rm = FALSE)
  })
  expect_true(all(is.na(r$estimate)))
})

test_that("get_quantiles() on a calibrated design takes the per-cell path", {
  for (name in c("cal", "cal_srs")) {
    d <- cell_golden_design(name)
    expect_identical(
      quantiles_path(function() get_quantiles(d, y1, group = group)),
      "per-cell"
    )
  }
})

test_that("get_quantiles() on a multistage design with an FPC goes per-cell", {
  df <- make_survey_data(n = 400, n_psu = 40, n_ssu = 4, seed = 3)
  d <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    fpc = c(fpc, fpc2),
    weights = wt,
    nest = TRUE
  )
  expect_identical(quantiles_path(function() get_quantiles(d, y1)), "per-cell")
  expect_engine_matches(function() get_quantiles(d, y1, group = group))
})

test_that("get_quantiles() on two-phase and nonprob designs goes per-cell", {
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
  # The SRS fallback warning shows once per session: mark it shown
  old <- .surveycore_session$nonprob_srs_warned
  .surveycore_session$nonprob_srs_warned <- TRUE
  withr::defer(.surveycore_session$nonprob_srs_warned <- old)
  expect_identical(
    quantiles_path(function() get_quantiles(tph, y1, min_cell_n = 1L)),
    "per-cell"
  )
  expect_identical(quantiles_path(function() get_quantiles(np, y1)), "per-cell")
})

test_that("get_quantiles() under an unknown lonely.psu value goes per-cell", {
  d <- engine_taylor()
  withr::local_options(survey.lonely.psu = "unknown")
  expect_null(engine_setup_of(d))
  expect_identical(quantiles_path(function() get_quantiles(d, y1)), "per-cell")
})

test_that("an FPC that varies in a stratum sends get_quantiles() per-cell", {
  df <- engine_frame()
  in_s1 <- which(df$strata == "stratum_1")[1:3]
  df$fpc[in_s1] <- df$fpc[in_s1] + 9
  d <- engine_taylor(df)
  expect_identical(
    quantiles_path(function() get_quantiles(d, y1, group = group)),
    "per-cell"
  )
  expect_engine_matches(function() get_quantiles(d, y1, group = group))
})

test_that("an NA FPC sends get_quantiles() per-cell", {
  df <- engine_frame()
  df$fpc[df$strata == "stratum_2"] <- NA
  d <- quantiles_legacy(engine_taylor(), df)
  # The per-cell path fails on it with a base R error, as before this change
  expect_null(engine_setup_of(d))
  expect_identical(
    quantiles_path(function() {
      expect_error(get_quantiles(d, y1), "missing value")
    }),
    "per-cell"
  )
})

test_that("a weight the validator refuses sends get_quantiles() per-cell", {
  for (bad in c(0, -1)) {
    d <- engine_taylor()
    df <- survey_data(d)
    df$wt[1:5] <- bad
    d <- quantiles_legacy(d, df)
    expect_identical(
      quantiles_path(function() get_quantiles(d, y1, group = group)),
      "per-cell"
    )
    expect_engine_matches(function() get_quantiles(d, y1, group = group))
  }
})

test_that("an infinite value sends get_quantiles() per-cell", {
  df <- engine_frame()
  df$y_inf <- df$y1
  df$y_inf[c(3, 40)] <- c(Inf, -Inf)
  d <- engine_taylor(df)
  expect_identical(
    quantiles_path(function() get_quantiles(d, y_inf, group = group)),
    "per-cell"
  )
  expect_engine_matches(function() get_quantiles(d, y_inf, group = group))
})

test_that("a non-finite influence value makes the engine step return NULL", {
  d <- engine_taylor()
  eng <- engine_setup_of(d, keep = !is.na(d@data$y1))
  eng$w_sum <- eng$w_sum * 0
  expect_null(.quantile_cells_engine(eng, d, d@data$y1, 0.5, 0.95, 30L))
})

test_that("a non-atomic column aborts before the cells, as before", {
  d <- engine_taylor()
  df <- survey_data(d)
  df$lc <- as.list(df$y1)
  d <- quantiles_legacy(d, df)
  expect_error(
    get_quantiles(d, lc),
    class = "surveycore_error_non_numeric_variable"
  )
})

test_that("an all-NA replicate column aborts on both paths", {
  d <- engine_replicate()
  df <- survey_data(d)
  for (col in grep("^repwt_", names(df), value = TRUE)) {
    df[[col]][df$group == "B"] <- 0
  }
  d@data <- df
  expect_identical(
    quantiles_path(function() {
      expect_error(
        get_quantiles(d, y1, group = group),
        class = "surveycore_error_all_replicates_na"
      )
    }),
    "engine"
  )
  expect_error(
    by_cell(function() get_quantiles(d, y1, group = group)),
    class = "surveycore_error_all_replicates_na"
  )
})

# ── 2. Engine against the per-cell path ───────────────────────────────────────

test_that("Taylor quantiles agree with the per-cell path", {
  d <- engine_taylor()
  vc <- c("se", "ci", "var", "cv", "moe", "deff")
  expect_engine_matches(function() get_quantiles(d, y1, variance = vc))
  expect_engine_matches(function() {
    get_quantiles(
      d,
      y1_na,
      probs = c(0.9, 0.1, 0.5),
      group = c(group, g2),
      variance = vc,
      n_weighted = TRUE,
      min_cell_n = 1L
    )
  })
  expect_engine_matches(
    function() get_quantiles(d, y1, group = group, conf_level = 0.8)
  )
  expect_engine_matches(function() get_quantiles(d, y1, probs = 0.5))
})

test_that("replicate quantiles agree with the per-cell path", {
  for (d in list(
    engine_replicate(),
    engine_replicate("jk1", mse = FALSE),
    engine_replicate("brr")
  )) {
    expect_engine_matches(function() {
      get_quantiles(d, y1, variance = c("se", "ci"), n_weighted = TRUE)
    })
    expect_engine_matches(function() {
      get_quantiles(
        d,
        y3,
        probs = c(0.1, 0.5, 0.9),
        group = c(group, g2),
        min_cell_n = 1L
      )
    })
  }
})

test_that("repeated values and repeated probabilities agree", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() {
    get_quantiles(d, y3, probs = c(0.5, 0.25, 0.5), group = group)
  })
  expect_equal(
    r$estimate[r$quantile == "p50"][c(TRUE, FALSE)],
    r$estimate[r$quantile == "p50"][c(FALSE, TRUE)],
    tolerance = 1e-12
  )
  d_rep <- engine_replicate()
  expect_engine_matches(function() {
    get_quantiles(d_rep, y3, probs = c(0.5, 0.5), group = group)
  })
})

test_that("a probability on a cumulative weight agrees and takes that value", {
  # Group "a": 8 equal weights, so p = 0.25 and 0.5 land on the cumulative
  # weights of rows 2 and 4 exactly; the lower quantile is the value there.
  # Group "b" has one row; group "c" holds one value.
  d <- quantiles_steps_design()
  r <- expect_engine_matches(
    function() {
      get_quantiles(d, y, probs = c(0.25, 0.5, 0.6), group = g, min_cell_n = 1L)
    }
  )
  expect_equal(r$estimate[r$g == "a"], c(2, 4, 5), tolerance = 1e-12)
  expect_equal(r$estimate[r$g == "b"], rep(4, 3), tolerance = 1e-12)
  expect_equal(r$estimate[r$g == "c"], rep(3, 3), tolerance = 1e-12)
  expect_identical(r$n, rep(c(8L, 1L, 5L), each = 3L))
})

test_that("a cell of one repeated value agrees, with a zero-width interval", {
  df <- engine_constant_frame()
  d <- as_survey(df, ids = psu, strata = st, weights = wt)
  r <- expect_engine_matches(function() {
    get_quantiles(d, rating, group = g, variance = c("se", "ci"))
  })
  in_a <- r$g == "a"
  expect_equal(r$estimate[in_a], rep(5, 3), tolerance = 1e-12)
  expect_equal(r$ci_low[in_a], rep(5, 3), tolerance = 1e-12)
  expect_equal(r$se[in_a], rep(0, 3), tolerance = 1e-12)
  expect_engine_matches(function() get_quantiles(d, y, group = g))
})

test_that("an all-NA variable and an empty domain agree with NA rows", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() get_quantiles(d, y_allna))
  expect_true(all(is.na(r$estimate)))
  expect_identical(r$n, rep(0L, 3L))
  d_rep <- engine_replicate()
  df <- survey_data(d_rep)
  df$y_allna <- NA_real_
  d_rep@data <- df
  expect_engine_matches(function() get_quantiles(d_rep, y_allna))
  for (dd in list(d, d_rep)) {
    dd@data[[SURVEYCORE_DOMAIN_COL]] <- rep(FALSE, nrow(dd@data))
    r <- expect_engine_matches(function() get_quantiles(dd, y1, probs = 0.5))
    expect_identical(r$n, 0L)
  }
})

test_that("a group with no non-NA value agrees with NA rows for that group", {
  df <- engine_frame()
  df$y_part <- df$y1
  df$y_part[df$group == "B"] <- NA
  d <- engine_taylor(df)
  r <- expect_engine_matches(function() get_quantiles(d, y_part, group = group))
  expect_true(all(is.na(r$estimate[r$group == "B"])))
  expect_identical(r$n[r$group == "B"], rep(0L, 3L))
})

test_that("NA group values agree and give no row", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() get_quantiles(d, y1, group = group_na))
  expect_false(anyNA(r$group_na))
})

test_that("a stratum with one PSU agrees under every lonely.psu rule", {
  d <- engine_lonely()
  for (rule in c("remove", "adjust", "average", "certainty")) {
    withr::local_options(survey.lonely.psu = rule)
    expect_engine_matches(function() get_quantiles(d, y1, group = g2))
  }
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_quantiles(d, y1, group = g2),
    class = "surveycore_error_lonely_psu"
  )
  expect_error(
    by_cell(function() get_quantiles(d, y1, group = g2)),
    class = "surveycore_error_lonely_psu"
  )
})

test_that("a replicate weight of 0 for a whole cell drops those replicates", {
  # JK1 zeroes one PSU per replicate; a cell inside one PSU has a replicate
  # with no weight, whose estimate is NA and is dropped, as per cell.
  d <- engine_replicate("jk1", mse = FALSE)
  df <- survey_data(d)
  df$tiny <- ifelse(df$psu == df$psu[[1L]], "in", "out")
  d@data <- df
  expect_engine_matches(function() {
    get_quantiles(d, y1, group = tiny, min_cell_n = 1L)
  })
})

test_that("integer values and a tibble design agree", {
  df <- engine_frame()
  df$y_int <- as.integer(df$y3)
  d <- engine_taylor(tibble::as_tibble(df))
  r <- expect_engine_matches(function() get_quantiles(d, y_int, group = group))
  expect_true(is.double(r$estimate))
})

# ── 3. The replicate rank of each cell ────────────────────────────────────────

test_that(".repweights_rank_cells() settles large cells on their spread rows", {
  df <- quantiles_rank_frame()
  rep_mat <- as.matrix(df[grep("^rw_", names(df))])
  rows <- which(seq_len(nrow(df)) %% 7L != 0L)
  g <- ifelse(df$g[rows] == "a", 1L, 2L)
  calls <- 0L
  per_cell <- .repweights_rank
  testthat::local_mocked_bindings(
    .repweights_rank = function(...) {
      calls <<- calls + 1L
      per_cell(...)
    }
  )
  ranks <- .repweights_rank_cells(rep_mat, rows, g, 3L)
  expect_identical(calls, 1L) # the empty third cell only
  expect_identical(ranks, c(10L, 10L, 0L))
})

test_that(".repweights_rank_cells() gives a deficient cell its per-cell rank", {
  df <- quantiles_rank_frame()
  df$rw_10[df$g == "a"] <- df$rw_9[df$g == "a"]
  rep_mat <- as.matrix(df[grep("^rw_", names(df))])
  g <- ifelse(df$g == "a", 1L, 2L)
  ranks <- .repweights_rank_cells(rep_mat, seq_len(nrow(df)), g, 2L)
  expect_identical(
    ranks,
    c(
      .repweights_rank(rep_mat[g == 1L, ]),
      .repweights_rank(rep_mat[g == 2L, ])
    )
  )
  expect_identical(ranks, c(9L, 10L))
})

test_that(".repweights_rank_cells() sends a zero replicate column per cell", {
  df <- quantiles_rank_frame()
  df$rw_3[df$g == "b"] <- 0
  rep_mat <- as.matrix(df[grep("^rw_", names(df))])
  g <- ifelse(df$g == "a", 1L, 2L)
  expect_identical(
    .repweights_rank_cells(rep_mat, seq_len(nrow(df)), g, 2L),
    c(10L, 9L)
  )
})

test_that("a design with spread-row ranks agrees with the per-cell path", {
  df <- quantiles_rank_frame()
  df$y[seq(3, nrow(df), by = 11)] <- NA
  d <- quantiles_rank_design(df)
  expect_engine_matches(function() get_quantiles(d, y, group = g))
  expect_engine_matches(function() get_quantiles(d, y))
})

test_that(".gram_rank() keeps its result after the split into .gram_decide()", {
  df <- quantiles_rank_frame()
  rep_mat <- as.matrix(df[grep("^rw_", names(df))])
  col_sq <- colSums(rep_mat * rep_mat)
  expect_identical(.gram_rank(rep_mat, col_sq, 1e-5), 10L)
  rep_mat[, 10] <- rep_mat[, 9]
  col_sq <- colSums(rep_mat * rep_mat)
  expect_identical(.gram_rank(rep_mat, col_sq, 1e-5), 9L)
  expect_identical(.gram_rank(rep_mat, col_sq, 1e-5, 1:200), 9L)
  # A residual within its error bound of tol^2 is not proved either way
  gram <- matrix(c(1, 0.6, 0.6, 1), 2L)
  expect_null(.gram_decide(gram, c(1, 1), sqrt(0.64 - 1e-14), 4L))
  expect_length(.gram_decide(gram, c(1, 1), 0.5, 4L)$kept, 2L)
})

# ── 4. Oracle: grouped quantiles against survey::svyby(svyquantile) ───────────

test_that("grouped Taylor quantiles match svyby(svyquantile) [oracle]", {
  skip_if_not_installed("survey")
  df <- engine_frame()
  d_sc <- engine_taylor(df)
  d_sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    fpc = ~fpc,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  probs <- c(0.25, 0.5, 0.75)
  sc <- get_quantiles(
    d_sc,
    y1,
    probs = probs,
    group = group,
    variance = c("se", "ci")
  )
  sv <- survey::svyby(
    ~y1,
    ~group,
    d_sv,
    survey::svyquantile,
    quantiles = probs,
    ci = TRUE,
    interval.type = "mean",
    qrule = "math",
    vartype = c("se", "ci")
  )
  sv_long <- function(prefix) {
    as.numeric(t(as.matrix(sv[paste0(prefix, "y1.", probs)])))
  }
  expect_identical(as.character(sc$group), rep(sv$group, each = 3L))
  expect_equal(sc$estimate, sv_long(""), tolerance = 1e-10)
  expect_equal(sc$se, sv_long("se."), tolerance = 1e-8)
  expect_equal(sc$ci_low, sv_long("ci_l."), tolerance = 1e-6)
  expect_equal(sc$ci_high, sv_long("ci_u."), tolerance = 1e-6)
})

test_that("grouped replicate quantiles match svyby(svyquantile) [oracle]", {
  skip_if_not_installed("survey")
  df <- make_survey_data(
    n = 600L,
    n_psu = 60L,
    n_strata = 6L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d_sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  d_sv <- survey::svrepdesign(
    weights = ~wt,
    repweights = as.matrix(df[, repwt_cols]),
    type = "BRR",
    data = df,
    mse = FALSE
  )
  probs <- c(0.25, 0.5, 0.75)
  sc <- get_quantiles(
    d_sc,
    y1,
    probs = probs,
    group = group,
    variance = c("se", "ci")
  )
  sv <- survey::svyby(
    ~y1,
    ~group,
    d_sv,
    survey::svyquantile,
    quantiles = probs,
    ci = TRUE,
    interval.type = "mean",
    qrule = "math",
    vartype = c("se", "ci")
  )
  sv_long <- function(prefix) {
    as.numeric(t(as.matrix(sv[paste0(prefix, "y1.", probs)])))
  }
  expect_identical(as.character(sc$group), rep(sv$group, each = 3L))
  expect_equal(sc$estimate, sv_long(""), tolerance = 1e-10)
  expect_equal(sc$se, sv_long("se."), tolerance = 1e-8)
  expect_equal(sc$ci_low, sv_long("ci_l."), tolerance = 1e-6)
  expect_equal(sc$ci_high, sv_long("ci_u."), tolerance = 1e-6)
})
