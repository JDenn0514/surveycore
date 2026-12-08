# Changelog: chore/agent-text-enforce

**Branch:** `chore/agent-text-enforce`
**Status:** Complete
**Date:** 2026-12-08

## Summary

The agent-facing text (`CLAUDE.md`, `.claude/rules/`, skills, agents and
references) restated code and stated rules that a check can enforce. This
branch moves the enforceable rules into checks, deletes the prose those
checks replace, and deletes dead skill and agent files. Always-loaded text
falls from 79 KB to 18 KB.

An ablation eval then compared three text sets on two real issues (#387,
#396), with 3 replicates each. The pre-registered rule and the results
are in `plans/agent-text-ablation.md`. No larger text set beat a smaller
one, and every condition missed the changelog rule, which is now a CI
check.

## Files Modified

- `tests/testthat/test-source-conventions.R` — new; fails on a missing
  `class =`, an unlisted or unprefixed class, a bare `stop()`,
  `@importFrom`, `globalVariables()`, a string class test, or `describe()`.
- `R/analysis-methods-coef-vcov.R` — three bare `stop()` calls become two
  classed `cli_abort()` calls; the third was unreachable and is deleted.
- `plans/error-messages.md` — 13 new or changed rows, so every class in
  `R/` has a row.
- `.claude/scripts/run-gates.sh` — gate 5 fails with no `Status:` line;
  the test gate compares warnings with `.claude/scripts/warning-baseline`.
- `.github/workflows/lint.yaml` — `air` and `lintr` on changed files, PR
  base branch, branch prefix and title, and a changelog entry with no
  `NEWS.md` change on PRs into `develop`.
- `.lintr` — line length 80, native pipe, snake_case.
- `CLAUDE.md`, `.claude/rules/` — cut to judgment items.
- `.claude/skills/`, `.claude/agents/` — dead files deleted.
- `archive/*/README.md` — the archive notes that were in `CLAUDE.md`.
- `plans/agent-text-ablation.md` — the inventory, pre-registration and
  results.

## Changes

- Enforce source conventions with a test instead of prose.
- Cut agent-facing prose that restates code or that a check enforces.
- Pre-register and run the agent text ablation eval.
- Add a CI check for the changelog entry and `NEWS.md`.
