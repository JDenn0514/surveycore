# Round-2 second pass: profiles of get_corr(), survey_glm(), get_diffs() and
# get_anova() with every round2-patches.R patch, the C kernels (option
# round2.rep_method = "c") and, for replicate cases, the replicate pattern.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/29-profile-pass2.R
# Writes bench/results/round2-pass2-profile-<case>.txt and
# bench/results/round2-pass2-diffs.csv (package times of the 2-group diffs).
# Rprof shares are valid; its seconds are not (round2-timing-check.csv).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")

# A 2-level treatment for get_diffs().
big_df$trt2 <- factor(ifelse(big_df$g1 %in% c("a", "b"), "ctl", "trt"))
d_tay <- sc_taylor_big(big_df)
d_rep <- as_survey_replicate(big_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)
pat <- pr_build_pattern(d_rep)

base <- mark25(
  diffs2_tay = get_diffs(d_tay, y1, treats = trt2),
  diffs2_rep = get_diffs(d_rep, y1, treats = trt2)
)
base$case <- base$label
base$idea <- "package"
base$max_rel_diff <- 0
print(base, digits = 4, row.names = FALSE)
save_results(base, "round2-pass2-diffs.csv")

fit_tay <- survey_glm(d_tay, y2 ~ y3 + g1 + g2)
fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)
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
options(round2.rep_method = "c", round2.anova_lm = TRUE)
cases <- list(
  corr_tay = quote(get_corr(d_tay, c(y1, y2, y3))),
  corr_tay_g4 = quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
  corr_rep_c = quote(get_corr(d_rep, c(y1, y2, y3))),
  glm_tay = quote(survey_glm(d_tay, y2 ~ y3 + g1 + g2)),
  diffs2_tay = quote(get_diffs(d_tay, y1, treats = trt2)),
  diffs6_tay = quote(get_diffs(d_tay, y1, treats = g2)),
  diffs6_rep_c = quote(get_diffs(d_rep, y1, treats = g2)),
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep_c = quote(get_anova(fit_rep))
)
prof <- function(nm, expr) {
  for (i in 1:2) eval(expr)
  out <- file.path(tempdir(), "p.prof")
  Rprof(out, interval = 0.002)
  for (i in 1:10) eval(expr)
  Rprof(NULL)
  sp <- summaryRprof(out)$by.total
  drop <- c("\"eval\"", "\"FUN\"", "\"lapply\"", "\"vapply\"", "\"do.call\"",
    "\"tryCatch\"", "\"tryCatchList\"", "\"tryCatchOne\"", "\"doTryCatch\"")
  sp <- sp[!rownames(sp) %in% drop, 1:2]
  txt <- c(paste("case:", nm), utils::capture.output(print(head(sp, 60))))
  writeLines(txt, file.path("bench/results",
    paste0("round2-pass2-profile-", nm, ".txt")))
  cat(txt[1:25], sep = "\n")
}
for (nm in names(cases)) prof(nm, cases[[nm]])
options(round2.pattern = pat, round2.rep_method = "pattern")
prof("corr_rep_pattern", quote(get_corr(d_rep, c(y1, y2, y3))))
prof("diffs6_rep_pattern", quote(get_diffs(d_rep, y1, treats = g2)))
prof("glm_rep_pattern", quote(survey_glm(d_rep, y2 ~ y3 + g1 + g2)))
prof("anova_rep_pattern", quote(get_anova(fit_rep)))
undo()
