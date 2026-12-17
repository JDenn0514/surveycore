# Round-2 floor measurements: the cost of one pass over the data on this
# machine, and the fixed cost of one call (a 1,000-row design, where the
# per-row work is small).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/19-floor.R
# Writes bench/results/round2-floor.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

x5 <- runif(1e5)
x6 <- runif(1e6)
g5 <- sample.int(24L, 1e5, replace = TRUE)
W <- as.matrix(d_rep@data[d_rep@variables$repweights])
cols <- unclass(d_rep@data[d_rep@variables$repweights])
passes <- mark25(
  read_1e5_sum = sum(x5),
  read_write_1e5 = x5 * 2,
  read_1e6_sum = sum(x6),
  read_write_1e6 = x6 * 2,
  rowsum_1e5_g24 = rowsum(x5, g5),
  order_1e5 = order(x5),
  read_W_1e5x80_colSums = colSums(W),
  read_W_1e5x80_C = .Call("rep_cell_sums", cols, rep(1L, 1e5), 1L, NULL,
    PACKAGE = "round2_kernels"),
  copy_W_as_matrix = as.matrix(d_rep@data[d_rep@variables$repweights])
)
passes$case <- "pass"
passes$idea <- passes$label

small_df <- make_big(1000L, n_strata = 20L, n_rep = 80L)
s_tay <- sc_taylor_big(small_df)
s_rep <- as_survey_replicate(small_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)
fixed <- mark25(
  pkg_means_tay = get_means(s_tay, y1),
  pr_means_tay = pr_get_means(s_tay, y1),
  pkg_means_tay_g24 = get_means(s_tay, y1, group = c(g1, g2)),
  pr_means_tay_g24 = pr_get_means(s_tay, y1, group = c(g1, g2)),
  pkg_means_rep = get_means(s_rep, y1),
  pr_means_rep = pr_get_means(s_rep, y1),
  pkg_freqs_tay = get_freqs(s_tay, cat5),
  pr_freqs_tay = pr_get_freqs(s_tay, cat5),
  pkg_totals_tay = get_totals(s_tay, y1),
  pr_totals_tay = pr_get_totals(s_tay, y1),
  pkg_ratios_tay = get_ratios(s_tay, y1, y2),
  pr_ratios_tay = pr_get_ratios(s_tay, y1, y2),
  pkg_quantiles_tay = get_quantiles(s_tay, y1),
  pr_quantiles_tay = pr_get_quantiles(s_tay, y1),
  pkg_corr_tay = get_corr(s_tay, c(y1, y2, y3)),
  pkg_glm_tay = survey_glm(s_tay, y2 ~ y3 + g1 + g2),
  pkg_tibble_only = tibble::tibble(a = 1:3, b = c(1, 2, 3))
)
fixed$case <- "fixed_1000_rows"
fixed$idea <- fixed$label
save_results(rbind(passes, fixed), "round2-floor.csv")
