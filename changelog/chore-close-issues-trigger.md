# Changelog: chore/close-issues-trigger

**Branch:** `chore/close-issues-trigger`
**Status:** Complete
**Date:** 2026-12-15

## Summary

`close-issues.yaml` (#502) used the `pull_request_target` trigger. GitHub
reads a `pull_request_target` workflow from the default branch, `main`, where
the file does not exist, so the job never ran when #505 merged into
`develop`. The trigger is now `pull_request` (closed, into `develop`), which
reads the workflow from the PR's own branch.

## Files Modified

- `.github/workflows/close-issues.yaml` — the `pull_request` trigger and the
  reason in its header comment.

## Changes

- Run the issue-closing job on merges into `develop`.
