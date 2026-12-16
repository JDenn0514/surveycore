# tests/testthat/test-s7-classes.R
#
# Tests for S7 class definitions in R/00-s7-classes.R.
#
# Coverage: error-messages.md rows 31–35 (S7 Layer 1 validator errors).
# Per testing-standards.md: validator errors use expect_error(class=) only
# — no expect_snapshot(), because S7 validator messages are not CLI-formatted
# the same way as Layer 3 constructor errors.

# ── Helpers ────────────────────────────────────────────────────────────────────

# Build a minimal variables list for survey_taylor with all keys present.
.taylor_vars <- function(
  weights = "wt",
  ids = NULL,
  strata = NULL,
  fpc = NULL,
  nest = FALSE,
  probs_provided = FALSE
) {
  list(
    ids = ids,
    weights = weights,
    strata = strata,
    fpc = fpc,
    nest = nest,
    probs_provided = probs_provided,
    visible_vars = NULL
  )
}

# Build a minimal variables list for survey_replicate with all keys present.
.rep_vars <- function(
  weights = "wt",
  repweights = c("rw1", "rw2"),
  type = "BRR",
  scale = 1,
  rscales = NULL,
  fpc = NULL,
  fpctype = "fraction",
  fpc_applied = NULL,
  fpc_fraction = NULL,
  mse = TRUE
) {
  list(
    weights = weights,
    repweights = repweights,
    type = type,
    scale = scale,
    rscales = rscales,
    fpc = fpc,
    fpctype = fpctype,
    fpc_applied = fpc_applied,
    fpc_fraction = fpc_fraction,
    mse = mse,
    visible_vars = NULL
  )
}

# A small valid data frame for survey_taylor tests.
.df10 <- function(seed = 42L) {
  set.seed(seed)
  data.frame(
    psu = paste0("psu_", rep(1:5, 2)),
    strata = paste0("s", rep(1:2, each = 5)),
    fpc = rep(c(500L, 600L), each = 5),
    wt = runif(10, 0.5, 2),
    y = rnorm(10),
    stringsAsFactors = FALSE
  )
}

# A small valid data frame for survey_replicate tests.
.df_rep <- function(R = 4L, seed = 42L) {
  set.seed(seed)
  df <- data.frame(
    wt = runif(20, 0.5, 2),
    y = rnorm(20),
    stringsAsFactors = FALSE
  )
  for (i in seq_len(R)) {
    df[[paste0("rw", i)]] <- runif(20, 0.3, 3)
  }
  df
}


# ── survey_metadata ────────────────────────────────────────────────────────────

test_that("survey_metadata() creates object with empty default lists", {
  m <- survey_metadata()
  expect_true(S7::S7_inherits(m, survey_metadata))
  expect_identical(m@variable_labels, list())
  expect_identical(m@value_labels, list())
  expect_identical(m@question_prefaces, list())
  expect_identical(m@notes, list())
  expect_identical(m@transformations, list())
})

test_that("survey_metadata() stores variable labels correctly", {
  m <- survey_metadata(
    variable_labels = list(age = "Age in years", income = "Annual income")
  )
  expect_identical(m@variable_labels$age, "Age in years")
  expect_identical(m@variable_labels$income, "Annual income")
})

test_that("survey_metadata() stores value labels correctly", {
  m <- survey_metadata(
    value_labels = list(sex = c(Male = 1L, Female = 2L))
  )
  expect_identical(m@value_labels$sex, c(Male = 1L, Female = 2L))
})

test_that("survey_metadata() stores universe as empty list by default", {
  m <- survey_metadata()
  expect_identical(m@universe, list())
})

test_that("survey_metadata() stores missing_codes as empty list by default", {
  m <- survey_metadata()
  expect_identical(m@missing_codes, list())
})

test_that("survey_metadata(universe = list(...)) stores value correctly", {
  m <- survey_metadata(
    universe = list(age = "Adults 18+", income = "All respondents")
  )
  expect_identical(m@universe$age, "Adults 18+")
  expect_identical(m@universe$income, "All respondents")
})

test_that("survey_metadata(missing_codes = list(...)) stores value correctly", {
  m <- survey_metadata(missing_codes = list(age = c(Refused = 99L, DK = 98L)))
  expect_identical(m@missing_codes$age, c(Refused = 99L, DK = 98L))
})

test_that("universe @ assignment round-trips on survey_metadata object", {
  m <- survey_metadata()
  m@universe <- list(income = "Employed adults")
  expect_identical(m@universe$income, "Employed adults")
})

test_that("missing_codes @ assignment round-trips on survey_metadata object", {
  m <- survey_metadata()
  m@missing_codes <- list(age = c(-1L, -2L))
  expect_identical(m@missing_codes$age, c(-1L, -2L))
})

test_that("survey_metadata() defaults @var_extra to an empty list", {
  m <- survey_metadata()
  expect_identical(m@var_extra, list())
})

test_that("survey_metadata(var_extra = list(...)) stores the value unchanged", {
  payload <- list(age = list(role = "demographic"))
  m <- survey_metadata(var_extra = payload)
  expect_identical(m@var_extra, payload)
})


# ── survey_base ────────────────────────────────────────────────────────────────

test_that("survey_base cannot be instantiated directly (abstract class)", {
  df <- data.frame(x = 1)
  expect_error(
    survey_base(data = df),
    regexp = "abstract"
  )
})


# ── survey_taylor — happy paths ────────────────────────────────────────────────

test_that("survey_taylor() creates valid object for simple random sample", {
  df <- data.frame(y = rnorm(20), wt = runif(20, 0.5, 2))
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  test_invariants(d)
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$ids, NULL)
  expect_identical(d@variables$strata, NULL)
  expect_identical(d@variables$fpc, NULL)
  expect_false(d@variables$nest)
  expect_false(d@variables$probs_provided)
})

test_that("survey_taylor() creates valid object for stratified cluster design", {
  set.seed(42)
  df <- .df10()
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(
      weights = "wt",
      ids = "psu",
      strata = "strata",
      fpc = "fpc",
      nest = TRUE
    )
  )
  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(d@variables$ids, "psu")
  expect_identical(d@variables$strata, "strata")
  expect_identical(d@variables$fpc, "fpc")
  expect_true(d@variables$nest)
})

test_that("survey_taylor() creates valid object for two-stage cluster design", {
  df <- data.frame(
    psu = paste0("p", rep(1:5, 4)),
    ssu = paste0("s", rep(1:4, 5)),
    wt = runif(20, 1, 3),
    y = rnorm(20),
    stringsAsFactors = FALSE
  )
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(
      weights = "wt",
      ids = c("psu", "ssu")
    )
  )
  expect_identical(d@variables$ids, c("psu", "ssu"))
})

test_that("survey_taylor() allows NA weights (non-NA must be positive)", {
  df <- data.frame(
    wt = c(1.0, NA_real_, 2.0, 0.5),
    y = 1:4
  )
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  expect_true(is.na(d@data$wt[2]))
})

test_that("survey_taylor() has @groups = character(0) in Phase 0", {
  df <- data.frame(y = 1:5, wt = rep(1, 5))
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  expect_identical(d@groups, character(0))
})

test_that("survey_taylor() inherits from survey_base", {
  df <- data.frame(y = 1:5, wt = rep(1, 5))
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  expect_true(S7::S7_inherits(d, survey_base))
})

test_that("survey_taylor() stores empty survey_metadata by default", {
  df <- data.frame(y = 1:5, wt = rep(1, 5))
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  expect_true(S7::S7_inherits(d@metadata, survey_metadata))
  expect_identical(d@metadata@variable_labels, list())
})


# ── survey_taylor — validator error paths (errors 31–35) ──────────────────────

test_that("survey_taylor validator: error 31 — design var not in data", {
  df <- data.frame(y = 1:5, wt = rep(1, 5))
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt", ids = "nonexistent")
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_taylor validator: error 31 — weight col not in data", {
  df <- data.frame(y = 1:5)
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "missing_wt")
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_taylor validator: error 34 — ids is a list-column", {
  df <- data.frame(wt = rep(1, 3), y = 1:3, stringsAsFactors = FALSE)
  df$lc <- list(1, 2, 3) # list-column
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt", ids = "lc")
    ),
    class = "surveycore_error_design_var_list"
  )
})

test_that("survey_taylor validator: error 32 — non-numeric weight column", {
  df <- data.frame(
    wt = c("a", "b", "c"),
    y = 1:3,
    stringsAsFactors = FALSE
  )
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt")
    ),
    class = "surveycore_error_weights_not_numeric"
  )
})

test_that("survey_taylor validator: error 33 — weight of zero", {
  df <- data.frame(wt = c(1, 0, 1), y = 1:3)
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt")
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("survey_taylor validator: error 33 — negative weight", {
  df <- data.frame(wt = c(1, -0.5, 1), y = 1:3)
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt")
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("survey_taylor validator rejects an Inf weight [row IW-1]", {
  df <- data.frame(wt = c(1, Inf, 1), y = 1:3)
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt")
    ),
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_taylor validator rejects an Inf weight written into @data", {
  d <- as_survey(data.frame(wt = c(1, 2, 1), y = 1:3), weights = wt)
  new_data <- survey_data(d)
  new_data$wt[[2L]] <- Inf
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_taylor validator accepts NA and NaN weights", {
  df <- data.frame(wt = c(1, NA, NaN, 2), y = 1:4)
  d <- survey_taylor(data = df, variables = .taylor_vars(weights = "wt"))
  expect_true(S7::S7_inherits(d, survey_taylor))
})

test_that("survey_taylor validator: error 35 — PSU crossing strata", {
  # psu_1 appears in both strata s1 and s2
  df <- data.frame(
    wt = rep(1, 4),
    psu = c("psu_1", "psu_1", "psu_2", "psu_2"),
    strata = c("s1", "s2", "s1", "s2"),
    y = 1:4,
    stringsAsFactors = FALSE
  )
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt", ids = "psu", strata = "strata")
    ),
    class = "surveycore_error_psu_multi_strata"
  )
})

test_that("survey_taylor validator: no PSU error when nest = TRUE", {
  df <- data.frame(
    wt = rep(1, 4),
    psu = c("psu_1", "psu_1", "psu_2", "psu_2"),
    strata = c("s1", "s2", "s1", "s2"),
    y = 1:4,
    stringsAsFactors = FALSE
  )
  # Should NOT warn when nest = TRUE
  expect_no_warning(
    survey_taylor(
      data = df,
      variables = .taylor_vars(
        weights = "wt",
        ids = "psu",
        strata = "strata",
        nest = TRUE
      )
    )
  )
})

test_that("survey_taylor validator rejects an NA stage-2 ids [row CR-1]", {
  df <- .df10()
  df$ssu <- c(NA, paste0("ssu_", 2:10))
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt", ids = c("psu", "ssu"))
    ),
    class = "surveycore_error_ids_na"
  )
})

