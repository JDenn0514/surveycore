# Changelog: chore/r-job-lock-live-owner

**Branch:** `chore/r-job-lock-live-owner`
**Status:** Complete
**Date:** 2026-12-16

## Summary

The machine-wide R job lock removed any lock older than 90 minutes, even when
the job that held it was still running. On 2026-12-16 a `bench/02-scaling.R`
run held the lock for 1 h 40 min. After 90 minutes another session's job took
the lock and ran package installs and scripts beside it, so the benchmark
timings in that window may be off.

A waiting job now removes a lock only when both are true:

- the owner process is gone, or the owner file gives no PID to check;
- the lock is older than `SURVEYCORE_R_JOB_LOCK_STALE_MIN` minutes (default
  90).

Both writers now record `winpid=` on Windows. Git Bash's `kill -0` sees only
MSYS PIDs, and the R side records a Windows PID, so both readers look up
`winpid=` with `tasklist`. On other systems they look up `pid=` with
`ps -p`. An owner file in the old format has no `winpid=`, so on Windows it
falls back to the age rule.

## Files Modified

- `.claude/scripts/r-job-lock.sh` — `r_job_lock_owner_alive()`; the stale
  check skips a live owner; the owner line gains `winpid=`; the waiting
  message names the lock folder.
- `.claude/scripts/r-job-lock.R` — the same changes for R scripts.
- `.claude/rules/testing-surveycore.md` — one sentence: a waiting job never
  takes the lock from a running job.

## Changes

- Never remove the R job lock while its owner process runs.

## Verification

A hand test on Windows 11 with Git Bash. It used private lock folders and
`SURVEYCORE_R_JOB_LOCK_STALE_MIN=1`, for three pairs: a bash holder with a
bash waiter, a bash holder with an R waiter, and an R holder with a bash
waiter.

- With the holders alive, each waiter still waited after 180 s and printed
  "the lock is older than 1 min, but its owner is still running".
- After each holder was killed hard (no exit trap), each waiter removed the
  lock and ran its command within 5 to 7 s.
- An old-format owner line 10 minutes old was removed by age at once.

The `ps -p` path for macOS and Linux was not run.
