# Round-2 method check: does bench::mark(memory = TRUE) change the medians?
# Rprof totals in round2-proto-profile-*.txt are far below the mark25()
# medians; this times the same calls with and without memory tracking and
# with a plain elapsed-time loop.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/21-timing-check.R
# Writes bench/results/round2-timing-check.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")

calls <- list(
  pkg_means_tay = quote(get_means(d_tay, y1)),
  pr_means_tay = quote(pr_get_means(d_tay, y1)),
  pkg_means_tay_g24 = quote(get_means(d_tay, y1, group = c(g1, g2))),
  pr_means_tay_g24 = quote(pr_get_means(d_tay, y1, group = c(g1, g2)))
)
res <- NULL
for (nm in names(calls)) {
  e <- calls[[nm]]
  for (i in 1:3) eval(e) # warm up: byte-compile the prototype functions
  with_mem <- bench::mark(eval(e), iterations = 25L, check = FALSE,
    filter_gc = FALSE, memory = TRUE)
  no_mem <- bench::mark(eval(e), iterations = 25L, check = FALSE,
    filter_gc = FALSE, memory = FALSE)
  loop <- system.time(for (i in 1:25) eval(e))[["elapsed"]] / 25
  res <- rbind(res, data.frame(
    case = nm,
    median_ms_memory_true = as.numeric(with_mem$median) * 1e3,
    median_ms_memory_false = as.numeric(no_mem$median) * 1e3,
    mean_ms_elapsed_loop = loop * 1e3
  ))
  print(res[nrow(res), ], digits = 4, row.names = FALSE)
}
write.csv(res, "bench/results/round2-timing-check.csv", row.names = FALSE)
