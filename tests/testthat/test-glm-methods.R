# tests/testthat/test-glm-methods.R
#
# Tests for S3 methods on survey_glm_fit — PR 3 scope (feature/glm-methods)
# Item 17 (print(clean(fit)) snapshot) deferred to PR 4.
#
# Spec reference: plans/spec-phase-2.md §V, §9.2
# Error classes:  plans/error-messages.md (surveycore_error_predict_no_fit,
#                 surveycore_error_invalid_conf_level)

library(surveycore)

# ── Shared fixtures ────────────────────────────────────────────────────────────

.glm_taylor <- function(seed = 1L) {
  df <- make_survey_data(n = 200L, n_psu = 20L, n_strata = 4L, seed = seed)
  as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
}

.glm_srs <- function(seed = 1L) {
  df <- make_survey_data(n = 200L, seed = seed)
  as_survey(df, weights = wt)
}

# Basic gaussian fit used across most tests
.fit_gaussian <- function() {
  survey_glm(.glm_taylor(), y1 ~ y2 + y3)
}

# Binomial fit used for residuals / response-scale tests
.fit_binomial <- function() {
  d <- .glm_taylor()
  survey_glm(d, y3 ~ y2, family = binomial())
}

# Helper: replace fit_ with NULL (simulates post-deserialization state)
.strip_fit <- function(fit) {
  fit@fit_ <- NULL
  fit
}

# ---------------------------------------------------------------------------
# Item 1: print()
# ---------------------------------------------------------------------------

test_that("print.survey_glm_fit() returns invisible(x)", {
  fit <- .fit_gaussian()
  result <- withVisible(print(fit))
  expect_false(result$visible)
  expect_true(S7::S7_inherits(result$value, survey_glm_fit))
})

test_that("print.survey_glm_fit() snapshot matches expected format", {
  fit <- .fit_gaussian()
  expect_snapshot(print(fit))
})

# ---------------------------------------------------------------------------
# Item 2: summary()
# ---------------------------------------------------------------------------

test_that("summary.survey_glm_fit() returns survey_glm_summary class", {
  fit <- .fit_gaussian()
  s <- summary(fit)
  expect_true(inherits(s, "survey_glm_summary"))
  expect_type(s, "list")
})

test_that("survey_glm_summary has all required fields", {
  fit <- .fit_gaussian()
  s <- summary(fit)
  expected_fields <- c(
    "coefficients",
    "deviance",
    "null_deviance",
    "df_residual",
    "df_null",
    "dispersion",
    "family",
    "call",
    "design_type",
    "degf"
  )
  expect_true(all(expected_fields %in% names(s)))
})

test_that("survey_glm_summary$coefficients is a p x 4 named matrix", {
  fit <- .fit_gaussian()
  s <- summary(fit)
  coef_mat <- s$coefficients
  p <- length(fit@coefficients)
  expect_true(is.matrix(coef_mat))
  expect_identical(dim(coef_mat), c(p, 4L))
  expect_identical(
    colnames(coef_mat),
    c("Estimate", "Std. Error", "t value", "Pr(>|t|)")
  )
  expect_identical(rownames(coef_mat), names(fit@coefficients))
})

# Item 2a: print(summary(fit)) snapshot
test_that("print.survey_glm_summary() returns invisible(x)", {
  fit <- .fit_gaussian()
  s <- summary(fit)
  result <- withVisible(print(s))
  expect_false(result$visible)
  expect_identical(result$value, s)
})

test_that("print.survey_glm_summary() snapshot matches expected format", {
  fit <- .fit_gaussian()
  expect_snapshot(print(summary(fit)))
})

# Item 2b: summary() with fit_ = NULL
test_that("summary() with fit_ = NULL errors with surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    summary(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, summary(fit_null))
})

# ---------------------------------------------------------------------------
# Item 3: coef()
# ---------------------------------------------------------------------------

test_that("coef() returns fit@coefficients (identical)", {
  fit <- .fit_gaussian()
  expect_identical(coef(fit), fit@coefficients)
})

test_that("coef() returns a named numeric vector", {
  fit <- .fit_gaussian()
  expect_type(coef(fit), "double")
  expect_false(is.null(names(coef(fit))))
})

# ---------------------------------------------------------------------------
# Item 4: vcov()
# ---------------------------------------------------------------------------

test_that("vcov() returns fit@vcov (identical)", {
  fit <- .fit_gaussian()
  expect_identical(vcov(fit), fit@vcov)
})

test_that("vcov() row and column names match coefficient names", {
  fit <- .fit_gaussian()
  coef_names <- names(fit@coefficients)
  expect_identical(rownames(vcov(fit)), coef_names)
  expect_identical(colnames(vcov(fit)), coef_names)
})

# ---------------------------------------------------------------------------
# Item 5: predict(newdata = NULL) — response scale
# ---------------------------------------------------------------------------

test_that("predict(fit) returns fitted values on response scale", {
  fit <- .fit_gaussian()
  preds <- predict(fit)
  expect_type(preds, "double")
  expect_equal(length(preds), length(fit@fitted_values))
  # predict.glm() returns a named vector; @fitted_values is unnamed
  expect_equal(unname(preds), fit@fitted_values)
})

