# Prompt audit: Claude Code configuration (2026-12-11)

## Assumptions

- **Project root:** `C:/Users/jdennen/surveycore`.
- **Scope:** the Claude Code configuration that loads in this project: `CLAUDE.md`, `docs/CLAUDE.md`, `.claude/rules/`, `.claude/agents/`, `.claude/skills/` (SKILL.md files and their reference files), and `~/.claude/CLAUDE.md`, `~/.claude/skills/`. There is no `CLAUDE.local.md`, `AGENTS.md`, `.claude/CLAUDE.md`, `.claude/commands/`, `.claude/output-styles/`, ancestor-directory `CLAUDE.md` or managed-policy `CLAUDE.md`. `~/.claude` has no `rules/`, `commands/`, `agents/` or `output-styles/`.
- **Target model:** Claude Opus 5.5, the model running this audit. No agent or skill file pins its own model. Subagents dispatched with `model: "sonnet"` (the Stage 2 lens agents) run on Sonnet 5.5.
- **Git history:** on, at your request. The guide first skipped it because `.git/config` sets `extensions.worktreeconfig`. That setting makes git read `.git/config.worktree`. That file does not exist, and `.git/config` has no key that names a program. Git is 2.52.0. Blame ran only on lines that matched a pattern.
- **Not read or not audited:**
  - `.claude/worktrees/*/CLAUDE.md` (3 files): copies in other git worktrees, which load in those sessions, not this one.
  - `../survey-standards/ECOSYSTEM.md` (named in `CLAUDE.md:3`): the path has `..`.
  - `C:\Users\jdennen\.claude\writing-tells.md` (named in `~/.claude/CLAUDE.md`): an absolute path, not an import.
  - The memory files under `~/.claude/projects/.../memory/`: outside the scope you listed.
  - Plugin skills, commands and agents (`~/.claude/plugins/`, 213 files) and the synced skills in `~/.claude/skills/synced/`: listed for report only. They were not scanned line by line.
  - Large reference files (`cli/references/*.md`, `cran/references/*.md`, `pipeline-spec/references/*.md` and the other `references/` files): scanned with the pattern searches, not read in full.
- .env files, credential files, private keys, and a coding agent's settings and MCP files are outside this audit, so a prompt or model ID kept in one may not have been checked.

## Summary

The project text is mostly clean. Most of it was rewritten on 2026-12-07 (`99efeba`) and 2026-12-11 (`a9bd494`), and the pattern searches found almost no dated idioms in it. The findings with the most effect:

1. **The Stage 1 planner is told to use a tool it does not have.** `pipeline-spec` sends the planner to `stage-1-draft.md`, which opens with "Use the `AskUserQuestion` tool". The planner's tool list has no `AskUserQuestion`, so the pre-draft questions are never asked.
2. **`docs/CLAUDE.md` is an old, generated copy of the project instructions.** It is pkgdown output (`docs` is in `.gitignore`). It loads when an agent reads a file under `docs/`, and it gives a test command that `testing-surveycore.md` forbids on Windows.
3. **The global delegation policy names Fable as the session model.** This session runs Opus 5.5, so the policy's premise (an orchestrator costlier than its `opus` workers) does not hold, and its mandate to delegate all implementation fires whether or not the work splits. This file loads in every project.

Counts: Group 1 (dated prompt text): 5 findings. Group 2 (configuration files): 4 findings. Group 3 (tool descriptions): not applicable. Group 4 (request config): not applicable, because there is no request-building code.

This audit did not run your code or prompts, so it has not measured what any change does on your project. Test each change before you rely on it.

The response caps and the emphatic headings are not reasoning boosters, so no effort change follows from them. If an agent's work looks shallow after a cleanup, raise `effort` rather than adding prose.

## Findings

### F1. Planner told to ask questions it has no tool for (high)

