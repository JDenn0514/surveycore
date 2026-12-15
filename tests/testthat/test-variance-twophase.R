# test-variance-twophase.R
# Tests for the two-phase variance engine: .twophasevar() and associated helpers.

skip_on_cran()

# ── Section 1: method = "full" with a bare phase 2 ───────────────────────────
#
# Until issue #527, method = "full" refused a phase 2 with no ids2, strata2 or
# probs2 (surveycore_error_full_requires_phase2). survey::twophase() reads
# that phase 2 as a simple random sample of the phase 1 rows and computes it.
# Phase 1 here is clustered with one stratum and an fpc, so the full method
# raises no no-fpc warning, and survey's stratum count defect (PR #332) cannot
# reach it.

test_that("full method with a bare phase 2 matches survey [oracle]", {
  skip_if_not_installed("survey")
  df <- make_survey_data(
    design = "twophase",
    n = 300L,
    n_psu = 30L,
    n_strata = 3L,
    seed = 527L
  )
  df$fpc_psu <- 200
  df$n1 <- nrow(df)
  df$p1 <- 1 / df$wt
  ph1 <- as_survey(df, ids = psu, weights = wt, fpc = fpc_psu)

  for (with_fpc2 in c(FALSE, TRUE)) {
    d_sc <- if (with_fpc2) {
      as_survey_twophase(ph1, fpc2 = n1, subset = subset, method = "full")
    } else {
      as_survey_twophase(ph1, subset = subset, method = "full")
    }
    d_sv <- survey::twophase(
      id = list(~psu, ~1),
      probs = list(~p1, NULL),
      fpc = list(~fpc_psu, if (with_fpc2) ~n1 else NULL),
      subset = ~subset,
      data = df,
      method = "full"
    )
    label <- if (with_fpc2) "fpc2" else "no fpc2"

    sc_m <- get_means(d_sc, y1, variance = c("se", "ci"))
    sv_m <- survey::svymean(~y1, d_sv)
    expect_equal(sc_m$mean, coef(sv_m)[["y1"]], tolerance = 1e-10)
    expect_equal(
      sc_m$se,
      as.numeric(survey::SE(sv_m)),
      tolerance = 1e-8,
      label = paste(label, "mean SE")
    )
    expect_equal(sc_m$ci_low, confint(sv_m)[1], tolerance = 1e-6)
    expect_equal(sc_m$ci_high, confint(sv_m)[2], tolerance = 1e-6)

    sc_t <- get_totals(d_sc, y1, variance = c("se", "ci"))
    sv_t <- survey::svytotal(~y1, d_sv)
    expect_equal(sc_t$total, coef(sv_t)[["y1"]], tolerance = 1e-10)
    expect_equal(
      sc_t$se,
      as.numeric(survey::SE(sv_t)),
      tolerance = 1e-8,
      label = paste(label, "total SE")
    )
    expect_equal(sc_t$ci_low, confint(sv_t)[1], tolerance = 1e-6)
    expect_equal(sc_t$ci_high, confint(sv_t)[2], tolerance = 1e-6)
  }
})

# ── Section 2: Oracle — survival::pbc ─────────────────────────────────────────
#
# The "full" blocks in Sections 2 and 3 compare against survey::twophase(
# method = "full"), the twophase2 design, and the "approx" blocks against
# method = "approx". Phase 1 is the whole cohort with no weights, which both
# packages read as an iid sample. Until issue #329 the "full" blocks built
# survey's "approx" object, so they passed only while surveycore's "full"
# computed the approx variance.

