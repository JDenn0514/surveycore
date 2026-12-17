# The design effect (deff) of get_means(), get_totals(), get_ratios(),
# get_freqs() and get_effective_n(method = "deff"), issue #448.
#
# deff divides the design variance by the variance under a simple random
# sample of the same size drawn with replacement. That SRS variance uses the
# weighted variance estimate (survey::svyvar()) over n, with no 1 - n/N
# factor: it is survey::svymean(deff = "replace"). The helper is
# .srs_mean_var() in R/utils.R.
#
# Oracle blocks compare with survey's deff = "replace" on the same frame and
# assert the SE as well as deff (.claude/rules/testing-surveycore.md, oracle
# rule 4). Golden blocks pin cells that survey 4.5 cannot check:
#   - replicate ratios: svyratio.svyrep.design(deff = "replace") fails in
#     survey 4.5, and its deff = TRUE puts the replicate variance of the
#     linearized total in the numerator, not the ratio's own variance;
#   - two-phase cells other than method = "full" means: survey's two-phase
#     totals and approx deff are not usable (0.0116 and 0 on pbc);
#   - survey_nonprob designs, which survey has no class for.

deff_frame <- function() {
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 1L)
  df$y3f <- factor(df$y3)
  df$x <- df$y2 + 5
  df$dom <- df$y2 > -0.5
  df
}

deff_rep_frame <- function() {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 4L,
    design = "replicate",
    type = "brr",
    seed = 1L
  )
  df$y3f <- factor(df$y3)
  df$x <- df$y2 + 5
  df$dom <- df$y2 > -0.5
  df
}

# survey's deff for each level of a factor, in level order
sv_freq_deff <- function(sv_est) {
  d <- survey::deff(sv_est)
  unname(if (is.matrix(d)) diag(d) else d)
}

# ── Taylor oracle ─────────────────────────────────────────────────────────────

test_that("Taylor get_means() deff matches survey deff = 'replace' [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_frame()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  test_invariants(sc)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  whole <- get_means(sc, y1, variance = c("se", "deff"))
  sv_whole <- survey::svymean(~y1, sv, deff = "replace")
  expect_equal(whole$se, as.numeric(survey::SE(sv_whole)), tolerance = 1e-8)
  expect_equal(whole$deff, as.numeric(survey::deff(sv_whole)), tolerance = 1e-8)

  dom <- get_means(
    set_domain_marker(sc, "logical", df$dom),
    y1,
    variance = c("se", "deff")
  )
  sv_dom <- survey::svymean(~y1, subset(sv, dom), deff = "replace")
  expect_equal(dom$se, as.numeric(survey::SE(sv_dom)), tolerance = 1e-8)
  expect_equal(dom$deff, as.numeric(survey::deff(sv_dom)), tolerance = 1e-8)

  grp <- get_means(sc, y1, group = group, variance = c("se", "deff"))
  sv_grp <- survey::svyby(~y1, ~group, sv, survey::svymean, deff = "replace")
  expect_equal(grp$se, unname(sv_grp$se), tolerance = 1e-8)
  expect_equal(grp$deff, unname(sv_grp$DEff.y1), tolerance = 1e-8)
})

test_that("Taylor get_totals() deff matches survey deff = 'replace' [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_frame()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  whole <- get_totals(sc, y1, variance = c("se", "deff"))
  sv_whole <- survey::svytotal(~y1, sv, deff = "replace")
  expect_equal(whole$se, as.numeric(survey::SE(sv_whole)), tolerance = 1e-8)
  expect_equal(whole$deff, as.numeric(survey::deff(sv_whole)), tolerance = 1e-8)

  dom <- get_totals(
    set_domain_marker(sc, "logical", df$dom),
    y1,
    variance = c("se", "deff")
  )
  sv_dom <- survey::svytotal(~y1, subset(sv, dom), deff = "replace")
  expect_equal(dom$se, as.numeric(survey::SE(sv_dom)), tolerance = 1e-8)
  expect_equal(dom$deff, as.numeric(survey::deff(sv_dom)), tolerance = 1e-8)

  grp <- get_totals(sc, y1, group = group, variance = c("se", "deff"))
  sv_grp <- survey::svyby(~y1, ~group, sv, survey::svytotal, deff = "replace")
  expect_equal(grp$se, unname(sv_grp$se), tolerance = 1e-8)
  expect_equal(grp$deff, unname(sv_grp$DEff.y1), tolerance = 1e-8)
})