- **Location:** `.claude/skills/pipeline-spec/SKILL.md:141-149`, `.claude/skills/pipeline-spec/references/stage-1-draft.md:3-6`, `.claude/agents/planner.md:4`
- **Evidence:** SKILL: "Take the pre-draft questions and the section guidance from `stage-1-draft.md`". stage-1-draft: "Use the `AskUserQuestion` tool to gather context before reading or writing anything". planner: `tools: Read, Grep, Glob, Write, Edit, WebFetch`.
- **Pattern:** Group 2, instructions that contradict each other (against a tool contract).
- **Why obsolete:** The planner's tool list does not include `AskUserQuestion`, so the instruction cannot run. The tool contract decides which passage changes.
- **Action:** `rewrite` the SKILL dispatch so the leader asks the questions and passes the answers. Proposed only.

### F2. `docs/CLAUDE.md` is a stale generated copy (high)

- **Location:** `docs/CLAUDE.md` (468 lines, untracked; `.gitignore:19` lists `docs`)
- **Evidence:** `docs/CLAUDE.md:102-103`: "The full suite (`LANG=C.UTF-8 LC_ALL=C.UTF-8 Rscript -e 'devtools::test()'`)". Against `.claude/rules/testing-surveycore.md:21`: "On Windows, do not set `LANG` or `LC_ALL` to `C.UTF-8`."
- **Pattern:** Group 2, instructions that contradict each other, and volatile specifics.
- **Why obsolete:** Commit `c3add3a` (2026-11-17) dropped this command from `CLAUDE.md`. The generated copy still has it, along with a warning baseline of 369 from 2026-10-29. Claude Code loads a nested `CLAUDE.md` when it reads files in that directory.
- **Action:** `remove` the file. It is build output, so the change is a delete, not a diff. Then check why pkgdown wrote it (`.Rbuildignore:9` already lists `^CLAUDE\.md$`). A rebuild may bring it back. Proposed only.

### F3. Global delegation policy: pinned model and standing mandate (medium, affects all projects)

- **Location:** `~/.claude/CLAUDE.md:3-19`
- **Evidence:** "Fable, the session model, is the orchestrator and the most expensive tier." / "Implementation: `general-purpose` agents (opus)." / "Fable works inline in two cases only" / "Tripwire: before the first Edit or Write, write the one-line brief you would give an agent. If the edit is shorter than the brief, make it. If not, spawn the agent."
- **Pattern:** Group 1d, standing delegation mandates (Mis-calibrated sub-agents). Group 2, history narratives (pinned model names).
- **Why obsolete:** The Opus 5.5 migration notes start from Opus 5's: it delegates readily, and each subagent re-reads its context, so a mandate multiplies cost. With an Opus 5.5 session, an `opus` worker costs the same per token as the orchestrator, so the cost reason for the mandate no longer holds. The model-tier advice (sonnet for mechanical work) is still useful and stays.
- **Action:** `rewrite` into a when-to-delegate block. It keeps your model tiers, the brief contents and "Trust the report". It also keeps project review agents, such as the one in `github-strategy.md`. Re-test on your own sessions. You may decline this if you plan to go back to Fable sessions. The Fable 5.2 notes also say to review lines that push delegation.

### F4. Numeric caps on subagent output (medium)

- **Location:** `.claude/agents/builder.md:116-120`, `.claude/agents/reviewer.md:105-109`
- **Evidence:** "Text between tool calls: 25 words or fewer." / "Final report: 100 words or fewer." / "Final report: 150 words or fewer."
- **Pattern:** Groups 1b and 1f, output-shaping choreography (numeric caps).
- **Why obsolete:** Word caps tuned against an older model's verbosity can cut needed detail from a report. The reason behind them (token cost, from the PR #157 work) is real, but the guide asks you to state that goal without the number. Nobody reads the builder's text between tool calls, so that cap does nothing useful.
- **Action:** `rewrite` as a statement of what the leader needs. Measure with your usage profiler before and after.

