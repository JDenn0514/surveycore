# tests/testthat/test-analysis-helpers.R
#
# Tests for shared internal helpers in R/09-analysis-helpers.R.
# All helpers are internal (unexported) but accessible during devtools::test()
# via the loaded package namespace.
#
# Test categories:
#   1. .validate_shared_args()
#   2. .resolve_groups()
#   3. .apply_domain()
#   4. .make_result_tibble()
#   5. .build_meta()
#   6. .add_variance_cols()
#   7. .apply_name_style()
#   8. .degf()
#   9. .check_unsupported_class()

# ── Category 1: .validate_shared_args() ──────────────────────────────────────

test_that(".validate_shared_args() returns invisible TRUE for valid args", {
  result <- .validate_shared_args(
    variance = c("se", "ci"),
    conf_level = 0.95,
    name_style = "surveycore"
  )
  expect_identical(result, TRUE)
})

test_that(".validate_shared_args() accepts variance as a character vector", {
  expect_no_error(
    .validate_shared_args(
      variance = c("se", "ci", "var", "cv", "moe", "deff"),
      conf_level = 0.95,
      name_style = "surveycore"
    )
  )
})

test_that(".validate_shared_args() accepts NULL variance", {
  expect_no_error(
    .validate_shared_args(
      variance = NULL,
      conf_level = 0.95,
      name_style = "surveycore"
    )
  )
})

test_that('.validate_shared_args() accepts "deff" as a valid variance value', {
  expect_no_error(
    .validate_shared_args(
      variance = "deff",
      conf_level = 0.95,
      name_style = "surveycore"
    )
  )
})

test_that(".validate_shared_args() rejects unknown variance values", {
  expect_error(
    .validate_shared_args("bogus", 0.95, "surveycore"),
    class = "surveycore_error_invalid_variance_arg"
  )
  expect_snapshot(
    error = TRUE,
    .validate_shared_args("bogus", 0.95, "surveycore")
  )
})

test_that(".validate_shared_args() rejects variance vector with one bad value", {
  expect_error(
    .validate_shared_args(c("se", "bogus"), 0.95, "surveycore"),
    class = "surveycore_error_invalid_variance_arg"
  )
})

test_that(".validate_shared_args() rejects non-numeric conf_level", {
  expect_error(
    .validate_shared_args(NULL, "high", "surveycore"),
    class = "surveycore_error_invalid_conf_level"
  )
  expect_snapshot(
    error = TRUE,
    .validate_shared_args(NULL, "high", "surveycore")
  )
})

test_that(".validate_shared_args() rejects conf_level outside (0, 1)", {
  expect_error(
    .validate_shared_args(NULL, 0, "surveycore"),
    class = "surveycore_error_invalid_conf_level"
  )
  expect_error(
    .validate_shared_args(NULL, 1, "surveycore"),
    class = "surveycore_error_invalid_conf_level"
  )
  expect_error(
    .validate_shared_args(NULL, 1.5, "surveycore"),
    class = "surveycore_error_invalid_conf_level"
  )
})

test_that(".validate_shared_args() rejects conf_level vector of length > 1", {
  expect_error(
    .validate_shared_args(NULL, c(0.9, 0.95), "surveycore"),
    class = "surveycore_error_invalid_conf_level"
  )
})

test_that(".validate_shared_args() rejects invalid name_style", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "tidy"),
    class = "surveycore_error_invalid_name_style"
  )
  expect_snapshot(
    error = TRUE,
    .validate_shared_args(NULL, 0.95, "tidy")
  )
})

test_that(".validate_shared_args() accepts broom name_style", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "broom")
  )
})


# ── Category 2: .resolve_groups() ────────────────────────────────────────────

test_that(".resolve_groups() returns @groups when group= is NULL", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 1L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  # Set @groups on the design (simulate group_by())
  d@groups <- c("group")
  result <- .resolve_groups(d, rlang::quo(NULL))

  expect_identical(result, "group")
})

test_that(".resolve_groups() returns group= arg when @groups is empty", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 2L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .resolve_groups(d, rlang::quo(group))
  expect_identical(result, "group")
})

test_that(".resolve_groups() ANDs @groups and group= together", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 3L)
  df$region <- sample(c("North", "South"), nrow(df), replace = TRUE)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d@groups <- c("region")

  result <- .resolve_groups(d, rlang::quo(group))
  expect_true("region" %in% result)
  expect_true("group" %in% result)
  expect_length(result, 2L)
})

test_that(".resolve_groups() deduplicates when @groups and group= overlap", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 4L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d@groups <- c("group")

  result <- .resolve_groups(d, rlang::quo(group))
  expect_identical(result, "group") # deduplicated to one entry
})

test_that(".resolve_groups() returns character(0) when neither source has groups", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 5L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .resolve_groups(d, rlang::quo(NULL))
  expect_identical(result, character(0))
})


# ── Category 3: .apply_domain() ──────────────────────────────────────────────

test_that(".apply_domain() returns all TRUE when no domain column present", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 6L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  mask <- .apply_domain(d)
  expect_true(is.logical(mask))
  expect_length(mask, nrow(d@data))
  expect_true(all(mask))
})

test_that(".apply_domain() returns domain column values when present", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 7L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  # Manually inject a domain column
  domain_mask <- rep(c(TRUE, FALSE), length.out = nrow(d@data))
  d@data[[SURVEYCORE_DOMAIN_COL]] <- domain_mask

  result <- .apply_domain(d)
  expect_identical(result, domain_mask)
})


# ── Category 4: .make_result_tibble() ────────────────────────────────────────

test_that(".make_result_tibble() produces the correct S3 class hierarchy", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  col_vecs <- list(mean = c(10.0, 20.0), n = c(25L, 25L))
  groups_df <- data.frame(group = c("A", "B"), stringsAsFactors = FALSE)
  meta_args <- list(
    conf_level = 0.95,
    call = quote(get_means(d, y1)),
    group = list(
      group = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    ),
    x = list(
      y1 = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    )
  )

  result <- .make_result_tibble(
    col_vecs = col_vecs,
    groups_df = groups_df,
    class_name = "survey_means",
    design = d,
    meta_args = meta_args,
    required_meta_keys = MEANS_META_KEYS
  )

  expect_true(inherits(result, "survey_means"))
  expect_true(inherits(result, "survey_result"))
  expect_true(tibble::is_tibble(result))
  expect_true(inherits(result, "data.frame"))
})

test_that(".make_result_tibble() attaches .meta attribute", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$srs

  col_vecs <- list(mean = 42.0, n = 50L)
  groups_df <- data.frame()
  meta_args <- list(
    conf_level = 0.95,
    call = quote(get_means(d, y1)),
    group = list(),
    x = list(
      y1 = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    )
  )

  result <- .make_result_tibble(
    col_vecs = col_vecs,
    groups_df = groups_df,
    class_name = "survey_means",
    design = d,
    meta_args = meta_args,
    required_meta_keys = MEANS_META_KEYS
  )

  m <- attr(result, ".meta")
  expect_false(is.null(m))
  expect_type(m, "list")
  expect_true("design_type" %in% names(m))
  expect_true("n_respondents" %in% names(m))
  expect_identical(m$n_respondents, as.integer(nrow(d@data)))
})

test_that(".make_result_tibble() stopifnot fires when required keys missing", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  col_vecs <- list(mean = 42.0)
  groups_df <- data.frame()
  # meta_args is missing "group" and "x" which are in MEANS_META_KEYS
  incomplete_meta <- list(
    conf_level = 0.95,
    call = quote(get_means(d, y1))
    # deliberately missing "group" and "x"
  )

  expect_error(
    .make_result_tibble(
      col_vecs = col_vecs,
      groups_df = groups_df,
      class_name = "survey_means",
      design = d,
      meta_args = incomplete_meta,
      required_meta_keys = MEANS_META_KEYS
    )
  )
})

test_that(".make_result_tibble() includes group columns before result columns", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  col_vecs <- list(mean = c(10.0, 20.0))
  groups_df <- data.frame(group = c("A", "B"), stringsAsFactors = FALSE)
  meta_args <- list(
    conf_level = 0.95,
    call = quote(get_means(d, y1)),
    group = list(
      group = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    ),
    x = list(
      y1 = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    )
  )

  result <- .make_result_tibble(
    col_vecs = col_vecs,
    groups_df = groups_df,
    class_name = "survey_means",
    design = d,
    meta_args = meta_args,
    required_meta_keys = MEANS_META_KEYS
  )

  expect_identical(names(result)[1L], "group")
  expect_identical(names(result)[2L], "mean")
})


# ── Category 5: .build_meta() ────────────────────────────────────────────────

test_that(".build_meta() returns design_type = 'taylor' for survey_taylor", {
  designs <- make_all_designs(seed = 42L)
  meta <- .build_meta(designs$taylor, list(conf_level = 0.95))
  expect_identical(meta$design_type, "taylor")
})

test_that(".build_meta() returns design_type = 'replicate' for survey_replicate", {
  designs <- make_all_designs(seed = 42L)
  meta <- .build_meta(designs$replicate, list(conf_level = 0.95))
  expect_identical(meta$design_type, "replicate")
})

test_that(".build_meta() returns design_type = 'twophase' for survey_twophase", {
  designs <- make_all_designs(seed = 42L)
  meta <- .build_meta(designs$twophase, list(conf_level = 0.95))
  expect_identical(meta$design_type, "twophase")
})

test_that(".build_meta() returns design_type = 'taylor' for SRS-style design", {
  designs <- make_all_designs(seed = 42L)
  meta <- .build_meta(designs$srs, list(conf_level = 0.95))
  expect_identical(meta$design_type, "taylor")
})

test_that(".build_meta() returns design_type = 'nonprob' for survey_nonprob", {
  designs <- make_all_designs(seed = 42L)
  meta <- .build_meta(designs$calibrated, list(conf_level = 0.95))
  expect_identical(meta$design_type, "nonprob")
})

test_that(".build_meta() returns n_respondents = nrow(design@data) as integer", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor
  meta <- .build_meta(d, list())
  expect_identical(meta$n_respondents, as.integer(nrow(d@data)))
  expect_type(meta$n_respondents, "integer")
})

test_that(".build_meta() merges meta_args into the returned list", {
  designs <- make_all_designs(seed = 42L)
  meta_args <- list(
    conf_level = 0.90,
    variable = "y1",
    value_labels = list(y1 = NULL)
  )
  meta <- .build_meta(designs$taylor, meta_args)
  expect_identical(meta$conf_level, 0.90)
  expect_identical(meta$variable, "y1")
})

test_that(".build_meta() fallback throws surveycore_error_unsupported_class", {
  expect_error(
    .build_meta(list(data = data.frame(x = 1)), list()),
    class = "surveycore_error_unsupported_class"
  )
  expect_snapshot(
    error = TRUE,
    .build_meta(list(data = data.frame(x = 1)), list())
  )
})


# ── Category 6: .add_variance_cols() ─────────────────────────────────────────

