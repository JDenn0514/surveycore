# The R side of .claude/scripts/r-job-lock.sh: the same lock directory, so
# test-fast.R and run-gates.sh wait for each other across
# sessions and worktrees. Read r-job-lock.sh for why.
#
# Usage, from a script run at the package root:
#   source(".claude/scripts/r-job-lock.R")
#   with_r_job_lock("test-fast", testthat::test_local(...))

r_job_lock_dir <- function() {
  dir <- Sys.getenv("SURVEYCORE_R_JOB_LOCK")
  if (nzchar(dir)) {
    return(dir)
  }
  base <- Sys.getenv("USERPROFILE", Sys.getenv("HOME"))
  file.path(base, ".cache", "surveycore", "r-job.lock")
}

with_r_job_lock <- function(label, expr) {
  if (
    nzchar(Sys.getenv("SURVEYCORE_R_JOB_LOCK_HELD")) ||
      identical(Sys.getenv("CI"), "true")
  ) {
    return(expr)
  }
  dir <- r_job_lock_dir()
  stale_env <- Sys.getenv("SURVEYCORE_R_JOB_LOCK_STALE_MIN", "90")
  stale_min <- as.numeric(stale_env)
  dir.create(dirname(dir), recursive = TRUE, showWarnings = FALSE)
  waited <- 0
  while (!dir.create(dir, showWarnings = FALSE)) {
    owner_file <- file.path(dir, "owner")
    owner <- if (file.exists(owner_file)) {
      readLines(owner_file, warn = FALSE)
    } else {
      "?"
    }
    age <- difftime(Sys.time(), file.mtime(dir), units = "mins")
    age_min <- as.numeric(age)
    if (!is.na(age_min) && age_min > stale_min) {
      message(
        "r-job-lock: removing a lock older than ",
        stale_min,
        " min: ",
        owner
      )
      unlink(dir, recursive = TRUE)
      next
    }
    if (waited %% 300 == 0) {
      message("r-job-lock: waiting for ", owner)
    }
    Sys.sleep(15)
    waited <- waited + 15
  }
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  writeLines(
    sprintf(
      "%s pid=%d %s %s",
      label,
      Sys.getpid(),
      format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
      getwd()
    ),
    file.path(dir, "owner")
  )
  Sys.setenv(SURVEYCORE_R_JOB_LOCK_HELD = "1")
  on.exit(Sys.unsetenv("SURVEYCORE_R_JOB_LOCK_HELD"), add = TRUE)
  expr
}