test_that("get_means() full method matches survey::svymean on pbc [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))
  pbc_ph1$pi2 <- mean(pbc_ph1$in_ph2)

  expect_warning(
    ph1_sc <- as_survey(pbc_ph1, ids = row_id),
    class = "surveycore_warning_srs_no_weights"
  )
  d_sc <- as_survey_twophase(
    ph1_sc,
    probs2 = pi2,
    subset = in_ph2,
    method = "full"
  )

  d_sv <- survey::twophase(
    id = list(~row_id, ~row_id),
    probs = list(NULL, ~pi2),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "full"
  )

  sc_est <- get_means(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svymean(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$mean, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_means() approx method matches survey::svymean on pbc [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$wt <- 1
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))

  ph1_sc <- as_survey(pbc_ph1, ids = row_id, weights = wt)
  d_sc <- as_survey_twophase(ph1_sc, subset = in_ph2, method = "approx")

  d_sv <- survey::twophase(
    id = list(~1, ~1),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_means(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svymean(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$mean, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_totals() full method matches survey::svytotal on pbc [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))
  pbc_ph1$pi2 <- mean(pbc_ph1$in_ph2)

  expect_warning(
    ph1_sc <- as_survey(pbc_ph1, ids = row_id),
    class = "surveycore_warning_srs_no_weights"
  )
  d_sc <- as_survey_twophase(
    ph1_sc,
    probs2 = pi2,
    subset = in_ph2,
    method = "full"
  )

  d_sv <- survey::twophase(
    id = list(~row_id, ~row_id),
    probs = list(NULL, ~pi2),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "full"
  )

  sc_est <- get_totals(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$total, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_totals() approx method matches survey::svytotal on pbc [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$wt <- 1
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))

  ph1_sc <- as_survey(pbc_ph1, ids = row_id, weights = wt)
  d_sc <- as_survey_twophase(ph1_sc, subset = in_ph2, method = "approx")

  d_sv <- survey::twophase(
    id = list(~1, ~1),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_totals(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$total, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

# ── Section 3: Oracle — survival::nwtco ───────────────────────────────────────

test_that("get_means() full method matches survey::svymean on nwtco [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("nwtco", package = "survival", envir = environment())
  nwtco$in_ph2 <- nwtco$rel == 1 | nwtco$in.subcohort == 1

  expect_warning(
    ph1_sc <- as_survey(nwtco, ids = seqno),
    class = "surveycore_warning_srs_no_weights"
  )
  d_sc <- as_survey_twophase(
    ph1_sc,
    strata2 = rel,
    subset = in_ph2,
    method = "full"
  )

  d_sv <- survey::twophase(
    id = list(~seqno, ~seqno),
    strata = list(NULL, ~rel),
    data = nwtco,
    subset = ~in_ph2,
    method = "full"
  )

  sc_est <- get_means(d_sc, edrel, variance = c("se", "ci"))
  sv_est <- survey::svymean(~edrel, d_sv, na.rm = TRUE)

  expect_equal(sc_est$mean, coef(sv_est)[["edrel"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_means() approx method matches survey::svymean on nwtco [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("nwtco", package = "survival", envir = environment())
  nwtco$in_ph2 <- nwtco$rel == 1 | nwtco$in.subcohort == 1
  nwtco$wt <- 1

  ph1_sc <- as_survey(nwtco, ids = seqno, weights = wt)
  d_sc <- as_survey_twophase(
    ph1_sc,
    strata2 = rel,
    subset = in_ph2,
    method = "approx"
  )

  d_sv <- survey::twophase(
    id = list(~seqno, ~seqno),
    strata = list(NULL, ~rel),
    data = nwtco,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_means(d_sc, edrel, variance = c("se", "ci"))
  sv_est <- survey::svymean(~edrel, d_sv, na.rm = TRUE)

  expect_equal(sc_est$mean, coef(sv_est)[["edrel"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_totals() full method matches survey::svytotal on nwtco [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("nwtco", package = "survival", envir = environment())
  nwtco$in_ph2 <- nwtco$rel == 1 | nwtco$in.subcohort == 1

  expect_warning(
    ph1_sc <- as_survey(nwtco, ids = seqno),
    class = "surveycore_warning_srs_no_weights"
  )
  d_sc <- as_survey_twophase(
    ph1_sc,
    strata2 = rel,
    subset = in_ph2,
    method = "full"
  )

  d_sv <- survey::twophase(
    id = list(~seqno, ~seqno),
    strata = list(NULL, ~rel),
    data = nwtco,
    subset = ~in_ph2,
    method = "full"
  )

  sc_est <- get_totals(d_sc, edrel, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~edrel, d_sv, na.rm = TRUE)

  expect_equal(sc_est$total, coef(sv_est)[["edrel"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_totals() approx method matches survey::svytotal on nwtco [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("nwtco", package = "survival", envir = environment())
  nwtco$in_ph2 <- nwtco$rel == 1 | nwtco$in.subcohort == 1
  nwtco$wt <- 1

  ph1_sc <- as_survey(nwtco, ids = seqno, weights = wt)
  d_sc <- as_survey_twophase(
    ph1_sc,
    strata2 = rel,
    subset = in_ph2,
    method = "approx"
  )

  d_sv <- survey::twophase(
    id = list(~seqno, ~seqno),
    strata = list(NULL, ~rel),
    data = nwtco,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_totals(d_sc, edrel, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~edrel, d_sv, na.rm = TRUE)

  expect_equal(sc_est$total, coef(sv_est)[["edrel"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

# ── Section 4: Additional design variants ─────────────────────────────────────

test_that("get_corr() works for survey_twophase design", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "twophase",
    seed = 70
  )
  phase1 <- as_survey(
    d,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(
    phase1,
    subset = subset,
    ids2 = psu,
    strata2 = strata
  )

  expect_warning(
    result <- get_corr(sc, x = c(y1, y2), variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  test_result_invariants(result, "survey_corr")
  expect_true(is.finite(result$r[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_corr() twophase with small domain returns NA r", {
  d <- make_survey_data(
    n = 80,
    n_psu = 10,
    n_strata = 2,
    design = "twophase",
    seed = 71
  )
  phase1 <- as_survey(
    d,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(
    phase1,
    subset = subset,
    ids2 = psu,
    strata2 = strata
  )
  # Keep only 1 phase-2 row in domain via domain column
  ph2_rows <- which(d$subset)
  sc@data[[surveycore::SURVEYCORE_DOMAIN_COL]] <-
    seq_len(nrow(d)) == ph2_rows[[1L]]

  expect_warning(
    result <- get_corr(sc, x = c(y1, y2), variance = "se"),
    class = "surveycore_warning_small_cell"
  )
  expect_true(is.na(result$r[[1L]]))
})

test_that("twophase design with nested phase1 PSUs covers nest branch in .twophasevar()", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "twophase",
    seed = 72
  )
  phase1 <- as_survey(
    d,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(
    phase1,
    subset = subset,
    ids2 = psu,
    strata2 = strata
  )

  result <- get_means(sc, y1, variance = "se")
  expect_true(is.finite(result$mean[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_totals() returns finite values for survey_twophase", {
  d <- make_survey_data(
    n = 80,
    n_psu = 10,
    n_strata = 2,
    design = "twophase",
    seed = 73
  )
  phase1 <- as_survey(
    d,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(
    phase1,
    subset = subset,
    ids2 = psu,
    strata2 = strata
  )

  result <- get_totals(sc, y1, variance = "se")
  expect_true(is.finite(result$total[[1L]]))
  expect_gte(result$se[[1L]], 0)
})

test_that("get_means() twophase with method='simple' returns finite estimates", {
  d <- make_survey_data(
    n = 100,
    n_psu = 10,
    n_strata = 2,
    design = "twophase",
    seed = 901
  )
  phase1 <- as_survey(
    d,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(phase1, subset = subset, method = "simple")
  result <- get_means(sc, y1, variance = "se")
  test_result_invariants(result, "survey_means")
  expect_true(is.finite(result$mean[[1L]]))
})

# ── Section 5: SRS phase-1 designs ──────────────────────────────────────────

test_that("two-phase with SRS phase-1 matches survey [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  # Use the pbc dataset: SRS phase-1 (no clusters, no strata)
  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$wt <- 1

  ph1_sc <- as_survey(pbc_ph1, weights = wt)
  d_sc <- as_survey_twophase(ph1_sc, subset = in_ph2, method = "approx")

  d_sv <- survey::twophase(
    id = list(~1, ~1),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_means(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svymean(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$mean, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("two-phase with SRS phase-1 get_totals matches survey [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")

  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$wt <- 1

  ph1_sc <- as_survey(pbc_ph1, weights = wt)
  d_sc <- as_survey_twophase(ph1_sc, subset = in_ph2, method = "approx")

  d_sv <- survey::twophase(
    id = list(~1, ~1),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "approx"
  )

  sc_est <- get_totals(d_sc, chol, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~chol, d_sv, na.rm = TRUE)

  expect_equal(sc_est$total, coef(sv_est)[["chol"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

# ── Section 6: method = "simple" is method = "approx" (issue #330) ──────────
#
# survey 4.5 documents "simple" and "approx" as the same method and never
# branches on "simple". Both sides are built with method = "simple" from the
# same frame, on a clustered, stratified phase 1.

.twophase_simple_pair <- function() {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  ph1 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  d_sc <- as_survey_twophase(ph1, subset = subset, method = "simple")
  d_sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, NULL),
    weights = list(~wt, NULL),
    data = df,
    subset = ~subset,
    method = "simple"
  )
  list(df = df, ph1 = ph1, sc = d_sc, sv = d_sv)
}

test_that("get_means() simple method matches survey::svymean [oracle]", {
  skip_if_not_installed("survey")
  pair <- .twophase_simple_pair()

  sc_est <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_est <- survey::svymean(~y1, pair$sv)

  expect_equal(sc_est$mean, coef(sv_est)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("get_totals() simple method matches survey::svytotal [oracle]", {
  skip_if_not_installed("survey")
  pair <- .twophase_simple_pair()

  sc_est <- get_totals(pair$sc, y1, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~y1, pair$sv)

  expect_equal(sc_est$total, coef(sv_est)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

test_that("survey_glm() simple method matches survey::svyglm [oracle]", {
  skip_if_not_installed("survey")
  pair <- .twophase_simple_pair()

  fit_sc <- survey_glm(pair$sc, y1 ~ y2)
  fit_sv <- survey::svyglm(y1 ~ y2, pair$sv)

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    sqrt(diag(vcov(fit_sc))),
    sqrt(diag(vcov(fit_sv))),
    tolerance = 1e-8
  )
})

test_that("get_quantiles() simple method matches survey::svyquantile [oracle]", {
  skip_if_not_installed("survey")
  pair <- .twophase_simple_pair()

  sc <- get_quantiles(pair$sc, y1, variance = c("se", "ci"))
  sv <- survey::svyquantile(
    ~y1,
    pair$sv,
    quantiles = c(0.25, 0.5, 0.75),
    ci = TRUE,
    interval.type = "mean"
  )

  expect_equal(sc$estimate, as.numeric(coef(sv)), tolerance = 1e-10)
  expect_equal(sc$se, as.numeric(survey::SE(sv)), tolerance = 1e-8)
  expect_equal(sc$ci_low, as.numeric(confint(sv)[, "l"]), tolerance = 1e-6)
  expect_equal(sc$ci_high, as.numeric(confint(sv)[, "u"]), tolerance = 1e-6)
})

# ── Section 7: Oracle — method = "full" with phase-1 weights (issue #329) ────
#
# Phase 1 is a stratified cluster sample with unequal weights, so the
# phase-1 term of the twophase2 variance is not the identity. survey's
# method = "full" refuses a weights argument, so the same weight column goes
# in as probs = ~I(1 / wt); no number surveycore computed reaches survey.
#
# Two phase-2 designs: strata2 subsamples rows within the phase-1 strata, and
# ids2 subsamples whole phase-1 clusters, three per stratum. Under ids2 the
# phase-2 probability is the cluster fraction, which the row fraction
# surveycore used before #329 got wrong for totals.
#
# Phase 1 carries an fpc on both sides, so the phase-1 term is
# without-replacement: pairs of clusters in one stratum get the off-diagonal
# -(1 - p) / (n_h - 1). Every stratum keeps five clusters, so survey's
# misread n_h (see the pairwise block below) reads the right count and survey
# is a valid oracle. Without an fpc, surveycore warns (issue #340); the one
# block that pins parity for that design is further down.

full_oracle_data <- function() {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  clusters <- unique(df[c("strata", "psu")])
  set.seed(3L)
  kept <- unlist(lapply(split(clusters$psu, clusters$strata), sample, 3L))
  df$in_clusters <- df$psu %in% kept
  df
}

full_oracle_phase1 <- function(df) {
  as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
}

full_oracle_strata2 <- function() {
  df <- full_oracle_data()
  sc <- as_survey_twophase(
    full_oracle_phase1(df),
    strata2 = strata,
    subset = subset,
    method = "full"
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~strata),
    probs = list(~ I(1 / wt), NULL),
    fpc = list(~fpc, NULL),
    data = df,
    subset = ~subset,
    method = "full"
  )
  list(sc = sc, sv = sv)
}

full_oracle_ids2 <- function() {
  df <- full_oracle_data()
  sc <- as_survey_twophase(
    full_oracle_phase1(df),
    ids2 = psu,
    subset = in_clusters,
    method = "full"
  )
  sv <- survey::twophase(
    id = list(~psu, ~psu),
    strata = list(~strata, NULL),
    probs = list(~ I(1 / wt), NULL),
    fpc = list(~fpc, NULL),
    data = df,
    subset = ~in_clusters,
    method = "full"
  )
  list(sc = sc, sv = sv)
}

# Mark the domain group == "A" on both sides
full_oracle_filter <- function(designs) {
  sc <- designs$sc
  sc@data[[SURVEYCORE_DOMAIN_COL]] <- sc@data$group == "A"
  list(sc = sc, sv = subset(designs$sv, group == "A"))
}

expect_full_mean_oracle <- function(designs) {
  sc_est <- get_means(
    designs$sc,
    y1,
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_est <- survey::svymean(~y1, designs$sv)
  expect_equal(sc_est$mean, coef(sv_est)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
}

expect_full_total_oracle <- function(designs) {
  sc_est <- get_totals(
    designs$sc,
    y1,
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_est <- survey::svytotal(~y1, designs$sv)
  expect_equal(sc_est$total, coef(sv_est)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
}

# On a domain, survey's restricted object carries zero-weight rows, and
# svyglm() reports them once from each of its two summary.glm() calls.
expect_full_glm_oracle <- function(designs, domain = FALSE) {
  sc_fit <- survey_glm(designs$sc, y1 ~ y2)
  if (domain) {
    zero_weight <- "observations with zero weight not used"
    expect_warning(
      expect_warning(
        sv_fit <- survey::svyglm(y1 ~ y2, designs$sv),
        zero_weight
      ),
      zero_weight
    )
  } else {
    sv_fit <- survey::svyglm(y1 ~ y2, designs$sv)
  }
  expect_equal(
    unname(coef(sc_fit)),
    unname(coef(sv_fit)),
    tolerance = 1e-10
  )
  expect_equal(
    unname(sqrt(diag(vcov(sc_fit)))),
    unname(survey::SE(sv_fit)),
    tolerance = 1e-8
  )
}

test_that("get_means() full method with strata2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  designs <- full_oracle_strata2()
  test_invariants(designs$sc)
  expect_full_mean_oracle(designs)
})

test_that("get_means() full method with strata2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_mean_oracle(full_oracle_filter(full_oracle_strata2()))
})

test_that("get_means() full method with ids2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_mean_oracle(full_oracle_ids2())
})

test_that("get_means() full method with ids2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_mean_oracle(full_oracle_filter(full_oracle_ids2()))
})

test_that("get_totals() full method with strata2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(full_oracle_strata2())
})

test_that("get_totals() full method with strata2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(full_oracle_filter(full_oracle_strata2()))
})

test_that("get_totals() full method with ids2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(full_oracle_ids2())
})

test_that("get_totals() full method with ids2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(full_oracle_filter(full_oracle_ids2()))
})

test_that("survey_glm() full method with strata2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_glm_oracle(full_oracle_strata2())
})

test_that("survey_glm() full method with strata2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_glm_oracle(
    full_oracle_filter(full_oracle_strata2()),
    domain = TRUE
  )
})

test_that("survey_glm() full method with ids2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_glm_oracle(full_oracle_ids2())
})

test_that("survey_glm() full method with ids2 on a domain matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  expect_full_glm_oracle(
    full_oracle_filter(full_oracle_ids2()),
    domain = TRUE
  )
})

test_that("get_totals() full method with fpc2 matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  df <- full_oracle_data()
  # `S7::method(length, ...) <-` in R/methods-print.R binds `length` in the
  # namespace. With S7 1.0.0 under `load_all()` that binding is not a
  # function, so pass `base::length` here rather than a bare `length`.
  df$n_stratum <- as.numeric(stats::ave(df$y1, df$strata, FUN = base::length))
  sc <- as_survey_twophase(
    full_oracle_phase1(df),
    strata2 = strata,
    fpc2 = n_stratum,
    subset = subset,
    method = "full"
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~strata),
    probs = list(~ I(1 / wt), NULL),
    fpc = list(~fpc, ~n_stratum),
    data = df,
    subset = ~subset,
    method = "full"
  )
  expect_full_total_oracle(list(sc = sc, sv = sv))
})

# survey 4.5 cannot be the oracle when a phase-1 fpc meets strata holding
# unequal numbers of clusters: survey:::Dcheck_multi_subset() hands
# Dcheck_subset() a row-length sampsize that it indexes by cluster, so n_h is
# read off the wrong rows, and on this design survey's variance of the total
# is negative. The reference is the textbook double-expansion form written
# out pair by pair, (D1 + D2 - D1 o D2)_ij, over the phase-2 rows.
test_that("get_totals() full method with a phase-1 fpc and unequal strata matches the pairwise HT form", {
  df <- full_oracle_data()
  clusters <- unique(df[c("strata", "psu")])
  dropped <- unlist(lapply(
    split(clusters$psu, clusters$strata)[c(1L, 3L, 4L)],
    function(p) p[1:2]
  ))
  df <- df[!df$psu %in% dropped, ]
  ph1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  sc <- as_survey_twophase(
    ph1,
    strata2 = strata,
    subset = subset,
    method = "full"
  )
  sc_est <- get_totals(sc, y1, variance = "se", min_cell_n = 1L)

  ph2 <- df[df$subset, ]
  n1_h <- tapply(df$psu, df$strata, function(p) length(unique(p)))
  n2_h <- table(ph2$strata)
  n_all <- table(df$strata)
  p1 <- 1 / ph2$wt[match(ph2$psu, ph2$psu)]
  p2 <- as.numeric(n2_h[ph2$strata] / n_all[ph2$strata])
  x <- ph2$y1 * ph2$wt / p2
  m <- nrow(ph2)
  v <- 0
  for (i in seq_len(m)) {
    for (j in seq_len(m)) {
      same_stratum <- ph2$strata[i] == ph2$strata[j]
      d1 <- if (ph2$psu[i] == ph2$psu[j]) {
        1 - p1[i]
      } else if (same_stratum) {
        -(1 - p1[i]) / (n1_h[[ph2$strata[i]]] - 1)
      } else {
        0
      }
      d2 <- if (i == j) {
        1 - p2[i]
      } else if (same_stratum) {
        -(1 - p2[i]) / (n2_h[[ph2$strata[i]]] - 1)
      } else {
        0
      }
      v <- v + x[i] * x[j] * (d1 + d2 - d1 * d2)
    }
  }

  expect_equal(sc_est$total, sum(x), tolerance = 1e-10)
  expect_equal(sc_est$se, sqrt(v), tolerance = 1e-8)
})

# The one parity block for a phase 1 with no fpc, the design the issue #340
# warning is about: phase-1 units are Poisson-sampled, with no off-diagonal
# stratum term. Phase 1 is unclustered, so its units are rows, and rows per
# stratum are unequal; with an fpc that would trip survey's misread n_h.
test_that("get_means(), get_totals() and survey_glm() full method with no phase-1 fpc match survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  df <- full_oracle_data()
  ph1 <- as_survey(df, weights = wt, strata = strata)
  expect_warning(
    sc <- as_survey_twophase(
      ph1,
      strata2 = strata,
      subset = subset,
      method = "full"
    ),
    class = "surveycore_warning_twophase_full_no_fpc"
  )
  sv <- survey::twophase(
    id = list(~1, ~1),
    strata = list(~strata, ~strata),
    probs = list(~ I(1 / wt), NULL),
    data = df,
    subset = ~subset,
    method = "full"
  )
  designs <- list(sc = sc, sv = sv)
  expect_full_mean_oracle(designs)
  expect_full_total_oracle(designs)
  expect_full_glm_oracle(designs)
})

# survey::as.fpc() reads an fpc column of values <= 1 as sampling fractions
test_that("get_totals() full method with fpc2 as sampling fractions matches survey twophase2 [oracle]", {
  skip_if_not_installed("survey")
  df <- full_oracle_data()
  df$frac2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = mean))
  sc <- as_survey_twophase(
    full_oracle_phase1(df),
    strata2 = strata,
    fpc2 = frac2,
    subset = subset,
    method = "full"
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~strata),
    probs = list(~ I(1 / wt), NULL),
    fpc = list(~fpc, ~frac2),
    data = df,
    subset = ~subset,
    method = "full"
  )
  expect_full_total_oracle(list(sc = sc, sv = sv))
})

# ── Section 8: Oracle — method = "approx" phase-2 score scale (issue #334) ──
#
# survey::twophase() rescales the phase-2 score by sqrt(pi1) only when some
# phase-1 sampling unit holds more than one phase-2 unit. When ids2 names the
# phase-1 cluster, or phase 1 is unclustered, it uses the score unscaled
# (`samescale`). Both sides take the same weight column as weights =; no
# number surveycore computed reaches survey. The fixture keeps three of five
# clusters per stratum, so no stratum is left with one PSU.
#
# Domains compare against survey's zero-filled form: svytotal() of y1 * A and
# svyratio() of y1 * A over A, on the unfiltered design. survey's subset()
# drops the rows, and onestrat.phase1() pads the missing domain units with a
# phase-2 probability of 1 in place of their own, so under ids2 or an
# unclustered phase 1 its domain SE disagrees with its own zero-filled total.
# surveycore treats a domain as zero influence, which is the zero-filled form.

approx_oracle_ids2 <- function() {
  df <- full_oracle_data()
  sc <- as_survey_twophase(
    as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    ids2 = psu,
    subset = in_clusters,
    method = "approx"
  )
  sv <- survey::twophase(
    id = list(~psu, ~psu),
    strata = list(~strata, NULL),
    weights = list(~wt, NULL),
    data = df,
    subset = ~in_clusters,
    method = "approx"
  )
  list(sc = sc, sv = sv)
}

# Unclustered, stratified phase 1 with unequal weights; strata2 subsamples rows
approx_oracle_unclustered <- function() {
  df <- full_oracle_data()
  sc <- as_survey_twophase(
    as_survey(df, weights = wt, strata = strata),
    strata2 = strata,
    subset = subset,
    method = "approx"
  )
  sv <- survey::twophase(
    id = list(~1, ~1),
    strata = list(~strata, ~strata),
    weights = list(~wt, NULL),
    data = df,
    subset = ~subset,
    method = "approx"
  )
  list(sc = sc, sv = sv)
}

# Mark the domain group == "A" on the surveycore side only; survey keeps the
# unfiltered design and takes the domain as zero-filled variables
approx_oracle_domain <- function(designs) {
  designs$sc@data[[SURVEYCORE_DOMAIN_COL]] <- designs$sc@data$group == "A"
  designs
}

expect_approx_domain_mean_oracle <- function(designs) {
  sc_est <- get_means(
    designs$sc,
    y1,
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_est <- survey::svyratio(
    ~ I(y1 * (group == "A")),
    ~ I(as.numeric(group == "A")),
    designs$sv
  )
  expect_equal(sc_est$mean, as.numeric(coef(sv_est)), tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
}

expect_approx_domain_total_oracle <- function(designs) {
  sc_est <- get_totals(
    designs$sc,
    y1,
    variance = c("se", "ci"),
    min_cell_n = 1L
  )
  sv_est <- survey::svytotal(~ I(y1 * (group == "A")), designs$sv)
  expect_equal(sc_est$total, as.numeric(coef(sv_est)), tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
}

test_that("get_means() approx method with ids2 matches survey::twophase [oracle]", {
  skip_if_not_installed("survey")
  expect_full_mean_oracle(approx_oracle_ids2())
})

test_that("get_means() approx method with ids2 on a domain matches survey's zero-filled ratio [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_domain_mean_oracle(approx_oracle_domain(approx_oracle_ids2()))
})

test_that("get_totals() approx method with ids2 matches survey::twophase [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(approx_oracle_ids2())
})

test_that("get_totals() approx method with ids2 on a domain matches survey's zero-filled total [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_domain_total_oracle(approx_oracle_domain(approx_oracle_ids2()))
})

test_that("survey_glm() approx method with ids2 matches survey::twophase [oracle]", {
  skip_if_not_installed("survey")
  expect_full_glm_oracle(approx_oracle_ids2())
})

# survey has no zero-filled form of a domain GLM, and its subset() SE carries
# the padding above, so only the coefficients are compared on a domain
test_that("survey_glm() approx method with ids2 on a domain matches survey's coefficients", {
  skip_if_not_installed("survey")
  designs <- full_oracle_filter(approx_oracle_ids2())
  sc_fit <- survey_glm(designs$sc, y1 ~ y2)
  sv_fit <- survey::svyglm(y1 ~ y2, designs$sv)
  expect_equal(
    unname(coef(sc_fit)),
    unname(coef(sv_fit)),
    tolerance = 1e-10
  )
})

test_that("get_means() approx method with an unclustered weighted phase 1 matches survey::twophase [oracle]", {
  skip_if_not_installed("survey")
  expect_full_mean_oracle(approx_oracle_unclustered())
})

test_that("get_totals() approx method with an unclustered weighted phase 1 matches survey::twophase [oracle]", {
  skip_if_not_installed("survey")
  expect_full_total_oracle(approx_oracle_unclustered())
})

test_that("get_means() approx method with an unclustered weighted phase 1 on a domain matches survey's zero-filled ratio [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_domain_mean_oracle(
    approx_oracle_domain(approx_oracle_unclustered())
  )
})

test_that("get_totals() approx method with an unclustered weighted phase 1 on a domain matches survey's zero-filled total [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_domain_total_oracle(
    approx_oracle_domain(approx_oracle_unclustered())
  )
})

# ---------------------------------------------------------------------------
# approx with fpc2 as population sizes or sampling fractions (issue #466)
# ---------------------------------------------------------------------------
# survey::as.fpc() reads an fpc column whose values are all <= 1 as sampling
# fractions, so the two forms describe the same design and give the same SE.
# strata2 = strata, so no phase 1 PSU spans two strata2 strata and survey is
# a valid oracle (issue #341). Both columns are built from the data; no
# number surveycore computed reaches survey.

approx_oracle_fpc2 <- function(fpc2_col, method = "approx") {
  df <- full_oracle_data()
  df$N2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = length))
  df$frac2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = sum)) / df$N2
  sc <- as_survey_twophase(
    as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    strata2 = strata,
    fpc2 = tidyselect::all_of(fpc2_col),
    subset = subset,
    method = method
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~strata),
    weights = list(~wt, NULL),
    fpc = list(NULL, stats::reformulate(fpc2_col)),
    data = df,
    subset = ~subset,
    method = method
  )
  list(sc = sc, sv = sv)
}

# Means and totals, on the whole sample and on the domain group == "A"
expect_approx_fpc2_oracle <- function(designs) {
  expect_full_mean_oracle(designs)
  expect_full_total_oracle(designs)
  domain <- approx_oracle_domain(designs)
  expect_approx_domain_mean_oracle(domain)
  expect_approx_domain_total_oracle(domain)
}

test_that("approx SE with fpc2 as population sizes matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc2("N2"))
})

test_that("approx SE with fpc2 as sampling fractions matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc2("frac2"))
})

test_that("simple SE with fpc2 as sampling fractions matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc2("frac2", method = "simple"))
})

test_that("approx SE is the same for fpc2 as population sizes or fractions", {
  skip_if_not_installed("survey")
  se_for <- function(fpc2_col) {
    d <- approx_oracle_fpc2(fpc2_col)$sc
    c(
      mean = get_means(d, y1, variance = "se")$se,
      total = get_totals(d, y1, variance = "se")$se
    )
  }
  expect_equal(se_for("frac2"), se_for("N2"), tolerance = 1e-10)
})

# The fraction itself is the probability, on every Phase 2 row. An NA strata2
# on a Phase 2 row, which gave a Phase 2 sample size of 0 and a probability
# of 0 / 0, is refused at construction since issue #486.
test_that("fpc2 fractions are the phase 2 probabilities", {
  df <- full_oracle_data()
  df$frac2 <- as.numeric(stats::ave(df$subset, df$strata, FUN = mean))
  d <- as_survey_twophase(
    as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE),
    strata2 = strata,
    fpc2 = frac2,
    subset = subset,
    method = "approx"
  )
  pi2 <- surveycore:::.compute_phase2_probs(d, df$subset)
  expect_identical(pi2[df$subset], df$frac2[df$subset])
})

# ---------------------------------------------------------------------------
# approx with a phase 1 fpc as population sizes or sampling fractions (#484)
# ---------------------------------------------------------------------------
# survey::as.fpc() reads a phase 1 fpc column whose values are all <= 1 as
# sampling fractions, so the two forms describe the same design. The phase 1
# population is two or three times the stratum's PSU count, so the fpc moves
# the SE. Both columns are built from the data; no number surveycore
# computed reaches survey.

approx_oracle_fpc1 <- function(fpc_col, method = "approx") {
  df <- full_oracle_data()
  n_psu <- as.numeric(stats::ave(
    as.character(df$psu),
    df$strata,
    FUN = function(p) length(unique(p))
  ))
  df$N1 <- n_psu * (2 + as.integer(factor(df$strata)) %% 2L)
  df$frac1 <- n_psu / df$N1
  sc <- as_survey_twophase(
    as_survey(
      df,
      ids = psu,
      weights = wt,
      strata = strata,
      fpc = tidyselect::all_of(fpc_col),
      nest = TRUE
    ),
    strata2 = strata,
    subset = subset,
    method = method
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~strata),
    weights = list(~wt, NULL),
    fpc = list(stats::reformulate(fpc_col), NULL),
    data = df,
    subset = ~subset,
    method = method
  )
  list(sc = sc, sv = sv)
}

test_that("approx SE with phase 1 fpc sizes matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc1("N1"))
})

test_that("approx SE with phase 1 fpc fractions matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc1("frac1"))
})

test_that("simple SE with phase 1 fpc fractions matches survey [oracle]", {
  skip_if_not_installed("survey")
  expect_approx_fpc2_oracle(approx_oracle_fpc1("frac1", method = "simple"))
})

test_that("approx SE is the same for phase 1 fpc sizes or fractions", {
  skip_if_not_installed("survey")
  se_for <- function(fpc_col) {
    d <- approx_oracle_fpc1(fpc_col)$sc
    c(
      mean = get_means(d, y1, variance = "se")$se,
      total = get_totals(d, y1, variance = "se")$se
    )
  }
  se_frac <- se_for("frac1")
  expect_true(all(se_frac > 0))
  expect_equal(se_frac, se_for("N1"), tolerance = 1e-10)
})

# survey 4.5's fraction form diverges where phase 2 leaves out some phase 1
# PSUs, as on an unclustered phase 1. survey rebuilds its phase 1 design on
# the phase 2 rows, so as.fpc() divides the phase 2 count by the fraction,
# while the phase 1 term keeps the phase 1 count. Its two forms then
# disagree, and its fraction form can give a negative phase 1 variance.
# surveycore reads both forms as the same population, so the oracle is
# survey's population-size form.
test_that("unclustered phase 1 fpc fractions match survey sizes [oracle]", {
  skip_if_not_installed("survey")
  df <- full_oracle_data()
  n_h <- as.numeric(stats::ave(seq_len(nrow(df)), df$strata, FUN = length))
  df$N1 <- 4 * n_h
  df$frac1 <- 0.25
  sv <- survey::twophase(
    id = list(~1, ~1),
    strata = list(~strata, ~strata),
    weights = list(~wt, NULL),
    fpc = list(~N1, NULL),
    data = df,
    subset = ~subset,
    method = "approx"
  )
  for (fpc_col in c("N1", "frac1")) {
    sc <- as_survey_twophase(
      as_survey(
        df,
        weights = wt,
        strata = strata,
        fpc = tidyselect::all_of(fpc_col)
      ),
      strata2 = strata,
      subset = subset,
      method = "approx"
    )
    expect_full_mean_oracle(list(sc = sc, sv = sv))
    expect_full_total_oracle(list(sc = sc, sv = sv))
  }
})

# ---------------------------------------------------------------------------
# A negative two-phase variance is NA, not an SE of 0 (#484)
# ---------------------------------------------------------------------------
# probs2 declares 0.4 in every stratum, but the realised phase 2 fraction runs
# from 0.34 to 0.52. Against a without-replacement phase 1 the "full"
# variance of the total is -5.2e6 on both sides; survey reports the SE as
# NaN.

test_that("a negative two-phase variance gives an NA SE with a warning", {
  df <- full_oracle_data()
  d <- as_survey_twophase(
    full_oracle_phase1(df),
    strata2 = strata,
    probs2 = phase2_prob,
    subset = subset,
    method = "full"
  )
  expect_warning(
    result <- get_totals(d, y1, variance = "se"),
    class = "surveycore_warning_twophase_negative_variance"
  )
  expect_identical(result$se, NA_real_)
})

test_that("a two-phase variance that is negative only by rounding is kept", {
  expect_no_warning(
    v <- surveycore:::.twophase_negative_to_na(-1e-20, c(1, -2, 3))
  )
  expect_identical(v, -1e-20)
})

# ---------------------------------------------------------------------------
# approx with strata2 cutting across phase 1 PSUs (issue #341)
# ---------------------------------------------------------------------------
# Every phase 1 PSU is split across two strata2 strata, so a PSU's rows carry
# different phase 2 sampling fractions. survey 4.5 pairs onestrat.phase1()'s
# sorted PSU totals with those fractions in row order, so its SE moves when
# rows are reordered or PSUs relabelled, and it cannot be the oracle here.
# surveycore averages each PSU's fractions; the block pins that the SE
# depends on the design and not on row order or labels.

approx_crosscut_se <- function(df) {
  d <- as_survey_twophase(
    as_survey(df, ids = psu, strata = strata, weights = wt),
    strata2 = s2,
    subset = subset,
    method = "approx"
  )
  c(
    mean = get_means(d, y1, variance = "se")$se,
    total = get_totals(d, y1, variance = "se")$se
  )
}

test_that("approx SE with strata2 cutting across phase 1 PSUs ignores row order and PSU labels", {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  df$half <- ifelse(seq_len(nrow(df)) %% 2L == 0L, "a", "b")
  df$s2 <- as.character(interaction(df$strata, df$half))

  relabelled <- df
  relabelled$psu <- sprintf("psu_%02d", as.integer(sub("psu_", "", df$psu)))
  reversed <- df[rev(seq_len(nrow(df))), ]

  se <- approx_crosscut_se(df)
  expect_equal(approx_crosscut_se(relabelled), se, tolerance = 1e-8)
  expect_equal(approx_crosscut_se(reversed), se, tolerance = 1e-8)
})

# ---------------------------------------------------------------------------
# approx with a lonely stratum and options(survey.lonely.psu) (issue #465)
# ---------------------------------------------------------------------------
# stratum_8 keeps one of its five PSUs in phase 2, and strata2 puts that PSU
# in one phase 2 stratum with stratum_7. Its phase 2 fraction is then 6/10
# and not 1/5, so survey's phase 1 term for the stratum is not zero under
# "remove", "certainty" or "adjust". strata2 is constant within each PSU, so
# the issue #341 pairing does not arise and survey is a valid oracle. Phase 1
# carries an fpc on both sides, so the term carries survey's f.

lonely_oracle_data <- function() {
  df <- full_oracle_data()
  lonely_psu <- df$psu[df$strata == "stratum_8"][[1L]]
  df$subset[df$strata == "stratum_8" & df$psu != lonely_psu] <- FALSE
  df$s2 <- ifelse(df$strata == "stratum_8", "stratum_7", df$strata)
  df
}

approx_oracle_lonely <- function(df = lonely_oracle_data(), method = "approx") {
  sc <- as_survey_twophase(
    full_oracle_phase1(df),
    strata2 = s2,
    subset = subset,
    method = method
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, ~s2),
    weights = list(~wt, NULL),
    fpc = list(~fpc, NULL),
    data = df,
    subset = ~subset,
    method = method
  )
  list(sc = sc, sv = sv)
}

# Means and totals, on the whole sample and on the domain group == "A"
expect_approx_lonely_oracle <- function(designs) {
  expect_full_mean_oracle(designs)
  expect_full_total_oracle(designs)
  domain <- approx_oracle_domain(designs)
  expect_approx_domain_mean_oracle(domain)
  expect_approx_domain_total_oracle(domain)
}

test_that('approx lonely stratum SE matches survey under "remove" [oracle]', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  expect_approx_lonely_oracle(approx_oracle_lonely())
})

test_that('approx lonely stratum SE matches survey for "certainty" [oracle]', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "certainty")
  expect_approx_lonely_oracle(approx_oracle_lonely())
})

test_that('approx lonely stratum SE matches survey under "adjust" [oracle]', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  expect_approx_lonely_oracle(approx_oracle_lonely())
})

test_that('approx lonely stratum SE matches survey under "average" [oracle]', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "average")
  expect_approx_lonely_oracle(approx_oracle_lonely())
})

test_that('simple lonely stratum SE matches survey under "adjust" [oracle]', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  expect_approx_lonely_oracle(approx_oracle_lonely(method = "simple"))
})

test_that('approx lonely stratum errors under "fail"', {
  withr::local_options(survey.lonely.psu = "fail")
  d <- approx_oracle_lonely()$sc
  expect_error(get_means(d, y1), class = "surveycore_error_lonely_psu")
})

test_that("approx lonely stratum errors on an unknown survey.lonely.psu", {
  withr::local_options(survey.lonely.psu = "drop")
  d <- approx_oracle_lonely()$sc
  expect_error(
    get_means(d, y1),
    class = "surveycore_error_lonely_psu_unknown_option"
  )
})

# A phase 1 fpc equal to the stratum's PSU count gives f = 0, and survey
# returns 0 for the stratum before it reads the option, so "fail" does not
# stop
test_that('approx fully sampled lonely stratum matches survey under "fail"', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "fail")
  df <- lonely_oracle_data()
  df$fpc[df$strata == "stratum_8"] <- 5
  expect_approx_lonely_oracle(approx_oracle_lonely(df))
})

