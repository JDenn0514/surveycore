# Scenarios for the get_freqs() nonprob equivalence test (#389).
#
# tests/testthat/fixtures/nonprob-freqs-develop.rds holds what these
# scenarios returned before the #389 speed-up, recorded by
# data-raw/nonprob-freqs-golden.R. Issue #437 re-recorded it after the
# n/(n-1) factor moved to the full sample count; only the SE of a group or a
# domain moved, each by sqrt((n_g/(n_g-1)) / (n/(n-1))). The test in
# tests/testthat/test-analysis-freqs.R runs them again and compares.
#
# This file defines functions only. Nothing runs when it is sourced.

# A 400-row frame. Group "C" has no row at level "e" of f5, so the grouped
# scenarios hold an empty cell. g_one puts one row in group "Z", so that
# group has n = 1 and its SE is 0 (issue #437). single has one level.
nonprob_freqs_frame <- function() {
  n <- 400L
  withr::with_seed(389L, {
    df <- data.frame(
      f5 = sample(letters[1:5], n, replace = TRUE),
      grp = sample(c("A", "B", "C", "D"), n, TRUE, prob = c(.4, .3, .2, .1)),
      wt = exp(stats::rnorm(n, 0, 0.5)),
      stringsAsFactors = FALSE
    )
    na_rows <- sample.int(n, 20L)
  })
  in_c_e <- df$grp == "C" & df$f5 == "e"
  df$f5[in_c_e] <- "d"
  df$f5_na <- df$f5
  df$f5_na[na_rows] <- NA
  df$single <- rep("only", n)
  df$g_one <- c("Z", rep("Y", n - 1L))
  df
}

nonprob_freqs_design <- function(domain = FALSE) {
  df <- nonprob_freqs_frame()
  d <- as_survey_nonprob(df, weights = wt)
  if (domain) {
    d <- .testhelper_mark_domain(d, seq_len(nrow(df)) %% 3L != 0L)
  }
  d
}

.nonprob_freqs_run <- function(design, ...) {
  get_freqs(
    design,
    ...,
    variance = c("se", "ci", "var", "cv", "moe", "deff"),
    n_weighted = TRUE,
    min_cell_n = 0L
  )
}

# A named list of zero-argument functions, one per scenario.
nonprob_freqs_scenarios <- function() {
  list(
    ungrouped = function() .nonprob_freqs_run(nonprob_freqs_design(), f5),
    grouped = function() {
      .nonprob_freqs_run(nonprob_freqs_design(), f5, group = grp)
    },
    single_level_group = function() {
      .nonprob_freqs_run(nonprob_freqs_design(), f5, group = single)
    },
    one_row_group = function() {
      .nonprob_freqs_run(nonprob_freqs_design(), f5, group = g_one)
    },
    multi_na_kept = function() {
      .nonprob_freqs_run(nonprob_freqs_design(), c(f5, f5_na), na.rm = FALSE)
    },
    domain_grouped = function() {
      .nonprob_freqs_run(nonprob_freqs_design(domain = TRUE), f5, group = grp)
    }
  )
}

# The warnings each scenario raises, with the SRS-fallback warning already
# raised in the session. A zero estimate makes cv undefined.
nonprob_freqs_warnings <- list(
  ungrouped = character(0),
  grouped = "surveycore_warning_cv_undefined",
  single_level_group = "surveycore_warning_single_level",
  one_row_group = "surveycore_warning_cv_undefined",
  multi_na_kept = character(0),
  domain_grouped = "surveycore_warning_cv_undefined"
)

# Removes the stored call from a result's .meta: it holds the caller's text,
# not a computed value. Also removes the `estimate` and `se` fields that
# .survey_result has held since #499, which the fixture predates: they are
# the pct and se columns the test already checks, unrounded and named by
# coefficient.
nonprob_freqs_strip <- function(x) {
  sr <- attr(x, ".survey_result", exact = TRUE)
  if (!is.null(sr)) {
    sr$estimate <- NULL
    sr$se <- NULL
    attr(x, ".survey_result") <- sr
  }
  meta <- attr(x, ".meta", exact = TRUE)
  if (!is.null(meta)) {
    meta$call <- NULL
    attr(x, ".meta") <- meta
  }
  x
}
