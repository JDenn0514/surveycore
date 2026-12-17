# Round-2 second pass: Rprof of the best route of survey_glm() (Taylor and
# replicate pattern) and get_corr() (Taylor, ungrouped and 4 groups), after
# the patch_ns() fix that swaps exported functions in the attached package
# too. Shares are valid; the ms column is the share times the median of the
# same route.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/35-best-profile.R
# Writes bench/results/round2-pass2-best-profile-<case>.txt.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-corr.R")

d_rep <- as_survey_replicate(big_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)
fml <- y2 ~ y3 + g1 + g2

prof_case <- function(nm, expr, n = 20L) {
  expr <- substitute(expr)
  env <- parent.frame()
  for (i in 1:2) eval(expr, env)
  med <- mark25(x = eval(expr, env))
  out <- file.path(tempdir(), paste0(nm, ".prof"))
  Rprof(out, interval = 0.002)
  for (i in seq_len(n)) eval(expr, env)
  Rprof(NULL)
  s <- summaryRprof(out)
  bt <- head(s$by.total, 30)
  bt$est_ms <- bt$total.pct / 100 * med$median_ms
  bs <- head(s$by.self, 15)
  bs$est_ms <- bs$self.pct / 100 * med$median_ms
  txt <- c(sprintf("case: %s, best route, median %.1f ms, %.1f MB", nm,
    med$median_ms, med$mem_mb), "by.total:",
    utils::capture.output(print(bt)), "by.self:",
    utils::capture.output(print(bs)))
  if (!nzchar(Sys.getenv("ROUND2_ITER"))) {
    writeLines(txt, paste0("bench/results/round2-pass2-best-profile-", nm,
      ".txt"))
  }
  cat(txt, sep = "\n")
  flush.console()
}

glm_set <- list(
  .degf = pr_degf2,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  survey_glm = pr_make_survey_glm2(one_qr = TRUE),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .validate_repweights_finite = fast_validate_repweights_finite,
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch")
)
options(round2.rep_method = "c", round2.rank_method = "c")
undo <- patch_ns(glm_set)
prof_case("glm_tay", survey_glm(d_tay, fml))
pat <- pr_build_pattern(d_rep)
options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern", round2.psu_method = "c")
prof_case("glm_rep_pattern", survey_glm(d_rep, fml))
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL)

corr_set <- list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  .validate_repweights_finite = fast_validate_repweights_finite,
  get_corr = pr_make_get_corr(cells = TRUE, engine = TRUE)
)
options(round2.psu_method = "c")
undo <- patch_ns(corr_set)
prof_case("corr_tay", get_corr(d_tay, c(y1, y2, y3)))
prof_case("corr_tay_g4", get_corr(d_tay, c(y1, y2, y3), group = g1))
undo()
options(round2.psu_method = NULL)
