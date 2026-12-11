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
Step 0 baseline → Step 1 order →
for each PR, one at a time:
   2a builder → 2b gates → 2c reviewer → 2d ship → Step 3 post-merge
→ Step 4 DONE → Step 5 archive
```

## Step 0 — Baseline

Before any PR starts, read CI on the head of `develop`. CI ran the full
suite and covr there at the last merge, so the baseline needs no local run.

```bash
gh run list --branch develop --limit 6 --json workflowName,conclusion,headSha,databaseId
gh run view <test-coverage run id> --log | grep -E "\[ FAIL|COVERAGE_PCT"
```

- An R-CMD-check or test-coverage run on the head of `develop` failed → HOLD
  `dirty-baseline`. Do not begin.
- Otherwise record the passing count, the WARN count and the coverage % in
  `decisions.md`.

## Step 1 — Dependency order

Read `spec.md` §PR map and put the PRs in one order:

- PR A comes before PR B when B builds on A's output (the entry's
  "Depends on" line).
- PR A comes before PR B when their files overlap. Overlap fixes the order;
  it never lets both run at once.
- Otherwise keep the map's own PR numbers.

### One PR at a time

Each PR runs its whole cycle, through merge and the post-merge run, before
the next PR's builder starts. Two PRs in flight double the BLOCK cycles you
hold at once, and that is where a finding gets attached to the wrong PR
(issue #165). Disjoint file lists do not prove two PRs are independent: in
dataset-level-metadata, PR 6 needed a helper vocabulary that PR 3 shipped in a
file outside PR 6's list.

Run two builders at once only when the user asks for it in this run. Say the
cost first: more BLOCK cycles held at once, and a dependency found mid-flight
can still make a PR wait after its builder tokens are spent.

## Step 2 — Per-PR cycle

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

In worktree mode, merge the worktree back and copy `implementation.md` out:
the run directory is gitignored, so the merge does not carry it. Then
`git worktree remove --force <path>` and `git worktree prune`.

### 2b. Leader runs the gates

Run the gate script yourself, in the foreground. Background R processes on
this machine die to a memory watchdog.

```bash
logs={run-dir}/prs/pr-{N}-{slug}/logs
mkdir -p "$logs"
bash .claude/scripts/run-gates.sh "$logs" 2>&1 | tee "$logs/gate-summary.txt"
```

This run has no `--tests`: the builder ran the fast suite, and 2d runs the
whole suite once on the tree you push. It takes about a minute, or about 6
minutes when gates 4 and 5 run (`r-package-profile.md` §Validation
commands). Start no second run while one is live: two runs share the
`.Rcheck` directory and corrupt each other's logs.

Route the result:

- A gate FAILs because gate 5 has no `Status:` line → the check died, not
  the package. Re-run gate 5 alone (`R CMD build .`, then
  `R CMD check --as-cran --no-manual --no-tests <tarball>`). If it dies
  again, launch it detached with PowerShell `Start-Process` and wait in a
  foreground until-loop for the `Status:` line.
- Any other FAIL, or a NOTE outside the pre-approved list → send the failure
  to the builder (2a). Re-run the gates after the fix.
- Every gate PASS → 2c.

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
> logs beside it.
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

The BLOCK cycle limit is in `signals.md` §BLOCK.

### 2d. Leader ships

1. Update the branch from `develop`:
   `git fetch origin && git merge origin/develop`. When git refuses because
   of local changes, commit the PR's files first, then merge. This saves a
   CI cycle each time `develop` moves while the PR waits.
2. Run the gates once more, with the whole suite, on the tree you will
   push. Use a Bash `timeout` of 600000:

   ```bash
   logs={run-dir}/prs/pr-{N}-{slug}/logs-final
   mkdir -p "$logs"
   bash .claude/scripts/run-gates.sh "$logs" --tests 2>&1 | tee "$logs/gate-summary.txt"
   ```

   A FAIL → back to the builder (2a), then 2b to 2d again.
3. Commit the `Config/roxygen2/version` bump that gate 1 writes to
   `DESCRIPTION`, as its own `chore:` commit. Do not revert it.
4. Invoke the `commit-and-pr` skill without merge intent. Your `--tests`
   gate run covers its Step 3 pre-flight unless a file changed after it.
5. When CI passes, read the coverage detail of the PR's test-coverage run
   (`r-package-profile.md` §Validation commands). A line that the PR added
   and no test reaches → HOLD: ask the user to add a test (back to the
   builder) or accept the gap in `decisions.md`.
6. Ask the user to approve the merge. On yes, invoke the `merge` skill.

## Step 3 — Post-merge

1. `git checkout develop && git pull`.
2. Run `Rscript -e 'devtools::test()'` in the foreground. A test that passed
   at the baseline and fails now → HOLD `post-merge-regression`.
3. Check the `develop` CI run for the merge commit:
   `gh run list --workflow R-CMD-check --branch develop`.
4. Add the PR's row to `plans/pr-budget-calibration.md` per
   `artifact-schemas.md` §PR budget calibration ledger. Reviewer BLOCKs is
   this PR's count from 2c.
5. Mark the PR `[x]` in §PR map of the run directory's `spec.md`.

Then start the next PR's builder.

## Step 4 — DONE

When every PR in §PR map is marked `[x]`, append `DONE` to `status.md`.

## Step 5 — Archive

1. Run `.claude/skills/pipeline-shared/references/archive-plans.md`.
2. When its step 4 finds a cited document that resolves to no file → HOLD
   `unarchived-citation` with the script's output. The user picks each
   name's exit.
3. Report to the user: the PRs merged, the coverage change (Step 0 against
   the last test-coverage run on `develop`), any STOP, the
   files archived, and any citation marked.

## Signals

HOLD at any stage: pause, write to `decisions.md`, ask the user. BLOCK:
route per 2c. STOP: halt; the user overrides in `decisions.md`. Schemas:
`signals.md`.

## References

- `.claude/skills/pipeline-shared/references/` — `state-model.md`,
  `signals.md`, `artifact-schemas.md`, `r-package-profile.md`,
  `workspace-layout.md`, `archive-plans.md`
- `.claude/agents/builder.md`, `.claude/agents/reviewer.md`
- Why this shape: `archive/slim-pipeline/proposal-slim-pipeline.md`
