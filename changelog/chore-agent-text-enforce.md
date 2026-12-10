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

Round 2 (#265, #375 and a chat request for a new function) repeated the
result, and
`.claude/references/` was deleted. A pipeline pilot and a review-pass test
on #399 then compared the full pipeline with direct work: one opus review
pass after direct work found the one statistical defect the pipeline
avoided, for $4.60 against $38. Direct work plus one review pass is now
the default for statistical changes; the full pipeline runs on request.

## Files Modified

- `tests/testthat/test-source-conventions.R` — new; fails on a missing
  `class =`, an unlisted or unprefixed class, a bare `stop()`,
  `@importFrom`, `globalVariables()`, a string class test, or `describe()`.
- `R/analysis-methods-coef-vcov.R` — three bare `stop()` calls become two
  classed `cli_abort()` calls; the third was unreachable and is deleted.
- `plans/error-messages.md` — 13 new or changed rows, so every class in
  `R/` has a row.
- `.claude/scripts/run-gates.sh` — gate 5 fails with no `Status:` line;
  the test gate compares warnings with `.claude/scripts/warning-baseline`;
  a lock stops a second gate run in the same checkout.
- `.claude/scripts/test-fast.R` — new; the fast test loop. It leaves out
  the files with a file-level `skip_on_cran()`, because
  `NOT_CRAN=false testthat::test_local()` deletes their snapshot files.
- `.claude/rules/github-strategy.md`, `pipeline-spec` and
  `pipeline-simplified` skills — the new default workflow for
  statistical changes.
- `.claude/references/` — deleted.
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
- Run round 2, a pipeline pilot and a review-pass test.
- Add `test-fast.R` and a lock in `run-gates.sh`.
- Make direct work plus one review pass the default for statistical
  changes.
