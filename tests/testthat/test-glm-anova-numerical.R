# tests/testthat/test-glm-anova-numerical.R
#
# Numerical oracle tests: get_anova() vs survey::regTermTest().
#
# All blocks guarded by skip_if_not_installed("survey").
#
# Tolerances (per .claude/rules/testing-surveycore.md and spec §VII):
#   statistic: 1e-8
#   p-value:   1e-6
#
# Note: anova.svyglm() internally calls update(model, ...) which evaluates
# the original svyglm call in its formula environment. In test_that() scope
# that lookup fails because `sv` is local. We therefore compare against
# survey::regTermTest() (the helper anova.svyglm wraps), which operates
# directly on fitted model objects with no environment re-evaluation. This
# is the same oracle used by anova.svyglm per term.

skip_on_cran()

# ═══════════════════════════════════════════════════════════════════════════
# 1. Taylor sequential — 4 combos
# ═══════════════════════════════════════════════════════════════════════════

test_that("get_anova() Taylor/LRT/F matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  # regTermTest(method="LRT") internally calls update() which evaluates
  # unqualified svyglm() — requires survey attached to the search path.
  suppressPackageStartupMessages(library(survey))
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  # Assign to globalenv so update() inside regTermTest can find it.
  assign(
    "sv",
    survey::svydesign(
      ids = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = nhanes_sub,
      nest = TRUE
    ),
    envir = globalenv()
  )
  on.exit(rm("sv", envir = globalenv()), add = TRUE)
  sv <- get("sv", envir = globalenv())

  fit_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  # Sequential LRT: test each term on the model reduced to its left-hand side.
  fit_sv_full <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)
  fit_sv_red <- survey::svyglm(bpxsy1 ~ ridageyr, design = sv)

  r_sc <- get_anova(fit_sc, method = "LRT", test = "F")

  r_age <- survey::regTermTest(fit_sv_red, "ridageyr", method = "LRT")
  r_sex <- survey::regTermTest(fit_sv_full, "riagendr", method = "LRT")

  expect_equal(r_sc$statistic[1L], as.numeric(r_age$chisq), tolerance = 1e-8)
  expect_equal(r_sc$statistic[2L], as.numeric(r_sex$chisq), tolerance = 1e-8)
  expect_equal(r_sc$p_value[1L], as.numeric(r_age$p), tolerance = 1e-6)
  expect_equal(r_sc$p_value[2L], as.numeric(r_sex$p), tolerance = 1e-6)
})

test_that("get_anova() Taylor/LRT/Chisq matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  # regTermTest(method="LRT") internally calls update() which evaluates
  # unqualified svyglm() — requires survey attached to the search path.
  suppressPackageStartupMessages(library(survey))
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  assign(
    "sv",
    survey::svydesign(
      ids = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = nhanes_sub,
      nest = TRUE
    ),
    envir = globalenv()
  )
  on.exit(rm("sv", envir = globalenv()), add = TRUE)
  sv <- get("sv", envir = globalenv())

  fit_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  fit_sv_full <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)
  fit_sv_red <- survey::svyglm(bpxsy1 ~ ridageyr, design = sv)

  r_sc <- get_anova(fit_sc, method = "LRT", test = "Chisq")

  r_age <- survey::regTermTest(
    fit_sv_red,
    "ridageyr",
    method = "LRT",
    df = Inf
  )
  r_sex <- survey::regTermTest(
    fit_sv_full,
    "riagendr",
    method = "LRT",
    df = Inf
  )

  expect_equal(r_sc$statistic[1L], as.numeric(r_age$chisq), tolerance = 1e-8)
  expect_equal(r_sc$statistic[2L], as.numeric(r_sex$chisq), tolerance = 1e-8)
  expect_equal(r_sc$p_value[1L], as.numeric(r_age$p), tolerance = 1e-6)
  expect_equal(r_sc$p_value[2L], as.numeric(r_sex$p), tolerance = 1e-6)
})

