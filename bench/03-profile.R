# Profiles the slowest calls with Rprof and prints where the time goes.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/03-profile.R [case ...]
#
# With no arguments it profiles every case. Output goes to
# bench/results/profile-<case>.txt.
source("bench/setup.R")

d_nh <- sc_taylor_nh()
nh_rep_df <- add_repweights(sv_taylor_nh(), nh, n_rep = 80L)
r_nh <- sc_rep(nh_rep_df, wtint2yr)

nh_cc <- nh[
  stats::complete.cases(nh[, c("bpxsy1", "ridageyr", "race_f", "gender_f")]),
]
d_cc <- as_survey(
  nh_cc,
  ids = sdmvpsu,
  weights = wtint2yr,
  strata = sdmvstra,
  nest = TRUE
)
fit_cc <- survey_glm(d_cc, bpxsy1 ~ ridageyr + race_f + gender_f)

set.seed(3)
nh$psu_u <- nh$sdmvstra * 10 + nh$sdmvpsu
nh$in2 <- runif(nrow(nh)) < ifelse(nh$riagendr == 1, 0.5, 0.3)
nh$p1 <- 1 / nh$wtint2yr
ph1 <- as_survey(nh, ids = psu_u, probs = p1, strata = sdmvstra)
tp <- as_survey_twophase(ph1, strata2 = riagendr, subset = in2)

big <- make_big(1e6)
d_big <- sc_taylor_big(big)

cases <- list(
  means = quote(get_means(d_nh, bpxsy1)),
  means_by = quote(get_means(d_nh, bpxsy1, group = c(race_f, gender_f))),
  freqs = quote(get_freqs(d_nh, race_f)),
  quantiles = quote(get_quantiles(d_nh, bpxsy1)),
  ratios = quote(get_ratios(d_nh, bpxsy1, bpxdi1)),
  corr = quote(get_corr(d_nh, c(bpxsy1, bpxdi1, bpxpls))),
  diffs = quote(get_diffs(d_nh, bpxsy1, treats = gender_f)),
  glm = quote(survey_glm(d_cc, bpxsy1 ~ ridageyr + race_f + gender_f)),
  anova_lrt = quote(get_anova(fit_cc)),
  glm_rep = quote(survey_glm(r_nh, bpxsy1 ~ ridageyr + race_f + gender_f)),
  means_rep_by = quote(get_means(r_nh, bpxsy1, group = race_f)),
  means_twophase = quote(get_means(tp, bpxsy1)),
  big_means = quote(get_means(d_big, y1)),
  big_means_by = quote(get_means(d_big, y1, group = c(g1, g2))),
  big_glm = quote(survey_glm(d_big, y2 ~ y3 + g1 + g2))
)

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 0L) {
  cases <- cases[args]
}

for (nm in names(cases)) {
  expr <- cases[[nm]]
  t1 <- system.time(eval(expr))[["elapsed"]]
  reps <- max(3L, min(60L, ceiling(3 / max(t1, 1e-3))))
  out <- file.path(tempdir(), paste0(nm, ".prof"))
  Rprof(out, interval = 0.002, memory.profiling = FALSE)
  for (i in seq_len(reps)) {
    eval(expr)
  }
  Rprof(NULL)
  sp <- summaryRprof(out)
  tot <- sp$by.total
  tot$fn <- rownames(tot)
  tot <- tot[, c("fn", "total.pct", "total.time", "self.pct")]
  self <- sp$by.self
  self$fn <- rownames(self)
  self <- self[, c("fn", "self.pct", "self.time")]
  txt <- c(
    paste0("case: ", nm, "  expr: ", deparse(expr)),
    paste0(
      "one call: ",
      round(t1 * 1000, 1),
      " ms; profiled ",
      reps,
      " calls; sampled ",
      round(sp$sampling.time, 2),
      " s"
    ),
    "",
    "--- by total (top 45) ---",
    utils::capture.output(print(utils::head(tot, 45), row.names = FALSE)),
    "",
    "--- by self (top 25) ---",
    utils::capture.output(print(utils::head(self, 25), row.names = FALSE))
  )
  dir.create("bench/results", showWarnings = FALSE)
  writeLines(txt, file.path("bench/results", paste0("profile-", nm, ".txt")))
  cat(txt[1:2], sep = "\n")
}
cat("Done.\n")