# Item 5a: predict(type = "link") — differs from response for binomial
test_that("predict(fit, type = 'link') returns link-scale fitted values", {
  fit_bin <- .fit_binomial()
  resp_preds <- predict(fit_bin, type = "response")
  link_preds <- predict(fit_bin, type = "link")
  # For binomial logit: link values are log-odds, response values are probs
  expect_true(any(resp_preds != link_preds))
  # Response is in (0, 1) for binomial
  expect_true(all(resp_preds > 0 & resp_preds < 1))
})

# ---------------------------------------------------------------------------
# Item 6: predict(newdata = df)
# ---------------------------------------------------------------------------

test_that("predict(fit, new_data = df) returns correct length vector", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2 + y3)
  nd <- d@data[1:10, ]
  preds <- predict(fit, new_data = nd)
  expect_type(preds, "double")
  expect_equal(length(preds), 10L)
})

# Item 6a: predict(type = "terms") returns matrix
test_that("predict(fit, type = 'terms') returns a matrix", {
  fit <- .fit_gaussian()
  terms_preds <- predict(fit, type = "terms")
  expect_true(is.matrix(terms_preds))
  # Number of columns equals number of non-intercept terms
  expect_gt(ncol(terms_preds), 0L)
})

# Item 6b: predict(se_fit = TRUE) uses the design-based vcov (#454)
test_that("predict(se_fit = TRUE) link SE is sqrt(diag(X V X'))", {
  d <- .glm_taylor()
  d@data$g <- factor(c("a", "b", "c"))[(seq_len(nrow(d@data)) %% 3L) + 1L]
  fit <- survey_glm(d, y1 ~ g + y2)
  nd <- d@data[c(1:5, 40L), ]
  res <- predict(fit, new_data = nd, type = "link", se_fit = TRUE)
  x <- stats::model.matrix(~ g + y2, nd)
  expect_equal(
    unname(res$se_fit),
    sqrt(unname(rowSums((x %*% vcov(fit)) * x))),
    tolerance = 1e-12
  )
  expect_identical(names(res$se_fit), names(res$fit))
  # The model-based SE of the inner glm differs.
  glm_se <- stats::predict.glm(fit@fit_, nd, type = "link", se.fit = TRUE)
  expect_false(isTRUE(all.equal(res$se_fit, glm_se$se.fit)))
})

test_that("predict(se_fit = TRUE) response SE applies the delta method", {
  fit <- .fit_binomial()
  nd <- fit@design@data[1:6, ]
  link <- predict(fit, new_data = nd, type = "link", se_fit = TRUE)
  resp <- predict(fit, new_data = nd, type = "response", se_fit = TRUE)
  mu_eta <- stats::binomial()$mu.eta(link$fit)
  expect_equal(resp$se_fit, link$se_fit * mu_eta, tolerance = 1e-12)
})

test_that("predict(se_fit = TRUE) with no new_data covers the fitted rows", {
  fit <- .fit_gaussian()
  res <- predict(fit, type = "link", se_fit = TRUE)
  x <- stats::model.matrix(fit)
  expect_length(res$se_fit, nobs(fit))
  expect_equal(
    unname(res$se_fit),
    sqrt(unname(rowSums((x %*% vcov(fit)) * x))),
    tolerance = 1e-12
  )
})

test_that("predict(se_fit = TRUE) keeps NA rows of new_data in place", {
  fit <- .fit_gaussian()
  nd <- fit@design@data[1:5, ]
  nd$y2[2L] <- NA
  res <- predict(fit, new_data = nd, se_fit = TRUE)
  expect_length(res$se_fit, 5L)
  expect_identical(unname(which(is.na(res$se_fit))), 2L)
  expect_identical(unname(which(is.na(res$fit))), 2L)
  # na.omit drops the row from both.
  res_omit <- predict(fit, new_data = nd, se_fit = TRUE, na_action = na.omit)
  expect_length(res_omit$se_fit, 4L)
  expect_identical(names(res_omit$se_fit), names(res_omit$fit))
})

test_that("predict(se_fit = TRUE) aligns SE and fit under na.exclude", {
  fit <- .fit_gaussian()
  nd <- fit@design@data[1:6, ]
  nd$y2[2L] <- NA
  for (ty in c("link", "response")) {
    res <- predict(
      fit,
      new_data = nd,
      type = ty,
      se_fit = TRUE,
      na_action = na.exclude
    )
    expect_identical(names(res$se_fit), names(res$fit))
    expect_false(anyNA(res$se_fit))
  }
  res_t <- predict(
    fit,
    new_data = nd,
    type = "terms",
    se_fit = TRUE,
    na_action = na.exclude
  )
  expect_identical(dim(res_t$se_fit), dim(res_t$fit))
})

test_that("predict(se_fit = TRUE) reads a partial type as predict.glm() does", {
  fit <- .fit_binomial()
  nd <- fit@design@data[1:4, ]
  expect_identical(
    predict(fit, new_data = nd, type = "resp", se_fit = TRUE),
    predict(fit, new_data = nd, type = "response", se_fit = TRUE)
  )
  expect_identical(
    predict(fit, new_data = nd, type = "ter", se_fit = TRUE),
    predict(fit, new_data = nd, type = "terms", se_fit = TRUE)
  )
})