# A phase 2 stratum with three phase 1 rows and one phase 2 row. Under
# "adjust" the phase 2 term recentres on the grand mean; before issue #465 it
# counted PSUs by as.numeric() on the character strata2 and returned Inf.
test_that('approx lonely phase 2 stratum SE matches survey under "adjust"', {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  df <- full_oracle_data()
  solo <- which(df$strata == "stratum_1")[1:3]
  df$subset[solo] <- c(TRUE, FALSE, FALSE)
  df$s2 <- df$strata
  df$s2[solo] <- "solo"
  expect_approx_lonely_oracle(approx_oracle_lonely(df))
})

# A lonely stratum with no analysis rows (every y is NA) leaves the design,
# as in svytotal(na.rm = TRUE), and so leaves the "average" count (issue
# #485). Before #485 surveycore kept it as zero influence, survey's
# zero-filled form.
test_that("approx all-NA lonely stratum matches survey's na.rm total", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "average")
  df <- lonely_oracle_data()
  df$y1[df$strata == "stratum_8"] <- NA
  designs <- approx_oracle_lonely(df)
  sc_est <- get_totals(designs$sc, y1, variance = c("se", "ci"))
  sv_est <- survey::svytotal(~y1, designs$sv, na.rm = TRUE)
  expect_equal(sc_est$total, coef(sv_est)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_est$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(sc_est$ci_low, confint(sv_est)[1], tolerance = 1e-6)
  expect_equal(sc_est$ci_high, confint(sv_est)[2], tolerance = 1e-6)
})