test_that("Taylor get_ratios() deff matches survey deff = 'replace' [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_frame()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  whole <- get_ratios(sc, y1, x, variance = c("se", "deff"))
  sv_whole <- survey::svyratio(~y1, ~x, sv, deff = "replace")
  expect_equal(whole$se, unname(sqrt(sv_whole$var[1L, 1L])), tolerance = 1e-8)
  expect_equal(
    whole$deff,
    as.numeric(attr(sv_whole, "deff")),
    tolerance = 1e-8
  )

  dom <- get_ratios(
    set_domain_marker(sc, "logical", df$dom),
    y1,
    x,
    variance = c("se", "deff")
  )
  sv_dom <- survey::svyratio(~y1, ~x, subset(sv, dom), deff = "replace")
  expect_equal(dom$se, unname(sqrt(sv_dom$var[1L, 1L])), tolerance = 1e-8)
  expect_equal(dom$deff, as.numeric(attr(sv_dom, "deff")), tolerance = 1e-8)

  grp <- get_ratios(sc, y1, x, group = group, variance = c("se", "deff"))
  for (i in seq_len(nrow(grp))) {
    sv_g <- survey::svyratio(
      ~y1,
      ~x,
      subset(sv, group == grp$group[[i]]),
      deff = "replace"
    )
    expect_equal(grp$se[[i]], sqrt(sv_g$var[1L, 1L]), tolerance = 1e-8)
    expect_equal(
      grp$deff[[i]],
      as.numeric(attr(sv_g, "deff")),
      tolerance = 1e-8
    )
  }
})

test_that("Taylor get_freqs() deff matches survey deff = 'replace' [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_frame()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  whole <- get_freqs(sc, y3f, variance = c("se", "deff"))
  sv_whole <- survey::svymean(~y3f, sv, deff = "replace")
  expect_equal(whole$se, as.numeric(survey::SE(sv_whole)), tolerance = 1e-8)
  expect_equal(whole$deff, sv_freq_deff(sv_whole), tolerance = 1e-8)

  dom <- get_freqs(
    set_domain_marker(sc, "logical", df$dom),
    y3f,
    variance = c("se", "deff")
  )
  sv_dom <- survey::svymean(~y3f, subset(sv, dom), deff = "replace")
  expect_equal(dom$se, as.numeric(survey::SE(sv_dom)), tolerance = 1e-8)
  expect_equal(dom$deff, sv_freq_deff(sv_dom), tolerance = 1e-8)

  grp <- get_freqs(sc, y3f, group = group, variance = c("se", "deff"))
  for (g in unique(grp$group)) {
    sv_g <- survey::svymean(~y3f, subset(sv, group == g), deff = "replace")
    rows <- grp$group == g
    expect_equal(grp$se[rows], as.numeric(survey::SE(sv_g)), tolerance = 1e-8)
    expect_equal(grp$deff[rows], sv_freq_deff(sv_g), tolerance = 1e-8)
  }
})

test_that("Taylor get_effective_n() deff is n over survey's deff [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_frame()
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )

  sv_deff <- as.numeric(survey::deff(survey::svymean(
    ~y1,
    sv,
    deff = "replace"
  )))
  whole <- get_effective_n(sc, y1, method = "deff")
  expect_equal(whole$deff, sv_deff, tolerance = 1e-8)
  expect_equal(whole$n_eff, 400 / sv_deff, tolerance = 1e-8)

  grp <- get_effective_n(sc, y1, method = "deff", group = group)
  sv_grp <- survey::svyby(~y1, ~group, sv, survey::svymean, deff = "replace")
  n_grp <- as.numeric(table(df$group)[grp$group])
  expect_equal(grp$deff, unname(sv_grp$DEff.y1), tolerance = 1e-8)
  expect_equal(grp$n_eff, n_grp / unname(sv_grp$DEff.y1), tolerance = 1e-8)
})

