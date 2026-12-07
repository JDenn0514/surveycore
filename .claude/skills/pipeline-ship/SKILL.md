---
name: pipeline-ship
description: >
  Ships a SPEC_READY spec.md PR by PR, one PR at a time: builder, leader
  gates, reviewer, then the leader opens and merges each PR with
  commit-and-pr. Use when the user says "ship the spec", "ship the plan",
  "execute the plan" or "run the PRs", or after pipeline-spec reaches
  SPEC_READY.
---

# Skill: pipeline-ship

Take a request from SPEC_READY to DONE. Each PR in `spec.md` §PR map runs
one cycle: builder → leader gates → reviewer → leader ships. You are the
leader: you run the gates, you ship, and you talk to the user.

## Preconditions

- `status.md` says SPEC_READY. A run whose `status.md` says PLAN_READY reads
  as SPEC_READY.
- `spec.md` in the run directory has a §PR map.
- The working tree is clean.
- Local `develop` is up to date with `origin/develop`.

## Flow

```
SPEC_READY
   │
   ▼
Step 0 baseline (tests + full covr on develop)
   │
   ▼
for each PR, one at a time, in dependency order:
   │
   ├─ 2a builder → code, tests, changelog entry, implementation.md
   ├─ 2b leader runs the gates in the foreground, reads the Status line
   ├─ 2c reviewer → review.md (PASS / BLOCK / STOP)
   ├─ 2d leader ships with commit-and-pr; the user confirms the merge
   └─ Step 3 post-merge test run + ledger row → next PR
   │
   ▼
Step 4 DONE → Step 5 archive
```

## Step 0 — Baseline

Before any PR starts, run in the foreground:

```bash
bash .claude/scripts/run-gates.sh {run-dir}/logs-baseline --baseline
```

It runs the test suite once and full covr once. Its summary gives the
passing count, the WARN count and the package coverage %. It does not run
`R CMD check`: CI ran it on `develop` at the last merge.

- A test fails → HOLD `dirty-baseline`. Do not begin.
- Otherwise record the three figures. Every PR's gate run compares against
  them.

Done when the three figures are recorded in `decisions.md`.

## Step 1 — Dependency order

Read `spec.md` §PR map. For each PR, note the files it touches. Put the PRs
in one order:

- PR A comes before PR B when B builds on A's output (the entry's
  "Depends on" line).
- PR A comes before PR B when their files overlap. Overlap fixes the order;
  it never lets both run at once.
- Otherwise keep the map's own PR numbers.

Done when you have one ordered list.

### One PR at a time

