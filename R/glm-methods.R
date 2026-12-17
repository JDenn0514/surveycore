# R/glm-methods.R
#
# Phase 2: S3 methods on survey_glm_fit
#
# All methods are registered in R/zzz.R via registerS3method() in .onLoad().
# S3 dispatch does not work for S7 objects via UseMethod(); dynamic
# registration is required (same pattern as surveytidy dplyr verbs).
#
# Methods in this file (22 + print.survey_glm_summary):
#   print, summary, coef, vcov, predict, fitted, residuals, confint,
#   formula, terms, model.matrix, model.frame, deviance, df.residual,
#   nobs, hatvalues, logLik, AIC, BIC, update, getCall, plot
#
# Spec: plans/spec-phase-2.md §V

# ── Internal helper: .glm_design_type_label() ─────────────────────────────────
#
# Returns the display label for the design type in print/summary output.
#
# @param fit A survey_glm_fit object.
# @return Character string for display, e.g. "Taylor series".
#' @noRd
.glm_design_type_label <- function(fit) {
  d <- fit@design
  if (S7::S7_inherits(d, survey_taylor)) {
    "Taylor series"
  } else if (S7::S7_inherits(d, survey_replicate)) {
    "Replicate weights"
  } else if (S7::S7_inherits(d, survey_twophase)) {
    "Two-phase"
  } else if (S7::S7_inherits(d, survey_nonprob)) {
    "Non-probability"
  } else {
    "Unknown"
  }
}

# ── Internal helper: .glm_design_type_string() ────────────────────────────────
#
# Returns the short design_type string matching Phase 1 .build_meta().
#
# @param design A survey_base object.
# @return One of "taylor", "replicate", "twophase", "nonprob".
#' @noRd
.glm_design_type_string <- function(design) {
  if (S7::S7_inherits(design, survey_taylor)) {
    "taylor"
  } else if (S7::S7_inherits(design, survey_replicate)) {
    "replicate"
  } else if (S7::S7_inherits(design, survey_twophase)) {
    "twophase"
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    "nonprob"
  } else {
    "unknown"
  }
}

# ── Internal helper: .glm_check_fit_ ──────────────────────────────────────────
#
# Throw surveycore_error_predict_no_fit if fit_ is NULL.
#
# @param object A survey_glm_fit.
#' @noRd
.glm_check_fit_ <- function(
  object,
  fn_name = "predict",
  call = rlang::caller_env()
) {
  if (is.null(object@fit_)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "The internal {.field fit_} slot is NULL. ",
          "This can happen after serialization."
        ),
        "v" = "Refit the model to restore prediction support."
      ),
      call = call,
      class = "surveycore_error_predict_no_fit"
    )
  }
}


# ===========================================================================
# 5.1  print.survey_glm_fit
# ===========================================================================

#' @exportS3Method
print.survey_glm_fit <- function(x, digits = 4, ...) {
  fam_name <- x@family$family
  lnk_name <- x@family$link
  dgf <- format(round(x@degf))
  dtype <- .glm_design_type_label(x)

  cat("Survey-weighted GLM\n\n")
  cat(sprintf("Family:  %s (%s link)\n", fam_name, lnk_name))
  cat(sprintf("Formula: %s\n", deparse(x@formula, width.cutoff = 500L)))
  cat(sprintf("Design:  %s\n\n", dtype))

  cat("Coefficients:\n")
  coef_fmt <- format(round(x@coefficients, digits), nsmall = digits)
  print(coef_fmt, quote = FALSE)

  cat(sprintf("\nDegrees of freedom: %s (design-based)\n", dgf))

  invisible(x)
}


# ===========================================================================
# 5.2  summary.survey_glm_fit + survey_glm_summary + print.survey_glm_summary
# ===========================================================================