# ── Two-stage phase 1 under approx (issues #512, #513, #526) ─────────────────
#
# The approx phase 1 term on a two-stage phase 1. With a phase 1 fpc, each PSU
# adds a stage 2 term times its stratum's PSU sampling fraction, as in
# survey:::multistage.phase1() (#513 for an fpc on stage 1 only, #512 for both
# stages). Each stage weights its units by their own phase 2 fraction: PSUs at
# stage 1, SSUs at stage 2. survey::twophase() takes the SSU fraction at both
# stages, which by decision is a survey defect (#526): with no fpc it makes
# survey's SE depend on whether the stages are declared at all.
#
# Where phase 2 takes whole PSUs and every PSU has the same SSU count, the two
# fractions agree and survey::twophase() is a direct oracle. Where phase 2
# subsamples rows, survey's SE is rebuilt from survey's own stage terms, with
# the stage 1 term given the PSU fractions the test counts itself.
#
# Rows are sorted by PSU and SSU label, so survey's pairing of label-sorted
# totals with row-order fractions (#341) cannot move its result. Some PSUs
# keep one phase 2 SSU, a lonely unit at stage 2, so the fpc blocks set
# survey.lonely.psu: survey sets it to "fail" when it loads, and both sides
# then stop.

# 240 rows, 24 PSUs in 3 strata, 4 SSUs in every PSU. `subset` keeps rows;
# `sub_psu` keeps whole PSUs, half of each stratum.
two_stage_oracle_data <- function() {
  df <- make_survey_data(
    design = "twophase",
    n = 240L,
    n_psu = 24L,
    n_ssu = 4L,
    n_strata = 3L,
    seed = 513L
  )
  df <- df[order(df$psu, df$ssu), , drop = FALSE]
  rownames(df) <- NULL
  n_h <- stats::ave(seq_len(nrow(df)), df$strata, FUN = function(i) {
    length(unique(df$psu[i]))
  })
  m_i <- stats::ave(seq_len(nrow(df)), df$psu, FUN = function(i) {
    length(unique(df$ssu[i]))
  })
  rank_in <- stats::ave(seq_len(nrow(df)), df$strata, FUN = function(i) {
    match(df$psu[i], unique(df$psu[i]))
  })
  df$m_i <- m_i
  df$sub_psu <- rank_in %% 2L == 1L
  df$fpc1_frac <- n_h / df$fpc
  df$fpc2_frac <- m_i / df$fpc2
  df
}

