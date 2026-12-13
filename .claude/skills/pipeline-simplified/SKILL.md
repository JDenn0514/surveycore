---
name: pipeline-simplified
description: Runs only when the user asks for it ("simplified pipeline", "use pipeline-simplified"). Takes one surveycore change through planner-lite → builder → leader gates → reviewer → leader ships with commit-and-pr, with no spec review and no comprehension. Without that request, a change uses direct work with r-implement (.claude/rules/github-strategy.md).
---

# Skill: pipeline-simplified

Take a change from NEW to DONE in one PR: planner-lite → builder → leader
gates → reviewer → leader ships. You are the leader: you run the gates, you
ship, and you talk to the user.

## When it runs

Only when the user asks for it. `.claude/rules/github-strategy.md` routes
every other change to direct work with `r-implement`, and a statistical
change to direct work plus one review pass. Offer this skill only when one
PR would pass about 700 hand-written lines. Then ask once, and accept a no.

The run must carry no statistical decision: a choice about an estimator, a
variance formula, linearization, degrees of freedom, a default that moves a
published number, or a method from an attached paper.

## Preconditions

- `status.md` says NEW.
- `request.md` exists.
- `impact.md` exists and its smallness test says `eligible-simplified`.

State chain: `NEW → PLANNED → DONE`. See `state-model.md` §Simplified
workflow.

## Step 1 — Planner-lite

Dispatch `planner` with this prompt:

> Simplified workflow. Extend `request.md` with four sections:
> - The change, described plainly.
> - Acceptance criteria, as observable outcomes.
> - The files it touches.
> - The tests that must still pass, and each new assertion.
> Write no `spec.md`. Run no comprehension.

When it returns, check that `request.md` has the four sections. Then check
the baseline as `pipeline-ship` Step 0 says.

Done when `request.md` has the four sections, the baseline is recorded, and
`PLANNED` is appended to `status.md`.

## Step 2 — Builder

Create the branch from `origin/develop`. Dispatch `builder` (`model:
"opus"`) in the main checkout:

> Simplified workflow. Branch: {branch}.
> Request: {run-dir}/request.md. It replaces spec.md for this change.
> Write implementation.md to {run-dir}/implementation.md.
> Read: .claude/agents/builder.md, and r-package-profile.md §Builder
> compliance rules. Project rules auto-load.

The builder writes the code, the tests, the `changelog/` entry,
`implementation.md` and its break-it check. Handle a HOLD for a green
break-it check as `pipeline-ship` 2a says.

Done when `implementation.md` exists with §Break-it check filled.

## Step 3 — Leader gates

Run `pipeline-ship` 2b, with the logs in `{run-dir}/logs`.

Done when every gate passes.

## Step 4 — Reviewer

Dispatch `reviewer` (`model: "opus"`) as in `pipeline-ship` 2c, with
`request.md` in place of `spec.md`. Write `review.md` to
`{run-dir}/review.md`. Route the verdict as `pipeline-ship` 2c says. The
break-it rules there apply here unchanged.

Done when `review.md` says PASS, or the user accepted every gap it lists.

## Step 5 — Ship

Run `pipeline-ship` 2d: update from `develop`, run the gates with
`--tests`, commit the roxygen version bump, ship with `commit-and-pr`, read
the CI coverage detail, and ask the user before the merge. Then run
`pipeline-ship` Step 3 (post-merge tests and the ledger row). The ledger row
has no PR map to count from, so Rows is `—`.

Done when the PR is merged and the post-merge tests pass. Append `DONE` to
`status.md`.

## Escalation to the full pipeline

Escalate when any of these happens:

- The builder raises a HOLD twice for spec ambiguity.
- The reviewer's third BLOCK on this PR (the limit is in `signals.md`
  §BLOCK).
- The change grows past what one person can review in one PR, about 700
  hand-written lines.
- The acceptance criteria depend on a method the user did not describe.

To escalate:

1. Append `ESCALATED — {reason}` to `status.md`.
2. Start `pipeline-spec` at Stage 0 or Stage 1, with `request.md`,
   `decisions.md` and the partial work as context.

Keep the work done so far. The planner writes a fresh spec from what the run
learned; the partial code may be discarded.

When the change turns out to carry a statistical decision, do not escalate.
Append `SWITCHED — statistical decision` to `status.md` and finish with
direct work plus one review pass (`.claude/rules/github-strategy.md`).

## Signals

- **HOLD**: pause, ask the user, then resume or escalate.
- **BLOCK** (reviewer): route per `pipeline-ship` 2c.
- **STOP** (reviewer): halt; the user overrides in `decisions.md`.

## References

- `.claude/skills/pipeline-ship/SKILL.md` §2a to §2d, Step 3
- `.claude/skills/pipeline-shared/references/state-model.md` §Simplified
  workflow
- `.claude/skills/pipeline-shared/references/signals.md`
- `.claude/skills/pipeline-shared/references/r-package-profile.md`
- `.claude/skills/pipeline-shared/references/workspace-layout.md` (run
  directory layout)
- `.claude/agents/planner.md`, `builder.md`, `reviewer.md`
