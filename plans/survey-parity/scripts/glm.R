# survey_glm() and its methods against survey::svyglm().
# Run from the package root: Rscript plans/survey-parity/scripts/glm.R
#
# One cell fits the same formula on both sides and compares:
#   est, se, ci_low, ci_high   coef(), sqrt(diag(vcov())), confint()
#   stat, p, df                summary() t value, Pr(>|t|), and the t df
#                              (surveycore: max(1, degf - p + 1), the df its
#                              summary() and confint() use; survey: the
#                              svyglm df.residual its summary() uses)
#   vcov                       the full matrix
#   df_resid                   df.residual()
#   deviance, dispersion       deviance(), summary()$dispersion
#   aic, loglik, bic           AIC(), logLik(), BIC() (survey: the "AIC"
#                              element of AIC.svyglm, logLik.svyglm, and
#                              BIC.svyglm with maximal = the fit itself)
#   pred_link(_se), pred_resp(_se)  predict() on six fixed rows, with se
source("plans/survey-parity/scripts/_models.R")

DF <- models_frame()
ND <- DF[!is.na(DF$gna) & !is.na(DF$yna), ][1:6, ]

glm_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    fml = y1 ~ g1 + y2,
    fam = "gaussian"
  ),
  binomial = list(
    name = "binomial",
    kind = "option",
    edge = "none",
    fml = y3 ~ g1 + y2,
    fam = "binomial"
  ),
  quasibinomial = list(
    name = "quasibinomial",
    kind = "option",
    edge = "none",
    fml = y3 ~ g1 + y2,
    fam = "quasibinomial"
  ),
  poisson = list(
    name = "poisson",
    kind = "option",
    edge = "none",
    fml = ycount ~ g1 + y2,
    fam = "poisson"
  ),
  quasipoisson = list(
    name = "quasipoisson",
    kind = "option",
    edge = "none",
    fml = ycount ~ g1 + y2,
    fam = "quasipoisson"
  ),
  # Nine coefficients on y3; some f x g1 cells are small. Shows where the
  # IRLS fit on raw weights diverges (G8).
  binom_interact = list(
    name = "binom_interact",
    kind = "option",
    edge = "none",
    fml = y3 ~ f * g1,
    fam = "quasibinomial"
  ),
  na_y = list(
    name = "na_y",
    kind = "edge",
    edge = "na_outcome",
    fml = yna ~ g1 + y2,
    fam = "gaussian"
  ),
  na_x = list(
    name = "na_x",
    kind = "edge",
    edge = "na_predictor",
    fml = y1 ~ gna + y2,
    fam = "gaussian"
  ),
  na_fail = list(
    name = "na_fail",
    kind = "edge",
    edge = "na_fail",
    fml = yna ~ g1 + y2,
    fam = "gaussian",
    na_fail = TRUE
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    fml = y1 ~ g1 + y2,
    fam = "gaussian",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    fml = yconst ~ g1 + y2,
    fam = "gaussian"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    fml = y1 ~ g1 + y2,
    fam = "gaussian",
    small = TRUE
  )
)

fam_obj <- function(v) get(v$fam, envir = asNamespace("stats"))()

f_sc <- function(pair, spec, v) {
  na_act <- if (isTRUE(v$na_fail)) stats::na.fail else stats::na.omit
  fit <- survey_glm(pair$sc, v$fml, family = fam_obj(v), na.action = na_act)
  b <- stats::coef(fit)
  V <- stats::vcov(fit)
  p <- length(b)
  ci <- stats::confint(fit)
  sm <- summary(fit)
  cm <- sm$coefficients
  rbind(
    lng("est", names(b), b),
    lng("se", names(b), sqrt(diag(V))),
    lng("ci_low", names(b), ci[, 1L]),
    lng("ci_high", names(b), ci[, 2L]),
    lng("stat", names(b), cm[, "t value"]),
    lng("p", names(b), cm[, "Pr(>|t|)"]),
    lng("df", "all", max(1, fit@degf - (p - 1L))),
    lng_vcov(V),
    lng_try("df_resid", lng("df_resid", "all", stats::df.residual(fit))),
    lng_try("deviance", lng("deviance", "all", stats::deviance(fit))),
    lng_try("dispersion", lng("dispersion", "all", sm$dispersion)),
    lng_try("aic", lng("aic", "all", stats::AIC(fit))),
    lng_try("loglik", lng("loglik", "all", as.numeric(stats::logLik(fit)))),
    lng_try("bic", lng("bic", "all", stats::BIC(fit))),
    lng_try("pred_link", {
      pr <- stats::predict(fit, new_data = ND, type = "link", se_fit = TRUE)
      rbind(lng("pred_link", "r", pr$fit), lng("pred_link_se", "r", pr$se_fit))
    }),
    lng_try("pred_resp", {
      pr <- stats::predict(fit, new_data = ND, type = "response", se_fit = TRUE)
      rbind(lng("pred_resp", "r", pr$fit), lng("pred_resp_se", "r", pr$se_fit))
    })
  )
}

