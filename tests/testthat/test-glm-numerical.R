# tests/testthat/test-glm-numerical.R
#
# Oracle tests: survey_glm() vs survey::svyglm()
# Covers: all 5 design classes × Gaussian family, all 8 GLM families
# (Taylor only), programmatic interface identity, .degf() oracle,
# PSD check, and CI oracle.
#
# All blocks use skip_if_not_installed("survey") at the block level.
# Tolerances: coef 1e-10, SE 1e-8, CI 1e-6, degf 1e-10.
#
# Spec: plans/spec-phase-2.md §9.1
# Handoff: plans/handoff-pr6-glm-numerical-tests.md

skip_on_cran()

# ===========================================================================
# Section 1: Gaussian oracle — all 5 design classes
# ===========================================================================

test_that("Gaussian oracle: Taylor design (gss_2024) — coef and SE match survey::svyglm", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, age ~ educ + sex)
  fit_sv <- survey::svyglm(age ~ educ + sex, design = d_sv)

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Gaussian oracle: Replicate BRR design (mse=FALSE) — coef and SE match survey::svrepdesign", {
  skip_if_not_installed("survey")
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 42)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)

  d_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  # survey::svrepdesign() defaults to mse = FALSE — matches our d_sc
  d_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR"
  )
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)
  fit_sv <- survey::svyglm(y1 ~ y2 + y3, design = d_sv)

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Gaussian oracle: SRS design (no FPC) — coef and SE match survey::svydesign", {
  skip_if_not_installed("survey")
  df <- make_survey_data(seed = 42)

  d_sc <- as_survey(df, weights = wt)
  d_sv <- survey::svydesign(ids = ~1, weights = ~wt, data = df)

  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)
  fit_sv <- survey::svyglm(y1 ~ y2 + y3, design = d_sv)

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Gaussian oracle: Twophase design — runs without error and SEs are positive finite [RELAXED]", {
  # SE oracle skipped — known twophase variance underestimation (~sqrt(2)x)
  # tracked in plans/investigation-twophase-variance.md
  skip_if_not_installed("survey")
  df_p <- make_survey_data(design = "twophase", seed = 42)
  ph1 <- as_survey(
    df_p,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d_sc <- as_survey_twophase(ph1, subset = subset, method = "approx")
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)

  se_sc <- sqrt(diag(vcov(fit_sc)))
  expect_true(all(is.finite(se_sc)))
  expect_true(all(se_sc > 0))
  expect_named(coef(fit_sc), c("(Intercept)", "y2", "y3"))
})

test_that("Gaussian oracle: Calibrated design — runs without error and SEs are positive finite [RELAXED]", {
  # Conservative SRS approximation; exact SE match not expected.
  skip_if_not_installed("survey")
  df_cal <- make_survey_data(seed = 42)
  d_sc <- as_survey_nonprob(df_cal, weights = wt)
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)

  se_sc <- sqrt(diag(vcov(fit_sc)))
  expect_true(all(is.finite(se_sc)))
  expect_true(all(se_sc > 0))
})

# ===========================================================================
# Section 2: Family oracle — Taylor design (gss_2024)
# ===========================================================================

test_that("Family oracle: gaussian(identity) on age ~ educ + sex — coef and SE match", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, age ~ educ + sex, family = gaussian())
  fit_sv <- survey::svyglm(age ~ educ + sex, design = d_sv, family = gaussian())

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: binomial(logit) on I(happy==1) — coef and SE match quasibinomial oracle", {
  # surveycore: binomial(); survey: quasibinomial() — coef and SE are identical
  # since the Binder sandwich does not depend on the dispersion parameter.
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, I(happy == 1) ~ educ + sex, family = binomial())
  fit_sv <- survey::svyglm(
    I(happy == 1) ~ educ + sex,
    design = d_sv,
    family = quasibinomial()
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: Gamma(inverse) on age ~ educ + sex — coef and SE match", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, age ~ educ + sex, family = Gamma(link = "inverse"))
  fit_sv <- survey::svyglm(
    age ~ educ + sex,
    design = d_sv,
    family = Gamma(link = "inverse")
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: inverse.gaussian(1/mu^2) on age ~ educ + sex — coef and SE match", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- suppressWarnings(
    survey_glm(
      d_sc,
      age ~ educ + sex,
      family = inverse.gaussian(link = "1/mu^2")
    )
  )
  fit_sv <- suppressWarnings(
    survey::svyglm(
      age ~ educ + sex,
      design = d_sv,
      family = inverse.gaussian(link = "1/mu^2")
    )
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: quasi(identity, constant) on age ~ educ + sex — coef and SE match", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(
    d_sc,
    age ~ educ + sex,
    family = quasi(link = "identity", variance = "constant")
  )
  fit_sv <- survey::svyglm(
    age ~ educ + sex,
    design = d_sv,
    family = quasi(link = "identity", variance = "constant")
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: quasibinomial(logit) on I(happy==1) — coef and SE match", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(
    d_sc,
    I(happy == 1) ~ educ + sex,
    family = quasibinomial()
  )
  fit_sv <- survey::svyglm(
    I(happy == 1) ~ educ + sex,
    design = d_sv,
    family = quasibinomial()
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: poisson(log) on count response — coef and SE match", {
  # Synthetic count response: y_count ~ Poisson(exp(0.3*y2 + 0.5))
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 300, seed = 42)
  set.seed(42)
  df$y_count <- rpois(nrow(df), lambda = exp(0.3 * df$y2 + 0.5))

  d_sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    fpc = ~fpc,
    data = df,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, y_count ~ y2 + y3, family = poisson())
  fit_sv <- survey::svyglm(
    y_count ~ y2 + y3,
    design = d_sv,
    family = quasipoisson()
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("Family oracle: quasipoisson(log) on count response — coef and SE match", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 300, seed = 42)
  set.seed(42)
  df$y_count <- rpois(nrow(df), lambda = exp(0.3 * df$y2 + 0.5))

  d_sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    fpc = ~fpc,
    data = df,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, y_count ~ y2 + y3, family = quasipoisson())
  fit_sv <- survey::svyglm(
    y_count ~ y2 + y3,
    design = d_sv,
    family = quasipoisson()
  )

  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

# ===========================================================================
# Section 3: Programmatic interface identity
# ===========================================================================

test_that("Programmatic interface: response/predictors produces identical coef and vcov to formula", {
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  fit_formula <- survey_glm(d_sc, age ~ educ + sex)
  fit_programmatic <- survey_glm(
    d_sc,
    response = "age",
    predictors = c("educ", "sex")
  )

  expect_equal(coef(fit_formula), coef(fit_programmatic), tolerance = 1e-15)
  expect_equal(vcov(fit_formula), vcov(fit_programmatic), tolerance = 1e-15)
})

# ===========================================================================
# Section 4: .degf() oracle — all 5 design classes
# ===========================================================================

test_that(".degf() oracle: Taylor design matches survey::degf()", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  expect_equal(.degf(d_sc), survey::degf(d_sv), tolerance = 1e-10)
})

test_that(".degf() oracle: Replicate BRR design matches survey::degf()", {
  skip_if_not_installed("survey")
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 42)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  d_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  d_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR"
  )
  expect_equal(.degf(d_sc), survey::degf(d_sv), tolerance = 1e-10)
})

test_that(".degf() oracle: SRS design matches survey::degf()", {
  skip_if_not_installed("survey")
  df <- make_survey_data(seed = 42)
  d_sc <- as_survey(df, weights = wt)
  d_sv <- survey::svydesign(ids = ~1, weights = ~wt, data = df)
  expect_equal(.degf(d_sc), survey::degf(d_sv), tolerance = 1e-10)
})

test_that(".degf() oracle: Twophase design returns positive value [RELAXED — known mismatch]", {
  # surveycore twophase degf uses phase-1 Taylor formula on the phase-2 subset;
  # survey::degf() for twophase returns full-sample PSU count. These differ.
  # Relaxed test: just verify .degf() returns a positive integer.
  df_p <- make_survey_data(design = "twophase", seed = 42)
  ph1 <- as_survey(
    df_p,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  d_sc <- as_survey_twophase(ph1, subset = subset, method = "approx")
  expect_gt(.degf(d_sc), 0)
})

test_that(".degf() oracle: survey_nonprob matches svydesign() on its weights", {
  df <- make_survey_data(seed = 42)
  d_sc <- as_survey_nonprob(df, weights = wt)
  # The df of the survey design on the same weights (#443, #451)
  skip_if_not_installed("survey")
  d_sv <- survey::svydesign(ids = ~1, weights = ~wt, data = df)
  expect_equal(.degf(d_sc), survey::degf(d_sv))
  expect_identical(.degf(d_sc), nrow(df) - 1)
})

# ===========================================================================
# Section 5: PSD check — Taylor, SRS, Replicate
# ===========================================================================

test_that("PSD check: Taylor vcov is positive semi-definite", {
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, age ~ educ + sex)
  ev <- eigen(vcov(fit_sc))$values
  expect_true(all(ev >= -1e-10))
})

