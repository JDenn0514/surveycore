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

# Is the process named in an owner line still running? TRUE if it runs,
# FALSE if it is gone, NA if the line gives no PID or the check failed.
# r-job-lock.sh explains why Windows reads winpid= and not pid=.
r_job_lock_owner_alive <- function(owner) {
  on_windows <- identical(.Platform$OS.type, "windows")
  field <- if (on_windows) "winpid" else "pid"
  hit <- regmatches(owner, regexec(paste0(" ", field, "=([0-9]+)"), owner))
  pid <- if (length(hit) > 0 && length(hit[[1]]) == 2) hit[[1]][2] else ""
  if (!nzchar(pid)) {
    return(NA)
  }
  if (on_windows) {
    filter <- shQuote(paste("PID eq", pid))
    args <- c("/FI", filter, "/FO", "CSV", "/NH")
    out <- tryCatch(
      system2("tasklist", args, stdout = TRUE, stderr = FALSE),
      error = function(e) NULL
    )
    if (is.null(out) || !is.null(attr(out, "status"))) {
      return(NA)
    }
    if (any(grepl(paste0("\"", pid, "\""), out, fixed = TRUE))) {
      return(TRUE)
    }
    if (any(startsWith(out, "INFO:"))) {
      return(FALSE)
    }
    return(NA)
  }
  status <- system2("ps", c("-p", pid), stdout = FALSE, stderr = FALSE)
  identical(as.integer(status), 0L)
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
  told <- FALSE
  while (!dir.create(dir, showWarnings = FALSE)) {
    owner_file <- file.path(dir, "owner")
    owner <- if (file.exists(owner_file)) {
      paste(readLines(owner_file, warn = FALSE), collapse = " ")
    } else {
      "?"
    }
    age <- difftime(Sys.time(), file.mtime(dir), units = "mins")
    age_min <- as.numeric(age)
    if (!is.na(age_min) && age_min > stale_min) {
      if (isTRUE(r_job_lock_owner_alive(owner))) {
        if (!told) {
          message(
            "r-job-lock: the lock is older than ",
            stale_min,
            " min, but its owner is still running; waiting"
          )
          told <- TRUE
        }
      } else {
        message(
          "r-job-lock: removing a lock older than ",
          stale_min,
          " min whose owner is not running: ",
          owner
        )
        unlink(dir, recursive = TRUE)
        next
      }
    }
    if (waited %% 300 == 0) {
      message("r-job-lock: waiting for ", owner, " (lock: ", dir, ")")
    }
    Sys.sleep(15)
    waited <- waited + 15
  }
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  # On Windows R's own PID is the Windows PID, so it is also winpid=.
  pid_fields <- sprintf("pid=%d", Sys.getpid())
  if (identical(.Platform$OS.type, "windows")) {
    pid_fields <- sprintf("pid=%d winpid=%d", Sys.getpid(), Sys.getpid())
  }
  writeLines(
    sprintf(
      "%s %s %s %s",
      label,
      pid_fields,
      format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
      getwd()
    ),
    file.path(dir, "owner")
  )
  Sys.setenv(SURVEYCORE_R_JOB_LOCK_HELD = "1")
  on.exit(Sys.unsetenv("SURVEYCORE_R_JOB_LOCK_HELD"), add = TRUE)
  expr
}