# ── Replicate oracle ──────────────────────────────────────────────────────────

test_that("BRR means, totals and freqs deff match survey [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_rep_frame()
  rc <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "BRR",
    mse = FALSE
  )
  test_invariants(sc)
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = ~wt,
      repweights = as.matrix(df[, rc]),
      type = "BRR",
      data = df,
      mse = FALSE
    )
  )
  sc_dom <- set_domain_marker(sc, "logical", df$dom)
  sv_dom <- subset(sv, dom)

  m <- get_means(sc, y1, variance = c("se", "deff"))
  sv_m <- survey::svymean(~y1, sv, deff = "replace")
  expect_equal(m$se, as.numeric(survey::SE(sv_m)), tolerance = 1e-8)
  expect_equal(m$deff, as.numeric(survey::deff(sv_m)), tolerance = 1e-8)
  m_dom <- get_means(sc_dom, y1, variance = "deff")
  expect_equal(
    m_dom$deff,
    as.numeric(survey::deff(survey::svymean(~y1, sv_dom, deff = "replace"))),
    tolerance = 1e-8
  )
  m_grp <- get_means(sc, y1, group = group, variance = "deff")
  expect_equal(
    m_grp$deff,
    unname(
      survey::svyby(~y1, ~group, sv, survey::svymean, deff = "replace")$DEff.y1
    ),
    tolerance = 1e-8
  )

  tt <- get_totals(sc, y1, variance = c("se", "deff"))
  sv_t <- survey::svytotal(~y1, sv, deff = "replace")
  expect_equal(tt$se, as.numeric(survey::SE(sv_t)), tolerance = 1e-8)
  expect_equal(tt$deff, as.numeric(survey::deff(sv_t)), tolerance = 1e-8)
  t_dom <- get_totals(sc_dom, y1, variance = "deff")
  expect_equal(
    t_dom$deff,
    as.numeric(survey::deff(survey::svytotal(~y1, sv_dom, deff = "replace"))),
    tolerance = 1e-8
  )
  t_grp <- get_totals(sc, y1, group = group, variance = "deff")
  expect_equal(
    t_grp$deff,
    unname(
      survey::svyby(~y1, ~group, sv, survey::svytotal, deff = "replace")$DEff.y1
    ),
    tolerance = 1e-8
  )

  f <- get_freqs(sc, y3f, variance = c("se", "deff"))
  sv_f <- survey::svymean(~y3f, sv, deff = "replace")
  expect_equal(f$se, as.numeric(survey::SE(sv_f)), tolerance = 1e-8)
  expect_equal(f$deff, sv_freq_deff(sv_f), tolerance = 1e-8)
  f_dom <- get_freqs(sc_dom, y3f, variance = "deff")
  expect_equal(
    f_dom$deff,
    sv_freq_deff(survey::svymean(~y3f, sv_dom, deff = "replace")),
    tolerance = 1e-8
  )
  f_grp <- get_freqs(sc, y3f, group = group, variance = "deff")
  for (g in unique(f_grp$group)) {
    sv_g <- survey::svymean(~y3f, subset(sv, group == g), deff = "replace")
    expect_equal(
      f_grp$deff[f_grp$group == g],
      sv_freq_deff(sv_g),
      tolerance = 1e-8
    )
  }

  e <- get_effective_n(sc, y1, method = "deff")
  expect_equal(e$n_eff, 400 / as.numeric(survey::deff(sv_m)), tolerance = 1e-8)
})

