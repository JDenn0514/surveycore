# Tests for the cell engine of get_freqs(): .freq_cells(),
# .freq_cells_engine(), .freq_var_engine() and .freq_engine_combine() in
# R/analysis-freqs-helpers.R, and .cell_engine_keep() in
# R/analysis-helpers.R.
#
# Four kinds of block, as in test-analysis-cell-engine.R:
#   1. Routes: which inputs the engine takes and which keep the per-cell
#      path. freqs_path() reports the path a call took.
#   2. and 3. Engine against the per-cell path, Taylor then replicate:
#      expect_engine_matches() runs each call twice, once as it is and once
#      with .cell_engine_setup() mocked to NULL. The two results agree to
#      1e-12 and raise the same warnings.
#   4. Oracle: grouped proportions against survey::svyby(~f, ~g, svymean).
#
# The fixtures are in helper-cell-engine.R.

# Runs fn() and returns the path .freq_cells() took: "engine" or "per-cell".
freqs_path <- function(fn) {
  path <- "engine"
  per_cell <- .freq_cells_by_cell
  testthat::local_mocked_bindings(
    .freq_cells_by_cell = function(...) {
      path <<- "per-cell"
      per_cell(...)
    }
  )
  fn()
  path
}

# A legacy design: the data is written without the validators, as a file
# saved before a check can hold it.
freqs_legacy <- function(d, df) {
  S7::prop(d, "data", check = FALSE) <- df
  d
}

# ── 1. Routes ─────────────────────────────────────────────────────────────────

test_that("get_freqs() takes the engine on a Taylor or replicate design", {
  d_tay <- engine_taylor()
  d_rep <- engine_replicate()
  test_invariants(d_tay)
  test_invariants(d_rep)
  expect_identical(freqs_path(function() get_freqs(d_tay, cat)), "engine")
  expect_identical(
    freqs_path(function() get_freqs(d_tay, cat, group = group)),
    "engine"
  )
  expect_identical(freqs_path(function() get_freqs(d_rep, cat)), "engine")
  expect_identical(
    freqs_path(function() get_freqs(d_rep, cat, group = group)),
    "engine"
  )
})

test_that("get_freqs() with na.rm = FALSE takes the per-cell path", {
  d <- engine_taylor()
  expect_identical(
    freqs_path(function() get_freqs(d, chr, group = group, na.rm = FALSE)),
    "per-cell"
  )
})

test_that("get_freqs() on a calibrated design takes the per-cell path", {
  for (name in c("cal", "cal_srs")) {
    d <- cell_golden_design(name)
    expect_identical(
      freqs_path(function() get_freqs(d, group)),
      "per-cell"
    )
  }
})

test_that("get_freqs() on a multistage design with an FPC goes per-cell", {
  df <- make_survey_data(n = 400, n_psu = 40, n_ssu = 4, seed = 3)
  df$f <- factor(withr::with_seed(3, sample(c("a", "b"), 400, TRUE)))
  d <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    fpc = c(fpc, fpc2),
    weights = wt,
    nest = TRUE
  )
  expect_identical(freqs_path(function() get_freqs(d, f)), "per-cell")
})

test_that("get_freqs() on two-phase and nonprob designs goes per-cell", {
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
  expect_identical(freqs_path(function() get_freqs(tph, group)), "per-cell")
  expect_identical(freqs_path(function() get_freqs(np, cat)), "per-cell")
})

test_that("get_freqs() under an unknown lonely.psu value goes per-cell", {
  d <- engine_taylor()
  withr::local_options(survey.lonely.psu = "unknown")
  expect_null(engine_setup_of(d))
  expect_null(
    .freq_cells_engine(
      .group_cells_or_all(d, character(0), .apply_domain(d), TRUE, 30L),
      d,
      "cat",
      list(cat = .extract_var_meta(d, "cat")),
      TRUE,
      TRUE,
      TRUE
    )
  )
})