test_that("get_anova() Taylor/Wald/F matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    weights = ~wtmec2yr,
    strata = ~sdmvstra,
    data = nhanes_sub,
    nest = TRUE
  )

  fit_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  # Sequential Wald tests each term on the model reduced to its left-hand side.
  # Outer term (riagendr) is tested on the full model; leading term (ridageyr)
  # on the reduced-by-riagendr model.
  fit_sv_full <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)
  fit_sv_red <- survey::svyglm(bpxsy1 ~ ridageyr, design = sv)

  r_sc <- get_anova(fit_sc, method = "Wald", test = "F")

  r_age <- survey::regTermTest(fit_sv_red, "ridageyr", method = "Wald")
  r_sex <- survey::regTermTest(fit_sv_full, "riagendr", method = "Wald")

  # Wald method: regTermTest stores the F-statistic in $Ftest.
  expect_equal(r_sc$statistic[1L], as.numeric(r_age$Ftest), tolerance = 1e-8)
  expect_equal(r_sc$statistic[2L], as.numeric(r_sex$Ftest), tolerance = 1e-8)
  expect_equal(r_sc$p_value[1L], as.numeric(r_age$p), tolerance = 1e-6)
  expect_equal(r_sc$p_value[2L], as.numeric(r_sex$p), tolerance = 1e-6)
})

test_that("get_anova() Taylor/Wald/Chisq matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    weights = ~wtmec2yr,
    strata = ~sdmvstra,
    data = nhanes_sub,
    nest = TRUE
  )

  fit_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  fit_sv_full <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)
  fit_sv_red <- survey::svyglm(bpxsy1 ~ ridageyr, design = sv)

  r_sc <- get_anova(fit_sc, method = "Wald", test = "Chisq")

  r_age <- survey::regTermTest(
    fit_sv_red,
    "ridageyr",
    method = "Wald",
    df = Inf
  )
  r_sex <- survey::regTermTest(
    fit_sv_full,
    "riagendr",
    method = "Wald",
    df = Inf
  )

  expect_equal(r_sc$statistic[1L], as.numeric(r_age$chisq), tolerance = 1e-8)
  expect_equal(r_sc$statistic[2L], as.numeric(r_sex$chisq), tolerance = 1e-8)
  expect_equal(r_sc$p_value[1L], as.numeric(r_age$p), tolerance = 1e-6)
  expect_equal(r_sc$p_value[2L], as.numeric(r_sex$p), tolerance = 1e-6)
})

# ═══════════════════════════════════════════════════════════════════════════
# 2. Taylor comparison mode
# ═══════════════════════════════════════════════════════════════════════════

test_that("get_anova() Taylor comparison LRT/F matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  # regTermTest(method="LRT") internally calls update() which evaluates
  # unqualified svyglm() — requires survey attached to the search path.
  suppressPackageStartupMessages(library(survey))
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  # Assign design to globalenv so update() can resolve its name.
  assign(
    "sv",
    survey::svydesign(
      ids = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = nhanes_sub,
      nest = TRUE
    ),
    envir = globalenv()
  )
  on.exit(rm("sv", envir = globalenv()), add = TRUE)
  sv <- get("sv", envir = globalenv())
  fit_s_sc <- survey_glm(sc, bpxsy1 ~ ridageyr)
  fit_b_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  fit_b_sv <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)

  r_sc <- get_anova(list(fit_s_sc, fit_b_sc), method = "LRT", test = "F")
  # Oracle: test dropping riagendr from the full model.
  r_sv <- survey::regTermTest(fit_b_sv, "riagendr", method = "LRT")

  expect_equal(
    as.numeric(r_sc$statistic[1L]),
    as.numeric(r_sv$chisq),
    tolerance = 1e-8
  )
  expect_equal(
    as.numeric(r_sc$p_value[1L]),
    as.numeric(r_sv$p),
    tolerance = 1e-6
  )
})