# The paired designs. fpc: NULL, or one or two column names. sub: the phase 2
# indicator column. With strata2 = TRUE both sides take strata2 = strata.
two_stage_oracle_pair <- function(
  df,
  fpc = NULL,
  sub = "subset",
  strata2 = FALSE,
  method = "approx"
) {
  df$in2 <- df[[sub]]
  fpc_expr <- if (is.null(fpc)) NULL else rlang::expr(c(!!!rlang::syms(fpc)))
  ph1 <- rlang::inject(as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    weights = wt,
    fpc = !!fpc_expr
  ))
  sc <- if (strata2) {
    as_survey_twophase(ph1, strata2 = strata, subset = in2, method = method)
  } else {
    as_survey_twophase(ph1, subset = in2, method = method)
  }
  sv <- survey::twophase(
    id = list(~ psu + ssu, ~1),
    strata = list(~strata, if (strata2) ~strata else NULL),
    weights = list(~wt, NULL),
    fpc = list(if (is.null(fpc)) NULL else stats::reformulate(fpc), NULL),
    subset = ~in2,
    data = df,
    method = method
  )
  list(sc = sc, sv = sv)
}

# survey's stage-1-only fpc warning, once for each of the two phase 1 designs
# survey::twophase() builds, and surveycore's own.
expect_stage1_fpc_warnings <- function(expr) {
  no_fpc_msg <- "stages without fpc were treated as with replacement"
  expect_warning(
    expect_warning(
      expect_warning(
        expr,
        class = "surveycore_warning_fpc_partial_stages"
      ),
      no_fpc_msg
    ),
    no_fpc_msg
  )
}