test_that("PSD check: SRS vcov is positive semi-definite", {
  df <- make_survey_data(seed = 42)
  d_sc <- as_survey(df, weights = wt)
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)
  ev <- eigen(vcov(fit_sc))$values
  expect_true(all(ev >= -1e-10))
})

test_that("PSD check: Replicate BRR vcov is positive semi-definite", {
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 42)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  d_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3)
  ev <- eigen(vcov(fit_sc))$values
  expect_true(all(ev >= -1e-10))
})

# ===========================================================================
# Section 6: CI oracle — Taylor design
# ===========================================================================

test_that("CI oracle: confint() bounds match survey::svyglm confint() within 1e-6", {
  skip_if_not_installed("survey")
  d_sc <- as_survey(
    gss_2024,
    ids = vpsu,
    weights = wtssps,
    strata = vstrat,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    data = gss_2024,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, age ~ educ + sex)
  fit_sv <- survey::svyglm(age ~ educ + sex, design = d_sv)

  ci_sc <- confint(fit_sc)
  ci_sv <- confint(fit_sv)

  expect_equal(ci_sc, ci_sv, tolerance = 1e-6)
})

# ---------------------------------------------------------------------------
# Oracle — calibrated (survey_nonprob) domain SE (issue #437)
#
# .glm_calibrated_vcov() takes its n/(n-1) factor from the FULL sample and
# centres the scores over all n rows, as survey::svyglm() does on a subset()
# design. Since issue #443 the fit also stores the df svyglm() uses, so the
# CI bounds and p-values are compared with survey's own t-based values.
# ---------------------------------------------------------------------------

# Issue #454: predict(se_fit = TRUE) against survey::predict.svyglm().
.pred_frame <- function() {
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 454L)
  df$g <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$dom <- df$y2 > -0.5
  df
}

.pred_pair <- function(df) {
  list(
    sc = as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE),
    sv = survey::svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      data = df,
      nest = TRUE
    )
  )
}

.expect_pred_se <- function(fit_sc, fit_sv, nd, lbl) {
  for (ty in c("link", "response")) {
    sc <- predict(fit_sc, new_data = nd, type = ty, se_fit = TRUE)
    sv <- predict(fit_sv, newdata = nd, type = ty, se.fit = TRUE)
    expect_equal(
      unname(sc$fit),
      as.numeric(sv),
      tolerance = 1e-10,
      label = paste("fit,", ty, lbl)
    )
    expect_equal(
      unname(sc$se_fit),
      sqrt(as.numeric(attr(sv, "var"))),
      tolerance = 1e-8,
      label = paste("se,", ty, lbl)
    )
  }
}

test_that("predict() SE matches predict.svyglm(): Taylor, whole and domain", {
  skip_if_not_installed("survey")
  df <- .pred_frame()
  pair <- .pred_pair(df)
  nd <- df[c(1:6, 120L, 333L), ]
  .expect_pred_se(
    survey_glm(pair$sc, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = pair$sv),
    nd,
    "gaussian whole sample"
  )
  d_dom <- pair$sc
  d_dom@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  .expect_pred_se(
    survey_glm(d_dom, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = subset(pair$sv, dom)),
    nd,
    "gaussian domain"
  )
})

test_that("predict() SE matches predict.svyglm(): quasibinomial", {
  skip_if_not_installed("survey")
  df <- .pred_frame()
  pair <- .pred_pair(df)
  nd <- df[c(1:6, 120L, 333L), ]
  # A tight IRLS stop rule on both sides: the two fits pass the weights to
  # glm() on different scales, so their default stops differ by about 1e-6.
  .expect_pred_se(
    survey_glm(
      pair$sc,
      y3 ~ g + y2,
      family = stats::quasibinomial(),
      control = list(epsilon = 1e-14, maxit = 100)
    ),
    survey::svyglm(
      y3 ~ g + y2,
      design = pair$sv,
      family = stats::quasibinomial(),
      control = stats::glm.control(epsilon = 1e-14, maxit = 100)
    ),
    nd,
    "quasibinomial"
  )
})

test_that("predict() SE matches predict.svyglm(): BRR replicate design", {
  skip_if_not_installed("survey")
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 454L)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  r_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  r_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR",
    mse = FALSE
  )
  .expect_pred_se(
    survey_glm(r_sc, y1 ~ y2 + y3),
    survey::svyglm(y1 ~ y2 + y3, design = r_sv),
    df_rep[1:8, ],
    "BRR"
  )
})

test_that("predict(type = 'terms') SE matches predict.svyglm()", {
  skip_if_not_installed("survey")
  df <- .pred_frame()
  pair <- .pred_pair(df)
  sc <- predict(
    survey_glm(pair$sc, y1 ~ g + y2),
    type = "terms",
    se_fit = TRUE
  )
  sv <- predict(
    survey::svyglm(y1 ~ g + y2, design = pair$sv),
    type = "terms",
    se.fit = TRUE
  )
  expect_equal(unname(sc$fit), unname(sv$fit), tolerance = 1e-10)
  expect_equal(unname(sc$se_fit), unname(sv$se.fit), tolerance = 1e-8)
})

.glm_oracle_check <- function(sc_fit, sv_fit, lbl) {
  est <- stats::coef(sv_fit)
  se <- as.numeric(survey::SE(sv_fit))
  ci_sv <- stats::confint(sv_fit)
  p_sv <- summary(sv_fit)$coefficients[, "Pr(>|t|)"]
  ci <- confint(sc_fit)
  p_sc <- summary(sc_fit)$coefficients[, "Pr(>|t|)"]
  p <- length(est)
  expect_identical(
    sc_fit@degf - (p - 1),
    as.numeric(sv_fit$df.residual),
    label = paste("residual df,", lbl)
  )
  expect_identical(
    stats::df.residual(sc_fit),
    as.numeric(stats::df.residual(sv_fit)),
    label = paste("df.residual(),", lbl)
  )
  expect_equal(
    unname(stats::coef(sc_fit)),
    unname(est),
    tolerance = 1e-10,
    label = paste("coef,", lbl)
  )
  expect_equal(
    unname(sqrt(diag(stats::vcov(sc_fit)))),
    se,
    tolerance = 1e-8,
    label = paste("se,", lbl)
  )
  expect_equal(
    unname(ci[, 1L]),
    unname(ci_sv[, 1L]),
    tolerance = 1e-6,
    label = paste("ci_low,", lbl)
  )
  expect_equal(
    unname(ci[, 2L]),
    unname(ci_sv[, 2L]),
    tolerance = 1e-6,
    label = paste("ci_high,", lbl)
  )
  expect_equal(
    unname(p_sc),
    unname(p_sv),
    tolerance = 1e-8,
    label = paste("p-value,", lbl)
  )
}

test_that("df.residual() matches svyglm(): whole sample, domain, replicate", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 455L)
  df$g <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$dom <- df$y2 > -0.5
  d_sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  d_sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, y1 ~ g + y2)
  fit_sv <- survey::svyglm(y1 ~ g + y2, design = d_sv)
  # The design df differs from the classical n - p here.
  expect_false(identical(stats::df.residual(fit_sc), fit_sc@df_residual))
  .glm_oracle_check(fit_sc, fit_sv, "Taylor whole sample")

  d_dom <- d_sc
  d_dom@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  fit_dom <- survey_glm(d_dom, y1 ~ g + y2)
  fit_sv_dom <- survey::svyglm(y1 ~ g + y2, design = subset(d_sv, dom))
  .glm_oracle_check(fit_dom, fit_sv_dom, "Taylor domain")

  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 455L)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  r_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  r_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR",
    mse = FALSE
  )
  .glm_oracle_check(
    survey_glm(r_sc, y1 ~ y2 + y3),
    survey::svyglm(y1 ~ y2 + y3, design = r_sv),
    "BRR"
  )
})

test_that("survey_glm() nonprob domain SE matches svyglm() at 5, 45 rows", {
  skip_if_not_installed("survey")
  df <- make_nonprob_domain_frame()

  for (k in c(5L, 45L)) {
    pair <- make_nonprob_domain_pair(df, k)
    sc_fit <- suppressWarnings(survey_glm(pair$sc, y1 ~ y2))
    sv_fit <- survey::svyglm(y1 ~ y2, design = pair$sv)
    .glm_oracle_check(sc_fit, sv_fit, paste0("domain ", k))
  }
})