Each PR runs its whole cycle, through merge and the post-merge run, before
the next PR's builder starts. Two PRs in flight double the BLOCK cycles you
hold at once, and that is where a finding gets attached to the wrong PR
(issue #165). Disjoint file lists do not prove two PRs are independent: in
dataset-level-metadata, PR 6 needed a helper vocabulary that PR 3 shipped in a
file outside PR 6's list.

Run two builders at once only when the user asks for it in this run. Say the
cost first: each extra PR in flight adds a BLOCK cycle and a reviewer pass to
hold at the same time, and a dependency found mid-flight can still make a PR
wait after its builder tokens are spent.

## Step 2 — Per-PR cycle

Take the first PR in the order. Run 2a to 2d and Step 3 for it. Then take the
next PR.

### 2a. Builder

Create the PR's branch from `origin/develop`, with the name the PR map gives.

Decide the isolation. Use `isolation: "worktree"` for a risky PR, for
example one that changes estimator or variance code. Run any other PR in the
main checkout on its branch. A worktree opens on a stale `main` commit, so a
worktree dispatch states the base sha and tree hash and tells the builder to
`git reset --hard` to the base when they differ.

Tell the user: "Dispatching the builder for PR {N} ({slug})."

Dispatch one `builder` agent (`model: "opus"`):

> PR: {N} — {slug}. Branch: {branch}. Base: {sha}, tree {tree}.
> Spec: {run-dir}/spec.md. Read all of it; your PR is §PR map entry {N}.
> Decisions: {run-dir}/decisions.md.
> Comprehension: {run-dir}/comprehension.md (if present).
> Earlier PRs: §Errata of each earlier {run-dir}/prs/pr-*/implementation.md
> and review.md.
> Write implementation.md to {run-dir}/prs/pr-{N}-{slug}/implementation.md.
> Read: .claude/agents/builder.md, and r-package-profile.md §Builder
> compliance rules. Project rules auto-load.

Wait for the builder's report.

- **HOLD for a green break-it check.** The builder changed a line and no test
  turned red. Send the builder back to add a test that turns red. Two
  exceptions: you name a planned block in a later PR that catches the change,
  or the user accepts the gap. Record either exception in `decisions.md`.
- **Any other HOLD.** Resolve it with the user per `signals.md`, then resume
  the builder.

In worktree mode, merge the worktree back. Then copy `implementation.md` out
of the worktree: the run directory is gitignored, so the merge does not carry
it. Then remove the worktree (`git worktree remove --force <path>` and
`git worktree prune`).

Done when the PR's changes and `implementation.md` are in the main checkout,
and no worktree is left.

### 2b. Leader runs the gates

Run the gate script yourself, in the foreground. Background R processes on
this machine die to a memory watchdog.

```bash
logs={run-dir}/prs/pr-{N}-{slug}/logs
mkdir -p "$logs"
bash .claude/scripts/run-gates.sh "$logs" 2>&1 | tee "$logs/gate-summary.txt"
```

Use a Bash `timeout` of 600000. If the harness moves a long run to the
background, wait for it with a foreground until-loop on the summary file.
Start no second run while one is live: two runs share the `.Rcheck`
directory and corrupt each other's logs.

Then read the results:

1. **Summary.** Every gate PASS, or the named log of each FAIL.
2. **The `R CMD check` Status line.** Open
   `logs/gate-5-check.log` and find the `Status:` line yourself. When the
   check dies, the script still prints PASS with "Status line missing".
   No Status line means the check did not run. Re-run gate 5 alone:
   `R CMD build .`, then
   `R CMD check --as-cran --no-manual --no-tests <tarball>`. When it dies
   again, launch it detached with PowerShell `Start-Process` and wait in a
   foreground until-loop for the `Status:` line.
3. **Warnings.** Compare the gate 2 WARN count with the Step 0 baseline.

Route the result:

- A gate fails, the Status line shows an ERROR or WARNING, a NOTE is outside
  the pre-approved list in `r-package-profile.md`, or the WARN count is above
  the baseline → send the failure to the builder (2a). Re-run the gates after
  the fix.
- All clean → 2c.

Done when you have read a `Status:` line with 0 ERRORs and 0 WARNINGs, and
the WARN count is not above the baseline.

### 2c. Reviewer

Tell the user: "Gates pass for PR {N}. Dispatching the reviewer."

Dispatch one `reviewer` agent (`model: "opus"`):

> PR: {N} — {slug}. Branch: {branch}, in the main checkout.
> Spec: {run-dir}/spec.md (§PR map entry {N}). Decisions:
> {run-dir}/decisions.md. Comprehension: {run-dir}/comprehension.md (if
> present).
> Implementation: {run-dir}/prs/pr-{N}-{slug}/implementation.md.
> Diff: `git diff develop` plus `git status --short` for new files.
> Gate results: {run-dir}/prs/pr-{N}-{slug}/logs/gate-summary.txt and the
> logs beside it. Status line: {the line you read}. WARN count: {n}, baseline
> {n}.
> Write review.md to {run-dir}/prs/pr-{N}-{slug}/review.md.
> Read: .claude/agents/reviewer.md.

Route the verdict:

- **PASS** → 2d.
- **BLOCK, code defect** → send the BLOCK body to the same builder with
  SendMessage, so it keeps its context. State in the message: "Your worktree
  was merged back and removed. Work in the main checkout at {path}; run
  `git status` there before you edit." Dispatch a fresh builder only when
  the first one is gone. After the fix, re-run 2b and 2c.
- **BLOCK, spec defect** → route to `pipeline-spec` for an erratum.
- **BLOCK for a green break-it check** → ask the user: add a test (back to
  the builder), or accept the gap. The reviewer cannot accept it. Record an
  accepted gap in `decisions.md`, then go to 2d.
- **STOP** → halt. Write a HOLD to `decisions.md`. The user must resolve it
  before you resume.

Count BLOCKs per PR. The cycle limit and the `repeated-block` HOLD are in
`signals.md` §BLOCK.

Done when `review.md` says PASS, or the user accepted every gap it lists.

### 2d. Leader ships

1. Update the branch from `develop`:
   `git fetch origin && git merge origin/develop`. When git refuses because
   of local changes, commit the PR's files first, then merge. When the merge
   changed any file, re-run 2b. This saves a CI cycle each time `develop`
   moves while the PR waits (as-svydesign-bridge took three).
2. Commit the `Config/roxygen2/version` bump that the gate run's
   `devtools::document()` writes to `DESCRIPTION`, as its own `chore:`
   commit (analysis-cell-performance D26). Keep it; do not revert it.
3. Invoke the `commit-and-pr` skill without merge intent. Its Step 3
   pre-flight (`devtools::check()`, `devtools::test()`) is covered by your
   gate run on this tree; skip it unless a file changed after the gates.
   The skill checks the PR's `changelog/` entry, commits, opens the PR
   against `develop` with the user's approval of the draft, and watches CI.
4. When CI passes, ask the user to approve the merge. On yes, invoke the
   `merge` skill.

Done when the PR is squash-merged into `develop`.

## Step 3 — Post-merge

1. `git checkout develop && git pull`.
2. Run `Rscript -e 'devtools::test()'` in the foreground. A test that passed
   at the baseline and fails now → HOLD `post-merge-regression`.
3. Check the `develop` CI run for the merge commit:
   `gh run list --workflow R-CMD-check --branch develop`.
4. Add one row for this PR to `plans/pr-budget-calibration.md`, per
   `artifact-schemas.md` §PR budget calibration ledger. Rows is the PR map's
   scenario count. Blocks is the number of new `test_that()` blocks the PR
   added. Tester BLOCKs is `n/a`. Reviewer BLOCKs is this PR's count from
   2c. Follow-up fixes is `—`. When the ledger has no Blocks column yet, add
   it after Rows and fill `—` in every older row.

5. Mark the PR `[x]` in §PR map of the run directory's `spec.md`.

Done when the tests pass on `develop`, the ledger row is written and the PR
is marked. Then start the next PR's builder.

## Step 4 — DONE

When every PR in §PR map is marked `[x]`, append `DONE` to `status.md`.

## Step 5 — Archive

1. Run the procedure in
   `.claude/skills/pipeline-shared/references/archive-plans.md`. The slug
   comes from the frozen spec's filename, `plans/spec-{slug}.md`, or from the
   run directory name.
2. When its step 4 finds a cited document that resolves to no file → HOLD
   `unarchived-citation` with the script's output. The user picks each
   name's exit, from `archive-plans.md` step 4.
3. Report to the user: the PRs merged, the coverage change, any STOP, the
   files archived, and any citation marked in step 2.

## Signals

- **HOLD**, any stage: pause, write to `decisions.md`, ask the user.
- **BLOCK** (reviewer): route per 2c.
- **STOP** (reviewer): halt; the user overrides in `decisions.md`.

Schemas and the BLOCK cycle limit: `signals.md`.

## References

- `.claude/skills/pipeline-shared/references/state-model.md`
- `.claude/skills/pipeline-shared/references/signals.md`
- `.claude/skills/pipeline-shared/references/artifact-schemas.md`
- `.claude/skills/pipeline-shared/references/r-package-profile.md`
- `.claude/skills/pipeline-shared/references/workspace-layout.md`
- `.claude/skills/pipeline-shared/references/archive-plans.md`
- `.claude/agents/builder.md`, `.claude/agents/reviewer.md`
- Why this shape: `archive/slim-pipeline/proposal-slim-pipeline.md`
