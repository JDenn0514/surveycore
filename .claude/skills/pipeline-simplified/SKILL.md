---
name: pipeline-simplified
description: Default workflow for any surveycore change without a statistical decision in it. Runs planner-lite → builder → leader gates → reviewer → leader ships with commit-and-pr, with no spec review and no comprehension. The reviewer is the quality gate. Escalates to pipeline-spec on repeated BLOCK or scope creep. Offered to the user at request start.
---

# Skill: pipeline-simplified

Take a change from NEW to DONE in one PR: planner-lite → builder → leader
gates → reviewer → leader ships. You are the leader: you run the gates, you
ship, and you talk to the user.

## Smallness criteria

Simplified is the default for any change without a statistical decision in
it. A statistical decision is a choice about an estimator, a variance
formula, linearization, degrees of freedom, a default that moves a published
number, or a method from an attached paper. A change that carries one uses
direct work plus one review pass (`.claude/rules/github-strategy.md`). The
full pipeline, `pipeline-spec` then `pipeline-ship`, runs only when the user
asks for it.

### Simplified fits

- Bug fixes in one area that change no estimate.
- A new argument with a safe default, a new error or warning class.
- Test additions, roxygen and `@examples` fixes, docs, vignettes.
- `DESCRIPTION`, `_pkgdown.yml`, `.Rbuildignore`, lint and CI config.
- Refactors that leave every result identical.

### Direct work plus one review pass

- A new or changed estimator, variance or linearization formula.
- A changed default that moves a standard error or point estimate.
- Any change built from a paper, PDF or reference implementation.
- A new exported function whose correct behaviour is still undecided.

## Offer protocol

Ask the user with AskUserQuestion:

> This change carries no statistical decision. Use the simplified workflow?
>
> - **Simplified**: planner-lite → builder → leader gates → reviewer → ship.
> - **Direct plus review**: direct work, then one opus review pass.
> - **Full**: pipeline-spec → pipeline-ship, with spec review.

When it is not clear whether the change carries a statistical decision, offer
Direct plus review as the default.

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

When it returns, check that `request.md` has the four sections. Then run the
baseline in the foreground, while the tree is still clean:

```bash
bash .claude/scripts/run-gates.sh {run-dir}/logs-baseline --baseline
```

A failing test → HOLD `dirty-baseline` (`pipeline-ship` Step 0).

Done when `request.md` has the four sections, the baseline passing count,
WARN count and coverage are recorded, and `PLANNED` is appended to
`status.md`.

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

Run `pipeline-ship` 2d: update from `develop`, commit the roxygen version
bump, ship with `commit-and-pr`, and ask the user before the merge. Then run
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