test_that("survey_glm() nonprob domain SE matches svyglm() with NA rows", {
  skip_if_not_installed("survey")
  # Rows dropped for NA have score 0 and stay in survey's count.
  df <- make_nonprob_domain_frame()
  df$y2[c(3L, 11L, 40L, 77L)] <- NA_real_
  pair <- make_nonprob_domain_pair(df, 45L)

  sc_fit <- suppressWarnings(survey_glm(pair$sc, y1 ~ y2))
  sv_fit <- survey::svyglm(y1 ~ y2, design = pair$sv)
  .glm_oracle_check(sc_fit, sv_fit, "domain 45 with NA")
})

test_that("survey_glm() nonprob full-sample SE matches svyglm()", {
  skip_if_not_installed("survey")
  df <- make_nonprob_domain_frame()
  sc <- as_survey_nonprob(df, weights = wt)
  sc_fit <- suppressWarnings(survey_glm(sc, y1 ~ y2))
  sv_fit <- survey::svyglm(
    y1 ~ y2,
    design = survey::svydesign(ids = ~1, weights = ~wt, data = df)
  )

  .glm_oracle_check(sc_fit, sv_fit, "full sample")
  expect_equal(
    sqrt(stats::vcov(sc_fit)[2L, 2L]),
    0.96036919520,
    tolerance = 1e-8
  )
  # 100 rows, all with a nonzero weight: degf = 100 - 1 (issue #443).
  expect_identical(sc_fit@degf, 99)
})

test_that("survey_glm() nonprob df matches svyglm() with four coefficients", {
  skip_if_not_installed("survey")
  # The residual df is degf - (p - 1), so the gap to the normal quantile
  # grows with p. Whole sample and a 5-row domain, where the residual df is
  # 5 - 1 - 2 = 2 and the t quantile is far from the normal one.
  df <- make_nonprob_domain_frame()
  sc <- as_survey_nonprob(df, weights = wt)
  sc_fit <- suppressWarnings(survey_glm(sc, y1 ~ y2 + g3))
  sv_fit <- survey::svyglm(
    y1 ~ y2 + g3,
    design = survey::svydesign(ids = ~1, weights = ~wt, data = df)
  )
  .glm_oracle_check(sc_fit, sv_fit, "full sample, p = 4")

  pair <- make_nonprob_domain_pair(df, 5L)
  sc_fit <- suppressWarnings(survey_glm(pair$sc, y1 ~ y2 + y3))
  sv_fit <- survey::svyglm(y1 ~ y2 + y3, design = pair$sv)
  .glm_oracle_check(sc_fit, sv_fit, "domain 5, p = 3")
})

test_that("survey_glm() nonprob with replicate weights matches svyglm() df", {
  skip_if_not_installed("survey")
  # JK1 has the same default scale on both sides, so the SEs agree as well
  # as the df. survey::degf() on a svrepdesign is the rank of the replicate
  # weights minus 1, taken before svyglm() drops rows with NA (#399, #443).
  df <- make_survey_data(design = "replicate", type = "JK1", seed = 1L)
  df$y2[c(3L, 20L)] <- NA_real_
  df$dom <- seq_len(nrow(df)) <= 60L
  rw <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rw),
    type = "JK1",
    mse = TRUE
  )
  expect_warning(
    sv <- survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = df[, rw],
      type = "JK1",
      combined.weights = TRUE,
      mse = TRUE
    ),
    "guessing n=number of replicates"
  )

  sc_fit <- survey_glm(sc, y1 ~ y2)
  sv_fit <- survey::svyglm(y1 ~ y2, design = sv)
  .glm_oracle_check(sc_fit, sv_fit, "JK1 full sample")
  expect_identical(sc_fit@degf, length(rw) - 1)

  sc@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  sc_fit <- survey_glm(sc, y1 ~ y2)
  sv_fit <- survey::svyglm(y1 ~ y2, design = subset(sv, dom))
  .glm_oracle_check(sc_fit, sv_fit, "JK1 domain 60 with NA")
})

test_that("survey_glm() nonprob df leaves out a row with an NA weight", {
  # survey cannot build this design, so the count is pinned: 100 rows, one
  # NA weight, which the fit drops, so degf = 99 - 1.
  df <- make_nonprob_domain_frame()
  df$wt[4L] <- NA_real_
  sc <- as_survey_nonprob(df, weights = wt, na_weights = "allow")
  sc_fit <- suppressWarnings(survey_glm(sc, y1 ~ y2))
  expect_identical(sc_fit@degf, 98)
})

test_that("survey_glm() warns on a 2-row nonprob domain with no residual df", {
  # degf = 2 - 1 = 1, minus (p - 1) = 1, leaves 0 residual df.
  df <- make_nonprob_domain_frame()
  pair <- make_nonprob_domain_pair(df, 2L)
  expect_warning(
    sc_fit <- survey_glm(pair$sc, y1 ~ y2),
    class = "surveycore_warning_insufficient_df"
  )
  expect_identical(sc_fit@degf, 1)
})

test_that("get_anova() refuses a nonprob fit with no residual df", {
  # A 4-row domain gives degf 3; y1 ~ y2 + g3 has 4 coefficients, so the
  # residual df is 3 - 3 = 0. survey's regTermTest() returns p = NA here.
  # Before issue #443 the nonprob df was Inf and get_anova() ran.
  df <- make_nonprob_domain_frame()
  pair <- make_nonprob_domain_pair(df, 4L)
  expect_warning(
    sc_fit <- survey_glm(pair$sc, y1 ~ y2 + g3),
    class = "surveycore_warning_insufficient_df"
  )
  expect_error(
    get_anova(sc_fit, method = "Wald"),
    class = "surveycore_error_insufficient_df_for_anova"
  )
})

test_that("glm callers inherit the nonprob domain SE from survey_glm()", {
  skip_if_not_installed("survey")
  # All four fit survey_glm(), so a domain must agree with the matching
  # survey analysis on the same subset() design.
  df <- make_nonprob_domain_frame()
  pair <- make_nonprob_domain_pair(df, 45L)
  sv <- pair$sv

  tt <- suppressWarnings(get_t_test(pair$sc, y1, by = cat))
  st <- survey::svyttest(y1 ~ cat, sv)
  expect_equal(tt$t_stat[[1L]], unname(st$statistic), tolerance = 1e-8)

  dd <- suppressWarnings(get_diffs(pair$sc, y1, treats = cat, variance = "se"))
  sd <- survey::svyglm(y1 ~ cat, design = sv)
  expect_equal(dd$se[[nrow(dd)]], unname(survey::SE(sd)[2L]), tolerance = 1e-8)

  pw <- suppressWarnings(
    get_pairwise(pair$sc, y1, by = g3, variance = "se", pval_adj = "none")
  )
  sp <- survey::svyglm(y1 ~ g3, design = sv)
  expect_equal(pw$se[[1L]], unname(survey::SE(sp)[2L]), tolerance = 1e-8)

  an <- suppressWarnings(
    get_anova(survey_glm(pair$sc, y1 ~ y2 + g3), method = "Wald")
  )
  sa <- survey::regTermTest(
    survey::svyglm(y1 ~ y2 + g3, design = sv),
    ~g3,
    method = "Wald"
  )
  expect_equal(an$statistic[[2L]], as.numeric(sa$Ftest), tolerance = 1e-8)
})

test_that("glm callers take svyglm()'s df for CIs and p-values on nonprob", {
  skip_if_not_installed("survey")
  # Issue #443: each caller uses the df survey uses on the same subset()
  # design, so CI bounds and p-values match, not only the SE.
  df <- make_nonprob_domain_frame()
  pair <- make_nonprob_domain_pair(df, 45L)
  sv <- pair$sv

  # get_t_test() against svyttest(): df = degf - 1 = 43.
  tt <- suppressWarnings(get_t_test(pair$sc, y1, by = cat))
  st <- survey::svyttest(y1 ~ cat, sv)
  expect_equal(tt$df[[1L]], unname(st$parameter), tolerance = 1e-10)
  expect_equal(
    c(tt$ci_low[[1L]], tt$ci_high[[1L]]),
    as.numeric(st$conf.int),
    tolerance = 1e-6
  )
  expect_equal(tt$p_value[[1L]], unname(st$p.value), tolerance = 1e-8)

  # get_diffs() against svyglm(): the treatment row is coefficient 2.
  dd <- suppressWarnings(get_diffs(pair$sc, y1, treats = cat))
  sd <- survey::svyglm(y1 ~ cat, design = sv)
  expect_equal(
    c(dd$ci_low[[2L]], dd$ci_high[[2L]]),
    unname(stats::confint(sd)[2L, ]),
    tolerance = 1e-6
  )
  expect_equal(
    dd$p_value[[2L]],
    unname(summary(sd)$coefficients[2L, "Pr(>|t|)"]),
    tolerance = 1e-8
  )

  # get_pairwise() runs get_t_test() on the rows of each pair, so its oracle
  # is svyttest() on the subset holding levels a and b.
  pw <- suppressWarnings(
    get_pairwise(pair$sc, y1, by = g3, pval_adj = "none")
  )
  sv_ab <- subset(sv, g3 %in% c("a", "b"))
  sv_ab <- stats::update(sv_ab, g3ab = factor(g3, levels = c("a", "b")))
  sp <- survey::svyttest(y1 ~ g3ab, sv_ab)
  expect_equal(
    c(pw$ci_low[[1L]], pw$ci_high[[1L]]),
    as.numeric(sp$conf.int),
    tolerance = 1e-6
  )
  expect_equal(pw$p_value[[1L]], unname(sp$p.value), tolerance = 1e-8)

  # get_anova() against regTermTest(): F on 2 and degf - (p - 1) = 41 df.
  an <- suppressWarnings(
    get_anova(survey_glm(pair$sc, y1 ~ y2 + g3), method = "Wald")
  )
  sa <- survey::regTermTest(
    survey::svyglm(y1 ~ y2 + g3, design = sv),
    ~g3,
    method = "Wald"
  )
  expect_equal(an$ddf[[2L]], as.numeric(sa$ddf), tolerance = 1e-10)
  expect_equal(an$p_value[[2L]], as.numeric(sa$p), tolerance = 1e-8)
})

