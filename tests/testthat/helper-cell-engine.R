# Fixtures and helpers for the cell engine tests:
# test-analysis-cell-engine.R (means, totals, ratios) and
# test-analysis-freqs-engine.R (get_freqs()).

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
# order. `unset` is NULL, or a function that sets the values the comparison
# leaves out to NA in a result; it runs on both results first.
expect_engine_matches <- function(fn, warn = character(0), unset = NULL) {
  n <- length(warn)
  engine <- expect_warning_count(fn(), warn, n)
  cell <- expect_warning_count(by_cell(fn), warn, n)
  out <- engine
  if (!is.null(unset)) {
    engine <- unset(engine)
    cell <- unset(cell)
  }
  expect_equal(engine, cell, tolerance = 1e-12)
  nan_cols <- function(x) {
    lapply(Filter(is.double, as.list(x)), is.nan)
  }
  expect_identical(nan_cols(engine), nan_cols(cell))
  invisible(out)
}

# TRUE when, for every column of `values`, the BLAS products the per-cell
# replicate path uses (crossprod() for means, %*% for ratios) give the bits
# of the engine's rowsum() of rep_mat * value. A BLAS that fuses each
# multiply and add (as on arm64) rounds differently.
engine_rep_products_agree <- function(rep_mat, values) {
  values <- as.matrix(values)
  key <- rep(1L, nrow(rep_mat))
  all(vapply(
    seq_len(ncol(values)),
    function(j) {
      v <- values[, j]
      by_row <- c(rowsum(rep_mat * v, key))
      identical(c(crossprod(rep_mat, v)), by_row) &&
        identical(c(v %*% rep_mat), by_row)
    },
    logical(1L)
  ))
}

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
