# Writes the shape table of plans/survey-parity/twophase-sweep.md from the
# sweep's cell file, as markdown on standard output.
#
# Run from the package root, after sweep-twophase.R:
#   Rscript plans/survey-parity/scripts/sweep-twophase-table.R [cells.csv]
#
# One row per shape: the whole-sample get_means() SE on both sides, their
# difference, how many of the 6 get_means() and get_totals() cells match,
# and the cause of the whole-sample get_means() cell.

args <- commandArgs(trailingOnly = TRUE)
path <- if (length(args) > 0L) {
  args[[1L]]
} else {
  "plans/survey-parity/results/twophase-sweep-cells.csv"
}
cells <- utils::read.csv(path, stringsAsFactors = FALSE)
cells$issue[is.na(cells$issue)] <- ""

mt <- cells[cells$fun %in% c("get_means", "get_totals"), ]
n_match <- tapply(mt$status == "match", mt$shape, sum)
whole <- cells[cells$fun == "get_means" & cells$subset == "whole", ]

blocks <- c("A", "W", "N", "B", "S", "L1", "L2", "L3")
whole <- whole[order(match(whole$block, blocks), whole$shape), ]

fmt <- function(v) ifelse(is.na(v), "", format(v, digits = 8, trim = TRUE))
fmt_one <- function(v) vapply(v, fmt, "")
diff <- ifelse(
  is.na(whole$se_rel),
  "",
  sprintf("%+.2f%%", 100 * whole$se_rel)
)

cat(
  "| Block | Shape | sc SE | sv SE | Difference | Means and totals | ",
  "Cause | Issue |\n",
  "|---|---|---|---|---|---|---|---|\n",
  sep = ""
)
cat(
  sprintf(
    "| %s | %s | %s | %s | %s | %d of 6 | %s | %s |\n",
    whole$block,
    whole$shape,
    fmt_one(whole$sc_se),
    fmt_one(whole$sv_se),
    diff,
    as.integer(n_match[whole$shape]),
    whole$cause,
    whole$issue
  ),
  sep = ""
)