test_that("BRR ratio deff is the ratio variance over SRS variance [oracle]", {
  skip_if_not_installed("survey")
  df <- deff_rep_frame()
  rc <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "BRR",
    mse = FALSE
  )
  expect_no_warning(
    sv <- survey::svrepdesign(
      weights = ~wt,
      repweights = as.matrix(df[, rc]),
      type = "BRR",
      data = df,
      mse = FALSE
    )
  )
  # survey 4.5 has no replicate ratio deff for "replace". Build the same
  # quotient from survey's parts: the ratio's replicate variance over the SRS
  # variance of the total of z = y1 - R * x, divided by the x total squared.
  sv_r <- survey::svyratio(~y1, ~x, sv)
  r_hat <- as.numeric(sv_r$ratio)
  sv$variables$z <- df$y1 - r_hat * df$x
  sv_z <- survey::svytotal(~z, sv, deff = "replace")
  v_srs_z <- as.numeric(survey::SE(sv_z)^2 / survey::deff(sv_z))
  x_total <- sum(df$wt * df$x)
  expected <- as.numeric(sv_r$var) / (v_srs_z / x_total^2)

  res <- get_ratios(sc, y1, x, variance = c("se", "deff"))
  expect_equal(res$se, sqrt(as.numeric(sv_r$var)), tolerance = 1e-8)
  expect_equal(res$deff, expected, tolerance = 1e-8)
})

test_that("BRR get_ratios() deff keeps its golden values", {
  # No survey reference (see the file header). Recorded on the #448 commit.
  df <- deff_rep_frame()
  rc <- grep("^repwt_", names(df), value = TRUE)
  sc <- as_survey_replicate(
    df,
    weights = wt,
    repweights = tidyselect::all_of(rc),
    type = "BRR",
    mse = FALSE
  )
  whole <- get_ratios(sc, y1, x, variance = "deff")
  expect_equal(whole$deff, 0.0079302822983662, tolerance = 1e-8)
  dom <- get_ratios(
    set_domain_marker(sc, "logical", df$dom),
    y1,
    x,
    variance = "deff"
  )
  expect_equal(dom$deff, 0.00431109455034662, tolerance = 1e-8)
  grp <- get_ratios(sc, y1, x, group = group, variance = "deff")
  expect_equal(
    grp$deff,
    c(0.00746248443187866, 0.00676155971740238, 0.00758261979602247),
    tolerance = 1e-8
  )
})

# ── Calibrated oracle ─────────────────────────────────────────────────────────

test_that("calibrated deff matches survey on whole, domain, group [oracle]", {
  skip_if_not_installed("survey")
  # The frequencies use `group`, not y3: g2 is "v" exactly when y3 is 1, so a
  # y3 factor is constant inside the group_v subset (see the next block).
  df <- make_calibrated_frame(1L)
  df$groupf <- factor(df$group)
  df$x <- df$y2 + 5
  pair <- make_calibrated_pair(df, "linear")

  for (nm in c("whole", "domain", "group_v")) {
    s <- calibrated_subsets(pair)[[nm]]

    m <- calibrated_result(s, get_means, y1, variance = c("se", "deff"))
    sv_m <- survey::svymean(~y1, s$sv, deff = "replace")
    expect_equal(
      m$se,
      as.numeric(survey::SE(sv_m)),
      tolerance = 1e-8,
      label = nm
    )
    expect_equal(
      m$deff,
      as.numeric(survey::deff(sv_m)),
      tolerance = 1e-8,
      label = nm
    )

    tt <- calibrated_result(s, get_totals, y1, variance = "deff")
    expect_equal(
      tt$deff,
      as.numeric(survey::deff(survey::svytotal(~y1, s$sv, deff = "replace"))),
      tolerance = 1e-8,
      label = nm
    )

    r <- calibrated_result(s, get_ratios, y1, x, variance = "deff")
    sv_r <- survey::svyratio(~y1, ~x, s$sv, deff = "replace")
    expect_equal(
      r$deff,
      as.numeric(attr(sv_r, "deff")),
      tolerance = 1e-8,
      label = nm
    )

    f <- calibrated_result(s, get_freqs, groupf, variance = "deff")
    expect_equal(
      f$deff,
      sv_freq_deff(survey::svymean(~groupf, s$sv, deff = "replace")),
      tolerance = 1e-8,
      label = nm
    )
  }

  e <- get_effective_n(pair$sc, y1, method = "deff")
  sv_deff <- survey::deff(survey::svymean(~y1, pair$sv, deff = "replace"))
  expect_equal(e$n_eff, 400 / unname(sv_deff), tolerance = 1e-8)
})