test_that(".add_variance_cols() returns empty list when variance = NULL", {
  result <- .add_variance_cols(
    se_vec = c(1.0, 2.0),
    estimate_vec = c(10.0, 20.0),
    conf_level = 0.95,
    degf = 100L,
    variance = NULL
  )
  expect_identical(result, list())
})

test_that(".add_variance_cols() returns se column when requested", {
  result <- .add_variance_cols(
    se_vec = c(1.0, 2.0),
    estimate_vec = c(10.0, 20.0),
    conf_level = 0.95,
    degf = 100L,
    variance = "se"
  )
  expect_true("se" %in% names(result))
  expect_equal(result$se, c(1.0, 2.0))
})

test_that(".add_variance_cols() computes var = se^2", {
  result <- .add_variance_cols(
    se_vec = c(2.0, 3.0),
    estimate_vec = c(10.0, 20.0),
    conf_level = 0.95,
    degf = 100L,
    variance = "var"
  )
  expect_equal(result$var, c(4.0, 9.0))
})

test_that(".add_variance_cols() computes cv = se/estimate (ratio, not percentage)", {
  result <- .add_variance_cols(
    se_vec = c(1.0, 2.0),
    estimate_vec = c(10.0, 20.0),
    conf_level = 0.95,
    degf = 100L,
    variance = "cv"
  )
  # cv = se / estimate as a ratio: 1/10 = 0.1, 2/20 = 0.1
  expect_equal(result$cv, c(0.1, 0.1))
})

test_that(".add_variance_cols() sets cv = NA and warns for zero estimate", {
  expect_warning(
    result <- .add_variance_cols(
      se_vec = c(1.0, 2.0),
      estimate_vec = c(0.0, 20.0), # first estimate is zero
      conf_level = 0.95,
      degf = 100L,
      variance = "cv"
    ),
    class = "surveycore_warning_cv_undefined"
  )
  expect_true(is.na(result$cv[1L]))
  expect_false(is.na(result$cv[2L]))
})

test_that(".add_variance_cols() sets cv = NA and warns for negative estimate", {
  expect_warning(
    result <- .add_variance_cols(
      se_vec = c(1.0, 2.0),
      estimate_vec = c(-5.0, 20.0),
      conf_level = 0.95,
      degf = 100L,
      variance = "cv"
    ),
    class = "surveycore_warning_cv_undefined"
  )
  expect_true(is.na(result$cv[1L]))
})

test_that(".add_variance_cols() computes ci_low and ci_high using t distribution", {
  se <- 1.0
  est <- 10.0
  df <- 49L
  result <- .add_variance_cols(
    se_vec = se,
    estimate_vec = est,
    conf_level = 0.95,
    degf = df,
    variance = "ci"
  )
  t_crit <- stats::qt(0.975, df = df)
  expect_equal(result$ci_low, est - t_crit * se)
  expect_equal(result$ci_high, est + t_crit * se)
})

test_that(".add_variance_cols() computes moe = (ci_high - ci_low) / 2", {
  result <- .add_variance_cols(
    se_vec = 1.0,
    estimate_vec = 10.0,
    conf_level = 0.95,
    degf = 49L,
    variance = "moe"
  )
  expect_true("moe" %in% names(result))
  expect_false("ci_low" %in% names(result))
  expected_moe <- stats::qt(0.975, df = 49L) * 1.0
  expect_equal(result$moe, expected_moe)
})

test_that(".add_variance_cols() computes deff = (se / se_srs)^2", {
  result <- .add_variance_cols(
    se_vec = 2.0,
    estimate_vec = 10.0,
    se_srs_vec = 1.0,
    conf_level = 0.95,
    degf = 49L,
    variance = "deff"
  )
  expect_equal(result$deff, 4.0)
})

test_that(".add_variance_cols() returns NA deff when se_srs_vec is NULL", {
  result <- .add_variance_cols(
    se_vec = 2.0,
    estimate_vec = 10.0,
    se_srs_vec = NULL,
    conf_level = 0.95,
    degf = 49L,
    variance = "deff"
  )
  expect_true(is.na(result$deff))
})

test_that(".add_variance_cols() column ordering is se, var, cv, ci_low, ci_high, moe, deff", {
  result <- .add_variance_cols(
    se_vec = 1.0,
    estimate_vec = 10.0,
    se_srs_vec = 0.5,
    conf_level = 0.95,
    degf = 49L,
    variance = c("se", "var", "cv", "ci", "moe", "deff")
  )
  expect_identical(
    names(result),
    c("se", "var", "cv", "ci_low", "ci_high", "moe", "deff")
  )
})

test_that(".add_variance_cols() can return any subset of columns", {
  result <- .add_variance_cols(
    se_vec = 1.0,
    estimate_vec = 10.0,
    conf_level = 0.95,
    degf = 49L,
    variance = c("ci", "moe")
  )
  expect_true("ci_low" %in% names(result))
  expect_true("ci_high" %in% names(result))
  expect_true("moe" %in% names(result))
  expect_false("se" %in% names(result))
  expect_false("var" %in% names(result))
})


# ── Category 7: .apply_name_style() ──────────────────────────────────────────

test_that('.apply_name_style() is a no-op for name_style = "surveycore"', {
  result <- structure(
    tibble::tibble(
      mean = 10.0,
      se = 1.0,
      ci_low = 8.0,
      ci_high = 12.0,
      n = 50L
    ),
    .meta = list(design_type = "taylor"),
    class = c("survey_means", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  out <- .apply_name_style(result, "surveycore")
  expect_identical(names(out), names(result))
})

test_that('.apply_name_style() renames columns for name_style = "broom"', {
  result <- structure(
    tibble::tibble(
      mean = 10.0,
      se = 1.0,
      ci_low = 8.0,
      ci_high = 12.0,
      n = 50L
    ),
    .meta = list(design_type = "taylor"),
    class = c("survey_means", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  out <- .apply_name_style(result, "broom")
  expect_true("estimate" %in% names(out))
  expect_true("std.error" %in% names(out))
  expect_true("conf.low" %in% names(out))
  expect_true("conf.high" %in% names(out))
  expect_false("mean" %in% names(out))
  expect_false("se" %in% names(out))
})

test_that(".apply_name_style() preserves .meta and class after rename", {
  result <- structure(
    tibble::tibble(mean = 10.0, se = 1.0),
    .meta = list(design_type = "taylor", n_respondents = 50L),
    class = c("survey_means", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  out <- .apply_name_style(result, "broom")
  expect_identical(attr(out, ".meta"), attr(result, ".meta"))
  expect_identical(class(out), class(result))
})

test_that(".apply_name_style() only renames columns that are present", {
  # result has 'mean' but not 'se'; 'se' should not be added
  result <- structure(
    tibble::tibble(mean = 10.0, n = 50L),
    .meta = list(design_type = "taylor"),
    class = c("survey_means", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  out <- .apply_name_style(result, "broom")
  expect_false("std.error" %in% names(out))
  expect_true("estimate" %in% names(out))
})

test_that('.apply_name_style() renames p_value to p.value for get_corr() output', {
  result <- structure(
    tibble::tibble(r = 0.5, p_value = 0.01, df = 48L),
    .meta = list(design_type = "taylor"),
    class = c("survey_corr", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  out <- .apply_name_style(result, "broom")
  expect_true("p.value" %in% names(out))
  expect_true("parameter" %in% names(out))
  expect_true("estimate" %in% names(out))
})


# ── Category 8: .degf() ──────────────────────────────────────────────────────

test_that(".degf() returns design-based finite df for survey_taylor", {
  # 10 PSUs across 2 strata → degf = 10 - 2 = 8
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  test_invariants(d)

  expect_equal(.degf(d), 8L)
})

test_that(".degf() returns design-based finite df for survey_replicate", {
  # BRR with 5 repweights → degf = 5 - 1 = 4
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )
  test_invariants(d)

  expect_equal(.degf(d), length(repwt_cols) - 1L)
})

test_that(".degf() counts phase-2 rows as clusters for survey_twophase with no ids2", {
  # No ids2 or strata2: each phase-2 row is its own cluster in one stratum,
  # so degf = n2 - 1, as survey::degf() returns degf(design$phase2)
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 12L
  )
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  twophase <- suppressWarnings(
    as_survey_twophase(phase1, subset = subset, method = "approx")
  )

  expect_equal(.degf(twophase), sum(df$subset) - 1)
})

test_that(".degf() counts only the PSUs and strata of the active domain", {
  # 10 PSUs across 2 strata; the domain keeps stratum_1 only (5 PSUs) → 5 - 1
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d@data[[SURVEYCORE_DOMAIN_COL]] <- df$strata == "stratum_1"
  expect_identical(length(unique(df$psu[df$strata == "stratum_1"])), 5L)

  expect_equal(.degf(d), 4)
})

test_that(".degf() counts only the PSUs and strata of the rows supplied", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  rows <- df$psu %in% c("psu_1", "psu_2", "psu_6", "psu_7", "psu_8")
  # 2 PSUs in stratum_1 + 3 PSUs in stratum_2 → 5 - 2
  expect_identical(
    as.character(unique(df$strata[rows])),
    c("stratum_1", "stratum_2")
  )

  expect_equal(.degf(d, rows = rows), 3)
})

test_that(".degf() floors at 1 when the rows supplied hold one PSU", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  expect_equal(.degf(d, rows = df$psu == "psu_1"), 1)
})

test_that(".degf() counts only the rows supplied for survey_replicate", {
  # 3 rows hold at most rank 3 of the 5 replicate columns → 3 - 1 (#399)
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )
  rows <- seq_len(nrow(df)) <= 3L
  expect_identical(
    qr(as.matrix(df[rows, repwt_cols]), tol = 1e-5)$rank,
    3L
  )

  expect_equal(.degf(d, rows = rows), 2)
})

test_that(".degf() subtracts a duplicated replicate column for survey_replicate", {
  # 5 replicate columns plus a copy of the first → rank 5 → 5 - 1 (#399)
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  df$repwt_dup <- df$repwt_1
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )
  expect_identical(length(repwt_cols), 6L)

  expect_equal(.degf(d), 4)
})

test_that(".degf() floors at 1 when no row is supplied for survey_replicate", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  repwt_cols <- grep("^repwt_", names(df), value = TRUE)
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR"
  )

  expect_equal(.degf(d, rows = rep(FALSE, nrow(df))), 1)
})

test_that(".degf() counts only the phase-2 rows supplied for survey_twophase", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 12L
  )
  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  twophase <- suppressWarnings(
    as_survey_twophase(phase1, subset = subset, method = "approx")
  )
  rows <- df$strata == "stratum_1"

  expect_equal(.degf(twophase, rows = rows), sum(rows & df$subset) - 1)
})