# ── Internal helper: .glm_pearson_residuals() ────────────────────────────────
#
# The Pearson residual that survey::residuals.svyglm() returns (#490):
#   r = (y - mu) * sqrt(prior.weights / pweights) / sqrt(V(mu))
# survey's prior weights are its survey weights divided by their mean, and
# pweights are the same weights divided by the same mean, so the weight
# cancels: r = (y - mu) / sqrt(V(mu)). stats::residuals.glm() multiplies by
# sqrt(prior.weights) instead, which is why this is not delegated to it.
#
# With NA rows in the model, survey takes the two means before and after it
# drops those rows, so its residual carries the constant factor
# sqrt(mean after / mean before); on a calibrated design it also returns
# every design row, with 0 at the dropped rows. Both come from the order of
# two steps, and neither is reproduced here (as in .glm_dispersion()).
# On a domain of a calibrated or a method = "full" two-phase design, survey
# keeps the rows outside the domain at weight 0 and returns them too, with a
# NaN Pearson residual (0 / 0). Here, as for every type, only the rows used
# in the fit are returned.
#
# @param fit_ The inner stats::glm() fit.
# @return Numeric, one value per row used in the fit, named as fit_$y.
#' @noRd
.glm_pearson_residuals <- function(fit_) {
  mu <- fit_$fitted.values
  (fit_$y - mu) / sqrt(fit_$family$variance(mu))
}


# ── Internal helper: .glm_dispersion() ───────────────────────────────────────
#
# The dispersion summary() reports, as survey's summary() method computes it
# on the matching survey design (#456), for every family. Both use the
# Pearson residuals that survey::residuals.svyglm() returns, which carry no
# weight (.glm_pearson_residuals()):
#   r = (y - mu) / sqrt(V(mu))
# over the rows used in the fit, with w the survey weights.
#   - summary.svyglm() (Taylor, two-phase, nonprob without replicate
#     weights): svyvar() of r,
#     n / (n - 1) * sum(w * (r - rbar)^2) / sum(w),  rbar = sum(w * r) / sum(w)
#     where n counts the rows with a nonzero weight.
#   - summary.svrepglm() (replicate, nonprob with replicate weights):
#     sum(w * r^2) / sum(w), with no centring and no n / (n - 1).
# The coefficient SEs do not use this value.
#
# With NA rows in the model, survey divides the prior weights and the survey
# weights by means taken before and after it drops those rows, which scales
# its residuals by the square root of the ratio of the two means. That ratio
# is an artefact of the order of two steps, and it is not reproduced here.
#
# @param object A survey_glm_fit with a non-NULL fit_.
# @return Numeric(1); for the svyvar() form, NA when fewer than 2 rows
#   carry weight, as svyvar() returns NA.
#' @noRd
.glm_dispersion <- function(object) {
  r <- .glm_pearson_residuals(object@fit_)
  w <- object@weights
  keep <- w != 0 & !is.na(r)
  r <- r[keep]
  w <- w[keep]
  design <- object@design
  nonprob_rep <- S7::S7_inherits(design, survey_nonprob) &&
    .nonprob_has_repweights(design)
  is_rep <- S7::S7_inherits(design, survey_replicate) || nonprob_rep
  if (is_rep) {
    return(sum(w * r^2) / sum(w))
  }
  n <- length(r)
  if (n < 2L) {
    return(NA_real_)
  }
  rbar <- sum(w * r) / sum(w)
  n / (n - 1) * sum(w * (r - rbar)^2) / sum(w)
}


