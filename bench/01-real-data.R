# Times the exported functions on gss_2024 and nhanes_2017 against the
# matching survey call, and checks that the two give the same numbers.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/01-real-data.R
source("bench/setup.R")

res <- list()
add <- function(x) assign("res", c(res, list(x)), envir = globalenv())

# --- Agreement check ---------------------------------------------------------
# A benchmark is only worth reading if both calls compute the same thing.
agree <- list()
chk <- function(label, sc_est, sv_est, sc_se, sv_se) {
  row <- data.frame(
    case = label,
    max_est_diff = max(abs(sc_est - sv_est)),
    max_se_diff = max(abs(sc_se - sv_se))
  )
  assign("agree", c(agree, list(row)), envir = globalenv())
}

d_gss <- sc_taylor_gss()
s_gss <- sv_taylor_gss()
d_nh <- sc_taylor_nh()
s_nh <- sv_taylor_nh()

gss_rep_df <- add_repweights(s_gss, gss, n_rep = 80L)
nh_rep_df <- add_repweights(s_nh, nh, n_rep = 80L)
r_gss <- sc_rep(gss_rep_df, wtssps)
rs_gss <- sv_rep(gss_rep_df, "wtssps")
r_nh <- sc_rep(nh_rep_df, wtint2yr)
rs_nh <- sv_rep(nh_rep_df, "wtint2yr")

m <- get_means(d_nh, bpxsy1, variance = "se")
s <- svymean(~bpxsy1, s_nh, na.rm = TRUE)
chk("means nhanes taylor", m$mean, coef(s), m$se, SE(s))
m <- get_means(r_nh, bpxsy1, variance = "se")
s <- svymean(~bpxsy1, rs_nh, na.rm = TRUE)
chk("means nhanes replicate", m$mean, coef(s), m$se, SE(s))
m <- get_means(d_nh, bpxsy1, group = race_f, variance = "se")
s <- svyby(~bpxsy1, ~race_f, s_nh, svymean, na.rm = TRUE)
chk("means by race nhanes", m$mean, coef(s), m$se, SE(s))
m <- get_totals(d_nh, bpxsy1, variance = "se")
s <- svytotal(~bpxsy1, s_nh, na.rm = TRUE)
chk("totals nhanes", m$total, coef(s), m$se, SE(s))
m <- get_ratios(d_nh, bpxsy1, bpxdi1, variance = "se")
s <- svyratio(~bpxsy1, ~bpxdi1, subset(s_nh, !is.na(bpxsy1) & !is.na(bpxdi1)))
chk("ratios nhanes", m$ratio, coef(s), m$se, SE(s))
print(do.call(rbind, agree), digits = 3, row.names = FALSE)

# --- Constructors ----------------------------------------------------------
add(pair(
  "as_survey",
  "gss taylor",
  nrow(gss),
  sc_taylor_gss(),
  sv_taylor_gss()
))
add(pair(
  "as_survey",
  "nhanes taylor",
  nrow(nh),
  sc_taylor_nh(),
  sv_taylor_nh()
))
add(pair(
  "as_survey_replicate",
  "gss 80 reps",
  nrow(gss),
  sc_rep(gss_rep_df, wtssps),
  sv_rep(gss_rep_df, "wtssps")
))
add(pair(
  "as_survey_replicate",
  "nhanes 80 reps",
  nrow(nh),
  sc_rep(nh_rep_df, wtint2yr),
  sv_rep(nh_rep_df, "wtint2yr")
))

# Two-phase: phase 2 is a stratified half-sample by gender.
set.seed(3)
nh$psu_u <- nh$sdmvstra * 10 + nh$sdmvpsu
nh$in2 <- runif(nrow(nh)) < ifelse(nh$riagendr == 1, 0.5, 0.3)
nh$p1 <- 1 / nh$wtint2yr
ph1 <- as_survey(nh, ids = psu_u, probs = p1, strata = sdmvstra)
add(pair(
  "as_survey_twophase",
  "nhanes",
  nrow(nh),
  as_survey_twophase(ph1, strata2 = riagendr, subset = in2),
  twophase(
    id = list(~psu_u, ~1),
    strata = list(~sdmvstra, ~riagendr),
    probs = list(~p1, NULL),
    subset = ~in2,
    data = nh
  )
))
tp_sc <- as_survey_twophase(ph1, strata2 = riagendr, subset = in2)
tp_sv <- twophase(
  id = list(~psu_u, ~1),
  strata = list(~sdmvstra, ~riagendr),
  probs = list(~p1, NULL),
  subset = ~in2,
  data = nh
)