test_that(".degf() matches survey::degf() for each two-phase phase-2 structure [oracle]", {
  skip_if_not_installed("survey")
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  df$ssu <- paste0(df$psu, "_", seq_len(nrow(df)) %% 3L)
  phase1 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  tp_none <- as_survey_twophase(phase1, subset = subset, method = "approx")
  tp_ids2 <- as_survey_twophase(
    phase1,
    ids2 = ssu,
    subset = subset,
    method = "approx"
  )
  tp_strata2 <- as_survey_twophase(
    phase1,
    strata2 = strata,
    subset = subset,
    method = "approx"
  )
  sv_twophase <- function(id2, strata2) {
    survey::twophase(
      id = list(~psu, id2),
      strata = list(~strata, strata2),
      weights = list(~wt, NULL),
      data = df,
      subset = ~subset,
      method = "approx"
    )
  }

  expect_equal(.degf(tp_none), survey::degf(sv_twophase(~1, NULL)))
  expect_equal(.degf(tp_ids2), survey::degf(sv_twophase(~ssu, NULL)))
  expect_equal(.degf(tp_strata2), survey::degf(sv_twophase(~1, ~strata)))
})

test_that(".degf() returns design-based finite df for SRS-style design", {
  # SRS with 50 rows → degf = 50 - 1 = 49
  df <- make_survey_data(n = 50L, n_psu = 6L, n_strata = 1L, seed = 13L)
  d <- as_survey(df, weights = wt)

  expect_equal(.degf(d), nrow(df) - 1L)
})

test_that(".degf() returns n - 1 for survey_nonprob without repweights", {
  # The df of svydesign(ids = ~1, weights = ~wt) on the same rows (#451)
  df <- make_survey_data(n = 50L, n_psu = 6L, n_strata = 1L, seed = 14L)
  d <- as_survey_nonprob(df, weights = wt)
  test_invariants(d)

  expect_identical(.degf(d), nrow(df) - 1)
})

test_that(".degf() returns the replicate rank - 1 for survey_nonprob", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 77L)
  R <- 10L
  set.seed(77L)
  repwt_data <- matrix(
    pmax(
      0.1,
      df$wt *
        matrix(
          rexp(nrow(df) * R, rate = 1),
          nrow = nrow(df),
          ncol = R
        )
    ),
    nrow = nrow(df),
    ncol = R
  )
  colnames(repwt_data) <- paste0("repwt_", seq_len(R))
  df_rep <- cbind(df, as.data.frame(repwt_data))
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )

  # The replicate rank minus 1, as for survey_replicate (#451)
  expect_identical(.degf(d), 9)
})

test_that(".degf() throws surveycore_error_unsupported_class for non-design object", {
  expect_error(
    .degf(data.frame(x = 1:5)),
    class = "surveycore_error_unsupported_class"
  )
})

test_that(".degf() floors at 1 for an empty domain on each design class", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  none <- rep(FALSE, nrow(df))
  taylor <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  nonprob <- as_survey_nonprob(df, weights = wt)
  tph_df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 12L
  )
  twophase <- as_survey_twophase(
    as_survey(tph_df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    strata2 = strata,
    subset = subset,
    method = "approx"
  )

  expect_identical(.degf(taylor, rows = none), 1)
  expect_identical(.degf(nonprob, rows = none), 1)
  expect_identical(.degf(twophase, rows = rep(FALSE, nrow(tph_df))), 1)
})

test_that(".degf() counts first-stage PSUs only for a multi-stage design", {
  df <- make_survey_data(
    n = 300L,
    n_psu = 12L,
    n_ssu = 3L,
    n_strata = 3L,
    seed = 21L
  )
  d <- as_survey(
    df,
    ids = c(psu, ssu),
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  expected <- nrow(unique(df[c("strata", "psu")])) -
    length(unique(df$strata))

  expect_identical(.degf(d), as.numeric(expected))
})

test_that(".degf() gives a calibrated design the df of its PSUs and strata", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  df$cal_wt <- df$wt * 1.01
  cal <- as_caldata(df$wt, rep(1.01, nrow(df)), stats::model.matrix(~y2, df))
  d <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = cal_wt,
    nest = TRUE,
    calibration = list(cal)
  )
  rows <- df$strata == "stratum_1"

  # 10 PSUs - 2 strata; the domain keeps 5 PSUs in 1 stratum
  expect_identical(.degf(d), 8)
  expect_identical(.degf(d, rows = rows), 4)
})

test_that(".degf() gives the same df when the design data is a tibble", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 10L)
  d <- as_survey(
    tibble::as_tibble(df),
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  rows <- df$psu %in% c("psu_1", "psu_2", "psu_6", "psu_7", "psu_8")

  expect_identical(.degf(d), 8)
  expect_identical(.degf(d, rows = rows), 3)
})

test_that(".degf() counts the nonzero-weight rows supplied for nonprob", {
  df <- make_survey_data(n = 50L, n_psu = 6L, n_strata = 1L, seed = 14L)
  d <- as_survey_nonprob(df, weights = wt)
  rows <- seq_len(nrow(df)) <= 20L

  expect_identical(.degf(d, rows = rows), 19)
})


# ── Category 9: .check_unsupported_class() ───────────────────────────────────

test_that(".check_unsupported_class() throws for a plain data frame", {
  expect_error(
    .check_unsupported_class(data.frame(x = 1), "get_means"),
    class = "surveycore_error_unsupported_class"
  )
  expect_snapshot(
    error = TRUE,
    .check_unsupported_class(data.frame(x = 1), "get_means")
  )
})

test_that(".check_unsupported_class() throws for a plain list", {
  expect_error(
    .check_unsupported_class(list(x = 1), "get_freqs"),
    class = "surveycore_error_unsupported_class"
  )
})

# A design saved before #401 can hold a non-finite replicate weight, because
# readRDS() does not run the S7 validators. attr<- writes the data the same
# way, past the validator (#403).
.repwt_design_saved_pre_401 <- function(value, nonprob = FALSE) {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "brr",
    seed = 11L
  )
  rep_cols <- grep("^repwt_", names(df), value = TRUE)
  d <- if (nonprob) {
    as_survey_nonprob(
      df,
      weights = wt,
      repweights = tidyselect::all_of(rep_cols)
    )
  } else {
    as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(rep_cols),
      type = "BRR"
    )
  }
  bad <- d@data
  bad$repwt_2[3L] <- value
  attr(d, "data") <- bad
  d
}

test_that("analysis functions refuse a non-finite replicate weight", {
  d <- .repwt_design_saved_pre_401(NA_real_)
  calls <- list(
    get_freqs = function() get_freqs(d, group),
    get_means = function() get_means(d, y1),
    get_totals = function() get_totals(d, y1),
    get_ratios = function() get_ratios(d, y1, y2),
    get_quantiles = function() get_quantiles(d, y1),
    get_variance = function() get_variance(d, y1),
    get_corr = function() get_corr(d, c(y1, y2)),
    get_covariance = function() get_covariance(d, c(y1, y2)),
    get_effective_n = function() get_effective_n(d, y1),
    get_t_test = function() get_t_test(d, y1, by = group),
    get_pairwise = function() get_pairwise(d, y1, by = group),
    get_diffs = function() get_diffs(d, y1, treats = group),
    survey_glm = function() survey_glm(d, y1 ~ y2)
  )
  for (nm in names(calls)) {
    expect_error(
      calls[[nm]](),
      class = "surveycore_error_repweights_nonfinite",
      info = nm
    )
  }
})

test_that("get_freqs() refuses NA, NaN, Inf and -Inf replicate weights", {
  for (value in c(NA_real_, NaN, Inf, -Inf)) {
    d <- .repwt_design_saved_pre_401(value)
    expect_error(
      get_freqs(d, group),
      class = "surveycore_error_repweights_nonfinite",
      info = format(value)
    )
  }
})

test_that("get_freqs() refuses a nonprob non-finite replicate weight", {
  d <- .repwt_design_saved_pre_401(Inf, nonprob = TRUE)
  expect_error(
    get_freqs(d, group),
    class = "surveycore_error_repweights_nonfinite"
  )
})

# The check first adds up every replicate weight and runs the count per
# column only when that sum is not finite. Inf + -Inf is NaN, so an Inf and
# a -Inf must still reach the count, in one column or in two.
test_that("get_freqs() refuses an Inf and a -Inf in one replicate column", {
  d <- .repwt_design_saved_pre_401(Inf)
  bad <- d@data
  bad$repwt_2[5L] <- -Inf
  attr(d, "data") <- bad
  expect_error(
    get_freqs(d, group),
    regexp = "column .*repwt_2.* has 2 non-finite values",
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("get_freqs() refuses an Inf and a -Inf in two replicate columns", {
  d <- .repwt_design_saved_pre_401(Inf)
  bad <- d@data
  bad$repwt_3[5L] <- -Inf
  attr(d, "data") <- bad
  expect_error(
    get_freqs(d, group),
    regexp = "columns .*repwt_2.* and .*repwt_3.* have 2 non-finite values",
    class = "surveycore_error_repweights_nonfinite"
  )
})

test_that("the non-finite replicate weight error names column and count", {
  d <- .repwt_design_saved_pre_401(NA_real_)
  expect_snapshot(error = TRUE, get_freqs(d, group))
})

# Issue #413. The constructors refuse or drop a missing main weight, so a
# design holds one only after a write that skips them. attr(d, "data") <-
# stands in for readRDS() of a design saved before #413: neither runs the
# class validators.
.with_missing_main_weight <- function(d, value) {
  wt_var <- if (S7::S7_inherits(d, survey_twophase)) {
    d@variables$phase1$weights
  } else {
    d@variables$weights
  }
  bad <- d@data
  bad[[wt_var]][3L] <- value
  attr(d, "data") <- bad
  d
}

test_that("get_means() refuses a missing main weight on all five designs", {
  designs <- make_all_designs(seed = 42L)
  for (nm in names(designs)) {
    for (value in c(NA_real_, NaN)) {
      d <- .with_missing_main_weight(designs[[nm]], value)
      expect_error(
        get_means(d, y1),
        class = "surveycore_error_na_weights",
        info = paste(nm, format(value))
      )
    }
  }
})

test_that("analysis functions refuse a missing main weight", {
  d <- .with_missing_main_weight(make_all_designs(seed = 42L)$taylor, NA_real_)
  calls <- list(
    get_freqs = function() get_freqs(d, group),
    get_means = function() get_means(d, y1),
    get_totals = function() get_totals(d, y1),
    get_ratios = function() get_ratios(d, y1, y2),
    get_quantiles = function() get_quantiles(d, y1),
    get_variance = function() get_variance(d, y1),
    get_corr = function() get_corr(d, c(y1, y2)),
    get_covariance = function() get_covariance(d, c(y1, y2)),
    get_effective_n = function() get_effective_n(d, y1),
    get_t_test = function() get_t_test(d, y1, by = group),
    get_pairwise = function() get_pairwise(d, y1, by = group),
    get_diffs = function() get_diffs(d, y1, treats = group),
    survey_glm = function() survey_glm(d, y1 ~ y2)
  )
  for (nm in names(calls)) {
    expect_error(
      calls[[nm]](),
      class = "surveycore_error_na_weights",
      info = nm
    )
  }
})

test_that("the missing main weight error names the analysis function", {
  d <- .with_missing_main_weight(make_all_designs(seed = 42L)$taylor, NA_real_)
  expect_snapshot(error = TRUE, get_means(d, y1))
})

test_that(".check_unsupported_class() returns invisibly for all five supported classes", {
  designs <- make_all_designs(seed = 42L)
  for (nm in names(designs)) {
    expect_no_error(
      .check_unsupported_class(designs[[nm]], "get_means"),
      message = paste("Should not error for", nm)
    )
  }
})

test_that(".check_unsupported_class() returns NULL invisibly on success", {
  designs <- make_all_designs(seed = 42L)
  result <- .check_unsupported_class(designs$taylor, "get_means")
  expect_null(result)
})


# ── Category 10: .extract_var_meta() ─────────────────────────────────────────

test_that(".extract_var_meta() returns all-NULL list for plain numeric column", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 20L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # y1 has no metadata and no haven attrs in this data
  result <- .extract_var_meta(d, "y1")

  expect_type(result, "list")
  expect_identical(
    names(result),
    c("variable_label", "question_preface", "value_labels", "sata", "higher_is")
  )
  expect_null(result$variable_label)
  expect_null(result$question_preface)
  expect_null(result$value_labels)
  expect_false(result$sata)
  expect_null(result$higher_is)
})

test_that(".extract_var_meta() returns variable_label from @metadata@variable_labels", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 21L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_var_label(d, y1 = "Annual household income")

  result <- .extract_var_meta(d, "y1")
  expect_identical(result$variable_label, "Annual household income")
})

test_that(".extract_var_meta() falls back to attr(col, 'label') when @metadata has no entry", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 22L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # Manually attach a haven label attribute to a column (bypassing @metadata)
  attr(d@data[["y2"]], "label") <- "Manually attached label"

  result <- .extract_var_meta(d, "y2")
  expect_identical(result$variable_label, "Manually attached label")
})