# Issue #453: the GLM variance on a calibrated Taylor design applies the
# calibration projection, as survey::svyglm() on a calibrate() design does.
.glm_cal_pair <- function(kind) {
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 453L)
  df$g <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$h <- factor(c("u", "v"))[(seq_len(nrow(df)) %% 2L) + 1L]
  df$dom <- df$y2 > -0.5
  sv0 <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  if (kind == "linear") {
    fml <- ~y2
    pop <- c(
      "(Intercept)" = sum(df$wt) * 1.05,
      y2 = sum(df$wt * df$y2) * 1.08
    )
    sv <- survey::calibrate(sv0, fml, pop)
  } else if (kind == "poststrat") {
    fml <- ~g
    tot <- tapply(df$wt, df$g, sum) * c(1.1, 0.95, 1.02)
    pop <- c("(Intercept)" = sum(tot), gb = tot[["b"]], gc = tot[["c"]])
    sv <- survey::calibrate(sv0, fml, pop)
  } else {
    fml <- ~ g + h
    tot <- tapply(df$wt, df$g, sum) * c(1.1, 0.95, 1.02)
    pop <- c(
      "(Intercept)" = sum(tot),
      gb = tot[["b"]],
      gc = tot[["c"]],
      hv = sum(df$wt[df$h == "v"]) * 1.03
    )
    sv <- survey::calibrate(sv0, fml, pop, calfun = "raking")
  }
  df$cal_wt <- stats::weights(sv)
  cd <- as_caldata(df$wt, df$cal_wt / df$wt, stats::model.matrix(fml, df))
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = cal_wt,
    nest = TRUE,
    calibration = list(cd)
  )
  list(sc = sc, sv = sv, dom = df$dom)
}

.expect_glm_cal_match <- function(kind) {
  pair <- .glm_cal_pair(kind)
  .glm_oracle_check(
    survey_glm(pair$sc, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = pair$sv),
    paste(kind, "whole sample")
  )
  d_dom <- pair$sc
  d_dom@data[[SURVEYCORE_DOMAIN_COL]] <- pair$dom
  # A subset of a calibrated survey design keeps the rows outside the
  # domain at weight 0. svyglm() warns twice that the dispersion leaves
  # them out.
  zero_wt <- "observations with zero weight not used"
  expect_warning(
    expect_warning(
      fit_sv_dom <- survey::svyglm(
        y1 ~ g + y2,
        design = subset(pair$sv, dom)
      ),
      zero_wt
    ),
    zero_wt
  )
  .glm_oracle_check(
    survey_glm(d_dom, y1 ~ g + y2),
    fit_sv_dom,
    paste(kind, "domain")
  )
}

test_that("survey_glm() on a calibrated design matches svyglm()", {
  skip_if_not_installed("survey")
  .expect_glm_cal_match("linear")
  .expect_glm_cal_match("poststrat")
})

test_that("survey_glm() on a raked design matches svyglm()", {
  skip_if_not_installed("survey")
  # survey::calibrate(calfun = "raking") loads MASS.
  skip_if_not_installed("MASS")
  .expect_glm_cal_match("raking")
})

test_that("quasibinomial survey_glm() on a calibrated design matches svyglm", {
  skip_if_not_installed("survey")
  pair <- .glm_cal_pair("poststrat")
  # A tight IRLS stop rule on both sides: the two fits pass the weights to
  # glm() on different scales, so their default stops differ by about 1e-6.
  .glm_oracle_check(
    survey_glm(
      pair$sc,
      y3 ~ g + y2,
      family = stats::quasibinomial(),
      control = list(epsilon = 1e-14, maxit = 100)
    ),
    survey::svyglm(
      y3 ~ g + y2,
      design = pair$sv,
      family = stats::quasibinomial(),
      control = stats::glm.control(epsilon = 1e-14, maxit = 100)
    ),
    "poststrat quasibinomial"
  )
})

test_that("get_t_test() on a calibrated design matches svyttest()", {
  skip_if_not_installed("survey")
  pair <- .glm_cal_pair("linear")
  r <- get_t_test(pair$sc, y1, by = h)
  sv <- survey::svyttest(y1 ~ h, pair$sv)
  expect_equal(
    r$estimate,
    sv$estimate[["difference in mean"]],
    tolerance = 1e-10,
    ignore_attr = TRUE
  )
  expect_equal(
    r$t_stat,
    sv$statistic[["t"]],
    tolerance = 1e-8,
    ignore_attr = TRUE
  )
  expect_equal(
    r$p_value,
    sv$p.value[[1L]],
    tolerance = 1e-8,
    ignore_attr = TRUE
  )
})

test_that("survey_glm() refuses a calibrated design with rows removed", {
  skip_if_not_installed("survey")
  # Removing rows leaves @calibration at the full length, so the projection
  # cannot run. Before #453 the fit returned an unprojected SE silently.
  d <- .glm_cal_pair("linear")$sc
  d@data <- d@data[seq(1L, nrow(d@data), by = 2L), ]
  expect_error(
    survey_glm(d, y1 ~ y2),
    class = "surveycore_error_caldata_projection_dimension_mismatch"
  )
})

# Issue #456: survey_glm() passes glm() the weights divided by their mean,
# as svyglm() does, so the deviance, the dispersion and logLik() match.
.expect_glm_scale_outputs <- function(fit_sc, fit_sv, lbl) {
  expect_equal(
    deviance(fit_sc),
    stats::deviance(fit_sv),
    tolerance = 1e-10,
    label = paste("deviance,", lbl)
  )
  expect_equal(
    fit_sc@null_deviance,
    fit_sv$null.deviance,
    tolerance = 1e-10,
    label = paste("null deviance,", lbl)
  )
  expect_equal(
    summary(fit_sc)$dispersion,
    as.numeric(summary(fit_sv)$dispersion),
    tolerance = 1e-10,
    label = paste("dispersion,", lbl)
  )
  expect_warning(
    ll <- logLik(fit_sc),
    class = "surveycore_warning_glm_loglik_not_ml"
  )
  expect_equal(
    ll,
    -stats::deviance(fit_sv) / 2,
    tolerance = 1e-10,
    label = paste("logLik,", lbl)
  )
}

test_that("survey_glm() deviance, dispersion, logLik match svyglm(): Taylor", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 456L)
  df$g <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$dom <- df$y2 > -0.5
  d_sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  d_sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  # svyglm() warns that logLik() is not a likelihood; the oracle is
  # -deviance / 2, which it returns.
  .expect_glm_scale_outputs(
    survey_glm(d_sc, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = d_sv),
    "gaussian whole sample"
  )
  .expect_glm_scale_outputs(
    survey_glm(d_sc, y3 ~ g + y2, family = stats::quasibinomial()),
    survey::svyglm(
      y3 ~ g + y2,
      design = d_sv,
      family = stats::quasibinomial()
    ),
    "quasibinomial whole sample"
  )
  d_dom <- d_sc
  d_dom@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  .expect_glm_scale_outputs(
    survey_glm(d_dom, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = subset(d_sv, dom)),
    "gaussian domain"
  )
})