test_that("an FPC that varies in a stratum sends get_freqs() per-cell", {
  df <- engine_frame()
  in_s1 <- which(df$strata == "stratum_1")[1:3]
  df$fpc[in_s1] <- df$fpc[in_s1] + 9
  d <- engine_taylor(df)
  expect_identical(
    freqs_path(function() get_freqs(d, cat, group = group)),
    "per-cell"
  )
  expect_engine_matches(function() get_freqs(d, cat, group = group))
})

test_that("a weight the validator refuses sends get_freqs() per-cell", {
  # An infinite weight takes the same route (.cell_engine_weights_valid());
  # the per-cell path then fails on it as before this change
  expect_null(.cell_engine_route(
    freqs_legacy(engine_taylor(), within(engine_frame(), wt[1] <- Inf)),
    TRUE
  ))
  for (bad in c(0, -1)) {
    d <- engine_taylor()
    df <- survey_data(d)
    df$wt[1:5] <- bad
    d <- freqs_legacy(d, df)
    expect_identical(
      freqs_path(function() get_freqs(d, cat, group = group)),
      "per-cell"
    )
    expect_engine_matches(function() get_freqs(d, cat, group = group))
  }
})

test_that("a variable with no non-NA value sends get_freqs() per-cell", {
  d <- engine_taylor()
  expect_identical(
    freqs_path(function() {
      expect_warning(
        get_freqs(d, y_allna, group = group),
        class = "surveycore_warning_all_na_freqs"
      )
    }),
    "per-cell"
  )
  r <- expect_engine_matches(
    function() get_freqs(d, y_allna, group = group),
    "surveycore_warning_all_na_freqs"
  )
  expect_identical(nrow(r), 0L)
})

test_that("a value outside the levels makes the variable step return NULL", {
  d <- engine_taylor()
  eng <- engine_setup_of(d)
  expect_null(.freq_var_engine(eng, d@data$chr, "x"))
  expect_false(is.null(.freq_var_engine(eng, d@data$chr, c("x", "y"))))
})

test_that("an explicit NA factor level sends get_freqs() per-cell", {
  # factor(exclude = NULL) makes NA a level whose rows is.na() calls not NA.
  # The per-cell path gives that level a proportion of 0 and counts its rows
  # in the denominator; the engine keeps that result.
  df <- engine_frame()
  v <- as.character(df$cat)
  v[1:25] <- NA
  df$fna <- factor(v, exclude = NULL)
  d <- engine_taylor(df)
  expect_identical(
    freqs_path(function() get_freqs(d, fna, group = g2)),
    "per-cell"
  )
  r <- expect_engine_matches(function() get_freqs(d, fna, variance = "se"))
  na_lvl <- is.na(r$fna)
  expect_identical(r$n[na_lvl], 0L)
  expect_equal(r$pct[na_lvl], 0, tolerance = 1e-12)
})

test_that("a non-atomic column keeps the per-cell order of conditions", {
  d <- engine_taylor()
  df <- survey_data(d)
  df$lc <- as.list(df$chr)
  d <- freqs_legacy(d, df)
  expect_identical(
    freqs_path(function() {
      expect_warning(
        expect_error(get_freqs(d, c(y_allna, lc)), "must be atomic"),
        class = "surveycore_warning_all_na_freqs"
      )
    }),
    "per-cell"
  )
})

test_that("an all-NA replicate column sends get_freqs() per-cell", {
  d <- engine_replicate()
  df <- survey_data(d)
  for (col in grep("^repwt_", names(df), value = TRUE)) {
    df[[col]][df$group == "B"] <- 0
  }
  d@data <- df
  eng <- engine_setup_of(d, "group")
  expect_null(.freq_var_engine(eng, df$cat, levels(df$cat)))
  expect_error(
    get_freqs(d, cat, group = group),
    class = "surveycore_error_all_replicates_na"
  )
  expect_error(
    by_cell(function() get_freqs(d, cat, group = group)),
    class = "surveycore_error_all_replicates_na"
  )
})

