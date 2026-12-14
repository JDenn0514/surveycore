# Status counts and cause-label counts for the model families.
# Usage: Rscript plans/survey-parity/scripts/models_causes.R [family ...]
a <- commandArgs(trailingOnly = TRUE)
if (!length(a)) {
  a <- c("glm", "diffs", "ttest", "anova")
}
for (fam in a) {
  r <- read.csv(file.path(
    "plans",
    "survey-parity",
    "results",
    paste0(fam, ".csv")
  ))
  cat("\n==", fam, ":", nrow(r), "rows\n")
  print(table(r$fun, r$status))
  cause <- ifelse(grepl("cause=", r$note), sub(".*cause=", "", r$note), "")
  bad <- r$status != "agrees"
  x <- sort(table(substr(cause[bad], 1, 70)), decreasing = TRUE)
  cat(
    sprintf(
      "%6d  %s\n",
      as.vector(x),
      ifelse(names(x) == "", "(no label: not_applicable)", names(x))
    ),
    sep = ""
  )
}
