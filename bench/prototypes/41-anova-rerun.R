# Round-2 third pass: get_anova() again without the dev-one-qr idea, which
# measured slower in 39-anova-refits.R. Part "plain" (ROUND2_NO_C=1): the
# plain-R best and the pattern found inside the call, for the plain-R
# table. Part "c": the stored pattern with plain-R sums and with C sums.
# Also an Rprof of anova_tay with and without dev-one-qr.
#   ROUND2_PART=plain ROUND2_NO_C=1 Rscript bench/prototypes/41-anova-rerun.R
#   ROUND2_PART=c Rscript bench/prototypes/41-anova-rerun.R
# Writes bench/results/round2-anova-rerun-<part>.csv.
part <- Sys.getenv("ROUND2_PART", "plain")
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-glm3.R")
if (part == "plain") stopifnot(!is.loaded("group_sums",
  PACKAGE = "round2_kernels"))

fml <- y2 ~ y3 + g1 + g2
fit_tay <- survey_glm(d_tay, fml)
fit_rep <- survey_glm(d_rep, fml)
set <- list(
  .degf = pr_degf2,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  survey_glm = pr_make_survey_glm3(TRUE, TRUE),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential2,
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch"),
  .reg_term_test = pr_make_reg_term_test(cov = TRUE, rowids = TRUE),
  .refit_drop_terms = pr_make_refit(light = TRUE)
)
cases <- list(
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep))
)
ref <- lapply(cases, eval)
with_pattern <- function(expr, design) {
  p <- pr_build_pattern(design)
  if (!is.null(p)) {
    options(round2.pattern = p, round2.rep_method = "pattern",
      round2.rank_method = "pattern")
  }
  on.exit(options(round2.pattern = NULL, round2.rep_method = NULL,
    round2.rank_method = NULL))
  eval(expr, parent.frame())
}
one <- function(nm, label, expr) {
  pr_refit_reset()
  got <- eval(expr)
  diff <- rel_diff(got, ref[[nm]])
  if (!(diff < 1e-8)) stop(nm, " / ", label, ": max relative difference ",
    diff)
  cat(label, nm, ": drop", pr_refit_hits$drop, "light", pr_refit_hits$light,
    "fallback", pr_refit_hits$fallback, "\n")
  b <- bench::mark(x = eval(expr), iterations = as.integer(Sys.getenv(
    "ROUND2_ITER", "25")), filter_gc = FALSE, memory = TRUE,
    check = FALSE)
  out <- data.frame(label = label, median_ms = as.numeric(b$median) * 1000,
    mem_mb = as.numeric(b$mem_alloc) / 2^20, case = nm, idea = label,
    max_rel_diff = diff)
  print(out, digits = 4, row.names = FALSE)
  flush.console()
  out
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
options(round2.anova_lm = TRUE)
undo <- patch_ns(set)
if (part == "plain") {
  for (nm in names(cases)) {
    res <- rbind(res, one(nm, "plain_r", cases[[nm]]))
  }
  res <- rbind(res, one("anova_rep", "pattern_in_call",
    bquote(with_pattern(.(cases$anova_rep), d_rep))))
} else {
  pat <- pr_build_pattern(d_rep)
  options(round2.pattern = pat, round2.rep_method = "pattern",
    round2.rank_method = "pattern")
  res <- rbind(res, one("anova_rep", "pattern:all", cases$anova_rep))
  options(round2.psu_method = "c")
  res <- rbind(res, one("anova_rep", "pattern:all+c-prod-sums",
    cases$anova_rep))
  options(round2.pattern = NULL, round2.rep_method = NULL,
    round2.rank_method = NULL, round2.psu_method = NULL)
  # Why dev-one-qr is slower: Rprof by.total, anova_tay, with it.
  undo2 <- patch_ns(list(.glm_fit_weighted = pr_glm_fit_weighted3,
    .anova_sequential = pr_anova_sequential3))
  out <- file.path(tempdir(), "a.prof")
  Rprof(out, interval = 0.002)
  for (i in 1:5) get_anova(fit_tay)
  Rprof(NULL)
  bt <- summaryRprof(out)$by.total
  txt <- utils::capture.output(print(head(bt, 30)))
  if (!nzchar(Sys.getenv("ROUND2_ITER"))) {
    writeLines(txt, "bench/results/round2-anova-dev-one-qr-profile.txt")
  }
  cat(txt, sep = "\n")
  undo2()
}
undo()
options(round2.anova_lm = NULL)
save_results(res, paste0("round2-anova-rerun-", part, ".csv"))
