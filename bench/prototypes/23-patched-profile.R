# Profiles get_corr(), survey_glm(), get_diffs() and get_anova() with every
# round2-patches.R patch and the C kernels, to show what is left.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/23-patched-profile.R
# Writes bench/results/round2-patched-profile-<case>.txt. On Windows the
# Rprof sampling timer is coarse: the shares are valid, the absolute seconds
# are not (round2-timing-check.csv).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")

fit_tay <- survey_glm(d_tay, y2 ~ y3 + g1 + g2)
fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)
options(round2.rep_method = "c")
undo <- patch_ns(list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  survey_glm = pr_make_survey_glm(),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential,
  .validate_repweights_finite = fast_validate_repweights_finite
))
cases <- list(
  glm_tay = quote(survey_glm(d_tay, y2 ~ y3 + g1 + g2)),
  glm_rep = quote(survey_glm(d_rep, y2 ~ y3 + g1 + g2)),
  diffs_rep = quote(get_diffs(d_rep, y1, treats = g2)),
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep))
)
for (nm in names(cases)) {
  expr <- cases[[nm]]
  for (i in 1:2) eval(expr)
  out <- file.path(tempdir(), "p.prof")
  Rprof(out, interval = 0.002)
  for (i in 1:8) eval(expr)
  Rprof(NULL)
  sp <- summaryRprof(out)$by.total
  drop <- c("\"eval\"", "\"FUN\"", "\"lapply\"", "\"vapply\"", "\"do.call\"")
  sp <- sp[!rownames(sp) %in% drop, 1:2]
  txt <- c(paste("case:", nm), utils::capture.output(print(head(sp, 40))))
  writeLines(txt, file.path("bench/results",
    paste0("round2-patched-profile-", nm, ".txt")))
  cat(txt[1:20], sep = "\n")
}
undo()
