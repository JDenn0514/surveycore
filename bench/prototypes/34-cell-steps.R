# Round-2 second pass: where the time of the best cell routes goes, and a
# third idea for two cell hotspots.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/34-cell-steps.R
# Writes bench/results/round2-cell-steps.csv and
# bench/results/round2-cell-steps-quantiles_rep_g4.txt.
#
# Step tables (each step timed alone, inputs made before the timing) for
# means_tay and means_tay_g24 on the best Taylor route: the engine, C sums
# (round2.psu_method = "c") and stored codes. For quantiles_rep_g4 on the
# best replicate route (pattern, C sums, pattern rank), Rprof by.self
# shares of the whole call.
#
# Third ideas, each checked against the package before timing:
#   psu-key-in-c   the PSU x cell totals with the key formed in the C loop
#                  (psu_cell_sums, round2.psu_method = "c2")
#   srs-in-c       the SRS variance in two C passes with no temporaries
#                  (srs_var_cells, round2.srs_method = "c")
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-pattern.R")

d <- d_tay
ctx <- sc_ns$.cell_context(d)
stored_ctx <- function(design) ctx
undo <- patch_ns(list(.cell_context = stored_ctx))
options(round2.psu_method = "c")

step_table <- function(case, grouped) {
  grp <- if (grouped) c("g1", "g2") else character(0)
  dm <- sc_ns$.apply_domain(d)
  cells <- if (grouped) pr_cells(d@data, grp, dm, TRUE) else
    list(id = as.integer(dm), G = 1L)
  pf <- pr_psu_frame(ctx$mats)
  y_all <- d@data$y1
  w_all <- d@data$wt
  id <- cells$id
  G <- cells$G
  rows <- which(id > 0L & !is.na(y_all))
  g <- id[rows]
  y <- y_all[rows]
  w <- w_all[rows]
  sums <- pr_dense_sums(cbind(w, w * y), g, G)
  ybar <- sums[, 2L] / sums[, 1L]
  infl <- w * (y - ybar[g]) / sums[g, 1L]
  Z <- pr_psu_cell_totals(infl, rows, g, pf, G)
  res <- pr_means_taylor(d, y_all, id, G, ctx, TRUE)
  x_quo <- rlang::quo(y1)
  call_whole <- if (grouped) {
    quote(pr_get_means(d, y1, group = c(g1, g2)))
  } else {
    quote(pr_get_means(d, y1))
  }
  steps <- mark25(
    whole_prototype = eval(call_whole),
    checks_and_tidyselect = {
      sc_ns$.check_unsupported_class(d, "get_means")
      sc_ns$.validate_shared_args("ci", 0.95, "surveycore", decimals = NULL,
        na.rm = TRUE)
      sc_ns$.resolve_tidy_select(x_quo, d@data)
    },
    apply_domain = sc_ns$.apply_domain(d),
    group_ids_and_level_check = if (grouped) {
      for (gv in grp) unique(d@data[[gv]][dm])
      pr_cells(d@data, grp, dm, TRUE)
    },
    stored_codes = stored_ctx(d),
    psu_frame = pr_psu_frame(ctx$mats),
    rows_and_subsets = {
      r <- which(id > 0L & !is.na(y_all))
      list(id[r], y_all[r], w_all[r])
    },
    cell_sums_c = pr_dense_sums(cbind(w, w * y), g, G),
    influence = w * (y - ybar[g]) / sums[g, 1L],
    psu_totals_c = pr_psu_cell_totals(infl, rows, g, pf, G),
    onestage_variance = pr_taylor_v(Z, pf, ctx$lonely.psu),
    srs_variance_c_sums = pr_srs_var(y, w, g, G),
    whole_engine = pr_means_taylor(d, y_all, id, G, ctx, TRUE)
  )
  steps$case <- case
  steps$idea <- steps$label
  steps$max_rel_diff <- NA_real_
  # The third ideas, step alone.
  options(round2.psu_method = "c2")
  Z2 <- pr_psu_cell_totals(infl, rows, g, pf, G)
  stopifnot(identical(Z, Z2))
  options(round2.srs_method = "c")
  s2 <- pr_srs_var(y, w, g, G)
  options(round2.srs_method = NULL)
  s1 <- pr_srs_var(y, w, g, G)
  stopifnot(identical(s1, s2))
  third <- mark25(
    psu_totals_key_in_c = {
      options(round2.psu_method = "c2")
      pr_psu_cell_totals(infl, rows, g, pf, G)
    },
    srs_variance_in_c = {
      options(round2.srs_method = "c")
      pr_srs_var(y, w, g, G)
    }
  )
  options(round2.psu_method = "c", round2.srs_method = NULL)
  third$case <- case
  third$idea <- third$label
  third$max_rel_diff <- 0
  out <- rbind(steps, third)
  print(out[, c("label", "median_ms", "mem_mb")], digits = 4,
    row.names = FALSE)
  out
}
res <- rbind(step_table("means_tay_steps", FALSE),
  step_table("means_tay_g24_steps", TRUE))

# Whole calls with the third ideas on top of the best Taylor route.
options(round2.psu_method = "c2", round2.srs_method = "c",
  round2.no_fallback = TRUE)
res <- rbind(
  res,
  check_and_time("means_tay", "best+psu-key-in-c+srs-in-c",
    get_means(d_tay, y1), pr_get_means(d_tay, y1)),
  check_and_time("means_tay_g24", "best+psu-key-in-c+srs-in-c",
    get_means(d_tay, y1, group = c(g1, g2)),
    pr_get_means(d_tay, y1, group = c(g1, g2))),
  check_and_time("freqs_tay_g4", "best+psu-key-in-c+srs-in-c",
    get_freqs(d_tay, cat5, group = g1),
    pr_get_freqs(d_tay, cat5, group = g1))
)
options(round2.psu_method = NULL, round2.srs_method = NULL,
  round2.no_fallback = NULL)
undo()

# quantiles_rep_g4 on the best replicate route: Rprof by.self shares.
pat <- pr_build_pattern(d_rep)
options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern", round2.psu_method = "c")
undo <- patch_ns(list(
  .validate_repweights_finite = fast_validate_repweights_finite
))
q <- quote(pr_get_quantiles(d_rep, y1, group = g1))
for (i in 1:3) eval(q)
med <- mark25(x = eval(q))
out <- file.path(tempdir(), "q.prof")
Rprof(out, interval = 0.002)
for (i in 1:30) eval(q)
Rprof(NULL)
sp <- summaryRprof(out)$by.self
sp$est_ms <- sp$self.pct / 100 * med$median_ms
txt <- c(sprintf("case: quantiles_rep_g4, best route, median %.1f ms",
  med$median_ms), utils::capture.output(print(head(sp, 25))))
writeLines(txt, "bench/results/round2-cell-steps-quantiles_rep_g4.txt")
cat(txt, sep = "\n")
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL)
save_results(res, "round2-cell-steps.csv")