#' @exportS3Method
summary.survey_glm_fit <- function(object, ...) {
  .glm_check_fit_(object, "summary")

  p <- length(object@coefficients)
  se <- .glm_se(object@vcov)

  df_design_resid <- max(1, object@degf - (p - 1L))
  tval <- object@coefficients / se
  pval <- 2 * stats::pt(-abs(tval), df = df_design_resid)

  coef_mat <- cbind(
    "Estimate" = object@coefficients,
    "Std. Error" = se,
    "t value" = tval,
    "Pr(>|t|)" = pval
  )
  rownames(coef_mat) <- names(object@coefficients)

  disp <- .glm_dispersion(object)

  # Deviance residuals (5-number summary): fivenum of deviance residuals
  # from fit_
  dev_res_5 <- stats::fivenum(
    stats::residuals(object@fit_, type = "deviance")
  )
  names(dev_res_5) <- c("Min", "1Q", "Median", "3Q", "Max")

  # The design-based AIC (#457); NA when it is not defined for the model.
  aic_val <- tryCatch(
    AIC.survey_glm_fit(object)[["AIC"]],
    surveycore_error_glm_aic_no_intercept = function(e) NA_real_
  )

  structure(
    list(
      coefficients = coef_mat,
      deviance = object@deviance,
      null_deviance = object@null_deviance,
      df_residual = object@df_residual,
      df_null = object@df_null,
      dispersion = disp,
      family = object@family,
      call = object@call,
      design_type = .glm_design_type_string(object@design),
      degf = object@degf,
      deviance_residuals = dev_res_5, # for print.survey_glm_summary
      aic = aic_val # for print.survey_glm_summary
    ),
    class = "survey_glm_summary"
  )
}


#' @exportS3Method
print.survey_glm_summary <- function(x, digits = 4, signif.stars = TRUE, ...) {
  cat("Survey-weighted GLM\n\n")

  if (!is.null(x$call)) {
    cat("Call:\n")
    cat(deparse(x$call, width.cutoff = 500L), "\n\n")
  }

  cat("Deviance Residuals:\n")
  dev_fmt <- format(round(x$deviance_residuals, 4L), nsmall = 4L, width = 8L)
  print(dev_fmt, quote = FALSE)
  cat("\n")

  cat("Coefficients:\n")
  cmat <- x$coefficients
  if (signif.stars) {
    stars <- stats::symnum(
      cmat[, "Pr(>|t|)"],
      corr = FALSE,
      na = FALSE,
      cutpoints = c(0, 0.001, 0.01, 0.05, 0.1, 1),
      symbols = c("***", "**", "*", ".", " ")
    )
    cmat_print <- cbind(
      format(round(cmat, digits), nsmall = digits),
      " " = format(stars)
    )
  } else {
    cmat_print <- format(round(cmat, digits), nsmall = digits)
  }
  print(cmat_print, quote = FALSE)

  if (signif.stars) {
    cat("---\n")
    cat(
      "Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1\n\n"
    )
  } else {
    cat("\n")
  }

  fam_name <- x$family$family
  cat(sprintf(
    "(Dispersion parameter for %s family taken to be %s)\n\n",
    fam_name,
    format(x$dispersion, digits = max(4L, digits))
  ))

  cat(sprintf(
    "    Null deviance: %s on %d degrees of freedom\n",
    format(x$null_deviance, digits = max(4L, digits)),
    as.integer(x$df_null)
  ))
  cat(sprintf(
    "Residual deviance: %s on %d degrees of freedom\n",
    format(x$deviance, digits = max(4L, digits)),
    as.integer(x$df_residual)
  ))
  cat(sprintf("AIC: %s\n\n", format(x$aic, digits = max(4L, digits))))
  cat(sprintf("Design df: %d (%s)\n", as.integer(round(x$degf)), x$design_type))

  invisible(x)
}


# ===========================================================================
# 5.3  coef.survey_glm_fit
# ===========================================================================

#' @exportS3Method
coef.survey_glm_fit <- function(object, ...) {
  object@coefficients
}


# ===========================================================================
# 5.4  vcov.survey_glm_fit
# ===========================================================================

#' @exportS3Method
vcov.survey_glm_fit <- function(object, ...) {
  object@vcov
}


# ===========================================================================
# 5.5  predict.survey_glm_fit
# ===========================================================================

# ── .glm_predict_glm() ────────────────────────────────────────────────────────
#
# stats::predict.glm() on the inner fit. With no new data, newdata is left
# missing and not passed as NULL: predict.glm() and predict.lm() pad the
# rows na.exclude dropped only when newdata is missing (#536).
#
# @param fit_     The inner stats::glm() fit.
# @param new_data New data, or NULL for the rows used in the fit.
# @param ...      Passed to stats::predict.glm().
# @return What stats::predict.glm() returns.
#' @noRd
.glm_predict_glm <- function(fit_, new_data, ...) {
  if (is.null(new_data)) {
    stats::predict.glm(fit_, ...)
  } else {
    stats::predict.glm(fit_, newdata = new_data, ...)
  }
}


