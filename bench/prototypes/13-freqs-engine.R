# Round-2 prototype: get_freqs() with every (group, level) cell in one pass.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/13-freqs-engine.R
# Writes bench/results/round2-freqs.csv. The "engine-c" rows use the C
# replicate kernels (round2_kernels.dll).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-freqs.R")

res <- rbind(
  check_and_time("freqs_tay", "engine",
    get_freqs(d_tay, cat5), pr_get_freqs(d_tay, cat5)),
  check_and_time("freqs_tay_g4", "engine",
    get_freqs(d_tay, cat5, group = g1), pr_get_freqs(d_tay, cat5, group = g1)),
  check_and_time("freqs_rep", "engine",
    get_freqs(d_rep, cat5), pr_get_freqs(d_rep, cat5)),
  check_and_time_c("freqs_rep", "engine-c",
    get_freqs(d_rep, cat5), pr_get_freqs(d_rep, cat5)),
  check_and_time("freqs_rep_g4", "engine",
    get_freqs(d_rep, cat5, group = g1), pr_get_freqs(d_rep, cat5, group = g1)),
  check_and_time_c("freqs_rep_g4", "engine-c",
    get_freqs(d_rep, cat5, group = g1), pr_get_freqs(d_rep, cat5, group = g1))
)
save_results(res, "round2-freqs.csv")