test_that(".extract_var_meta() returns question_preface from @metadata@question_prefaces", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 23L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_question_preface(d, y1 = "How would you rate...")

  result <- .extract_var_meta(d, "y1")
  expect_identical(result$question_preface, "How would you rate...")
})

test_that(".extract_var_meta() returns value_labels from @metadata@value_labels", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 24L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  lbs <- c("No" = 0L, "Yes" = 1L)
  d <- set_val_labels(d, y3 = lbs)

  result <- .extract_var_meta(d, "y3")
  expect_identical(result$value_labels, lbs)
})

test_that(".extract_var_meta() falls back to attr(col, 'labels') for haven-labelled column", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 25L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # Manually attach haven-style labels to a column that has no @metadata entry
  haven_lbs <- c("Male" = 1L, "Female" = 2L)
  attr(d@data[["y3"]], "labels") <- haven_lbs

  result <- .extract_var_meta(d, "y3")
  expect_identical(result$value_labels, haven_lbs)
})

test_that(".extract_var_meta() returns value_labels as named integer for factor column", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 26L)
  df$gender <- factor(
    sample(c("Male", "Female"), nrow(df), replace = TRUE),
    levels = c("Male", "Female")
  )
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .extract_var_meta(d, "gender")
  expect_false(is.null(result$value_labels))
  expect_identical(names(result$value_labels), c("Male", "Female"))
  expect_identical(unname(result$value_labels), c(1L, 2L))
  expect_type(result$value_labels, "integer")
})

test_that(".extract_var_meta() @metadata takes precedence over haven column attrs", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 27L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # Set label in @metadata
  d <- set_var_label(d, y1 = "Metadata label")
  # Also attach haven attr directly to the column
  attr(d@data[["y1"]], "label") <- "Haven attr label"

  result <- .extract_var_meta(d, "y1")
  expect_identical(result$variable_label, "Metadata label")
})

test_that(".extract_var_meta() @metadata value_labels take precedence over haven labels attr", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 28L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  meta_lbs <- c("No" = 0L, "Yes" = 1L)
  d <- set_val_labels(d, y3 = meta_lbs)
  # Also attach different haven attrs directly to the column
  attr(d@data[["y3"]], "labels") <- c("Nein" = 0L, "Ja" = 1L)

  result <- .extract_var_meta(d, "y3")
  expect_identical(result$value_labels, meta_lbs)
})


# ── Category 11: .build_group_meta() ─────────────────────────────────────────

test_that(".build_group_meta() returns list() for empty group_vars", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 30L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .build_group_meta(d, character(0))
  expect_identical(result, list())
})

test_that(".build_group_meta() returns named list of length 1 for one group var", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 31L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .build_group_meta(d, "group")
  expect_type(result, "list")
  expect_length(result, 1L)
  expect_identical(names(result), "group")
})

test_that(".build_group_meta() returns named list of length N for N group vars", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 32L)
  df$sex <- factor(sample(c("Male", "Female"), nrow(df), replace = TRUE))
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  result <- .build_group_meta(d, c("group", "sex"))
  expect_length(result, 2L)
  expect_identical(names(result), c("group", "sex"))
})

test_that(".build_group_meta() each entry has the three required sub-keys", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 33L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_var_label(d, group = "Survey group")

  result <- .build_group_meta(d, "group")
  entry <- result[["group"]]

  expect_true("variable_label" %in% names(entry))
  expect_true("question_preface" %in% names(entry))
  expect_true("value_labels" %in% names(entry))
})

test_that(".build_group_meta() captures variable_label for labelled group var", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 34L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_var_label(d, group = "Demographic group")

  result <- .build_group_meta(d, "group")
  expect_identical(result$group$variable_label, "Demographic group")
})


# ── Category 12: .apply_group_labels() ───────────────────────────────────────

test_that(".apply_group_labels() leaves unlabelled integer columns unchanged", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 40L)
  df$gender_code <- sample(1L:2L, nrow(df), replace = TRUE)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  combos <- data.frame(gender_code = c(1L, 2L))

  result <- .apply_group_labels(combos, "gender_code", d, label_values = TRUE)
  expect_identical(result$gender_code, c(1L, 2L))
  expect_false(is.factor(result$gender_code))
})

test_that(".apply_group_labels() converts haven-labelled integer codes to factor", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 41L)
  df$gender <- sample(1L:2L, nrow(df), replace = TRUE)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_val_labels(d, gender = c("Male" = 1L, "Female" = 2L))

  combos <- data.frame(gender = c(1L, 2L))
  result <- .apply_group_labels(combos, "gender", d, label_values = TRUE)

  expect_true(is.factor(result$gender))
  expect_identical(as.character(result$gender), c("Male", "Female"))
  expect_identical(levels(result$gender), c("Male", "Female"))
})

test_that(".apply_group_labels() factor levels ordered by code value for haven labels", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 42L)
  df$cat <- sample(c(3L, 1L, 2L), nrow(df), replace = TRUE)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  # labels declared in non-numeric order
  d <- set_val_labels(d, cat = c("Low" = 1L, "Mid" = 2L, "High" = 3L))

  combos <- data.frame(cat = c(1L, 2L, 3L))
  result <- .apply_group_labels(combos, "cat", d, label_values = TRUE)

  expect_identical(levels(result$cat), c("Low", "Mid", "High"))
})

test_that(".apply_group_labels() converts plain R factor to factor preserving level order", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 43L)
  df$status <- factor(
    sample(c("Active", "Inactive"), nrow(df), replace = TRUE),
    levels = c("Inactive", "Active") # non-alphabetical order
  )
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)

  combos <- data.frame(
    status = c("Active", "Inactive"),
    stringsAsFactors = FALSE
  )
  result <- .apply_group_labels(combos, "status", d, label_values = TRUE)

  expect_true(is.factor(result$status))
  expect_identical(levels(result$status), c("Inactive", "Active"))
})

test_that(".apply_group_labels() with label_values = FALSE returns group_combos unchanged", {
  df <- make_survey_data(n = 50L, n_psu = 10L, n_strata = 2L, seed = 44L)
  df$gender <- sample(1L:2L, nrow(df), replace = TRUE)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_val_labels(d, gender = c("Male" = 1L, "Female" = 2L))

  combos <- data.frame(gender = c(1L, 2L))
  result <- .apply_group_labels(combos, "gender", d, label_values = FALSE)

  expect_identical(result$gender, c(1L, 2L))
  expect_false(is.factor(result$gender))
})

test_that(".apply_group_labels() only converts labelled columns in multi-group combos", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 45L)
  df$gender <- sample(1L:2L, nrow(df), replace = TRUE)
  df$region <- sample(1L:3L, nrow(df), replace = TRUE) # no labels
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d <- set_val_labels(d, gender = c("Male" = 1L, "Female" = 2L))

  combos <- data.frame(
    gender = c(1L, 2L, 1L, 2L, 1L, 2L),
    region = c(1L, 1L, 2L, 2L, 3L, 3L)
  )
  result <- .apply_group_labels(
    combos,
    c("gender", "region"),
    d,
    label_values = TRUE
  )

  expect_true(is.factor(result$gender))
  expect_identical(as.character(result$gender[1L:2L]), c("Male", "Female"))
  expect_false(is.factor(result$region))
  expect_identical(result$region, c(1L, 1L, 2L, 2L, 3L, 3L))
})


# ── .apply_decimals() ─────────────────────────────────────────────────────────

test_that(".apply_decimals() rounds double columns to specified places", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 51L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  r <- get_means(d, y1, variance = "se")

  r_rounded <- .apply_decimals(r, 2L)

  expect_equal(r_rounded$mean, round(r$mean, 2L))
  expect_equal(r_rounded$se, round(r$se, 2L))
})

test_that(".apply_decimals() leaves integer columns unchanged", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 52L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  r <- get_means(d, y1)

  r_rounded <- .apply_decimals(r, 0L)

  expect_identical(r_rounded$n, r$n)
  expect_identical(class(r_rounded$n)[[1L]], "integer")
})

test_that(".apply_decimals() preserves .meta attribute", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 53L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  r <- get_means(d, y1)
  m_before <- attr(r, ".meta")

  r_rounded <- .apply_decimals(r, 2L)

  expect_identical(attr(r_rounded, ".meta"), m_before)
})

test_that(".apply_decimals() preserves S3 class", {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 54L)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  r <- get_means(d, y1)
  cls_before <- class(r)

  r_rounded <- .apply_decimals(r, 2L)

  expect_identical(class(r_rounded), cls_before)
})

# ── .validate_shared_args() — decimals validation ─────────────────────────────

test_that(".validate_shared_args() accepts decimals = NULL", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = NULL)
  )
})

test_that(".validate_shared_args() accepts decimals = 0", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = 0L)
  )
})

test_that(".validate_shared_args() accepts decimals = 4", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = 4L)
  )
})

