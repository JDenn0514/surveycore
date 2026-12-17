# Round-2 prototype: get_totals() and get_ratios() with all cells in one pass.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/14-totals-ratios-engine.R
# Writes bench/results/round2-totals-ratios.csv. The "engine-c" rows use the
# C replicate kernels (round2_kernels.dll).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-linear.R")

res <- rbind(
  check_and_time("totals_tay", "engine",
    get_totals(d_tay, y1), pr_get_totals(d_tay, y1)),
  check_and_time("totals_tay_g24", "engine",
    get_totals(d_tay, y1, group = c(g1, g2)),
    pr_get_totals(d_tay, y1, group = c(g1, g2))),
  check_and_time("totals_rep_g24", "engine",
    get_totals(d_rep, y1, group = c(g1, g2)),
    pr_get_totals(d_rep, y1, group = c(g1, g2))),
  check_and_time_c("totals_rep_g24", "engine-c",
    get_totals(d_rep, y1, group = c(g1, g2)),
    pr_get_totals(d_rep, y1, group = c(g1, g2))),
  check_and_time("ratios_tay", "engine",
    get_ratios(d_tay, y1, y2), pr_get_ratios(d_tay, y1, y2)),
  check_and_time("ratios_tay_g24", "engine",
    get_ratios(d_tay, y1, y2, group = c(g1, g2)),
    pr_get_ratios(d_tay, y1, y2, group = c(g1, g2))),
  check_and_time("ratios_rep_g24", "engine",
    get_ratios(d_rep, y1, y2, group = c(g1, g2)),
    pr_get_ratios(d_rep, y1, y2, group = c(g1, g2))),
  check_and_time_c("ratios_rep_g24", "engine-c",
    get_ratios(d_rep, y1, y2, group = c(g1, g2)),
    pr_get_ratios(d_rep, y1, y2, group = c(g1, g2)))
)
save_results(res, "round2-totals-ratios.csv")