# ── .glm_predict_se() ─────────────────────────────────────────────────────────
#
# Design-based standard errors of predictions from a survey_glm_fit (#454).
# stats::predict.glm() computes them from the inner glm's model-based
# covariance. survey::predict.svyglm() uses the design-based vcov(fit):
#   link:     sqrt(diag(X V X'))
#   response: |d mu / d eta| * the link SE (delta method)
#   terms:    per term, sqrt(diag(Xc_t V_tt Xc_t')), where Xc is the model
#             matrix centred at the column means of the fit's model matrix,
#             as stats::predict.lm() and survey:::predterms() centre it.
# The model matrix is built as stats::predict.lm() builds it, and padded for
# NA rows only when predict.lm() pads, so the SE has the length and the NA
# positions of the fit predict.glm() returns.
#
# @param object    A survey_glm_fit with a non-NULL fit_.
# @param new_data  New data, or NULL for the rows used in the fit.
# @param type      "link", "response" or "terms".
# @param na_action na.action for new_data.
# @param fit       The fit component predict.glm() returned (vector, or a
#                  matrix for type = "terms").
# @return The SE: a vector, or a matrix for type = "terms".
#' @noRd
.glm_predict_se <- function(object, new_data, type, na_action, fit) {
  fit_ <- object@fit_
  vc <- object@vcov
  if (is.null(new_data)) {
    x <- stats::model.matrix(fit_)
    na_act <- fit_$na.action
  } else {
    # stats::predict.lm() pads with NA only when newdata is missing, so the
    # new_data path is never padded, whatever na_action drops.
    tt <- stats::delete.response(stats::terms(fit_))
    mf <- stats::model.frame(
      tt,
      new_data,
      na.action = na_action,
      xlev = fit_$xlevels
    )
    x <- stats::model.matrix(tt, mf, contrasts.arg = fit_$contrasts)
    na_act <- NULL
  }

  if (type != "terms") {
    se <- stats::napredict(na_act, sqrt(rowSums((x %*% vc) * x)))
    if (type == "response") {
      # The link-scale prediction carries the same padding as se.
      eta <- .glm_predict_glm(
        fit_,
        new_data,
        type = "link",
        na.action = na_action
      )
      se <- se * abs(fit_$family$mu.eta(unname(eta)))
    }
    names(se) <- names(fit)
    return(se)
  }

  # type = "terms"
  assign <- attr(stats::model.matrix(fit_), "assign")
  labels <- attr(stats::terms(fit_), "term.labels")
  if (attr(stats::terms(fit_), "intercept") > 0L) {
    x <- sweep(x, 2L, colMeans(stats::model.matrix(fit_)), check.margin = FALSE)
  }
  se <- matrix(NA_real_, nrow = nrow(x), ncol = length(labels))
  for (i in seq_along(labels)) {
    cols <- which(assign == i)
    xi <- x[, cols, drop = FALSE]
    se[, i] <- sqrt(rowSums((xi %*% vc[cols, cols, drop = FALSE]) * xi))
  }
  colnames(se) <- labels
  se <- se[, colnames(fit), drop = FALSE]
  se <- stats::napredict(na_act, se)
  dimnames(se) <- dimnames(fit)
  se
}


#' @exportS3Method
predict.survey_glm_fit <- function(
  object,
  new_data = NULL,
  type = "response",
  se_fit = FALSE,
  na_action = stats::na.pass,
  ...
) {
  .glm_check_fit_(object, "predict")
  # predict.glm() accepts a partial type; the SE below needs the full one.
  type <- match.arg(type, c("link", "response", "terms"))

  result <- .glm_predict_glm(
    object@fit_,
    new_data,
    type = type,
    se.fit = se_fit,
    na.action = na_action,
    ...
  )

  # When se_fit = TRUE, rename components to snake_case per spec §5.5, and
  # replace predict.glm()'s model-based SE with the design-based one (#454).
  if (se_fit && is.list(result)) {
    names(result)[names(result) == "se.fit"] <- "se_fit"
    names(result)[names(result) == "residual.scale"] <- "residual_scale"
    result$se_fit <- .glm_predict_se(
      object,
      new_data = new_data,
      type = type,
      na_action = na_action,
      fit = result$fit
    )
  }

  result
}


