# Golden-fixture equivalence tests for the six cell-building analysis
# functions: get_freqs(), get_means(), get_totals(), get_variance(),
# get_covariance() and get_ratios(), plus get_quantiles() and
# get_effective_n(), which share their cell code.
#
# tests/testthat/fixtures/analysis-cell-golden.rds holds the results and
# warnings of 246 scenarios, recorded on the base commit by
# data-raw/analysis-cell-golden.R. The helpers and the scenario list are in
# tests/testthat/helper-cell-golden.R.

# The file builds several hundred designs and runs every scenario, so it is
# slow. It skips on CRAN for run time only; it needs no resource CRAN lacks.
skip_on_cran()

# Ids of one function's scenarios. A noisy id is in cell_golden_noisy. A quiet
# id records no warning in the fixture and is not in cell_golden_noisy.
golden_ids <- function(fixture, prefix, noisy) {
  ids <- names(fixture$results)
  ids <- ids[startsWith(ids, prefix)]
  in_noisy <- ids %in% names(cell_golden_noisy)
  if (noisy) {
    return(ids[in_noisy])
  }
  ids[!in_noisy & lengths(fixture$warnings[ids]) == 0L]
}

expect_quiet_golden <- function(prefix) {
  fixture <- cell_golden_fixture()
  scenarios <- cell_golden_scenarios()
  ids <- unlist(lapply(prefix, golden_ids, fixture = fixture, noisy = FALSE))
  expect_gt(length(ids), 0L)
  for (id in ids) {
    local_nonprob_srs_armed()
    r <- expect_warning_count(scenarios[[id]](), character(0), 0L)
    expect_matches_golden(r, fixture$results[[id]], id)
  }
}

expect_noisy_golden <- function(prefix) {
  fixture <- cell_golden_fixture()
  scenarios <- cell_golden_scenarios()
  ids <- golden_ids(fixture, prefix, noisy = TRUE)
  expect_gt(length(ids), 0L)
  for (id in ids) {
    local_nonprob_srs_armed()
    r <- expect_warning_count(
      scenarios[[id]](),
      cell_golden_noisy[[id]],
      length(cell_golden_noisy[[id]])
    )
    expect_matches_golden(r, fixture$results[[id]], id)
  }
}

# ------------------------------------------------------------------------------
# Fixture integrity
# ------------------------------------------------------------------------------

test_that("the golden fixture designs build and pass the design invariants", {
  test_invariants(cell_golden_design("tay"))
  test_invariants(cell_golden_design("rep"))
  test_invariants(cell_golden_design("tph"))
  test_invariants(cell_golden_design("np_srs"))
})

test_that("every golden scenario is asserted by at least one block", {
  fixture <- cell_golden_fixture()
  expect_setequal(names(fixture$results), names(cell_golden_scenarios()))
  expect_length(fixture$results, 246L)
  expect_setequal(names(fixture$warnings), names(fixture$results))
  expect_setequal(
    names(cell_golden_noisy),
    names(Filter(length, fixture$warnings))
  )
  # After #388 the SRS-fallback warning is raised once per session, so these
  # five entries pin one copy where the fixture records one copy per cell.
  srs_fixture_counts <- c(
    "freqs/np_srs" = 2L,
    "means/np_srs" = 3L,
    "means/np_srs_dom" = 3L,
    "totals/np_srs" = 3L,
    "ratios/np_srs" = 3L
  )
  for (id in names(srs_fixture_counts)) {
    expect_identical(
      fixture$warnings[[id]],
      rep(
        "surveycore_warning_nonprob_srs_fallback",
        srs_fixture_counts[[id]]
      )
    )
    expect_identical(
      cell_golden_noisy[[id]],
      "surveycore_warning_nonprob_srs_fallback"
    )
  }
  for (id in setdiff(names(cell_golden_noisy), names(srs_fixture_counts))) {
    expect_identical(
      sort(cell_golden_noisy[[id]]),
      sort(fixture$warnings[[id]])
    )
  }
})