test_that("predict(type = 'terms', se_fit = TRUE) uses the design vcov", {
  d <- .glm_taylor()
  d@data$g <- factor(c("a", "b", "c"))[(seq_len(nrow(d@data)) %% 3L) + 1L]
  fit <- survey_glm(d, y1 ~ g + y2)
  nd <- d@data[1:4, ]
  res <- predict(fit, new_data = nd, type = "terms", se_fit = TRUE)
  expect_identical(dim(res$se_fit), dim(res$fit))
  expect_identical(dimnames(res$se_fit), dimnames(res$fit))
  # Columns centred at the fit's model-matrix means, as predict.lm() does.
  xc <- sweep(
    stats::model.matrix(~ g + y2, nd),
    2L,
    colMeans(stats::model.matrix(fit))
  )
  v <- vcov(fit)
  g_cols <- c("gb", "gc")
  expect_equal(
    unname(res$se_fit[, "g"]),
    sqrt(unname(rowSums(
      (xc[, g_cols] %*% v[g_cols, g_cols]) * xc[, g_cols]
    ))),
    tolerance = 1e-12
  )
  expect_equal(
    unname(res$se_fit[, "y2"]),
    abs(unname(xc[, "y2"])) * sqrt(v["y2", "y2"]),
    tolerance = 1e-12
  )
})

# ---------------------------------------------------------------------------
# Item 7: predict() with NULL fit_
# ---------------------------------------------------------------------------

test_that("predict() with fit_ = NULL errors with surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    predict(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, predict(fit_null))
})

# ---------------------------------------------------------------------------
# Item 8: fitted()
# ---------------------------------------------------------------------------

test_that("fitted() returns object@fitted_values", {
  fit <- .fit_gaussian()
  expect_identical(fitted(fit), fit@fitted_values)
})

test_that("fitted() values numerically equal predict(fit) values", {
  fit <- .fit_gaussian()
  # predict.glm() returns a named vector; fitted() returns unnamed @fitted_values
  expect_equal(unname(predict(fit)), fitted(fit))
})

# ---------------------------------------------------------------------------
# Item 9: residuals(type = "response")
# ---------------------------------------------------------------------------

test_that("residuals(type = 'response') returns y - fitted_values", {
  fit <- .fit_gaussian()
  resids <- residuals(fit, type = "response")
  y <- stats::model.response(stats::model.frame(fit@fit_))
  expect_equal(unname(resids), as.numeric(y - fit@fitted_values))
})

# ---------------------------------------------------------------------------
# Item 10: residuals(type = "working")
# ---------------------------------------------------------------------------

test_that("residuals(type = 'working') returns fit@residuals", {
  fit <- .fit_gaussian()
  expect_equal(residuals(fit, type = "working"), fit@residuals)
})

# ---------------------------------------------------------------------------
# Item 11: residuals(type = "pearson")
# ---------------------------------------------------------------------------

test_that("residuals(type = 'pearson') is (y - mu) / sqrt(V(mu)), unweighted", {
  # Issue #490: the weight does not enter, as in residuals.svyglm().
  fit_bin <- .fit_binomial()
  y <- unname(fit_bin@fit_$y)
  mu <- fit_bin@fitted_values
  expect_equal(
    unname(residuals(fit_bin, type = "pearson")),
    (y - mu) / sqrt(mu * (1 - mu)),
    tolerance = 1e-12
  )
})

test_that("residuals() with no type returns the deviance residuals", {
  # Issue #490: the default follows residuals.svyglm().
  fit <- .fit_gaussian()
  expect_identical(residuals(fit), residuals(fit, type = "deviance"))
})

test_that("residuals(), fitted() and predict() pad NA rows under na.exclude", {
  # Issue #536: as stats::glm() pads them.
  df <- make_survey_data(n = 200L, n_psu = 20L, n_strata = 4L, seed = 1L)
  df$y2[c(2L, 9L)] <- NA
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  fit <- survey_glm(d, y1 ~ y2, na.action = na.exclude)
  expect_identical(stats::nobs(fit), 198L)
  for (tp in c("deviance", "pearson", "working", "response")) {
    r <- residuals(fit, type = tp)
    expect_length(r, 200L)
    expect_identical(unname(which(is.na(r))), c(2L, 9L), label = tp)
  }
  expect_identical(unname(which(is.na(fitted(fit)))), c(2L, 9L))
  expect_identical(unname(which(is.na(predict(fit)))), c(2L, 9L))
})

test_that("fitted() and working residuals need no fit_ slot", {
  fit <- .strip_fit(.fit_gaussian())
  expect_identical(fitted(fit), fit@fitted_values)
  expect_identical(residuals(fit, type = "working"), fit@residuals)
})

