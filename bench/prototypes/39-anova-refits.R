# Round-2 third pass: get_anova()'s reduced refits (round2-glm3.R).
#   drop-columns  the reduced model from the full model matrix and frame;
#   light-last    the last reduced model built straight from that fit;
#   dev-one-qr    the LRT deviances of every nested model from one QR.
# Checks: the anova results against the package, the route counters, and
# the NA rule: when the dropped term has NA rows of its own, the package
# refit runs and the LRT aborts with surveycore_error_n_mismatch as today;
# when its NA rows are NA in the kept variables too, the drop-columns route
# runs and matches the package.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/39-anova-refits.R
# Writes bench/results/round2-anova-refits.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-glm3.R")

fml <- y2 ~ y3 + g1 + g2
d_rep <- as_survey_replicate(big_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)
fit_tay <- survey_glm(d_tay, fml)
fit_rep <- survey_glm(d_rep, fml)

base <- list(
  .degf = pr_degf2,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  survey_glm = pr_make_survey_glm3(TRUE, TRUE),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted,
  .anova_sequential = pr_anova_sequential2,
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch"),
  .reg_term_test = pr_make_reg_term_test(cov = TRUE, rowids = TRUE)
)
steps <- list(
  "best-so-far" = list(),
  "+drop-columns" = list(.refit_drop_terms = pr_make_refit(light = FALSE)),
  "+light-last" = list(.refit_drop_terms = pr_make_refit(light = TRUE)),
  "+dev-one-qr" = list(.glm_fit_weighted = pr_glm_fit_weighted3,
    .anova_sequential = pr_anova_sequential3)
)
options(round2.anova_lm = TRUE)

# ── The NA rule ─────────────────────────────────────────────────────────
small <- make_big(4000L, n_strata = 40L, n_rep = 80L)
own <- small
own$g2[seq(3L, nrow(own), by = 50L)] <- NA # NA rows of g2's own
shared <- small
idx <- seq(3L, nrow(shared), by = 50L)
shared$g2[idx] <- NA
shared$y2[idx] <- NA # the same rows are NA in the response too
err_class <- function(expr) {
  tryCatch({
    expr
    "no error"
  }, error = function(e) class(e)[[1L]])
}
f_own <- survey_glm(sc_taylor_big(own), fml)
f_shared <- survey_glm(sc_taylor_big(shared), fml)
pkg_own <- err_class(get_anova(f_own))
ref_shared <- get_anova(f_shared)
set <- base
for (st in names(steps)) set[names(steps[[st]])] <- steps[[st]]
undo <- patch_ns(set)
pr_refit_reset()
pr_own <- err_class(get_anova(f_own))
own_hits <- as.list(pr_refit_hits)
pr_refit_reset()
got_shared <- get_anova(f_shared)
shared_hits <- as.list(pr_refit_hits)
undo()
cat("own NA rows: package", pkg_own, "/ prototype", pr_own,
  "/ fallbacks", own_hits$fallback, "\n")
cat("shared NA rows: max relative difference",
  rel_diff(got_shared, ref_shared), "/ drop", shared_hits$drop, "light",
  shared_hits$light, "fallback", shared_hits$fallback, "\n")
stopifnot(identical(pkg_own, "surveycore_error_n_mismatch"),
  identical(pr_own, pkg_own), own_hits$fallback >= 1L,
  rel_diff(got_shared, ref_shared) < 1e-8, shared_hits$fallback == 0L,
  shared_hits$drop + shared_hits$light == 3L)

# ── Whole calls ──────────────────────────────────────────────────────────
cases <- list(
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep))
)
options(round2.anova_lm = NULL)
ref <- lapply(cases, eval)
options(round2.anova_lm = TRUE)
res <- NULL
for (nm in names(cases)) {
  options(round2.anova_lm = NULL)
  b <- mark25(package = eval(cases[[nm]]))
  options(round2.anova_lm = TRUE)
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}
time_case <- function(nm, idea) {
  pr_refit_reset()
  got <- eval(cases[[nm]])
  hits <- as.list(pr_refit_hits)
  diff <- rel_diff(got, ref[[nm]])
  if (!(diff < 1e-8)) stop(nm, " / ", idea, ": max relative difference ", diff)
  cat(idea, nm, ": drop", hits$drop, "light", hits$light, "fallback",
    hits$fallback, "nested deviances", hits$nested, "\n")
  b <- mark25(prototype = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  b
}
for (route in c("plain", "c")) {
  set <- base
  if (route == "c") {
    set$.validate_repweights_finite <- fast_validate_repweights_finite
    options(round2.rep_method = "c", round2.rank_method = "c")
  }
  for (st in names(steps)) {
    set[names(steps[[st]])] <- steps[[st]]
    undo <- patch_ns(set)
    for (nm in names(cases)) {
      if (route == "c" && nm == "anova_tay") next
      res <- rbind(res, time_case(nm, paste0(route, ":", st)))
    }
    undo()
  }
  options(round2.rep_method = NULL, round2.rank_method = NULL)
}
# The pattern route with every idea, plain-R sums and C sums.
pat <- pr_build_pattern(d_rep)
undo <- patch_ns(set)
options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern")
res <- rbind(res, time_case("anova_rep", "pattern:all"))
options(round2.psu_method = "c")
res <- rbind(res, time_case("anova_rep", "pattern:all+c-prod-sums"))
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL,
  round2.anova_lm = NULL)

# ── One refit, alone ────────────────────────────────────────────────────
u <- patch_ns(base)
options(round2.anova_lm = TRUE)
refit_one <- list(
  package_path = orig$refit_drop_terms,
  drop_columns = pr_make_refit(FALSE),
  light = pr_make_refit(TRUE)
)
one <- mark25(
  refit_variance_package_path = refit_one$package_path(fit_tay, "g2",
    call = NULL),
  refit_variance_drop_columns = refit_one$drop_columns(fit_tay, "g2",
    call = NULL),
  refit_no_variance_package_path = refit_one$package_path(fit_tay, "g2",
    call = NULL, variance = FALSE),
  refit_no_variance_drop_columns = refit_one$drop_columns(fit_tay, "g2",
    call = NULL, variance = FALSE),
  refit_no_variance_light = refit_one$light(fit_tay, "g2", call = NULL,
    variance = FALSE)
)
u()
options(round2.anova_lm = NULL)
one$case <- "refit_one_tay"
one$idea <- one$label
one$max_rel_diff <- NA_real_
print(one[, 1:3], digits = 4, row.names = FALSE)
res <- rbind(res, one)
save_results(res, "round2-anova-refits.csv")