f_sv <- function(pair, spec, v) {
  # svyglm() re-evaluates family and na.action from match.call() (the
  # replicate method in the caller's frame), so do.call() puts the values,
  # not symbols, in the call.
  args <- list(formula = v$fml, design = pair$sv, family = fam_obj(v))
  if (isTRUE(v$na_fail)) {
    args$na.action <- stats::na.fail
  }
  fit <- do.call(svyglm, args)
  b <- stats::coef(fit)
  V <- stats::vcov(fit)
  ci <- stats::confint(fit)
  sm <- summary(fit)
  cm <- sm$coefficients
  rbind(
    lng("est", names(b), b),
    lng("se", names(b), sqrt(diag(V))),
    lng("ci_low", names(b), ci[, 1L]),
    lng("ci_high", names(b), ci[, 2L]),
    lng("stat", names(b), cm[, "t value"]),
    lng("p", names(b), cm[, "Pr(>|t|)"]),
    lng("df", "all", sm$df.residual),
    lng_vcov(V),
    lng_try("df_resid", lng("df_resid", "all", stats::df.residual(fit))),
    lng_try("deviance", lng("deviance", "all", stats::deviance(fit))),
    lng_try(
      "dispersion",
      lng("dispersion", "all", as.numeric(sm$dispersion)[1L])
    ),
    lng_try("aic", lng("aic", "all", stats::AIC(fit)[["AIC"]])),
    lng_try("loglik", lng("loglik", "all", as.numeric(stats::logLik(fit)))),
    lng_try("bic", lng("bic", "all", stats::BIC(fit, maximal = fit)[["BIC"]])),
    lng_try("pred_link", {
      pr <- stats::predict(fit, newdata = ND, type = "link", se.fit = TRUE)
      rbind(
        lng("pred_link", "r", stats::coef(pr)),
        lng("pred_link_se", "r", SE(pr))
      )
    }),
    lng_try("pred_resp", {
      pr <- stats::predict(fit, newdata = ND, type = "response", se.fit = TRUE)
      rbind(
        lng("pred_resp", "r", stats::coef(pr)),
        lng("pred_resp_se", "r", SE(pr))
      )
    })
  )
}

keys <- parity_design_keys()
fams <- c(
  "binomial",
  "quasibinomial",
  "poisson",
  "quasipoisson",
  "binom_interact"
)
edges <- c("na_y", "na_x", "na_fail", "zero_wt", "constant", "small_n")
plan <- rbind(
  models_block(keys, DOMAIN_SUBSETS, "default"),
  do.call(
    rbind,
    lapply(fams, function(f) {
      models_block(keys, c("whole", "dom_col"), f)
    })
  ),
  do.call(
    rbind,
    lapply(edges, function(e) {
      models_block(EDGE_DESIGNS, c("whole", "dom_col"), e)
    })
  ),
  models_lonely_block("default")
)

t0 <- Sys.time()
rows <- models_rows("glm", function() {
  rbind(
    parity_run("glm", "survey_glm", plan, glm_variants, f_sc, f_sv, df = DF),
    models_na_rows(
      "glm",
      "survey_glm",
      c("grp1", "grp2", "grp_dom", "grp_single"),
      "survey_glm() has no group argument"
    )
  )
})
# Root causes found in this family (models-findings.md, G1 to G8). The
# output-specific ones go before the known causes, so a df.residual row on a
# nonprob design reads G3 and not K7.
nongauss <- function(x) x$variant %in% fams
glm_pre <- list(
  list(cause = "G2 predict se is model-based", when = function(x) {
    x$output %in% c("pred_link_se", "pred_resp_se")
  }),
  list(cause = "G3 df.residual is n - p", when = function(x) {
    x$output == "df_resid"
  }),
  list(
    cause = "G4 glm gets raw weights (deviance x mean weight)",
    when = function(x) x$output %in% c("deviance", "loglik")
  ),
  list(
    cause = "G5 AIC/BIC: glm likelihood vs design-based dAIC/dBIC",
    when = function(x) x$output %in% c("aic", "bic")
  ),
  list(
    cause = "G6 dispersion: glm model-based vs svyvar of residuals",
    when = function(x) x$output == "dispersion"
  ),
  list(cause = "G8 binomial IRLS diverges on raw weights", when = function(x) {
    grepl("surveycore_warning_glm_convergence", x$warnings)
  })
)
glm_post <- list(
  list(
    cause = "G1 calibrated glm vcov skips the calibration projection",
    when = function(x) {
      startsWith(x$design, "CAL_") &
        x$output %in% c("se", "vcov", "ci_low", "ci_high", "stat", "p")
    }
  ),
  list(
    cause = "G7 IRLS start and stop depend on weight scale",
    when = function(x) {
      nongauss(x) & x$status == "differs" & x$diff < 1e-4
    }
  ),
  list(
    cause = paste0(
      "G7 separated f x g1 cell: both fits run off toward infinity and",
      " stop at different points"
    ),
    when = function(x) x$variant == "binom_interact" & x$status == "differs"
  ),
  list(
    cause = "by design: df clamped to 1 (surveycore_warning_insufficient_df)",
    when = function(x) x$variant == "small_n"
  ),
  list(
    cause = "constant outcome: coefficient SEs are rounding noise",
    when = function(x) x$variant == "constant"
  ),
  list(
    cause = paste0(
      "by design: zero weights refused",
      " (surveycore_error_weights_nonpositive)"
    ),
    when = function(x) x$status == "design_error"
  ),
  list(
    cause = "both refuse; surveycore raises an untyped contrasts error",
    when = function(x) x$subset == "dom_one" & !startsWith(x$design, "CAL_")
  ),
  list(
    cause = paste0(
      "surveycore refuses (untyped contrasts error); survey returns an",
      " intercept-only fit"
    ),
    when = function(x) x$subset == "dom_one"
  ),
  list(
    cause = "both refuse by design (na.fail / lonely.psu = fail)",
    when = function(x) x$status == "both_error"
  ),
  list(cause = "survey refuses logLik on svrepglm", when = function(x) {
    x$output == "loglik" & x$status == "sv_error"
  }),
  list(cause = "survey AIC fails (singular)", when = function(x) {
    x$output == "aic" & x$status == "sv_error"
  })
)
rows <- models_label(rows, c(glm_pre, models_known_rules(), glm_post))
models_write(rows, "glm")
cat("glm:", round(as.numeric(Sys.time() - t0, units = "secs")), "s\n")