### F5. Shouted scope headings in commit-and-pr and merge-main (medium)

- **Location:** `.claude/skills/commit-and-pr/SKILL.md:16`, `.claude/skills/merge/SKILL.md:14`, `.claude/skills/merge-main/SKILL.md:9-10, 15-17`
- **Evidence:** "## HARD CONSTRAINT — READ THIS FIRST" (blame: 2026-02-23 and 2026-02-26), "CRITICAL: This skill only edits NEWS.md and DESCRIPTION. It does NOT write", "The ONLY files you may edit".
- **Pattern:** Group 1a, pressure language (Boosters).
- **Why obsolete:** These lines date from February 2026. Current models follow a plainly stated scope rule, and shouted emphasis makes them over-apply it. The write-scope limit itself stays word for word.
- **Action:** `rewrite` at normal volume.

### F6. Emphatic MUST/ALL in the state model (medium)

- **Location:** `.claude/skills/pipeline-shared/references/state-model.md:25, 55`
- **Evidence:** "Every transition must satisfy ALL preconditions. A skill that attempts to advance without them MUST refuse and return to the user." / "it MUST:"
- **Pattern:** Group 1a, pressure language.
- **Why obsolete:** These lines date from 2026-04-24. The rule is a real constraint, but the capitals add no information. The rule stays.
- **Action:** `rewrite` at normal volume.

### F7. Incident IDs in place of reasons (medium)

- **Location:** `.claude/agents/planner.md:73-74`, `.claude/agents/reviewer.md:83-84`, `.claude/skills/pipeline-ship/SKILL.md:181-182`
- **Evidence:** "Why: nonprob-warn-once T2 R-2." / "Why: nonprob-warn-once T2, where a moved flag left every test green." / "(analysis-cell-performance D26)"
- **Pattern:** Group 2, history narratives.
- **Why obsolete:** The planner line gives only an ID, which the agent cannot look up. Its planning docs moved to `archive/` in `b772daa`. The reason is what does the work.
- **Action:** `rewrite`. Keep the reason and drop the ID.

### F8. signals.md bans ad-hoc AskUserQuestion, but other files use it (low, flag)

- **Location:** `.claude/skills/pipeline-shared/references/signals.md:3`, against `pipeline-simplified/SKILL.md:39`, `pipeline-spec/references/stage-1-draft.md:5`
- **Evidence:** "Every pause, block, or halt in the pipeline MUST use one of these. No ad-hoc `AskUserQuestion` calls."
- **Pattern:** Group 2, instructions that contradict each other. The passage is a prohibition, so the action is flag only.
- **Why:** The offer prompt and the Stage 1 questions are user questions outside HOLD/BLOCK/STOP. It is likely that "pause" was meant to cover only mid-pipeline stops. You decide whether to narrow the ban or route these through HOLD.
- **Action:** `flag`.

### F9. Two different beautiful-charts skills load (low, flag, affects all projects)

- **Location:** `~/.claude/skills/beautiful-charts/SKILL.md` (personal skill, edited 2026-10-22 07:57) and `~/.claude/skills/synced/.../beautiful-charts/SKILL.md`. The synced copy is the on-disk form of the claude.ai plugin `beautiful-charts:beautiful-charts` (`"source": "plugin"` in the sync manifest, uploaded 2026-10-22 13:22 UTC). Correction: an earlier draft of this report counted three skills. The synced folder and the plugin are the same skill.
- **Pattern:** Group 2, duplicated information that drifts apart.
- **Why:** Two skills with the same name and different text load in every session. Which one runs depends on how the model reads the descriptions. The personal copy is newer. It adds the interactive and D3 triggers and the `05-interactive-subgroups.html` example. The plugin copy is report-only.
- **Action:** `flag`. Keep one source.

### F10. Low-confidence idioms (low, flag)

