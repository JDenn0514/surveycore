# Round-2 second pass: survey_glm(), get_diffs() and get_anova() with the
# round2-glm2.R ideas added one at a time on top of the previous best
# (every round2-patches.R patch, the C kernels, the one-QR LRT deviance).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/32-glm-pass2.R
# Writes bench/results/round2-glm-pass2.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")

big_df$trt2 <- factor(ifelse(big_df$g1 %in% c("a", "b"), "ctl", "trt"))
d_tay <- sc_taylor_big(big_df)
d_rep <- as_survey_replicate(big_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)
fml <- y2 ~ y3 + g1 + g2
fit_tay <- survey_glm(d_tay, fml)
fit_rep <- survey_glm(d_rep, fml)
cases <- list(
  glm_tay = quote(survey_glm(d_tay, fml)),
  glm_rep = quote(survey_glm(d_rep, fml)),
  diffs2_tay = quote(get_diffs(d_tay, y1, treats = trt2)),
  diffs2_rep = quote(get_diffs(d_rep, y1, treats = trt2)),
  diffs6_tay = quote(get_diffs(d_tay, y1, treats = g2)),
  diffs6_rep = quote(get_diffs(d_rep, y1, treats = g2)),
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep))
)
# ROUND2_CASES=glm_tay,glm_rep runs those cases only and writes
# round2-glm-pass2-<cases>.csv.
sel <- Sys.getenv("ROUND2_CASES")
out_file <- "round2-glm-pass2.csv"
if (nzchar(sel)) {
  sel <- strsplit(sel, ",", fixed = TRUE)[[1L]]
  cases <- cases[sel]
  out_file <- paste0("round2-glm-pass2-", paste(sel, collapse = "-"), ".csv")
}
ref <- lapply(cases, eval)
glm_num <- function(f) c(f@coefficients, as.vector(f@vcov), f@degf)
cmp <- function(nm, got) {
  if (grepl("^glm", nm)) rel_diff(glm_num(got), glm_num(ref[[nm]])) else
    rel_diff(got, ref[[nm]])
}
time_case <- function(nm, idea) {
  got <- eval(cases[[nm]])
  diff <- cmp(nm, got)
  if (!(diff < 1e-8)) stop(nm, " / ", idea, ": max relative difference ", diff)
  b <- mark25(prototype = eval(cases[[nm]]))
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

base_set <- list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  survey_glm = pr_make_survey_glm2(one_qr = FALSE),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential,
  .validate_repweights_finite = fast_validate_repweights_finite
)
cov_set <- list(
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch"),
  .reg_term_test = pr_make_reg_term_test(cov = TRUE, rowids = FALSE)
)
steps <- list(
  "prev-best" = list(),
  "+cov-qr" = cov_set,
  "+one-qr" = list(survey_glm = pr_make_survey_glm2(one_qr = TRUE)),
  "+degf-rank" = list(.degf = pr_degf2,
    .anova_sequential = pr_anova_sequential2),
  "+row-ids" = list(.reg_term_test = pr_make_reg_term_test(TRUE, TRUE))
)
options(round2.rep_method = "c", round2.anova_lm = TRUE,
  round2.rank_method = "c")
set <- base_set
for (st in names(steps)) {
  set[names(steps[[st]])] <- steps[[st]]
  undo <- patch_ns(set)
  for (nm in names(cases)) {
    if (st == "+row-ids" && !grepl("^anova", nm)) next
    res <- rbind(res, time_case(nm, paste0("general:", st)))
  }
  undo()
}
# The replicate pattern: plain-R sums, then the C product sums.
pat <- pr_build_pattern(d_rep)
undo <- patch_ns(set)
options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern")
for (nm in grep("_rep$", names(cases), value = TRUE)) {
  res <- rbind(res, time_case(nm, "pattern:all"))
}
options(round2.psu_method = "c")
for (nm in grep("_rep$", names(cases), value = TRUE)) {
  res <- rbind(res, time_case(nm, "pattern:all+c-prod-sums"))
}
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL,
  round2.anova_lm = NULL)
save_results(res, out_file)