test_that(".validate_shared_args() rejects negative decimals", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = -1L),
    class = "surveycore_error_invalid_decimals"
  )
  expect_snapshot(
    error = TRUE,
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = -1L)
  )
})

test_that(".validate_shared_args() rejects non-integer decimals", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = 1.5),
    class = "surveycore_error_invalid_decimals"
  )
})

test_that(".validate_shared_args() rejects non-numeric decimals", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", decimals = "2"),
    class = "surveycore_error_invalid_decimals"
  )
})


# ── Category 10: .validate_shared_args() na.rm validation ────────────────────

test_that(".validate_shared_args() accepts na.rm = TRUE", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = TRUE)
  )
})

test_that(".validate_shared_args() accepts na.rm = FALSE", {
  expect_no_error(
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = FALSE)
  )
})

test_that(".validate_shared_args() rejects na.rm = NA with typed error", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = NA),
    class = "surveycore_error_na_rm_not_logical"
  )
  expect_snapshot(
    error = TRUE,
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = NA)
  )
})

test_that(".validate_shared_args() rejects na.rm = 1 (numeric, not logical)", {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = 1),
    class = "surveycore_error_na_rm_not_logical"
  )
})

test_that('.validate_shared_args() rejects na.rm = "yes" (character)', {
  expect_error(
    .validate_shared_args(NULL, 0.95, "surveycore", na.rm = "yes"),
    class = "surveycore_error_na_rm_not_logical"
  )
})


# ── Category 11: .build_group_cells() ────────────────────────────────────────

# The rule the cells replace: unique() of the domain rows, sorted with order(),
# and each cell's rows found by a per-column compare over all rows.
.old_group_cells <- function(data, group_vars, domain_mask, na_rm) {
  domain_data <- data[domain_mask, group_vars, drop = FALSE]
  if (na_rm) {
    domain_data <- domain_data[
      stats::complete.cases(domain_data),
      ,
      drop = FALSE
    ]
  }
  combos <- unique(domain_data)
  if (nrow(combos) > 0L) {
    sort_vecs <- unname(lapply(names(combos), function(v) combos[[v]]))
    combos <- combos[
      do.call(order, c(sort_vecs, list(na.last = TRUE))),
      ,
      drop = FALSE
    ]
    rownames(combos) <- NULL
  }
  rows <- lapply(seq_len(nrow(combos)), function(ci) {
    hit <- domain_mask
    for (gv in group_vars) {
      cv <- combos[[gv]][[ci]]
      col <- data[[gv]]
      hit <- hit & if (is.na(cv)) is.na(col) else (!is.na(col) & col == cv)
    }
    which(hit)
  })
  list(combos = combos, rows = rows)
}

test_that(".build_group_cells() leaves out NA rows when na.rm = TRUE", {
  df <- data.frame(grp = c("A", "B", NA_character_, "A"))
  result <- .build_group_cells(df, "grp", rep(TRUE, 4L), na.rm = TRUE)
  expect_identical(result$combos$grp, c("A", "B"))
  expect_identical(result$rows, list(c(1L, 4L), 2L))
})

test_that(".build_group_cells() keeps NA rows as a cell when na.rm = FALSE", {
  df <- data.frame(grp = c("A", "B", NA_character_, "A"))
  result <- .build_group_cells(df, "grp", rep(TRUE, 4L), na.rm = FALSE)
  expect_identical(result$combos$grp, c("A", "B", NA_character_))
  expect_identical(result$rows, list(c(1L, 4L), 2L, 3L))
})

test_that(".build_group_cells() sorts NA combos after non-NA combos", {
  df <- data.frame(grp = c(NA_character_, "B", "A", NA_character_))
  result <- .build_group_cells(df, "grp", rep(TRUE, 4L), na.rm = FALSE)
  expect_identical(result$combos$grp, c("A", "B", NA_character_))
  expect_identical(result$rows, list(3L, 2L, c(1L, 4L)))
})

test_that(".build_group_cells() sorts NA combos last with two group columns", {
  df <- data.frame(
    grp = c("A", NA_character_, "B", "A"),
    grp2 = c("X", "Y", "X", "Y")
  )
  result <- .build_group_cells(df, c("grp", "grp2"), rep(TRUE, 4L), FALSE)
  expect_identical(result$combos$grp, c("A", "A", "B", NA_character_))
  expect_identical(result$combos$grp2, c("X", "Y", "X", "Y"))
  expect_identical(result$rows, list(1L, 4L, 3L, 2L))
})

test_that(".build_group_cells() keeps only rows in the domain", {
  df <- data.frame(grp = c("A", "B", "A", "C"))
  result <- .build_group_cells(df, "grp", c(TRUE, TRUE, FALSE, FALSE), TRUE)
  expect_identical(result$combos$grp, c("A", "B"))
  expect_identical(result$rows, list(1L, 2L))
})

test_that(".build_group_cells() returns no cells when the domain is empty", {
  df <- data.frame(grp = c("A", "B"))
  result <- .build_group_cells(df, "grp", c(FALSE, FALSE), na.rm = TRUE)
  expect_identical(nrow(result$combos), 0L)
  expect_identical(names(result$combos), "grp")
  expect_identical(result$rows, list())
  result2 <- .build_group_cells(df, "grp", c(FALSE, FALSE), na.rm = FALSE)
  expect_identical(nrow(result2$combos), 0L)
})

test_that(".build_group_cells() returns no cells when na.rm drops all rows", {
  df <- data.frame(grp = c(NA_character_, NA_character_))
  result <- .build_group_cells(df, "grp", c(TRUE, TRUE), na.rm = TRUE)
  expect_identical(nrow(result$combos), 0L)
  expect_identical(result$rows, list())
})

test_that(".build_group_cells() keeps factor levels and their order", {
  df <- data.frame(
    grp = factor(c("lo", "hi", "lo"), levels = c("lo", "mid", "hi"))
  )
  result <- .build_group_cells(df, "grp", rep(TRUE, 3L), na.rm = TRUE)
  expect_identical(levels(result$combos$grp), c("lo", "mid", "hi"))
  expect_identical(as.character(result$combos$grp), c("lo", "hi"))
  expect_identical(result$rows, list(c(1L, 3L), 2L))
})

test_that(".build_group_cells() gives one cell for a single-level group", {
  df <- data.frame(grp = factor(c("a", "a", NA)))
  result <- .build_group_cells(df, "grp", rep(TRUE, 3L), na.rm = TRUE)
  expect_identical(as.character(result$combos$grp), "a")
  expect_identical(result$rows, list(c(1L, 2L)))
})

test_that(".build_group_cells() puts NA and NaN values in separate cells", {
  # The old per-cell compare used is.na(), so it put the rows of both values
  # in both cells. order() keeps NaN and NA in first-appearance order.
  df <- data.frame(g = c(NaN, 1, NA, NaN, NA))
  result <- .build_group_cells(df, "g", rep(TRUE, 5L), na.rm = FALSE)
  expect_identical(result$combos$g, c(1, NaN, NA))
  expect_identical(result$rows, list(2L, c(1L, 4L), c(3L, 5L)))
})

test_that(".build_group_cells() matches unique() and a per-cell compare", {
  set.seed(7L)
  n <- 400L
  df <- data.frame(
    f = factor(
      sample(c("c", "a", "b", NA), n, replace = TRUE),
      levels = c("c", "b", "a", "unused")
    ),
    num = sample(c(2.5, -1, 10, NA), n, replace = TRUE),
    chr = sample(c("x", "y", NA), n, replace = TRUE),
    int = sample(c(3L, 1L, NA), n, replace = TRUE)
  )
  domain <- sample(c(TRUE, FALSE), n, replace = TRUE, prob = c(0.8, 0.2))
  for (gv in list("f", c("f", "num"), c("chr", "int", "f"), c("int", "chr"))) {
    for (na_rm in c(TRUE, FALSE)) {
      expect_identical(
        .build_group_cells(df, gv, domain, na_rm),
        .old_group_cells(df, gv, domain, na_rm)
      )
    }
  }
})

test_that(".build_group_cells() groups logical, Date and POSIXct columns", {
  t0 <- as.POSIXct("2020-01-01 00:00:00", tz = "UTC")
  df <- data.frame(
    l = c(TRUE, FALSE, NA, TRUE, FALSE),
    dt = as.Date("2020-01-01") + c(5, 0, 5, NA, 0),
    ct = t0 + c(3600, 0, 3600, 0, NA)
  )
  all_rows <- rep(TRUE, 5L)

  by_l <- .build_group_cells(df, "l", all_rows, na.rm = FALSE)
  expect_identical(by_l$combos$l, c(FALSE, TRUE, NA))
  expect_identical(by_l$rows, list(c(2L, 5L), c(1L, 4L), 3L))

  by_dt <- .build_group_cells(df, "dt", all_rows, na.rm = TRUE)
  expect_identical(by_dt$combos$dt, as.Date("2020-01-01") + c(0, 5))
  expect_identical(by_dt$rows, list(c(2L, 5L), c(1L, 3L)))

  by_two <- .build_group_cells(df, c("dt", "ct"), all_rows, na.rm = TRUE)
  expect_identical(by_two$combos$ct, t0 + c(0, 3600))
  expect_identical(by_two$rows, list(2L, c(1L, 3L)))
})

test_that(".build_group_cells() keeps the class and labels of labelled", {
  skip_if_not_installed("haven")
  df <- data.frame(id = 1:4)
  df$g <- haven::labelled(c(2, 1, NA, 2), c(Yes = 1, No = 2))
  result <- .build_group_cells(df, "g", rep(TRUE, 4L), na.rm = FALSE)

  expect_s3_class(result$combos$g, "haven_labelled")
  expect_identical(attr(result$combos$g, "labels"), c(Yes = 1, No = 2))
  expect_identical(as.numeric(result$combos$g), c(1, 2, NA))
  expect_identical(result$rows, list(2L, c(1L, 4L), 3L))
})

test_that(".build_group_cells() returns combos with automatic row names", {
  df <- data.frame(
    grp = c("b", "a", "b", "a"),
    row.names = c("w", "x", "y", "z")
  )
  result <- .build_group_cells(df, "grp", rep(TRUE, 4L), na.rm = TRUE)

  expect_identical(.row_names_info(result$combos), -2L)
  expect_identical(result$combos$grp, c("a", "b"))
  expect_identical(result$rows, list(c(2L, 4L), c(1L, 3L)))
})

test_that(".build_group_cells() drops a plain column attribute", {
  df <- data.frame(id = 1:3)
  df$g <- structure(c(2L, 1L, 2L), label = "Group")
  result <- .build_group_cells(df, "g", rep(TRUE, 3L), na.rm = TRUE)

  expect_s3_class(result$combos, "data.frame", exact = TRUE)
  expect_identical(result$combos$g, c(1L, 2L))
  expect_identical(result$rows, list(2L, c(1L, 3L)))
})

