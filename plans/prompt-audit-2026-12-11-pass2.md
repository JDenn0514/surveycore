# Prompt audit, second pass: Claude Code configuration (2026-12-11)

## Assumptions

- **Project root:** `C:/Users/jdennen/surveycore`.
- **Scope:** the request named no files, so the scope is the agent text in
  the working directory: `CLAUDE.md`, `.claude/rules/` (6 files),
  `.claude/agents/` (6 files), and `.claude/skills/` (11 skills, with their
  `references/` and `refs/` files). There is no `CLAUDE.local.md`,
  `AGENTS.md`, `.claude/commands/` or `.claude/output-styles/`.
  `docs/CLAUDE.md` is gone.
- **Not in scope:** `~/.claude/CLAUDE.md`, `~/.claude/skills/` and the memory
  files. This request did not name them, so they were not audited. The
  morning audit's F3 and F9 were in those files.
- **Not audited:** `.claude/worktrees/*` (copies that load in other
  sessions). `../survey-standards/ECOSYSTEM.md` (named in `CLAUDE.md:3`) has
  `..` in its path.
- **Target model:** Claude Opus 5.5, the model that runs this audit. No
  agent or skill file pins a model in its frontmatter. Lens agents that the
  skills dispatch with `model: "sonnet"` run on Claude Sonnet 5.5.
- **Git history: skipped.** `.git/config` sets `extensions.worktreeconfig`,
  and the guide skips history when that key is set. No `git blame` ran. Where
  a finding needs a direction, it comes from a tool contract or from an
  override line in `pipeline-spec/SKILL.md`.
- **Searches:** all searches ran over the files above. No search was
  skipped or cut short.
- .env files, credential files, private keys, and a coding agent's settings
  and MCP files are outside this audit, so a prompt or model ID kept in one
  may not have been checked.

## Summary

Commit `01d9070` applied this morning's fixes F1, F2 and F4 to F7, and
`docs/CLAUDE.md` is gone. The new findings are in the `pipeline-spec`
reference files, which the morning pass searched but did not read in full:

1. **The planner is told to run a check it cannot run.** Stage 0 ends with
   an adversarial check that spawns subagents. The planner has no Agent
   tool, and `pipeline-spec/SKILL.md` does not give the check to the leader.
   So the check does not run, and the planner's closing message still says
   that `comprehension.md` is "adversarially verified".
2. **The lens agent prompt in Stage 2 is stale.** It says "the surveycore
   Phase 2 spec" and sends each lens agent to `plans/spec-{id}.md`. During
   Stage 2 the spec is `{run-dir}/spec.md`. That path exists only after the
   Stage 4 freeze.
