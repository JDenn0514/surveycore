# get_anova() LRT on a replicate design: each dropped term refits
# survey_glm(), and the refit computes a replicate variance that the LRT
# does not read.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/06-anova-replicate.R
source("bench/setup.R")

nh_cc <- nh[
  stats::complete.cases(nh[, c("bpxsy1", "ridageyr", "race_f", "gender_f")]),
]
s_cc <- svydesign(
  ids = ~sdmvpsu,
  weights = ~wtint2yr,
  strata = ~sdmvstra,
  nest = TRUE,
  data = nh_cc
)
rep_df <- add_repweights(s_cc, nh_cc, n_rep = 80L)
r_cc <- sc_rep(rep_df, wtint2yr)
rs_cc <- sv_rep(rep_df, "wtint2yr")
fit_sc <- survey_glm(r_cc, bpxsy1 ~ ridageyr + race_f + gender_f)
fit_sv <- svyglm(bpxsy1 ~ ridageyr + race_f + gender_f, design = rs_cc)

res <- list(
  pair(
    "survey_glm",
    "80 reps, complete cases",
    nrow(nh_cc),
    survey_glm(r_cc, bpxsy1 ~ ridageyr + race_f + gender_f),
    svyglm(bpxsy1 ~ ridageyr + race_f + gender_f, design = rs_cc),
    max_iter = 5L
  ),
  pair(
    "get_anova",
    "LRT 80 reps (3 terms)",
    nrow(nh_cc),
    get_anova(fit_sc),
    anova(fit_sv),
    max_iter = 5L
  ),
  pair(
    "get_anova",
    "Wald 80 reps (3 terms)",
    nrow(nh_cc),
    get_anova(fit_sc, method = "Wald"),
    anova(fit_sv, method = "Wald"),
    max_iter = 5L
  )
)
write_results(do.call(rbind, res), "anova-replicate.csv")
cat("Done.\n")
