# Round-2 prototype: replicate-pattern compression (round2-pattern.R) for
# every replicate function, plus its build-time cost.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/25-rep-pattern.R
# Writes bench/results/round2-rep-pattern.csv.
#
# The pattern stands in for codes stored on the design: it is built once
# before the timing and passed through the option round2.pattern. The
# per-call finite check of the replicate weights stays (the C pre-check of
# round2-setup.R), so no check is dropped.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")

build_rep <- function() {
  as_survey_replicate(big_df, weights = wt, repweights = starts_with("rep_"),
    type = "bootstrap", mse = TRUE)
}
pat <- pr_build_pattern(d_rep)
stopifnot(!is.null(pat))
cat("patterns:", pat$Q, "\n")
build <- mark25(
  as_survey_replicate = build_rep(),
  pattern_only = pr_build_pattern(d_rep),
  as_survey_replicate_plus_pattern = {
    d <- build_rep()
    pr_build_pattern(d)
  }
)
build$case <- "build"
build$idea <- build$label
build$max_rel_diff <- NA_real_
print(build, digits = 4, row.names = FALSE)

fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)
ref_glm <- fit_rep
ref_anova <- get_anova(fit_rep)
ref_corr <- get_corr(d_rep, c(y1, y2, y3))
ref_diffs <- get_diffs(d_rep, y1, treats = g2)

options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern")
undo <- patch_ns(list(
  .validate_repweights_finite = fast_validate_repweights_finite,
  .degf = pr_degf,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  survey_glm = pr_make_survey_glm(),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential
))
idea <- "engine+pattern"
res <- rbind(
  build,
  check_and_time("means_rep", idea, get_means(d_rep, y1),
    pr_get_means(d_rep, y1)),
  check_and_time("means_rep_g24", idea,
    get_means(d_rep, y1, group = c(g1, g2)),
    pr_get_means(d_rep, y1, group = c(g1, g2))),
  check_and_time("freqs_rep", idea, get_freqs(d_rep, cat5),
    pr_get_freqs(d_rep, cat5)),
  check_and_time("freqs_rep_g4", idea, get_freqs(d_rep, cat5, group = g1),
    pr_get_freqs(d_rep, cat5, group = g1)),
  check_and_time("totals_rep_g24", idea,
    get_totals(d_rep, y1, group = c(g1, g2)),
    pr_get_totals(d_rep, y1, group = c(g1, g2))),
  check_and_time("ratios_rep_g24", idea,
    get_ratios(d_rep, y1, y2, group = c(g1, g2)),
    pr_get_ratios(d_rep, y1, y2, group = c(g1, g2))),
  check_and_time("quantiles_rep", idea, get_quantiles(d_rep, y1),
    pr_get_quantiles(d_rep, y1)),
  check_and_time("quantiles_rep_g4", idea,
    get_quantiles(d_rep, y1, group = g1),
    pr_get_quantiles(d_rep, y1, group = g1))
)

# The patched package functions (package side: the references above, built
# before the patch).
glm_num <- function(f) c(f@coefficients, as.vector(f@vcov), f@degf)
patched <- list(
  glm_rep = list(quote(survey_glm(d_rep, y2 ~ y3 + g1 + g2)), ref_glm),
  anova_rep = list(quote(get_anova(fit_rep)), ref_anova),
  corr_rep = list(quote(get_corr(d_rep, c(y1, y2, y3))), ref_corr),
  diffs_rep = list(quote(get_diffs(d_rep, y1, treats = g2)), ref_diffs)
)
for (nm in names(patched)) {
  got <- eval(patched[[nm]][[1L]])
  r <- patched[[nm]][[2L]]
  diff <- if (nm == "glm_rep") rel_diff(glm_num(got), glm_num(r)) else
    rel_diff(got, r)
  if (!(diff < 1e-8)) stop(nm, ": max relative difference ", diff)
  b <- mark25(prototype = eval(patched[[nm]][[1L]]))
  b$case <- nm
  b$idea <- "all+pattern"
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL)
save_results(res, "round2-rep-pattern.csv")