test_that(".cell_engine_keep() restricts the rows and counts each cell again", {
  d <- engine_taylor()
  eng <- engine_setup_of(d, "group")
  keep <- !is.na(d@data$y1_na)
  kept <- .cell_engine_keep(eng, keep)
  direct <- engine_setup_of(d, "group", keep = keep)
  for (field in c("rows", "g", "w", "psu", "n_g", "w_sum", "live")) {
    expect_identical(kept[[field]], direct[[field]])
  }
  expect_identical(.cell_engine_keep(eng, rep(TRUE, nrow(d@data))), eng)
})

# ── 2. Engine against the per-cell path: Taylor ───────────────────────────────

test_that("Taylor proportions agree with the per-cell path", {
  d <- engine_taylor()
  vc <- c("se", "ci", "var", "cv", "deff")
  expect_engine_matches(function() get_freqs(d, cat, variance = vc))
  expect_engine_matches(function() {
    get_freqs(
      d,
      cat,
      group = c(group, g2),
      variance = vc,
      n_weighted = TRUE,
      min_cell_n = 1L
    )
  })
  expect_engine_matches(function() get_freqs(d, chr, group = g2))
  expect_engine_matches(function() get_freqs(d, y3, group = group))
})

test_that("a variable with NA values agrees with the per-cell path", {
  df <- engine_frame()
  df$cat_na <- df$cat
  df$cat_na[is.na(df$y1_na)] <- NA
  d <- engine_taylor(df)
  r <- expect_engine_matches(function() {
    get_freqs(d, cat_na, group = group, variance = c("se", "deff"))
  })
  expect_false(anyNA(r$cat_na))
})

test_that("logical, Date, Inf and labelled values agree as levels", {
  df <- engine_frame()
  df$lgl <- df$y1 > 50
  df$day <- as.Date("2024-01-01") + df$y3 %% 3
  df$inf <- c(-Inf, 1, Inf)[df$y3 %% 3 + 1]
  df$coded <- df$y3 %% 3
  d <- engine_taylor(df)
  d <- set_val_labels(d, coded = c("none" = 0, "one" = 1, "two" = 2))
  expect_engine_matches(function() get_freqs(d, lgl, group = group))
  expect_engine_matches(function() get_freqs(d, day))
  expect_engine_matches(function() get_freqs(d, inf, group = g2))
  r <- expect_engine_matches(function() get_freqs(d, coded))
  expect_identical(levels(r$coded), c("none", "one", "two"))
  expect_engine_matches(function() get_freqs(d, coded, label_values = FALSE))
})

test_that("several variables agree, with every naming option", {
  df <- engine_frame()
  df$cat_na <- df$cat
  df$cat_na[is.na(df$y1_na)] <- NA
  d <- engine_taylor(df)
  d <- set_var_label(d, chr = "Letter")
  expect_identical(
    freqs_path(function() get_freqs(d, c(cat, cat_na, chr), group = g2)),
    "engine"
  )
  r <- expect_engine_matches(function() {
    get_freqs(
      d,
      c(cat, cat_na, chr),
      group = g2,
      names_to = "item",
      values_to = "answer",
      variance = c("se", "ci"),
      n_weighted = TRUE
    )
  })
  expect_identical(levels(r$item), c("cat", "cat_na", "Letter"))
  expect_engine_matches(function() {
    get_freqs(d, c(cat, chr), label_vars = FALSE, label_values = FALSE)
  })
  expect_engine_matches(function() {
    get_freqs(d, c(cat, chr), group = group, decimals = 2, name_style = "broom")
  })
})

