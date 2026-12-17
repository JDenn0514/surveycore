# Round-2 prototype: the replicate degrees of freedom of get_quantiles()
# without the per-cell W[rows, ] copy (pr_cell_ranks() in
# round2-quantiles.R).
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/20-quantiles-rank.R
# Writes bench/results/round2-quantiles-rank.csv.
#
# Ideas (option round2.rank_method), each with the plain-R and the C
# replicate totals (option round2.rep_method):
#   package  .repweights_rank(W[rows_c, ]) per cell, as the package does
#   plain    column norms of every cell from one rowsum(W * W); the Gram
#            matrix of the 20 R spread rows only
#   c        the same, the column norms from one C pass over the columns in
#            place, and no as.matrix() of the replicate columns
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

# The ranks agree cell by cell before anything is timed.
rows <- which(!is.na(d_rep@data$y1))
g4 <- as.integer(d_rep@data$g1[rows])
rank_by <- lapply(c("package", "plain", "c"), function(m) {
  options(round2.rank_method = m)
  pr_cell_ranks(d_rep, rows, g4, 4L)
})
print(rank_by)
stopifnot(identical(rank_by[[1]], rank_by[[2]]),
  identical(rank_by[[1]], rank_by[[3]]))

res <- NULL
for (rank_m in c("package", "plain", "c")) {
  for (rep_m in c("plain", "c")) {
    options(round2.rank_method = rank_m)
    idea <- paste0("rank-", rank_m, "+totals-", rep_m)
    f <- if (rep_m == "c") check_and_time_c else check_and_time
    res <- rbind(
      res,
      f("quantiles_rep", idea,
        get_quantiles(d_rep, y1), pr_get_quantiles(d_rep, y1)),
      f("quantiles_rep_g4", idea,
        get_quantiles(d_rep, y1, group = g1),
        pr_get_quantiles(d_rep, y1, group = g1))
    )
  }
}
options(round2.rank_method = NULL)
save_results(res, "round2-quantiles-rank.csv")
