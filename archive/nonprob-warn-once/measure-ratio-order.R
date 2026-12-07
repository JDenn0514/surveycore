# Order of the fallback warning and the zero-denominator error for test-spec
# row 3.3, on develop. Run from the repository root.
devtools::load_all(quiet = TRUE)
source("tests/testthat/helper-test-data.R")
df <- make_survey_data(seed = 42L)
df$zero <- 0
d_z <- as_survey_nonprob(df, weights = wt)
seen <- character(0)
res <- tryCatch(
  withCallingHandlers(
    get_ratios(d_z, y1, zero, min_cell_n = 0L),
    warning = function(w) {
      seen <<- c(seen, class(w)[[1L]])
      invokeRestart("muffleWarning")
    }
  ),
  error = function(e) paste("ERROR:", class(e)[[1L]])
)
cat("warnings before exit:", paste(seen, collapse = " > "), "\n")
cat("result:", if (is.character(res)) res else "no error", "\n")
