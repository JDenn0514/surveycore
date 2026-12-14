# Minimal reproductions of each root cause in plans/survey-parity.md.
# Run from the package root: Rscript plans/survey-parity/scripts/repro.R
# Each block prints the surveycore value and its reference side by side. The
# reference is survey, except in the NPQ block, where it is the same weights
# on survey_replicate or survey_taylor (both of which agree with survey).
suppressMessages(pkgload::load_all(".", quiet = TRUE))
suppressMessages(library(survey))
source("tests/testthat/helper-test-data.R")
options(survey.lonely.psu = "remove")
show <- function(label, sc, sv) {
  cat(sprintf(
    "%-34s surveycore %-14s reference %-14s ratio %s\n",
    label,
    format(signif(sc, 8)),
    format(signif(sv, 8)),
    format(signif(sc / sv, 6))
  ))
}

cat("== FPC: fpc with no weights\n")
df <- data.frame(
  y = c(1, 4, 2, 8, 5, 7),
  st = rep(c("a", "b"), each = 3),
  pop = 60L,
  popst = rep(c(30L, 90L), each = 3)
)
d1 <- as_survey(df, fpc = pop)
s1 <- svydesign(ids = ~1, fpc = ~pop, data = df)
show(
  "SRS total",
  get_totals(d1, y, min_cell_n = 0L)$total,
  coef(svytotal(~y, s1))
)
d2 <- suppressWarnings(as_survey(df, strata = st, fpc = popst))
s2 <- svydesign(ids = ~1, strata = ~st, fpc = ~popst, data = df)
show(
  "stratified mean",
  get_means(d2, y, min_cell_n = 0L)$mean,
  coef(svymean(~y, s2))
)
show(
  "stratified total",
  get_totals(d2, y, min_cell_n = 0L)$total,
  coef(svytotal(~y, s2))
)

cat("== DEFF: design effect definition\n")
df <- make_survey_data(n = 400L, n_psu = 40L, n_strata = 4L, seed = 1L)
d <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
s <- svydesign(
  ids = ~psu,
  strata = ~strata,
  weights = ~wt,
  data = df,
  nest = TRUE
)
sc_deff <- get_means(d, y1, variance = "deff")$deff
show("deff vs deff = TRUE", sc_deff, deff(svymean(~y1, s, deff = TRUE)))
show(
  "deff vs deff = 'replace'",
  sc_deff,
  deff(svymean(~y1, s, deff = "replace"))
)
w <- df$wt
srs_unw <- stats::var(df$y1) / nrow(df)
show("SE^2 / (unweighted s^2 / n)", SE(svymean(~y1, s))^2 / srs_unw, sc_deff)

cat("== CALVAR: get_variance() SE on a calibrated design\n")
s0 <- svydesign(
  ids = ~psu,
  strata = ~strata,
  weights = ~wt,
  data = df,
  nest = TRUE
)
pop <- c("(Intercept)" = sum(df$wt) * 1.05, y2 = sum(df$wt * df$y2) * 1.08)
sc_cal <- calibrate(s0, ~y2, pop)
df$cal_wt <- weights(sc_cal)
cd <- as_caldata(df$wt, df$cal_wt / df$wt, stats::model.matrix(~y2, df))
dc <- as_survey(
  df,
  ids = psu,
  strata = strata,
  weights = cal_wt,
  nest = TRUE,
  calibration = list(cd)
)
v_sc <- get_variance(dc, y1, variance = "se")
v_sv <- svyvar(~y1, sc_cal)
show("variance estimate", v_sc$variance, coef(v_sv))
show("variance SE", v_sc$se, SE(v_sv))
m_sc <- get_means(dc, y1, variance = "se")
show("mean SE (agrees)", m_sc$se, SE(svymean(~y1, sc_cal)))

cat("== CORRCI: get_corr() Pearson CI\n")
set.seed(3)
df$x <- df$y1 + stats::rnorm(nrow(df), sd = 6)
d <- as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
r <- get_corr(d, c(y1, x), variance = c("se", "ci"))
vv <- svyvar(
  ~ y1 + x,
  s <- svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
)
cf <- coef(vv)
st <- structure(
  c(v11 = cf[[1]], v12 = cf[[2]], v22 = cf[[4]]),
  var = attr(vv, "var")[c(1, 2, 4), c(1, 2, 4)],
  class = "svystat"
)
dimnames(attr(st, "var")) <- list(names(st), names(st))
zr <- svycontrast(
  st,
  quote(
    0.5 *
      log(
        (1 + v12 / sqrt(v11 * v22)) /
          (1 - v12 / sqrt(v11 * v22))
      )
  )
)
z <- as.numeric(coef(zr))
zse <- as.numeric(SE(zr))
show("r", r$r, tanh(z))
show("ci_low (Fisher z, se/(1-r^2))", r$ci_low, tanh(z - 1.959964 * zse))
show("ci_high", r$ci_high, tanh(z + 1.959964 * zse))
show("SE of atanh(r) used vs needed", r$se, zse)

cat("== NPQ: get_quantiles() on survey_nonprob\n")
df <- make_survey_data(
  n = 400L,
  n_psu = 40L,
  n_strata = 4L,
  design = "replicate",
  type = "jk1",
  seed = 1L
)
rc <- grep("^repwt_", names(df), value = TRUE)
np <- suppressWarnings(as_survey_nonprob(
  df,
  weights = wt,
  repweights = tidyselect::all_of(rc),
  type = "JK1"
))
rp <- as_survey_replicate(
  df,
  weights = wt,
  repweights = tidyselect::all_of(rc),
  type = "JK1"
)
q_np <- get_quantiles(np, y1, variance = c("se", "ci"))
q_rp <- get_quantiles(rp, y1, variance = c("se", "ci"))
for (i in 1:3) {
  show(paste("JK1 se", q_np$quantile[i]), q_np$se[i], q_rp$se[i])
}
show("JK1 ci_high p50", q_np$ci_high[2], q_rp$ci_high[2])
np0 <- suppressWarnings(as_survey_nonprob(df, weights = wt))
tw <- as_survey(df, weights = wt)
show(
  "SRS se p50 (nonprob / taylor)",
  suppressWarnings(get_quantiles(np0, y1, probs = 0.5, variance = "se"))$se,
  get_quantiles(tw, y1, probs = 0.5, variance = "se")$se
)
