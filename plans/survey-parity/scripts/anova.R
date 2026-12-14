# get_anova() and anova.survey_glm_fit() against survey's anova.svyglm()
# and regTermTest().
# Run from the package root: Rscript plans/survey-parity/scripts/anova.R
#
# Forms of the surveycore call (variant field `form`):
#   design  get_anova(design, formula, method, test)  - sequential terms
#   fit     get_anova(survey_glm(...), method, test)  - sequential terms
#   list    get_anova(list(fit0, fit1), method, test) - one nested test
#   anova   anova(fit1, fit0, method, test)           - one nested test
#   null    get_anova(design, y1 ~ y2, method = "Wald", null = -0.5)
# survey side: anova(svyglm, method, test) (a list of regTermTest results,
# one per term, each term tested in the model holding the terms before it),
# anova(svyglm1, svyglm0, method, test), or regTermTest(..., null = -0.5).
#
# Outputs per term row (keys t1, t2, ...): stat (LRT: the working 2logLR sum
# "chisq"; Wald F: Ftest; Wald Chisq: chisq), df, ddf (survey's Inf for a
# Chisq test is read as NA, which is what surveycore returns), deff (LRT:
# mean of the lambda eigenvalues; Wald: NA on both sides), p.
source("plans/survey-parity/scripts/_models.R")

DF <- models_frame()

av <- function(
  name,
  kind = "option",
  edge = "none",
  method = "LRT",
  test = "F",
  form = "design",
  fml = y1 ~ g1 + y2,
  fml0 = y1 ~ g1,
  fam = "gaussian",
  ...
) {
  c(
    list(
      name = name,
      kind = kind,
      edge = edge,
      method = method,
      test = test,
      form = form,
      fml = fml,
      fml0 = fml0,
      fam = fam
    ),
    list(...)
  )
}
anova_variants <- list(
  LRT_F = av("LRT_F", kind = "default"),
  LRT_Chisq = av("LRT_Chisq", test = "Chisq"),
  Wald_F = av("Wald_F", method = "Wald"),
  Wald_Chisq = av("Wald_Chisq", method = "Wald", test = "Chisq"),
  fit_form = av("fit_form", form = "fit"),
  qb_LRT_F = av(
    "qb_LRT_F",
    fml = y3 ~ g1 + y2,
    fml0 = y3 ~ g1,
    fam = "quasibinomial"
  ),
  qb_Wald_F = av(
    "qb_Wald_F",
    method = "Wald",
    fml = y3 ~ g1 + y2,
    fml0 = y3 ~ g1,
    fam = "quasibinomial"
  ),
  nested_LRT_F = av("nested_LRT_F", form = "list"),
  nested_LRT_Chisq = av("nested_LRT_Chisq", form = "list", test = "Chisq"),
  nested_Wald_F = av("nested_Wald_F", form = "list", method = "Wald"),
  anova_method = av("anova_method", form = "anova"),
  null_Wald = av("null_Wald", form = "null", method = "Wald", fml = y1 ~ y2),
  na_y = av(
    "na_y",
    kind = "edge",
    edge = "na_outcome",
    fml = yna ~ g1 + y2,
    fml0 = yna ~ g1
  ),
  constant = av(
    "constant",
    kind = "edge",
    edge = "constant",
    fml = yconst ~ g1 + y2,
    fml0 = yconst ~ g1
  ),
  small_n = av("small_n", kind = "edge", edge = "small_n", small = TRUE)
)

fam_of <- function(v) get(v$fam, asNamespace("stats"))()

anova_lng <- function(stat, df, ddf, deff, p) {
  k <- paste0("t", seq_along(stat))
  rbind(
    lng("stat", k, stat),
    lng("df", k, df),
    lng("ddf", k, ddf),
    lng("deff", k, deff),
    lng("p", k, p)
  )
}

f_sc <- function(pair, spec, v) {
  fam <- fam_of(v)
  res <- switch(
    v$form,
    design = get_anova(
      pair$sc,
      formula = v$fml,
      family = fam,
      method = v$method,
      test = v$test,
      label_vars = FALSE
    ),
    fit = get_anova(
      survey_glm(pair$sc, v$fml, family = fam),
      method = v$method,
      test = v$test,
      label_vars = FALSE
    ),
    list = get_anova(
      list(
        survey_glm(pair$sc, v$fml0, family = fam),
        survey_glm(pair$sc, v$fml, family = fam)
      ),
      method = v$method,
      test = v$test,
      label_vars = FALSE
    ),
    anova = stats::anova(
      survey_glm(pair$sc, v$fml, family = fam),
      survey_glm(pair$sc, v$fml0, family = fam),
      method = v$method,
      test = v$test
    ),
    null = get_anova(
      pair$sc,
      formula = v$fml,
      method = "Wald",
      test = v$test,
      null = -0.5,
      label_vars = FALSE
    )
  )
  anova_lng(res$statistic, res$df, res$ddf, res$deff, res$p_value)
}

