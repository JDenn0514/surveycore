# Round-2 prototype: get_anova() with the LRT deviance refits of the gaussian
# identity family from one weighted least-squares QR (option
# round2.anova_lm in pr_glm_fit_weighted()), on top of every
# round2-patches.R patch; the replicate case also with the replicate
# pattern (round2-pattern.R).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/28-anova-lm.R
# Writes bench/results/round2-anova-lm.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")

fit_tay <- survey_glm(d_tay, y2 ~ y3 + g1 + g2)
fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)
ref <- list(anova_tay = get_anova(fit_tay), anova_rep = get_anova(fit_rep),
  anova_tay_wald = get_anova(fit_tay, method = "Wald"),
  anova_rep_wald = get_anova(fit_rep, method = "Wald"))
cases <- list(
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep)),
  anova_tay_wald = quote(get_anova(fit_tay, method = "Wald")),
  anova_rep_wald = quote(get_anova(fit_rep, method = "Wald"))
)
all_set <- list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  survey_glm = pr_make_survey_glm(),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential,
  .validate_repweights_finite = fast_validate_repweights_finite
)
time_case <- function(nm, idea) {
  got <- eval(cases[[nm]])
  diff <- rel_diff(got, ref[[nm]])
  if (!(diff < 1e-8)) stop(nm, " / ", idea, ": max relative difference ", diff)
  b <- mark25(prototype = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  b
}
res <- NULL
for (nm in names(cases)) {
  b <- mark25(package = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  res <- rbind(res, b)
}
undo <- patch_ns(all_set)
options(round2.rep_method = "c")
for (nm in names(cases)) res <- rbind(res, time_case(nm, "all+c"))
options(round2.anova_lm = TRUE)
for (nm in names(cases)) res <- rbind(res, time_case(nm, "all+c+lm"))
options(round2.pattern = pr_build_pattern(d_rep), round2.rep_method = "pattern")
for (nm in c("anova_rep", "anova_rep_wald")) {
  res <- rbind(res, time_case(nm, "all+lm+pattern"))
}
undo()
options(round2.anova_lm = NULL, round2.pattern = NULL,
  round2.rep_method = NULL)
save_results(res, "round2-anova-lm.csv")