# ===========================================================================
# 5.6  fitted.survey_glm_fit
# ===========================================================================

#' @exportS3Method
fitted.survey_glm_fit <- function(object, ...) {
  # With na.exclude the dropped rows come back as NA, as in
  # stats::fitted() (#536). Without fit_ there is no na.action to read.
  stats::napredict(object@fit_$na.action, object@fitted_values)
}


# ===========================================================================
# 5.7  residuals.survey_glm_fit
# ===========================================================================

# The types and the default follow survey::residuals.svyglm() (#490): the
# default is "deviance", and "pearson" carries no weight. Every type pads
# the rows na.exclude dropped with NA, as stats::residuals.glm() does (#536).
#' @exportS3Method
residuals.survey_glm_fit <- function(
  object,
  type = c("deviance", "pearson", "working", "response", "partial"),
  ...
) {
  type <- match.arg(type)
  if (type == "working") {
    # Without fit_ there is no na.action to read, and nothing is padded.
    return(stats::naresid(object@fit_$na.action, object@residuals))
  }

  .glm_check_fit_(object, "residuals")

  if (type == "pearson") {
    r <- .glm_pearson_residuals(object@fit_)
    return(stats::naresid(object@fit_$na.action, r))
  }

  # "deviance", "response", "partial": delegate to fit_. The response
  # residual is fit_$y - mu, so a factor response enters as its 0/1 coding,
  # as in residuals.svyglm() (#537).
  stats::residuals(object@fit_, type = type, ...)
}


# ===========================================================================
# 5.8  confint.survey_glm_fit
# ===========================================================================

#' @exportS3Method
confint.survey_glm_fit <- function(object, parm, level = 0.95, ...) {
  if (
    !is.numeric(level) ||
      length(level) != 1L ||
      is.na(level) ||
      level <= 0 ||
      level >= 1
  ) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg level} must be a single number strictly between 0 and 1.",
          " Got {.val {level}}."
        )
      ),
      class = "surveycore_error_invalid_conf_level"
    )
  }

  parm_arg <- if (missing(parm)) NULL else parm

  se <- .glm_se(object@vcov)
  ci <- .glm_confint(
    estimates = object@coefficients,
    se = se,
    degf_design = object@degf,
    n_coef = length(object@coefficients),
    level = level,
    parm = parm_arg
  )

  # Rename columns from "lower"/"upper" to standard R convention, e.g. "2.5 %"
  pct_lo <- paste0(100 * (1 - level) / 2, " %")
  pct_hi <- paste0(100 * (1 + level) / 2, " %")
  colnames(ci) <- c(pct_lo, pct_hi)
  ci
}


# ===========================================================================
# 5.9  formula.survey_glm_fit
# ===========================================================================

#' @exportS3Method
formula.survey_glm_fit <- function(x, ...) {
  x@formula
}


# ===========================================================================
# 5.10  terms.survey_glm_fit
# ===========================================================================

#' @exportS3Method
terms.survey_glm_fit <- function(x, ...) {
  .glm_check_fit_(x, "terms")
  stats::terms(x@fit_, ...)
}


# ===========================================================================
# 5.11  model.matrix.survey_glm_fit
# ===========================================================================

#' @exportS3Method
model.matrix.survey_glm_fit <- function(object, ...) {
  .glm_check_fit_(object, "model.matrix")
  stats::model.matrix(object@fit_, ...)
}


# ===========================================================================
# 5.12  model.frame.survey_glm_fit
# ===========================================================================

#' @exportS3Method
model.frame.survey_glm_fit <- function(formula, ...) {
  # First argument is named `formula` per base R model.frame generic convention.
  .glm_check_fit_(formula, "model.frame")
  stats::model.frame(formula@fit_, ...)
}