test_that("several variables give the joint vcov of the per-cell path", {
  d <- engine_taylor()
  r <- expect_engine_matches(function() get_freqs(d, c(cat, chr), group = g2))
  by <- by_cell(function() get_freqs(d, c(cat, chr), group = g2))
  expect_identical(dim(vcov(r)), c(10L, 10L))
  expect_equal(vcov(r), vcov(by), tolerance = 1e-12)
})

test_that("an all-NA variable among several warns in order and agrees", {
  d <- engine_taylor()
  expect_identical(
    freqs_path(function() {
      expect_warning(
        get_freqs(d, c(cat, y_allna, chr), group = g2),
        class = "surveycore_warning_all_na_freqs"
      )
    }),
    "engine"
  )
  expect_engine_matches(
    function() get_freqs(d, c(cat, y_allna, chr), group = g2),
    "surveycore_warning_all_na_freqs"
  )
  expect_engine_matches(
    function() get_freqs(d, c(cat, y_allna, chr), group = single),
    c("surveycore_warning_single_level", "surveycore_warning_all_na_freqs")
  )
})

test_that("a single-level group warns with the get_freqs() wording", {
  d <- engine_taylor()
  expect_identical(
    freqs_path(function() {
      expect_warning(
        get_freqs(d, cat, group = single),
        class = "surveycore_warning_single_level"
      )
    }),
    "engine"
  )
  expect_engine_matches(
    function() get_freqs(d, cat, group = single),
    "surveycore_warning_single_level"
  )
  expect_warning(
    get_freqs(d, cat, group = single),
    regexp = "only one observed level .*estimates will have a single row",
    class = "surveycore_warning_single_level"
  )
  # A group with no non-NA value: get_freqs()'s own wording
  r <- expect_engine_matches(
    function() get_freqs(d, cat, group = y_allna),
    "surveycore_warning_single_level"
  )
  expect_identical(nrow(r), 0L)
  expect_warning(
    get_freqs(d, cat, group = y_allna),
    regexp = "observed levels. Grouped estimates will have a single row",
    class = "surveycore_warning_single_level"
  )
})

test_that("NA group values, unused levels and empty cells agree", {
  df <- engine_frame()
  # Group "C" has no row at level "hi" and no non-NA row of chr in "u"
  df$cat[df$group == "C" & df$cat == "hi"] <- "lo"
  df$chr[df$g2 == "u" & df$group == "C"] <- NA
  d <- engine_taylor(df)
  r <- expect_engine_matches(function() {
    get_freqs(d, cat, group = group_na, variance = c("se", "deff"))
  })
  expect_false("unused" %in% r$cat)
  r <- expect_engine_matches(function() {
    get_freqs(d, cat, group = group, variance = c("se", "deff"))
  })
  empty <- r$group == "C" & r$cat == "hi"
  expect_identical(r$n[empty], 0L)
  expect_equal(r$pct[empty], 0, tolerance = 1e-12)
  expect_equal(r$se[empty], 0, tolerance = 1e-12)
  r <- expect_engine_matches(function() {
    get_freqs(d, chr, group = c(group, g2), n_weighted = TRUE)
  })
  none <- r$group == "C" & r$g2 == "u"
  expect_true(all(is.na(r$pct[none])))
  expect_identical(r$n[none], c(0L, 0L))
  expect_identical(r$n_weighted[none], c(0, 0))
})

test_that("small cells warn once with the per-cell count", {
  d <- engine_taylor()
  expect_warning(
    r <- by_cell(function() get_freqs(d, cat, group = c(group, g2))),
    class = "surveycore_warning_small_cell"
  )
  n_small <- sum(r$n > 0L & r$n < 30L)
  expect_gt(n_small, 0L)
  expect_warning(
    get_freqs(d, cat, group = c(group, g2)),
    regexp = paste0(n_small, " cells have fewer than 30"),
    class = "surveycore_warning_small_cell"
  )
  expect_engine_matches(
    function() get_freqs(d, cat, group = c(group, g2), min_cell_n = 60L),
    "surveycore_warning_small_cell"
  )
})

