# Prints the non-agreeing rows of a model family that carry no cause label.
# Usage: Rscript plans/survey-parity/scripts/models_unlabelled.R <family>
a <- commandArgs(trailingOnly = TRUE)
r <- read.csv(file.path(
  "plans",
  "survey-parity",
  "results",
  paste0(a[1], ".csv")
))
x <- r[
  r$status != "agrees" &
    r$status != "not_applicable" &
    !grepl("cause=", r$note),
]
for (i in seq_len(nrow(x))) {
  cat(
    x$fun[i],
    x$variant[i],
    x$design[i],
    x$subset[i],
    x$output[i],
    x$status[i],
    signif(x$diff[i], 3),
    substr(x$detail[i], 1, 160),
    "|",
    substr(x$warnings[i], 1, 120),
    "\n"
  )
}
cat(nrow(x), "rows\n")