f_sv <- function(pair, spec, v) {
  fam <- fam_of(v)
  fit <- do.call(svyglm, list(formula = v$fml, design = pair$sv, family = fam))
  els <- if (v$form %in% c("design", "fit")) {
    s <- stats::anova(fit, method = v$method, test = v$test)
    if (inherits(s, "seqanova.svyglm")) unclass(s) else list(s)
  } else if (v$form %in% c("list", "anova")) {
    fit0 <- do.call(
      svyglm,
      list(formula = v$fml0, design = pair$sv, family = fam)
    )
    list(stats::anova(fit, fit0, method = v$method, test = v$test))
  } else {
    list(regTermTest(fit, ~y2, null = -0.5, method = "Wald"))
  }
  get1 <- function(el) {
    stat <- if (!is.null(el$Ftest)) el$Ftest else el$chisq
    ddf <- if (is.null(el$ddf) || is.infinite(el$ddf) || v$test == "Chisq") {
      NA_real_
    } else {
      el$ddf
    }
    deff <- if (v$method == "LRT") mean(el$lambda) else NA_real_
    c(
      stat = unname(stat),
      df = unname(el$df),
      ddf = unname(ddf),
      deff = deff,
      p = unname(as.numeric(el$p))
    )
  }
  m <- do.call(rbind, lapply(els, get1))
  anova_lng(m[, "stat"], m[, "df"], m[, "ddf"], m[, "deff"], m[, "p"])
}

keys <- parity_design_keys()
opt_all <- c(
  "LRT_Chisq",
  "Wald_F",
  "Wald_Chisq",
  "qb_LRT_F",
  "qb_Wald_F",
  "nested_LRT_F",
  "nested_Wald_F"
)
opt_few <- c("fit_form", "anova_method", "nested_LRT_Chisq", "null_Wald")
plan <- rbind(
  models_block(keys, DOMAIN_SUBSETS, "LRT_F"),
  do.call(
    rbind,
    lapply(opt_all, function(o) {
      models_block(keys, c("whole", "dom_col"), o)
    })
  ),
  do.call(
    rbind,
    lapply(opt_few, function(o) {
      models_block(OPTION_DESIGNS, c("whole", "dom_col"), o)
    })
  ),
  do.call(
    rbind,
    lapply(c("na_y", "constant", "small_n"), function(e) {
      models_block(EDGE_DESIGNS, c("whole", "dom_col"), e)
    })
  ),
  models_lonely_block("LRT_F")
)

t0 <- Sys.time()
rows <- models_rows("anova", function() {
  r <- parity_run(
    "anova",
    "get_anova",
    plan,
    anova_variants,
    f_sc,
    f_sv,
    df = DF
  )
  r$fun[r$variant == "anova_method"] <- "anova.survey_glm_fit"
  rbind(
    r,
    models_na_rows(
      "anova",
      "get_anova",
      c("grp1", "grp2", "grp_dom", "grp_single"),
      "get_anova() has no group argument"
    )
  )
})
# Root causes (models-findings.md). G1 and G7 are the survey_glm() causes
# found in glm.R; A1 is found here.
lrt <- function(x) {
  x$variant %in%
    c(
      "LRT_F",
      "LRT_Chisq",
      "fit_form",
      "qb_LRT_F",
      "nested_LRT_F",
      "nested_LRT_Chisq",
      "anova_method",
      "na_y",
      "constant",
      "small_n"
    )
}
anova_pre <- list(
  list(
    cause = paste0(
      "A1 LRT statistic and deff on a domain scaled by a",
      " weight-normalisation constant"
    ),
    when = function(x) {
      lrt(x) &
        x$subset %in%
          c("dom_col", "dom_filter", "dom_lonely", "dom_dropstrata") &
        x$output %in% c("stat", "deff")
    }
  )
)
anova_post <- list(
  list(
    cause = "G1 calibrated glm vcov skips the calibration projection",
    when = function(x) startsWith(x$design, "CAL_")
  ),
  list(
    cause = "G7 IRLS start and stop depend on weight scale",
    when = function(x) {
      startsWith(x$variant, "qb_") & x$status == "differs" & x$diff < 1e-4
    }
  ),
  list(cause = "constant outcome: statistic is 0/0", when = function(x) {
    x$variant == "constant"
  }),
  list(
    cause = "by design: df clamped to 1 where survey has df <= 0",
    when = function(x) x$variant == "small_n"
  ),
  list(
    cause = "both refuse; surveycore raises an untyped contrasts error",
    when = function(x) x$subset == "dom_one"
  ),
  list(cause = "both refuse by design (lonely.psu = fail)", when = function(x) {
    x$status == "both_error"
  })
)
rows <- models_label(rows, c(anova_pre, models_known_rules(), anova_post))
models_write(rows, "anova")
cat("anova:", round(as.numeric(Sys.time() - t0, units = "secs")), "s\n")
