# Round-2 baseline: today's time, memory and profile of the nine main
# analysis functions on the 1e5-row Taylor and 80-replicate designs, plus a
# 1,000-row design that shows the fixed cost of one call.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/11-baseline.R
#
# Writes bench/results/round2-baseline.csv and
# bench/results/round2-profile-<case>.txt.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")

small_df <- make_big(1000L, n_strata = 20L, n_rep = 80L)
s_tay <- sc_taylor_big(small_df)

fit_tay <- survey_glm(d_tay, y2 ~ y3 + g1 + g2)
fit_rep <- survey_glm(d_rep, y2 ~ y3 + g1 + g2)

cases <- list(
  means_tay = quote(get_means(d_tay, y1)),
  means_tay_g24 = quote(get_means(d_tay, y1, group = c(g1, g2))),
  means_rep = quote(get_means(d_rep, y1)),
  means_rep_g24 = quote(get_means(d_rep, y1, group = c(g1, g2))),
  totals_tay = quote(get_totals(d_tay, y1)),
  totals_tay_g24 = quote(get_totals(d_tay, y1, group = c(g1, g2))),
  totals_rep_g24 = quote(get_totals(d_rep, y1, group = c(g1, g2))),
  ratios_tay = quote(get_ratios(d_tay, y1, y2)),
  ratios_tay_g24 = quote(get_ratios(d_tay, y1, y2, group = c(g1, g2))),
  ratios_rep_g24 = quote(get_ratios(d_rep, y1, y2, group = c(g1, g2))),
  freqs_tay = quote(get_freqs(d_tay, cat5)),
  freqs_tay_g4 = quote(get_freqs(d_tay, cat5, group = g1)),
  freqs_rep = quote(get_freqs(d_rep, cat5)),
  freqs_rep_g4 = quote(get_freqs(d_rep, cat5, group = g1)),
  quantiles_tay = quote(get_quantiles(d_tay, y1)),
  quantiles_tay_g4 = quote(get_quantiles(d_tay, y1, group = g1)),
  quantiles_rep = quote(get_quantiles(d_rep, y1)),
  quantiles_rep_g4 = quote(get_quantiles(d_rep, y1, group = g1)),
  corr_tay = quote(get_corr(d_tay, c(y1, y2, y3))),
  corr_tay_g4 = quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
  corr_rep = quote(get_corr(d_rep, c(y1, y2, y3))),
  diffs_tay = quote(get_diffs(d_tay, y1, treats = g2)),
  diffs_rep = quote(get_diffs(d_rep, y1, treats = g2)),
  glm_tay = quote(survey_glm(d_tay, y2 ~ y3 + g1 + g2)),
  glm_rep = quote(survey_glm(d_rep, y2 ~ y3 + g1 + g2)),
  anova_tay = quote(get_anova(fit_tay)),
  anova_rep = quote(get_anova(fit_rep)),
  means_small = quote(get_means(s_tay, y1)),
  means_small_g24 = quote(get_means(s_tay, y1, group = c(g1, g2))),
  freqs_small = quote(get_freqs(s_tay, cat5))
)

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 0L) {
  cases <- cases[args]
}
do_profile <- !identical(Sys.getenv("ROUND2_PROFILE"), "0")

res <- NULL
for (nm in names(cases)) {
  expr <- cases[[nm]]
  t1 <- system.time(suppressWarnings(eval(expr)))[["elapsed"]]
  b <- suppressWarnings(mark25(eval(expr)))
  b$label <- nm
  b$rows <- if (grepl("small", nm)) 1000L else N_ROWS
  res <- rbind(res, b)
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  if (do_profile) {
    reps <- max(3L, min(40L, ceiling(4 / max(t1, 1e-3))))
    out <- file.path(tempdir(), paste0(nm, ".prof"))
    Rprof(out, interval = 0.002, memory.profiling = FALSE)
    for (i in seq_len(reps)) {
      suppressWarnings(eval(expr))
    }
    Rprof(NULL)
    sp <- summaryRprof(out)
    tot <- sp$by.total
    tot$fn <- rownames(tot)
    self <- sp$by.self
    self$fn <- rownames(self)
    txt <- c(
      paste0("case: ", nm, "  expr: ", deparse(expr)),
      paste0("median ms: ", round(b$median_ms, 1), "; profiled ", reps),
      "",
      "--- by total (top 40) ---",
      utils::capture.output(print(
        utils::head(tot[, c("fn", "total.pct", "self.pct")], 40),
        row.names = FALSE
      )),
      "",
      "--- by self (top 20) ---",
      utils::capture.output(print(
        utils::head(self[, c("fn", "self.pct")], 20),
        row.names = FALSE
      ))
    )
    writeLines(
      txt,
      file.path("bench/results", paste0("round2-profile-", nm, ".txt"))
    )
  }
}
write_results(res, "round2-baseline.csv")
cat("Done.\n")
