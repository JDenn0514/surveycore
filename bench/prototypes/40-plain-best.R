# Round-2 third pass: the measurements for the plan.
#   1. The best route in plain R with nothing stored on the design: no C
#      (the kernels are not loaded, so a C call would fail), no stored
#      codes, no stored replicate pattern. Every case of the report's
#      "Results by case" table, with the package time from the same run.
#   2. The replicate pattern found inside each call and not stored: each
#      call runs the plain-R pattern check and uses the pattern when the
#      check passes. Against the general plain-R route of part 1.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/40-plain-best.R
# Writes bench/results/round2-plain-best.csv.
Sys.setenv(ROUND2_NO_C = "1")
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-glm3.R")
source("bench/prototypes/round2-corr.R")
stopifnot(!is.loaded("group_sums", PACKAGE = "round2_kernels"))

fml <- y2 ~ y3 + g1 + g2
fit_tay <- survey_glm(d_tay, fml)
fit_rep <- survey_glm(d_rep, fml)

corr_set <- function(engine) {
  list(
    .degf = pr_degf,
    .vcov_pair_taylor = pr_vcov_pair_taylor,
    .vcov_pair_replicate = pr_vcov_pair_replicate,
    get_corr = pr_make_get_corr("codes", engine)
  )
}
glm_set <- list(
  .degf = pr_degf2,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  survey_glm = pr_make_survey_glm3(TRUE, TRUE),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted3,
  .anova_sequential = pr_anova_sequential3,
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch"),
  .reg_term_test = pr_make_reg_term_test(cov = TRUE, rowids = TRUE),
  .refit_drop_terms = pr_make_refit(light = TRUE)
)
# name, package call, prototype call, patch set, tolerance.
cell <- function(pkg, proto) list(pkg = pkg, proto = proto, set = list(),
  tol = 1e-10)
pat <- function(pkg, set, tol) list(pkg = pkg, proto = pkg, set = set,
  tol = tol)
cases <- list(
  means_tay = cell(quote(get_means(d_tay, y1)), quote(pr_get_means(d_tay, y1))),
  means_tay_g24 = cell(quote(get_means(d_tay, y1, group = c(g1, g2))),
    quote(pr_get_means(d_tay, y1, group = c(g1, g2)))),
  means_rep = cell(quote(get_means(d_rep, y1)), quote(pr_get_means(d_rep, y1))),
  means_rep_g24 = cell(quote(get_means(d_rep, y1, group = c(g1, g2))),
    quote(pr_get_means(d_rep, y1, group = c(g1, g2)))),
  totals_tay = cell(quote(get_totals(d_tay, y1)),
    quote(pr_get_totals(d_tay, y1))),
  totals_tay_g24 = cell(quote(get_totals(d_tay, y1, group = c(g1, g2))),
    quote(pr_get_totals(d_tay, y1, group = c(g1, g2)))),
  totals_rep_g24 = cell(quote(get_totals(d_rep, y1, group = c(g1, g2))),
    quote(pr_get_totals(d_rep, y1, group = c(g1, g2)))),
  ratios_tay = cell(quote(get_ratios(d_tay, y1, y2)),
    quote(pr_get_ratios(d_tay, y1, y2))),
  ratios_tay_g24 = cell(quote(get_ratios(d_tay, y1, y2, group = c(g1, g2))),
    quote(pr_get_ratios(d_tay, y1, y2, group = c(g1, g2)))),
  ratios_rep_g24 = cell(quote(get_ratios(d_rep, y1, y2, group = c(g1, g2))),
    quote(pr_get_ratios(d_rep, y1, y2, group = c(g1, g2)))),
  freqs_tay = cell(quote(get_freqs(d_tay, cat5)),
    quote(pr_get_freqs(d_tay, cat5))),
  freqs_tay_g4 = cell(quote(get_freqs(d_tay, cat5, group = g1)),
    quote(pr_get_freqs(d_tay, cat5, group = g1))),
  freqs_rep = cell(quote(get_freqs(d_rep, cat5)),
    quote(pr_get_freqs(d_rep, cat5))),
  freqs_rep_g4 = cell(quote(get_freqs(d_rep, cat5, group = g1)),
    quote(pr_get_freqs(d_rep, cat5, group = g1))),
  quantiles_tay = cell(quote(get_quantiles(d_tay, y1)),
    quote(pr_get_quantiles(d_tay, y1))),
  quantiles_tay_g4 = cell(quote(get_quantiles(d_tay, y1, group = g1)),
    quote(pr_get_quantiles(d_tay, y1, group = g1))),
  quantiles_rep = cell(quote(get_quantiles(d_rep, y1)),
    quote(pr_get_quantiles(d_rep, y1))),
  quantiles_rep_g4 = cell(quote(get_quantiles(d_rep, y1, group = g1)),
    quote(pr_get_quantiles(d_rep, y1, group = g1))),
  corr_tay = pat(quote(get_corr(d_tay, c(y1, y2, y3))), corr_set(FALSE),
    1e-10),
  corr_tay_g4 = pat(quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
    corr_set(FALSE), 1e-10),
  corr_rep = pat(quote(get_corr(d_rep, c(y1, y2, y3))), corr_set(FALSE),
    1e-10),
  corr_rep_g4 = pat(quote(get_corr(d_rep, c(y1, y2, y3), group = g1)),
    corr_set(FALSE), 1e-10),
  diffs_tay = pat(quote(get_diffs(d_tay, y1, treats = g2)), glm_set, 1e-8),
  diffs_rep = pat(quote(get_diffs(d_rep, y1, treats = g2)), glm_set, 1e-8),
  glm_tay = pat(quote(survey_glm(d_tay, fml)), glm_set, 1e-8),
  glm_rep = pat(quote(survey_glm(d_rep, fml)), glm_set, 1e-8),
  anova_tay = pat(quote(get_anova(fit_tay)), glm_set, 1e-8),
  anova_rep = pat(quote(get_anova(fit_rep)), glm_set, 1e-8)
)
glm_num <- function(f) c(f@coefficients, as.vector(f@vcov), f@degf)
num <- function(x) if (S7::S7_inherits(x, sc_ns$survey_glm_fit)) glm_num(x) else x