test_that("survey_glm() deviance and dispersion match svyglm(): BRR", {
  skip_if_not_installed("survey")
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 456L)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  r_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  r_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR",
    mse = FALSE
  )
  fit_sc <- survey_glm(r_sc, y3 ~ y1 + y2, family = stats::quasibinomial())
  fit_sv <- survey::svyglm(
    y3 ~ y1 + y2,
    design = r_sv,
    family = stats::quasibinomial()
  )
  .expect_glm_scale_outputs(fit_sc, fit_sv, "BRR quasibinomial")
  # The replicate refits now normalise their weights and start where
  # svyglm() starts them, so the SEs agree with no tight stop rule.
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("survey_glm() deviance on a full two-phase domain matches svyglm()", {
  skip_if_not_installed("survey")
  # A subset() of a method = "full" two-phase survey design keeps the
  # phase-2 rows outside the domain at weight 0, so svyglm() divides the
  # weights by the domain total over all phase-2 rows.
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 4L,
    design = "twophase",
    seed = 7L
  )
  df$dom <- df$y2 > -0.3
  df$rid <- seq_len(nrow(df))
  ph1 <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  d_sc <- as_survey_twophase(
    ph1,
    ids2 = rid,
    probs2 = phase2_prob,
    subset = subset,
    method = "full"
  )
  d_sc@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  d_sv <- survey::twophase(
    id = list(~psu, ~rid),
    strata = list(~strata, NULL),
    # method = "full" takes no weights: phase 1 enters as 1 / wt.
    probs = list(~ I(1 / wt), ~phase2_prob),
    fpc = list(~fpc, NULL),
    subset = ~subset,
    data = df,
    method = "full"
  )
  zero_wt <- "observations with zero weight not used"
  for (fam in list(stats::gaussian(), stats::quasibinomial())) {
    fml <- if (fam$family == "gaussian") y1 ~ y2 + y3 else y3 ~ y1 + y2
    expect_warning(
      expect_warning(
        fit_sv <- survey::svyglm(fml, design = subset(d_sv, dom), family = fam),
        zero_wt
      ),
      zero_wt
    )
    fit_sc <- survey_glm(d_sc, fml, family = fam)
    .expect_glm_scale_outputs(fit_sc, fit_sv, paste("full", fam$family))
    expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
    expect_equal(
      unname(sqrt(diag(vcov(fit_sc)))),
      as.numeric(survey::SE(fit_sv)),
      tolerance = 1e-8
    )
  }
})

test_that("survey_glm() quasibinomial converges with large weights", {
  skip_if_not_installed("survey")
  # With the raw weights times 10, glm() on this fixture diverges (largest
  # coefficient about 5e15); with the weights divided by their mean it
  # converges, as svyglm() does.
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_ssu = 3L,
    n_strata = 4L,
    seed = 456L
  )
  set.seed(457L)
  df$g <- factor(
    sample(c("a", "b", "c"), nrow(df), TRUE, prob = c(0.5, 0.3, 0.2))
  )
  df$wk <- df$wt * 10
  d_sc <- as_survey(df, ids = psu, strata = strata, weights = wk, nest = TRUE)
  d_sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wk,
    data = df,
    nest = TRUE
  )
  fit_sc <- survey_glm(d_sc, y3 ~ g * group, family = stats::quasibinomial())
  fit_sv <- survey::svyglm(
    y3 ~ g * group,
    design = d_sv,
    family = stats::quasibinomial()
  )
  expect_true(fit_sc@converged)
  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

# Issue #457: AIC() is the design-based AIC of Lumley and Scott (2015), as
# survey:::AIC.svyglm() computes it. AIC.svyglm() refits the null model with
# update(), which calls svyglm() unqualified and evaluates the family by
# name: each block attaches survey for its own run, and the svyglm() calls
# carry the family by value (do.call()).
.expect_glm_aic <- function(fit_sc, fit_sv, lbl) {
  for (nhi in c(TRUE, FALSE)) {
    expect_equal(
      AIC(fit_sc, null_has_intercept = nhi),
      AIC(fit_sv, null_has_intercept = nhi),
      tolerance = 1e-8,
      label = paste("AIC,", lbl, "null_has_intercept =", nhi)
    )
  }
}

test_that("AIC() matches AIC.svyglm() on a Taylor design and a domain", {
  skip_if_not_installed("survey")
  withr::local_package("survey")
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 457L)
  df$g <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$dom <- df$y2 > -0.5
  d_sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  d_sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  d_dom <- d_sc
  d_dom@data[[SURVEYCORE_DOMAIN_COL]] <- df$dom
  for (fam in list(stats::gaussian(), stats::quasibinomial())) {
    fml <- if (fam$family == "gaussian") y1 ~ g + y2 else y3 ~ g + y2
    .expect_glm_aic(
      survey_glm(d_sc, fml, family = fam),
      do.call(survey::svyglm, list(fml, design = d_sv, family = fam)),
      paste(fam$family, "whole sample")
    )
    .expect_glm_aic(
      survey_glm(d_dom, fml, family = fam),
      do.call(
        survey::svyglm,
        list(fml, design = subset(d_sv, dom), family = fam)
      ),
      paste(fam$family, "domain")
    )
  }
  fits_sc <- AIC(
    survey_glm(d_sc, y1 ~ g + y2),
    survey_glm(d_sc, y1 ~ y2)
  )
  fits_sv <- AIC(
    survey::svyglm(y1 ~ g + y2, design = d_sv),
    survey::svyglm(y1 ~ y2, design = d_sv)
  )
  expect_equal(fits_sc, fits_sv, tolerance = 1e-8)
})

test_that("AIC() matches AIC.svyglm() on a calibrated design", {
  skip_if_not_installed("survey")
  withr::local_package("survey")
  pair <- .glm_cal_pair("linear")
  .expect_glm_aic(
    survey_glm(pair$sc, y1 ~ g + y2),
    survey::svyglm(y1 ~ g + y2, design = pair$sv),
    "calibrated gaussian"
  )
  fam <- stats::quasibinomial()
  .expect_glm_aic(
    survey_glm(pair$sc, y3 ~ g + y2, family = fam),
    do.call(survey::svyglm, list(y3 ~ g + y2, design = pair$sv, family = fam)),
    "calibrated quasibinomial"
  )
})

test_that("AIC() matches AIC.svyglm() on a BRR design", {
  skip_if_not_installed("survey")
  withr::local_package("survey")
  df_rep <- make_survey_data(design = "replicate", type = "BRR", seed = 457L)
  repwt_cols <- grep("^repwt_", names(df_rep), value = TRUE)
  r_sc <- as_survey_replicate(
    df_rep,
    weights = wt,
    repweights = tidyselect::all_of(repwt_cols),
    type = "BRR",
    mse = FALSE
  )
  r_sv <- survey::svrepdesign(
    data = df_rep,
    weights = ~wt,
    repweights = df_rep[, repwt_cols],
    type = "BRR",
    mse = FALSE
  )
  for (fam in list(stats::gaussian(), stats::quasibinomial())) {
    fml <- if (fam$family == "gaussian") y1 ~ y2 + y3 else y3 ~ y1 + y2
    .expect_glm_aic(
      survey_glm(r_sc, fml, family = fam),
      do.call(survey::svyglm, list(fml, design = r_sv, family = fam)),
      paste("BRR", fam$family)
    )
  }
})

# Issue #490: residuals() takes the types and the default of
# residuals.svyglm(). The Pearson residual is (y - mu) / sqrt(V(mu)), with
# no weight. With NA rows in the model, svyglm() takes its two weight means
# before and after it drops those rows, so its Pearson residual is ours times
# one constant, sqrt(mean after / mean before), which surveycore does not
# copy. `k` is that constant, computed from the design weights; it is 1 when
# no row is dropped.
.resid_families <- list(
  gaussian = list(family = stats::gaussian(), y = "y1"),
  quasibinomial = list(family = stats::quasibinomial(), y = "y3"),
  quasipoisson = list(family = stats::quasipoisson(), y = "cnt")
)

.resid_frame <- function(df, seed) {
  set.seed(seed)
  df$cnt <- stats::rpois(nrow(df), exp(0.5 + 0.3 * df$y2))
  df$fac <- factor(c("a", "b", "c"))[(seq_len(nrow(df)) %% 3L) + 1L]
  df$x_na <- df$y2
  df$x_na[c(3L, 50L, 77L, 200L)] <- NA
  df$yf <- factor(df$y3, levels = c(0L, 1L), labels = c("lo", "hi"))
  df
}

