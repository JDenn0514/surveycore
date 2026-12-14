# Summarises a model-family result file: status counts per output, and the
# non-agreeing rows with no known-cause label grouped by design x output.
# Usage: Rscript plans/survey-parity/scripts/models_summary.R <family>
#          [outputs comma-separated] [variant]
a <- commandArgs(trailingOnly = TRUE)
r <- read.csv(file.path(
  "plans",
  "survey-parity",
  "results",
  paste0(a[1], ".csv")
))
if (length(a) >= 2 && a[2] != "*") {
  r <- r[r$output %in% strsplit(a[2], ",")[[1]], ]
}
if (length(a) >= 3) {
  r <- r[r$variant == a[3], ]
}
print(table(r$output, r$status))
x <- r[r$status != "agrees" & !grepl("cause=", r$note), ]
cat("\nUnlabelled non-agreeing rows:", nrow(x), "\n")
if (nrow(x)) {
  x$ds <- paste(x$design, x$subset, x$variant, sep = "/")
  print(table(x$design, x$output))
  cat("\nBy variant:\n")
  print(table(x$variant, x$output))
  cat("\nBy subset:\n")
  print(table(x$subset, x$output))
}
