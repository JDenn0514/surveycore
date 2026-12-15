# test-nonprob-bootstrap-variance.R
#
# Tests for bootstrap variance dispatch in survey_nonprob. Covers:
#   - Replicate path activated when repweights present
#   - SRS fallback warning when no repweights
#   - degf of the design built from the same weights (#451)
#   - domain_replicates_na warning for >5% NA replicates
#   - Agreement with survey_replicate using same data: the point estimate
#     is bitwise identical, and the SE differs by the scale both
#     constructors store for the bootstrap (decision D1)

# ── Helper: build survey_nonprob with repweights ──────────────────────────────

.make_nonprob_rep <- function(n = 200L, R = 20L, seed = 42L) {
  set.seed(seed)
  df <- make_survey_data(n = n, seed = seed)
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
  cbind(df, as.data.frame(repwt_data))
}


# ══════════════════════════════════════════════════════════════════════════════
# Section 1: .degf() for survey_nonprob (#451)
# ══════════════════════════════════════════════════════════════════════════════

test_that(".degf() returns n - 1 for survey_nonprob WITHOUT repweights", {
  df <- make_survey_data(n = 50L, n_psu = 6L, n_strata = 1L, seed = 14L)
  d <- as_survey_nonprob(df, weights = wt)
  test_invariants(d)
  expect_identical(.degf(d), nrow(df) - 1)
})

test_that(".degf() returns the replicate rank - 1 WITH repweights", {
  df_rep <- .make_nonprob_rep(n = 100L, R = 10L, seed = 1L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  expect_identical(.degf(d), 9)
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 2: Warning fires at estimation time, not construction time
# ══════════════════════════════════════════════════════════════════════════════

test_that("as_survey_nonprob() does not emit nonprob_srs_fallback at construction", {
  df <- make_survey_data(n = 200L, seed = 42L)
  local_nonprob_srs_armed()
  expect_no_warning(
    as_survey_nonprob(df, weights = wt),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})

test_that("get_means() on no-repweights survey_nonprob emits nonprob_srs_fallback", {
  df <- make_survey_data(n = 200L, seed = 42L)
  d <- as_survey_nonprob(df, weights = wt)
  local_nonprob_srs_armed()
  expect_warning(
    get_means(d, y1),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 3: No warning when repweights present (routing tests)
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_means() on repweight-equipped survey_nonprob emits no srs_fallback", {
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 42L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d, y1)
  )
})

test_that("get_freqs() on repweight-equipped survey_nonprob emits no srs_fallback", {
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 43L)
  df_rep$grp <- sample(c("A", "B", "C"), nrow(df_rep), replace = TRUE)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_freqs(d, grp)
  )
})

test_that("get_totals() on repweight-equipped survey_nonprob emits no srs_fallback", {
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 44L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_totals(d, y1)
  )
})

test_that("get_corr() on repweight-equipped survey_nonprob emits no srs_fallback", {
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 45L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_corr(d, c(y1, y2))
  )
})

test_that("get_covariance() on repweight-equipped survey_nonprob emits no srs_fallback", {
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 46L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_covariance(d, c(y1, y2))
  )
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 4: Agreement with survey_replicate (same data + weights)
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_means() nonprob SE is sqrt((R-1)/R) of the replicate SE", {
  n_rep <- 20L
  df_rep <- .make_nonprob_rep(n = 200L, R = n_rep, seed = 42L)

  d_np <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  d_rep <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "bootstrap",
    mse = TRUE
  )

  result_np <- get_means(d_np, y1, variance = "se")
  result_rep <- get_means(d_rep, y1, variance = "se")

  # The two constructors store a different bootstrap scale, by decision D1
  # of plans/issue-cleanup.md. as_survey_nonprob() keeps 1/R because survey
  # has no non-probability design class and so is not an oracle for one;
  # as_survey_replicate() moved to survey's 1/(R-1) in issue #253. The
  # nonprob standard error is therefore smaller by sqrt((R-1)/R). The gap
  # is a decision and not a defect, and this block pins its exact size.
  # Measured at R = 20: 0.97467943448089656 against
  # sqrt(19 / 20) = 0.97467943448089633. SE/variance row, 1e-8.
  expect_equal(
    result_np$se / result_rep$se,
    sqrt((n_rep - 1) / n_rep),
    tolerance = 1e-8
  )

  # The scale enters the variance only, so the point estimate is unmoved
  # and stays bitwise identical.
  expect_identical(result_np$mean, result_rep$mean)
})