test_that(".build_group_cells() returns tibble combos for tibble data", {
  df <- tibble::tibble(
    g = structure(c(2L, 1L, 2L, NA), label = "Group"),
    h = c("x", "x", "y", "y")
  )
  result <- .build_group_cells(df, c("g", "h"), rep(TRUE, 4L), na.rm = FALSE)

  expect_s3_class(result$combos, "tbl_df")
  expect_identical(attr(result$combos$g, "label"), "Group")
  expect_identical(as.vector(result$combos$g), c(1L, 2L, 2L, NA))
  expect_identical(result$combos$h, c("x", "x", "y", "y"))
  expect_identical(result$rows, list(2L, 1L, 3L, 4L))
})

test_that(".build_group_cells() returns no cells for a zero-row data frame", {
  df <- data.frame(grp = factor(character(0L), levels = c("a", "b")))
  result <- .build_group_cells(df, "grp", logical(0L), na.rm = FALSE)

  expect_identical(nrow(result$combos), 0L)
  expect_identical(levels(result$combos$grp), c("a", "b"))
  expect_identical(result$rows, list())
})


# ── Category 12: .cell_mask() ────────────────────────────────────────────────

test_that(".cell_mask() is TRUE on the cell rows and FALSE elsewhere", {
  expect_identical(
    .cell_mask(c(2L, 4L), 5L),
    c(FALSE, TRUE, FALSE, TRUE, FALSE)
  )
  expect_identical(.cell_mask(integer(0L), 3L), c(FALSE, FALSE, FALSE))
})


# ── Category 13: .apply_group_labels() tagged-NA path ────────────────────────

# Helper: build a minimal valid design with a custom column for label tests.
.make_label_test_design <- function(
  extra_col,
  extra_labels,
  col_name,
  seed = 42L
) {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = seed)
  # Recycle extra_col to fill 100 rows
  df[[col_name]] <- rep_len(extra_col, 100L)
  attr(df[[col_name]], "labels") <- extra_labels
  as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
}

test_that(".apply_group_labels() leaves plain NAs as NA in factor output when no label", {
  labels_vec <- c("GroupA" = 1L, "GroupB" = 2L)
  design <- .make_label_test_design(
    extra_col = c(1L, 2L, NA_integer_),
    extra_labels = labels_vec,
    col_name = "grp_plain"
  )
  gc <- data.frame(grp_plain = c(1L, 2L, NA_integer_))
  result <- .apply_group_labels(gc, "grp_plain", design, label_values = TRUE)
  expect_true(is.factor(result$grp_plain))
  # Plain NA (no matching label) stays NA in the factor
  expect_true(is.na(result$grp_plain[[3L]]))
  # "GroupA" and "GroupB" are present; "NA" is NOT a factor level
  expect_false("NA" %in% levels(result$grp_plain))
})

test_that(".apply_group_labels() converts tagged NAs to factor levels when label exists", {
  skip_if_not_installed("haven")
  tagged_r <- haven::tagged_na("r")
  labels_vec <- c("GroupA" = 1L, "GroupB" = 2L, "Refused" = tagged_r)
  design <- .make_label_test_design(
    extra_col = c(1L, 2L, tagged_r),
    extra_labels = labels_vec,
    col_name = "grp_tagged"
  )
  # group_combos has 3 rows: one per unique combo (GroupA, GroupB, Refused/NA)
  gc <- data.frame(grp_tagged = c(1L, 2L, tagged_r))
  result <- .apply_group_labels(gc, "grp_tagged", design, label_values = TRUE)
  expect_true(is.factor(result$grp_tagged))
  # "Refused" should be a factor level (converted from tagged NA)
  expect_true("Refused" %in% levels(result$grp_tagged))
  # The tagged NA row maps to "Refused" (not NA)
  expect_identical(as.character(result$grp_tagged[[3L]]), "Refused")
})


# ── Category 14: get_na_group_rows() ─────────────────────────────────────────

test_that("get_na_group_rows() returns rows where group_col is NA", {
  tbl <- tibble::tibble(
    grp = c("A", NA_character_, "B", NA_character_),
    val = 1:4
  )
  result <- get_na_group_rows(tbl, "grp")
  expect_equal(nrow(result), 2L)
  expect_true(all(is.na(result$grp)))
})

test_that("get_na_group_rows() returns empty tibble when no NA group rows exist", {
  tbl <- tibble::tibble(grp = c("A", "B", "C"), val = 1:3)
  result <- get_na_group_rows(tbl, "grp")
  expect_equal(nrow(result), 0L)
})

# ---------------------------------------------------------------------------
# Additional coverage: .degf_taylor() branches, print.survey_result
# ---------------------------------------------------------------------------

test_that(".degf_taylor() works for unstratified cluster (n_psus - 1)", {
  # No strata, but has ids → "unstratified cluster" branch
  df <- make_survey_data(n = 60, n_psu = 10, n_strata = 2, seed = 700)
  vars <- list(ids = "psu", strata = NULL, nest = FALSE)
  df_val <- surveycore:::.degf_taylor(df, vars)
  n_psus <- length(unique(df$psu))
  expect_equal(df_val, n_psus - 1L)
})

test_that(".degf_taylor() works for stratified-only design (n_obs - n_strata)", {
  # Has strata but no ids
  df <- make_survey_data(n = 80, n_psu = 10, n_strata = 4, seed = 701)
  vars <- list(ids = NULL, strata = "strata", nest = FALSE)
  df_val <- surveycore:::.degf_taylor(df, vars)
  n_strata <- length(unique(df$strata))
  expect_equal(df_val, nrow(df) - n_strata)
})

test_that(".degf_taylor() works for no-structure design (n - 1)", {
  # No ids, no strata
  df <- make_survey_data(n = 50, n_psu = 10, n_strata = 2, seed = 702)
  vars <- list(ids = NULL, strata = NULL, nest = FALSE)
  df_val <- surveycore:::.degf_taylor(df, vars)
  expect_equal(df_val, nrow(df) - 1L)
})

test_that(".degf_taylor() counts PSUs within strata when PSU ids repeat", {
  # 3 strata of 4, 2 and 1 PSUs; PSU ids 1-4 repeat in every stratum.
  df <- data.frame(
    strata = c(rep("s1", 8), rep("s2", 4), rep("s3", 2)),
    psu = c(rep(1:4, 2), rep(1:2, 2), 1, 1)
  )
  for (nest in c(TRUE, FALSE)) {
    vars <- list(ids = "psu", strata = "strata", nest = nest)
    expect_identical(surveycore:::.degf_taylor(df, vars), (4L + 2L + 1L) - 3L)
  }
  expect_identical(
    surveycore:::.degf_taylor(df, list(ids = "psu")),
    3L
  )
  expect_identical(
    surveycore:::.degf_taylor(df, list(strata = "strata")),
    14L - 3L
  )
})

test_that("print.survey_result() outputs header with class and dims", {
  df <- make_survey_data(n = 60, n_psu = 10, n_strata = 2, seed = 704)
  sc <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  result <- get_means(sc, y1, variance = "se")

  # print.survey_result dispatches through the S3 method; capture output
  out <- capture.output(print(result))
  expect_true(any(grepl("survey_means", out)))
  expect_true(any(grepl("×", out))) # the dimension separator
})


# ── Category 15: .nonprob_rep_na_warn() message text ─────────────────────────

# Helper: build a JK1 nonprob design where one domain has a given number of
# NA replicates (achieved by zeroing out those replicate weights for the
# domain rows — the downstream estimation will produce NA for those cells).
.make_jk1_nonprob_na <- function(n = 50L, R = 20L, na_reps = 3L, seed = 42L) {
  set.seed(seed)
  y <- rnorm(n)
  wt <- runif(n, 0.8, 1.2)
  grp <- ifelse(seq_len(n) <= n %/% 2L, "A", "B")
  # Delete-one JK1 pseudo-weights
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt, grp = grp)
  repwt_names <- paste0("jk", seq_len(R))
  df[repwt_names] <- as.data.frame(rep_mat)

  # Zero out first `na_reps` replicates for group "A" rows — the domain will
  # have NA estimates for those replicates (all group-A weights become 0,
  # forcing the weighted sum to 0/0 = NaN, recorded as NA by get_means)
  a_rows <- df$grp == "A"
  if (na_reps > 0L) {
    for (r in seq_len(na_reps)) {
      df[[repwt_names[[r]]]][a_rows] <- 0
    }
  }

  as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
}

test_that(".nonprob_rep_na_warn() domain-NA warning does not say 'bootstrap' for JK1", {
  # 3 of 20 replicates NA for group A = 15% → above 5% threshold
  d <- .make_jk1_nonprob_na(n = 50L, R = 20L, na_reps = 3L, seed = 101L)

  expect_warning(
    expect_warning(
      get_means(d, y, group = grp),
      class = "surveycore_warning_domain_replicates_na"
    ),
    class = "surveycore_warning_small_cell"
  )

  # Snapshot the warning message — must NOT contain "bootstrap"
  expect_snapshot(
    withCallingHandlers(
      get_means(d, y, group = grp),
      surveycore_warning_domain_replicates_na = function(w) {
        message(conditionMessage(w))
        invokeRestart("muffleWarning")
      }
    )
  )
})

test_that("domain-NA warning does NOT fire at exactly 5% NA rate (boundary)", {
  # 1 of 20 replicates NA = 5.0% — not strictly above 5%, so no warning
  d <- .make_jk1_nonprob_na(n = 50L, R = 20L, na_reps = 1L, seed = 102L)

  # Check that domain_replicates_na class is NOT raised (other warnings OK)
  domain_na_warned <- FALSE
  expect_warning(
    withCallingHandlers(
      get_means(d, y, group = grp),
      surveycore_warning_domain_replicates_na = function(w) {
        domain_na_warned <<- TRUE
        invokeRestart("muffleWarning")
      }
    ),
    class = "surveycore_warning_small_cell"
  )
  expect_false(
    domain_na_warned,
    label = "surveycore_warning_domain_replicates_na should not fire at 5%"
  )
})


# ── Category 10: .build_survey_result_attr() and .make_result_tibble() new params

# Helper: minimal valid meta_args for .make_result_tibble()
.make_minimal_meta_args <- function() {
  list(
    conf_level = 0.95,
    call = quote(get_means(d, y1)),
    group = list(),
    x = list(
      y1 = list(
        variable_label = NULL,
        question_preface = NULL,
        value_labels = NULL
      )
    )
  )
}

test_that(".make_result_tibble() attaches .survey_result attr with correct names", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  result <- .make_result_tibble(
    col_vecs = list(mean = 42.0, n = 50L),
    groups_df = data.frame(),
    class_name = "survey_means",
    design = d,
    meta_args = .make_minimal_meta_args(),
    required_meta_keys = MEANS_META_KEYS,
    estimate_cols = c("mean"),
    statistic = "mean"
  )

  attr_val <- attr(result, ".survey_result")
  expect_false(is.null(attr_val))
  expect_identical(
    sort(names(attr_val)),
    sort(c("estimate_cols", "group_cols", "statistic", "df"))
  )
  # no $var field
  expect_false("var" %in% names(attr_val))
})