expect_two_stage_oracle <- function(pair) {
  sc_m <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_m <- survey::svymean(~y1, pair$sv)
  expect_equal(sc_m$mean, coef(sv_m)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
  expect_equal(sc_m$ci_low, confint(sv_m)[1], tolerance = 1e-6)
  expect_equal(sc_m$ci_high, confint(sv_m)[2], tolerance = 1e-6)
  sc_t <- get_totals(pair$sc, y1, variance = c("se", "ci"))
  sv_t <- survey::svytotal(~y1, pair$sv)
  expect_equal(sc_t$total, coef(sv_t)[["y1"]], tolerance = 1e-10)
  expect_equal(sc_t$se, as.numeric(survey::SE(sv_t)), tolerance = 1e-8)
  expect_equal(sc_t$ci_low, confint(sv_t)[1], tolerance = 1e-6)
  expect_equal(sc_t$ci_high, confint(sv_t)[2], tolerance = 1e-6)
}

# survey's SE of the mean of y1 with the PSU fraction at stage 1: survey's
# stage 1 term given the test's own PSU fractions (survey.ultimate.cluster's
# one-stage form), plus survey's stage 2 terms (its full phase 1 term minus
# its stage 1 term), plus survey's phase 2 term. No phase 2 strata.
two_stage_survey_se <- function(sv) {
  d1 <- sv$phase1$sample
  s <- sv$subset
  full <- sv$phase1$full
  psu_all <- full$cluster[, 1L]
  strat_all <- full$strata[, 1L]
  n_unique <- function(z) length(unique(z))
  n2 <- tapply(psu_all[s], strat_all[s], n_unique)
  n1 <- tapply(psu_all, strat_all, n_unique)
  st <- as.character(d1$strata[, 1L])
  psu_frac <- as.numeric(n2[st] / n1[st])
  w <- 1 / sv$prob
  y <- d1$variables$y1
  x <- w * (y - sum(w * y) / sum(w)) / sum(w)
  n_full <- full$fpc$sampsize[s, , drop = FALSE]
  phase1 <- function(prob, one_stage) {
    survey:::svyrecvar.phase1(
      x,
      d1$cluster,
      d1$strata,
      d1$fpc,
      ph2prob = prob,
      nPSUfull = n_full,
      one.stage = one_stage
    )
  }
  v1 <- phase1(psu_frac, TRUE) + phase1(sv$usu, FALSE) - phase1(sv$usu, TRUE)
  v2 <- attr(survey:::twophasevar(x, sv), "phases")$phase2
  sqrt(as.numeric(v1 + v2))
}

test_that("fixture: every PSU of the two-stage oracle data has 4 SSUs", {
  expect_identical(unique(two_stage_oracle_data()$m_i), 4L)
})

# #526: with no phase 1 fpc, a two-stage phase 1 is the same design as its
# one-stage form, and the SE does not depend on the declaration.
test_that("two-stage phase 1 with no fpc gives the one-stage SE", {
  df <- two_stage_oracle_data()
  for (method in c("approx", "simple")) {
    two <- as_survey_twophase(
      as_survey(df, ids = c(psu, ssu), strata = strata, weights = wt),
      subset = subset,
      method = method
    )
    one <- as_survey_twophase(
      as_survey(df, ids = psu, strata = strata, weights = wt),
      subset = subset,
      method = method
    )
    expect_equal(
      get_means(two, y1, variance = "se")$se,
      get_means(one, y1, variance = "se")$se,
      tolerance = 1e-12
    )
    expect_equal(
      get_totals(two, y1, variance = "se")$se,
      get_totals(one, y1, variance = "se")$se,
      tolerance = 1e-12
    )
  }
})

# The issue #526 reproduction. survey::twophase() gives 0.27570768 for
# ids = ~psu and 0.27275135 for ~psu + ssu on these data; svydesign() gives
# one SE for both. surveycore matches survey's one-stage form.
test_that("two-stage phase 1, no fpc, matches survey's one-stage twophase", {
  skip_if_not_installed("survey")
  set.seed(1)
  df <- data.frame(psu = rep(1:20, each = 6), ssu = rep(1:60, each = 2))
  df$y <- stats::rnorm(120) + df$psu / 5
  df$wt <- 10
  df$sub <- stats::runif(120) < 0.5
  ph1 <- as_survey(df, ids = c(psu, ssu), weights = wt)
  sc <- as_survey_twophase(ph1, subset = sub, method = "approx")
  sv <- survey::twophase(
    id = list(~psu, ~1),
    weights = list(~wt, NULL),
    subset = ~sub,
    data = df,
    method = "approx"
  )
  sc_m <- get_means(sc, y, variance = c("se", "ci"))
  sv_m <- survey::svymean(~y, sv)
  expect_equal(sc_m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
  expect_equal(sc_m$ci_low, confint(sv_m)[1], tolerance = 1e-6)
  expect_equal(sc_m$ci_high, confint(sv_m)[2], tolerance = 1e-6)
})

test_that("two-stage phase 1, whole PSUs, stage 1 fpc, matches survey", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  df <- two_stage_oracle_data()
  expect_stage1_fpc_warnings(
    pair <- two_stage_oracle_pair(df, "fpc", sub = "sub_psu", strata2 = TRUE)
  )
  expect_two_stage_oracle(pair)
})

test_that("two-stage phase 1, whole PSUs, fpc on both stages, matches survey", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  df <- two_stage_oracle_data()
  expect_two_stage_oracle(
    two_stage_oracle_pair(
      df,
      c("fpc", "fpc2"),
      sub = "sub_psu",
      strata2 = TRUE
    )
  )
})

