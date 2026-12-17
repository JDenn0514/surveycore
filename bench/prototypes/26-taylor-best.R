# Round-2 prototype: the best Taylor route. The engine with every sum by a
# dense key (cell sums, SRS variance, PSU x cell totals) from the C
# group_sums() pass (option round2.psu_method = "c"), with and without the
# strata and PSU codes stored on the design (simulated as in 18-codes.R).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/26-taylor-best.R
# Writes bench/results/round2-taylor-best.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

mats_pkg <- sc_ns$.build_cluster_matrices(d_tay@data, d_tay@variables)
ctx_pkg <- sc_ns$.cell_context(d_tay)
stored_ctx <- function(design) ctx_pkg
stopifnot(identical(ctx_pkg$mats, mats_pkg))

run_set <- function(idea) {
  rbind(
    check_and_time("means_tay", idea, get_means(d_tay, y1),
      pr_get_means(d_tay, y1)),
    check_and_time("means_tay_g24", idea,
      get_means(d_tay, y1, group = c(g1, g2)),
      pr_get_means(d_tay, y1, group = c(g1, g2))),
    check_and_time("freqs_tay", idea, get_freqs(d_tay, cat5),
      pr_get_freqs(d_tay, cat5)),
    check_and_time("freqs_tay_g4", idea, get_freqs(d_tay, cat5, group = g1),
      pr_get_freqs(d_tay, cat5, group = g1)),
    check_and_time("totals_tay", idea, get_totals(d_tay, y1),
      pr_get_totals(d_tay, y1)),
    check_and_time("totals_tay_g24", idea,
      get_totals(d_tay, y1, group = c(g1, g2)),
      pr_get_totals(d_tay, y1, group = c(g1, g2))),
    check_and_time("ratios_tay", idea, get_ratios(d_tay, y1, y2),
      pr_get_ratios(d_tay, y1, y2)),
    check_and_time("ratios_tay_g24", idea,
      get_ratios(d_tay, y1, y2, group = c(g1, g2)),
      pr_get_ratios(d_tay, y1, y2, group = c(g1, g2))),
    check_and_time("quantiles_tay", idea, get_quantiles(d_tay, y1),
      pr_get_quantiles(d_tay, y1)),
    check_and_time("quantiles_tay_g4", idea,
      get_quantiles(d_tay, y1, group = g1),
      pr_get_quantiles(d_tay, y1, group = g1))
  )
}

options(round2.psu_method = "c", round2.no_fallback = TRUE)
res <- run_set("engine+c-sums")
undo <- patch_ns(list(.cell_context = stored_ctx))
res <- rbind(res, run_set("engine+c-sums+stored-codes"))
undo()
options(round2.psu_method = NULL, round2.no_fallback = NULL)
save_results(res, "round2-taylor-best.csv")
