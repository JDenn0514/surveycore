#!/usr/bin/env bash
# One heavy R job per machine. Several sessions in several worktrees each
# start 8 test workers; two runs at once made 20 R processes and about 5 GB
# (2026-12-14), and every run slowed down. This lock makes the second run
# wait for the first.
#
# Two uses:
#   source .claude/scripts/r-job-lock.sh; r_job_lock_take <label>
#       Waits for the lock and releases it when the shell exits.
#       run-gates.sh does this.
#   bash .claude/scripts/r-job-lock.sh <command> [args...]
#       Runs one command under the lock. Use it for a direct
#       `Rscript -e 'devtools::test()'` or `R CMD check`.
#
# test-fast.R takes the same lock through r-job-lock.R. covr-report.R does
# not: it runs the test files one at a time, on one core.
# A job that holds the lock sets SURVEYCORE_R_JOB_LOCK_HELD=1, so the R
# scripts it starts do not wait for themselves. CI (CI=true) skips the lock.
#
# The lock is a directory: mkdir is atomic. A lock older than
# SURVEYCORE_R_JOB_LOCK_STALE_MIN minutes (default 90) is from a run that
# died, and the next run removes it.

r_job_lock_dir() {
  if [ -n "${SURVEYCORE_R_JOB_LOCK:-}" ]; then
    echo "$SURVEYCORE_R_JOB_LOCK"
    return
  fi
  local base="${USERPROFILE:-$HOME}"
  if command -v cygpath >/dev/null 2>&1; then
    base="$(cygpath -u "$base")"
  fi
  echo "$base/.cache/surveycore/r-job.lock"
}

r_job_lock_take() {
  local label="${1:-r-job}"
  if [ -n "${SURVEYCORE_R_JOB_LOCK_HELD:-}" ] || [ "${CI:-}" = "true" ]; then
    return 0
  fi
  local dir stale waited=0
  dir="$(r_job_lock_dir)"
  stale="${SURVEYCORE_R_JOB_LOCK_STALE_MIN:-90}"
  mkdir -p "$(dirname "$dir")"
  while ! mkdir "$dir" 2>/dev/null; do
    if [ -n "$(find "$dir" -maxdepth 0 -mmin +"$stale" 2>/dev/null)" ]; then
      echo "r-job-lock: removing a lock older than $stale min: $(cat "$dir/owner" 2>/dev/null)" >&2
      rm -rf "$dir"
      continue
    fi
    if [ $((waited % 300)) -eq 0 ]; then
      echo "r-job-lock: waiting for $(cat "$dir/owner" 2>/dev/null)" >&2
    fi
    sleep 15
    waited=$((waited + 15))
  done
  echo "$label pid=$$ $(date '+%Y-%m-%d %H:%M:%S') $PWD" > "$dir/owner"
  export SURVEYCORE_R_JOB_LOCK_HELD=1
  R_JOB_LOCK_TAKEN="$dir"
}

# Release the lock only if this shell took it. A caller that sources this
# file calls it from its own EXIT trap.
r_job_lock_release() {
  if [ -n "${R_JOB_LOCK_TAKEN:-}" ]; then
    rm -rf "$R_JOB_LOCK_TAKEN"
    R_JOB_LOCK_TAKEN=""
  fi
}

# Executed (not sourced): run the command under the lock.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  if [ "$#" -eq 0 ]; then
    echo "usage: bash .claude/scripts/r-job-lock.sh <command> [args...]" >&2
    exit 2
  fi
  trap r_job_lock_release EXIT INT TERM
  r_job_lock_take "$(basename "$1")"
  "$@"
fi