# ===========================================================================
# 5.13  deviance.survey_glm_fit
# ===========================================================================

#' @exportS3Method
deviance.survey_glm_fit <- function(object, ...) {
  object@deviance
}


# ===========================================================================
# 5.14  df.residual.survey_glm_fit
# ===========================================================================

# The design residual df, degf - p + 1, as survey::svyglm() stores it and as
# summary() and confint() use it (#455). It is clamped at 1, as there: a fit
# with degf - p + 1 <= 0 warns surveycore_warning_insufficient_df at fit
# time. @df_residual keeps the classical n - p for the deviance display.
#' @exportS3Method
df.residual.survey_glm_fit <- function(object, ...) {
  max(1, object@degf - (length(object@coefficients) - 1L))
}


# ===========================================================================
# 5.15  nobs.survey_glm_fit
# ===========================================================================

#' @exportS3Method stats::nobs
nobs.survey_glm_fit <- function(object, ...) {
  length(object@fitted_values)
}


# ===========================================================================
# 5.16  hatvalues.survey_glm_fit
# ===========================================================================

#' @exportS3Method stats::hatvalues
hatvalues.survey_glm_fit <- function(model, ...) {
  .glm_check_fit_(model, "hatvalues")
  stats::hatvalues(model@fit_, ...)
}


# ===========================================================================
# 5.17  logLik.survey_glm_fit
# ===========================================================================

# survey_glm() is not fitted by maximum likelihood. logLik() returns
# -deviance / 2 and warns, as survey::logLik.svyglm() does (#456).
#' @exportS3Method
logLik.survey_glm_fit <- function(object, ...) {
  cli::cli_warn(
    c(
      "!" = "A {.cls survey_glm_fit} is not fitted by maximum likelihood.",
      "i" = paste0(
        "{.fn logLik} returns {.code -deviance / 2}, as ",
        "{.fn survey::svyglm} does."
      )
    ),
    class = "surveycore_warning_glm_loglik_not_ml"
  )
  object@deviance / -2
}


# ===========================================================================
# 5.18  AIC.survey_glm_fit / BIC.survey_glm_fit
# ===========================================================================

# The design-based AIC of Lumley and Scott (2015), as survey:::AIC.svyglm()
# computes it (#457). Returns c(eff.p, AIC, deltabar); with more than one
# fit, one row per fit.
#' @exportS3Method
AIC.survey_glm_fit <- function(object, ..., k = 2, null_has_intercept = TRUE) {
  fits <- list(object, ...)
  rows <- lapply(
    fits,
    .glm_design_aic,
    k = k,
    null_has_intercept = null_has_intercept,
    call = rlang::current_env()
  )
  if (length(rows) == 1L) {
    return(rows[[1L]])
  }
  do.call(rbind, rows)
}