test_that("calibrated deff is NA for a level constant within its group", {
  # g2 is "v" exactly when y3 is 1, so each y3 level is all 0 or all 1 inside
  # each g2 group. Both variances are 0 and deff is 0 / 0. surveycore's sums
  # give exact zeros on every platform. survey's matrix arithmetic gives
  # rounding noise: NaN and about 4.5e30 on macOS, so it is no oracle here.
  df <- make_calibrated_frame(1L)
  df$y3f <- factor(df$y3)
  sc <- make_calibrated_pair(df, "linear")$sc
  f <- get_freqs(sc, y3f, group = g2, variance = "deff")
  expect_identical(nrow(f), 4L)
  expect_identical(f$deff, rep(NA_real_, 4L))
})

# ── Weights that sum to the sample size ───────────────────────────────────────

test_that("deff on gss_2024, whose weights sum to n, matches survey [oracle]", {
  skip_if_not_installed("survey")
  # wtssps sums to exactly nrow(gss_2024). survey's deff = TRUE is NA there
  # (1 - n/N is 0), and its group values reach 69; deff = "replace" is not.
  g <- gss_2024
  g$age <- as.numeric(unclass(g$age))
  g$deg <- as.numeric(unclass(g$degree))
  expect_equal(sum(g$wtssps), nrow(g))
  sc <- as_survey(g, ids = vpsu, strata = vstrat, weights = wtssps, nest = TRUE)
  sv <- survey::svydesign(
    ids = ~vpsu,
    strata = ~vstrat,
    weights = ~wtssps,
    data = g,
    nest = TRUE
  )

  expect_no_warning(
    whole <- get_means(sc, age, variance = "deff", na.rm = TRUE)
  )
  sv_whole <- survey::svymean(~age, sv, deff = "replace", na.rm = TRUE)
  expect_true(is.finite(whole$deff))
  expect_equal(whole$deff, as.numeric(survey::deff(sv_whole)), tolerance = 1e-8)

  expect_no_warning(
    grp <- get_means(sc, age, group = deg, variance = "deff", na.rm = TRUE)
  )
  sv_grp <- survey::svyby(
    ~age,
    ~deg,
    sv,
    survey::svymean,
    deff = "replace",
    na.rm = TRUE
  )
  expect_true(all(is.finite(grp$deff)))
  expect_equal(grp$deff, unname(sv_grp$DEff.age), tolerance = 1e-8)
})

test_that("deff does not change when the weights are scaled", {
  # With no 1 - n/N factor the SRS variance does not depend on the weight
  # scale, so weights that sum to n give the same deff as population weights.
  df <- deff_frame()
  df$w_n <- df$wt / mean(df$wt)
  df$w_pop <- df$w_n * 1000
  sc_n <- as_survey(df, ids = psu, strata = strata, weights = w_n, nest = TRUE)
  sc_pop <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = w_pop,
    nest = TRUE
  )
  expect_equal(sum(df$w_n), nrow(df))

  for (f in list(get_means, get_totals)) {
    a <- f(sc_n, y1, group = group, variance = "deff")
    b <- f(sc_pop, y1, group = group, variance = "deff")
    expect_true(all(is.finite(a$deff)))
    expect_equal(a$deff, b$deff, tolerance = 1e-10)
  }
  a <- get_freqs(sc_n, y3f, variance = "deff")
  b <- get_freqs(sc_pop, y3f, variance = "deff")
  expect_equal(a$deff, b$deff, tolerance = 1e-10)
  a <- get_ratios(sc_n, y1, x, variance = "deff")
  b <- get_ratios(sc_pop, y1, x, variance = "deff")
  expect_equal(a$deff, b$deff, tolerance = 1e-10)
})

# ── Edge cases ────────────────────────────────────────────────────────────────

