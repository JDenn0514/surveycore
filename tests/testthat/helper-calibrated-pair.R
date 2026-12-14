# Paired calibrated designs for the issue #449 oracle blocks in
# test-analysis-variance.R, test-analysis-covariance.R and
# test-analysis-corr.R.
#
# Both sides start from one frame. survey calibrates the design itself.
# surveycore gets the weights that survey produced and the same calibration
# model matrix through as_caldata(), so each side computes its own SE.

make_calibrated_frame <- function(seed = 1L) {
  df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = seed)
  df$g2 <- ifelse(df$y3 == 1L, "v", "u")
  df$dom <- df$y2 > -0.5
  df
}

# kind: "linear" (calibrate() on ~y2), "poststrat" (postStratify() on
# ~group) or "raking" (calibrate(calfun = "raking") on ~group + g2).
# Returns list(sc = survey_taylor, sv = survey.design2).
make_calibrated_pair <- function(df, kind) {
  s0 <- survey::svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  tot <- tapply(df$wt, df$group, sum) * c(1.1, 0.95, 1.02)
  if (kind == "linear") {
    fml <- ~y2
    pop <- c(
      "(Intercept)" = sum(df$wt) * 1.05,
      y2 = sum(df$wt * df$y2) * 1.08
    )
    sv <- survey::calibrate(s0, fml, pop)
  } else if (kind == "poststrat") {
    fml <- ~ group - 1
    pop <- data.frame(group = names(tot), Freq = unname(tot))
    sv <- survey::postStratify(s0, ~group, pop)
  } else {
    fml <- ~ group + g2
    t2 <- tapply(df$wt, df$g2, sum)
    t2 <- t2 / sum(t2) * sum(tot) * c(1.03, 0.97)
    pop <- c(
      "(Intercept)" = sum(tot),
      groupB = tot[["B"]],
      groupC = tot[["C"]],
      g2v = t2[["v"]]
    )
    sv <- survey::calibrate(s0, fml, pop, calfun = "raking")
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
  list(sc = sc, sv = sv)
}

# The three subsets each #449 block compares: the whole sample, the domain
# `dom`, and one group of `g2`. Returns list(sc, sv, row) per subset, where
# `row` picks the surveycore result row.
calibrated_subsets <- function(pair) {
  dom_sc <- set_domain_marker(pair$sc, "logical", pair$sc@data$dom)
  list(
    whole = list(sc = pair$sc, sv = pair$sv, group = FALSE),
    domain = list(sc = dom_sc, sv = subset(pair$sv, dom), group = FALSE),
    group_v = list(sc = pair$sc, sv = subset(pair$sv, g2 == "v"), group = TRUE)
  )
}

# Run analysis function `f` on one calibrated_subsets() element and return
# the first result row for that subset. `...` carries `x` and the other
# arguments.
calibrated_result <- function(s, f, ...) {
  if (s$group) {
    r <- f(s$sc, ..., group = g2)
    return(r[r$g2 == "v", ])
  }
  f(s$sc, ...)
}
