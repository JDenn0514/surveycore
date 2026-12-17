# Round-2 prototype: the PSU x cell totals of the Taylor engine from the C
# group_sums() kernel, in place of the padded rowsum() (option
# round2.psu_method = "c"). The key (cell, PSU) is dense, so it needs no
# hash. A third idea for the per-call strata and PSU codes is in 18-codes.R.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/22-psu-sums.R
# Writes bench/results/round2-psu-sums.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

# The step alone: one influence vector over 1e5 rows into P x 24 totals.
ctx <- sc_ns$.cell_context(d_tay)
pf <- pr_psu_frame(ctx$mats)
rows <- seq_len(nrow(d_tay@data))
cell <- sample.int(24L, length(rows), replace = TRUE)
vals <- runif(length(rows))
a <- pr_psu_cell_totals(vals, rows, cell, pf, 24L)
options(round2.psu_method = "c")
b <- pr_psu_cell_totals(vals, rows, cell, pf, 24L)
stopifnot(identical(a, b))
step <- mark25(
  rowsum_padded = {
    options(round2.psu_method = NULL)
    pr_psu_cell_totals(vals, rows, cell, pf, 24L)
  },
  c_group_sums = {
    options(round2.psu_method = "c")
    pr_psu_cell_totals(vals, rows, cell, pf, 24L)
  }
)
step$case <- "psu_totals_step_g24"
step$idea <- step$label
step$max_rel_diff <- 0

options(round2.psu_method = "c")
res <- rbind(
  step,
  check_and_time("means_tay", "engine+psu-c",
    get_means(d_tay, y1), pr_get_means(d_tay, y1)),
  check_and_time("means_tay_g24", "engine+psu-c",
    get_means(d_tay, y1, group = c(g1, g2)),
    pr_get_means(d_tay, y1, group = c(g1, g2))),
  check_and_time("freqs_tay_g4", "engine+psu-c",
    get_freqs(d_tay, cat5, group = g1),
    pr_get_freqs(d_tay, cat5, group = g1)),
  check_and_time("quantiles_tay_g4", "engine+psu-c",
    get_quantiles(d_tay, y1, group = g1),
    pr_get_quantiles(d_tay, y1, group = g1))
)
options(round2.psu_method = NULL)
save_results(res, "round2-psu-sums.csv")