test_that("two-stage phase 1, row subset, fpc: survey's stage terms agree", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  df <- two_stage_oracle_data()
  expect_stage1_fpc_warnings(pair1 <- two_stage_oracle_pair(df, "fpc"))
  pair12 <- two_stage_oracle_pair(df, c("fpc", "fpc2"))
  for (pair in list(pair1, pair12)) {
    expect_equal(
      get_means(pair$sc, y1, variance = "se")$se,
      two_stage_survey_se(pair$sv),
      tolerance = 1e-8
    )
  }
})

# survey reads a fraction against the phase 2 count of the stage's units, so
# its fraction form differs where phase 2 leaves out units (#484). surveycore
# reads it against the phase 1 count, so the two forms give one SE.
test_that("two-stage fpc as fractions gives the population-size SE", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  df <- two_stage_oracle_data()
  sizes <- two_stage_oracle_pair(df, c("fpc", "fpc2"))$sc
  fracs <- two_stage_oracle_pair(df, c("fpc1_frac", "fpc2_frac"))$sc
  se_size <- get_means(sizes, y1, variance = "se")$se
  expect_gt(se_size, 0)
  expect_equal(
    get_means(fracs, y1, variance = "se")$se,
    se_size,
    tolerance = 1e-12
  )
})

# Phase 2 leaves some PSUs with one SSU, a lonely unit at stage 2. Under
# "average" survey scales a PSU's stage 2 sum by 1 / 0 and gives NaN.
test_that("two-stage stage 2 lonely SSUs follow survey under each option", {
  skip_if_not_installed("survey")
  df <- two_stage_oracle_data()
  for (lonely in c("remove", "adjust", "certainty")) {
    withr::local_options(survey.lonely.psu = lonely)
    pair <- two_stage_oracle_pair(df, c("fpc", "fpc2"))
    expect_equal(
      get_means(pair$sc, y1, variance = "se")$se,
      two_stage_survey_se(pair$sv),
      tolerance = 1e-8
    )
  }
})

test_that("a lonely SSU under fail names its PSU label at stage 2", {
  withr::local_options(survey.lonely.psu = "fail")
  df <- two_stage_oracle_data()
  ph1 <- as_survey(
    df,
    ids = c(psu, ssu),
    strata = strata,
    weights = wt,
    fpc = c(fpc, fpc2)
  )
  sc <- as_survey_twophase(ph1, subset = subset, method = "approx")
  n_ssu <- tapply(df$ssu[df$subset], df$psu[df$subset], function(s) {
    length(unique(s))
  })
  lonely_psu <- names(n_ssu)[n_ssu == 1L]
  expect_length(lonely_psu, 1L)
  err <- expect_error(
    get_means(sc, y1, variance = "se"),
    class = "surveycore_error_lonely_psu"
  )
  expect_match(
    conditionMessage(err),
    paste0(lonely_psu, "\".*at stage 2")
  )
})

# ── NA outcomes that empty a phase 2 unit (issue #485) ───────────────────────
#
# Under approx, a phase 1 unit whose phase 2 rows all have an NA outcome
# leaves the design, as svymean(na.rm = TRUE) does: survey subsets the design
# and pads the unit with a zero total and a phase 2 fraction of 1. A unit
# kept only by rows outside a domain keeps its own fraction (zero influence).

# 300 rows, 30 PSUs in 3 strata. `y1` is NA in every phase 2 row of
# `empty_psu`, a PSU with 2 phase 2 rows; `g` is NA in the same rows.
na_emptied_data <- function() {
  df <- make_survey_data(
    design = "twophase",
    n = 300L,
    n_psu = 30L,
    n_strata = 3L,
    seed = 485L
  )
  # One PSU per stratum has no phase 2 row, so the PSU fraction is not 1
  first_psu <- tapply(df$psu, df$strata, function(p) sort(unique(p))[[1L]])
  df$subset[df$psu %in% first_psu] <- FALSE
  n2 <- tapply(df$subset, df$psu, sum)
  empty_psu <- names(n2)[n2 == 2L][[1L]]
  hit <- df$psu == empty_psu & df$subset
  df$y1[hit] <- NA
  df$g <- df$group
  df$g[hit] <- NA
  df$dom <- ifelse(df$strata == "stratum_3", "out", "in")
  df
}