test_that("residuals(type = 'response') codes a binomial factor response 0/1", {
  # Issue #537: y - mu on the 0/1 response the fit stores, with no warning.
  df <- make_survey_data(n = 200L, n_psu = 20L, n_strata = 4L, seed = 1L)
  df$yf <- factor(df$y3, levels = c(0L, 1L), labels = c("lo", "hi"))
  d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  fit <- survey_glm(d, yf ~ y2, family = binomial())
  expect_no_warning(r <- residuals(fit, type = "response"))
  expect_equal(unname(r), df$y3 - fit@fitted_values, tolerance = 1e-12)
})

# ---------------------------------------------------------------------------
# Item 12: residuals(type = "deviance")
# ---------------------------------------------------------------------------

test_that("residuals(type = 'deviance') delegates to fit_ for binomial (differs from response)", {
  fit_bin <- .fit_binomial()
  deviance_r <- residuals(fit_bin, type = "deviance")
  response_r <- residuals(fit_bin, type = "response")
  expect_true(any(deviance_r != response_r))
})

# ---------------------------------------------------------------------------
# Item 13: residuals(type = "partial")
# ---------------------------------------------------------------------------

test_that("residuals(type = 'partial') returns a matrix with one column per predictor", {
  fit <- .fit_gaussian()
  partial <- residuals(fit, type = "partial")
  expect_true(is.matrix(partial))
  # Number of columns = number of non-intercept predictors
  n_pred <- length(fit@coefficients) - 1L
  expect_equal(ncol(partial), n_pred)
})

# ---------------------------------------------------------------------------
# Item 14: residuals(type = "response") with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("residuals(type = 'response') with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    residuals(fit_null, type = "response"),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, residuals(fit_null, type = "response"))
})

# Item 14a: residuals(type = "pearson") with fit_ = NULL
test_that("residuals(type = 'pearson') with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    residuals(fit_null, type = "pearson"),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, residuals(fit_null, type = "pearson"))
})

# ---------------------------------------------------------------------------
# Item 15: residuals(type = "deviance") with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("residuals(type = 'deviance') with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    residuals(fit_null, type = "deviance"),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, residuals(fit_null, type = "deviance"))
})

# ---------------------------------------------------------------------------
# Item 16: residuals(type = "partial") with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("residuals(type = 'partial') with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    residuals(fit_null, type = "partial"),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, residuals(fit_null, type = "partial"))
})

# Item 16a: residuals(type = "response") binomial — values in [-1, 1]
test_that("residuals(type = 'response') binomial uses the 0/1 response", {
  fit_bin <- .fit_binomial()
  resids <- residuals(fit_bin, type = "response")
  # Response is 0/1 so residuals are in [-1, 1]
  expect_true(all(resids >= -1 & resids <= 1))
})

# ---------------------------------------------------------------------------
# Item 17: print(clean(fit)) — deferred to PR 4
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Item 18: confint() happy path
# ---------------------------------------------------------------------------

test_that("confint() returns matrix with correct row and column names", {
  fit <- .fit_gaussian()
  ci <- confint(fit)
  expect_true(is.matrix(ci))
  expect_identical(rownames(ci), names(fit@coefficients))
  expect_identical(colnames(ci), c("2.5 %", "97.5 %"))
})

test_that("confint() bounds match manual calculation", {
  fit <- .fit_gaussian()
  ci <- confint(fit)
  se <- sqrt(diag(fit@vcov))
  p <- length(fit@coefficients)
  df <- max(1, fit@degf - (p - 1L))
  hw <- stats::qt(0.975, df = df) * se
  expected_low <- fit@coefficients - hw
  expected_high <- fit@coefficients + hw
  expect_equal(ci[, "2.5 %"], expected_low, tolerance = 1e-12)
  expect_equal(ci[, "97.5 %"], expected_high, tolerance = 1e-12)
})

test_that("confint(parm = ...) subsets by name correctly", {
  fit <- .fit_gaussian()
  full_ci <- confint(fit)
  sub_ci <- confint(fit, parm = "(Intercept)")
  expect_identical(sub_ci, full_ci["(Intercept)", , drop = FALSE])
})

test_that("confint() with non-default level uses correct quantile", {
  fit <- .fit_gaussian()
  ci_90 <- confint(fit, level = 0.90)
  ci_95 <- confint(fit, level = 0.95)
  # Wider CI at higher confidence level
  width_90 <- ci_90[, 2L] - ci_90[, 1L]
  width_95 <- ci_95[, 2L] - ci_95[, 1L]
  expect_true(all(width_95 > width_90))
})

# ---------------------------------------------------------------------------
# Item 19: confint() invalid level
# ---------------------------------------------------------------------------

test_that("confint() with level outside (0,1) errors surveycore_error_invalid_conf_level", {
  fit <- .fit_gaussian()
  expect_error(
    confint(fit, level = 1.5),
    class = "surveycore_error_invalid_conf_level"
  )
  expect_snapshot(error = TRUE, confint(fit, level = 1.5))
})

# ---------------------------------------------------------------------------
# Item 20: formula()
# ---------------------------------------------------------------------------

test_that("formula() returns object@formula (identical)", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2 + y3)
  expect_identical(formula(fit), y1 ~ y2 + y3)
})

# ---------------------------------------------------------------------------
# Item 21: terms()
# ---------------------------------------------------------------------------

test_that("terms() returns same object as terms(fit@fit_)", {
  fit <- .fit_gaussian()
  expect_equal(terms(fit), stats::terms(fit@fit_))
})

