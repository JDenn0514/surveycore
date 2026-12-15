# Changelog: chore/untrack-local-settings

**Branch:** `chore/untrack-local-settings`
**Status:** Complete
**Date:** 2026-12-15

## Summary

`.claude/settings.local.json` holds one person's Claude Code settings, but it
was tracked in this public repository. Its `defaultMode: bypassPermissions`
and 71 allow rules reached everyone who cloned the repository, and cloud
sessions. This branch removes it from git and ignores it. Each copy on disk
stays as it is. Settings for everyone go in `.claude/settings.json`.

## Files Modified

- `.claude/settings.local.json` — removed from git, kept on disk.
- `.gitignore` — ignores `.claude/settings.local.json`.

## Changes

- Stop tracking the personal Claude Code settings file.