.expect_glm_resid_match <- function(fit_sc, fit_sv, k, lbl) {
  for (tp in c("deviance", "working", "response", "partial")) {
    expect_equal(
      unname(residuals(fit_sc, type = tp)),
      unname(stats::residuals(fit_sv, type = tp)),
      tolerance = 1e-8,
      label = paste(tp, "residuals,", lbl)
    )
  }
  expect_equal(
    unname(residuals(fit_sc)),
    unname(stats::residuals(fit_sv)),
    tolerance = 1e-8,
    label = paste("default residuals,", lbl)
  )
  # On a calibrated design survey returns every design row for "pearson",
  # with 0 at the rows it dropped for NA.
  r_sv <- unname(stats::residuals(fit_sv, type = "pearson"))
  dropped <- fit_sv$na.action
  if (length(r_sv) > length(fit_sv$y)) {
    expect_identical(r_sv[dropped], rep(0, length(dropped)))
    r_sv <- r_sv[-dropped]
  }
  expect_equal(
    unname(residuals(fit_sc, type = "pearson")) * k,
    r_sv,
    tolerance = 1e-8,
    label = paste("pearson residuals,", lbl)
  )
}

# After the NA drop, a calibrated survey design keeps the dropped rows at
# weight 0, so svyglm()'s mean still divides by the full row count; the
# other designs remove the rows.
.resid_k <- function(w, keep, calibrated) {
  if (calibrated) {
    sqrt(sum(w[keep]) / sum(w))
  } else {
    sqrt(mean(w[keep]) / mean(w))
  }
}

.expect_glm_resid_design <- function(d_sc, d_sv, w, calibrated, lbl) {
  keep <- !is.na(d_sc@data$x_na)
  for (nm in names(.resid_families)) {
    fam <- .resid_families[[nm]]$family
    for (x in c("y2", "x_na")) {
      fml <- stats::as.formula(paste(.resid_families[[nm]]$y, "~ fac +", x))
      k <- if (x == "y2") 1 else .resid_k(w, keep, calibrated)
      .expect_glm_resid_match(
        survey_glm(d_sc, fml, family = fam),
        do.call(survey::svyglm, list(fml, design = d_sv, family = fam)),
        k,
        paste(lbl, nm, x)
      )
    }
  }
}

# The three designs of the residual oracles, as a surveycore and survey pair:
# Taylor, BRR, and a Taylor design post-stratified on `fac`. `w` is the
# weight svyglm() uses; `calibrated` says which form .resid_k() takes.
.resid_pair <- function(kind) {
  if (kind == "BRR") {
    df <- .resid_frame(
      make_survey_data(design = "replicate", type = "BRR", seed = 490L),
      seed = 491L
    )
    rc <- grep("^repwt_", names(df), value = TRUE)
    sc <- as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(rc),
      type = "BRR",
      mse = FALSE
    )
    sv <- survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = df[, rc],
      type = "BRR",
      mse = FALSE
    )
    return(list(sc = sc, sv = sv, w = df$wt, calibrated = FALSE))
  }
  df <- .resid_frame(
    make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 490L),
    seed = if (kind == "Taylor") 490L else 492L
  )
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  if (kind == "Taylor") {
    sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
    return(list(sc = sc, sv = sv, w = df$wt, calibrated = FALSE))
  }
  pop <- data.frame(fac = c("a", "b", "c"), Freq = c(3000, 2500, 2000))
  sv <- survey::postStratify(sv, ~fac, pop)
  df$cal_wt <- stats::weights(sv)
  cd <- as_caldata(
    df$wt,
    df$cal_wt / df$wt,
    stats::model.matrix(~fac, df)
  )
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = cal_wt,
    nest = TRUE,
    calibration = list(cd)
  )
  list(sc = sc, sv = sv, w = df$cal_wt, calibrated = TRUE)
}

test_that("residuals() of every type matches svyglm(): Taylor", {
  skip_if_not_installed("survey")
  p <- .resid_pair("Taylor")
  .expect_glm_resid_design(p$sc, p$sv, p$w, p$calibrated, "Taylor")
})

test_that("residuals() of every type matches svyglm(): BRR", {
  skip_if_not_installed("survey")
  p <- .resid_pair("BRR")
  .expect_glm_resid_design(p$sc, p$sv, p$w, p$calibrated, "BRR")
})

test_that("residuals() of every type matches svyglm(): calibrated", {
  skip_if_not_installed("survey")
  p <- .resid_pair("calibrated")
  .expect_glm_resid_design(p$sc, p$sv, p$w, p$calibrated, "calibrated")
})

# Issue #536: with na.action = na.exclude, survey_glm() fits as svyglm()
# does, and residuals(), fitted() and predict() pad the dropped rows with
# NA, as stats does. svyglm() pads its residuals and fitted values too, so
# those are compared with it. Three are compared with the na.omit fits
# instead. predict.svyglm() returns the kept rows only. On a calibrated
# design residuals.svyglm() pads the Pearson residual twice, so summary()
# of that svyglm() fit stops with "incorrect length for 'group'"; the df,
# intervals and p-values are checked against the na.omit svyglm() fit, whose
# coefficients and SEs the na.exclude fit equals.
.expect_glm_na_exclude <- function(pair, lbl) {
  dropped <- which(is.na(pair$sc@data$x_na))
  for (nm in c("gaussian", "quasibinomial")) {
    fam <- .resid_families[[nm]]$family
    fml <- stats::as.formula(paste(.resid_families[[nm]]$y, "~ fac + x_na"))
    l <- paste(lbl, nm)
    fit_ex <- survey_glm(
      pair$sc,
      fml,
      family = fam,
      na.action = stats::na.exclude
    )
    fit_om <- survey_glm(pair$sc, fml, family = fam)
    fit_sv <- do.call(
      survey::svyglm,
      list(fml, design = pair$sv, family = fam, na.action = stats::na.exclude)
    )
    fit_sv_om <- do.call(
      survey::svyglm,
      list(fml, design = pair$sv, family = fam)
    )
    expect_equal(
      unname(stats::coef(fit_ex)),
      unname(stats::coef(fit_sv)),
      tolerance = 1e-10,
      label = paste("coef,", l)
    )
    expect_equal(
      unname(sqrt(diag(stats::vcov(fit_ex)))),
      as.numeric(survey::SE(fit_sv)),
      tolerance = 1e-8,
      label = paste("se,", l)
    )
    .glm_oracle_check(fit_ex, fit_sv_om, l)
    for (tp in c("deviance", "working", "response")) {
      expect_equal(
        unname(residuals(fit_ex, type = tp)),
        unname(stats::residuals(fit_sv, type = tp)),
        tolerance = 1e-8,
        label = paste(tp, "residuals,", l)
      )
    }
    expect_equal(
      unname(fitted(fit_ex)),
      unname(stats::fitted(fit_sv)),
      tolerance = 1e-10,
      label = paste("fitted,", l)
    )
    r_p <- residuals(fit_ex, type = "pearson")
    expect_identical(
      unname(which(is.na(r_p))),
      dropped,
      label = paste("pearson", l)
    )
    expect_equal(
      unname(r_p[-dropped]),
      unname(residuals(fit_om, type = "pearson")),
      tolerance = 1e-12,
      label = paste("pearson residuals,", l)
    )
    r_part <- residuals(fit_ex, type = "partial")
    r_part_om <- residuals(fit_om, type = "partial")
    attr(r_part_om, "constant") <- NULL
    expect_identical(unname(which(is.na(r_part[, 1L]))), dropped)
    # The na.omit matrix carries a "constant" attribute and the na.exclude
    # one does not, as with stats::glm(): napredict() rebuilds the matrix.
    # The attribute is removed above, so only the values are compared.
    expect_equal(
      unname(r_part[-dropped, , drop = FALSE]),
      unname(r_part_om),
      tolerance = 1e-12,
      label = paste("partial residuals,", l)
    )
    for (tp in c("link", "response")) {
      p_ex <- predict(fit_ex, type = tp, se_fit = TRUE)
      p_om <- predict(fit_om, type = tp, se_fit = TRUE)
      expect_identical(unname(which(is.na(p_ex$fit))), dropped)
      expect_identical(unname(which(is.na(p_ex$se_fit))), dropped)
      expect_equal(
        unname(p_ex$fit[-dropped]),
        unname(p_om$fit),
        tolerance = 1e-12,
        label = paste(tp, "predict,", l)
      )
      expect_equal(
        unname(p_ex$se_fit[-dropped]),
        unname(p_om$se_fit),
        tolerance = 1e-12,
        label = paste(tp, "predict SE,", l)
      )
    }
    expect_identical(stats::nobs(fit_ex), stats::nobs(fit_om))
  }
}

test_that("survey_glm() with na.exclude matches svyglm(): Taylor", {
  skip_if_not_installed("survey")
  .expect_glm_na_exclude(.resid_pair("Taylor"), "Taylor")
})

test_that("survey_glm() with na.exclude matches svyglm(): BRR", {
  skip_if_not_installed("survey")
  .expect_glm_na_exclude(.resid_pair("BRR"), "BRR")
})

test_that("survey_glm() with na.exclude matches svyglm(): calibrated", {
  skip_if_not_installed("survey")
  .expect_glm_na_exclude(.resid_pair("calibrated"), "calibrated")
})