test_that("a one-row group has deff NA next to a finite deff", {
  # One row has no sample variance, so the SRS variance is NA, as survey's
  # svyvar() reports. Before #448 the Taylor cell gave se_srs = 0 and deff Inf.
  df <- deff_frame()
  df$g_one <- c("Z", rep("Y", nrow(df) - 1L))
  sc <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  res <- get_means(sc, y1, group = g_one, variance = "deff", min_cell_n = 1L)
  expect_identical(res$deff[res$g_one == "Z"], NA_real_)
  expect_true(is.finite(res$deff[res$g_one == "Y"]))
})

# ── Two-phase ─────────────────────────────────────────────────────────────────

test_that("two-phase full get_means() deff matches survey on pbc [oracle]", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")
  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))
  pbc_ph1$pi2 <- mean(pbc_ph1$in_ph2)

  expect_warning(
    ph1 <- as_survey(pbc_ph1, ids = row_id),
    class = "surveycore_warning_srs_no_weights"
  )
  sc <- as_survey_twophase(
    ph1,
    probs2 = pi2,
    subset = in_ph2,
    method = "full"
  )
  test_invariants(sc)
  sv <- survey::twophase(
    id = list(~row_id, ~row_id),
    probs = list(NULL, ~pi2),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "full"
  )

  res <- get_means(sc, chol, variance = c("se", "deff"))
  sv_est <- survey::svymean(~chol, sv, na.rm = TRUE, deff = "replace")
  expect_equal(res$se, as.numeric(survey::SE(sv_est)), tolerance = 1e-8)
  expect_equal(res$deff, as.numeric(survey::deff(sv_est)), tolerance = 1e-8)
})

test_that("two-phase full deff on a domain, group or NA counts cell rows", {
  skip_if_not_installed("survival")
  skip_if_not_installed("survey")
  # survey's svymean.twophase2() takes n as every phase 2 row, also on a
  # domain, a group or a variable with NA values; surveycore takes the cell's
  # rows, as survey does on a one-phase design. The SE agrees, and survey's
  # deff is surveycore's times n_phase2 / n_cell. Golden values recorded on
  # the #448 commit.
  data("pbc", package = "survival", envir = environment())
  pbc_ph1 <- subset(pbc, !is.na(trt))
  pbc_ph1$in_ph2 <- !is.na(pbc_ph1$chol)
  pbc_ph1$row_id <- seq_len(nrow(pbc_ph1))
  pbc_ph1$pi2 <- mean(pbc_ph1$in_ph2)
  pbc_ph1$dom <- pbc_ph1$age > 50
  n_ph2 <- sum(pbc_ph1$in_ph2)

  expect_warning(
    ph1 <- as_survey(pbc_ph1, ids = row_id),
    class = "surveycore_warning_srs_no_weights"
  )
  sc <- as_survey_twophase(
    ph1,
    probs2 = pi2,
    subset = in_ph2,
    method = "full"
  )
  sv <- survey::twophase(
    id = list(~row_id, ~row_id),
    probs = list(NULL, ~pi2),
    data = pbc_ph1,
    subset = ~in_ph2,
    method = "full"
  )

  dom <- get_means(
    set_domain_marker(sc, "logical", pbc_ph1$dom),
    chol,
    variance = c("se", "deff")
  )
  sv_dom <- survey::svymean(
    ~chol,
    subset(sv, dom),
    na.rm = TRUE,
    deff = "replace"
  )
  expect_equal(dom$se, as.numeric(survey::SE(sv_dom)), tolerance = 1e-8)
  expect_equal(dom$deff, 0.993171992906975, tolerance = 1e-8)
  expect_equal(
    dom$deff * n_ph2 / dom$n,
    as.numeric(survey::deff(sv_dom)),
    tolerance = 1e-8
  )

  grp <- get_means(sc, chol, group = sex, variance = c("se", "deff"))
  expect_identical(as.character(grp$sex), c("m", "f"))
  expect_equal(
    grp$se,
    c(29.8247688227363, 15.1006655490897),
    tolerance = 1e-8
  )
  expect_equal(
    grp$deff,
    c(0.971736626153587, 0.996299777346224),
    tolerance = 1e-8
  )

  na <- get_means(sc, trig, variance = c("se", "deff"))
  sv_na <- survey::svymean(~trig, sv, na.rm = TRUE, deff = "replace")
  expect_equal(na$se, as.numeric(survey::SE(sv_na)), tolerance = 1e-8)
  expect_equal(na$deff, 0.996769891345487, tolerance = 1e-8)
  expect_equal(
    na$deff * n_ph2 / na$n,
    as.numeric(survey::deff(sv_na)),
    tolerance = 1e-8
  )
})

