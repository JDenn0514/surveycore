# Tests for the once-per-session rule of
# surveycore_warning_nonprob_srs_fallback (#388).
#
# tests/testthat/setup-nonprob-srs.R marks the warning as raised for the whole
# test run. Every block in this file arms first with
# local_nonprob_srs_armed(), except the two blocks that say why they do not.

df <- make_survey_data(seed = 42L)
df$f2 <- factor(ifelse(df$y3 == 1L, "yes", "no"))
df$grp <- factor(df$group)

d_np <- as_survey_nonprob(df, weights = wt)

# 20 replicate columns of full rank. survey_glm() takes its df from their
# rank (issue #443), so scalar multiples of wt would give rank 1 and raise
# surveycore_warning_insufficient_df in every GLM caller below.
df_rw <- df
rw_names <- paste0("rw", seq_len(20L))
withr::with_seed(443L, {
  for (nm in rw_names) {
    df_rw[[nm]] <- df_rw$wt * exp(stats::rnorm(nrow(df_rw), sd = 0.1))
  }
})
d_np_rep <- as_survey_nonprob(
  df_rw,
  weights = wt,
  repweights = tidyselect::all_of(rw_names),
  type = "bootstrap"
)

d_tay <- as_survey(
  df,
  ids = psu,
  weights = wt,
  strata = strata,
  fpc = fpc,
  nest = TRUE
)

df_rep <- make_survey_data(design = "replicate", type = "brr", seed = 42L)
df_rep$f2 <- factor(ifelse(df_rep$y3 == 1L, "yes", "no"))
df_rep$grp <- factor(df_rep$group)
d_rep <- as_survey_replicate(
  df_rep,
  weights = wt,
  repweights = tidyselect::starts_with("repwt_"),
  type = "BRR"
)

df_tph <- make_survey_data(design = "twophase", seed = 42L)
df_tph$f2 <- factor(ifelse(df_tph$y3 == 1L, "yes", "no"))
df_tph$grp <- factor(df_tph$group)
d_tph <- as_survey_twophase(
  as_survey(
    df_tph,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  ),
  subset = subset,
  method = "approx"
)

test_that("the fixture designs pass the design invariants", {
  test_invariants(d_np)
  test_invariants(d_tay)
  test_invariants(d_rep)
  test_invariants(d_tph)
})

# ---- One copy on a multi-cell call -------------------------------------------

test_that("get_means() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_np, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_totals() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_totals(d_np, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_freqs() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_freqs(d_np, f2, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_corr() raises the SRS-fallback warning once on a three-variable nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_corr(d_np, c(y1, y2, y3), min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_ratios() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_ratios(d_np, y3, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_quantiles() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_quantiles(d_np, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_variance() raises the SRS-fallback warning once on a grouped two-variable nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_variance(d_np, c(y1, y2), group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_covariance() raises the SRS-fallback warning once on a three-variable nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_covariance(d_np, c(y1, y2, y3), min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("survey_glm() raises the SRS-fallback warning once on a nonprob design", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_means() raises the SRS-fallback warning once on a one-cell nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_means() raises the SRS-fallback warning once on a domain-filtered nonprob design", {
  d_dom <- .testhelper_mark_domain(d_np, survey_data(d_np)$y2 > 0)
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_dom, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

# ---- One copy on a nested call -----------------------------------------------

test_that("get_diffs() raises the SRS-fallback warning once on a nonprob design", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_diffs(d_np, y1, treats = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_t_test() raises the SRS-fallback warning once on a grouped nonprob call", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_t_test(d_np, y1, by = f2, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_pairwise() raises the SRS-fallback warning once on a nonprob design", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_pairwise(d_np, y1, by = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_effective_n(method = \"deff\") raises the SRS-fallback warning once on a nonprob design", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_effective_n(
      d_np,
      y1,
      group = grp,
      method = "deff",
      min_cell_n = 0L
    ),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_anova() on a nonprob fit raises one SRS-fallback and one inference warning", {
  local_nonprob_srs_armed()
  fit <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_anova(fit),
    c(
      "surveycore_warning_nonprob_inference",
      "surveycore_warning_nonprob_srs_fallback"
    ),
    2L
  )
})

test_that("get_anova(method = \"Wald\") on a two-term nonprob fit raises one SRS-fallback and one inference warning", {
  local_nonprob_srs_armed()
  fit <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_anova(fit, method = "Wald"),
    c(
      "surveycore_warning_nonprob_inference",
      "surveycore_warning_nonprob_srs_fallback"
    ),
    2L
  )
})

test_that("anova() on a nonprob fit raises one SRS-fallback and one inference warning", {
  local_nonprob_srs_armed()
  fit <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    anova(fit),
    c(
      "surveycore_warning_nonprob_inference",
      "surveycore_warning_nonprob_srs_fallback"
    ),
    2L
  )
})

test_that("get_anova() on a nonprob design raises one SRS-fallback and one inference warning", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_anova(d_np, y1 ~ y2 + grp),
    c(
      "surveycore_warning_nonprob_srs_fallback",
      "surveycore_warning_nonprob_inference"
    ),
    2L
  )
})