# ---------------------------------------------------------------------------
# Item 22: terms() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("terms() with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    terms(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, terms(fit_null))
})

# ---------------------------------------------------------------------------
# Item 23: model.matrix()
# ---------------------------------------------------------------------------

test_that("model.matrix() returns matrix with correct dimensions", {
  fit <- .fit_gaussian()
  mm <- model.matrix(fit)
  expect_true(is.matrix(mm))
  expect_equal(nrow(mm), length(fit@fitted_values))
  expect_equal(ncol(mm), length(fit@coefficients))
})

# ---------------------------------------------------------------------------
# Item 24: model.matrix() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("model.matrix() with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    model.matrix(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, model.matrix(fit_null))
})

# ---------------------------------------------------------------------------
# Item 25: model.frame()
# ---------------------------------------------------------------------------

test_that("model.frame() returns data frame with model formula columns", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2 + y3)
  mf <- model.frame(fit)
  expect_true(is.data.frame(mf))
  expect_true(all(c("y1", "y2", "y3") %in% names(mf)))
})

# ---------------------------------------------------------------------------
# Item 26: model.frame() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("model.frame() with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    model.frame(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, model.frame(fit_null))
})

# ---------------------------------------------------------------------------
# Item 27: deviance()
# ---------------------------------------------------------------------------

test_that("deviance() returns object@deviance", {
  fit <- .fit_gaussian()
  expect_identical(deviance(fit), fit@deviance)
})

# ---------------------------------------------------------------------------
# Item 28: df.residual()
# ---------------------------------------------------------------------------

test_that("df.residual() returns the design residual df (#455)", {
  fit <- .fit_gaussian()
  p <- length(coef(fit))
  expect_identical(df.residual(fit), fit@degf - (p - 1))
  # The design df, not the classical n - p of the inner glm.
  expect_false(identical(df.residual(fit), fit@df_residual))
})

test_that("df.residual() agrees with the df summary() and confint() use", {
  fit <- .fit_gaussian()
  ct <- summary(fit)$coefficients
  p_from_df <- 2 * stats::pt(-abs(ct[, "t value"]), df = df.residual(fit))
  expect_equal(unname(ct[, "Pr(>|t|)"]), unname(p_from_df), tolerance = 1e-12)
  q <- stats::qt(0.975, df = df.residual(fit))
  se <- sqrt(diag(vcov(fit)))
  expect_equal(
    unname(confint(fit)[, 2L]),
    unname(coef(fit) + q * se),
    tolerance = 1e-12
  )
})

test_that("df.residual() is clamped at 1 when degf - p + 1 <= 0", {
  # 2 strata of 2 PSUs: degf = 2. Four coefficients give 2 - 3 = -1.
  df <- data.frame(
    psu = rep(1:4, each = 5L),
    strata = rep(1:2, each = 10L),
    wt = rep(c(1, 2), 10L),
    y1 = seq_len(20L) + rep(c(0.3, -0.2, 0.7, 0.1), 5L),
    x1 = rep(c(1, 4, 2, 8, 3), 4L),
    x2 = rep(c(5, 1, 3), length.out = 20L),
    x3 = (1:20)^2
  )
  d <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  expect_warning(
    fit <- survey_glm(d, y1 ~ x1 + x2 + x3),
    class = "surveycore_warning_insufficient_df"
  )
  expect_identical(fit@degf, 2)
  expect_identical(df.residual(fit), 1)
})

test_that("summary(), confint() and clean() use the clamped residual df of 1", {
  # The fixture above: degf = 2 and four coefficients, so degf - p + 1 = -1.
  df <- data.frame(
    psu = rep(1:4, each = 5L),
    strata = rep(1:2, each = 10L),
    wt = rep(c(1, 2), 10L),
    y1 = seq_len(20L) + rep(c(0.3, -0.2, 0.7, 0.1), 5L),
    x1 = rep(c(1, 4, 2, 8, 3), 4L),
    x2 = rep(c(5, 1, 3), length.out = 20L),
    x3 = (1:20)^2
  )
  d <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  expect_warning(
    fit <- survey_glm(d, y1 ~ x1 + x2 + x3),
    class = "surveycore_warning_insufficient_df"
  )
  est <- coef(fit)
  se <- sqrt(diag(vcov(fit)))
  p_df1 <- 2 * stats::pt(-abs(est / se), df = 1)
  half_df1 <- stats::qt(0.975, df = 1) * se

  ct <- summary(fit)$coefficients
  expect_equal(unname(ct[, "Pr(>|t|)"]), unname(p_df1), tolerance = 1e-12)
  expect_equal(
    unname(confint(fit)[, 2L]),
    unname(est + half_df1),
    tolerance = 1e-12
  )
  cl <- clean(fit)
  rows <- match(names(est), cl$term)
  expect_equal(cl$p_value[rows], unname(p_df1), tolerance = 1e-12)
  expect_equal(cl$conf_high[rows], unname(est + half_df1), tolerance = 1e-12)
})

# ---------------------------------------------------------------------------
# Item 29: nobs()
# ---------------------------------------------------------------------------