# --- Analysis: Taylor ------------------------------------------------------
add(pair(
  "get_means",
  "nhanes 1 var",
  nrow(nh),
  get_means(d_nh, bpxsy1),
  svymean(~bpxsy1, s_nh, na.rm = TRUE)
))
add(pair(
  "get_means",
  "gss 1 var",
  nrow(gss),
  get_means(d_gss, age),
  svymean(~age, s_gss, na.rm = TRUE)
))
add(pair(
  "get_means",
  "nhanes by race (6)",
  nrow(nh),
  get_means(d_nh, bpxsy1, group = race_f),
  svyby(~bpxsy1, ~race_f, s_nh, svymean, na.rm = TRUE)
))
add(pair(
  "get_means",
  "nhanes by race x gender (12)",
  nrow(nh),
  get_means(d_nh, bpxsy1, group = c(race_f, gender_f)),
  svyby(~bpxsy1, ~ race_f + gender_f, s_nh, svymean, na.rm = TRUE)
))
add(pair(
  "get_totals",
  "nhanes 1 var",
  nrow(nh),
  get_totals(d_nh, bpxsy1),
  svytotal(~bpxsy1, s_nh, na.rm = TRUE)
))
add(pair(
  "get_freqs",
  "nhanes race (6 levels)",
  nrow(nh),
  get_freqs(d_nh, race_f),
  svymean(~race_f, s_nh)
))
add(pair(
  "get_freqs",
  "gss partyid (8 levels)",
  nrow(gss),
  get_freqs(d_gss, partyid_f),
  svymean(~partyid_f, s_gss, na.rm = TRUE)
))
add(pair(
  "get_freqs",
  "nhanes race by gender",
  nrow(nh),
  get_freqs(d_nh, race_f, group = gender_f),
  svyby(~race_f, ~gender_f, s_nh, svymean)
))
add(pair(
  "get_quantiles",
  "nhanes 3 probs",
  nrow(nh),
  get_quantiles(d_nh, bpxsy1),
  svyquantile(~bpxsy1, s_nh, c(0.25, 0.5, 0.75), na.rm = TRUE)
))
add(pair(
  "get_ratios",
  "nhanes",
  nrow(nh),
  get_ratios(d_nh, bpxsy1, bpxdi1),
  svyratio(~bpxsy1, ~bpxdi1, s_nh, na.rm = TRUE)
))
add(pair(
  "get_corr",
  "nhanes 3 vars",
  nrow(nh),
  get_corr(d_nh, c(bpxsy1, bpxdi1, bpxpls)),
  svyvar(~ bpxsy1 + bpxdi1 + bpxpls, s_nh, na.rm = TRUE)
))
add(pair(
  "get_diffs",
  "nhanes bpxsy1 by gender",
  nrow(nh),
  get_diffs(d_nh, bpxsy1, treats = gender_f),
  svyttest(bpxsy1 ~ gender_f, s_nh)
))
add(pair(
  "get_diffs",
  "nhanes bpxsy1 by race (6)",
  nrow(nh),
  get_diffs(d_nh, bpxsy1, treats = race_f),
  svyglm(bpxsy1 ~ race_f, s_nh)
))

