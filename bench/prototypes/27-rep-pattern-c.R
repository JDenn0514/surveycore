# Round-2 prototype: replicate-pattern compression with the C dense sums
# (group_sums) for the pattern x cell totals, and the pattern build with
# the C check (pattern_check).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/27-rep-pattern-c.R
# Writes bench/results/round2-rep-pattern-c.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")

build_rep <- function() {
  as_survey_replicate(big_df, weights = wt, repweights = starts_with("rep_"),
    type = "bootstrap", mse = TRUE)
}
pat_r <- pr_build_pattern(d_rep)
options(round2.pattern_check = "c")
pat <- pr_build_pattern(d_rep)
stopifnot(identical(pat, pat_r))
# A design that breaks the pattern: one replicate weight moved by 1e-6.
d_bad <- d_rep
bad <- d_bad@data
bad$rep_7[5L] <- bad$rep_7[5L] * (1 + 1e-6)
d_bad@data <- bad
stopifnot(is.null(pr_build_pattern(d_bad)))
build <- mark25(
  as_survey_replicate = build_rep(),
  pattern_only_c_check = pr_build_pattern(d_rep),
  as_survey_replicate_plus_pattern_c_check = {
    d <- build_rep()
    pr_build_pattern(d)
  }
)
build$case <- "build"
build$idea <- build$label
build$max_rel_diff <- NA_real_
print(build, digits = 4, row.names = FALSE)

options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern", round2.psu_method = "c",
  round2.no_fallback = TRUE)
undo <- patch_ns(list(
  .validate_repweights_finite = fast_validate_repweights_finite
))
idea <- "engine+pattern+c-sums"
res <- rbind(
  build,
  check_and_time("means_rep", idea, get_means(d_rep, y1),
    pr_get_means(d_rep, y1)),
  check_and_time("means_rep_g24", idea,
    get_means(d_rep, y1, group = c(g1, g2)),
    pr_get_means(d_rep, y1, group = c(g1, g2))),
  check_and_time("freqs_rep", idea, get_freqs(d_rep, cat5),
    pr_get_freqs(d_rep, cat5)),
  check_and_time("freqs_rep_g4", idea, get_freqs(d_rep, cat5, group = g1),
    pr_get_freqs(d_rep, cat5, group = g1)),
  check_and_time("totals_rep_g24", idea,
    get_totals(d_rep, y1, group = c(g1, g2)),
    pr_get_totals(d_rep, y1, group = c(g1, g2))),
  check_and_time("ratios_rep_g24", idea,
    get_ratios(d_rep, y1, y2, group = c(g1, g2)),
    pr_get_ratios(d_rep, y1, y2, group = c(g1, g2))),
  check_and_time("quantiles_rep", idea, get_quantiles(d_rep, y1),
    pr_get_quantiles(d_rep, y1)),
  check_and_time("quantiles_rep_g4", idea,
    get_quantiles(d_rep, y1, group = g1),
    pr_get_quantiles(d_rep, y1, group = g1))
)
undo()
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL,
  round2.no_fallback = NULL, round2.pattern_check = NULL)
save_results(res, "round2-rep-pattern-c.csv")