test_that("two-phase approx deff keeps its golden values", {
  # No survey reference (see the file header). Recorded on the #448 commit.
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_strata = 4L,
    design = "twophase",
    seed = 1L
  )
  df$y3f <- factor(df$y3)
  ph1 <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
  d <- as_survey_twophase(ph1, subset = subset, method = "approx")

  expect_equal(
    get_means(d, y1, variance = "deff")$deff,
    1.18857717812728,
    tolerance = 1e-8
  )
  expect_equal(
    get_totals(d, y1, variance = "deff")$deff,
    33.8474528477429,
    tolerance = 1e-8
  )
  expect_equal(
    get_freqs(d, y3f, variance = "deff")$deff,
    c(1.58793983332593, 1.58793983332593),
    tolerance = 1e-8
  )
  expect_equal(
    get_ratios(d, y1, y3, variance = "deff")$deff,
    1.69021755913469,
    tolerance = 1e-8
  )
})

# ── survey_nonprob ────────────────────────────────────────────────────────────

test_that("nonprob SRS-path deff keeps its golden values", {
  # No survey class for a nonprob design. The SRS path takes the same SRS
  # variance as every other design, on the design's weights. Recorded on the
  # #448 commit.
  df <- deff_frame()
  sc <- as_survey_nonprob(df, weights = wt)
  test_invariants(sc)

  expect_equal(
    get_means(sc, y1, variance = "deff")$deff,
    1.11137905123743,
    tolerance = 1e-8
  )
  expect_equal(
    get_means(sc, y1, group = group, variance = "deff")$deff,
    c(1.12265712130348, 1.13207915863932, 1.04615819971298),
    tolerance = 1e-8
  )
  expect_equal(
    get_totals(sc, y1, variance = "deff")$deff,
    3.07119400821921,
    tolerance = 1e-8
  )
  expect_equal(
    get_freqs(sc, y3f, variance = "deff")$deff,
    c(1.07282266805251, 1.07282266805251),
    tolerance = 1e-8
  )
  expect_equal(
    get_ratios(sc, y1, y3, variance = "deff")$deff,
    1.08073372147309,
    tolerance = 1e-8
  )
  expect_equal(
    get_effective_n(sc, y1, method = "deff")$n_eff,
    359.913208328546,
    tolerance = 1e-8
  )
})

test_that("nonprob replicate-path deff keeps its golden values", {
  # Recorded on the #448 commit.
  df <- deff_frame()
  withr::with_seed(7L, {
    m <- matrix(
      df$wt * exp(stats::rnorm(nrow(df) * 20L, sd = 0.1)),
      ncol = 20L
    )
  })
  for (j in seq_len(20L)) {
    df[[paste0("bw", j)]] <- m[, j]
  }
  sc <- as_survey_nonprob(
    df,
    weights = wt,
    repweights = tidyselect::all_of(paste0("bw", 1:20)),
    type = "bootstrap"
  )

  expect_equal(
    get_means(sc, y1, variance = "deff")$deff,
    0.0098637436975084,
    tolerance = 1e-8
  )
  expect_equal(
    get_totals(sc, y1, variance = "deff")$deff,
    0.627928293655409,
    tolerance = 1e-8
  )
  expect_equal(
    get_freqs(sc, y3f, variance = "deff")$deff,
    c(0.0106561895173958, 0.0106561895173975),
    tolerance = 1e-8
  )
})