na_emptied_pair <- function(df, method = "approx") {
  sc <- as_survey_twophase(
    as_survey(df, ids = psu, strata = strata, weights = wt),
    subset = subset,
    method = method
  )
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, NULL),
    weights = list(~wt, NULL),
    subset = ~subset,
    data = df,
    method = method
  )
  list(sc = sc, sv = sv)
}

expect_se_ci <- function(sc_se, sc_low, sc_high, sv) {
  expect_equal(sc_se, as.numeric(survey::SE(sv)), tolerance = 1e-8)
  expect_equal(sc_low, unname(confint(sv)[, 1L]), tolerance = 1e-6)
  expect_equal(sc_high, unname(confint(sv)[, 2L]), tolerance = 1e-6)
}

test_that("fixture: NA empties every phase 2 row of one PSU", {
  df <- na_emptied_data()
  na_psu <- unique(df$psu[is.na(df$y1)])
  expect_length(na_psu, 1L)
  expect_true(all(is.na(df$y1[df$psu == na_psu & df$subset])))
})

test_that("mean and total with an NA-emptied PSU match survey's na.rm [oracle]", {
  skip_if_not_installed("survey")
  pair <- na_emptied_pair(na_emptied_data())
  m <- get_means(pair$sc, y1, variance = c("se", "ci"))
  sv_m <- survey::svymean(~y1, pair$sv, na.rm = TRUE)
  expect_equal(m$mean, coef(sv_m)[["y1"]], tolerance = 1e-10)
  expect_se_ci(m$se, m$ci_low, m$ci_high, sv_m)
  t <- get_totals(pair$sc, y1, variance = c("se", "ci"))
  sv_t <- survey::svytotal(~y1, pair$sv, na.rm = TRUE)
  expect_equal(t$total, coef(sv_t)[["y1"]], tolerance = 1e-10)
  expect_se_ci(t$se, t$ci_low, t$ci_high, sv_t)
})

test_that("an NA-emptied PSU moves the SE off the zero-filled form", {
  skip_if_not_installed("survey")
  df <- na_emptied_data()
  pair <- na_emptied_pair(df)
  df$ok <- as.numeric(!is.na(df$y1))
  df$y0 <- ifelse(is.na(df$y1), 0, df$y1)
  zero_filled <- survey::svyratio(~y0, ~ok, na_emptied_pair(df)$sv)
  se <- get_means(pair$sc, y1, variance = "se")$se
  expect_gt(abs(se / as.numeric(survey::SE(zero_filled)) - 1), 1e-4)
})

test_that("frequencies with an NA-emptied PSU match survey's na.rm [oracle]", {
  skip_if_not_installed("survey")
  df <- na_emptied_data()
  df$g <- factor(df$g)
  pair <- na_emptied_pair(df)
  f <- get_freqs(pair$sc, g, variance = c("se", "ci"))
  sv_f <- survey::svymean(~g, pair$sv, na.rm = TRUE)
  expect_equal(f$pct, unname(coef(sv_f)), tolerance = 1e-10)
  expect_equal(f$se, unname(survey::SE(sv_f)), tolerance = 1e-8)
})

test_that("ratio and variance with an NA-emptied PSU match survey [oracle]", {
  skip_if_not_installed("survey")
  pair <- na_emptied_pair(na_emptied_data())
  r <- get_ratios(pair$sc, numerator = y1, denominator = y2, variance = "se")
  sv_r <- survey::svyratio(~y1, ~y2, pair$sv, na.rm = TRUE)
  expect_equal(r$ratio, as.numeric(coef(sv_r)), tolerance = 1e-10)
  expect_equal(r$se, as.numeric(survey::SE(sv_r)), tolerance = 1e-8)
  v <- get_variance(pair$sc, y1, variance = "se")
  sv_v <- survey::svyvar(~y1, pair$sv, na.rm = TRUE)
  expect_equal(
    as.numeric(v$variance),
    as.numeric(coef(sv_v)),
    tolerance = 1e-10
  )
  expect_equal(as.numeric(v$se), as.numeric(survey::SE(sv_v)), tolerance = 1e-8)
})

# The group cell keeps its zero-influence form: survey's design with the NA rows
# dropped, and the domain mean as a whole-design ratio.
test_that("a group cell with an NA-emptied PSU keeps zero influence elsewhere", {
  skip_if_not_installed("survey")
  df <- na_emptied_data()
  pair <- na_emptied_pair(df)
  sv_na <- subset(pair$sv, !is.na(y1))
  sv_na <- update(
    sv_na,
    yd = ifelse(dom == "in", y1, 0),
    d = as.numeric(dom == "in")
  )
  sv_m <- survey::svyratio(~yd, ~d, sv_na)
  m <- get_means(pair$sc, y1, group = dom, variance = "se")
  m <- m[m$dom == "in", ]
  expect_equal(m$mean, as.numeric(coef(sv_m)), tolerance = 1e-10)
  expect_equal(m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
})

test_that("a phase 1 stratum emptied by NA leaves the design under fail", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "fail")
  df <- na_emptied_data()
  s1 <- df$strata == "stratum_1"
  keep_psu <- df$psu[s1 & df$subset][[1L]]
  df$subset[s1 & df$psu != keep_psu] <- FALSE
  df$y1[s1 & df$subset] <- NA
  pair <- na_emptied_pair(df)
  m <- get_means(pair$sc, y1, variance = "se")
  sv_m <- survey::svymean(~y1, pair$sv, na.rm = TRUE)
  expect_equal(m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
})

test_that("an NA-emptied SSU at stage 2 matches survey's na.rm [oracle]", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "remove")
  df <- two_stage_oracle_data()
  ssu_rows <- df$sub_psu & df$ssu == df$ssu[df$sub_psu][[1L]]
  df$y1[ssu_rows] <- NA
  pair <- two_stage_oracle_pair(
    df,
    c("fpc", "fpc2"),
    sub = "sub_psu",
    strata2 = TRUE
  )
  m <- get_means(pair$sc, y1, variance = "se")
  sv_m <- survey::svymean(~y1, pair$sv, na.rm = TRUE)
  expect_equal(m$mean, coef(sv_m)[["y1"]], tolerance = 1e-10)
  expect_equal(m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
})

test_that("survey_glm() with an NA-emptied PSU matches svyglm() [oracle]", {
  skip_if_not_installed("survey")
  pair <- na_emptied_pair(na_emptied_data())
  fit <- survey_glm(pair$sc, y1 ~ y2)
  sv_fit <- survey::svyglm(y1 ~ y2, pair$sv)
  expect_equal(
    unname(stats::coef(fit)),
    unname(stats::coef(sv_fit)),
    tolerance = 1e-10
  )
  expect_equal(
    unname(sqrt(diag(stats::vcov(fit)))),
    unname(sqrt(diag(stats::vcov(sv_fit)))),
    tolerance = 1e-8
  )
})

test_that("covariance with an NA-emptied PSU matches svyvar() [oracle]", {
  skip_if_not_installed("survey")
  pair <- na_emptied_pair(na_emptied_data())
  cv <- get_covariance(pair$sc, c(y1, y2), variance = "se")
  sv_v <- survey::svyvar(~ y1 + y2, pair$sv, na.rm = TRUE)
  expect_equal(
    as.numeric(cv$covariance),
    as.matrix(sv_v)[1L, 2L],
    tolerance = 1e-10
  )
  expect_equal(
    as.numeric(cv$se),
    sqrt(attr(sv_v, "var")[2L, 2L]),
    tolerance = 1e-8
  )
})

# An NA row leaves the design whether or not it is in the domain, so a unit
# whose phase 2 rows are all NA and all outside the domain leaves it too.
# survey_glm() and get_means() then give one SE for the domain mean.
test_that("survey_glm() drops NA rows outside the domain as get_means() does", {
  skip_if_not_installed("surveytidy")
  df <- na_emptied_data()
  na_psu <- unique(df$psu[is.na(df$y1)])
  dom <- surveytidy::filter(na_emptied_pair(df)$sc, psu != !!na_psu)
  se_mean <- get_means(dom, y1, variance = "se")$se
  se_glm <- unname(sqrt(diag(stats::vcov(survey_glm(dom, y1 ~ 1)))))
  expect_equal(se_glm, se_mean, tolerance = 1e-8)
})