test_that("nobs() returns length(object@fitted_values)", {
  fit <- .fit_gaussian()
  expect_identical(nobs(fit), length(fit@fitted_values))
})

# ---------------------------------------------------------------------------
# Item 30: hatvalues()
# ---------------------------------------------------------------------------

test_that("hatvalues() returns numeric vector matching hatvalues(fit@fit_)", {
  fit <- .fit_gaussian()
  hv <- hatvalues(fit)
  expect_type(hv, "double")
  expect_equal(length(hv), length(fit@fitted_values))
  expect_equal(hv, stats::hatvalues(fit@fit_))
})

# ---------------------------------------------------------------------------
# Item 31: hatvalues() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("hatvalues() with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    hatvalues(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, hatvalues(fit_null))
})

# ---------------------------------------------------------------------------
# Item 32: logLik()
# ---------------------------------------------------------------------------

test_that("logLik() returns -deviance / 2 and warns (#456)", {
  fit <- .fit_gaussian()
  expect_warning(
    ll <- logLik(fit),
    class = "surveycore_warning_glm_loglik_not_ml"
  )
  expect_identical(ll, deviance(fit) / -2)
})

# ---------------------------------------------------------------------------
# Item 33: logLik() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("logLik() with fit_ = NULL still returns -deviance / 2", {
  # logLik() reads only @deviance, which survives serialization.
  fit_null <- .strip_fit(.fit_gaussian())
  expect_warning(
    ll <- logLik(fit_null),
    class = "surveycore_warning_glm_loglik_not_ml"
  )
  expect_identical(ll, deviance(fit_null) / -2)
})

test_that("survey_glm() fits glm() on the weights divided by their mean", {
  fit <- .fit_gaussian()
  w <- fit@weights
  expect_equal(fit@fit_$prior.weights, w / mean(w), ignore_attr = TRUE)
  # The design-based results do not depend on the scale of the weights.
  d10 <- .glm_taylor()
  d10@data$wt <- d10@data$wt * 1000
  fit10 <- survey_glm(d10, y1 ~ y2 + y3)
  expect_equal(coef(fit10), coef(fit), tolerance = 1e-10)
  expect_equal(vcov(fit10), vcov(fit), tolerance = 1e-8)
  expect_equal(deviance(fit10), deviance(fit), tolerance = 1e-10)
  expect_equal(
    summary(fit10)$dispersion,
    summary(fit)$dispersion,
    tolerance = 1e-10
  )
})

test_that("summary() dispersion is the svyvar() of the Pearson residuals", {
  fit <- .fit_gaussian()
  r <- stats::residuals(fit, type = "response")
  w <- fit@weights
  n <- length(r)
  rbar <- sum(w * r) / sum(w)
  expect_equal(
    summary(fit)$dispersion,
    n / (n - 1) * sum(w * (r - rbar)^2) / sum(w),
    tolerance = 1e-12
  )
})

test_that("summary() dispersion is NA on a one-row domain", {
  d <- .glm_taylor()
  d@data[[SURVEYCORE_DOMAIN_COL]] <- seq_len(nrow(d@data)) == 1L
  fit <- survey_glm(d, y1 ~ 1)
  expect_identical(summary(fit)$dispersion, NA_real_)
})

# ---------------------------------------------------------------------------
# Item 34: AIC() is the design-based AIC; BIC() refuses (#457)
# ---------------------------------------------------------------------------

test_that("AIC() on a gaussian fit is the Lumley-Scott formula", {
  fit <- .fit_gaussian()
  fit_ <- fit@fit_
  w <- fit_$prior.weights
  res2 <- (fit_$y - fit_$linear.predictors)^2
  n_hat <- sum(w)
  s2 <- sum(w * res2) / n_hat
  v0 <- summary(fit_)$cov.unscaled[-1L, -1L]
  v <- vcov(fit)[-1L, -1L]
  d_mu <- diag(solve(v0 * s2) %*% v)
  u <- -1 / (2 * s2) + res2 / (2 * s2^2)
  d_s2 <- (n_hat / (2 * s2^2)) / sum(w * u^2)
  eff_p <- sum(d_mu) + d_s2
  m2ll <- n_hat * log(s2) + n_hat + n_hat * log(2 * pi)
  expect_equal(
    AIC(fit),
    c(eff.p = eff_p, AIC = m2ll + 2 * eff_p, deltabar = mean(c(d_mu, d_s2))),
    tolerance = 1e-10
  )
  expect_equal(
    AIC(fit, k = 3)[["AIC"]],
    m2ll + 3 * eff_p,
    tolerance = 1e-10
  )
})

test_that("AIC() on a binomial fit adds k times the design effects", {
  fit <- .fit_binomial()
  v0 <- summary(fit@fit_)$cov.unscaled[-1L, -1L]
  v <- vcov(fit)[-1L, -1L]
  lambda <- eigen(solve(v0) %*% v, only.values = TRUE)$values
  expect_equal(
    AIC(fit),
    c(
      eff.p = sum(lambda),
      AIC = deviance(fit) + 2 * sum(lambda),
      deltabar = mean(lambda)
    ),
    tolerance = 1e-10
  )
})