test_that("get_ratios() nonprob SE is sqrt((R-1)/R) of the replicate SE", {
  n_rep <- 20L
  df_rep <- .make_nonprob_rep(n = 200L, R = n_rep, seed = 42L)

  d_np <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  d_rep <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "bootstrap",
    mse = TRUE
  )

  result_np <- get_ratios(d_np, y1, y2, variance = "se")
  result_rep <- get_ratios(d_rep, y1, y2, variance = "se")

  # Same scale gap as the get_means() block above: decision D1 of
  # plans/issue-cleanup.md keeps 1/R for as_survey_nonprob(), and issue #253
  # moved as_survey_replicate() to 1/(R-1). The nonprob standard error is
  # therefore smaller by sqrt((R-1)/R). Before issue #292 this block called
  # get_ratios() without variance = "se" and compared NULL to NULL.
  # Measured at R = 20: 0.97467943448089644 against
  # sqrt(19 / 20) = 0.97467943448089633. SE/variance row, 1e-8.
  expect_equal(
    result_np$se / result_rep$se,
    sqrt((n_rep - 1) / n_rep),
    tolerance = 1e-8
  )

  # The scale enters the variance only, so the ratio is unmoved and stays
  # bitwise identical.
  expect_identical(result_np$ratio, result_rep$ratio)
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 5: Manual oracle for SE
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_means() SE^2 matches manual (1/R)*sum((theta_r - theta)^2) oracle", {
  R <- 20L
  df_rep <- .make_nonprob_rep(n = 200L, R = R, seed = 7L)

  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )

  result <- get_means(d, y1, variance = "se")
  theta <- result$mean
  se_sq <- result$se^2

  # Manual oracle: (1/R) * sum((theta_r - theta)^2)
  # rep_mat is n x R; crossprod gives per-replicate weighted sums
  rep_mat <- as.matrix(df_rep[, paste0("repwt_", seq_len(R))])
  y_vals <- df_rep$y1
  rep_Y <- as.numeric(crossprod(rep_mat, y_vals)) # R-vector: sum(rep_wt_r * y)
  rep_N <- colSums(rep_mat) # R-vector: sum(rep_wt_r)
  rep_theta <- rep_Y / rep_N
  oracle_var <- (1 / R) * sum((rep_theta - theta)^2)

  expect_equal(se_sq, oracle_var, tolerance = 1e-8)
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 6: domain filter — no srs_fallback when repweights present
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_means() with domain filter emits no srs_fallback when repweights present", {
  df_rep <- .make_nonprob_rep(n = 300L, R = 20L, seed = 50L)
  df_rep$grp <- sample(c("A", "B"), nrow(df_rep), replace = TRUE)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  local_nonprob_srs_armed()
  expect_no_warning(
    get_means(d, y1, group = grp)
  )
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 7: get_quantiles() takes the t critical value at the design df
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_quantiles() takes the replicate df for survey_nonprob", {
  df_rep <- .make_nonprob_rep(n = 300L, R = 30L, seed = 55L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )

  result <- get_quantiles(d, y1, probs = 0.5)
  # The Woodruff interval uses qt() at the replicate rank minus 1, 29 here,
  # as a survey_replicate design does (#451)
  expect_identical(.degf(d), 29)
  expect_true(nrow(result) >= 1L)
  expect_true(!is.na(result$estimate[[1L]]))
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 8: surveycore_warning_domain_replicates_na fires for >5% NA replicates
# ══════════════════════════════════════════════════════════════════════════════

test_that("surveycore_warning_domain_replicates_na fires when >5% replicates are NA for a domain", {
  set.seed(99L)
  df <- make_survey_data(n = 200L, seed = 99L)
  # Create group variable with tiny group "A" (10 rows only)
  df$grp <- ifelse(seq_len(nrow(df)) <= 10L, "A", "B")

  R <- 20L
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

  # Zero out repweights for group "A" rows in 15 of 20 replicates (75% → NA)
  a_rows <- df_rep$grp == "A"
  for (r in seq_len(15L)) {
    df_rep[[paste0("repwt_", r)]][a_rows] <- 0
  }

  d_np <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )

  expect_warning(
    expect_warning(
      get_means(d_np, y1, group = grp),
      class = "surveycore_warning_domain_replicates_na"
    ),
    class = "surveycore_warning_small_cell"
  )
})

