# Round-2 prototype: get_quantiles() from one sort and one rowsum().
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/15-quantiles-engine.R
# Writes bench/results/round2-quantiles.csv. The "engine-c" rows use the C
# replicate kernels (round2_kernels.dll).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

res <- rbind(
  check_and_time("quantiles_tay", "engine",
    get_quantiles(d_tay, y1), pr_get_quantiles(d_tay, y1)),
  check_and_time("quantiles_tay_g4", "engine",
    get_quantiles(d_tay, y1, group = g1),
    pr_get_quantiles(d_tay, y1, group = g1)),
  check_and_time("quantiles_rep", "engine",
    get_quantiles(d_rep, y1), pr_get_quantiles(d_rep, y1)),
  check_and_time_c("quantiles_rep", "engine-c",
    get_quantiles(d_rep, y1), pr_get_quantiles(d_rep, y1)),
  check_and_time("quantiles_rep_g4", "engine",
    get_quantiles(d_rep, y1, group = g1),
    pr_get_quantiles(d_rep, y1, group = g1)),
  check_and_time_c("quantiles_rep_g4", "engine-c",
    get_quantiles(d_rep, y1, group = g1),
    pr_get_quantiles(d_rep, y1, group = g1))
)
save_results(res, "round2-quantiles.csv")