test_that("the six analysis functions keep their base-commit formals", {
  fixture <- cell_golden_fixture()
  fns <- list(
    get_freqs = get_freqs,
    get_means = get_means,
    get_totals = get_totals,
    get_variance = get_variance,
    get_covariance = get_covariance,
    get_ratios = get_ratios
  )
  for (name in names(fns)) {
    expect_identical(formals(fns[[name]]), fixture$formals[[name]])
  }
})

# ------------------------------------------------------------------------------
# Quiet scenarios: no warning, and the base-commit result
# ------------------------------------------------------------------------------

test_that("get_freqs() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("freqs/")
})

test_that("get_means() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("means/")
})

test_that("get_totals() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("totals/")
})

test_that("get_variance() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("variance/")
})

test_that("get_covariance() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("covariance/")
})

test_that("get_ratios() matches the base-commit results on every quiet scenario", {
  expect_quiet_golden("ratios/")
})

test_that("get_quantiles() and get_effective_n() match the base-commit results", {
  expect_quiet_golden(c("quantiles/", "effn/"))
})

# ------------------------------------------------------------------------------
# Noisy scenarios: the base-commit warnings, and the base-commit result
# ------------------------------------------------------------------------------

test_that("get_freqs() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("freqs/")
})

test_that("get_means() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("means/")
})

test_that("get_totals() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("totals/")
})

test_that("get_variance() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("variance/")
})

test_that("get_covariance() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("covariance/")
})

test_that("get_ratios() raises the base-commit warnings and results on every noisy scenario", {
  expect_noisy_golden("ratios/")
})

# ------------------------------------------------------------------------------
# Cross-function rows
# ------------------------------------------------------------------------------

test_that("a call that errors under lonely.psu fail raises no small-cell warning", {
  withr::local_options(survey.lonely.psu = "fail")
  calls <- cell_core_calls(cell_golden_design("lonely"), min_cell_n = 1000L)
  for (fn in calls) {
    expect_no_warning(
      expect_error(fn(), class = "surveycore_error_lonely_psu")
    )
  }
})

# Runs the core calls named in `warnings` on both designs of
# make_domain_pair(class): `a` stores NA in the domain marker, `b` stores
# FALSE in its place. Asserts the warnings each call raises (the same on both
# sides) and that the two results agree. The pair's frame has no f5 column,
# so get_freqs() runs on y3. These rows are not in the fixture: both sides
# run the current code.
expect_na_marker_matches <- function(class, warnings) {
  pair <- make_domain_pair(class)
  ca <- cell_core_calls(pair$a, freqs_x = "y3")
  cb <- cell_core_calls(pair$b, freqs_x = "y3")
  for (fn in names(warnings)) {
    w <- warnings[[fn]]
    local_nonprob_srs_armed()
    ra <- expect_warning_count(ca[[fn]](), w, length(w))
    local_nonprob_srs_armed()
    rb <- expect_warning_count(cb[[fn]](), w, length(w))
    expect_matches_golden(ra, cell_golden_strip(rb), fn)
  }
}

# get_covariance() warns once that cv is undefined for a cell whose
# covariance is 0 or negative, on both sides.
na_marker_warnings <- list(
  freqs = character(0),
  means = character(0),
  totals = character(0),
  variance = character(0),
  covariance = "surveycore_warning_cv_undefined",
  ratios = character(0)
)

test_that("an NA domain marker gives the same results as FALSE on a Taylor design", {
  expect_na_marker_matches("taylor", na_marker_warnings)
})

test_that("an NA domain marker gives the same results as FALSE on a replicate design", {
  expect_na_marker_matches("replicate", na_marker_warnings)
})

test_that("an NA domain marker gives the same results as FALSE on a two-phase design", {
  expect_na_marker_matches("twophase", na_marker_warnings)
})

test_that("an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights", {
  # One fallback warning per session, re-armed before each call.
  expect_na_marker_matches(
    "nonprob",
    list(means = rep("surveycore_warning_nonprob_srs_fallback", 1L))
  )
})

# ------------------------------------------------------------------------------
# get_variance() rows
# ------------------------------------------------------------------------------

