# Changelog: chore/local-lint-gate

**Branch:** `chore/local-lint-gate`
**Status:** Complete
**Date:** 2026-12-13

## Summary

`.claude/scripts/run-gates.sh` gets gate 0, which runs the checks of
`.github/workflows/lint.yaml` before the push: `air format --check` on the
changed `.R` files, `lintr` on their changed lines, and a new changelog
entry with no `NEWS.md` change.

From 2026-12-02 to 2026-12-13, 7 of 18 failed CI runs were lint
failures, all after #404 took the line-length and format rules out of
the agent text. No local step ran `air` or `lintr`, so CI found each one.

The `lintr` code moves out of `lint.yaml` into
`.claude/scripts/lint-changed.R`. CI and gate 0 call the same script.
Gate 0 compares the working tree with the merge base, so it also checks
uncommitted edits and files that git does not track yet.

## Files Modified

- `.claude/scripts/lint-changed.R` — new; lints files and reports only
  the lints on lines changed since a base commit.
- `.claude/scripts/run-gates.sh` — gate 0.
- `.github/workflows/lint.yaml` — the `lintr` step calls
  `lint-changed.R`.
- `CLAUDE.md`, `.claude/rules/code-style.md`,
  `.claude/skills/pipeline-shared/references/r-package-profile.md` —
  name gate 0.

## Changes

- Run `air`, `lintr` and the changelog check locally in gate 0.
- Share the `lintr` code between CI and gate 0.
