# Lint R files and report only the lints on the lines that changed since a
# base commit. The lint CI job (.github/workflows/lint.yaml) and gate 0 of
# .claude/scripts/run-gates.sh both run this script, so the two cannot
# drift apart.
#
# Usage:
#   Rscript .claude/scripts/lint-changed.R <base> <file> [<file> ...]
#
# <base> is a commit, normally the merge base with develop. The script
# compares each file in the working tree with <base>, so uncommitted edits
# count. A file that git does not track counts as changed on every line.
# Lints on older lines of the same file do not count: the repository is
# not clean under lintr.
#
# Output: one line per lint. Under GitHub Actions each line is an ::error
# annotation. Exit status 1 when any lint is on a changed line.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2L) {
  cat("usage: lint-changed.R <base> <file> [<file> ...]\n")
  quit(status = 2L)
}
base <- args[[1L]]
files <- args[-1L]
on_ci <- identical(Sys.getenv("GITHUB_ACTIONS"), "true")

is_tracked <- function(f) {
  out <- suppressWarnings(system2(
    "git",
    c("ls-files", "--error-unmatch", "--", shQuote(f)),
    stdout = FALSE,
    stderr = FALSE
  ))
  identical(out, 0L)
}

# Line numbers a file adds or changes, read from the hunk headers of a
# zero-context diff: "@@ -a,b +start,count @@".
changed_lines <- function(f) {
  if (!is_tracked(f)) {
    return(seq_along(readLines(f, warn = FALSE)))
  }
  diff <- system2(
    "git",
    c("diff", "-U0", shQuote(base), "--", shQuote(f)),
    stdout = TRUE
  )
  hunks <- grep("^@@", diff, value = TRUE)
  m <- regmatches(hunks, regexec("\\+([0-9]+)(,([0-9]+))?", hunks))
  unlist(lapply(m, function(x) {
    start <- as.integer(x[[2L]])
    count <- if (nzchar(x[[4L]])) as.integer(x[[4L]]) else 1L
    if (count == 0L) integer(0) else seq(start, length.out = count)
  }))
}

n_bad <- 0L
for (f in files) {
  keep <- changed_lines(f)
  if (length(keep) == 0L) {
    next
  }
  lints <- lintr::lint(f)
  lints <- Filter(function(l) l$line_number %in% keep, lints)
  for (l in lints) {
    fmt <- if (on_ci) {
      "::error file=%s,line=%d,col=%d::[%s] %s\n"
    } else {
      "%s:%d:%d: [%s] %s\n"
    }
    cat(sprintf(
      fmt,
      f,
      l$line_number,
      l$column_number,
      l$linter,
      l$message
    ))
  }
  n_bad <- n_bad + length(lints)
}
cat(sprintf("%d lint(s) on changed lines.\n", n_bad))
if (n_bad > 0L) {
  quit(status = 1L)
}
