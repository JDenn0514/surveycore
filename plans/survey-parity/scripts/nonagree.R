# Lists the non-agreeing rows of a family, leaving out the root causes
# already explained. Usage:
#   Rscript plans/survey-parity/scripts/nonagree.R <family> [all]
# With "all", the known causes are kept.
a <- commandArgs(trailingOnly = TRUE)
r <- read.csv(file.path(
  "plans",
  "survey-parity",
  "results",
  paste0(a[1], ".csv")
))
x <- r[r$status != "agrees", ]
if (!(length(a) >= 2 && a[2] == "all")) {
  known <- grepl("^CAL_", x$design) &
    x$output %in% c("ci_low", "ci_high") |
    x$design == "NP_boot" |
    x$design %in%
      c("TP_approx", "TP_simple") &
      x$subset != "dom_empty" &
      x$subset != "dom_one" |
    x$design == "T_multi_fpc2" |
    x$subset == "dom_empty"
  x <- x[!known, ]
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
    substr(x$detail[i], 1, 200),
    "|",
    substr(x$warnings[i], 1, 90),
    "\n"
  )
}
cat(nrow(x), "rows\n")