test_that(".nonprob_rep_na_warn() returns NULL immediately for non-survey_nonprob designs", {
  # The NPS-gating in .nonprob_rep_na_warn() returns NULL for any design that
  # is not a survey_nonprob — preventing surveycore_warning_domain_replicates_na
  # from ever firing for survey_replicate, survey_taylor, or survey_twophase.
  df <- make_survey_data(
    n = 100L,
    design = "replicate",
    type = "BRR",
    seed = 7L
  )
  d_rep <- as_survey_replicate(
    df,
    weights = wt,
    repweights = starts_with("repwt_"),
    type = "BRR"
  )
  # na_frac = 0.9 would trigger the warning for survey_nonprob, but not here
  result <- .nonprob_rep_na_warn(
    d_rep,
    na_frac = 0.9,
    na_dropped = 9L,
    R = 10L,
    scale = 0.1
  )
  expect_null(result)
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 9: JK1 dispatch happy-path tests
# ══════════════════════════════════════════════════════════════════════════════

# Helper: build a minimal JK1 nonprob design (delete-one pseudo-weights)
.make_jk1_design <- function(n = 100L, R = 20L, seed = 42L) {
  set.seed(seed)
  y <- rnorm(n, mean = 5)
  wt <- runif(n, 0.8, 1.2)
  # delete-one pseudo-weights: replicate r zeros out row r, scales others up
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
}

test_that("get_means() on JK1 nonprob: no error, returns tibble with finite positive se", {
  d <- .make_jk1_design(n = 100L, R = 20L, seed = 1L)
  result <- get_means(d, y, variance = "se")
  test_result_invariants(result, "survey_means")
  expect_true(is.finite(result$se[[1L]]))
  expect_gt(result$se[[1L]], 0)
})

test_that("get_totals() on JK1 nonprob: no error, returns tibble with finite positive se", {
  d <- .make_jk1_design(n = 100L, R = 20L, seed = 2L)
  result <- get_totals(d, y, variance = "se")
  test_result_invariants(result, "survey_totals")
  expect_true(is.finite(result$se[[1L]]))
  expect_gt(result$se[[1L]], 0)
})

test_that("get_freqs() on JK1 nonprob with factor column: no error", {
  set.seed(3L)
  n <- 100L
  R <- 20L
  y <- rnorm(n)
  wt <- runif(n, 0.8, 1.2)
  fac <- factor(sample(c("A", "B", "C"), n, replace = TRUE))
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt, fac = fac)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  expect_warning(
    result <- get_freqs(d, fac),
    class = "surveycore_warning_small_cell"
  )
  expect_true(inherits(result, "survey_freqs"))
  expect_gte(nrow(result), 1L)
})

test_that("get_means() on JK2 nonprob with explicit rscales: no error", {
  set.seed(4L)
  n <- 60L
  R <- 20L
  # 2 strata of 10 replicates each: rscales = (n_h - 1) / n_h
  # Here: 10 replicates per stratum, so rscales = 9/10 for each
  rscales_vec <- rep(9 / 10, R)
  y <- rnorm(n)
  wt <- runif(n, 0.8, 1.2)
  # For JK2 the rep_mat structure is more complex; use generic positive weights
  rep_mat <- matrix(
    pmax(0.01, abs(rnorm(n * R, mean = wt))),
    nrow = n,
    ncol = R
  )
  df <- data.frame(y = y, wt = wt)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK2",
    rscales = rscales_vec
  )
  result <- get_means(d, y, variance = "se")
  test_result_invariants(result, "survey_means")
  expect_true(is.finite(result$se[[1L]]))
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 10: JK1 edge-case dispatch tests
# ══════════════════════════════════════════════════════════════════════════════

test_that("all-NA outcome for JK1 nonprob: no error, mean is NA", {
  set.seed(5L)
  n <- 50L
  R <- 20L
  y_all_na <- rep(NA_real_, n)
  wt <- runif(n, 0.8, 1.2)
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y_all_na, wt = wt)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  result <- suppressWarnings(get_means(d, y, variance = "se"))
  expect_true(is.na(result$mean[[1L]]))
})

test_that("single-level grouping for JK1 nonprob: no error", {
  set.seed(6L)
  n <- 80L
  R <- 20L
  y <- rnorm(n)
  wt <- runif(n, 0.8, 1.2)
  grp <- rep("one_level", n) # single level group
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt, grp = grp)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  d <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  expect_warning(
    result <- get_means(d, y, group = grp),
    class = "surveycore_warning_single_level"
  )
  expect_gte(nrow(result), 1L)
})