- `.claude/agents/extractor.md:34` "Think like someone who has debugged this in production:" is a persona booster (2026-06-06). The list after it carries the content.
- `.claude/skills/commit-and-pr/SKILL.md:14` "**Announce at start:**" is choreography (2026-03-09).
- `.claude/skills/pipeline-spec/SKILL.md:287-293` "Shortcuts to resist" is an anti-rationalization table. It is strategy coaching, but each row has a reason.

Checked and not findings: every path named in `CLAUDE.md` and `.claude/rules/` exists, `plans/agent-text-ablation.md` has a section 13, and the "12 files with a file-level `skip_on_cran()`" count in `testing-surveycore.md` is still 12.

## Proposed diff

These edits are proposed only. Apply the hunks you want, one at a time. F1 and F2 are Group 2 edits: confirm them yourself.

### F1: `.claude/skills/pipeline-spec/SKILL.md`

```diff
 ## Stage 1 — Draft
 
-Dispatch `planner`:
+Ask the user the questions in `stage-1-draft.md` §Before Writing Anything,
+with `AskUserQuestion`. The planner has no tool to ask them. Then dispatch
+`planner`:
 
 > Draft `spec.md` in the workspace run directory per
 > `.claude/skills/pipeline-shared/references/artifact-schemas.md` §spec.md,
-> in one pass: contracts, §Test scenarios, §Not tested and §PR map. Take the
-> pre-draft questions and the section guidance from
+> in one pass: contracts, §Test scenarios, §Not tested and §PR map. Take the
+> section guidance from
 > `.claude/skills/pipeline-spec/references/stage-1-draft.md`; where that file
 > describes two artifacts, `artifact-schemas.md` wins and the answer is one
-> document.
+> document. Skip its §Before Writing Anything; the answers are below.
+> Answers to the pre-draft questions: {answers}
 > {If comprehension.md exists: "Read comprehension.md at {path} first."}
```

### F2: `docs/CLAUDE.md`

Delete the file (it is untracked build output):

```powershell
Remove-Item docs/CLAUDE.md
```

### F3: `~/.claude/CLAUDE.md` (affects all projects)

```diff
 # Delegation policy
 
-Fable, the session model, is the orchestrator and the most expensive tier. Fable decomposes the work, makes the judgment calls, writes the synthesis, and talks with the user. Subagents do the rest, at the cheapest model that does the job well:
+The session model decomposes the work, makes the judgment calls, writes the synthesis, and talks with the user. When work goes to a subagent, use the cheapest model that does it well:
 
-- `model: "opus"`: the default worker. Use it for work that needs judgment: implementation, debugging, exploration that must understand the architecture, and adversarial review.
+- `model: "opus"`: work that needs judgment: implementation, debugging, exploration that must understand the architecture, and adversarial review.
 - `model: "sonnet"`: mechanical or low-stakes work. Use it for test runs, lookups with a known target, rote refactors from an exact spec, formatting, screenshots, and admin chores. Use it when a small error is cheap to catch.
 
-Who does what:
+Subagents cost time and tokens: each one reads its context again, and you then read its report. Delegate when the payoff is larger than that cost:
 
-- Exploration: `Explore` agents (opus) with tightly scoped questions. A "find the file that defines X" lookup goes to sonnet.
-- Implementation: `general-purpose` agents (opus). Give each agent the file paths, the rules from this file that apply, and a definition of done (the tests to run).
-- Review: adversarial review and blast-radius checks go to opus. Test runs and lint passes go to sonnet.
-- Fable works inline in two cases only: sequential diagnosis, where each command depends on the last answer, and edits shorter than the brief for an agent.
-
-Tripwire: before the first Edit or Write, write the one-line brief you would give an agent. If the edit is shorter than the brief, make it. If not, spawn the agent.
+- Use a subagent for a large piece of work that is independent of the rest: a wide multi-file search, or an implementation with a clear brief and its own tests.
+- Work directly for a few file reads, a handful of edits, a simple search, and sequential diagnosis, where each command depends on the last answer.
+- A review agent that a project rule requires still runs.
+- Brief each agent once: the file paths, the rules from this file that apply, and a definition of done (the tests to run).
 
 Trust the report of an agent. Re-read only the lines you will edit.
```