test_that("get_anova() Taylor comparison Wald/Chisq matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  nhanes_sub <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  sc <- as_survey(
    nhanes_sub,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    weights = ~wtmec2yr,
    strata = ~sdmvstra,
    data = nhanes_sub,
    nest = TRUE
  )
  fit_s_sc <- survey_glm(sc, bpxsy1 ~ ridageyr)
  fit_b_sc <- survey_glm(sc, bpxsy1 ~ ridageyr + riagendr)
  fit_b_sv <- survey::svyglm(bpxsy1 ~ ridageyr + riagendr, design = sv)

  r_sc <- get_anova(list(fit_s_sc, fit_b_sc), method = "Wald", test = "Chisq")
  r_sv <- survey::regTermTest(
    fit_b_sv,
    "riagendr",
    method = "Wald",
    df = Inf
  )

  expect_equal(
    as.numeric(r_sc$statistic[1L]),
    as.numeric(r_sv$chisq),
    tolerance = 1e-8
  )
  expect_equal(
    as.numeric(r_sc$p_value[1L]),
    as.numeric(r_sv$p),
    tolerance = 1e-6
  )
})

# ═══════════════════════════════════════════════════════════════════════════
# 3. BRR replicate oracle (acs_pums_wy)
# ═══════════════════════════════════════════════════════════════════════════

test_that("get_anova() BRR replicate Wald/F matches regTermTest() [numerical]", {
  skip_if_not_installed("survey")
  rep_cols <- grep("^prwgtp[0-9]+$", names(acs_pums_wy), value = TRUE)
  skip_if(length(rep_cols) == 0L, "acs_pums_wy missing replicate weights")
  skip_if(
    !all(c("wagp", "agep", "sex") %in% names(acs_pums_wy)),
    "acs_pums_wy columns missing"
  )

  sc <- as_survey_replicate(
    acs_pums_wy,
    weights = pwgtp,
    repweights = all_of(rep_cols),
    type = "BRR"
  )
  sv <- survey::svrepdesign(
    weights = ~pwgtp,
    repweights = acs_pums_wy[, rep_cols],
    data = acs_pums_wy,
    type = "BRR",
    combined.weights = TRUE
  )

  fit_sc <- survey_glm(sc, wagp ~ agep + sex)
  fit_sv <- survey::svyglm(wagp ~ agep + sex, design = sv)

  r_sc <- get_anova(fit_sc, method = "Wald", test = "F")
  r_age <- survey::regTermTest(fit_sv, "agep", method = "Wald")
  r_sex <- survey::regTermTest(fit_sv, "sex", method = "Wald")

  expect_equal(r_sc$statistic[1L], as.numeric(r_age$Ftest), tolerance = 1e-8)
  expect_equal(r_sc$statistic[2L], as.numeric(r_sex$Ftest), tolerance = 1e-8)
  expect_equal(r_sc$p_value[1L], as.numeric(r_age$p), tolerance = 1e-6)
  expect_equal(r_sc$p_value[2L], as.numeric(r_sex$p), tolerance = 1e-6)
})

# ═══════════════════════════════════════════════════════════════════════════
# 4. Two-phase oracle
# ═══════════════════════════════════════════════════════════════════════════