test_that("AIC() with null_has_intercept = FALSE counts the intercept", {
  fit <- .fit_binomial()
  lambda <- eigen(
    solve(summary(fit@fit_)$cov.unscaled) %*% vcov(fit),
    only.values = TRUE
  )$values
  expect_equal(
    AIC(fit, null_has_intercept = FALSE)[["eff.p"]],
    sum(lambda),
    tolerance = 1e-10
  )
})

test_that("AIC() on several fits returns one row per fit", {
  fit_g <- .fit_gaussian()
  fit_b <- .fit_binomial()
  res <- AIC(fit_g, fit_b)
  expect_identical(dim(res), c(2L, 3L))
  expect_identical(colnames(res), c("eff.p", "AIC", "deltabar"))
  expect_equal(res[2L, ], AIC(fit_b), tolerance = 1e-10)
})

test_that("AIC() on an intercept-only fit has eff.p 0 or the sigma^2 term", {
  d <- .glm_taylor()
  fit_b <- survey_glm(d, y3 ~ 1, family = stats::quasibinomial())
  expect_equal(
    AIC(fit_b),
    c(eff.p = 0, AIC = deviance(fit_b), deltabar = NaN),
    tolerance = 1e-10
  )
  res_g <- AIC(survey_glm(d, y1 ~ 1))
  expect_equal(res_g[["eff.p"]], res_g[["deltabar"]], tolerance = 1e-10)
  expect_true(is.finite(res_g[["AIC"]]))
})

test_that("AIC() refuses a model with no intercept when the null keeps one", {
  fit <- survey_glm(.glm_taylor(), y1 ~ 0 + y2 + y3)
  expect_error(AIC(fit), class = "surveycore_error_glm_aic_no_intercept")
  expect_snapshot(error = TRUE, AIC(fit))
  expect_identical(
    names(AIC(fit, null_has_intercept = FALSE)),
    c("eff.p", "AIC", "deltabar")
  )
  expect_identical(summary(fit)$aic, NA_real_)
})

test_that("AIC() refuses a model that is not a survey_glm_fit", {
  fit <- .fit_gaussian()
  expect_error(
    AIC(fit, stats::lm(y1 ~ y2, data = make_survey_data())),
    class = "surveycore_error_glm_aic_not_glm_fit"
  )
})

test_that("summary() reports the design-based AIC", {
  fit <- .fit_binomial()
  expect_equal(summary(fit)$aic, AIC(fit)[["AIC"]], tolerance = 1e-10)
})

test_that("BIC() refuses with surveycore_error_glm_bic_needs_maximal", {
  fit <- .fit_gaussian()
  expect_error(BIC(fit), class = "surveycore_error_glm_bic_needs_maximal")
  expect_snapshot(error = TRUE, BIC(fit))
})

# ---------------------------------------------------------------------------
# Item 35: AIC() with fit_ = NULL
# ---------------------------------------------------------------------------

test_that("AIC() with fit_ = NULL errors surveycore_error_predict_no_fit", {
  fit_null <- .strip_fit(.fit_gaussian())
  expect_error(
    AIC(fit_null),
    class = "surveycore_error_predict_no_fit"
  )
  expect_snapshot(error = TRUE, AIC(fit_null))
})

# ---------------------------------------------------------------------------
# Item 36: update() happy path
# ---------------------------------------------------------------------------

test_that("update(fit, family = poisson()) returns new survey_glm_fit with Poisson family", {
  d <- .glm_taylor()
  # Use a non-negative response for Poisson
  d@data$y_count <- as.integer(abs(round(d@data$y1)))
  fit_gauss <- survey_glm(d, y_count ~ y2)
  fit_pois <- update(fit_gauss, family = poisson())
  expect_true(S7::S7_inherits(fit_pois, survey_glm_fit))
  expect_identical(fit_pois@family$family, "poisson")
})

# ---------------------------------------------------------------------------
# Item 17: clean() happy path (added in PR 4 — feature/glm-clean)
# ---------------------------------------------------------------------------

test_that("print(clean(fit)) snapshot matches expected format and class is correct", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2)
  result <- clean(fit)
  # Class hierarchy
  expect_identical(
    class(result),
    c("survey_glm_tidy", "survey_result", "tbl_df", "tbl", "data.frame")
  )
  # Invariants
  test_glm_tidy_invariants(result)
  # Print snapshot — inherits print.survey_result() from Phase 1
  expect_snapshot(print(result))
})


# ---------------------------------------------------------------------------
# B4: .glm_design_type_label() for survey_nonprob
# ---------------------------------------------------------------------------

test_that("print.survey_glm_fit() shows 'Non-probability' for survey_nonprob design", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "replicate",
    type = "bootstrap",
    seed = 7L
  )
  # as_survey_nonprob requires repweights
  rep_cols <- grep("^repwt_", names(df), value = TRUE)
  d_np <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rep_cols)
  )
  fit_np <- survey_glm(d_np, y1 ~ y2)
  out <- capture.output(print(fit_np))
  design_line <- grep("Design:", out, value = TRUE)
  expect_length(design_line, 1L)
  expect_true(grepl("Non-probability", design_line))
  expect_false(grepl("Calibrated", design_line))
})