# The design-based AIC of one fit.
#   - gaussian(identity): survey:::extractAIC_svylm(). -2 log L at the
#     weighted ML sigma^2, plus k times eff.p, where eff.p sums the design
#     effects of the coefficients, diag(solve(V0 * sigma2) %*% V), and of
#     sigma^2.
#   - Other families: survey:::extractAIC.svyglm(). The deviance plus k times
#     eff.p, where eff.p sums the eigenvalues of solve(V0) %*% V over the
#     coefficients the null model leaves out (the Rao-Scott design effects
#     of survey::regTermTest(method = "LRT")).
# V0 is summary(glm)$cov.unscaled on the normalised weights (svyglm()'s
# naive.cov); V is the design-based vcov(). deltabar is the mean design
# effect.
# @param object A survey_glm_fit.
# @param k Numeric(1): the penalty per effective parameter.
# @param null_has_intercept Logical(1): whether the null model keeps the
#   intercept.
# @param call The environment the errors name.
# @return Named numeric(3): eff.p, AIC, deltabar.
#' @noRd
.glm_design_aic <- function(
  object,
  k,
  null_has_intercept,
  call = rlang::caller_env()
) {
  if (!S7::S7_inherits(object, survey_glm_fit)) {
    cli::cli_abort(
      c(
        "x" = "Each model passed to {.fn AIC} must be a {.cls survey_glm_fit}.",
        "i" = "One model is a {.cls {class(object)[[1L]]}}.",
        "v" = "Pass only {.fn survey_glm} fits."
      ),
      class = "surveycore_error_glm_aic_not_glm_fit",
      call = call
    )
  }
  .glm_check_fit_(object, "AIC", call = call)
  fit_ <- object@fit_
  has_intercept <- attr(stats::terms(fit_), "intercept") > 0L
  if (null_has_intercept && !has_intercept) {
    cli::cli_abort(
      c(
        "x" = "The model has no intercept, so the null model cannot have one.",
        "i" = "The design-based AIC compares the model with a null model.",
        "v" = paste(
          "Set {.code null_has_intercept = FALSE}, or add an intercept to",
          "the model."
        )
      ),
      class = "surveycore_error_glm_aic_no_intercept",
      call = call
    )
  }
  v0 <- summary(fit_)$cov.unscaled
  v <- object@vcov
  keep <- if (null_has_intercept) -1L else seq_len(ncol(v0))
  v0 <- v0[keep, keep, drop = FALSE]
  v <- v[keep, keep, drop = FALSE]
  fam <- fit_$family
  if (identical(fam$family, "gaussian") && identical(fam$link, "identity")) {
    w <- fit_$prior.weights
    res2 <- (fit_$y - fit_$linear.predictors)^2
    n_hat <- sum(w)
    sigma2 <- sum(res2 * w) / n_hat
    minus2ll <- n_hat * log(sigma2) + n_hat + n_hat * log(2 * pi)
    delta_mu <- if (ncol(v0) == 0L) {
      numeric(0)
    } else {
      diag(solve(v0 * sigma2, v))
    }
    u_sigma2 <- -1 / (2 * sigma2) + res2 / (2 * sigma2^2)
    delta_sigma2 <- (n_hat / (2 * sigma2^2)) / sum(w * u_sigma2^2)
    eff_p <- sum(delta_mu) + delta_sigma2
    return(c(
      eff.p = eff_p,
      AIC = minus2ll + k * eff_p,
      deltabar = mean(c(delta_mu, delta_sigma2))
    ))
  }
  lambda <- if (ncol(v0) == 0L) {
    numeric(0)
  } else {
    Re(eigen(solve(v0, v), only.values = TRUE)$values)
  }
  eff_p <- sum(lambda)
  c(
    eff.p = eff_p,
    AIC = object@deviance + k * eff_p,
    deltabar = if (length(lambda) == 0L) NaN else mean(lambda)
  )
}

# The design-based BIC of Lumley and Scott (2015) needs a maximal model that
# contains every model compared, so BIC() refuses (#457).
#' @exportS3Method stats::BIC
BIC.survey_glm_fit <- function(object, ...) {
  cli::cli_abort(
    c(
      "x" = "{.fn BIC} has no design-based value for a {.cls survey_glm_fit}.",
      "i" = paste(
        "The design-based BIC of Lumley and Scott (2015) compares each model",
        "with a maximal model that contains it."
      ),
      "v" = paste(
        "Use {.fn AIC} to compare the models, or fit them with",
        "{.fn survey::svyglm} and call {.code BIC(fit, maximal = big_fit)}."
      )
    ),
    class = "surveycore_error_glm_bic_needs_maximal"
  )
}


# ===========================================================================
# 5.19  update.survey_glm_fit / getCall.survey_glm_fit
# ===========================================================================

#' @exportS3Method stats::getCall
getCall.survey_glm_fit <- function(x, ...) {
  x@call
}

