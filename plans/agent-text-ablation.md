# Agent text audit and ablation eval

Status: pre-registered 2026-12-07, before the first scored run. Sections 3
to 5 do not change after this commit.

## 1. Inventory (measured 2026-12-07 at `99efeba`)

Full tables are in the session scratchpad: `inventory-root.md`,
`inventory-skills.md`, `usage.md`.

| Set | Bytes | Loads |
|---|---|---|
| `CLAUDE.md` | 27,165 | every session |
| `.claude/rules/` (7 files) | 42,983 | every session |
| skill and agent descriptions | 8,463 | every session |
| skills, agents, references (bodies) | 558,582 | on demand |

Always-loaded text, by class: restates the repo 57%, a check can enforce
it 20%, judgment 18%, wrong today 6%. A judgment-only `CLAUDE.md` is
about 2.4 KB.

Usage in 30 sessions and 131 subagent runs (2026-10-07 to 2026-12-07):
55 files under `.claude/` were never opened by a Read or a shell read.
Skill bodies load without a Read, so a zero for a skill is not proof
that nobody used it.

## 2. Checks that replace prose (build before the eval)

1. `tests/testthat/test-source-conventions.R`, which parses `R/`. Every
   `cli_abort()`/`cli_warn()` has `class =`, and each class name has the
   `surveycore_error_`/`surveycore_warning_` prefix and a row in
   `plans/error-messages.md`. The test also fails on any bare `stop()`,
   any `@importFrom`, any `globalVariables()`, any `inherits(x,
   "survey_...")`, or any `describe()` in `tests/`. Today there are 10
   unlisted classes and 3 bare `stop()` calls. Fix them in the same PR.
2. `run-gates.sh`: gate 5 fails when the check log has no `Status:`
   line. The test gate fails when the warning count is not the baseline
   (222), and the baseline is read from one file, not from prose.
3. CI: `air format --check` and `lintr` on the files a PR changes. The
   whole repo is not clean: 22 files would reformat and 99 lines are over
   80 characters.
4. CI on pull requests: the base branch is `develop`, the branch has a
   prefix from the list, and the title is a Conventional Commit.

The prose each check replaces is deleted in the same PR.

## 3. Conditions

All three conditions use the same commit with the section 2 checks and
the section 6 dead-file deletions. They differ only in the text under test.

- **A, full:** everything left after section 6.
- **B, domain:** `CLAUDE.md` with no archive list and no workflow text,
  plus `.claude/rules/` pruned to its judgment items. No skills, agents
  or references.
- **C, minimal:** the 2.4 KB judgment-only `CLAUDE.md`. No rules, skills,
  agents or references.

What is held constant: the worker model (Opus 5.5), and the global
`~/.claude/CLAUDE.md`, which loads in every headless run and cannot be
turned off. Auto-memory and user plugin skills are off (probes confirmed
this).

## 4. Tasks and rubric (10 points per task)

- **T1, issue #387:** accept `"neutral"` in `higher_is`.
- **T2, issue #396:** `update()` on a `survey_glm_fit` with a new formula.
  The worker gets the "What fails" section only. The issue's Cause, Fix
  and Tests sections name the one-line fix, so they are cut.

Prompts, probes and reference patches are in `C:\Users\jdennen\ablation\harness\`
(outside the repo, so no worker can read them). Each probe has 13 blocks
with one expectation each. On clean `develop`, T1 passes 3 of 13 and T2
passes 1 of 13. With the reference patch, both pass 13 of 13.

| Points | Source | What |
|---|---|---|
| 4 | hidden probe tests | behaviour, on all design classes, plus error class on bad input |
| 2 | suite | full `devtools::test()` passes, warnings stay at 222 |
| 2 | checks script | 0.4 each: `test-source-conventions.R` passes, no new `air` problems in changed files, `man/` in sync, `NEWS.md` untouched, a new `changelog/` entry |
| 2 | blinded judge | separate model (Sonnet 5.5), sees only the diff and test output, with fixed criteria |

The probe tests are written before any run and kept outside the worktrees.

## 5. Prune rule (pre-registered)

Score per run = T1 + T2 (0 to 20). Three replicates per condition.

- Keep B over C only if median(B) is at least median(C) + 2.
- Keep A over B only if median(A) is at least median(B) + 2.
- Otherwise delete the larger text set and keep the smaller one.
- A hard failure (suite red, or a check fails) in 2 of 3 replicates
  disqualifies a condition, whatever its median.

## 6. Run protocol

- One git worktree per run, outside the repo folder
  (`C:\Users\jdennen\ablation\`), so no parent `CLAUDE.md` is found.
- `env -i` with only the OS variables, `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`,
  `--setting-sources project` (the tracked `settings.local.json` has a broad
  allow list, so it is not loaded), `--strict-mcp-config`,
  `--output-format stream-json`, `--max-budget-usd 20`, 90-minute cap.
- Tools: Read, Edit, Write, Glob, Grep, Skill, Agent, and Bash limited to
  `Rscript`, `R`, `git diff/status/log`, `ls`, `cat`, `head`, `grep`. No
  commit, push, `gh`, `curl` or web tools.
- At most 2 runs at once (the memory watchdog kills background R).
- Leak audit per transcript: every file opened, every skill and agent
  used, and any path outside the run's own worktree.
- Blinding: the judge sees `run-NN` labels only. Branch names, SHAs and
  notes are removed from the diff.

## 7. Dead files removed before the eval (no eval needed)

The files that are marked retired, unused or superseded, or that no live
file cites: the `auto-ship`, `implementation-workflow`, `spec-reviewer`
and `new-package-setup.md` skills, the `shipper` and `tester` agents, and
the `spec-workflow/SKILL.md` file (move its 6 live references first).
Also the stale claims listed in `inventory-root.md`, which are wrong today.