test_that("an empty domain and a partial domain agree with the per-cell path", {
  d <- engine_taylor()
  empty <- .testhelper_mark_domain(d, rep(FALSE, nrow(d@data)))
  expect_engine_matches(
    function() get_freqs(empty, cat),
    "surveycore_warning_all_na_freqs"
  )
  part <- .testhelper_mark_domain(d, d@data$y1 > 50)
  expect_engine_matches(function() {
    get_freqs(part, cat, group = group, min_cell_n = 1L)
  })
  # One group has no row in the domain
  part_b <- .testhelper_mark_domain(d, d@data$group != "B")
  expect_engine_matches(function() {
    get_freqs(part_b, cat, group = group, min_cell_n = 1L)
  })
})

test_that("a one-row cell has no SRS variance on both paths", {
  d <- engine_taylor()
  one <- .testhelper_mark_domain(d, d@data$g2 == "u" | seq_len(600) == 1L)
  r <- expect_engine_matches(function() {
    get_freqs(one, cat, group = g2, variance = c("se", "deff"), min_cell_n = 1L)
  })
  expect_true(all(is.na(r$deff[r$g2 == "v"])))
})

test_that("zero-weight rows give the per-cell result", {
  d <- engine_taylor()
  df <- survey_data(d)
  df$wt[1:20] <- 0
  df$wt[df$group == "C" & df$g2 == "v"] <- 0
  d <- freqs_legacy(d, df)
  r <- expect_engine_matches(function() {
    get_freqs(d, cat, group = c(group, g2), n_weighted = TRUE, min_cell_n = 1L)
  })
  zero <- r$group == "C" & r$g2 == "v"
  expect_true(all(is.na(r$pct[zero])))
  expect_identical(r$n[zero], c(0L, 0L, 0L))
  expect_identical(r$n_weighted[zero], c(0, 0, 0))
})

test_that("a single-PSU stratum agrees under each lonely.psu rule", {
  d <- engine_lonely()
  for (rule in c("remove", "adjust", "average", "certainty")) {
    withr::local_options(survey.lonely.psu = rule)
    expect_engine_matches(function() get_freqs(d, cat, group = group))
    expect_engine_matches(function() get_freqs(d, c(cat, chr), group = g2))
  }
})

test_that("a single-PSU stratum aborts under \"fail\" on both paths", {
  d <- engine_lonely()
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_freqs(d, cat, group = group),
    class = "surveycore_error_lonely_psu"
  )
  expect_error(
    by_cell(function() get_freqs(d, cat, group = group)),
    class = "surveycore_error_lonely_psu"
  )
})

test_that("more columns than one PSU block agree with the per-cell path", {
  d <- engine_taylor()
  # 3 groups x 2 x 2 = 12 cells, 3 levels: 36 columns. A PSU block holds
  # 32 %/% 3 = 10 cells, so the totals come in two blocks
  r <- expect_engine_matches(
    function() get_freqs(d, cat, group = c(group, g2, chr)),
    "surveycore_warning_small_cell"
  )
  expect_identical(nrow(r), 36L)
})

# ── 3. Engine against the per-cell path: replicate ────────────────────────────

test_that("replicate proportions agree with the per-cell path", {
  for (type in c("bootstrap", "brr", "jk1")) {
    d <- engine_replicate(type, mse = type != "brr")
    expect_engine_matches(function() {
      get_freqs(d, cat, variance = c("se", "ci", "deff"))
    })
    expect_engine_matches(function() {
      get_freqs(
        d,
        cat,
        group = c(group, g2),
        n_weighted = TRUE,
        min_cell_n = 1L
      )
    })
    expect_engine_matches(function() {
      get_freqs(d, c(cat, g2), group = group, min_cell_n = 1L)
    })
  }
})

