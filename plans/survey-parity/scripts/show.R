# Prints the result rows of one family for a design/subset/variant filter.
# Usage:
#   Rscript scripts/show.R <family> <design> <subset> [variant]
a <- commandArgs(trailingOnly = TRUE)
r <- read.csv(file.path(
  "plans",
  "survey-parity",
  "results",
  paste0(a[1], ".csv")
))
v <- if (length(a) >= 4) a[4] else NULL
x <- r[(a[2] == "*" | r$design == a[2]) & (a[3] == "*" | r$subset == a[3]), ]
if (!is.null(v)) {
  x <- x[x$variant == v, ]
}
for (i in seq_len(nrow(x))) {
  cat(
    x$design[i],
    x$subset[i],
    x$variant[i],
    x$lonely[i],
    x$output[i],
    x$status[i],
    signif(x$diff[i], 3),
    substr(x$detail[i], 1, 260),
    "|",
    x$warnings[i],
    "\n"
  )
}
