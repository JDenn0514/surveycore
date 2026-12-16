# Prints the CSV results in bench/results/ as markdown tables for
# plans/speed-profile.md.
#   Rscript bench/10-tables.R
md <- function(df) {
  df[] <- lapply(df, function(x) {
    if (is.numeric(x)) {
      format(signif(x, 3), big.mark = ",", scientific = FALSE, trim = TRUE)
    } else {
      x
    }
  })
  cat("|", paste(names(df), collapse = " | "), "|\n")
  cat("|", paste(rep("---", ncol(df)), collapse = " | "), "|\n")
  for (i in seq_len(nrow(df))) {
    cat("|", paste(df[i, ], collapse = " | "), "|\n")
  }
  cat("\n")
}
for (f in c(
  "real-data",
  "scaling",
  "anova-replicate",
  "prototype-recvar",
  "prototype-end-to-end",
  "prototype-replicate",
  "prototype-grouping-codes",
  "real-data-agreement"
)) {
  cat("##", f, "\n\n")
  md(read.csv(file.path("bench/results", paste0(f, ".csv"))))
}
