# Quick correctness pass over every round-2 prototype on a 2e4-row design:
# max relative difference against the package, no timing.
#   ROUND2_ROWS=20000 Rscript bench/prototypes/round2-quick.R
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")
options(round2.no_fallback = TRUE)
chk <- function(label, a, b) {
  d <- tryCatch(rel_diff(a, b), error = function(e) conditionMessage(e))
  cat(sprintf("%-22s %s\n", label, format(d, digits = 3)))
}
for (d in list(tay = d_tay, rep = d_rep)) {
  chk("means", pr_get_means(d, y1), get_means(d, y1))
  chk("means g24", pr_get_means(d, y1, group = c(g1, g2)),
    get_means(d, y1, group = c(g1, g2)))
  chk("freqs", pr_get_freqs(d, cat5), get_freqs(d, cat5))
  chk("freqs g4", pr_get_freqs(d, cat5, group = g1),
    get_freqs(d, cat5, group = g1))
  chk("totals g24", pr_get_totals(d, y1, group = c(g1, g2)),
    get_totals(d, y1, group = c(g1, g2)))
  chk("ratios g24", pr_get_ratios(d, y1, y2, group = c(g1, g2)),
    get_ratios(d, y1, y2, group = c(g1, g2)))
  chk("quantiles", pr_get_quantiles(d, y1), get_quantiles(d, y1))
  chk("quantiles g4", pr_get_quantiles(d, y1, group = g1),
    get_quantiles(d, y1, group = g1))
}