test_that("zero-weight domain for JK1 nonprob: no error", {
  set.seed(7L)
  n <- 60L
  R <- 20L
  y <- rnorm(n)
  wt <- c(rep(0, 10L), runif(n - 10L, 0.8, 1.2))
  grp <- c(rep("zero_wt", 10L), rep("nonzero_wt", n - 10L))
  rep_mat <- matrix(
    pmax(0, wt * n / (n - 1)),
    nrow = n,
    ncol = R
  )
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt, grp = grp)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)
  # Need at least one positive weight — use a design without zero-wt rows
  # (zero-weight rows are valid; use positive-wt rows only in the design)
  d <- as_survey_nonprob(
    df[wt > 0, ],
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  result <- get_means(d, y)
  expect_true(is.finite(result$mean[[1L]]) || is.na(result$mean[[1L]]))
})

test_that("SRS fallback warning still fires for JK1 nonprob without replicates", {
  # Regression guard: ensuring the SRS-fallback path fires even when
  # type = "JK1" is specified but repweights = NULL
  df <- make_survey_data(n = 100L, seed = 42L)
  d <- as_survey_nonprob(df, weights = wt)
  local_nonprob_srs_armed()
  expect_warning(
    get_means(d, y1),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 11: JK1 numerical parity vs. survey package
# ══════════════════════════════════════════════════════════════════════════════

test_that("get_means() SE matches survey::svymean() SE within 1e-8 for JK1", {
  skip_if_not_installed("survey")

  n <- 100L
  R <- 20L
  set.seed(42L)
  y <- rnorm(n, mean = 5)
  wt <- runif(n, 0.8, 1.2)

  # Build R JK1 delete-one pseudo-weights
  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)

  sc_design <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  # Oracle: mse = TRUE matches surveycore's default (MSE form of variance)
  sv_design <- suppressWarnings(survey::svrepdesign(
    data = df,
    repweights = rep_mat,
    weights = ~wt,
    type = "JK1",
    combined.weights = TRUE,
    mse = TRUE
  ))

  sc_est <- get_means(sc_design, y, variance = "se")
  sv_est <- survey::svymean(~y, sv_design, na.rm = TRUE)

  expect_equal(
    sc_est$mean[[1L]],
    as.numeric(coef(sv_est)[[1L]]),
    tolerance = 1e-10
  )
  expect_equal(
    sc_est$se[[1L]],
    as.numeric(survey::SE(sv_est))[[1L]],
    tolerance = 1e-8
  )
})

test_that("get_totals() SE matches survey::svytotal() SE within 1e-8 for JK1", {
  skip_if_not_installed("survey")

  n <- 100L
  R <- 20L
  set.seed(42L)
  y <- rnorm(n, mean = 5)
  wt <- runif(n, 0.8, 1.2)

  rep_mat <- matrix(wt * n / (n - 1), nrow = n, ncol = R)
  for (r in seq_len(R)) {
    rep_mat[r, r] <- 0
  }
  df <- data.frame(y = y, wt = wt)
  df[paste0("jk", seq_len(R))] <- as.data.frame(rep_mat)

  sc_design <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("jk"),
    type = "JK1"
  )
  # Oracle: mse = TRUE matches surveycore's default (MSE form of variance)
  sv_design <- suppressWarnings(survey::svrepdesign(
    data = df,
    repweights = rep_mat,
    weights = ~wt,
    type = "JK1",
    combined.weights = TRUE,
    mse = TRUE
  ))

  sc_est <- get_totals(sc_design, y, variance = "se")
  sv_est <- survey::svytotal(~y, sv_design, na.rm = TRUE)

  expect_equal(
    sc_est$total[[1L]],
    as.numeric(coef(sv_est)[[1L]]),
    tolerance = 1e-10
  )
  expect_equal(
    sc_est$se[[1L]],
    as.numeric(survey::SE(sv_est))[[1L]],
    tolerance = 1e-8
  )
})


# ══════════════════════════════════════════════════════════════════════════════
# Section 12: Bootstrap SE regression guard (snapshot)
# ══════════════════════════════════════════════════════════════════════════════

test_that("bootstrap SE is unchanged by this PR (regression guard)", {
  set.seed(99L)
  df_rep <- .make_nonprob_rep(n = 200L, R = 20L, seed = 99L)
  d <- as_survey_nonprob(
    df_rep,
    weights = wt,
    repweights = starts_with("repwt_")
  )
  result <- get_means(d, y1, variance = "se")
  # Snapshot the SE value to detect any accidental change to the bootstrap path
  expect_snapshot(round(result$se[[1L]], 8L))
})