test_that("get_anova() two-phase Wald/F runs without error [smoke]", {
  skip_if_not_installed("survey")
  df <- make_survey_data(
    n = 400,
    n_psu = 40,
    n_strata = 4,
    design = "twophase",
    seed = 7L
  )
  skip_if(!"subset" %in% names(df), "twophase helper missing subset column")

  ph1 <- as_survey(df, ids = psu, weights = wt, strata = strata, fpc = fpc)
  sc <- as_survey_twophase(ph1, subset = subset, method = "approx")
  fit_sc <- survey_glm(sc, y1 ~ y2 + y3)

  r_sc <- get_anova(fit_sc, method = "Wald", test = "F")

  # Two-phase variance is approximated via method="approx" in surveycore and
  # differs from survey::twophase() in finite samples (legitimate method
  # divergence, not a bug in get_anova). Assert shape and finite p-values
  # rather than exact numerical equality.
  expect_s3_class(r_sc, "survey_anova")
  expect_equal(nrow(r_sc), 2L)
  expect_true(all(is.finite(r_sc$statistic)))
  expect_true(all(is.finite(r_sc$p_value)))
  expect_true(all(r_sc$p_value >= 0 & r_sc$p_value <= 1))
})

# ═══════════════════════════════════════════════════════════════════════════
# 5. LRT weight divisor on a domain (issue #462)
# ═══════════════════════════════════════════════════════════════════════════
#
# Before the working LRT, get_anova() divides the weights by the mean weight
# of the domain rows, on every design class. The statistic and `deff` scale
# by 1 / divisor; the p-value does not move.
#
# survey divides by the mean over the rows its design holds. subset() on a
# plain design removes the rows outside the domain, so the two agree. On a
# postStratify() design and a twophase(method = "full") design, subset()
# keeps those rows at weight 0, so survey's mean counts them as zeros. There
# the statistic and `deff` differ by (domain rows / rows survey holds), and
# the p-value agrees.

# survey's sequential working LRT, one regTermTest() per term. regTermTest()
# calls update(), which evaluates svyglm() again by the names in its call, so
# the design goes into the global environment under one fixed name.
.anova_dom_survey_lrt <- function(design, formula) {
  suppressPackageStartupMessages(library(survey))
  assign("sv_anova_dom", design, envir = globalenv())
  on.exit(rm("sv_anova_dom", envir = globalenv()), add = TRUE)

  response <- all.vars(formula)[[1L]]
  terms <- attr(stats::terms(formula), "term.labels")
  rows <- lapply(seq_along(terms), function(k) {
    f_k <- stats::reformulate(terms[seq_len(k)], response = response)
    fit <- eval(bquote(survey::svyglm(.(f_k), design = sv_anova_dom)))
    r <- survey::regTermTest(fit, terms[[k]], method = "LRT")
    c(
      chisq = as.numeric(r$chisq),
      deff = mean(r$lambda),
      p = as.numeric(r$p)
    )
  })
  as.data.frame(do.call(rbind, rows))
}

# .anova_dom_survey_lrt() on a design whose subset() keeps the rows outside
# the domain at weight 0. glm() warns about those rows once per
# summary.glm() call; the warnings are asserted by their text, because
# survey and stats raise them with no class.
.anova_dom_survey_lrt_zero_wt <- function(design, formula) {
  sv_warnings <- testthat::capture_warnings(
    out <- .anova_dom_survey_lrt(design, formula)
  )
  expect_true(length(sv_warnings) > 0L)
  expect_true(all(grepl(
    "observations with zero weight not used for calculating dispersion",
    sv_warnings,
    fixed = TRUE
  )))
  out
}

# The same three columns from get_anova(), without their `label` attributes.
.anova_dom_sc_lrt <- function(design, formula) {
  r <- get_anova(design, formula, method = "LRT")
  data.frame(
    chisq = as.numeric(r$statistic),
    deff = as.numeric(r$deff),
    p = as.numeric(r$p_value)
  )
}

# NHANES with a domain of adults 40 and over. bpxsy1 is NA on some domain
# rows; those rows still count in the divisor on both sides.
.anova_dom_nhanes <- function() {
  nh <- nhanes_2017[nhanes_2017$wtmec2yr > 0, ]
  nh$sex <- ifelse(nh$riagendr == 1, "Male", "Female")
  nh$dom <- nh$ridageyr >= 40
  nh
}