test_that("survey_taylor validator rejects NA in strata [row CR-2]", {
  df <- .df10()
  df$strata[[3L]] <- NA
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(
        weights = "wt",
        ids = "psu",
        strata = "strata",
        nest = TRUE
      )
    ),
    class = "surveycore_error_strata_na"
  )
})

test_that("survey_taylor validator rejects an NA ids written to @data", {
  df <- .df10()
  d <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt", ids = "psu")
  )
  df$psu[[1L]] <- NA
  expect_error(
    d@data <- df,
    class = "surveycore_error_ids_na"
  )
})


# ── survey_replicate — happy paths ─────────────────────────────────────────────

test_that("survey_replicate() creates valid BRR design", {
  set.seed(1)
  df <- .df_rep(R = 4L)
  d <- survey_replicate(
    data = df,
    variables = .rep_vars(
      weights = "wt",
      repweights = paste0("rw", 1:4),
      type = "BRR"
    )
  )
  expect_true(S7::S7_inherits(d, survey_replicate))
  expect_identical(d@variables$weights, "wt")
  expect_identical(d@variables$repweights, paste0("rw", 1:4))
  expect_identical(d@variables$type, "BRR")
})

test_that("survey_replicate() creates valid JK1 design", {
  set.seed(2)
  df <- .df_rep(R = 10L)
  d <- survey_replicate(
    data = df,
    variables = .rep_vars(
      weights = "wt",
      repweights = paste0("rw", 1:10),
      type = "JK1"
    )
  )
  expect_identical(d@variables$type, "JK1")
})

test_that("survey_replicate() inherits from survey_base", {
  df <- .df_rep(R = 2L)
  d <- survey_replicate(
    data = df,
    variables = .rep_vars(
      weights = "wt",
      repweights = c("rw1", "rw2"),
      type = "bootstrap"
    )
  )
  expect_true(S7::S7_inherits(d, survey_base))
})


# ── survey_replicate — validator error paths ───────────────────────────────────

test_that("survey_replicate validator: missing weight column", {
  df <- data.frame(rw1 = 1:3, rw2 = 1:3, y = 1:3)
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        weights = "wt",
        repweights = c("rw1", "rw2")
      )
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_replicate validator: missing repweight column", {
  df <- data.frame(wt = rep(1, 3), rw1 = 1:3, y = 1:3)
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        weights = "wt",
        repweights = c("rw1", "rw_missing")
      )
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_replicate validator: non-positive weight", {
  df <- data.frame(wt = c(1, 0, 1), rw1 = c(1, 1, 1), y = 1:3)
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        weights = "wt",
        repweights = "rw1"
      )
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("survey_replicate validator rejects an Inf weight [row IW-1]", {
  df <- data.frame(wt = c(1, Inf, 1), rw1 = c(1, 1, 1), y = 1:3)
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        weights = "wt",
        repweights = "rw1"
      )
    ),
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_replicate validator: non-numeric repweight column", {
  df <- data.frame(
    wt = rep(1, 3),
    rw1 = c("a", "b", "c"),
    y = 1:3,
    stringsAsFactors = FALSE
  )
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        weights = "wt",
        repweights = "rw1"
      )
    ),
    class = "surveycore_error_repweights_not_numeric"
  )
})


# ── Replicate weights must be finite (NF-1) ────────────────────────────────────
#
# The survey_replicate and survey_nonprob validators refuse NA, NaN, Inf and
# -Inf in a replicate weight column, on every route that builds or writes a
# design. Layer 1: class = only, no snapshot. A zero replicate weight, an NA
# in a non-design column and an NA main weight stay valid.

# A replicate frame with `value` at row `row` of replicate column `col`.
.df_rep_with <- function(value, col = "repwt_2", row = 3L) {
  df <- make_survey_data(design = "replicate", seed = 11L)
  df[[col]][[row]] <- value
  df
}

.as_rep_brr <- function(df) {
  as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
}

.as_np_rep <- function(df) {
  as_survey_nonprob(df, weights = wt, repweights = starts_with("repwt_"))
}