# The pattern found inside the call: the plain-R check, then the pattern
# route when it passes.
with_pattern <- function(expr, design) {
  p <- pr_build_pattern(design)
  old <- if (is.null(p)) options() else options(round2.pattern = p,
    round2.rep_method = "pattern", round2.rank_method = "pattern")
  on.exit(options(round2.pattern = NULL, round2.rep_method = NULL,
    round2.rank_method = NULL))
  eval(expr, parent.frame())
}
pattern_cases <- c("glm_rep", "diffs_rep", "anova_rep", "corr_rep",
  "corr_rep_g4", "means_rep", "means_rep_g24")
# For corr_rep_g4 the pattern route uses the engine (all pairs and cells),
# which wins grouped; ungrouped the per-pair route wins.
pattern_set <- list(corr_rep_g4 = corr_set(TRUE))

res <- NULL
options(round2.no_fallback = TRUE)
for (nm in names(cases)) {
  cs <- cases[[nm]]
  ref <- eval(cs$pkg)
  pkg <- mark25(package = eval(cs$pkg))
  options(round2.anova_lm = TRUE)
  undo <- patch_ns(cs$set)
  got <- eval(cs$proto)
  d1 <- rel_diff(num(got), num(ref))
  if (!(d1 < cs$tol)) stop(nm, ": plain-R max relative difference ", d1)
  pr <- mark25(plain_r = eval(cs$proto))
  b <- rbind(pkg, pr)
  b$max_rel_diff <- c(0, d1)
  undo()
  if (nm %in% pattern_cases) {
    set <- if (nm %in% names(pattern_set)) pattern_set[[nm]] else cs$set
    undo <- patch_ns(set)
    got <- with_pattern(cs$proto, d_rep)
    d2 <- rel_diff(num(got), num(ref))
    if (!(d2 < cs$tol)) stop(nm, ": pattern max relative difference ", d2)
    pp <- mark25(pattern_in_call = with_pattern(cs$proto, d_rep))
    pp$max_rel_diff <- d2
    b <- rbind(b, pp)
    undo()
  }
  options(round2.anova_lm = NULL)
  b$case <- nm
  b$idea <- b$label
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  res <- rbind(res, b)
}
options(round2.no_fallback = NULL)
# The pattern check alone, plain R.
chk <- mark25(pattern_check_plain = pr_build_pattern(d_rep))
chk$case <- "pattern_check"
chk$idea <- chk$label
chk$max_rel_diff <- NA_real_
print(chk, digits = 4, row.names = FALSE)
res <- rbind(res, chk)
save_results(res, "round2-plain-best.csv")