nh_cc <- nh[
  stats::complete.cases(nh[, c("bpxsy1", "ridageyr", "race_f", "gender_f")]),
]
d_cc <- as_survey(
  nh_cc,
  ids = sdmvpsu,
  weights = wtint2yr,
  strata = sdmvstra,
  nest = TRUE
)
s_cc <- svydesign(
  ids = ~sdmvpsu,
  weights = ~wtint2yr,
  strata = ~sdmvstra,
  nest = TRUE,
  data = nh_cc
)
add(pair(
  "survey_glm",
  "gaussian 3 terms",
  nrow(nh_cc),
  survey_glm(d_cc, bpxsy1 ~ ridageyr + race_f + gender_f),
  svyglm(bpxsy1 ~ ridageyr + race_f + gender_f, s_cc)
))
nh_cc$hi_bp <- as.integer(nh_cc$bpxsy1 > 130)
d_cc <- as_survey(
  nh_cc,
  ids = sdmvpsu,
  weights = wtint2yr,
  strata = sdmvstra,
  nest = TRUE
)
s_cc <- svydesign(
  ids = ~sdmvpsu,
  weights = ~wtint2yr,
  strata = ~sdmvstra,
  nest = TRUE,
  data = nh_cc
)
add(pair(
  "survey_glm",
  "quasibinomial 3 terms",
  nrow(nh_cc),
  survey_glm(
    d_cc,
    hi_bp ~ ridageyr + race_f + gender_f,
    family = quasibinomial()
  ),
  svyglm(hi_bp ~ ridageyr + race_f + gender_f, s_cc, family = quasibinomial())
))
fit_sc <- survey_glm(d_cc, bpxsy1 ~ ridageyr + race_f + gender_f)
fit_sv <- svyglm(bpxsy1 ~ ridageyr + race_f + gender_f, s_cc)
add(pair(
  "get_anova",
  "LRT on fit (3 terms)",
  nrow(nh_cc),
  get_anova(fit_sc),
  anova(fit_sv)
))
add(pair(
  "get_anova",
  "Wald on fit (3 terms)",
  nrow(nh_cc),
  get_anova(fit_sc, method = "Wald"),
  anova(fit_sv, method = "Wald")
))

# --- Analysis: replicate ---------------------------------------------------
add(pair(
  "get_means",
  "nhanes 80 reps",
  nrow(nh),
  get_means(r_nh, bpxsy1),
  svymean(~bpxsy1, rs_nh, na.rm = TRUE)
))
add(pair(
  "get_means",
  "nhanes 80 reps by race",
  nrow(nh),
  get_means(r_nh, bpxsy1, group = race_f),
  svyby(~bpxsy1, ~race_f, rs_nh, svymean, na.rm = TRUE)
))
add(pair(
  "get_freqs",
  "nhanes 80 reps race",
  nrow(nh),
  get_freqs(r_nh, race_f),
  svymean(~race_f, rs_nh)
))
add(pair(
  "get_quantiles",
  "nhanes 80 reps",
  nrow(nh),
  get_quantiles(r_nh, bpxsy1),
  svyquantile(~bpxsy1, rs_nh, c(0.25, 0.5, 0.75), na.rm = TRUE)
))
add(pair(
  "survey_glm",
  "gaussian 80 reps",
  nrow(nh),
  survey_glm(r_nh, bpxsy1 ~ ridageyr + race_f + gender_f),
  svyglm(bpxsy1 ~ ridageyr + race_f + gender_f, rs_nh)
))

# --- Two-phase ---------------------------------------------------------------
add(pair(
  "get_means",
  "nhanes two-phase",
  nrow(nh),
  get_means(tp_sc, bpxsy1),
  svymean(~bpxsy1, tp_sv, na.rm = TRUE)
))

# --- Collections -------------------------------------------------------------
d_nh2 <- sc_taylor_nh()
add(pair(
  "as_survey_collection",
  "2 nhanes members",
  2L * nrow(nh),
  as_survey_collection(a = d_nh, b = d_nh2),
  list(a = s_nh, b = s_nh)
))
coll <- as_survey_collection(a = d_nh, b = d_nh2)
add(pair(
  "get_means",
  "collection of 2",
  2L * nrow(nh),
  get_means(coll, bpxsy1),
  lapply(list(s_nh, s_nh), function(s) svymean(~bpxsy1, s, na.rm = TRUE))
))
add(pair(
  "get_freqs",
  "collection of 2",
  2L * nrow(nh),
  get_freqs(coll, race_f),
  lapply(list(s_nh, s_nh), function(s) svymean(~race_f, s))
))

res <- do.call(rbind, res)
write_results(res, "real-data.csv")
write_results(do.call(rbind, agree), "real-data-agreement.csv")
cat("\nDone.\n")
print(res, digits = 3, row.names = FALSE)