test_that("LRT on a Taylor domain matches regTermTest() on subset() [oracle]", {
  skip_if_not_installed("survey")
  nh <- .anova_dom_nhanes()
  sc <- as_survey(
    nh,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  sc_dom <- set_domain_marker(sc, "logical", nh$dom)
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    weights = ~wtmec2yr,
    strata = ~sdmvstra,
    data = nh,
    nest = TRUE
  )

  r_sc <- .anova_dom_sc_lrt(sc_dom, bpxsy1 ~ ridageyr + riagendr)
  r_sv <- .anova_dom_survey_lrt(
    subset(sv, dom),
    bpxsy1 ~ ridageyr + riagendr
  )

  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
  expect_equal(r_sc$deff, r_sv$deff, tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

test_that("LRT with no domain matches regTermTest() on all rows [oracle]", {
  skip_if_not_installed("survey")
  nh <- .anova_dom_nhanes()
  sc <- as_survey(
    nh,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu,
    weights = ~wtmec2yr,
    strata = ~sdmvstra,
    data = nh,
    nest = TRUE
  )

  r_sc <- .anova_dom_sc_lrt(sc, bpxsy1 ~ ridageyr + riagendr)
  r_sv <- .anova_dom_survey_lrt(sv, bpxsy1 ~ ridageyr + riagendr)

  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
  expect_equal(r_sc$deff, r_sv$deff, tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

# A post-stratified Taylor design in surveycore's own form: the calibrated
# weights in the weight column and the calibration in @calibration, as
# surveywts writes them. The weights are computed here from the population
# counts, not read from survey.
.anova_dom_calibrated <- function(nh) {
  pop <- c(Female = 1.65e8, Male = 1.6e8)
  g <- as.numeric(pop[nh$sex] / tapply(nh$wtmec2yr, nh$sex, sum)[nh$sex])
  nh$cal_wt <- nh$wtmec2yr * g
  as_survey(
    nh,
    ids = sdmvpsu,
    weights = cal_wt,
    strata = sdmvstra,
    nest = TRUE,
    calibration = list(
      as_caldata(nh$wtmec2yr, g, stats::model.matrix(~ 0 + sex, nh))
    )
  )
}

test_that("calibrated domain LRT matches as_svydesign() + subset() [oracle]", {
  skip_if_not_installed("survey")
  nh <- .anova_dom_nhanes()
  sc <- .anova_dom_calibrated(nh)
  sc_dom <- set_domain_marker(sc, "logical", nh$dom)
  # as_svydesign() drops @calibration, so survey sees a plain design and
  # subset() removes the rows outside the domain.
  sv <- as_svydesign(sc)

  r_sc <- .anova_dom_sc_lrt(sc_dom, bpxsy1 ~ ridageyr + riagendr)
  r_sv <- .anova_dom_survey_lrt(
    subset(sv, dom),
    bpxsy1 ~ ridageyr + riagendr
  )

  # The statistic depends on the weights and the divisor only. `deff` and
  # the p-value also depend on the variance, which differs on this route:
  # survey_glm() applies the calibration projection (#453) and survey,
  # which sees no calibration after as_svydesign(), does not.
  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
})

test_that("postStratify() domain LRT scales by domain/all rows [oracle]", {
  skip_if_not_installed("survey")
  nh <- .anova_dom_nhanes()
  sc <- .anova_dom_calibrated(nh)
  sc_dom <- set_domain_marker(sc, "logical", nh$dom)
  sv <- survey::postStratify(
    survey::svydesign(
      ids = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = nh,
      nest = TRUE
    ),
    ~sex,
    data.frame(sex = c("Female", "Male"), Freq = c(1.65e8, 1.6e8))
  )

  r_sc <- .anova_dom_sc_lrt(sc_dom, bpxsy1 ~ ridageyr + riagendr)
  r_sv <- .anova_dom_survey_lrt_zero_wt(
    subset(sv, dom),
    bpxsy1 ~ ridageyr + riagendr
  )

  factor <- sum(nh$dom) / nrow(nh)
  expect_equal(r_sc$chisq / r_sv$chisq, rep(factor, 2L), tolerance = 1e-8)
  expect_equal(r_sc$deff / r_sv$deff, rep(factor, 2L), tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

# A clustered, stratified phase 1 and a phase 2 drawn within the phase-1
# strata, built on both sides from the same frame. survey's method = "full"
# refuses a weights argument, so the weight column goes in as probs.
.anova_dom_twophase <- function(method) {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 8L,
    design = "twophase",
    seed = 7L
  )
  df$dom <- df$y2 > -0.3
  if (method == "full") {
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
    sv <- survey::twophase(
      id = list(~psu, ~1),
      strata = list(~strata, ~strata),
      probs = list(~ I(1 / wt), NULL),
      fpc = list(~fpc, NULL),
      data = df,
      subset = ~subset,
      method = "full"
    )
  } else {
    ph1 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
    sc <- as_survey_twophase(ph1, subset = subset, method = "simple")
    sv <- survey::twophase(
      id = list(~psu, ~1),
      strata = list(~strata, NULL),
      weights = list(~wt, NULL),
      data = df,
      subset = ~subset,
      method = "simple"
    )
  }
  list(df = df, sc = sc, sv = sv)
}

test_that("two-phase full domain LRT scales by domain/phase-2 rows [oracle]", {
  skip_if_not_installed("survey")
  tp <- .anova_dom_twophase("full")
  sc_dom <- set_domain_marker(tp$sc, "logical", tp$df$dom)

  r_sc <- .anova_dom_sc_lrt(sc_dom, y1 ~ y2 + y3)
  r_sv <- .anova_dom_survey_lrt_zero_wt(subset(tp$sv, dom), y1 ~ y2 + y3)

  factor <- sum(tp$df$dom & tp$df$subset) / sum(tp$df$subset)
  expect_equal(r_sc$chisq / r_sv$chisq, rep(factor, 2L), tolerance = 1e-8)
  expect_equal(r_sc$deff / r_sv$deff, rep(factor, 2L), tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

test_that("two-phase full LRT with no domain matches twophase() [oracle]", {
  skip_if_not_installed("survey")
  tp <- .anova_dom_twophase("full")

  r_sc <- .anova_dom_sc_lrt(tp$sc, y1 ~ y2 + y3)
  r_sv <- .anova_dom_survey_lrt(tp$sv, y1 ~ y2 + y3)

  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
  expect_equal(r_sc$deff, r_sv$deff, tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

test_that("two-phase simple domain LRT equals twophase() + subset() [oracle]", {
  skip_if_not_installed("survey")
  tp <- .anova_dom_twophase("simple")
  sc_dom <- set_domain_marker(tp$sc, "logical", tp$df$dom)

  # subset() on a method = "simple" design removes the rows outside the
  # domain, so survey's mean is over the domain rows too.
  r_sc <- .anova_dom_sc_lrt(sc_dom, y1 ~ y2 + y3)
  r_sv <- .anova_dom_survey_lrt(subset(tp$sv, dom), y1 ~ y2 + y3)

  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
  expect_equal(r_sc$deff, r_sv$deff, tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

test_that("two-phase LRT divisor counts phase-2 rows with NA y1 [oracle]", {
  skip_if_not_installed("survey")
  tp <- .anova_dom_twophase("simple")
  df <- tp$df
  set.seed(1L)
  df$y1[sample(which(df$subset), 30L)] <- NA
  ph1 <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
  sc <- as_survey_twophase(ph1, subset = subset, method = "simple")
  sv <- survey::twophase(
    id = list(~psu, ~1),
    strata = list(~strata, NULL),
    weights = list(~wt, NULL),
    data = df,
    subset = ~subset,
    method = "simple"
  )

  # svyglm() rescales the weights before glm() drops the NA rows, so the
  # divisor is the mean over all phase-2 rows, not over the rows the fit used.
  r_sc <- .anova_dom_sc_lrt(sc, y1 ~ y2 + y3)
  r_sv <- .anova_dom_survey_lrt(sv, y1 ~ y2 + y3)

  expect_equal(r_sc$chisq, r_sv$chisq, tolerance = 1e-8)
  expect_equal(r_sc$deff, r_sv$deff, tolerance = 1e-8)
  expect_equal(r_sc$p, r_sv$p, tolerance = 1e-6)
})

# The rule, stated without survey: on a Gaussian model with no NA rows, the
# statistic for the term added at step k is the drop in deviance when the
# domain rows are fit with weights divided by their own mean.
.anova_dom_deviance_drop <- function(data, w, terms) {
  w <- w / mean(w)
  dev <- vapply(
    0:length(terms),
    function(k) {
      f <- if (k == 0L) {
        y1 ~ 1
      } else {
        stats::reformulate(terms[seq_len(k)], response = "y1")
      }
      stats::deviance(stats::glm(f, data = data, weights = w))
    },
    numeric(1L)
  )
  -diff(dev)
}

# get_anova()'s LRT statistic for y1 ~ y2 + y3. A survey_nonprob design
# warns that its inference is model-based.
.anova_dom_statistic <- function(design) {
  run <- function() {
    as.numeric(get_anova(design, y1 ~ y2 + y3, method = "LRT")$statistic)
  }
  if (S7::S7_inherits(design, survey_nonprob)) {
    expect_warning(
      out <- run(),
      class = "surveycore_warning_nonprob_inference"
    )
    out
  } else {
    run()
  }
}

test_that("LRT divides by the domain-row mean weight on four design classes", {
  designs <- make_all_designs(seed = 42L)
  for (nm in c("taylor", "srs", "replicate", "calibrated")) {
    design <- designs[[nm]]
    df <- survey_data(design)
    w <- df[[design@variables$weights]]
    dom <- df$y2 > -0.3

    expect_equal(
      .anova_dom_statistic(set_domain_marker(design, "logical", dom)),
      .anova_dom_deviance_drop(df[dom, ], w[dom], c("y2", "y3")),
      tolerance = 1e-8,
      label = nm
    )
  }
})

test_that("LRT with no domain divides by the all-row mean on four classes", {
  designs <- make_all_designs(seed = 42L)
  for (nm in c("taylor", "srs", "replicate", "calibrated")) {
    design <- designs[[nm]]
    df <- survey_data(design)
    w <- df[[design@variables$weights]]

    expect_equal(
      .anova_dom_statistic(design),
      .anova_dom_deviance_drop(df, w, c("y2", "y3")),
      tolerance = 1e-8,
      label = nm
    )
  }
})

# ═══════════════════════════════════════════════════════════════════════════
# 8. Three-term sequential LRT: reduced models from the full fit
# ═══════════════════════════════════════════════════════════════════════════

# get_anova() fits each reduced model from the full model's matrix and
# passes each reduced deviance on to the next test. Three terms put two
# reduced models in the chain, so a deviance or a refit that does not match
# survey's shows on at least one row.

test_that("SDR replicate LRT on three terms matches regTermTest() [oracle]", {
  skip_if_not_installed("survey")
  # regTermTest(method = "LRT") calls update(), which evaluates svyglm()
  # with `sv` from the global environment.
  suppressPackageStartupMessages(library(survey))
  df <- acs_pums_wy[!is.na(acs_pums_wy$wagp), ]
  df$sex_f <- factor(df$sex)
  df$hicov_f <- factor(df$hicov)
  rep_cols <- paste0("pwgtp", 1:80)
  sc <- as_survey_replicate(
    df,
    weights = pwgtp,
    repweights = tidyselect::all_of(rep_cols),
    type = "successive-difference",
    mse = TRUE
  )
  assign(
    "sv",
    survey::svrepdesign(
      weights = ~pwgtp,
      repweights = df[, rep_cols],
      data = df,
      type = "successive-difference",
      combined.weights = TRUE,
      mse = TRUE
    ),
    envir = globalenv()
  )
  on.exit(rm("sv", envir = globalenv()), add = TRUE)
  sv <- get("sv", envir = globalenv())

  fit_sc <- survey_glm(sc, wagp ~ agep + sex_f + hicov_f)
  r_sc <- get_anova(fit_sc, method = "LRT", test = "F")

  fit_1 <- survey::svyglm(wagp ~ agep, design = sv)
  fit_2 <- survey::svyglm(wagp ~ agep + sex_f, design = sv)
  fit_3 <- survey::svyglm(wagp ~ agep + sex_f + hicov_f, design = sv)
  r_sv <- list(
    survey::regTermTest(fit_1, "agep", method = "LRT"),
    survey::regTermTest(fit_2, "sex_f", method = "LRT"),
    survey::regTermTest(fit_3, "hicov_f", method = "LRT")
  )
  for (i in 1:3) {
    expect_equal(
      r_sc$statistic[i],
      as.numeric(r_sv[[i]]$chisq),
      tolerance = 1e-8
    )
    expect_equal(r_sc$p_value[i], as.numeric(r_sv[[i]]$p), tolerance = 1e-6)
  }
})

test_that("Taylor quasibinomial LRT on three terms matches regTermTest() [oracle]", {
  skip_if_not_installed("survey")
  suppressPackageStartupMessages(library(survey))
  nh <- nhanes_2017[
    nhanes_2017$wtmec2yr > 0 & !is.na(nhanes_2017$bpxsy1),
  ]
  nh$high_bp <- as.integer(nh$bpxsy1 > 130)
  nh$sex_f <- factor(nh$riagendr)
  nh$race_f <- factor(nh$ridreth3)
  sc <- as_survey(
    nh,
    ids = sdmvpsu,
    weights = wtmec2yr,
    strata = sdmvstra,
    nest = TRUE
  )
  assign(
    "sv",
    survey::svydesign(
      ids = ~sdmvpsu,
      weights = ~wtmec2yr,
      strata = ~sdmvstra,
      data = nh,
      nest = TRUE
    ),
    envir = globalenv()
  )
  on.exit(rm("sv", envir = globalenv()), add = TRUE)
  sv <- get("sv", envir = globalenv())

  fit_sc <- survey_glm(
    sc,
    high_bp ~ ridageyr + sex_f + race_f,
    family = quasibinomial()
  )
  r_sc <- get_anova(fit_sc, method = "LRT", test = "Chisq")

  fam <- quasibinomial()
  fit_1 <- survey::svyglm(high_bp ~ ridageyr, design = sv, family = fam)
  fit_2 <- survey::svyglm(
    high_bp ~ ridageyr + sex_f,
    design = sv,
    family = fam
  )
  fit_3 <- survey::svyglm(
    high_bp ~ ridageyr + sex_f + race_f,
    design = sv,
    family = fam
  )
  r_sv <- list(
    survey::regTermTest(fit_1, "ridageyr", method = "LRT"),
    survey::regTermTest(fit_2, "sex_f", method = "LRT"),
    survey::regTermTest(fit_3, "race_f", method = "LRT")
  )
  for (i in 1:3) {
    expect_equal(
      r_sc$statistic[i],
      as.numeric(r_sv[[i]]$chisq),
      tolerance = 1e-8
    )
  }
  # regTermTest() takes the F reference by default; the Chisq p-value is
  # the saddlepoint tail of the same statistic and eigenvalues.
  for (i in 1:3) {
    expect_equal(r_sc$deff[i], mean(r_sv[[i]]$lambda), tolerance = 1e-8)
  }
})
