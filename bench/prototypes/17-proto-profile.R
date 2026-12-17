# Profiles the round-2 prototypes, to show what is left after the engine.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/17-proto-profile.R
# Writes bench/results/round2-proto-profile-<case>.txt.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

cases <- list(
  means_tay = quote(pr_get_means(d_tay, y1)),
  means_tay_g24 = quote(pr_get_means(d_tay, y1, group = c(g1, g2))),
  means_rep_g24 = quote(pr_get_means(d_rep, y1, group = c(g1, g2))),
  freqs_tay_g4 = quote(pr_get_freqs(d_tay, cat5, group = g1)),
  quantiles_tay_g4 = quote(pr_get_quantiles(d_tay, y1, group = g1)),
  quantiles_rep_g4 = quote(pr_get_quantiles(d_rep, y1, group = g1))
)
for (nm in names(cases)) {
  expr <- cases[[nm]]
  out <- file.path(tempdir(), "p.prof")
  Rprof(out, interval = 0.002)
  for (i in 1:20) eval(expr)
  Rprof(NULL)
  sp <- summaryRprof(out)$by.total
  drop <- c("\"eval\"", "\"FUN\"", "\"lapply\"", "\"vapply\"", "\"do.call\"")
  sp <- sp[!rownames(sp) %in% drop, 1:2]
  txt <- c(paste("case:", nm), utils::capture.output(print(head(sp, 30))))
  writeLines(txt, file.path("bench/results",
    paste0("round2-proto-profile-", nm, ".txt")))
  cat(txt[1:12], sep = "\n")
}