test_that("replicate NA values and a partial domain agree", {
  d <- engine_replicate()
  df <- survey_data(d)
  df$cat[df$y1 > 60] <- NA
  d@data <- df
  expect_engine_matches(function() get_freqs(d, cat, group = group))
  part <- .testhelper_mark_domain(d, d@data$group != "B")
  expect_engine_matches(function() get_freqs(part, cat, group = group))
})

test_that("a replicate cell with some zero replicate weights agrees", {
  d <- engine_replicate()
  df <- survey_data(d)
  # Rows of group B get weight 0 in the first ten replicates only
  for (col in grep("^repwt_", names(df), value = TRUE)[1:10]) {
    df[[col]][df$group == "B"] <- 0
  }
  d@data <- df
  expect_engine_matches(function() {
    get_freqs(d, cat, group = group, variance = c("se", "ci"))
  })
})

# ── 4. Oracle: grouped proportions against survey::svyby() ────────────────────

# The svyby() name of each get_freqs() row: "<group>.<g2>:<var><level>".
freqs_svyby_key <- function(r, var) {
  paste0(r$group, ".", r$g2, ":", var, as.character(r[[var]]))
}

# The svyby() SE of each coefficient, named as coef(): SE() gives one row per
# group and one column per level, and coef() runs down the columns.
freqs_svyby_se <- function(sv_f) {
  stats::setNames(
    as.vector(as.matrix(survey::SE(sv_f))),
    names(stats::coef(sv_f))
  )
}

test_that("grouped Taylor proportions with an FPC match svyby() [oracle]", {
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
  r <- get_freqs(
    sc,
    cat,
    group = c(group, g2),
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_f <- survey::svyby(~cat, ~ group + g2, sv, survey::svymean, covmat = TRUE)
  key <- freqs_svyby_key(r, "cat")
  est <- stats::coef(sv_f)
  expect_false(anyNA(match(key, names(est))))
  expect_equal(r$pct, unname(est[key]), tolerance = 1e-10)
  expect_equal(r$se, unname(freqs_svyby_se(sv_f)[key]), tolerance = 1e-8)
  expect_equal(r$ci_low, unname(confint(sv_f)[key, 1]), tolerance = 1e-6)
  expect_equal(r$ci_high, unname(confint(sv_f)[key, 2]), tolerance = 1e-6)
  expect_equal(
    unname(vcov(r)),
    unname(vcov(sv_f)[key, key]),
    tolerance = 1e-8
  )
})

test_that("grouped bootstrap proportions match svyby() [oracle]", {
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
  r <- get_freqs(
    sc,
    cat,
    group = c(group, g2),
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_f <- survey::svyby(~cat, ~ group + g2, sv, survey::svymean, covmat = TRUE)
  key <- freqs_svyby_key(r, "cat")
  est <- stats::coef(sv_f)
  expect_false(anyNA(match(key, names(est))))
  expect_equal(r$pct, unname(est[key]), tolerance = 1e-10)
  expect_equal(r$se, unname(freqs_svyby_se(sv_f)[key]), tolerance = 1e-8)
  expect_equal(r$ci_low, unname(confint(sv_f)[key, 1]), tolerance = 1e-6)
  expect_equal(
    unname(vcov(r)),
    unname(vcov(sv_f)[key, key]),
    tolerance = 1e-8
  )
})

test_that("grouped BRR proportions with mse = FALSE match svyby() [oracle]", {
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
  r <- get_freqs(
    sc,
    cat,
    group = c(group, g2),
    variance = "se",
    min_cell_n = 1L
  )
  sv_f <- survey::svyby(~cat, ~ group + g2, sv, survey::svymean)
  key <- freqs_svyby_key(r, "cat")
  est <- stats::coef(sv_f)
  expect_false(anyNA(match(key, names(est))))
  expect_equal(r$pct, unname(est[key]), tolerance = 1e-10)
  expect_equal(r$se, unname(freqs_svyby_se(sv_f)[key]), tolerance = 1e-8)
})
