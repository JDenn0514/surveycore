# Fast test loop: every test file except those that open with a file-level
# skip_on_cran().
#
# Usage: Rscript .claude/scripts/test-fast.R [reporter]
#
# Why a script: `NOT_CRAN=false testthat::test_local()` also skips those
# files, but testthat 3.3 then rewrites their _snaps/*.md with no
# snapshots, which deletes the file. A file that the filter leaves out is
# not opened, so its snapshots stay as they are.

Sys.setenv(NOT_CRAN = "false")

reporter <- commandArgs(trailingOnly = TRUE)[1]
if (is.na(reporter)) {
  reporter <- NULL
}

files <- list.files(
  "tests/testthat",
  pattern = "^test-.*\\.R$",
  full.names = TRUE
)
skips_file <- vapply(
  files,
  function(f) any(grepl("^skip_on_cran\\(\\)", readLines(f, warn = FALSE))),
  logical(1)
)
keep <- sub("^test-(.*)\\.R$", "\\1", basename(files[!skips_file]))
filter <- paste0(
  "^(",
  paste(gsub("([.+])", "\\\\\\1", keep), collapse = "|"),
  ")$"
)

cat(sprintf(
  "test-fast: %d files, %d left out (file-level skip_on_cran())\n",
  length(keep),
  sum(skips_file)
))

# A warning that no expect_warning() catches ends the run with an error
# (#374): the suite raises none. The run waits for the machine-wide R job
# lock, so two sessions do not run their test workers at once.
source(".claude/scripts/r-job-lock.R")
with_r_job_lock(
  "test-fast",
  testthat::test_local(
    filter = filter,
    reporter = reporter,
    stop_on_warning = TRUE
  )
)