#' @exportS3Method
update.survey_glm_fit <- function(object, formula., ...) {
  # Replicate update.default() logic but eval in the frame that called update(),
  # not in update.default()'s parent.frame() (which would be our frame here).
  # stats::update.default() cannot be called directly because its parent.frame()
  # would be this function's frame, not the user's frame where 'design' lives.
  call <- getCall.survey_glm_fit(object)
  if (is.null(call)) {
    # The error names update() explicitly. rlang reads the default call off
    # the frame stack, and an S4 generic for update() (Matrix's, once survey
    # is attached) on R-devel r91071 and later leaves it with no call at all.
    cli::cli_abort(
      c(
        "x" = "Cannot update {.cls survey_glm_fit}: {.field @call} is NULL.",
        "v" = "Refit the model to restore {.fn update} support."
      ),
      call = rlang::call2("update"),
      class = "surveycore_error_update_no_call"
    )
  }
  extras <- match.call(expand.dots = FALSE)$...
  if (!missing(formula.)) {
    # Write the formula by name: position 2 of the call is the design.
    # The new formula replaces response/predictors, which survey_glm()
    # refuses next to a formula. Extras below may add them back.
    call$formula <- stats::update.formula(stats::formula(object), formula.)
    call$response <- NULL
    call$predictors <- NULL
  }
  if (length(extras)) {
    existing <- !is.na(match(names(extras), names(call)))
    for (a in names(extras)[existing]) {
      call[[a]] <- extras[[a]]
    }
    if (any(!existing)) {
      call <- c(as.list(call), extras[!existing])
      call <- as.call(call)
    }
  }
  eval(call, parent.frame())
}


# ── plot.survey_glm_fit ───────────────────────────────────────────────────────
#
# Default plot method: coefficient plot with design-based Wald confidence
# intervals. Intercept is excluded when the model has more than one
# coefficient (use with_intercept = TRUE to include it).
#
# Satisfies rOpenSci standards RE6.0, RE6.1, RE6.2.
#
# @param x A survey_glm_fit object.
# @param conf.level Confidence level for Wald intervals. Default 0.95.
# @param with_intercept Logical. Include the intercept in the plot?
#   Default FALSE (intercept scale often differs from predictor scale).
# @param ... Additional arguments passed to plot().
# @return Invisibly returns x.
#' @exportS3Method
plot.survey_glm_fit <- function(
  x,
  conf.level = 0.95,
  with_intercept = FALSE,
  ...
) {
  coefs <- stats::coef(x)
  ci <- stats::confint(x, level = conf.level)

  # Optionally drop intercept
  if (!with_intercept && length(coefs) > 1L) {
    keep <- names(coefs) != "(Intercept)"
    coefs <- coefs[keep]
    ci <- ci[keep, , drop = FALSE]
  }

  # n_coef is at least 1: the survey_glm_fit validator refuses an empty
  # coefficient vector, and the intercept is dropped only when another
  # coefficient remains.
  n_coef <- length(coefs)

  y_pos <- seq_len(n_coef)
  x_range <- range(c(ci[, 1L], ci[, 2L], coefs), na.rm = TRUE)
  pad <- diff(x_range) * 0.05
  x_range <- x_range + c(-pad, pad)

  # Compute left margin width from longest label
  max_label <- max(nchar(names(coefs)))
  old_mar <- graphics::par("mar")
  on.exit(graphics::par(mar = old_mar), add = TRUE)
  graphics::par(mar = c(5.1, max_label * 0.55 + 2.5, 4.1, 1.5))

  graphics::plot(
    x = coefs,
    y = y_pos,
    xlim = x_range,
    ylim = c(0.5, n_coef + 0.5),
    yaxt = "n",
    xlab = paste0(
      "Coefficient estimate (",
      round(conf.level * 100),
      "% CI)"
    ),
    ylab = "",
    main = paste0(
      "Survey GLM Coefficients [",
      .glm_design_type_label(x),
      "]"
    ),
    pch = 19,
    ...
  )
  graphics::axis(2L, at = y_pos, labels = names(coefs), las = 1L)
  graphics::abline(v = 0, lty = 2L, col = "gray50")
  graphics::segments(
    x0 = ci[, 1L],
    x1 = ci[, 2L],
    y0 = y_pos,
    y1 = y_pos,
    lwd = 2L
  )

  invisible(x)
}
