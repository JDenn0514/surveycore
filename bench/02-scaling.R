# Shows how time grows with the number of rows, on synthetic designs with
# 300 strata and 10 PSUs in each stratum (3,000 PSUs).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/02-scaling.R
#
# Replicate designs stop at 2.5e5 rows x 80 replicates. A 1e6 x 80 design is
# 640 MB per copy, and surveycore makes two copies per call (the row subset
# and as.matrix()), which is more than this machine can hold next to a
# parallel test run.
source("bench/setup.R")

res <- list()
add <- function(x) assign("res", c(res, list(x)), envir = globalenv())

for (n in c(1e4, 1e5, 1e6)) {
  cat("\n==== Taylor n =", n, "====\n")
  df <- make_big(n)
  it <- if (n >= 1e6) 3L else 10L
  d <- sc_taylor_big(df)
  s <- sv_taylor_big(df)
  add(pair(
    "as_survey",
    "taylor",
    n,
    sc_taylor_big(df),
    sv_taylor_big(df),
    max_iter = it
  ))
  add(pair(
    "get_means",
    "taylor",
    n,
    get_means(d, y1),
    svymean(~y1, s, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "get_means",
    "taylor by g1 (4)",
    n,
    get_means(d, y1, group = g1),
    svyby(~y1, ~g1, s, svymean, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "get_means",
    "taylor by g1 x g2 (24)",
    n,
    get_means(d, y1, group = c(g1, g2)),
    svyby(~y1, ~ g1 + g2, s, svymean, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "get_totals",
    "taylor",
    n,
    get_totals(d, y2),
    svytotal(~y2, s),
    max_iter = it
  ))
  add(pair(
    "get_freqs",
    "taylor cat5",
    n,
    get_freqs(d, cat5),
    svymean(~cat5, s),
    max_iter = it
  ))
  add(pair(
    "get_quantiles",
    "taylor",
    n,
    get_quantiles(d, y2),
    svyquantile(~y2, s, c(0.25, 0.5, 0.75)),
    max_iter = it
  ))
  add(pair(
    "get_corr",
    "taylor 3 vars",
    n,
    get_corr(d, c(y1, y2, y3)),
    svyvar(~ y1 + y2 + y3, s, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "survey_glm",
    "taylor gaussian",
    n,
    survey_glm(d, y2 ~ y3 + g1 + g2),
    svyglm(y2 ~ y3 + g1 + g2, s),
    max_iter = it
  ))
  rm(d, s, df)
  gc(verbose = FALSE)
}

for (n in c(1e4, 1e5, 2.5e5)) {
  cat("\n==== Replicate n =", n, "x 80 ====\n")
  df <- make_big(n, n_rep = 80L)
  it <- if (n >= 2.5e5) 3L else 10L
  d <- sc_rep(df, wt)
  s <- sv_rep(df, "wt")
  add(pair(
    "as_survey_replicate",
    "80 reps",
    n,
    sc_rep(df, wt),
    sv_rep(df, "wt"),
    max_iter = it
  ))
  add(pair(
    "get_means",
    "80 reps",
    n,
    get_means(d, y1),
    svymean(~y1, s, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "get_means",
    "80 reps by g1 (4)",
    n,
    get_means(d, y1, group = g1),
    svyby(~y1, ~g1, s, svymean, na.rm = TRUE),
    max_iter = it
  ))
  add(pair(
    "get_freqs",
    "80 reps cat5",
    n,
    get_freqs(d, cat5),
    svymean(~cat5, s),
    max_iter = it
  ))
  add(pair(
    "get_quantiles",
    "80 reps",
    n,
    get_quantiles(d, y2),
    svyquantile(~y2, s, c(0.25, 0.5, 0.75)),
    max_iter = it
  ))
  add(pair(
    "survey_glm",
    "80 reps gaussian",
    n,
    survey_glm(d, y2 ~ y3 + g1 + g2),
    svyglm(y2 ~ y3 + g1 + g2, s),
    max_iter = it
  ))
  rm(d, s, df)
  gc(verbose = FALSE)
}

res <- do.call(rbind, res)
write_results(res, "scaling.csv")
cat("\nDone.\n")
print(res, digits = 3, row.names = FALSE)