test_that(".make_result_tibble() sets df = rep(Inf, 1) when cell_df = NULL and one row", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  result <- .make_result_tibble(
    col_vecs = list(mean = 42.0, n = 50L),
    groups_df = data.frame(),
    class_name = "survey_means",
    design = d,
    meta_args = .make_minimal_meta_args(),
    required_meta_keys = MEANS_META_KEYS,
    estimate_cols = c("mean"),
    statistic = "mean",
    cell_df = NULL
  )

  df_val <- attr(result, ".survey_result")$df
  expect_equal(df_val, rep(Inf, 1L))
  expect_length(df_val, 1L)
})

test_that(".make_result_tibble() stopifnot fires when estimate_cols given but statistic NULL", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  expect_error(
    .make_result_tibble(
      col_vecs = list(mean = 42.0, n = 50L),
      groups_df = data.frame(),
      class_name = "survey_means",
      design = d,
      meta_args = .make_minimal_meta_args(),
      required_meta_keys = MEANS_META_KEYS,
      estimate_cols = c("mean"),
      statistic = NULL
    ),
    regexp = "Both 'estimate_cols' and 'statistic' must be supplied together"
  )
})

test_that(".make_result_tibble() stopifnot fires when statistic given but estimate_cols NULL", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  expect_error(
    .make_result_tibble(
      col_vecs = list(mean = 42.0, n = 50L),
      groups_df = data.frame(),
      class_name = "survey_means",
      design = d,
      meta_args = .make_minimal_meta_args(),
      required_meta_keys = MEANS_META_KEYS,
      estimate_cols = NULL,
      statistic = "mean"
    ),
    regexp = "Both 'estimate_cols' and 'statistic' must be supplied together"
  )
})

test_that(".make_result_tibble() without new params produces no .survey_result attribute", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  result <- .make_result_tibble(
    col_vecs = list(mean = 42.0, n = 50L),
    groups_df = data.frame(),
    class_name = "survey_means",
    design = d,
    meta_args = .make_minimal_meta_args(),
    required_meta_keys = MEANS_META_KEYS
  )

  expect_true(is.null(attr(result, ".survey_result")))
})

test_that(".build_survey_result_attr() returns list with correct names and values", {
  result <- .build_survey_result_attr(
    estimate_cols = c("mean"),
    group_cols = character(0),
    statistic = "mean",
    cell_df = rep(Inf, 1L)
  )

  expect_identical(
    sort(names(result)),
    sort(c("estimate_cols", "group_cols", "statistic", "df"))
  )
  expect_identical(result$estimate_cols, c("mean"))
  expect_identical(result$group_cols, character(0))
  expect_identical(result$statistic, "mean")
  expect_equal(result$df, rep(Inf, 1L))
})

test_that(".build_survey_result_attr() stopifnot fires for empty estimate_cols", {
  expect_error(
    .build_survey_result_attr(
      estimate_cols = character(0),
      group_cols = character(0),
      statistic = "mean",
      cell_df = numeric(0)
    )
  )
})

test_that(".build_survey_result_attr() stopifnot fires for length-2 statistic", {
  expect_error(
    .build_survey_result_attr(
      estimate_cols = c("mean"),
      group_cols = character(0),
      statistic = c("mean", "other"),
      cell_df = rep(Inf, 1L)
    )
  )
})

test_that(".build_survey_result_attr() stopifnot fires for NA statistic", {
  expect_error(
    .build_survey_result_attr(
      estimate_cols = c("mean"),
      group_cols = character(0),
      statistic = NA_character_,
      cell_df = rep(Inf, 1L)
    )
  )
})

test_that(".make_result_tibble() computes p = nrow * length(estimate_cols) for df default", {
  designs <- make_all_designs(seed = 42L)
  d <- designs$taylor

  # Two rows, one estimate col -> p = 2
  result <- .make_result_tibble(
    col_vecs = list(mean = c(10.0, 20.0), n = c(50L, 50L)),
    groups_df = data.frame(group = c("A", "B"), stringsAsFactors = FALSE),
    class_name = "survey_means",
    design = d,
    meta_args = list(
      conf_level = 0.95,
      call = quote(get_means(d, y1)),
      group = list(
        group = list(
          variable_label = NULL,
          question_preface = NULL,
          value_labels = NULL
        )
      ),
      x = list(
        y1 = list(
          variable_label = NULL,
          question_preface = NULL,
          value_labels = NULL
        )
      )
    ),
    required_meta_keys = MEANS_META_KEYS,
    estimate_cols = c("mean"),
    statistic = "mean"
  )

  df_val <- attr(result, ".survey_result")$df
  expect_equal(df_val, rep(Inf, 2L))
  expect_length(df_val, 2L)
})


# ── Category 15: .haven_available() stubbing ─────────────────────────────────

# `haven` is in Suggests, so `.apply_group_labels()` asks whether the namespace
# is there before it resolves a tagged `NA` to its label. The question goes
# through `.haven_available()`, a named binding, so these rows can stub both
# answers with `local_mocked_bindings()`. An inline `requireNamespace()` call
# cannot be stubbed, which left the unavailable branch unreachable.
# The fixtures reuse `.make_label_test_design()` from Category 13.

test_that(".apply_group_labels() resolves a tagged-NA label when haven is available", {
  skip_if_not_installed("haven")
  local_mocked_bindings(.haven_available = function() TRUE)
  tagged_r <- make_tagged_na("r")
  labels_vec <- c("GroupA" = 1, "GroupB" = 2, "Refused" = tagged_r)
  design <- .make_label_test_design(
    extra_col = c(1, 2, tagged_r),
    extra_labels = labels_vec,
    col_name = "grp_stub_true"
  )
  gc <- data.frame(grp_stub_true = c(1, 2, tagged_r))
  result <- .apply_group_labels(
    gc,
    "grp_stub_true",
    design,
    label_values = TRUE
  )
  expect_true(is.factor(result$grp_stub_true))
  expect_true("Refused" %in% levels(result$grp_stub_true))
  expect_identical(
    as.character(result$grp_stub_true),
    c("GroupA", "GroupB", "Refused")
  )
})

test_that(".apply_group_labels() leaves a tagged NA unresolved when haven is unavailable", {
  local_mocked_bindings(.haven_available = function() FALSE)
  tagged_r <- make_tagged_na("r")
  labels_vec <- c("GroupA" = 1, "GroupB" = 2, "Refused" = tagged_r)
  design <- .make_label_test_design(
    extra_col = c(1, 2, tagged_r),
    extra_labels = labels_vec,
    col_name = "grp_stub_false"
  )
  gc <- data.frame(grp_stub_false = c(1, 2, tagged_r))
  expect_no_error(
    result <- .apply_group_labels(
      gc,
      "grp_stub_false",
      design,
      label_values = TRUE
    )
  )
  expect_true(is.factor(result$grp_stub_false))
  # The tagged-NA row carries no group, and "Refused" is not a level.
  expect_true(is.na(result$grp_stub_false[[3L]]))
  expect_identical(levels(result$grp_stub_false), c("GroupA", "GroupB"))
  # Every label that is not a tagged NA still resolves.
  expect_identical(
    as.character(result$grp_stub_false[1:2]),
    c("GroupA", "GroupB")
  )
})

test_that(".apply_group_labels() gives one result for both haven answers when no tagged NA is present", {
  labels_vec <- c("GroupA" = 1L, "GroupB" = 2L)
  design <- .make_label_test_design(
    extra_col = c(1L, 2L),
    extra_labels = labels_vec,
    col_name = "grp_stub_both"
  )
  gc <- data.frame(grp_stub_both = c(1L, 2L))
  label_with_stub <- function(available) {
    local_mocked_bindings(.haven_available = function() available)
    .apply_group_labels(gc, "grp_stub_both", design, label_values = TRUE)
  }
  result_available <- label_with_stub(TRUE)
  result_unavailable <- label_with_stub(FALSE)
  expect_identical(result_available, result_unavailable)
  expect_identical(
    as.character(result_available$grp_stub_both),
    c("GroupA", "GroupB")
  )
})


# ── Category 16: .apply_domain() resolves an NA marker to FALSE ──────────────

# `make_domain_pair()` (helper-test-data.R) returns two designs built from one
# data frame: `a` stores a marker holding three `NA` values, `b` stores the
# same marker with those three written as `FALSE`. `.apply_domain()` resolves
# an `NA` to `FALSE`, so every analysis function must read one set of in-domain
# rows from both designs and return one set of numbers.

# Compare two results column by column. A whole-object comparison also reads
# the `.meta` attribute, which records the call that built each result, so two
# results from two designs never match as objects even when every number
# agrees.
expect_domain_invariance <- function(result_a, result_b) {
  expect_identical(names(result_a), names(result_b))
  for (nm in names(result_b)) {
    expect_identical(result_a[[nm]], result_b[[nm]], info = nm)
  }
}

# `get_diffs()` and `get_pairwise()` coerce a character column to a factor and
# warn when they do. Both designs of a pair carry the factor already, so the
# blocks below read one fixed level order and raise no incidental warning.
with_factor_group <- function(pair) {
  levels_group <- factor(pair$b@data$group)
  pair$a@data$group <- levels_group
  pair$b@data$group <- levels_group
  list(a = pair$a, b = pair$b)
}

test_that("get_means() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")
  expect_domain_invariance(
    get_means(pair$a, y1, group = group),
    get_means(pair$b, y1, group = group)
  )
})

test_that("get_quantiles() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")
  expect_domain_invariance(
    get_quantiles(pair$a, y1, group = group),
    get_quantiles(pair$b, y1, group = group)
  )
})

test_that("get_diffs() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")
  designs <- with_factor_group(pair)

  expect_domain_invariance(
    get_diffs(designs$a, y1, treats = group),
    get_diffs(designs$b, y1, treats = group)
  )
})

test_that("get_t_test() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")

  # A two-level factor, so `by` names exactly two groups and the level order
  # is fixed.
  arm <- factor(
    ifelse(pair$b@data$group == "A", "treatment", "control"),
    levels = c("control", "treatment")
  )
  design_a <- pair$a
  design_b <- pair$b
  design_a@data$arm <- arm
  design_b@data$arm <- arm

  expect_domain_invariance(
    get_t_test(design_a, y1, by = arm),
    get_t_test(design_b, y1, by = arm)
  )
})

test_that("get_pairwise() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")
  designs <- with_factor_group(pair)

  expect_domain_invariance(
    get_pairwise(designs$a, y1, by = group),
    get_pairwise(designs$b, y1, by = group)
  )
})

test_that("survey_glm() reads an NA marker and a FALSE marker the same way", {
  pair <- make_domain_pair("taylor")
  coefs_a <- summary(survey_glm(pair$a, y1 ~ y2))$coefficients
  coefs_b <- summary(survey_glm(pair$b, y1 ~ y2))$coefficients

  expect_identical(rownames(coefs_a), rownames(coefs_b))
  expect_domain_invariance(as.data.frame(coefs_a), as.data.frame(coefs_b))
})

