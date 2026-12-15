# Generates tests/testthat/fixtures/nonprob-freqs-develop.rds, the fixture
# for the get_freqs() nonprob equivalence test (#389).
#
# The fixture records what get_freqs() returns on a survey_nonprob design
# with no replicate weights, on a fixed source tree. Run it from the root of
# the working tree, against a separate worktree that holds that source tree:
#
#   git worktree add <dir> <base-sha>
#   Rscript data-raw/nonprob-freqs-golden.R <dir> <base-sha>
#
# The package code comes from <dir>. The scenarios come from the current
# tree's tests/testthat/helper-nonprob-freqs.R. The #389 fixture was
# recorded against 6034ebb, before the change, with R/ unchanged. Issue #437
# re-recorded it against the commit that took the n/(n-1) factor from the
# full sample. Issue #448 re-recorded it against the commit that changed the
# deff SRS variance, and only the deff column moved; provenance$base_sha
# names that commit.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) {
  stop(
    "Usage: Rscript data-raw/nonprob-freqs-golden.R <dir> <base-sha>",
    call. = FALSE
  )
}
src_dir <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
base_sha <- args[[2L]]

git <- function(...) {
  out <- suppressWarnings(
    system2("git", c("-C", shQuote(src_dir), ...), stdout = TRUE, stderr = TRUE)
  )
  status <- attr(out, "status")
  if (is.null(status)) {
    status <- 0L
  }
  list(out = out, status = status)
}

# The R/ tree in <dir> must be the base commit's R/ tree, with no changes.
want_sha <- git("rev-parse", base_sha)$out
if (git("diff", "--quiet", base_sha, "--", "R")$status != 0L) {
  stop("R/ in ", src_dir, " differs from ", base_sha, ".", call. = FALSE)
}
if (length(git("status", "--porcelain", "--", "R")$out) > 0L) {
  stop(src_dir, " has uncommitted changes under R/.", call. = FALSE)
}

pkgload::load_all(src_dir, helpers = FALSE, quiet = TRUE)
source("tests/testthat/helper-test-data.R", local = globalenv())
source("tests/testthat/helper-nonprob-freqs.R", local = globalenv())

# The SRS-fallback warning is expected; it is not part of the fixture.
scenarios <- nonprob_freqs_scenarios()
results <- lapply(scenarios, function(f) {
  nonprob_freqs_strip(suppressWarnings(f()))
})

fixture <- list(
  provenance = list(
    base_sha = want_sha,
    r_version = R.version.string,
    created = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  ),
  results = results
)
saveRDS(fixture, "tests/testthat/fixtures/nonprob-freqs-develop.rds")
message("Wrote ", length(results), " scenarios at ", want_sha, ".")
