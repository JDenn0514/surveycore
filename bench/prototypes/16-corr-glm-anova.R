# Round-2 prototype: helper patches for get_corr(), survey_glm(), get_diffs()
# and get_anova() (round2-patches.R), swapped into the loaded namespace.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/16-corr-glm-anova.R
# Writes bench/results/round2-corr-glm-anova.csv.
#
# Ideas, applied cumulatively in this order per function:
#   degf       .degf() without a data-frame subset of every column
#   psu        Taylor variance on PSU totals (corr pair, GLM score matrix)
#   vec        replicate corr: all replicates in one crossprod()
#   fitcols    survey_glm() fits on the formula's columns only
#   wls        gaussian replicate GLM: all replicates' normal equations from
#              one product
#   memo       get_anova(): each deviance refit once per call
#   c          the C kernels (cols_crossprod, finite pre-check)
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")

fit_tay <- survey_glm(d_tay, y2 ~ y3 + g1 + g2)
fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)
ref <- list(
  corr_tay = get_corr(d_tay, c(y1, y2, y3)),
  corr_tay_g4 = get_corr(d_tay, c(y1, y2, y3), group = g1),
  corr_rep = get_corr(d_rep, c(y1, y2, y3)),
  glm_tay = fit_tay,
  glm_rep = fit_rep,
  diffs_tay = get_diffs(d_tay, y1, treats = g2),
  diffs_rep = get_diffs(d_rep, y1, treats = g2),
  anova_tay = get_anova(fit_tay),
  anova_rep = get_anova(fit_rep)
)
glm_num <- function(f) c(f@coefficients, as.vector(f@vcov), f@degf)

sets <- list(
  degf = list(.degf = pr_degf),
  psu = list(
    .degf = pr_degf,
    .vcov_pair_taylor = pr_vcov_pair_taylor,
    .taylor_var_score_matrix = pr_taylor_var_score_matrix
  ),
  all = list(
    .degf = pr_degf,
    .vcov_pair_taylor = pr_vcov_pair_taylor,
    .taylor_var_score_matrix = pr_taylor_var_score_matrix,
    .vcov_pair_replicate = pr_vcov_pair_replicate,
    survey_glm = pr_make_survey_glm(),
    .glm_replicate_vcov = pr_glm_replicate_vcov,
    .glm_fit_weighted = pr_glm_fit_weighted,
    .anova_sequential = pr_anova_sequential
  )
)

cases <- list(
  corr_tay = quote(get_corr(d_tay, c(y1, y2, y3))),
  corr_tay_g4 = quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
  corr_rep = quote(get_corr(d_rep, c(y1, y2, y3))),
  glm_tay = quote(survey_glm(d_tay, y2 ~ y3 + g1 + g2)),
  glm_rep = quote(survey_glm(d_rep, y2 ~ y3 + g1 + g2)),
  diffs_tay = quote(get_diffs(d_tay, y1, treats = g2)),
  diffs_rep = quote(get_diffs(d_rep, y1, treats = g2)),
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep))
)

time_case <- function(nm, idea) {
  expr <- cases[[nm]]
  got <- eval(expr)
  r <- ref[[nm]]
  diff <- if (grepl("^glm", nm)) {
    rel_diff(glm_num(got), glm_num(r))
  } else {
    rel_diff(got, r)
  }
  if (!(diff < 1e-8)) stop(nm, " / ", idea, ": max relative difference ", diff)
  b <- mark25(prototype = eval(expr))
  b$case <- nm
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  b
}

res <- NULL
for (nm in names(cases)) {
  b <- mark25(package = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}
for (idea in names(sets)) {
  undo <- patch_ns(sets[[idea]])
  for (nm in names(cases)) res <- rbind(res, time_case(nm, idea))
  undo()
}
if (exists("kernel_dll") && file.exists(kernel_dll)) {
  options(round2.rep_method = "c")
  undo <- patch_ns(c(sets$all, list(
    .validate_repweights_finite = fast_validate_repweights_finite
  )))
  for (nm in grep("_rep", names(cases), value = TRUE)) {
    res <- rbind(res, time_case(nm, "all+c"))
  }
  undo()
  options(round2.rep_method = "plain")
}
save_results(res, "round2-corr-glm-anova.csv")