3. **The reference files still use the old file names, stage numbers and
   spec layout.** `SKILL.md` adds override notes ("the run-directory names
   in this file win") in place of fixing the files. Subagents that read a
   reference file do not see those notes.

Counts: Group 1 (dated prompt text): 2 findings. Group 2 (configuration
files): 7 findings. Group 3 (tool descriptions): not applicable. Group 4
(request config): not applicable, because no code calls the Claude API. The
subagent roster has no duplicate agents.

This audit did not run your code or prompts, so it has not measured what any change does on your project. Test each change before you rely on it.

## Findings

### F1. Stage 0 check given to an agent that has no Agent tool (high)

- **Location:** `.claude/skills/pipeline-spec/references/stage-0-comprehension.md:222-269`,
  `.claude/skills/pipeline-spec/SKILL.md:98-108, 134-137`,
  `.claude/agents/planner.md:4`
- **Evidence:** stage-0: "After writing `comprehension.md`, run an
  adversarial verification pass before advancing to Stage 1." /
  "**Step 1 — Divide by section.** Spawn one subagent per section". SKILL:
  "Dispatch `planner`: > Run Stage 0 (Deep Comprehension) per
  `stage-0-comprehension.md`." planner: `tools: Read, Grep, Glob, Write,
  Edit, WebFetch`.
- **Pattern:** Group 2, instructions that contradict each other (against a
  tool contract).
- **Why obsolete:** The planner cannot spawn subagents, and the SKILL's own
  check after Stage 0 (step 2) only looks for the sections. The tool
  contract decides which passage changes: the leader runs the check.
- **Action:** `rewrite` the SKILL so that the leader runs the check after
  either path, and the planner skips it. Proposed only. The fix adds 4
  subagent runs per round, up to 3 rounds. If you do not want that cost,
  remove §Adversarial Verification from the reference file instead.

### F2. Stale lens agent prompt in Stage 2 (high)

- **Location:** `.claude/skills/pipeline-spec/references/stage-2-methods-review.md:84-87`
- **Evidence:** "Your job: apply Lens [N] — [Lens Name] — to the surveycore
  Phase 2 spec." / "Read the full spec at: plans/spec-{id}.md"
- **Pattern:** Group 2, volatile specifics.
- **Why obsolete:** The repository has no phase structure. `CLAUDE.md` does
  not use the word. Stage 2 runs before Stage 4 copies the spec to `plans/`,
  so the path does not exist yet. The lens agents run on Sonnet and get only
  this prompt, not the SKILL's override note.
- **Action:** `rewrite`. Proposed only.

### F3. Stage 1 questions ask about phases (medium)

- **Location:** `.claude/skills/pipeline-spec/references/stage-1-draft.md:10-19, 30-37, 44-45`
- **Evidence:** "Which feature or phase is this spec for?" / "The next
  logical addition to surveycore. Check CLAUDE.md and git log for context."
  / "Are there upstream phase specs that constrain this one?"
- **Pattern:** Group 2, volatile specifics.
- **Why obsolete:** `CLAUDE.md` has no phase roadmap. Since `01d9070` the
  leader asks these questions, so the stale options now reach you.
- **Action:** `rewrite`. Proposed only.

### F4. Two section lists for `spec.md` (medium)

- **Location:** `.claude/skills/pipeline-spec/references/stage-1-draft.md:51-76`,
  against `.claude/skills/pipeline-shared/references/artifact-schemas.md:57-112`
- **Evidence:** "Model every spec on this structure. Required sections:"
  followed by "Header block", "Document Purpose", "I. Scope", "III–N.
  Function specs", "Integration section". The schema has Scope, Architecture,
  Function contracts, Quality gates, Test scenarios, Not tested and PR map.
  Line 56-57: "Where this file differs from that schema,
  `artifact-schemas.md` wins. The two-artifact rule (a separate
  `test-spec.md` for a tester) is retired."
- **Pattern:** Group 2, duplicated information that drifts apart; Group 1d,
  migration-relative phrasing.
- **Why obsolete:** The planner reads both lists. The file tells it which
  one wins, but the losing list is still labelled "Required". The "retired"
  sentence describes a rule the planner has never seen.
- **Action:** `rewrite`: replace the table with the pointer to the schema.

### F5. Legacy file names and stage numbers in the reference files (medium)

- **Location:** 18 lines in `stage-2-methods-resolve.md` (15, 22, 113, 116),
  `stage-2-methods-review.md` (311, 409, 418, 425), `stage-3-review.md` (41,
  224, 329, 334) and `stage-4-resolve.md` (16, 21, 28, 68, 78, 172). The
  override notes are at `pipeline-spec/SKILL.md:50-52` and `:254-255`.
- **Evidence:** SKILL: "The protocol files in `references/` use legacy
  `plans/…-{id}.md` names; the run-directory names in this file win." /
  "Read `stage-4-resolve.md` (it keeps the old stage numbers)."
- **Pattern:** Group 1d, patch accretion; Group 2, volatile specifics.
- **Why obsolete:** The SKILL patches each file with a note instead of
  fixing it. A subagent that gets a reference file without the SKILL (the
  Stage 3 reviewer, the lens agents) sees only the old names.
- **Action:** `rewrite` with the mapping in the diff, then delete the two
  override notes. Proposed only.

### F6. All-caps emphasis in the skill and reference files (medium)

- **Location:** `pipeline-shared/references/signals.md:3, 5, 21, 64, 65`;
  `pipeline-spec/references/stage-0-comprehension.md:5, 52`;
  `stage-1-draft.md:45, 98, 120, 122`; `stage-2-methods-review.md:89, 95`;
  `stage-2-methods-resolve.md:113`; `stage-4-resolve.md:88, 161`;
  `commit-and-pr/SKILL.md:135`; `merge/SKILL.md:101`;
  `merge-main/SKILL.md:126-127`
- **Evidence:** "Every pause, block, or halt in the pipeline MUST use one of
  these." / "Apply ONLY the checks" / "Return ALL issues" / "Do NOT create
  the PR until the user approves."
- **Pattern:** Group 1a, pressure language (Boosters).
- **Why obsolete:** Current models over-apply shouted rules. Each rule is a
  real one, and the rewrite keeps every rule and every approval gate word
  for word, in lower case.
- **Action:** `rewrite` at normal volume.

### F7. Subagents told to talk to the user and to stop the session (high, flag)

- **Location:** `stage-0-comprehension.md:273-283`, `stage-1-draft.md:136-147`,
  against `pipeline-spec/SKILL.md:103, 137-143, 162-171` and
  `agents/planner.md:110-117`
- **Evidence:** stage-0: "Tell the user: ..." / "Do NOT draft the spec in
  the same session as Stage 0 unless the user explicitly asks to continue."
  stage-1: "run Stage 2 (methodology review) in a new session" / "Either
  way, do not resolve anything until the review is complete."
- **Pattern:** Group 2, instructions that contradict each other.
- **Why:** The planner runs these files as a subagent. Its reply goes to the
  leader, and `planner.md` §Output says what the reply holds. The SKILL goes
  from Stage 0 to Stage 1 and from Stage 1 to Stage 2 in the same session.
  Both passages hold a prohibition, so the guide allows a flag only.
- **Action:** `flag`. A suggested form: replace each section with "Return
  to the leader per `planner.md` §Output." The ordering rule ("resolve
  nothing until the review is complete") is already in the SKILL's stage
  order.

### F8. Low-confidence idioms, still present from the morning pass (low, flag)

- `.claude/agents/extractor.md:34` and `stage-0-comprehension.md:85`: "Think
  like someone who has debugged this in production" is a persona booster.
  The list after it carries the content.
- `commit-and-pr/SKILL.md:14`, `merge/SKILL.md:12`: "**Announce at start:**"
  is choreography.
- `pipeline-spec/SKILL.md:290-296`: "Shortcuts to resist" is strategy
  coaching, but each row has a reason.

### F9. Changelog example names a file that was renamed (low, flag)

- **Location:** `.claude/skills/commit-and-pr/refs/changelog-workflow.md:117`
- **Evidence:** "`R/methods-base.R` — registers the `dim()` method". The
  `dim()` method is now in `R/methods-compat.R:26`.
- **Why:** It is an example of the format, so an agent copies its shape, not
  its file names. A real path would be better.

Checked and not findings: every other path in the agent files exists (the
missing `inst/WORDLIST`, `_snaps/validation.md` and `audit-empirical.md`
are examples or files to create). The "13 categories" in the Stage 3
dispatch match `stage-3-review.md` Lens 2. `pipeline-spec/SKILL.md:241`
cites `nonprob-warn-once T2 R-2` but gives the reason next to it.

## Proposed diff

These edits are proposed only. F1, F2, F3 and F5 are Group 2 edits: confirm
each one yourself. F7, F8 and F9 have no hunk.

### F1: `.claude/skills/pipeline-spec/SKILL.md`

```diff
    > Write `comprehension.md` to the workspace run directory.
    > If a paper was attached, read it in full before writing.
-   > Stop after `comprehension.md`; Stage 1 drafts the spec.
+   > Stop after `comprehension.md`. Skip §Adversarial Verification and
+   > §After Stage 0: the leader runs the check, and Stage 1 drafts the spec.
    > Paper/attachment: {path or content}
 2. Check that `comprehension.md` restates the problem, gives formulas with
    symbol bindings, and lists at least one gotcha, one reference mapping and
    the assumptions. Re-dispatch with the gap named when it does not.
-3. Append `COMPREHENDED` to `status.md`.
+3. Run §Verify comprehension.md below, then append `COMPREHENDED` to
+   `status.md`.
```

```diff
 4. Run the coherence check from the single-paper path. Write each
    cross-paper conflict the planner could not settle to `decisions.md` as a
    HOLD, and settle it with the user before Stage 1.
-5. Append `COMPREHENDED` to `status.md`.
+5. Run §Verify comprehension.md below, then append `COMPREHENDED` to
+   `status.md`.
+
+### Verify comprehension.md
+
+The planner cannot spawn agents, so the leader runs
+`stage-0-comprehension.md` §Adversarial Verification: one Explore agent
+(`model: "sonnet"`) per section, then one `planner` fix pass, at most 2
+rounds. Give each agent its section, the source papers or the extractions,
+and the task framing from that section.
```

Also add one line to the synthesis-pass prompt (step 3 of the two-paper
path): "Skip §Adversarial Verification and §After Stage 0."

### F2: `.claude/skills/pipeline-spec/references/stage-2-methods-review.md`

```diff
 You are a senior survey methodologist performing a statistical spec review.
-Your job: apply Lens [N] — [Lens Name] — to the surveycore Phase 2 spec.
+Your job: apply Lens [N] — [Lens Name] — to the surveycore spec below.
 
-Read the full spec at: plans/spec-{id}.md
+Read the full spec at: {run-dir}/spec.md
```

### F3: `.claude/skills/pipeline-spec/references/stage-1-draft.md`

```diff
 questions:
-  - question: "Which feature or phase is this spec for?"
-    header: "Phase"
-    multiSelect: false
-    options:
-      - label: "Current phase / next up"
-        description: "The next logical addition to surveycore. Check CLAUDE.md and git log for context."
-      - label: "Later phase"
-        description: "A subsequent phase not yet started."
-      - label: "Feature / bug fix"
-        description: "A targeted feature or fix outside the main phase structure."
-
   - question: "Is there an existing roadmap or upstream spec to reference?"
```

```diff
-  - question: "Are there upstream phase specs that constrain this one?"
+  - question: "Do earlier specs in plans/ constrain this one?"
     header: "Upstream specs"
     multiSelect: false
     options:
       - label: "Yes — I'll share them"
         description: "Share before drafting so constraints are captured."
       - label: "No upstream constraints"
-        description: "This phase is self-contained."
+        description: "This spec is self-contained."
```

```diff
-Confirm the `{id}` with the user if not obvious from context. Default patterns:
-"phase 2" → `phase-2`, "survey-glm" → `survey-glm`. Stage 1 produces ONE
-output file, `spec.md` in the run directory (frozen later to
-`plans/spec-{id}.md`).
+Stage 1 produces one output file, `spec.md` in the run directory (frozen
+later to `plans/spec-{slug}.md`). The slug comes from `pipeline-spec`
+§Setup.
```

### F4: `.claude/skills/pipeline-spec/references/stage-1-draft.md`

```diff
 ## One-document rule
 
 The spec holds the contracts, §Test scenarios, §Not tested and §PR map in
 one document. The section list is in
 `.claude/skills/pipeline-shared/references/artifact-schemas.md` §`spec.md`.
-Where this file differs from that schema, `artifact-schemas.md` wins. The
-two-artifact rule (a separate `test-spec.md` for a tester) is retired.
-
----
-
-## `spec-{id}.md` structure
-
-Model every spec on this structure. Required sections:
-
-| Section | Content |
-|---|---|
-| Header block | Version, date, status |
-| Document Purpose | One paragraph: this is the source of truth |
-| I. Scope | What this phase delivers (table), what it does NOT deliver, class/design support matrix |
-| II. Architecture | File organization tree, shared helpers with signatures |
-| III–N. Function specs | One section per function or component: signature, argument table, output contract, behavior rules, error table |
-| Testing section | Per-function test categories, edge cases, invariant helpers |
-| Quality Gates | Checklist of what "done" means — must be objectively verifiable |
-| Integration section | Contracts with other packages (e.g. surveytidy) |
+Where this file differs from that schema, `artifact-schemas.md` wins.
```

### F5: legacy names in four reference files

Make these replacements on the 18 lines listed in F5:

| Old | New |
|---|---|
| `plans/spec-{id}.md` | `{run-dir}/spec.md` |
| `plans/spec-methods-review-{id}.md` | `{run-dir}/methods-review.md` |
| `plans/spec-review-{id}.md` | `{run-dir}/spec-review.md` |
| `plans/decisions-{id}.md` | `{run-dir}/decisions.md` |
| "Stage 4" as the name of the resolve stage (`stage-4-resolve.md:1`) | "Stage 3r" |

Then, in `.claude/skills/pipeline-spec/SKILL.md`:

```diff
 All artifacts live in the workspace run directory
-(`.claude/skills/pipeline-shared/references/workspace-layout.md`). The
-protocol files in `references/` use legacy `plans/…-{id}.md` names; the
-run-directory names in this file win.
+(`.claude/skills/pipeline-shared/references/workspace-layout.md`).
```

```diff
-Read `.claude/skills/pipeline-spec/references/stage-4-resolve.md` (it keeps
-the old stage numbers). Use BIG mode above 8 findings and SMALL mode
+Read `.claude/skills/pipeline-spec/references/stage-4-resolve.md`. Use BIG
+mode above 8 findings and SMALL mode
 at 8 or fewer.
```

### F6: all-caps emphasis

```diff
# signals.md:3
-... Every pause, block, or halt in the pipeline MUST use one of these.
+... Every pause, block, or halt in the pipeline uses one of these.
# signals.md:5
-Planning-stage reviews (methods review, spec review) do NOT use these signals as verdicts
+Planning-stage reviews (methods review, spec review) do not use these signals as verdicts
# signals.md:21
-Write to `decisions.md` AND return to leader:
+Write to `decisions.md` and return to the leader:
# signals.md:64-65
-- The gate summary shows a regression in a test NOT in scope for this PR
-- Coverage dropped below 95% AND the uncovered lines are in new code
+- The gate summary shows a regression in a test outside this PR's scope
+- Coverage dropped below 95% and the uncovered lines are in new code
# stage-0-comprehension.md:5, 52
-Run Stage 0 before Stage 1 when ANY of the following is true:
+Run Stage 0 before Stage 1 when any of the following is true:
-Work through ALL of these before writing `comprehension.md`:
+Work through all of these before writing `comprehension.md`:
# stage-1-draft.md:98, 120, 122
-- Do NOT restate rules already defined in `code-style.md` or
+- Do not restate rules already defined in `code-style.md` or
-- Every error class in the spec gets: `expect_error(class = ...)` AND
+- Every error class in the spec gets: `expect_error(class = ...)` and
-- S7 validator errors (Layer 1) get `expect_error(class = ...)` ONLY — no snapshot
+- S7 validator errors (Layer 1) get `expect_error(class = ...)` only, no snapshot
# stage-2-methods-review.md:89, 95
-Apply ONLY the checks listed under Lens [N] (copied below). Do not assess
+Apply only the checks listed under Lens [N] (copied below). Do not assess
-Return ALL issues you find, using this exact format for each:
+Return every issue you find, in this format:
# stage-2-methods-resolve.md:113 and stage-4-resolve.md:161
-... if ANY judgment call was resolved.
+... if any judgment call was resolved.
-After all issues are resolved, write a decisions log entry if ANY of these
+After all issues are resolved, write a decisions log entry if any of these
# stage-4-resolve.md:88
-Do NOT rewrite the issue or change the recommendation — just add the
+Do not rewrite the issue or change the recommendation. Add only the
# commit-and-pr/SKILL.md:135, merge-main/SKILL.md:126-127
-asked. Do NOT create the PR until the user approves.
+asked. Do not create the PR until the user approves.
# merge/SKILL.md:101
-Do NOT proceed until the user says yes (or equivalent affirmative). If the
+Do not proceed until the user says yes (or equivalent affirmative). If the
```

`stage-1-draft.md:45` ("ONE output file") changes in the F3 hunk.
