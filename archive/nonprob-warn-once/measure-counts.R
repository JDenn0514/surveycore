# Counts surveycore_warning_nonprob_srs_fallback per call for the calls in
# measurements.md. Run from the repository root:
#
#   Rscript .surveycore-workspace/runs/2026-12-04-nonprob-warn-once/measure-counts.R
#
# This is a measurement script, not a test. It counts with a calling handler,
# which the test rules forbid in tests/ but which is the plain tool here.

devtools::load_all(quiet = TRUE)
source("tests/testthat/helper-test-data.R")

count_fallback <- function(expr) {
  n <- 0L
  other <- character(0)
  withCallingHandlers(
    expr,
    warning = function(w) {
      if (inherits(w, "surveycore_warning_nonprob_srs_fallback")) {
        n <<- n + 1L
      } else {
        other <<- c(other, class(w)[[1L]])
      }
      invokeRestart("muffleWarning")
    }
  )
  list(n = n, other = paste(unique(other), collapse = ", "))
}

df <- make_survey_data(seed = 42L)
df$f2 <- factor(ifelse(df$y3 == 1L, "yes", "no"))
df$grp <- factor(df$group)
d <- as_survey_nonprob(df, weights = wt)

calls <- list(
  "get_means(d, y1)" = function() get_means(d, y1, min_cell_n = 0L),
  "get_means(d, y1, group = grp)" = function() {
    get_means(d, y1, group = grp, min_cell_n = 0L)
  },
  "get_totals(d, y1, group = grp)" = function() {
    get_totals(d, y1, group = grp, min_cell_n = 0L)
  },
  "get_freqs(d, f2, group = grp)" = function() {
    get_freqs(d, f2, group = grp, min_cell_n = 0L)
  },
  "get_corr(d, c(y1, y2, y3))" = function() {
    get_corr(d, c(y1, y2, y3), min_cell_n = 0L)
  },
  "get_ratios(d, y3, y1, group = grp)" = function() {
    get_ratios(d, y3, y1, group = grp, min_cell_n = 0L)
  },
  "get_quantiles(d, y1)" = function() get_quantiles(d, y1, min_cell_n = 0L),
  "get_quantiles(d, y1, group = grp)" = function() {
    get_quantiles(d, y1, group = grp, min_cell_n = 0L)
  },
  "get_variance(d, c(y1, y2), group = grp)" = function() {
    get_variance(d, c(y1, y2), group = grp, min_cell_n = 0L)
  },
  "get_covariance(d, c(y1, y2, y3))" = function() {
    get_covariance(d, c(y1, y2, y3), min_cell_n = 0L)
  },
  "survey_glm(d, y1 ~ y2 + grp)" = function() survey_glm(d, y1 ~ y2 + grp),
  "get_diffs(d, y1, treats = grp)" = function() {
    get_diffs(d, y1, treats = grp, min_cell_n = 0L)
  },
  "get_t_test(d, y1, by = f2)" = function() {
    get_t_test(d, y1, by = f2, min_cell_n = 0L)
  },
  "get_t_test(d, y1, by = f2, group = grp)" = function() {
    get_t_test(d, y1, by = f2, group = grp, min_cell_n = 0L)
  },
  "get_pairwise(d, y1, by = grp)" = function() {
    get_pairwise(d, y1, by = grp, min_cell_n = 0L)
  },
  "get_effective_n(d, y1, group = grp, method = 'deff')" = function() {
    get_effective_n(d, y1, group = grp, method = "deff", min_cell_n = 0L)
  },
  "get_effective_n(d, y1, group = grp, method = 'kish')" = function() {
    get_effective_n(d, y1, group = grp, method = "kish", min_cell_n = 0L)
  },
  "get_anova(d, y1 ~ y2 + grp)" = function() get_anova(d, y1 ~ y2 + grp),
  "get_anova(fit) LRT" = function() get_anova(fit),
  "get_anova(fit, method = 'Wald')" = function() {
    get_anova(fit, method = "Wald")
  },
  "anova(fit)" = function() stats::anova(fit),
  "get_means(collection of 2, y1)" = function() {
    get_means(coll, y1, min_cell_n = 0L)
  }
)

fit <- suppressWarnings(survey_glm(d, y1 ~ y2 + grp))
coll <- as_survey_collection(a = d, b = d)

rows <- lapply(names(calls), function(nm) {
  res <- tryCatch(
    count_fallback(calls[[nm]]()),
    error = function(e) list(n = NA_integer_, other = conditionMessage(e))
  )
  data.frame(call = nm, fallback = res$n, other = res$other)
})
out <- do.call(rbind, rows)

cat("R:", R.version.string, "\n")
cat("commit:", system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE))
cat("\n\n")
print(out, row.names = FALSE, right = FALSE)
