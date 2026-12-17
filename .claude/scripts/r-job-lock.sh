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
# The lock is a directory: mkdir is atomic. The file "owner" in it names the
# holder: label, pid=, on Windows winpid=, the time, and the folder.
#
# A waiting run never removes a lock whose owner process is still running,
# however old the lock is. A bench/ run held it for 1 h 40 min on 2026-12-16,
# and an age-only rule let another job start beside it. The waiting run
# removes the lock only when both are true:
#   - the owner process is gone, or the owner file gives no PID to check;
#   - the lock is older than SURVEYCORE_R_JOB_LOCK_STALE_MIN minutes
#     (default 90).
#
# How the owner is checked:
#   - Windows: tasklist looks up winpid=. Git Bash's `kill -0` sees only
#     MSYS PIDs and r-job-lock.R writes a Windows PID, so both writers
#     record winpid= and both readers use it.
#   - Elsewhere: `ps -p` looks up pid=.
# Limit: Windows reuses PIDs. If a dead owner's PID now belongs to another
# process, the lock waits until someone removes the lock folder by hand.
# The waiting message names the owner and the folder.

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

# Is the process named in an owner line still running?
# Returns 0 if it runs, 1 if it is gone, 2 if the line gives no PID or the
# check itself failed.
r_job_lock_owner_alive() {
  local owner="$1" pid out
  if [ -r "/proc/$$/winpid" ]; then
    pid="$(sed -n 's/.* winpid=\([0-9][0-9]*\).*/\1/p' <<<"$owner")"
    [ -n "$pid" ] || return 2
    out="$(tasklist //FI "PID eq $pid" //FO CSV //NH 2>/dev/null)" || return 2
    case "$out" in
      *"\"$pid\""*) return 0 ;;
      INFO:*) return 1 ;;
      *) return 2 ;;
    esac
  fi
  pid="$(sed -n 's/.* pid=\([0-9][0-9]*\).*/\1/p' <<<"$owner")"
  [ -n "$pid" ] || return 2
  if ps -p "$pid" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

r_job_lock_take() {
  local label="${1:-r-job}"
  if [ -n "${SURVEYCORE_R_JOB_LOCK_HELD:-}" ] || [ "${CI:-}" = "true" ]; then
    return 0
  fi
  local dir stale owner winpid="" told=0 waited=0
  dir="$(r_job_lock_dir)"
  stale="${SURVEYCORE_R_JOB_LOCK_STALE_MIN:-90}"
  mkdir -p "$(dirname "$dir")"
  while ! mkdir "$dir" 2>/dev/null; do
    owner="$(cat "$dir/owner" 2>/dev/null)"
    if [ -n "$(find "$dir" -maxdepth 0 -mmin +"$stale" 2>/dev/null)" ]; then
      if r_job_lock_owner_alive "$owner"; then
        if [ "$told" -eq 0 ]; then
          echo "r-job-lock: the lock is older than $stale min, but its owner is still running; waiting" >&2
          told=1
        fi
      else
        echo "r-job-lock: removing a lock older than $stale min whose owner is not running: $owner" >&2
        rm -rf "$dir"
        continue
      fi
    fi
    if [ $((waited % 300)) -eq 0 ]; then
      echo "r-job-lock: waiting for $owner (lock: $dir)" >&2
    fi
    sleep 15
    waited=$((waited + 15))
  done
  if [ -r "/proc/$$/winpid" ]; then
    winpid=" winpid=$(cat "/proc/$$/winpid")"
  fi
  echo "$label pid=$$$winpid $(date '+%Y-%m-%d %H:%M:%S') $PWD" > "$dir/owner"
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