# Issue #537: a two-level factor response is coded 0/1 by the fit, and the
# response residual is that 0/1 value minus the fitted mean, as in
# residuals.svyglm(). The x_na model also pads the dropped rows with NA.
.expect_glm_factor_response <- function(pair, lbl) {
  for (x in c("y2", "x_na")) {
    fml <- stats::as.formula(paste("yf ~ fac +", x))
    na_act <- if (x == "x_na") stats::na.exclude else stats::na.omit
    l <- paste(lbl, x)
    fit_sc <- survey_glm(
      pair$sc,
      fml,
      family = stats::quasibinomial(),
      na.action = na_act
    )
    fit_sv <- do.call(
      survey::svyglm,
      list(
        fml,
        design = pair$sv,
        family = stats::quasibinomial(),
        na.action = na_act
      )
    )
    r_sc <- residuals(fit_sc, type = "response")
    r_sv <- stats::residuals(fit_sv, type = "response")
    expect_identical(
      unname(which(is.na(r_sc))),
      unname(which(is.na(r_sv))),
      label = l
    )
    expect_equal(
      unname(r_sc),
      unname(r_sv),
      tolerance = 1e-8,
      label = paste("response residuals,", l)
    )
  }
}

test_that("response residuals match svyglm(), factor response: Taylor", {
  skip_if_not_installed("survey")
  .expect_glm_factor_response(.resid_pair("Taylor"), "Taylor")
})

test_that("response residuals match svyglm(), factor response: BRR", {
  skip_if_not_installed("survey")
  .expect_glm_factor_response(.resid_pair("BRR"), "BRR")
})

test_that("response residuals match svyglm(), factor response: calibrated", {
  skip_if_not_installed("survey")
  .expect_glm_factor_response(.resid_pair("calibrated"), "calibrated")
})

# ===========================================================================
# Replicate refits on a model matrix built once (speed-profile step 3)
# ===========================================================================

# A BRR pair with a count response, an exposure for an offset and two NA
# rows in y2, which na.omit drops before the replicate refits.
.offset_rep_pair <- function() {
  df <- make_survey_data(design = "replicate", type = "BRR", seed = 548L)
  withr::with_seed(548L, {
    df$ex <- stats::runif(nrow(df), 1, 3)
    df$cnt <- stats::rpois(nrow(df), lambda = df$ex * exp(0.3 * df$y2))
  })
  df$y2[c(3L, 9L)] <- NA
  rc <- grep("^repwt_", names(df), value = TRUE)
  list(
    sc = as_survey_replicate(
      df,
      weights = wt,
      repweights = tidyselect::all_of(rc),
      type = "BRR",
      mse = FALSE
    ),
    sv = survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = df[, rc],
      type = "BRR",
      mse = FALSE
    )
  )
}