test_that("a grouped get_means() on an NA marker reports only real groups", {
  pair <- make_domain_pair("taylor")
  result <- get_means(pair$a, y1, group = group)
  in_domain_levels <- sort(unique(pair$a@data$group[pair$mask]))

  expect_false(anyNA(result$group))
  expect_identical(sort(as.character(result$group)), in_domain_levels)
  expect_identical(sum(result$n), sum(pair$mask))
})

test_that("an all-NA marker names the same empty domain as an all-FALSE one", {
  pair <- make_domain_pair("taylor")
  n <- nrow(pair$b@data)
  design_na <- set_domain_marker(pair$b, "logical", mask = rep(NA, n))
  design_false <- set_domain_marker(pair$b, "logical", mask = rep(FALSE, n))

  result_na <- get_means(design_na, y1)
  expect_domain_invariance(result_na, get_means(design_false, y1))
  expect_identical(result_na$n, 0L)
})

# Until issue #248 this row built a zero-row marked design by `@data <-` and
# asserted that .apply_domain() returned logical(0) for it. The class
# validators now refuse a zero-row frame, so no design reaches .apply_domain()
# with zero rows; the row asserts that refusal on a design carrying a marker.
test_that("a marked design cannot be emptied, so .apply_domain() never sees zero rows", {
  pair <- make_domain_pair("taylor")
  design <- pair$b
  expect_error(
    design@data <- design@data[0L, , drop = FALSE],
    class = "surveycore_error_empty_data"
  )
  expect_identical(length(.apply_domain(design)), nrow(design@data))
})


# ── Category 17: a design carrying no marker column ──────────────────────────

# Every block below builds a design straight from the constructor, so `@data`
# holds no marker column at all. `.apply_domain()` takes its second branch for
# such a design and names every row in-domain. The blocks pin that branch: the
# validator and the `NA` resolution must leave an unfiltered design untouched.

make_unfiltered_design <- function(seed = 42L) {
  df <- make_survey_data(n = 200L, n_psu = 10L, n_strata = 2L, seed = seed)
  as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
}

# The print method writes its design lines to the message stream and the data
# preview to the output stream. Capture both and keep the message lines.
# `capture_design_output()` in test-methods-print.R does the same job, but a
# function defined in one test file is not visible in another.
capture_cli_lines <- function(expr) {
  cli_lines <- character(0L)
  utils::capture.output(
    cli_lines <- utils::capture.output(force(expr), type = "message")
  )
  cli::ansi_strip(cli_lines)
}


test_that("an ungrouped get_means() with no marker covers every row", {
  design <- make_unfiltered_design()
  expect_false(surveycore::SURVEYCORE_DOMAIN_COL %in% names(design@data))

  result <- get_means(design, y1)
  expect_identical(result$n, nrow(design@data))
})


test_that("a grouped get_means() with no marker gives one row per level", {
  design <- make_unfiltered_design()
  group_levels <- sort(unique(design@data$group))

  result <- get_means(design, y1, group = group)
  expect_identical(sort(as.character(result$group)), group_levels)
  expect_identical(nrow(result), length(group_levels))
  expect_identical(sum(result$n), nrow(design@data))
})


test_that("a design with no marker column prints no domain line", {
  withr::local_options(list(width = 80L, cli.width = 80L))
  design <- make_unfiltered_design()

  out <- capture_cli_lines(print(design))
  expect_gt(length(out), 0L)
  expect_false(any(grepl("^Domain: ", out)))
})


test_that("assigning data with no marker column raises no condition", {
  design <- make_unfiltered_design()
  new_data <- design@data
  new_data$y1 <- new_data$y1 + 1

  expect_no_condition(design@data <- new_data)
  expect_false(surveycore::SURVEYCORE_DOMAIN_COL %in% names(design@data))
  expect_identical(design@data$y1, new_data$y1)
})


# ── Category 18: the shared cell loop ────────────────────────────────────────

# A 1-weight design with one group column, for the cell-loop helpers.
.cl_cells <- function(grp, group_vars = "grp") {
  design <- as_survey(
    data.frame(grp = grp, w = 1, y = seq_along(grp)),
    weights = w
  )
  .group_cells_or_all(
    design,
    group_vars,
    rep(TRUE, length(grp)),
    na.rm = TRUE,
    min_cell_n = 30L
  )
}

test_that(".cell_loop() maps each result row to its cell, in cell order", {
  cells <- .cl_cells(c("B", "A", "B", "C"))
  loop <- .cell_loop(cells, function(mask) {
    rows <- lapply(seq_len(sum(mask)), function(i) list(n = sum(mask)))
    list(rows = rows, check_n = NULL)
  })
  # Cells A, B, C have 1, 2 and 1 rows; each cell returns one record per row.
  expect_identical(loop$cell, c(1L, 2L, 2L, 3L))
  expect_identical(.cell_col(loop, "n", integer(0)), c(1L, 2L, 2L, 1L))
  expect_identical(loop$small_ns, integer(0))
})

test_that(".cell_loop() counts a small cell only for a non-NA n above 0", {
  cells <- .cl_cells(c("A", "B", "C", "D"))
  ns <- c(NA_integer_, 0L, 29L, 30L)
  loop <- .cell_loop(cells, function(mask) {
    list(rows = list(list()), check_n = ns[[which(mask)]])
  })
  expect_identical(loop$small_ns, 29L)
})

test_that(".cell_loop() appends to an earlier result passed as acc", {
  cells <- .cl_cells(c("A", "B"), group_vars = character(0))
  fn <- function(mask) list(rows = list(list(v = 1), list(v = 2)), check_n = 5L)
  first <- .cell_loop(cells, fn)
  both <- .cell_loop(cells, fn, acc = first)
  expect_identical(both$cell, c(1L, 1L, 1L, 1L))
  expect_identical(both$small_ns, c(5L, 5L))
  expect_identical(.cell_col(both, "v", numeric(0)), c(1, 2, 1, 2))
})

test_that(".cell_col() keeps the type of an empty column and NULL list items", {
  expect_identical(.cell_col(NULL, "n", integer(0)), integer(0))
  expect_identical(.cell_col(NULL, "joint", list()), list())
  loop <- list(rows = list(list(j = NULL, x = NA), list(j = 1, x = 2.5)))
  expect_identical(.cell_col(loop, "j", list()), list(NULL, 1))
  expect_identical(.cell_col(loop, "x", numeric(0)), c(NA, 2.5))
})

# ── Shared skeleton steps (.require_one_var(), .check_all_na_levels()) ────────
#
# These conditions moved from the get_*() bodies into shared helpers. Each
# block pins the text and the `call`, which must still name the get_*()
# function and not the helper.

.sk_design <- function() {
  df <- make_survey_data(n = 60L, n_psu = 10L, n_strata = 2L, seed = 11L)
  df$f_na <- rep(NA_character_, nrow(df))
  df$f_na2 <- df$f_na
  df$f <- rep(c("a", "b", "c"), length.out = nrow(df))
  df$lgl <- rep(TRUE, nrow(df))
  as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
}

.sk_expect_call <- function(cnd, fn) {
  expect_identical(conditionCall(cnd)[[1L]], as.name(fn))
}

test_that("get_means() names itself and its call in the one-variable abort", {
  cnd <- expect_error(
    get_means(.sk_design(), c(y1, y2)),
    class = "surveycore_error_wrong_variable_count"
  )
  msg <- conditionMessage(cnd)
  expect_match(msg, "get_means\\(\\)`? requires exactly one variable\\.")
  expect_match(msg, "resolved to 2 variables\\.")
  .sk_expect_call(cnd, "get_means")
})

test_that("get_totals() names itself and its call in the one-variable abort", {
  cnd <- expect_error(
    get_totals(.sk_design(), c(y1, y2)),
    class = "surveycore_error_wrong_variable_count"
  )
  msg <- conditionMessage(cnd)
  expect_match(msg, "get_totals\\(\\)`? requires exactly one variable\\.")
  expect_match(msg, "resolved to 2 variables\\.")
  .sk_expect_call(cnd, "get_totals")
})

test_that("get_quantiles() names itself and its call in the one-var abort", {
  cnd <- expect_error(
    get_quantiles(.sk_design(), c(y1, y2)),
    class = "surveycore_error_wrong_variable_count"
  )
  msg <- conditionMessage(cnd)
  expect_match(msg, "get_quantiles\\(\\)`? requires exactly one variable\\.")
  .sk_expect_call(cnd, "get_quantiles")
})

test_that("get_totals() keeps its call on the x type abort", {
  cnd <- expect_error(
    get_totals(.sk_design(), lgl),
    class = "surveycore_error_non_numeric_variable"
  )
  expect_match(conditionMessage(cnd), "numeric, a factor, or a character")
  .sk_expect_call(cnd, "get_totals")
})

test_that("get_quantiles() keeps its call on the probs abort", {
  cnd <- expect_error(
    get_quantiles(.sk_design(), y1, probs = c(0.5, 1)),
    class = "surveycore_error_invalid_probs"
  )
  expect_match(conditionMessage(cnd), "Invalid value: 1\\.")
  .sk_expect_call(cnd, "get_quantiles")
})

test_that("get_totals() aborts on an all-NA categorical x with na.rm FALSE", {
  cnd <- expect_error(
    get_totals(.sk_design(), f_na, na.rm = FALSE),
    class = "surveycore_error_all_na"
  )
  expect_match(conditionMessage(cnd), "All values of .*f_na.* are .*NA")
  .sk_expect_call(cnd, "get_totals")
})

test_that("get_freqs() aborts on an all-NA x under na.rm = FALSE", {
  cnd <- expect_error(
    get_freqs(.sk_design(), f_na, na.rm = FALSE),
    class = "surveycore_error_all_na"
  )
  expect_match(conditionMessage(cnd), "Cannot compute estimate with")
  .sk_expect_call(cnd, "get_freqs")
})

test_that("get_totals() warns with its own class and returns 0 rows", {
  expect_warning(
    res <- get_totals(.sk_design(), f_na),
    "Returning 0 rows",
    class = "surveycore_warning_all_na_totals"
  )
  expect_identical(nrow(res), 0L)
})

test_that("get_freqs() warns with its own class and returns 0 rows", {
  expect_warning(
    res <- get_freqs(.sk_design(), f_na),
    "Returning 0 rows",
    class = "surveycore_warning_all_na_freqs"
  )
  expect_identical(nrow(res), 0L)
})

test_that("get_freqs() warns once per all-NA variable and keeps the others", {
  expect_warning(
    expect_warning(
      res <- get_freqs(.sk_design(), c(f_na, f, f_na2), min_cell_n = 1L),
      "f_na2",
      class = "surveycore_warning_all_na_freqs"
    ),
    "f_na[^2]",
    class = "surveycore_warning_all_na_freqs"
  )
  expect_identical(nrow(res), 3L)
})