test_that("as_survey_replicate() refuses an NA replicate weight", {
  expect_error(
    .as_rep_brr(.df_rep_with(NA_real_)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_replicate() refuses a NaN replicate weight", {
  expect_error(
    .as_rep_brr(.df_rep_with(NaN)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_replicate() refuses an Inf replicate weight", {
  expect_error(
    .as_rep_brr(.df_rep_with(Inf)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_replicate() refuses a -Inf replicate weight", {
  expect_error(
    .as_rep_brr(.df_rep_with(-Inf)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_nonprob() refuses an NA replicate weight", {
  expect_error(
    .as_np_rep(.df_rep_with(NA_real_)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_nonprob() refuses an Inf replicate weight", {
  expect_error(
    .as_np_rep(.df_rep_with(Inf)),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("from_svydesign() refuses an Inf in the replicate weight matrix", {
  skip_if_not_installed("survey")
  set.seed(399L)
  n <- 24L
  df <- data.frame(wt = runif(n, 1, 3), y1 = rnorm(n))
  rep_mat <- df$wt * matrix(runif(n * 4L, 0.5, 1.5), ncol = 4L)
  sv <- survey::svrepdesign(
    data = df,
    weights = ~wt,
    repweights = rep_mat,
    type = "BRR",
    combined.weights = TRUE
  )
  # survey::svrepdesign() refuses an Inf at construction, so the value goes
  # on the built object. from_svydesign() reads the field.
  sv$repweights[3L, 2L] <- Inf

  expect_error(
    from_svydesign(sv),
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("writing an NA replicate weight into a survey_replicate @data errors", {
  d <- .as_rep_brr(.df_rep_with(1))
  new_data <- d@data
  new_data$repwt_2[[3L]] <- NA_real_
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("writing an Inf replicate weight into a survey_nonprob @data errors", {
  d <- .as_np_rep(.df_rep_with(1))
  new_data <- d@data
  new_data$repwt_2[[3L]] <- Inf
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("the non-finite replicate weight error names each column and the count", {
  df <- .df_rep_with(NA_real_, row = 3L)
  df$repwt_2[[5L]] <- NaN
  df$repwt_4[[1L]] <- Inf
  expect_error(
    .as_rep_brr(df),
    regexp = "columns .*repwt_2.* and .*repwt_4.* have 3 non-finite values",
    class = "surveycore_error_repweights_nonfinite"
  )
  expect_error(
    .as_rep_brr(.df_rep_with(-Inf, col = "repwt_1")),
    regexp = "column .*repwt_1.* has 1 non-finite value\\.",
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("as_survey_replicate() accepts finite weights whose sum overflows", {
  df <- .df_rep_with(1e308, row = 3L)
  df$repwt_2[[4L]] <- 1e308
  expect_no_error(d <- .as_rep_brr(df))
  expect_identical(d@data$repwt_2[[4L]], 1e308)
})

test_that("as_survey_replicate() takes integer weights summing past int max", {
  df <- .df_rep_with(1)
  df$repwt_2 <- rep(.Machine$integer.max, nrow(df))
  expect_no_warning(d <- .as_rep_brr(df))
  expect_identical(d@data$repwt_2[[1L]], .Machine$integer.max)
})

test_that("as_survey_replicate() accepts a zero replicate weight", {
  expect_no_error(d <- .as_rep_brr(.df_rep_with(0)))
  test_invariants(d)
  expect_identical(d@data$repwt_2[[3L]], 0)
})

test_that("as_survey_nonprob() accepts a zero replicate weight", {
  expect_no_error(d <- .as_np_rep(.df_rep_with(0)))
  expect_identical(d@data$repwt_2[[3L]], 0)
})

test_that("as_survey_replicate() accepts an NA in a non-design column", {
  df <- .df_rep_with(1)
  df$y1[[3L]] <- NA
  expect_no_error(d <- .as_rep_brr(df))
  expect_true(is.na(d@data$y1[[3L]]))
})

test_that("as_survey_replicate() refuses an NA main weight by its own class", {
  # Issue #413. The replicate-weight check does not reach the main weight;
  # the constructor's na_weights rule does.
  df <- .df_rep_with(1)
  df$wt[[3L]] <- NA
  expect_error(.as_rep_brr(df), class = "surveycore_error_na_weights")
})

test_that("the survey_replicate validator accepts an NA main weight write", {
  # Issue #413 left the class validators unchanged: the constructors refuse
  # or drop a missing main weight, and every analysis function refuses a
  # design that holds one.
  d <- .as_rep_brr(.df_rep_with(1))
  expect_no_error(d@data$wt[[3L]] <- NA_real_)
  expect_true(is.na(d@data$wt[[3L]]))
})


# ── survey_replicate validator: FPC record keys (issue #320, RF-4) ─────────────

test_that("survey_replicate() validator rejects an fpc_applied outside the three states [RF-4]", {
  df <- .df_rep(R = 4L)
  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(
        repweights = paste0("rw", 1:4),
        fpc_applied = "maybe"
      )
    ),
    class = "surveycore_error_replicate_fpc_record_invalid"
  )
  for (bad in list(NA_character_, c("rscales", "none"), 1, TRUE)) {
    expect_error(
      survey_replicate(
        data = df,
        variables = .rep_vars(
          repweights = paste0("rw", 1:4),
          fpc_applied = bad
        )
      ),
      class = "surveycore_error_replicate_fpc_record_invalid"
    )
  }
})

test_that("survey_replicate() validator rejects fpc_applied set on an existing design [RF-4]", {
  df <- .df_rep(R = 4L)
  d <- survey_replicate(
    data = df,
    variables = .rep_vars(repweights = paste0("rw", 1:4))
  )
  expect_error(
    d@variables$fpc_applied <- "maybe",
    class = "surveycore_error_replicate_fpc_record_invalid"
  )
})

test_that("survey_replicate() validator accepts every fpc_applied state", {
  df <- .df_rep(R = 4L)
  for (state in list(NULL, "rscales", "repweights", "none")) {
    d <- survey_replicate(
      data = df,
      variables = .rep_vars(
        repweights = paste0("rw", 1:4),
        fpc = NULL,
        fpc_applied = state
      )
    )
    expect_identical(d@variables[["fpc_applied"]], state)
  }
})

test_that("survey_replicate() validator accepts a design with no FPC record keys", {
  # A design saved before issue #320, or built as surveywts builds one,
  # carries neither key; a missing key reads as NULL.
  df <- .df_rep(R = 4L)
  vars <- .rep_vars(repweights = paste0("rw", 1:4))
  vars$fpc_applied <- NULL
  vars$fpc_fraction <- NULL
  expect_false("fpc_applied" %in% names(vars))
  expect_no_error(survey_replicate(data = df, variables = vars))
})

test_that("survey_replicate() validator rejects a malformed fpc_fraction [RF-4]", {
  df <- .df_rep(R = 4L)
  bad <- list(
    c(0.1, 0.1),
    rep(1.5, 4L),
    rep(-0.1, 4L),
    c(0.1, NA, 0.1, 0.1),
    rep("0.1", 4L)
  )
  for (val in bad) {
    expect_error(
      survey_replicate(
        data = df,
        variables = .rep_vars(
          repweights = paste0("rw", 1:4),
          fpc_applied = "rscales",
          fpc_fraction = val
        )
      ),
      class = "surveycore_error_replicate_fpc_record_invalid"
    )
  }
})

test_that("survey_replicate() validator accepts an fpc_fraction on the closed interval [0, 1]", {
  df <- .df_rep(R = 4L)
  d <- survey_replicate(
    data = df,
    variables = .rep_vars(
      repweights = paste0("rw", 1:4),
      fpc_applied = "rscales",
      fpc_fraction = c(0, 0.25, 0.5, 1)
    )
  )
  expect_identical(d@variables$fpc_fraction, c(0, 0.25, 0.5, 1))
})


# ── survey_twophase — happy paths ──────────────────────────────────────────────

test_that("survey_twophase() creates valid object with minimal spec", {
  df <- data.frame(
    wt = runif(20, 0.5, 2),
    psu = paste0("p", rep(1:5, 4)),
    ph2 = c(rep(TRUE, 10), rep(FALSE, 10)),
    y = rnorm(20),
    stringsAsFactors = FALSE
  )
  d <- survey_twophase(
    data = df,
    variables = list(
      phase1 = .taylor_vars(weights = "wt", ids = "psu"),
      phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
      subset = "ph2",
      method = "full",
      visible_vars = NULL
    )
  )
  expect_true(S7::S7_inherits(d, survey_twophase))
  expect_identical(d@variables$subset, "ph2")
  expect_identical(d@variables$method, "full")
})

test_that("survey_twophase() creates valid object with phase2 strata col", {
  df <- data.frame(
    wt = runif(20, 0.5, 2),
    ph2 = c(rep(TRUE, 10), rep(FALSE, 10)),
    # Every row holds a stratum: an NA strata2 is refused on phase 1-only
    # rows too (#515).
    ph2_str = rep(c("A", "B"), 10),
    y = rnorm(20),
    stringsAsFactors = FALSE
  )
  d <- survey_twophase(
    data = df,
    variables = list(
      phase1 = .taylor_vars(weights = "wt"),
      phase2 = list(
        ids = NULL,
        strata = "ph2_str",
        probs = NULL,
        fpc = NULL
      ),
      subset = "ph2",
      method = "approx",
      visible_vars = NULL
    )
  )
  expect_identical(d@variables$phase2$strata, "ph2_str")
})

test_that("survey_twophase() inherits from survey_base", {
  df <- data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    y = rnorm(10)
  )
  d <- survey_twophase(
    data = df,
    variables = list(
      phase1 = .taylor_vars(weights = "wt"),
      phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
      subset = "ph2",
      method = "simple"
    )
  )
  expect_true(S7::S7_inherits(d, survey_base))
})


# ── survey_twophase — validator error paths ────────────────────────────────────

test_that("survey_twophase validator: subset column not in data", {
  df <- data.frame(wt = rep(1, 5), y = 1:5)
  expect_error(
    survey_twophase(
      data = df,
      variables = list(
        phase1 = .taylor_vars(weights = "wt"),
        phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
        subset = "ph2_missing",
        method = "full"
      )
    ),
    class = "surveycore_error_design_var_missing"
  )
})

test_that("survey_twophase validator: subset column not logical", {
  df <- data.frame(wt = rep(1, 5), ph2 = 1:5, y = 1:5)
  expect_error(
    survey_twophase(
      data = df,
      variables = list(
        phase1 = .taylor_vars(weights = "wt"),
        phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
        subset = "ph2",
        method = "full"
      )
    ),
    class = "surveycore_error_subset_not_logical"
  )
})

test_that("survey_twophase validator: phase2 design col not in data", {
  df <- data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    y = 1:10
  )
  expect_error(
    survey_twophase(
      data = df,
      variables = list(
        phase1 = .taylor_vars(weights = "wt"),
        phase2 = list(
          ids = NULL,
          strata = "missing_strata_col",
          probs = NULL,
          fpc = NULL
        ),
        subset = "ph2",
        method = "full"
      )
    ),
    class = "surveycore_error_design_var_missing"
  )
})

# Warning 26 is retired (issue #516): the validator now refuses the all-NA
# ids2 it used to warn about [row CR-6].
test_that("survey_twophase validator rejects an all-NA ids2 [row CR-6]", {
  df <- data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    ph2_id = rep(NA_character_, 10), # all NA within phase 2 rows
    y = 1:10,
    stringsAsFactors = FALSE
  )
  expect_error(
    survey_twophase(
      data = df,
      variables = list(
        phase1 = .taylor_vars(weights = "wt"),
        phase2 = list(
          ids = "ph2_id",
          strata = NULL,
          probs = NULL,
          fpc = NULL
        ),
        subset = "ph2",
        method = "full"
      )
    ),
    class = "surveycore_error_ids_na"
  )
})


# Issue #338: the validator refuses a multi-stage phase 2, so the exported
# class constructor and an @variables assignment cannot install one either.
multistage_validator_frame <- function() {
  data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    a = rep(1:5, 2),
    b = 1:10,
    y = 1:10
  )
}

multistage_validator_vars <- function(phase2) {
  list(
    phase1 = .taylor_vars(weights = "wt"),
    phase2 = utils::modifyList(
      list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
      phase2
    ),
    subset = "ph2",
    method = "approx"
  )
}

test_that("survey_twophase validator refuses two phase 2 ids columns", {
  expect_error(
    survey_twophase(
      data = multistage_validator_frame(),
      variables = multistage_validator_vars(list(ids = c("a", "b")))
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
})

test_that("survey_twophase validator refuses two phase 2 strata columns", {
  expect_error(
    survey_twophase(
      data = multistage_validator_frame(),
      variables = multistage_validator_vars(list(strata = c("a", "b")))
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
})

test_that("survey_twophase validator refuses two phase 2 fpc columns", {
  expect_error(
    survey_twophase(
      data = multistage_validator_frame(),
      variables = multistage_validator_vars(list(fpc = c("a", "b")))
    ),
    class = "surveycore_error_twophase_multistage_phase2"
  )
})

test_that("survey_twophase validator refuses a multi-stage ids assigned after construction", {
  d <- survey_twophase(
    data = multistage_validator_frame(),
    variables = multistage_validator_vars(list(ids = "a"))
  )
  vars <- d@variables
  vars$phase2$ids <- c("a", "b")
  expect_error(
    d@variables <- vars,
    class = "surveycore_error_twophase_multistage_phase2"
  )
})


# Issue #414: the validator checks the phase 1 weight (rows 32, 33, IW-1) and
# the probs2 column (row TP-4). Rows 1 and 2 are phase 2, rows 3 and 4 are
# phase 1 only.
weight_validator_frame <- function(wt = c(1, 2, 1, 2), p2 = c(0.5, 0.5, 1, 1)) {
  data.frame(
    wt = wt,
    ph2 = c(TRUE, TRUE, FALSE, FALSE),
    p2 = p2,
    y = 1:4
  )
}

weight_validator_vars <- function() {
  list(
    phase1 = .taylor_vars(weights = "wt"),
    phase2 = list(ids = NULL, strata = NULL, probs = "p2", fpc = NULL),
    subset = "ph2",
    method = "approx"
  )
}

test_that("survey_twophase validator rejects an Inf weight [row IW-1]", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(wt = c(1, Inf, 1, 2)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_twophase validator rejects a negative weight [row 33]", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(wt = c(1, 2, -1, 2)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("survey_twophase validator raises weights_nonpositive for -Inf", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(wt = c(1, 2, -Inf, 2)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("survey_twophase validator rejects a non-numeric weight [row 32]", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(wt = c("1", "2", "1", "2")),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_weights_not_numeric"
  )
})

test_that("survey_twophase validator rejects an Inf weight written to @data", {
  d <- survey_twophase(
    data = weight_validator_frame(),
    variables = weight_validator_vars()
  )
  new_data <- survey_data(d)
  new_data$wt[[1L]] <- Inf
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_twophase validator accepts NA and NaN phase 1 weights", {
  d <- survey_twophase(
    data = weight_validator_frame(wt = c(1, NA, NaN, 2)),
    variables = weight_validator_vars()
  )
  expect_true(S7::S7_inherits(d, survey_twophase))
})

test_that("survey_twophase validator rejects probs2 = 0 [row TP-4]", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c(0.5, 0, 1, 1)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects a negative probs2", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c(-0.5, 0.5, 1, 1)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects an Inf probs2 in a phase 2 row", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c(0.5, Inf, 1, 1)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects an NA probs2 in a phase 2 row", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c(0.5, NA, 1, 1)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects a NaN probs2 in a phase 2 row", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c(NaN, 0.5, 1, 1)),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects a non-numeric probs2 [row TP-4]", {
  expect_error(
    survey_twophase(
      data = weight_validator_frame(p2 = c("0.5", "0.5", "1", "1")),
      variables = weight_validator_vars()
    ),
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects probs2 = 0 written to @data", {
  d <- survey_twophase(
    data = weight_validator_frame(),
    variables = weight_validator_vars()
  )
  new_data <- survey_data(d)
  new_data$p2[[1L]] <- 0
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator rejects a bad probs2 set in @variables", {
  df <- weight_validator_frame()
  df$p2_bad <- c(0.5, 0, 1, 1)
  d <- survey_twophase(data = df, variables = weight_validator_vars())
  vars <- d@variables
  vars$phase2$probs <- "p2_bad"
  expect_error(
    d@variables <- vars,
    class = "surveycore_error_probs2_invalid"
  )
})

test_that("survey_twophase validator accepts a probs2 above 1", {
  d <- survey_twophase(
    data = weight_validator_frame(p2 = c(1.5, 2, 1, 1)),
    variables = weight_validator_vars()
  )
  expect_identical(d@data$p2, c(1.5, 2, 1, 1))
})

test_that("survey_twophase validator skips probs2 in phase 1-only rows", {
  d <- survey_twophase(
    data = weight_validator_frame(p2 = c(0.5, 0.5, 0, NA)),
    variables = weight_validator_vars()
  )
  expect_identical(d@data$p2, c(0.5, 0.5, 0, NA))
})

# Issue #486 (rows TP-6 to TP-8): the validator refuses the strata2 and fpc2
# values survey refuses, in phase 2 rows only. Rows 1 and 2 are phase 2.
phase2_validator_frame <- function(
  s2 = c("a", "b", "a", "b"),
  f2 = c(0.5, 0.5, 0.5, 0.5)
) {
  data.frame(
    wt = c(1, 2, 1, 2),
    ph2 = c(TRUE, TRUE, FALSE, FALSE),
    s2 = s2,
    f2 = f2,
    y = 1:4
  )
}

phase2_validator_vars <- function() {
  list(
    phase1 = .taylor_vars(weights = "wt"),
    phase2 = list(ids = NULL, strata = "s2", probs = NULL, fpc = "f2"),
    subset = "ph2",
    method = "approx"
  )
}

test_that("survey_twophase validator rejects NA strata2 [row TP-6]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(s2 = c("a", NA, "a", "b")),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_strata_na"
  )
})

test_that("survey_twophase validator rejects NA fpc2 in phase 2 [row TP-7]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(f2 = c(NA, 0.5, 0.5, 0.5)),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_fpc_na"
  )
})

test_that("survey_twophase validator rejects a mixed-form fpc2 [row TP-8]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(f2 = c(0.5, 50, 0.5, 0.5)),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_fpc_ambiguous"
  )
})

test_that("survey_twophase validator rejects an NA strata2 written to @data", {
  d <- survey_twophase(
    data = phase2_validator_frame(),
    variables = phase2_validator_vars()
  )
  new_data <- survey_data(d)
  new_data$s2[[1L]] <- NA
  expect_error(
    d@data <- new_data,
    class = "surveycore_error_strata_na"
  )
})

test_that("survey_twophase validator skips phase 1-only fpc2", {
  d <- survey_twophase(
    data = phase2_validator_frame(
      s2 = c("a", "b", "a", "b"),
      f2 = c(0.5, 0.5, NA, 50)
    ),
    variables = phase2_validator_vars()
  )
  expect_true(S7::S7_inherits(d, survey_twophase))
})

test_that("survey_twophase validator rejects NA strata2 off phase 2", {
  # Issue #515: an NA strata2 is refused on every row.
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(s2 = c("a", "b", NA, "b")),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_strata_na"
  )
})

test_that("survey_twophase accepts generated strata2 NA off phase 2", {
  # from_svydesign() fills ..surveycore_strata2.. from a twophase2 object
  # with no stored phase 2 call, with NA on the phase 1-only rows (#515).
  df <- phase2_validator_frame(s2 = c("a", "b", NA, NA))
  names(df)[names(df) == "s2"] <- "..surveycore_strata2.."
  vars <- phase2_validator_vars()
  vars$phase2$strata <- "..surveycore_strata2.."
  d <- survey_twophase(data = df, variables = vars)
  expect_true(S7::S7_inherits(d, survey_twophase))
})

test_that("survey_twophase validator rejects generated strata2 NA in phase 2", {
  df <- phase2_validator_frame(s2 = c("a", NA, "a", "b"))
  names(df)[names(df) == "s2"] <- "..surveycore_strata2.."
  vars <- phase2_validator_vars()
  vars$phase2$strata <- "..surveycore_strata2.."
  expect_error(
    survey_twophase(data = df, variables = vars),
    class = "surveycore_error_strata_na"
  )
})

# Rows CR-6 to CR-10 (issues #516, #520, #521, #522).
test_that("survey_twophase validator rejects NA ids2 in phase 2 [row CR-6]", {
  df <- phase2_validator_frame()
  df$id2 <- c(NA, "u2", "u3", "u4")
  vars <- phase2_validator_vars()
  vars$phase2$ids <- "id2"
  expect_error(
    survey_twophase(data = df, variables = vars),
    class = "surveycore_error_ids_na"
  )
})

test_that("survey_twophase validator rejects an empty strata2 [row CR-7]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(s2 = c("a", "b", "a", "c")),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_phase2_stratum_empty"
  )
})

test_that("survey_twophase validator rejects a zero fpc2 [row CR-8]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(f2 = c(0, 0.5, 0.5, 0.5)),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_fpc_nonpositive"
  )
})

test_that("survey_twophase validator rejects fpc2 below the count [row CR-9]", {
  # Both phase 2 rows are in stratum "a", so its population must be >= 2.
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(
        s2 = c("a", "a", "a", "a"),
        f2 = c(1.5, 1.5, 9, 9)
      ),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_fpc_smaller_than_n"
  )
})

test_that("survey_twophase validator rejects a character fpc2 [row CR-10]", {
  expect_error(
    survey_twophase(
      data = phase2_validator_frame(f2 = c("0.5", "0.5", "0.5", "0.5")),
      variables = phase2_validator_vars()
    ),
    class = "surveycore_error_fpc_not_numeric"
  )
})

test_that("survey_twophase validator rejects an NA phase 1 strata write", {
  df <- phase2_validator_frame()
  df$s1 <- c("x", "x", "y", "y")
  vars <- phase2_validator_vars()
  vars$phase1 <- .taylor_vars(weights = "wt", strata = "s1")
  d <- survey_twophase(data = df, variables = vars)
  df$s1[[3L]] <- NA
  expect_error(
    d@data <- df,
    class = "surveycore_error_strata_na"
  )
})


# ── Cross-class structural tests ───────────────────────────────────────────────

test_that("survey_taylor and survey_replicate are different classes", {
  df_t <- data.frame(wt = rep(1, 5), y = 1:5)
  d_t <- survey_taylor(
    data = df_t,
    variables = .taylor_vars(weights = "wt")
  )
  df_r <- .df_rep(R = 2L)
  d_r <- survey_replicate(
    data = df_r,
    variables = .rep_vars(
      weights = "wt",
      repweights = c("rw1", "rw2")
    )
  )
  expect_false(S7::S7_inherits(d_t, survey_replicate))
  expect_false(S7::S7_inherits(d_r, survey_taylor))
})

test_that("all three concrete classes inherit from survey_base", {
  df_t <- data.frame(wt = rep(1, 5), y = 1:5)
  df_r <- .df_rep(R = 2L)
  df_tp <- data.frame(
    wt = rep(1, 10),
    ph2 = c(rep(TRUE, 5), rep(FALSE, 5)),
    y = 1:10
  )

  d_t <- survey_taylor(
    data = df_t,
    variables = .taylor_vars(weights = "wt")
  )
  d_r <- survey_replicate(
    data = df_r,
    variables = .rep_vars(weights = "wt", repweights = c("rw1", "rw2"))
  )
  d_tp <- survey_twophase(
    data = df_tp,
    variables = list(
      phase1 = .taylor_vars(weights = "wt"),
      phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
      subset = "ph2",
      method = "full"
    )
  )

  expect_true(S7::S7_inherits(d_t, survey_base))
  expect_true(S7::S7_inherits(d_r, survey_base))
  expect_true(S7::S7_inherits(d_tp, survey_base))
})

# ── survey_taylor validator: list-column design variable ──────────────────────

test_that("survey_taylor validator rejects list-column design variable", {
  df <- data.frame(
    wt = rep(1, 5),
    y = 1:5,
    stringsAsFactors = FALSE
  )
  # Add a list-column for the weights position
  df$psu <- vector("list", 5) # list-column
  for (i in seq_len(5)) {
    df$psu[[i]] <- i
  }

  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt", ids = "psu")
    ),
    class = "surveycore_error_design_var_list"
  )
})

test_that("survey_taylor validator rejects non-numeric weight column", {
  df <- data.frame(
    wt = as.character(1:5), # character, not numeric
    y = 1:5,
    stringsAsFactors = FALSE
  )
  expect_error(
    survey_taylor(
      data = df,
      variables = .taylor_vars(weights = "wt")
    ),
    class = "surveycore_error_weights_not_numeric"
  )
})

# ── survey_replicate validator: list-column design variable ───────────────────

test_that("survey_replicate validator rejects list-column design variable", {
  df <- .df_rep(R = 2L)
  df$rw1 <- as.list(df$rw1) # make a repweight column a list-column

  expect_error(
    survey_replicate(
      data = df,
      variables = .rep_vars(weights = "wt", repweights = c("rw1", "rw2"))
    ),
    class = "surveycore_error_design_var_list"
  )
})

# ── survey_nonprob validator: non-numeric weight column ───────────────────

test_that("survey_nonprob validator rejects non-numeric weight column", {
  df <- data.frame(y = 1:5, wt = c("a", "b", "c", "d", "e"))

  expect_error(
    survey_nonprob(
      data = df,
      variables = list(
        weights = "wt",
        probs_provided = FALSE,
        ids = NULL,
        strata = NULL,
        fpc = NULL,
        nest = FALSE,
        visible_vars = NULL
      )
    ),
    class = "surveycore_error_weights_not_numeric"
  )
})

# ── survey_nonprob validator: zero weights ────────────────────────────────────

test_that("survey_nonprob allows zero weights after post-construction assignment", {
  df <- data.frame(x = 1:5, w = c(1, 2, 3, 4, 5))
  obj <- as_survey_nonprob(df, weights = w)
  new_data <- obj@data
  new_data$w <- c(1, 0, 0, 4, 0)
  obj@data <- new_data
  test_invariants(obj)
  expect_equal(sum(obj@data$w == 0), 3L)
})

test_that("survey_nonprob validator accepts zero weights with at least one positive", {
  df <- data.frame(x = 1:5, w = c(1, 0, 0, 2, 0))
  obj <- survey_nonprob(
    data = df,
    variables = list(
      weights = "w",
      repweights = NULL,
      type = NULL,
      scale = NULL,
      rscales = NULL,
      mse = NULL,
      probs_provided = FALSE,
      ids = NULL,
      strata = NULL,
      fpc = NULL,
      nest = FALSE,
      visible_vars = NULL
    )
  )
  expect_s3_class(obj@data, "data.frame")
  expect_equal(sum(obj@data$w == 0), 3L)
})

test_that("survey_nonprob validator rejects an Inf weight [row IW-1]", {
  df <- data.frame(x = 1:3, w = c(1, Inf, 0))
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
    class = "surveycore_error_weights_nonfinite"
  )
})

test_that("survey_nonprob validator still raises weights_negative for -Inf", {
  df <- data.frame(x = 1:3, w = c(1, -Inf, 2))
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

test_that("survey_nonprob validator rejects negative weights", {
  df <- data.frame(x = 1:3, w = c(1, -0.5, 2))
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

test_that("survey_nonprob validator rejects all-zero weights", {
  df <- data.frame(x = 1:3, w = c(0, 0, 0))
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

test_that("survey_nonprob validator accepts single positive weight among zeros", {
  df <- data.frame(x = 1:5, w = c(0, 0, 0, 0, 0.001))
  obj <- survey_nonprob(
    data = df,
    variables = list(
      weights = "w",
      repweights = NULL,
      type = NULL,
      scale = NULL,
      rscales = NULL,
      mse = NULL,
      probs_provided = FALSE,
      ids = NULL,
      strata = NULL,
      fpc = NULL,
      nest = FALSE,
      visible_vars = NULL
    )
  )
  test_invariants(obj)
})

test_that("survey_nonprob validator accepts mix of zeros and NAs with one positive", {
  df <- data.frame(x = 1:4, w = c(0, NA, 1, 0))
  obj <- survey_nonprob(
    data = df,
    variables = list(
      weights = "w",
      repweights = NULL,
      type = NULL,
      scale = NULL,
      rscales = NULL,
      mse = NULL,
      probs_provided = FALSE,
      ids = NULL,
      strata = NULL,
      fpc = NULL,
      nest = FALSE,
      visible_vars = NULL
    )
  )
  test_invariants(obj)
})

test_that("survey_nonprob validator rejects mix of zeros and negatives", {
  df <- data.frame(x = 1:3, w = c(0, -1, 0))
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

test_that("survey_nonprob validator rejects all-zero weights with NAs", {
  df <- data.frame(x = 1:3, w = c(0, NA, 0))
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

test_that("test_invariants() passes for survey_nonprob with zero weights", {
  df <- data.frame(x = 1:5, w = c(1, 2, 3, 4, 5))
  obj <- as_survey_nonprob(df, weights = w)
  new_data <- obj@data
  new_data$w <- c(1, 0, 0, 2, 0)
  obj@data <- new_data
  expect_no_error(test_invariants(obj))
})


# ── survey_metadata sata property ─────────────────────────────────────────────

test_that("survey_metadata has a sata property with list() default", {
  m <- survey_metadata()
  expect_true(S7::S7_inherits(m, survey_metadata))
  expect_identical(m@sata, list())
  expect_identical(length(m@sata), 0L)
})

test_that("survey_metadata sata accepts a named list", {
  m <- survey_metadata(sata = list(news_tv = TRUE, news_online = TRUE))
  expect_identical(m@sata$news_tv, TRUE)
})


# ── survey_taylor @calibration property ────────────────────────────────────────

test_that("survey_taylor has @calibration == NULL by default", {
  df <- make_survey_data(seed = 1)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  test_invariants(design)
  expect_null(design@calibration)
})

test_that("survey_taylor @calibration accepts a list", {
  df <- make_survey_data(seed = 1)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  cd <- as_caldata(df$wt, rep(1.05, nrow(df)), matrix(1, nrow(df), 1))
  design@calibration <- list(cd)
  expect_type(design@calibration, "list")
  expect_length(design@calibration, 1L)
})

test_that("survey_taylor S7 validator passes when @calibration is NULL", {
  df <- make_survey_data(seed = 1)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_no_error(S7::check_is_S7(design))
})

test_that("survey_taylor S7 validator passes when @calibration is a non-empty list", {
  df <- make_survey_data(seed = 1)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  cd <- as_caldata(df$wt, rep(1.05, nrow(df)), matrix(1, nrow(df), 1))
  design@calibration <- list(cd)
  expect_no_error(S7::check_is_S7(design))
})


# ── survey_replicate @calibration property ─────────────────────────────────────

test_that("survey_replicate has @calibration == NULL by default", {
  df <- make_survey_data(design = "replicate", seed = 1)
  design <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  expect_null(design@calibration)
})

test_that("survey_replicate @calibration accepts a list", {
  df <- make_survey_data(design = "replicate", seed = 1)
  design <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  cd <- as_caldata(df$wt, rep(1.05, nrow(df)), matrix(1, nrow(df), 1))
  design@calibration <- list(cd)
  expect_type(design@calibration, "list")
  expect_length(design@calibration, 1L)
})

test_that("survey_replicate S7 validator passes when @calibration is NULL", {
  df <- make_survey_data(design = "replicate", seed = 1)
  design <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  expect_no_error(S7::check_is_S7(design))
})

test_that("survey_replicate S7 validator passes when @calibration is a non-empty list", {
  df <- make_survey_data(design = "replicate", seed = 1)
  design <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  cd <- as_caldata(df$wt, rep(1.05, nrow(df)), matrix(1, nrow(df), 1))
  design@calibration <- list(cd)
  expect_no_error(S7::check_is_S7(design))
})


# ── @calibration checks on every write (issue #491) ───────────────────────────
# The survey_taylor and survey_replicate validators run the constructors'
# shape check on @calibration. They skip the row-count check, because
# surveytidy's row-removing verbs keep @calibration.

# A 12-field named list shaped like the surveywts calibration provenance
# object (JDenn0514/surveywts#156). Fields 9 and 12 are NULL, as in the
# report.
.provenance_like <- function() {
  list(
    method = "raking",
    variables = c("sex", "region"),
    targets = list(sex = c(a = 0.5, b = 0.5)),
    control = list(maxit = 50L),
    converged = TRUE,
    iterations = 4L,
    max_error = 1e-8,
    trim = c(0, Inf),
    bounds = NULL,
    weights_before = "wt",
    weights_after = "wt_cal",
    call = NULL
  )
}

test_that("survey_taylor @calibration write refuses a provenance list", {
  d <- make_all_designs()$taylor
  expect_error(
    d@calibration <- .provenance_like(),
    class = "surveycore_error_caldata_invalid_element"
  )
})

test_that("survey_taylor @calibration write refuses a bare as_caldata()", {
  d <- make_all_designs()$taylor
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  expect_error(
    d@calibration <- cd,
    class = "surveycore_error_calibration_not_list"
  )
})

test_that("survey_taylor rejects a non-list written to @calibration", {
  d <- make_all_designs()$taylor
  expect_error(
    d@calibration <- "caldata",
    class = "surveycore_error_calibration_not_list"
  )
})

test_that("survey_taylor @calibration write refuses a NULL element", {
  d <- make_all_designs()$taylor
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  expect_error(
    d@calibration <- list(cd, NULL),
    class = "surveycore_error_caldata_invalid_element"
  )
})

test_that("survey_taylor accepts NULL and list() written to @calibration", {
  d <- make_all_designs()$taylor
  n <- nrow(d@data)
  d@calibration <- list(as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1)))
  d@calibration <- NULL
  expect_null(d@calibration)
  d@calibration <- list()
  expect_identical(d@calibration, list())
})

test_that("a refused @calibration write leaves the stored value unchanged", {
  d <- make_all_designs()$taylor
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  d@calibration <- list(cd)
  expect_error(
    d@calibration <- .provenance_like(),
    class = "surveycore_error_caldata_invalid_element"
  )
  expect_identical(d@calibration, list(cd))
})

test_that("survey_taylor accepts a write that leaves w longer than @data", {
  # surveytidy's subset(), distinct() and slice_*() remove rows and keep
  # @calibration; the variance code reports the mismatch, not the write.
  d <- make_all_designs()$taylor
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  d@calibration <- list(cd)
  d@data <- d@data[seq_len(n - 10L), ]
  expect_identical(nrow(d@data), n - 10L)
  expect_identical(length(d@calibration[[1L]]$w), n)
})

test_that("survey_replicate @calibration write refuses a provenance list", {
  d <- make_all_designs()$replicate
  expect_error(
    d@calibration <- .provenance_like(),
    class = "surveycore_error_caldata_invalid_element"
  )
})

test_that("survey_replicate @calibration write refuses a bare as_caldata()", {
  d <- make_all_designs()$replicate
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  expect_error(
    d@calibration <- cd,
    class = "surveycore_error_calibration_not_list"
  )
})

test_that("survey_replicate @calibration write accepts list(cd) and NULL", {
  d <- make_all_designs()$replicate
  n <- nrow(d@data)
  cd <- as_caldata(rep(1, n), rep(1.05, n), matrix(1, n, 1))
  d@calibration <- list(cd)
  expect_identical(d@calibration, list(cd))
  d@calibration <- NULL
  expect_null(d@calibration)
})

test_that("survey_nonprob @calibration still accepts a provenance list", {
  # Out of scope for #491: survey_nonprob stores the surveywts provenance
  # object in @calibration by design.
  d <- make_all_designs()$calibrated
  d@calibration <- .provenance_like()
  expect_identical(d@calibration, .provenance_like())
})


# ── survey_metadata @dataset_metadata property ────────────────────────────────

test_that("survey_metadata() defaults @dataset_metadata to an empty list", {
  m <- survey_metadata()
  expect_identical(m@dataset_metadata, list())
})

test_that("survey_metadata() stores a single dataset metadata key", {
  m <- survey_metadata(dataset_metadata = list(vendor = "Ipsos"))
  expect_identical(m@dataset_metadata, list(vendor = "Ipsos"))
})

test_that("survey_metadata() accepts all six canonical dataset keys", {
  m <- survey_metadata(dataset_metadata = full_keys)
  expect_identical(m@dataset_metadata, full_keys)
  expect_identical(names(m@dataset_metadata), names(full_keys))
})

test_that("survey_metadata() accepts an unrelated survey_name / data_name pair", {
  m <- survey_metadata(
    dataset_metadata = list(
      survey_name = "Formal Survey Name 2026",
      data_name = "Something Completely Different"
    )
  )
  expect_identical(m@dataset_metadata$survey_name, "Formal Survey Name 2026")
  expect_identical(
    m@dataset_metadata$data_name,
    "Something Completely Different"
  )
})

test_that("survey_metadata() keeps other properties intact alongside @dataset_metadata", {
  m <- survey_metadata(
    variable_labels = list(age = "Age in years"),
    dataset_metadata = list(vendor = "Ipsos")
  )
  expect_identical(m@variable_labels, list(age = "Age in years"))
  expect_identical(m@dataset_metadata, list(vendor = "Ipsos"))
})

test_that("as_survey() designs start with an empty @dataset_metadata", {
  df <- make_survey_data(n = 60, n_psu = 12, n_strata = 3, seed = 11)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_identical(design@metadata@dataset_metadata, list())
})


# ── survey_metadata validator: structural checks (spec III.3 checks 2-6) ──────

test_that("survey_metadata validator accepts an explicitly empty dataset list", {
  m <- survey_metadata()
  m@dataset_metadata <- list()
  expect_identical(m@dataset_metadata, list())
})

test_that("survey_metadata validator rejects an unnamed dataset metadata entry", {
  expect_error(
    survey_metadata(dataset_metadata = list("Ipsos")),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
})

test_that("survey_metadata validator rejects a partially named dataset metadata list", {
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = "Ipsos", "Cint")),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
})

test_that("survey_metadata validator rejects an NA dataset metadata key name", {
  bad <- stats::setNames(list("Ipsos"), NA_character_)
  expect_error(
    survey_metadata(dataset_metadata = bad),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
})

test_that("survey_metadata validator rejects an empty dataset metadata key name", {
  bad <- stats::setNames(list("Ipsos"), "")
  expect_error(
    survey_metadata(dataset_metadata = bad),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
  expect_error(
    survey_metadata(dataset_metadata = bad),
    regexp = "All dataset metadata entries must have a non-empty name."
  )
})

test_that("survey_metadata validator rejects a duplicated dataset metadata key", {
  bad <- list(vendor = "Ipsos", vendor = "Cint")
  expect_error(
    survey_metadata(dataset_metadata = bad),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
  expect_error(
    survey_metadata(dataset_metadata = bad),
    regexp = "Duplicate dataset metadata key\\(s\\): vendor."
  )
})

test_that("survey_metadata validator rejects a key outside the closed vocabulary", {
  expect_error(
    survey_metadata(dataset_metadata = list(mode = "web")),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_error(
    survey_metadata(dataset_metadata = list(mode = "web")),
    regexp = "Unknown dataset metadata key: mode."
  )
})

test_that("survey_metadata validator rejects the legacy dates key", {
  expect_error(
    survey_metadata(dataset_metadata = list(dates = "February-March 2026")),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("survey_metadata validator rejects a key that names a base attribute", {
  expect_error(
    survey_metadata(dataset_metadata = list(class = "tbl_df")),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("survey_metadata validator rejects a NULL dataset metadata element", {
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = NULL)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a NULL element on a date key", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_start = NULL)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})


# ── survey_metadata validator: per-key value rules (spec III.3 check 7) ───────

# Each of the four character keys is violable three ways — non-character,
# length 2, and NA. All twelve cases carry the same class, and all twelve are
# asserted, because this suite is what guards the closed value contract on
# every later change.

test_that("survey_metadata validator rejects a non-character survey_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(survey_name = 1L)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    survey_metadata(dataset_metadata = list(survey_name = 1L)),
    regexp = paste(
      "Dataset metadata key survey_name must be a single non-NA",
      "character string."
    )
  )
})

test_that("survey_metadata validator rejects a length-2 survey_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(survey_name = c("a", "b"))),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects an NA survey_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(survey_name = NA_character_)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a non-character data_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(data_name = TRUE)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a length-2 data_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(data_name = c("a", "b"))),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects an NA data_name", {
  expect_error(
    survey_metadata(dataset_metadata = list(data_name = NA_character_)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a non-character vendor", {
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = 1L)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = 1L)),
    regexp = paste(
      "Dataset metadata key vendor must be a single non-NA",
      "character string."
    )
  )
})

test_that("survey_metadata validator rejects a length-2 vendor", {
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = c("Ipsos", "Cint"))),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects an NA vendor", {
  expect_error(
    survey_metadata(dataset_metadata = list(vendor = NA_character_)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a non-character field_period", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_period = 2026)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a length-2 field_period", {
  bad <- list(field_period = c("February 2026", "March 2026"))
  expect_error(
    survey_metadata(dataset_metadata = bad),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects an NA field_period", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_period = NA_character_)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects a zero-length field_period", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_period = character(0))),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata validator rejects an ISO string on a date key", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_start = "2026-02-10")),
    class = "surveycore_error_field_date_invalid"
  )
  expect_error(
    survey_metadata(dataset_metadata = list(field_start = "2026-02-10")),
    regexp = "Dataset metadata key field_start must be a Date scalar."
  )
})

test_that("survey_metadata validator rejects a numeric field_end", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_end = 20000)),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("survey_metadata validator rejects an NA Date on a date key", {
  expect_error(
    survey_metadata(dataset_metadata = list(field_start = as.Date(NA))),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("survey_metadata validator rejects a length-2 Date on a date key", {
  two_dates <- as.Date(c("2026-02-10", "2026-02-11"))
  expect_error(
    survey_metadata(dataset_metadata = list(field_start = two_dates)),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("survey_metadata validator accepts field_start with field_end absent", {
  m <- survey_metadata(
    dataset_metadata = list(field_start = as.Date("2026-02-10"))
  )
  expect_identical(m@dataset_metadata$field_start, as.Date("2026-02-10"))
})

test_that("survey_metadata validator accepts field_end with field_start absent", {
  m <- survey_metadata(
    dataset_metadata = list(field_end = as.Date("2026-03-04"))
  )
  expect_identical(m@dataset_metadata$field_end, as.Date("2026-03-04"))
})


# ── survey_metadata validator: date pair (check 8) and re-validation ──────────

test_that("survey_metadata validator rejects a reversed field date pair", {
  reversed <- list(
    field_start = as.Date("2026-03-04"),
    field_end = as.Date("2026-02-10")
  )
  expect_error(
    survey_metadata(dataset_metadata = reversed),
    class = "surveycore_error_field_dates_reversed"
  )
  expect_error(
    survey_metadata(dataset_metadata = reversed),
    regexp = "field_start is after field_end."
  )
})

test_that("survey_metadata validator accepts field_start equal to field_end", {
  same_day <- list(
    field_start = as.Date("2026-02-10"),
    field_end = as.Date("2026-02-10")
  )
  m <- survey_metadata(dataset_metadata = same_day)
  expect_identical(m@dataset_metadata, same_day)
})

test_that("survey_metadata validator accepts field_start before field_end", {
  ordered_pair <- list(
    field_start = as.Date("2026-02-10"),
    field_end = as.Date("2026-03-04")
  )
  m <- survey_metadata(dataset_metadata = ordered_pair)
  expect_identical(m@dataset_metadata, ordered_pair)
})

test_that("survey_metadata re-validates @dataset_metadata on assignment", {
  m <- survey_metadata()
  expect_error(
    m@dataset_metadata <- list(mode = "web"),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("survey_metadata re-validates a bad value type on assignment", {
  m <- survey_metadata()
  expect_error(
    m@dataset_metadata <- list(vendor = 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("survey_metadata re-validates a reversed date pair on assignment", {
  m <- survey_metadata()
  expect_error(
    m@dataset_metadata <- list(
      field_start = as.Date("2026-03-04"),
      field_end = as.Date("2026-02-10")
    ),
    class = "surveycore_error_field_dates_reversed"
  )
})

test_that("survey_metadata assignment round-trips a valid dataset metadata list", {
  m <- survey_metadata()
  m@dataset_metadata <- full_keys
  expect_identical(m@dataset_metadata, full_keys)
})

test_that("a design's @metadata re-validates @dataset_metadata on assignment", {
  df <- make_survey_data(n = 60, n_psu = 12, n_strata = 3, seed = 12)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_error(
    design@metadata@dataset_metadata <- list(vendor = NA_character_),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  design@metadata@dataset_metadata <- list(vendor = "Ipsos")
  expect_identical(design@metadata@dataset_metadata, list(vendor = "Ipsos"))
})


# ── survey_metadata @var_extra property across constructors ───────────────────

test_that("as_survey() designs start with an empty @var_extra", {
  df <- make_survey_data(n = 60, n_psu = 12, n_strata = 3, seed = 11)
  design <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_identical(design@metadata@var_extra, list())
})

test_that("as_survey_replicate() designs start with an empty @var_extra", {
  df <- make_survey_data(design = "replicate", seed = 1)
  design <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("repwt_"),
    type = "BRR"
  )
  expect_identical(design@metadata@var_extra, list())
})

test_that("as_survey_twophase() designs start with an empty @var_extra", {
  df <- make_survey_data(design = "twophase", seed = 1)
  phase1 <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  design <- as_survey_twophase(phase1, subset = subset, method = "approx")
  expect_identical(design@metadata@var_extra, list())
})

test_that("as_survey_nonprob() designs start with an empty @var_extra", {
  df <- data.frame(y = 1:20, w = runif(20, 0.5, 2))
  design <- as_survey_nonprob(df, weights = w)
  expect_identical(design@metadata@var_extra, list())
})


# ── The haven labelled class never reaches @data (spec III.1, III.4) ──────────
#
# The `data` property of survey_base carries a setter that drops the
# haven_labelled class from every column on every write. These blocks exercise
# the routes that only the setter can reach: a direct call to each of the four
# exported class constructors, and a bare `d@data <-` assignment. No constructor
# entry point is involved, so nothing but the setter can normalise them.

# Labelled frames for the four class constructors. make_labelled() lives in
# helper-test-data.R.
.lab_taylor_df <- function(seed = 42L) {
  set.seed(seed)
  df <- data.frame(
    psu = rep(1:10, each = 4L),
    strata = rep(1:2, each = 20L),
    wt = runif(40, 0.5, 2),
    y = rnorm(40)
  )
  df$y <- make_labelled(df$y, NULL, "Outcome")
  df
}

.lab_rep_df <- function(R = 4L, seed = 42L) {
  set.seed(seed)
  df <- data.frame(
    wt = runif(20, 0.5, 2),
    y = rnorm(20)
  )
  df$y <- make_labelled(df$y, NULL, "Outcome")
  for (i in seq_len(R)) {
    df[[paste0("rw", i)]] <- runif(20, 0.3, 3)
  }
  df
}

.lab_nonprob_df <- function(seed = 42L) {
  set.seed(seed)
  df <- data.frame(
    w = runif(30, 0.5, 2),
    y = rnorm(30)
  )
  df$y <- make_labelled(df$y, NULL, "Outcome")
  df
}

.lab_twophase_df <- function(seed = 42L) {
  set.seed(seed)
  df <- data.frame(
    wt = runif(40, 0.5, 2),
    psu = rep(1:10, each = 4L),
    ph2 = rep(c(TRUE, FALSE), 20L),
    y = rnorm(40)
  )
  df$y <- make_labelled(df$y, NULL, "Outcome")
  df
}

.twophase_vars <- function() {
  list(
    phase1 = .taylor_vars(weights = "wt", ids = "psu"),
    phase2 = list(ids = NULL, strata = NULL, probs = NULL, fpc = NULL),
    subset = "ph2",
    method = "full",
    visible_vars = NULL
  )
}

.nonprob_vars <- function(weights = "w") {
  list(
    weights = weights,
    repweights = NULL,
    type = NULL,
    scale = NULL,
    rscales = NULL,
    mse = NULL,
    probs_provided = FALSE,
    visible_vars = NULL
  )
}

# Column names in @data that still inherit the haven labelled class.
.labelled_cols <- function(d) {
  names(d@data)[vapply(d@data, inherits, logical(1L), "haven_labelled")]
}

test_that("S-24: survey_taylor() built directly stores no labelled column", {
  # Take the variables and metadata from a design built the normal way, so the
  # only thing this row changes is the construction route.
  built <- as_survey(
    .lab_taylor_df(),
    ids = psu,
    weights = wt,
    strata = strata
  )
  direct <- survey_taylor(
    data = .lab_taylor_df(),
    variables = built@variables,
    metadata = built@metadata
  )

  expect_identical(.labelled_cols(direct), character(0))
  expect_identical(class(direct@data$y), "numeric")
  expect_identical(attr(direct@data$y, "label", exact = TRUE), "Outcome")
})

test_that("S-25: the other three class constructors store no labelled column", {
  # The setter lives on the abstract parent survey_base. Inheritance has to be
  # proven for each child, not assumed from one of them — spec III.4 GAP.
  replicate <- survey_replicate(
    data = .lab_rep_df(),
    variables = .rep_vars(weights = "wt", repweights = paste0("rw", 1:4))
  )
  twophase <- survey_twophase(
    data = .lab_twophase_df(),
    variables = .twophase_vars()
  )
  nonprob <- survey_nonprob(
    data = .lab_nonprob_df(),
    variables = .nonprob_vars()
  )

  expect_identical(.labelled_cols(replicate), character(0))
  expect_identical(.labelled_cols(twophase), character(0))
  expect_identical(.labelled_cols(nonprob), character(0))

  # The whole class vector goes, not just the haven entries (spec III.3a).
  expect_identical(class(replicate@data$y), "numeric")
  expect_identical(class(twophase@data$y), "numeric")
  expect_identical(class(nonprob@data$y), "numeric")

  # Every other attribute the import set survives the strip.
  expect_identical(attr(twophase@data$y, "label", exact = TRUE), "Outcome")
})

test_that("S-26: a bare @data assignment strips the labelled class", {
  taylor <- survey_taylor(
    data = .df10(),
    variables = .taylor_vars(weights = "wt")
  )
  taylor@data <- .lab_taylor_df()
  expect_identical(.labelled_cols(taylor), character(0))
  expect_identical(class(taylor@data$y), "numeric")

  # survey_twophase inherits the setter from survey_base — spec III.4 GAP.
  twophase <- survey_twophase(
    data = .lab_twophase_df(),
    variables = .twophase_vars()
  )
  twophase@data <- .lab_twophase_df()
  expect_identical(.labelled_cols(twophase), character(0))
  expect_identical(class(twophase@data$y), "numeric")
})

test_that("S-27: an estimate after a bare @data assignment matches plain", {
  plain_df <- .lab_taylor_df()
  attr(plain_df$y, "class") <- NULL

  d <- survey_taylor(
    data = .df10(),
    variables = .taylor_vars(weights = "wt")
  )
  d@data <- .lab_taylor_df()
  labelled_result <- get_means(d, y)

  d <- survey_taylor(
    data = .df10(),
    variables = .taylor_vars(weights = "wt")
  )
  d@data <- plain_df
  plain_result <- get_means(d, y)

  expect_identical(labelled_result, plain_result)
})

test_that("S-28: assigning a frame with no labelled column stores it as is", {
  # The early return in .strip_labelled_columns() means nothing is copied and
  # nothing is rewritten when no column matches. The stored frame must be the
  # assigned frame, attributes and all.
  plain_df <- .lab_taylor_df()
  attr(plain_df$y, "class") <- NULL

  d <- survey_taylor(
    data = .df10(),
    variables = .taylor_vars(weights = "wt")
  )
  d@data <- plain_df

  expect_identical(d@data, plain_df)
})

test_that("S-29: a grouped get_quantiles() with three probs matches plain", {
  # Three probabilities across two groups drives the per-cell loop at
  # R/analysis-quantiles-helpers.R:187, so the setter fires repeatedly.
  build <- function(labelled) {
    df <- .lab_taylor_df()
    df$g <- make_labelled(rep(c(1, 2), 20L), c(Alpha = 1, Beta = 2), "Cohort")
    if (!labelled) {
      attr(df$y, "class") <- NULL
      attr(df$g, "class") <- NULL
    }
    as_survey(df, ids = psu, weights = wt, strata = strata)
  }

  d <- build(TRUE)
  expect_no_error(
    labelled <- get_quantiles(
      d,
      y,
      probs = c(0.25, 0.5, 0.75),
      group = g,
      min_cell_n = 0L
    )
  )
  d <- build(FALSE)
  expect_no_error(
    plain <- get_quantiles(
      d,
      y,
      probs = c(0.25, 0.5, 0.75),
      group = g,
      min_cell_n = 0L
    )
  )

  expect_identical(labelled, plain)
})


# ── Layer 1 validator errors stay reachable on labelled input ────────────────
#
# The setter runs before the class validator, so the validator sees plain values
# and raises its own typed error where an untyped vctrs error used to escape.
# Layer 1 errors: expect_error(class=) only, no snapshot.

test_that("S-35: labelled weights with a zero raise weights_nonpositive", {
  df <- .lab_taylor_df()
  wt <- df$wt
  wt[[1L]] <- 0
  df$wt <- make_labelled(wt, NULL, "Weight")

  expect_error(
    survey_taylor(data = df, variables = .taylor_vars(weights = "wt")),
    class = "surveycore_error_weights_nonpositive"
  )
})

test_that("S-36: assigning a labelled frame with no weight column raises", {
  df <- .lab_taylor_df()
  df$wt <- NULL

  d <- survey_taylor(
    data = .lab_taylor_df(),
    variables = .taylor_vars(weights = "wt")
  )

  expect_error(
    d@data <- df,
    class = "surveycore_error_design_var_missing"
  )
})

test_that("S-37: assigning labelled character weights raises not_numeric", {
  # The strip runs first and leaves a plain character column. Still not
  # numeric, so the validator catches it and names <character>, not
  # <haven_labelled>.
  df <- .lab_taylor_df()
  df$wt <- make_labelled(as.character(df$wt), NULL, "Weight")

  d <- survey_taylor(
    data = .lab_taylor_df(),
    variables = .taylor_vars(weights = "wt")
  )

  err <- expect_error(
    d@data <- df,
    class = "surveycore_error_weights_not_numeric"
  )
  expect_false(grepl("haven_labelled", conditionMessage(err), fixed = TRUE))
})


# ── X. Behaviour worth covering that matches no numbered row ─────────────────
#
# An `X-` label claims no row identifier.

# P1-1 anticipates Part 1 of spec III, which a later PR delivers. It passes
# here because as_survey() reaches the S7 constructor before anything compares
# the ids and strata columns, so the property setter alone is enough for this
# one route. The two routes Part 1 owns — a labelled `weights` column and a
# labelled `fpc` column — still abort on this branch with vctrs_error_ptype2,
# and the gate proving they stop aborting belongs to that PR, not this one.
test_that("P1-1: labelled ids and strata construct with nest = FALSE", {
  df <- .lab_taylor_df()
  df$psu <- make_labelled(df$psu, NULL, "PSU")
  df$strata <- make_labelled(df$strata, NULL, "Stratum")

  d <- as_survey(df, ids = psu, weights = wt, strata = strata)

  expect_true(S7::S7_inherits(d, survey_taylor))
  expect_identical(.labelled_cols(d), character(0))
  expect_identical(attr(d@data$psu, "label", exact = TRUE), "PSU")
  expect_identical(attr(d@data$strata, "label", exact = TRUE), "Stratum")
})

test_that("X-14: labelled negative weights raise weights_negative", {
  df <- .lab_nonprob_df()
  w <- df$w
  w[[1L]] <- -1
  df$w <- make_labelled(w, NULL, "Weight")

  expect_error(
    survey_nonprob(data = df, variables = .nonprob_vars()),
    class = "surveycore_error_weights_negative"
  )
})

test_that("X-15: the setter drops a stacked caller class on both routes", {
  # D-6 in test-utils.R covers the as_survey() route. This one covers the two
  # routes only the property setter reaches (spec III.3a).
  df <- .lab_taylor_df()
  attr(df$y, "class") <- c(
    "my_class",
    "haven_labelled",
    "vctrs_vctr",
    "double"
  )

  built <- survey_taylor(
    data = df,
    variables = .taylor_vars(weights = "wt")
  )
  expect_identical(class(built@data$y), "numeric")
  expect_false(inherits(built@data$y, "my_class"))
  expect_identical(attr(built@data$y, "label", exact = TRUE), "Outcome")

  assigned <- survey_taylor(
    data = .df10(),
    variables = .taylor_vars(weights = "wt")
  )
  assigned@data <- df
  expect_identical(class(assigned@data$y), "numeric")
  expect_false(inherits(assigned@data$y, "my_class"))
  expect_identical(attr(assigned@data$y, "label", exact = TRUE), "Outcome")
})


# ── survey_base validator: the domain marker column must be logical ───────────

test_that("survey_base validator rejects a non-logical marker on survey_taylor", {
  design <- make_all_designs(seed = 7L)$taylor
  expect_error(
    set_domain_marker(design, "integer"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a non-logical marker on survey_replicate", {
  design <- make_all_designs(seed = 7L)$replicate
  expect_error(
    set_domain_marker(design, "integer"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a non-logical marker on survey_twophase", {
  design <- make_all_designs(seed = 7L)$twophase
  expect_error(
    set_domain_marker(design, "integer"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a non-logical marker on survey_nonprob", {
  design <- make_all_designs(seed = 7L)$calibrated
  expect_error(
    set_domain_marker(design, "integer"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a double marker column", {
  design <- make_all_designs(seed = 7L)$taylor
  expect_error(
    set_domain_marker(design, "double"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a character marker column", {
  design <- make_all_designs(seed = 7L)$taylor
  expect_error(
    set_domain_marker(design, "character"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a factor marker column", {
  design <- make_all_designs(seed = 7L)$taylor
  expect_error(
    set_domain_marker(design, "factor"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("survey_base validator rejects a list marker column", {
  design <- make_all_designs(seed = 7L)$taylor
  expect_error(
    set_domain_marker(design, "list"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("as_survey() rejects data already carrying an integer marker", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 7L)
  df[[SURVEYCORE_DOMAIN_COL]] <- rep(c(1L, 0L), length.out = nrow(df))
  expect_error(
    as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = fpc,
      nest = TRUE
    ),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("as_survey_nonprob() rejects data with an integer marker", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 7L)
  df[[SURVEYCORE_DOMAIN_COL]] <- rep(c(1L, 0L), length.out = nrow(df))
  expect_error(
    as_survey_nonprob(df, weights = wt),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("a failed marker assignment leaves the design without the column", {
  design <- make_all_designs(seed = 7L)$taylor
  new_data <- design@data
  new_data[[SURVEYCORE_DOMAIN_COL]] <- rep(
    c(1L, 0L),
    length.out = nrow(new_data)
  )
  expect_error(
    design@data <- new_data,
    class = "surveycore_error_domain_not_logical"
  )
  expect_false(SURVEYCORE_DOMAIN_COL %in% names(design@data))
})


# ── Accept path: a logical marker column passes, whatever its NA content ──────

test_that("survey_base validator accepts a logical marker with no NA", {
  design <- make_all_designs(seed = 7L)$taylor
  mask <- rep(c(TRUE, FALSE), length.out = nrow(design@data))
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  expect_identical(marked@data[[SURVEYCORE_DOMAIN_COL]], mask)
})

test_that("survey_base validator accepts a logical marker holding one NA", {
  design <- make_all_designs(seed = 7L)$taylor
  mask <- rep(c(TRUE, FALSE), length.out = nrow(design@data))
  mask[3L] <- NA
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  expect_identical(sum(is.na(marked@data[[SURVEYCORE_DOMAIN_COL]])), 1L)
})

test_that("survey_base validator accepts an all-NA logical marker", {
  design <- make_all_designs(seed = 7L)$taylor
  mask <- rep(NA, length.out = nrow(design@data))
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  expect_true(all(is.na(marked@data[[SURVEYCORE_DOMAIN_COL]])))
})

test_that("an all-NA logical marker passes on a replicate design", {
  design <- make_all_designs(seed = 7L)$replicate
  mask <- rep(NA, length.out = nrow(design@data))
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  expect_true(all(is.na(marked@data[[SURVEYCORE_DOMAIN_COL]])))
})

test_that("a label attribute on a logical marker survives the write", {
  design <- make_all_designs(seed = 7L)$taylor
  mask <- rep(c(TRUE, FALSE), length.out = nrow(design@data))
  attr(mask, "label") <- "Inside active domain"
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  stored <- marked@data[[SURVEYCORE_DOMAIN_COL]]
  expect_true(is.logical(stored))
  expect_identical(
    attr(stored, "label", exact = TRUE),
    "Inside active domain"
  )
})

# These two rows ran on a 0-row design until issue #248 made one unreachable:
# the design-class validators now refuse a 0-row or 1-row @data. They run on
# the smallest frame a design can hold, 2 rows.
test_that("survey_base validator accepts a logical marker on a 2-row design", {
  design <- make_all_designs(seed = 7L)$taylor
  design@data <- design@data[1:2, , drop = FALSE]
  expect_no_error(
    marked <- set_domain_marker(design, "logical"),
    class = "surveycore_error_domain_not_logical"
  )
  expect_identical(nrow(marked@data), 2L)
  expect_identical(marked@data[[SURVEYCORE_DOMAIN_COL]], c(TRUE, FALSE))
})

# The reject counterpart of the row above: the type is wrong whatever the
# column length.
test_that("survey_base validator rejects an integer marker on a 2-row design", {
  design <- make_all_designs(seed = 7L)$taylor
  design@data <- design@data[1:2, , drop = FALSE]
  expect_error(
    set_domain_marker(design, "integer"),
    class = "surveycore_error_domain_not_logical"
  )
})

test_that("a marker write leaves a two-phase design's subset column alone", {
  design <- make_all_designs(seed = 7L)$twophase
  subset_var <- design@variables$subset
  before <- design@data[[subset_var]]
  mask <- rep(c(TRUE, FALSE), length.out = nrow(design@data))
  mask[3L] <- NA
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = mask),
    class = "surveycore_error_domain_not_logical"
  )
  expect_identical(marked@data[[subset_var]], before)
  expect_identical(sum(is.na(marked@data[[SURVEYCORE_DOMAIN_COL]])), 1L)
})

test_that("survey_base validator accepts a haven_labelled logical marker", {
  skip_if_not_installed("haven")
  design <- make_all_designs(seed = 7L)$taylor
  mask <- rep(c(TRUE, FALSE), length.out = nrow(design@data))
  labelled_mask <- structure(
    mask,
    labels = c("Outside domain" = FALSE, "Inside domain" = TRUE),
    class = "haven_labelled"
  )
  expect_no_error(
    marked <- set_domain_marker(design, "logical", mask = labelled_mask),
    class = "surveycore_error_domain_not_logical"
  )
  stored <- marked@data[[SURVEYCORE_DOMAIN_COL]]
  expect_true(is.logical(stored))
  expect_identical(class(stored), "logical")
  expect_false(inherits(stored, "haven_labelled"))
})

# ── Row count on @data assignment (issue #248) ────────────────────────────────
# Each design-class validator repeats the constructors' row-count rule, so a
# 0-row or 1-row frame cannot reach any design class through `@data <-`.

test_that("survey_taylor validator rejects a 0-row frame assigned to @data", {
  d <- make_all_designs()$taylor
  expect_error(d@data <- d@data[0L, ], class = "surveycore_error_empty_data")
})

test_that("survey_taylor validator rejects a 1-row frame assigned to @data", {
  d <- make_all_designs()$taylor
  expect_error(d@data <- d@data[1L, ], class = "surveycore_error_single_row")
})

test_that("survey_replicate validator rejects a 0-row frame assigned to @data", {
  d <- make_all_designs()$replicate
  expect_error(d@data <- d@data[0L, ], class = "surveycore_error_empty_data")
})

test_that("survey_replicate validator rejects a 1-row frame assigned to @data", {
  d <- make_all_designs()$replicate
  expect_error(d@data <- d@data[1L, ], class = "surveycore_error_single_row")
})

test_that("survey_twophase validator rejects a 0-row frame assigned to @data", {
  d <- make_all_designs()$twophase
  expect_error(d@data <- d@data[0L, ], class = "surveycore_error_empty_data")
})

test_that("survey_twophase validator rejects a 1-row frame assigned to @data", {
  d <- make_all_designs()$twophase
  expect_error(d@data <- d@data[1L, ], class = "surveycore_error_single_row")
})

test_that("survey_nonprob validator rejects a 0-row frame assigned to @data", {
  # Before issue #248 this frame was refused only incidentally, by the
  # all-zero weight check; the row-count check now fires first.
  d <- make_all_designs()$calibrated
  expect_error(d@data <- d@data[0L, ], class = "surveycore_error_empty_data")
})

test_that("survey_nonprob validator rejects a 1-row frame assigned to @data", {
  d <- make_all_designs()$calibrated
  expect_error(d@data <- d@data[1L, ], class = "surveycore_error_single_row")
})

test_that("survey_taylor validator accepts a 2-row frame assigned to @data", {
  d <- make_all_designs()$srs
  d@data <- d@data[1:2, ]
  expect_identical(nrow(d@data), 2L)
})

test_that("survey_twophase validator counts phase 1 rows, not phase 2 rows", {
  d <- make_all_designs()$twophase
  in_p2 <- d@data[[d@variables$subset]]
  rows <- c(which(in_p2)[[1L]], which(!in_p2)[[1L]])
  d@data <- d@data[rows, ]
  expect_identical(nrow(d@data), 2L)
  expect_identical(sum(d@data[[d@variables$subset]]), 1L)
})

test_that("a refused @data assignment leaves the design's rows unchanged", {
  d <- make_all_designs()$calibrated
  expect_error(d@data <- d@data[1L, ], class = "surveycore_error_single_row")
  expect_identical(nrow(d@data), 100L)
})
