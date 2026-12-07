# Counts the warnings of one full devtools::test() run by source, for the
# CLAUDE.md test warning baseline (spec.md §Documentation contracts).
#
# Usage, from any directory (no LANG / LC_ALL on Windows):
#
#   Rscript measure-baseline.R <package dir> <output prefix>
#
# testthat turns each uncaught warning into an expectation_warning and drops
# the original class, so the script classifies by message text:
#
#   glm          "contrasts dropped"
#   srs_fallback "for correct SEs" (the "i" bullet of
#                surveycore_warning_nonprob_srs_fallback; the conversion
#                warning, surveycore_warning_nonprob_srs_conversion, shares
#                the head line but not this bullet)
#   small_cell   the class surveycore_warning_small_cell, matched by its
#                two message forms (11 emitting sites in R/ at 1c726d3 and
#                34b8382):
#                - "AAPOR guidance" (10 sites: every get_*() but get_diffs())
#                - "observation(s) (threshold: N)" (get_diffs(),
#                  R/analysis-diffs-helpers.R). The bare "(threshold: " is
#                  not enough: R/glm-anova.R uses it in another warning.
#   others       everything else
#
# The four figures must sum to the run's WARN total; the script checks it.
#
# Re-classify saved CSVs without a new suite run (BLOCK B-1 fix):
#
#   Rscript measure-baseline.R --reclassify <warnings.csv> [...]

classify <- function(m) {
  if (grepl("contrasts dropped", m, fixed = TRUE)) {
    return("glm")
  }
  if (grepl("for correct SEs", m, fixed = TRUE)) {
    return("srs_fallback")
  }
  if (
    grepl("AAPOR guidance", m, fixed = TRUE) ||
      grepl("observations? \\(threshold: [0-9]+\\)", m)
  ) {
    return("small_cell")
  }
  "others"
}
levs <- c("glm", "srs_fallback", "small_cell", "others")

args <- commandArgs(trailingOnly = TRUE)

if (identical(args[[1L]], "--reclassify")) {
  for (f in args[-1L]) {
    w <- utils::read.csv(f, stringsAsFactors = FALSE)
    src <- vapply(w$message, classify, character(1L), USE.NAMES = FALSE)
    counts <- table(factor(src, levels = levs))
    cat("\n", basename(f), " rows:", nrow(w), "\n")
    print(counts)
    cat("sum of four:", sum(counts), "\n")
  }
  quit(save = "no")
}

pkg <- normalizePath(args[[1L]], winslash = "/")
out <- args[[2L]]

res <- devtools::test(pkg = pkg)

rows <- list()
for (t in res) {
  for (e in t$results) {
    if (inherits(e, "expectation_warning")) {
      rows[[length(rows) + 1L]] <- data.frame(
        file = t$file,
        test = t$test,
        message = gsub("\\s+", " ", conditionMessage(e)),
        stringsAsFactors = FALSE
      )
    }
  }
}
w <- do.call(rbind, rows)

w$source <- vapply(w$message, classify, character(1L), USE.NAMES = FALSE)

df <- as.data.frame(res)
total_warn <- sum(df$warning)
counts <- table(factor(
  w$source,
  levels = c("glm", "srs_fallback", "small_cell", "others")
))

cat("\n==== BASELINE MEASUREMENT ====\n")
cat("package dir:", pkg, "\n")
cat("R:", R.version.string, "\n")
cat("OS:", utils::sessionInfo()$running, "\n")
cat(
  "surveytidy installed:", requireNamespace("surveytidy", quietly = TRUE),
  " srr installed:", requireNamespace("srr", quietly = TRUE), "\n"
)
cat(
  "failed:", sum(df$failed), " errors:", sum(df$error),
  " skipped:", sum(df$skipped),
  " passed:", sum(df$nb) - sum(df$failed) - sum(df$warning) - sum(df$skipped),
  "\n"
)
print(counts)
cat("sum of four:", sum(counts), " WARN total (as.data.frame):", total_warn,
    " expectation_warning objects:", nrow(w), "\n")
cat("sum check:", sum(counts) == total_warn, "\n")

utils::write.csv(w, paste0(out, "-warnings.csv"), row.names = FALSE)
oth <- w[w$source == "others", ]
oth$head <- substr(oth$message, 1L, 90L)
cat("\n-- others by file --\n")
print(sort(table(oth$file), decreasing = TRUE))
cat("\n-- srs_fallback by file/test --\n")
print(table(paste(w$file, w$test, sep = " :: ")[w$source == "srs_fallback"]))