### F4a: `.claude/agents/builder.md`

```diff
-## Response budget
+## Final report
 
-- Text between tool calls: 25 words or fewer.
-- Final report: 100 words or fewer. Give the files changed, the
-  `implementation.md` path, the break-it result, and any HOLD.
+The leader reads your report and then the files you wrote. Give the files
+changed, the `implementation.md` path, the break-it result, and any HOLD.
+Leave out what `implementation.md` already holds.
```

### F4b: `.claude/agents/reviewer.md`

```diff
-## Response budget
+## Final report
 
-Final report: 150 words or fewer. Give the verdict, the `review.md` path
-and the break-it result. For a BLOCK, name the agent to re-dispatch and
-why. For a STOP, give the category and what must change.
+Give the verdict, the `review.md` path and the break-it result. For a
+BLOCK, name the agent to re-dispatch and why. For a STOP, give the category
+and what must change. Leave out what `review.md` already holds.
```

### F5a: `.claude/skills/commit-and-pr/SKILL.md`

```diff
-## HARD CONSTRAINT — READ THIS FIRST
+## Write scope
```

### F5c: `.claude/skills/merge/SKILL.md`

```diff
-## HARD CONSTRAINTS — READ THIS FIRST
+## Limits
```

### F5b: `.claude/skills/merge-main/SKILL.md`

```diff
-  CRITICAL: This skill only edits NEWS.md and DESCRIPTION. It does NOT write
-  or edit R source files, test files, or any other source code.
+  This skill edits only NEWS.md and DESCRIPTION, never R source files, test
+  files or other source code.
 ---
 
 # Merge-Main Skill
 
-## HARD CONSTRAINT — READ THIS FIRST
+## Write scope
 
-The ONLY files you may edit are `NEWS.md` and the `Version:` field of
+The only files you may edit are `NEWS.md` and the `Version:` field of
```

### F6: `.claude/skills/pipeline-shared/references/state-model.md`

```diff
-Every transition must satisfy ALL preconditions. A skill that attempts to advance without them MUST refuse and return to the user.
+A transition needs all of its preconditions. A skill that finds one missing refuses and returns to the user.
```

```diff
-If a skill or agent is invoked when preconditions are not met, it MUST:
+If a skill or agent is invoked when preconditions are not met, it does this:
```

### F7a: `.claude/agents/planner.md`

```diff
   would change, and the scenario that would still turn red. When no
-  scenario would turn red, the case needs a scenario, not a reason. Why:
-  nonprob-warn-once T2 R-2.
+  scenario would turn red, the case needs a scenario, not a reason. Why: a
+  stated reason has been wrong before, and the case was then the only real
+  test gap.
```

### F7b: `.claude/agents/reviewer.md`

```diff
 You cannot accept the gap yourself. Write the gap, the line and the change
-in §Break-it check, and the leader asks the user. Why: nonprob-warn-once
-T2, where a moved flag left every test green.
+in §Break-it check, and the leader asks the user. Why: a moved flag once
+left every test green.
```

### F7c: `.claude/skills/pipeline-ship/SKILL.md`

```diff
 2. Commit the `Config/roxygen2/version` bump that gate 1 writes to
-   `DESCRIPTION`, as its own `chore:` commit (analysis-cell-performance
-   D26). Do not revert it.
+   `DESCRIPTION`, as its own `chore:` commit. Do not revert it.
```

A search of the project (worktrees, `docs/`, settings and `.env` files left out) found the removed strings only in the Markdown files above. No test, script or parser matches on them. `pipeline-spec/SKILL.md:238` also cites `nonprob-warn-once T2 R-2`, but it gives the reason next to the ID, so it is not a finding.
