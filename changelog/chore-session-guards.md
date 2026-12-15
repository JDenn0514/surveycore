# Changelog: chore/session-guards

**Branch:** `chore/session-guards`
**Status:** Complete
**Date:** 2026-12-15

## Summary

The December 2026 issue cleanup ran several Claude sessions at once, each in
its own worktree. Three problems were handled by hand and by text in each
session's brief. This branch moves them into scripts and a workflow.

- Two test runs at once made 20 R processes and about 5 GB, and every run
  slowed down. `test-fast.R` and `run-gates.sh` now wait for one R job lock
  per machine.
- A worktree session opens on `main`. A branch cut there tests code that
  lacks every `develop` commit since the last release. `run-gates.sh` now
  stops on such a branch and prints the rebase command.
- `Closes #n` acts only on merges into `main`, so about 30 issues fixed on
  `develop` were closed by hand. `close-issues.yaml` now closes them when the
  PR merges into `develop`.

## Files Modified

- `.claude/scripts/r-job-lock.sh` — new; the lock, for bash. Sourced by
  `run-gates.sh`, or run as `bash .claude/scripts/r-job-lock.sh <command>`.
- `.claude/scripts/r-job-lock.R` — new; the same lock, for R scripts.
- `.claude/scripts/test-fast.R` — runs the tests under the lock.
- `.claude/scripts/run-gates.sh` — the branch-base check and the lock.
- `.github/workflows/close-issues.yaml` — new; closes the issues a merged PR
  into `develop` names, with a comment that names the PR.
- `.claude/rules/testing-surveycore.md` — the full run goes through the lock.
- `.claude/rules/github-strategy.md` — auto-merge, the two checks it does not
  wait for, and `Closes #n`.

## Changes

- Add a machine-wide R job lock to the fast loop and the gates.
- Stop the gates on a branch cut from `main`.
- Close issues on merges into `develop`.