test_that("get_means() on a collection of two plain nonprob designs raises the SRS-fallback warning once", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(as_survey_collection(a = d_np, b = d_np), y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("update() on a nonprob fit raises the SRS-fallback warning once", {
  local_nonprob_srs_armed()
  fit <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  # update(fit, . ~ . - grp) cannot be used: update() writes a new formula
  # over the design argument of the stored call, so the refit stops with
  # surveycore_error_unsupported_class. Changing the family refits the
  # stored call the same way.
  r <- expect_warning_count(
    update(fit, family = stats::gaussian()),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_means() on a collection with one replicate-weighted member raises the SRS-fallback warning once", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(
      as_survey_collection(a = d_np_rep, b = d_np),
      y1,
      min_cell_n = 0L
    ),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("survey_glm(quiet = TRUE) still raises the SRS-fallback warning once", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2, quiet = TRUE),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

# ---- The session rule --------------------------------------------------------

test_that("a second get_means() call in the session raises no SRS-fallback warning", {
  local_nonprob_srs_armed()
  # The first expect_warning_count() muffles its copy, so this block also
  # shows that a muffled copy uses up the session's copy.
  r <- expect_warning_count(
    get_means(d_np, y1, group = grp, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  expect_no_warning(
    get_means(d_np, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("a call on a second nonprob design in the session raises no SRS-fallback warning", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  d_np_b <- as_survey_nonprob(make_survey_data(seed = 7L), weights = wt)
  expect_no_warning(
    get_means(d_np_b, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("a call that stops after the SRS-fallback warning keeps the session copy used", {
  df_z <- df
  df_z$zero <- 0
  d_z <- as_survey_nonprob(df_z, weights = wt)
  local_nonprob_srs_armed()
  expect_warning(
    expect_error(
      get_ratios(d_z, y1, zero, min_cell_n = 0L),
      class = "surveycore_error_ratio_zero_denominator"
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_means(d_z, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("a call that stops before any variance leaves the SRS-fallback warning armed", {
  local_nonprob_srs_armed()
  expect_no_warning(
    expect_error(
      get_means(d_np, f2, min_cell_n = 0L),
      class = "surveycore_error_non_numeric_variable"
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("a call on a Taylor design leaves the SRS-fallback warning armed", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d_tay, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_effective_n(method = \"kish\") leaves the SRS-fallback warning armed", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_effective_n(
      d_np,
      y1,
      group = grp,
      method = "kish",
      min_cell_n = 0L
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("a polychoric abort leaves the SRS-fallback warning armed", {
  df_o <- df
  df_o$ord1 <- factor(
    cut(df_o$y1, breaks = 5, labels = FALSE, include.lowest = TRUE),
    ordered = TRUE
  )
  df_o$ord2 <- factor(
    cut(df_o$y2, breaks = 5, labels = FALSE, include.lowest = TRUE),
    ordered = TRUE
  )
  d_o <- as_survey_nonprob(df_o, weights = wt)
  local_nonprob_srs_armed()
  expect_no_warning(
    expect_error(
      get_corr(d_o, x = c(ord1, ord2), method = "polychoric"),
      class = "surveycore_error_polychoric_design_unsupported"
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  r <- expect_warning_count(
    get_means(d_o, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("a one-term Wald get_anova() leaves the SRS-fallback warning armed", {
  local_nonprob_srs_armed()
  fit1 <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_anova(fit1, method = "Wald"),
    "surveycore_warning_nonprob_inference",
    1L
  )
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("the test run starts with the SRS-fallback warning marked as raised", {
  # No arm in this block, on purpose. The setup file and the restore at the
  # end of every armed block leave the warning marked as raised. This block
  # fails when it runs on its own outside a test runner.
  expect_no_warning(
    get_means(d_np, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("local_nonprob_srs_armed() restores the raised state when its frame exits", {
  # No block-level arm, on purpose. The block tests that the helper's restore
  # puts back "raised".
  arm_and_leave <- function() {
    local_nonprob_srs_armed()
    invisible(NULL)
  }
  arm_and_leave()
  expect_no_warning(
    get_means(d_np, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("local_nonprob_srs_armed() restores an armed state when its frame exits", {
  local_nonprob_srs_armed()
  # A helper that always restored "raised" would give 0 here.
  arm_and_leave <- function() {
    local_nonprob_srs_armed()
    invisible(NULL)
  }
  arm_and_leave()
  r <- expect_warning_count(
    get_means(d_np, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_means() raises the SRS-fallback warning once on an empty domain", {
  d_empty <- .testhelper_mark_domain(d_np, rep(FALSE, nrow(df)))
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_empty, y1, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("a first copy stopped by options(warn = 2) keeps the session copy used", {
  local_nonprob_srs_armed()
  # options(warn = 2) turns the copy into a plain simpleError: the warning's
  # class does not carry over, so the error is matched by its message.
  expect_error(
    withr::with_options(
      list(warn = 2),
      get_means(d_np, y1, min_cell_n = 0L)
    ),
    regexp = "object has no bootstrap replicate weights",
    fixed = TRUE
  )
  expect_no_warning(
    get_means(d_np, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

# ---- No copy on other designs ------------------------------------------------

test_that("no analysis function raises the SRS-fallback warning on a replicate-weighted nonprob design", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d_np_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_totals(d_np_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_freqs(d_np_rep, f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_corr(d_np_rep, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_ratios(d_np_rep, y3, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_quantiles(d_np_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_variance(d_np_rep, c(y1, y2), group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_covariance(d_np_rep, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    survey_glm(d_np_rep, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_diffs(d_np_rep, y1, treats = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_t_test(d_np_rep, y1, by = f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_pairwise(d_np_rep, y1, by = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_effective_n(
      d_np_rep,
      y1,
      group = grp,
      method = "deff",
      min_cell_n = 0L
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  # get_anova(d_np_rep, y1 ~ y2 + grp) is left out: it stops in
  # stats::uniroot() ("f() values at end points not of opposite sign"),
  # because each replicate column is a fixed multiple of wt, so the replicate
  # SEs are near zero.
})

test_that("no analysis function raises the SRS-fallback warning on a Taylor design", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d_tay, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_totals(d_tay, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_freqs(d_tay, f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_corr(d_tay, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_ratios(d_tay, y3, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_quantiles(d_tay, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_variance(d_tay, c(y1, y2), group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_covariance(d_tay, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    survey_glm(d_tay, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_diffs(d_tay, y1, treats = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_t_test(d_tay, y1, by = f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_pairwise(d_tay, y1, by = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_effective_n(d_tay, y1, group = grp, method = "deff", min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_anova(d_tay, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("no analysis function raises the SRS-fallback warning on a replicate design", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_totals(d_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_freqs(d_rep, f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_corr(d_rep, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_ratios(d_rep, y3, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_quantiles(d_rep, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_variance(d_rep, c(y1, y2), group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_covariance(d_rep, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    survey_glm(d_rep, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_diffs(d_rep, y1, treats = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_t_test(d_rep, y1, by = f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_pairwise(d_rep, y1, by = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_effective_n(d_rep, y1, group = grp, method = "deff", min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_anova(d_rep, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("no analysis function raises the SRS-fallback warning on a two-phase design", {
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d_tph, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_totals(d_tph, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_freqs(d_tph, f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_corr(d_tph, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_ratios(d_tph, y3, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_quantiles(d_tph, y1, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_variance(d_tph, c(y1, y2), group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_covariance(d_tph, c(y1, y2, y3), min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    survey_glm(d_tph, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_diffs(d_tph, y1, treats = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_t_test(d_tph, y1, by = f2, group = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_pairwise(d_tph, y1, by = grp, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_effective_n(d_tph, y1, group = grp, method = "deff", min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_anova(d_tph, y1 ~ y2 + grp),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

# ---- Text and order ----------------------------------------------------------

test_that("the SRS-fallback warning text has three bullets", {
  local_nonprob_srs_armed()
  expect_snapshot(r <- get_means(d_np, y1, group = grp, min_cell_n = 0L))
})

test_that("the SRS-fallback warning comes before the small-cell warning", {
  local_nonprob_srs_armed()
  expect_snapshot(r <- get_means(d_np, y1, group = grp, min_cell_n = 10000L))
})

test_that("the inference warning comes before the SRS-fallback warning on a fit", {
  local_nonprob_srs_armed()
  fit <- expect_warning_count(
    survey_glm(d_np, y1 ~ y2 + grp),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
  local_nonprob_srs_armed()
  expect_snapshot(r <- get_anova(fit))
})

# ---- Edge cases --------------------------------------------------------------

test_that("get_means() raises the SRS-fallback warning once on an all-NA outcome", {
  df_na <- df
  df_na$y_na <- NA_real_
  d_na <- as_survey_nonprob(df_na, weights = wt)
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_na, y_na, min_cell_n = 0L),
    "surveycore_warning_nonprob_srs_fallback",
    1L
  )
})

test_that("get_means() with min_cell_n above every cell raises one SRS-fallback and one small-cell warning", {
  local_nonprob_srs_armed()
  r <- expect_warning_count(
    get_means(d_np, y1, group = grp, min_cell_n = 10000L),
    c(
      "surveycore_warning_nonprob_srs_fallback",
      "surveycore_warning_small_cell"
    ),
    2L
  )
})