test_that("get_variance() and get_covariance() results carry no stored covariance matrix", {
  ids <- c(
    "variance/tay_c_na",
    "variance/blk65",
    "covariance/tay_c_na",
    "covariance/blk65"
  )
  scenarios <- cell_golden_scenarios()
  for (id in ids) {
    w <- cell_golden_noisy[[id]]
    if (is.null(w)) {
      w <- character(0)
    }
    r <- expect_warning_count(scenarios[[id]](), w, length(w))
    expect_null(attr(r, ".vcov"))
  }
})

test_that("get_variance() gives each clean group the SE of its own domain when another group has an Inf", {
  expect_groups_match_domain(
    "variance/tay_y1_inf",
    "tay",
    function(d) {
      get_variance(
        d,
        y1_inf,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "variance"
  )
})

# The four "every replicate estimate ... is NA" blocks once used an NA
# replicate weight. The survey_replicate validator now refuses a non-finite
# replicate weight (surveycore_error_repweights_nonfinite), so they reach
# surveycore_error_all_replicates_na by a finite route: a cell whose
# replicate weights are all 0, or an NA analysis value with na.rm = FALSE.
test_that("get_variance() errors when every replicate weight in a cell is 0", {
  d <- cell_golden_design("rep_allzero")
  expect_error(
    get_variance(
      d,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_variance(
      d,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_variance() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$variance(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$variance())
})

test_that("get_variance() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$variance(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$variance())
})

test_that("get_variance() errors on a single-PSU stratum under fail when the call has 65 cells", {
  d <- cell_golden_design("lonely")
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_variance(
      d,
      y1,
      group = g65,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_lonely_psu"
  )
  expect_snapshot(error = TRUE, {
    get_variance(
      d,
      y1,
      group = g65,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_variance() errors on a single-PSU stratum under fail when its only cell has an NA and na.rm = FALSE", {
  # Ungrouped: the one cell is the only cell that reaches the variance step,
  # and it has an NA (at b1) in its active domain. A flush that skipped a cell
  # under the na.rm = FALSE override would raise nothing.
  d <- cell_golden_design("lonely")
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_variance(
      d,
      y1_na,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_lonely_psu"
  )
  expect_snapshot(error = TRUE, {
    get_variance(
      d,
      y1_na,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_variance() still errors when a base weight inside a cell is NA", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("nawt_in")
  expect_error(
    get_variance(
      d,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

# ------------------------------------------------------------------------------
# get_freqs() rows
# ------------------------------------------------------------------------------

test_that("get_freqs() errors when every replicate weight in the domain is 0", {
  d <- cell_golden_design("rep_allzero")
  d <- .testhelper_mark_domain(d, survey_data(d)$group == "B")
  expect_error(
    get_freqs(
      d,
      f5,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_freqs(
      d,
      f5,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_freqs() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$freqs(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$freqs())
})

test_that("get_freqs() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$freqs(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$freqs())
})

test_that("get_freqs() still errors when a base weight is Inf", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("infwt")
  expect_error(
    get_freqs(
      d,
      f5,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

test_that("get_freqs() errors on an all-NA variable when na.rm is FALSE", {
  d <- cell_golden_design("tay")
  expect_error(
    get_freqs(
      d,
      y_allna,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_na"
  )
  expect_snapshot(error = TRUE, {
    get_freqs(
      d,
      y_allna,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

# ------------------------------------------------------------------------------
# get_covariance() rows
# ------------------------------------------------------------------------------

test_that("get_covariance() gives each clean group the SE of its own domain when another group has an Inf", {
  # The "cv" column warns once on the grouped call and once on the group A
  # call: each has a covariance estimate at or below zero.
  expect_warning_count(
    expect_groups_match_domain(
      "covariance/tay_y1_inf",
      "tay",
      function(d) {
        get_covariance(
          d,
          c(y1_inf, y2),
          variance = .cg_variance,
          n_weighted = TRUE,
          min_cell_n = 0L
        )
      },
      "covariance"
    ),
    "surveycore_warning_cv_undefined",
    2L
  )
})

test_that("get_covariance() errors when every replicate weight in a cell is 0", {
  d <- cell_golden_design("rep_allzero")
  expect_error(
    get_covariance(
      d,
      c(y1, y2),
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_covariance(
      d,
      c(y1, y2),
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_covariance() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$covariance(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$covariance())
})

test_that("get_covariance() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$covariance(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$covariance())
})

test_that("get_covariance() errors on a single-PSU stratum under fail when the call has 65 cells", {
  d <- cell_golden_design("lonely")
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_covariance(
      d,
      c(y1, y2),
      group = g65,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_lonely_psu"
  )
  expect_snapshot(error = TRUE, {
    get_covariance(
      d,
      c(y1, y2),
      group = g65,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_covariance() errors on a single-PSU stratum under fail when its only pair has an NA and na.rm = FALSE", {
  # Ungrouped with two variables: the one pair y1_na-y2 is the only cell, and
  # it carries the na.rm = FALSE override. A flush that skipped a cell under
  # the override would raise nothing.
  d <- cell_golden_design("lonely")
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(
    get_covariance(
      d,
      c(y1_na, y2),
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_lonely_psu"
  )
  expect_snapshot(error = TRUE, {
    get_covariance(
      d,
      c(y1_na, y2),
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_covariance() still errors when a base weight inside a cell is NA", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("nawt_in")
  expect_error(
    get_covariance(
      d,
      c(y1, y2),
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

# ------------------------------------------------------------------------------
# get_means() rows
# ------------------------------------------------------------------------------

test_that("get_means() gives each clean group the SE of its own domain when another group has an NA and na.rm = FALSE", {
  expect_groups_match_domain(
    "means/tay_y1_na",
    "tay",
    function(d) {
      get_means(
        d,
        y1_na,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "mean"
  )
})

test_that("get_means() gives each clean group the SE of its own domain when another group has an NA and na.rm = FALSE, calibrated design", {
  expect_groups_match_domain(
    "means/cal_y1_na",
    "cal",
    function(d) {
      get_means(
        d,
        y1_na,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "mean"
  )
})

test_that("get_means() gives each clean group the SE of its own domain when another group has an NA and na.rm = FALSE, two-stage design with FPC", {
  expect_groups_match_domain(
    "means/multi_y1_na",
    "multi",
    function(d) {
      get_means(
        d,
        y1_na,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "mean"
  )
})

test_that("get_means() gives each clean group the SE of its own domain when another group has an Inf", {
  expect_groups_match_domain(
    "means/tay_y1_inf",
    "tay",
    function(d) {
      get_means(
        d,
        y1_inf,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "mean"
  )
})

test_that("get_means() keeps a stored variance that differs from se^2 for a clean group when another group has an NA and na.rm = FALSE", {
  r <- expect_warning_count(
    cell_golden_scenarios()[["means/tay_y1_na"]](),
    character(0),
    0L
  )
  i <- which(r$group == "A")
  expect_true(is.finite(r$se[[i]]))
  expect_false(isTRUE(all.equal(attr(r, ".vcov")[i, i], r$se[[i]]^2)))
})

test_that("get_means() errors when x is NA in a cell with na.rm = FALSE on a replicate design", {
  d <- cell_golden_design("rep")
  expect_error(
    get_means(
      d,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_means(
      d,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_means() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$means(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$means())
})

test_that("get_means() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$means(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$means())
})

test_that("grouped get_means() still errors when a base weight is Inf", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("infwt")
  expect_error(
    get_means(
      d,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

test_that("get_means() still errors on a calibrated design when x is Inf", {
  # The calibration projection aborts in qr.resid() on the Inf in group B.
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("cal")
  expect_error(
    get_means(
      d,
      y1_inf,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

# ------------------------------------------------------------------------------
# get_totals() rows
# ------------------------------------------------------------------------------

test_that("get_totals() gives each clean group the SE of its own domain when another group has an NA and na.rm = FALSE", {
  expect_groups_match_domain(
    "totals/tay_y1_na",
    "tay",
    function(d) {
      get_totals(
        d,
        y1_na,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "total"
  )
})

test_that("get_totals() gives each clean group the SE of its own domain when another group has an NA and na.rm = FALSE, two-stage design with FPC", {
  expect_groups_match_domain(
    "totals/multi_y1_na",
    "multi",
    function(d) {
      get_totals(
        d,
        y1_na,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "total"
  )
})

test_that("get_totals() errors when the variable is NA in a cell and na.rm is FALSE", {
  # A zero replicate weight gives a replicate total of 0, not NA, so this
  # block reaches the condition through an NA in y1_na instead.
  d <- cell_golden_design("rep")
  expect_error(
    get_totals(
      d,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_totals(
      d,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_totals() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$totals(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$totals())
})

test_that("get_totals() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$totals(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$totals())
})

test_that("get_totals() still errors on a calibrated design when x is NA and na.rm = FALSE", {
  # The calibration projection aborts in qr.resid() on the NA in group B.
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("cal")
  expect_error(
    get_totals(
      d,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

test_that("grouped get_totals() still errors when a base weight is Inf", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("infwt")
  expect_error(
    get_totals(
      d,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

# ------------------------------------------------------------------------------
# get_ratios() rows
# ------------------------------------------------------------------------------

test_that("get_ratios() gives each clean group the SE of its own domain when another group's numerator is NA", {
  expect_groups_match_domain(
    "ratios/tay_num_na",
    "tay",
    function(d) {
      get_ratios(
        d,
        y3_na,
        y1,
        na.rm = FALSE,
        variance = .cg_variance,
        n_weighted = TRUE,
        min_cell_n = 0L
      )
    },
    "ratio"
  )
})

test_that("get_ratios() errors when the numerator is NA in a cell with na.rm = FALSE on a replicate design", {
  d <- cell_golden_design("rep")
  expect_error(
    get_ratios(
      d,
      y3_na,
      y1,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_all_replicates_na"
  )
  expect_snapshot(error = TRUE, {
    get_ratios(
      d,
      y3_na,
      y1,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("get_ratios() errors on a single-PSU stratum when lonely.psu is fail", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "fail")
  expect_error(calls$ratios(), class = "surveycore_error_lonely_psu")
  expect_snapshot(error = TRUE, calls$ratios())
})

test_that("get_ratios() errors on a single-PSU stratum when lonely.psu is an unknown value", {
  calls <- cell_core_calls(cell_golden_design("lonely"))
  withr::local_options(survey.lonely.psu = "unknown_value")
  expect_error(
    calls$ratios(),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
  expect_snapshot(error = TRUE, calls$ratios())
})

test_that("get_ratios() errors when a group's denominator total is zero", {
  d <- cell_golden_design("tay")
  expect_error(
    get_ratios(
      d,
      y3,
      y1_c_zero,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "surveycore_error_ratio_zero_denominator"
  )
  expect_snapshot(error = TRUE, {
    get_ratios(
      d,
      y3,
      y1_c_zero,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    )
  })
})

test_that("grouped get_ratios() still errors when a base weight is Inf", {
  # Base R raises this error, so it has no surveycore class and no snapshot.
  d <- cell_golden_design("infwt")
  expect_error(
    get_ratios(
      d,
      y3,
      y1,
      group = group,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})

test_that("get_ratios() still errors on a calibrated design when either variable is NA and na.rm = FALSE", {
  # The calibration projection aborts in qr.resid() on the NA in group B:
  # in the numerator total (call 2) for the first call, in the denominator
  # total (call 1) for the second. Base R raises this error, so it has no
  # surveycore class and no snapshot.
  d <- cell_golden_design("cal")
  expect_error(
    get_ratios(
      d,
      y3_na,
      y1,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
  expect_error(
    get_ratios(
      d,
      y3,
      y1_na,
      group = group,
      na.rm = FALSE,
      variance = .cg_variance,
      n_weighted = TRUE,
      min_cell_n = 0L
    ),
    class = "simpleError"
  )
})