test_that("replicate poisson fit with an offset matches svyglm() SEs", {
  skip_if_not_installed("survey")
  pair <- .offset_rep_pair()
  fml <- cnt ~ y2 + y3 + offset(log(ex))
  fit_sc <- survey_glm(pair$sc, fml, family = stats::poisson())
  fit_sv <- survey::svyglm(fml, design = pair$sv, family = stats::poisson())
  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("replicate gaussian fit with an offset matches svyglm() SEs", {
  skip_if_not_installed("survey")
  pair <- .offset_rep_pair()
  fml <- y1 ~ y2 + group + offset(2 * ex)
  fit_sc <- survey_glm(pair$sc, fml)
  fit_sv <- survey::svyglm(fml, design = pair$sv)
  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("replicate fit with negative replicate weights matches svyglm()", {
  # Some ACS replicate weights are negative. glm.fit() leaves those rows
  # out of a refit, as svyglm() does; stats::glm() rejected the weights,
  # and the replicate got zero deviation.
  skip_if_not_installed("survey")
  a <- as.data.frame(acs_pums_wy)
  rc <- paste0("pwgtp", 1:80)
  a$pwgtp5 <- as.double(a$pwgtp5)
  a[1:3, "pwgtp5"] <- -20
  a[4L, "pwgtp9"] <- -5L
  d_sc <- as_survey_replicate(
    a,
    weights = pwgtp,
    repweights = tidyselect::all_of(rc),
    type = "successive-difference",
    mse = TRUE
  )
  d_sv <- survey::svrepdesign(
    data = a,
    weights = ~pwgtp,
    repweights = a[, rc],
    type = "successive-difference",
    mse = TRUE
  )
  fit_sc <- survey_glm(d_sc, agep ~ sex)
  # The survey side fits the gaussian model as quasi(identity, constant):
  # the same coefficients and replicate SEs. gaussian()'s aic() takes
  # log() of the weights, and glm.fit() in R 4.6 passes it the negative
  # ones and warns; R-devel (PR#16008) leaves them out. quasi()'s aic()
  # reads no weights, so no R version warns.
  fit_sv <- survey::svyglm(
    agep ~ sex,
    design = d_sv,
    family = stats::quasi(link = "identity", variance = "constant")
  )
  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that("replicate fit on a 1-d array response matches a vector response", {
  df <- make_survey_data(design = "replicate", type = "BRR", seed = 553L)
  rc <- grep("^repwt_", names(df), value = TRUE)
  df_arr <- df
  df_arr$y1 <- array(df$y1)
  build <- function(x) {
    as_survey_replicate(
      x,
      weights = wt,
      repweights = tidyselect::all_of(rc),
      type = "BRR"
    )
  }
  fit_vec <- survey_glm(build(df), y1 ~ y2)
  fit_arr <- survey_glm(build(df_arr), y1 ~ y2)
  expect_equal(vcov(fit_arr), vcov(fit_vec), tolerance = 1e-8)
})

# ===========================================================================
# Gaussian replicate refits as one least-squares solve (speed-profile step 8)
# ===========================================================================

# quasi(identity, constant) is the gaussian model on the stats::glm.fit()
# path, so the two fits must give the same replicate variance.
.expect_wls_matches_glm_fit <- function(design, fml, lbl) {
  fit_g <- survey_glm(design, fml)
  fit_q <- survey_glm(
    design,
    fml,
    family = stats::quasi(link = "identity", variance = "constant")
  )
  expect_equal(coef(fit_g), coef(fit_q), tolerance = 1e-10, label = lbl)
  expect_equal(vcov(fit_g), vcov(fit_q), tolerance = 1e-8, label = lbl)
}

test_that("gaussian replicate variance matches the glm.fit() path: BRR", {
  pair <- .offset_rep_pair()
  .expect_wls_matches_glm_fit(
    pair$sc,
    y1 ~ y2 + group + offset(2 * ex),
    "BRR offset"
  )
})

test_that("gaussian replicate variance matches the glm.fit() path: domain", {
  pair <- .offset_rep_pair()
  d <- pair$sc
  d@data[[SURVEYCORE_DOMAIN_COL]] <- d@data$y3 == 1L
  .expect_wls_matches_glm_fit(d, y1 ~ y2 + group, "BRR domain")
})

test_that("gaussian replicate variance matches the glm.fit() path: JK1", {
  # Replicate k gives the rows of PSU k weight 0, as JK1 drops a PSU, so
  # every refit has zero-weight rows.
  df <- make_survey_data(design = "replicate", type = "JK1", seed = 551L)
  rc <- grep("^repwt_", names(df), value = TRUE)
  psus <- unique(df$psu)
  for (k in seq_along(rc)) {
    df[df$psu == psus[[k]], rc[[k]]] <- 0
  }
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "JK1",
    mse = TRUE
  )
  expect_true(any(as.matrix(df[, rc]) == 0))
  .expect_wls_matches_glm_fit(d, y1 ~ y2 + y3 + group, "JK1")
})

test_that("gaussian replicate fit matches svyglm() SEs: JK1, mse = FALSE", {
  skip_if_not_installed("survey")
  df <- make_survey_data(design = "replicate", type = "JK1", seed = 552L)
  rc <- grep("^repwt_", names(df), value = TRUE)
  d_sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "JK1",
    mse = FALSE
  )
  expect_warning(
    d_sv <- survey::svrepdesign(
      data = df,
      weights = ~wt,
      repweights = df[, rc],
      type = "JK1",
      mse = FALSE
    ),
    "guessing n=number of replicates"
  )
  fit_sc <- survey_glm(d_sc, y1 ~ y2 + y3 + group)
  fit_sv <- survey::svyglm(y1 ~ y2 + y3 + group, design = d_sv)
  expect_equal(coef(fit_sc), coef(fit_sv), tolerance = 1e-10)
  expect_equal(
    unname(sqrt(diag(vcov(fit_sc)))),
    as.numeric(survey::SE(fit_sv)),
    tolerance = 1e-8
  )
})

test_that(".glm_wls_refit() matches glm.fit() on an aliased column", {
  # A replicate whose positive-weight rows all share one level of a factor
  # leaves that factor's column all zero. The public API cannot build it:
  # survey_glm() aborts on a singular full-sample fit.
  x <- cbind(1, x1 = c(1, 2, 3, 4, 5, 6), lvl = c(0, 0, 0, 1, 1, 1))
  y <- c(1.2, 2.1, 2.9, 4.2, 5.1, 5.8)
  w <- c(0.2, 0.3, 0.5, 0, 0, 0)
  ref <- stats::glm.fit(x, y, weights = w, start = c(0, 1, 0))
  got <- .glm_wls_refit(x, y, w, NULL, 1e-11)
  expect_identical(is.na(got), is.na(ref$coefficients))
  expect_equal(got, ref$coefficients, tolerance = 1e-10)
})

test_that(".glm_wls_refit() returns NULL where glm.fit() raises an error", {
  # The validator rejects a replicate weight that is not finite, but a
  # replicate with weight 0 on every fitting row gives NaN after the
  # division by its sum.
  x <- cbind(1, x1 = c(1, 2, 3, 4))
  y <- c(1, 2, 2, 4)
  for (w in list(c(NA, 0.2, 0.4, 0.4), rep(0, 4) / 0, c(Inf, -Inf, 1, 1))) {
    expect_error(stats::glm.fit(x, y, weights = w, start = c(0, 1)))
    expect_null(.glm_wls_refit(x, y, w, NULL, 1e-11))
  }
})

test_that(".glm_wls_refit() drops negative-weight rows as glm.fit() does", {
  x <- cbind(1, x1 = c(1, 2, 3, 4, 5))
  y <- c(1, 2, 2, 4, 6)
  w <- c(0.5, -0.1, 0.3, 0.3, 0.2)
  # quasi(identity, constant) gives the gaussian coefficients, and its
  # aic() takes no log() of the negative weight, which warns in R 4.6.
  ref <- stats::glm.fit(
    x,
    y,
    weights = w,
    start = c(0, 1),
    family = stats::quasi(link = "identity", variance = "constant")
  )
  got <- .glm_wls_refit(x, y, w, NULL, 1e-11)
  expect_equal(got, ref$coefficients, tolerance = 1e-10)
})

test_that("gaussian replicate variance matches glm.fit(): negative weights", {
  a <- as.data.frame(acs_pums_wy)
  rc <- paste0("pwgtp", 1:80)
  a$pwgtp5 <- as.double(a$pwgtp5)
  a[1:3, "pwgtp5"] <- -20
  a[4L, "pwgtp9"] <- -5L
  d <- as_survey_replicate(
    a,
    weights = pwgtp,
    repweights = tidyselect::all_of(rc),
    type = "successive-difference",
    mse = TRUE
  )
  .expect_wls_matches_glm_fit(d, agep ~ sex + wkhp, "negative weights")
})

# The least-squares solve as a mock that stops, so a call shows which path
# ran without a test on a computed variance.
.local_wls_refit_stops <- function(env = parent.frame()) {
  testthat::local_mocked_bindings(
    .glm_wls_refit = function(...) stop("least-squares path ran"),
    .glm_wls_refit_all = function(...) stop("least-squares path ran"),
    .env = env
  )
}

test_that("gaussian replicate fit with maxit = 1 keeps the glm.fit() path", {
  # With maxit = 1 glm.fit() stops before its convergence check passes;
  # the least-squares solve would converge, so the paths would differ.
  pair <- .offset_rep_pair()
  fml <- y1 ~ y2 + group
  q_fam <- stats::quasi(link = "identity", variance = "constant")
  ctl <- list(maxit = 1L)
  fit_q <- survey_glm(pair$sc, fml, family = q_fam, control = ctl, quiet = TRUE)
  .local_wls_refit_stops()
  expect_error(survey_glm(pair$sc, fml), "least-squares path ran")
  fit_g <- survey_glm(pair$sc, fml, control = ctl, quiet = TRUE)
  expect_equal(vcov(fit_g), vcov(fit_q), tolerance = 1e-8)
})

# A full-sample gaussian fit on the BRR pair, with a control list that
# glm.control() in R 4.6 cannot build: R > 4.6 adds tol and wtol.
.rep_vcov_with_control <- function(...) {
  d <- .offset_rep_pair()$sc
  dat <- survey_data(d)
  fit <- stats::glm(y1 ~ y3, data = dat, weights = wt / mean(wt))
  fit$control <- utils::modifyList(fit$control, list(...))
  .glm_replicate_vcov(fit, d, seq_len(nrow(dat)), NULL)
}

test_that("gaussian replicate fit with wtol > 0 keeps the glm.fit() path", {
  .local_wls_refit_stops()
  expect_error(.rep_vcov_with_control(wtol = 0), "least-squares path ran")
  expect_no_error(.rep_vcov_with_control(wtol = 1e-6))
})

test_that("gaussian replicate fit passes control$tol to the solve", {
  # Both solves record the tolerance; the cross-product solve leaves every
  # replicate to the per-replicate one.
  seen <- NULL
  testthat::local_mocked_bindings(
    .glm_wls_refit_all = function(x, y, w, offset, r_full, tol) {
      seen <<- c(seen, tol)
      matrix(NA_real_, ncol(w), ncol(x))
    },
    .glm_wls_refit = function(x, y, w, offset, tol) {
      seen <<- c(seen, tol)
      NULL
    }
  )
  .rep_vcov_with_control(tol = 1e-5)
  expect_identical(unique(seen), 1e-5)
  seen <- NULL
  .rep_vcov_with_control(epsilon = 1e-6, tol = NULL)
  expect_identical(unique(seen), min(1e-7, 1e-6 / 1000))
})

test_that("a replicate with weight 0 on every domain row gets zero deviation", {
  # Replicate k gives the rows of PSU k weight 0, and the domain is PSU 1,
  # so replicate 1 divides its weights by a sum of 0. glm.fit() raises an
  # error on the NaN weights and the least-squares solve returns NULL; on
  # both paths that replicate gets zero deviation.
  df <- make_survey_data(design = "replicate", type = "JK1", seed = 557L)
  rc <- grep("^repwt_", names(df), value = TRUE)
  psus <- unique(df$psu)
  for (k in seq_along(rc)) {
    df[df$psu == psus[[k]], rc[[k]]] <- 0
  }
  d <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "JK1",
    mse = TRUE
  )
  d@data[[SURVEYCORE_DOMAIN_COL]] <- df$psu == psus[[1L]]
  w1 <- df[df$psu == psus[[1L]], rc[[1L]]]
  expect_true(all(w1 == 0))
  .expect_wls_matches_glm_fit(d, y1 ~ y2, "1-PSU domain")
})

# ---------------------------------------------------------------------------
# Speed routes (step G1): oracle blocks for the gaussian replicate solve
# from one cross product and the Taylor meat on PSU totals.
# ---------------------------------------------------------------------------

test_that("gaussian bootstrap fit with a factor, an offset and NA rows matches svyglm()", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 571L)
  df$y2[c(5L, 17L)] <- NA
  upsu <- unique(df$psu)
  mult <- withr::with_seed(
    571L,
    matrix(stats::rexp(length(upsu) * 30L), ncol = 30L)
  )
  idx <- match(df$psu, upsu)
  for (r in seq_len(30L)) {
    df[[paste0("rep_", r)]] <- df$wt * mult[idx, r]
  }
  d_sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::starts_with("rep_"),
    type = "bootstrap",
    mse = TRUE
  )
  d_sv <- survey::svrepdesign(
    data = df,
    weights = ~wt,
    repweights = "rep_",
    type = "bootstrap",
    combined.weights = TRUE,
    mse = TRUE
  )
  fml <- y1 ~ y2 + group + offset(0.5 * y3)
  .glm_oracle_check(
    survey_glm(d_sc, fml),
    survey::svyglm(fml, design = d_sv),
    "bootstrap offset"
  )
})

test_that("gaussian Taylor fit with a lonely PSU and an FPC matches svyglm() under adjust", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  df <- make_survey_data(n = 300L, n_psu = 30L, n_strata = 5L, seed = 572L)
  df$strata[df$psu == df$psu[[1L]]] <- 99L
  df$pop <- stats::ave(df$wt, df$strata, FUN = function(v) 10 * length(v))
  d_sc <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = pop,
    nest = TRUE
  )
  d_sv <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    fpc = ~pop,
    nest = TRUE,
    data = df
  )
  fml <- y1 ~ y2 + y3 + group
  .glm_oracle_check(
    survey_glm(d_sc, fml),
    survey::svyglm(fml, design = d_sv),
    "Taylor lonely adjust"
  )
})