# ---------------------------------------------------------------------------
# B5: confint() error text uses "level" not "conf_level"
# ---------------------------------------------------------------------------

test_that("confint() invalid level error references 'level' arg name", {
  fit <- .fit_gaussian()
  expect_error(
    confint(fit, level = 1.5),
    class = "surveycore_error_invalid_conf_level"
  )
  # Snapshot must contain "level" not "conf_level" in the error message
  expect_snapshot(error = TRUE, confint(fit, level = 1.5))
})


# ---------------------------------------------------------------------------
# B6: update.survey_glm_fit wrong error class when @call is NULL
# ---------------------------------------------------------------------------

test_that("update() with @call = NULL errors with surveycore_error_update_no_call", {
  fit <- .fit_gaussian()
  fit_no_call <- fit
  fit_no_call@call <- NULL
  expect_error(
    update(fit_no_call),
    class = "surveycore_error_update_no_call"
  )
  expect_snapshot(error = TRUE, update(fit_no_call))
})

test_that("update() with @call = NULL names update() under an S4 generic", {
  # library(survey) attaches Matrix, whose S4 generic for update() masks
  # stats::update() for the rest of the test process. R-devel r91071 defines
  # .Generic in that generic's frame, so rlang skipped it and the header
  # read "Error:". The block binds the generic locally to reach that route.
  skip_if_not_installed("survey")
  requireNamespace("survey", quietly = TRUE)
  update <- methods::getGeneric("update", where = asNamespace("Matrix"))
  fit_no_call <- .fit_gaussian()
  fit_no_call@call <- NULL
  cnd <- expect_error(
    update(fit_no_call),
    class = "surveycore_error_update_no_call"
  )
  expect_identical(cnd$call, quote(update()))
})

# ---------------------------------------------------------------------------
# update() with a new formula (issue #396)
# ---------------------------------------------------------------------------

.term_labels <- function(fit) {
  attr(stats::terms(stats::formula(fit)), "term.labels")
}

test_that("update(fit, . ~ . - x) refits the same design with the new terms", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2 + y3)
  fit_new <- update(fit, . ~ . - y3)
  expect_true(S7::S7_inherits(fit_new, survey_glm_fit))
  expect_identical(.term_labels(fit_new), "y2")
  expect_equal(
    stats::coef(fit_new),
    stats::coef(survey_glm(d, y1 ~ y2)),
    tolerance = 1e-10
  )
})

test_that("update(fit, formula = ) matches formula. and replaces the formula", {
  d <- .glm_taylor()
  fit <- survey_glm(design = d, formula = y1 ~ y2 + y3)
  fit_new <- update(fit, formula = y1 ~ y2)
  expect_identical(.term_labels(fit_new), "y2")
})

test_that("update() with a new formula replaces response and predictors", {
  d <- .glm_taylor()
  fit <- survey_glm(d, response = "y1", predictors = c("y2", "y3"))
  fit_new <- update(fit, . ~ . - y3)
  expect_identical(.term_labels(fit_new), "y2")
  expect_null(fit_new@call$response)
  expect_null(fit_new@call$predictors)
  expect_equal(
    stats::coef(fit_new),
    stats::coef(survey_glm(d, y1 ~ y2)),
    tolerance = 1e-10
  )
})

test_that("update() without a formula keeps response and predictors", {
  d <- .glm_taylor()
  fit <- survey_glm(d, response = "y1", predictors = c("y2", "y3"))
  fit_new <- update(fit, family = stats::gaussian())
  expect_identical(fit_new@call$response, "y1")
  expect_identical(.term_labels(fit_new), c("y2", "y3"))
})

test_that("update() with a new formula and predictors = errors as a conflict", {
  d <- .glm_taylor()
  fit <- survey_glm(d, y1 ~ y2 + y3)
  expect_error(
    update(fit, . ~ . - y3, predictors = "y2"),
    class = "surveycore_error_formula_conflict"
  )
})

# ---------------------------------------------------------------------------
# Rounding below zero on the vcov diagonal
# ---------------------------------------------------------------------------

# A variance that is exactly 0 in theory, such as the intercept of
# dv ~ treats when every reference-level dv is 0, can come out of the
# sandwich as a tiny negative number on some BLAS builds. ubuntu CI got it on
# some runs and not others. The block sets that state directly, because the
# sign of the rounding error is not reproducible across hosts.
test_that("clean(), summary(), confint() give SE 0 for variance below 0", {
  fit <- .fit_gaussian()
  v <- fit@vcov
  v[1L, 1L] <- -1e-18
  fit@vcov <- v

  expect_no_warning(tidy <- clean(fit))
  expect_no_warning(s <- summary(fit))
  expect_no_warning(ci <- confint(fit))

  expect_identical(tidy$std_error[[1L]], 0)
  expect_identical(unname(s$coefficients[1L, "Std. Error"]), 0)
  expect_identical(
    rownames(s$coefficients),
    names(fit@coefficients)
  )
  expect_equal(
    unname(ci[1L, ]),
    rep(unname(fit@coefficients[[1L]]), 2L),
    tolerance = 1e-10
  )
})
