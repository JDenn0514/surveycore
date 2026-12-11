---
name: pipeline-spec
description: >
  Takes a surveycore request from NEW to SPEC_READY: comprehension, one
  spec.md with test scenarios and a PR map, methods review, one opus spec
  review. Runs only when the user asks for it: "start planning", "pipeline
  it", "draft spec", "draft the plan", "implementation plan" or "build the
  plan", or when a PR map needs review or its findings resolved. A
  statistical change without that request uses direct work plus one review
  pass (.claude/rules/github-strategy.md).
---

# Skill: pipeline-spec

Drive a request from NEW to SPEC_READY. The output is one `spec.md`: the
behaviour, the function contracts, §Test scenarios, §Not tested and §PR map.
Its schema is `artifact-schemas.md` §spec.md. SPEC_READY means the spec,
including its PR map, is reviewed and frozen; `pipeline-ship` starts there.

## When to use

The full pipeline is for a change that carries a statistical decision:

- a new estimator or variance formulation;
- a change to numerical behaviour, such as a default that moves a published
  standard error;
- a method taken from a paper or from another package.

Route every other change to `pipeline-simplified`.

## Preconditions

- Current state is NEW, or the workspace does not exist yet.
- The user has described what they want.
- Any attached papers or PDFs are available.

## Stage routing

| Stage | Purpose | Output | Next state |
|---|---|---|---|
| 0 | Deep Comprehension (methods-heavy or paper attached) | `comprehension.md` | COMPREHENDED |
| 1 | Planner drafts `spec.md`, PR map included | `spec.md` | DRAFT |
| 2 | Methods review (5 lenses + Literature lens) | `methods-review.md` | METHODS_REVIEWED |
| 2r | Resolve methods findings | updated `spec.md` | DRAFT (loop) |
| 3 | Spec review (one opus reviewer) | `spec-review.md` | SPEC_REVIEWED |
| 3r | Resolve spec findings, then one optional delta pass | updated `spec.md` | SPEC_REVIEWED or HOLD |
| 4 | Freeze and advance | copies in `plans/`; status SPEC_READY | SPEC_READY |

All artifacts live in the workspace run directory
(`.claude/skills/pipeline-shared/references/workspace-layout.md`).

## Stage selection

Pick the stage from the current `status.md` state, what the user just said,
and which artifacts exist. When that leaves it unclear, ask:

```
question: "Which stage of the spec workflow?"
header: "Stage"
options:
  - label: "Stage 0 — Deep Comprehension (paper/methods-heavy)"
    description: "Extract formulas, gotchas, and reference mappings from an attached paper or PDF. Produces comprehension.md before drafting begins."
  - label: "Stage 1 — Draft the spec"
    description: "Write spec.md, with its test scenarios and PR map, from the request."
  - label: "Stage 2 — Methods review"
    description: "Run methodology lenses over an existing draft. Includes Literature Lens if comprehension.md exists."
  - label: "Stage 3 — Spec review"
    description: "One opus reviewer checks the spec and its PR map."
  - label: "Stage 3r — Resolve findings"
    description: "Work through open findings from methods or spec review and log decisions."
```

## Setup (before Stage 0)

1. Set `{slug}` from the user's description ("survey-glm" → `survey-glm`).
   Ask when it is ambiguous.
2. Create the run directory `.surveycore-workspace/runs/{YYYY-MM-DD-slug}/`
   per `workspace-layout.md`.
3. Write `request.md` and `impact.md` per `artifact-schemas.md`.
4. Append `NEW` to `status.md`.

Done when the run directory holds `request.md`, `impact.md` and a
`status.md` that ends in `NEW`.

## Stage 0 — Deep Comprehension

Read `.claude/skills/pipeline-spec/references/stage-0-comprehension.md` for
the protocol, including the "When to run" criteria. Also check whether the
user attached papers, PDFs or markdown copies of articles, and how many.

When the work is not methods-heavy and no paper is attached, append
`COMPREHENDED  (no methods — auto)` to `status.md` and go to Stage 1.

### One paper, or methods-heavy with no paper

1. Dispatch `planner`:
   > Run Stage 0 (Deep Comprehension) per
   > `.claude/skills/pipeline-spec/references/stage-0-comprehension.md`.
   > Write `comprehension.md` to the workspace run directory.
   > If a paper was attached, read it in full before writing.
   > Stop after `comprehension.md`. Skip §Adversarial Verification and
   > §After Stage 0: the leader runs the check, and Stage 1 drafts the spec.
   > Paper/attachment: {path or content}
2. Check that `comprehension.md` restates the problem, gives formulas with
   symbol bindings, and lists at least one gotcha, one reference mapping and
   the assumptions. Re-dispatch with the gap named when it does not.
3. Run §Verify comprehension.md below, then append `COMPREHENDED` to
   `status.md`.

### Two or more papers

One agent that reads several full papers has little room left to synthesise
them. Extract first:

1. In one turn, dispatch one `extractor` agent per paper. Each writes
   `extraction-{slug}.md` to the run directory; take the slug from the file
   name or a short paper title.
2. Check each extraction for at least one formula with symbol bindings, one
   gotcha and one reference claim. Re-dispatch a thin one.
3. Dispatch `planner`:
   > Run Stage 0 (Deep Comprehension), synthesis pass only. Extraction agents
   > have read the papers. Their outputs: {list every extraction-{slug}.md}
   >
   > Synthesise them into `comprehension.md` per
   > `.claude/skills/pipeline-spec/references/stage-0-comprehension.md`
   > §Output structure. Look for:
   > - conflicts between sources (two formulas for one quantity);
   > - assumptions that only one paper states;
   > - gotchas that several sources share;
   > - citations: merge every Citation section into one, and keep each
   >   [NOT FOUND] flag as written.
   >
   > Work from the extractions only. Skip §Adversarial Verification and
   > §After Stage 0: the leader runs the check.
4. Run the coherence check from the single-paper path. Write each
   cross-paper conflict the planner could not settle to `decisions.md` as a
   HOLD, and settle it with the user before Stage 1.
5. Run §Verify comprehension.md below, then append `COMPREHENDED` to
   `status.md`.

### Verify comprehension.md

The planner cannot spawn agents, so the leader runs
`stage-0-comprehension.md` §Adversarial Verification: one Explore agent
(`model: "sonnet"`) per section, then one `planner` fix pass, at most 2
rounds. Give each agent its section, the source papers or the extractions,
and the task framing from that section.

## Stage 1 — Draft

Ask the user the questions in `stage-1-draft.md` §Before Writing Anything,
with `AskUserQuestion`. The planner has no tool to ask them. Then dispatch
`planner`:

> Draft `spec.md` in the workspace run directory per
> `.claude/skills/pipeline-shared/references/artifact-schemas.md` §spec.md,
> in one pass: contracts, §Test scenarios, §Not tested and §PR map. Take the
> section guidance from
> `.claude/skills/pipeline-spec/references/stage-1-draft.md`; where that file
> describes two artifacts, `artifact-schemas.md` wins and the answer is one
> document. Skip its §Before Writing Anything; the answers are below.
> Answers to the pre-draft questions: {answers}
> {If comprehension.md exists: "Read comprehension.md at {path} first."}

On return, check the sections against the schema. This check is mechanical;
Stage 3 judges quality.

Done when `spec.md` has every schema section, every §Not tested case carries
a reason, and every §PR map entry has all its fields. Then append `DRAFT` to
`status.md`.

## Stage 2 — Methods review

Read `.claude/skills/pipeline-spec/references/stage-2-methods-review.md` for
the protocol, and test its Trigger Condition.

When it applies, dispatch 5 Explore subagents in parallel, one per lens, and
a sixth for Lens 6 (Literature Cross-Check) when `comprehension.md` exists.
Pass `model: "sonnet"` on each: a lens agent scans one document against one
named criterion. Collect the findings into `methods-review.md` and set the
verdict, PASS, FAIL or NEEDS-DECISION, per `signals.md` §Review verdicts.

When it does not apply, append `(Stage 2 N/A — {reason})` to `status.md`.

### Methods-review loop budget

Why a cap: one feature ran 7 review passes, about $300 API-equivalent.

1. Pass 1 is the only full-panel pass: every lens, the whole document.
2. Passes 2 and 3 are delta passes: at most 2 Explore agents, reading only
   the sections the resolver changed (it lists their headings first) and the
   findings they verify.
3. A pass whose findings need no change to the spec ends the loop with PASS.
4. Findings still open after pass 3 go to the user as a HOLD.

## Stage 2r — Resolve methods findings

Read `.claude/skills/pipeline-spec/references/stage-2-methods-resolve.md`.

- Unambiguous findings: apply them in one batch, then re-run the affected
  lenses.
- Judgment calls: ask the user with `AskUserQuestion`, one at a time; record
  each answer in `decisions.md`; apply it; re-run the affected lens.

Done when `methods-review.md` reads PASS, inside the loop budget above.

## Stage 3 — Spec review

Dispatch one reviewer with the Agent tool, `subagent_type:
"general-purpose"` and `model: "opus"`:

> Review `{run-dir}/spec.md` as one reader. Read it whole, with
> `decisions.md`, `comprehension.md` if present, and every file in `R/` and
> `tests/` the spec names. Apply each checklist line below to the whole
> spec. Write findings to `{run-dir}/spec-review.md` in the format of
> `.claude/skills/pipeline-spec/references/stage-3-review.md` §Issue Format
> and §Output Structure, and set the verdict per
> `.claude/skills/pipeline-shared/references/signals.md` §Review verdicts.
> The full question list for lines 1 to 6 is in `stage-3-review.md`
> §Six Review Lenses.
>
> Contracts and scenarios:
> 1. DRY: no behaviour, validation or error is described twice.
> 2. Test completeness: the 13 categories hold for every exported function,
>    each N/A carries a reason, and a function with numeric output has an
>    oracle scenario.
> 3. Contract completeness: arguments, argument order, returns, print
>    output, and error and warning tables with classes from
>    `plans/error-messages.md`.
> 4. Edge cases: NA, zero, out-of-range, empty and single-level inputs;
>    all-NA outcome, empty domain, single PSU; each across every design type.
> 5. Engineering level: no missing boundary behaviour, and no abstraction
>    with fewer than two real call sites.
> 6. API coherence: the function does what its name says for every input
>    class, and no realistic workflow gives a silently wrong result.
>
> PR map (rules in `artifact-schemas.md` §PR map):
> 7. Each PR's tests pass on merge without a later PR's code.
> 8. Every function contract and every §Test scenarios row belongs to
>    exactly one PR.
> 9. Each PR's size sits inside the advisory budget
>    (`artifact-schemas.md` §PR budget), or `decisions.md` records why the
>    unit stays whole.
> 10. Every file a PR touches is in its Files touched list, the `changelog/`
>     entry included.
>
> Cases left untested:
> 11. For every case in §Not tested, the stated reason holds. Test the
>     reason against the code: name the line a broken version of that case
>     would change, and say whether any planned scenario turns red on it.
>     Why: nonprob-warn-once T2 R-2, where the stated reason was wrong and
>     the case was the arc's only real test gap.
>
> Done when every line has been applied to the whole spec and each finding
> names its line number, the spec section and the fix.

Keep the reviewer's agent ID for the delta pass.

Done when `spec-review.md` exists with a verdict and a finding count for
each of the 11 lines.

## Stage 3r — Resolve spec findings

Read `.claude/skills/pipeline-spec/references/stage-4-resolve.md`. Use BIG
mode above 8 findings and SMALL mode at 8 or fewer.

1. Ask the user about each judgment call with `AskUserQuestion`, and record
   each answer in `decisions.md`.
2. Dispatch `planner` to apply every finding and every answer to
   `spec.md`. The planner lists the changed section headings first.
3. Delta pass, optional: send the same reviewer, by SendMessage, the list of
   resolved findings and changed headings. It re-checks those findings only
   and updates `spec-review.md`. Run it when a resolution changed more than
   the finding's own written fix, or when a finding was BLOCKING. Skip it
   when every resolution applied the written fix word for word, and mark
   those findings resolved yourself.
4. There is no third pass. Findings open after the delta pass go to the user
   as a HOLD.

Done when `spec-review.md` reads PASS, or the open findings are with the
user as a HOLD.

## Stage 4 — Freeze and advance

Run on PASS from Stage 3 and, when it applied, Stage 2. Every finding is
resolved and `decisions.md` is complete before the freeze: an edge case
found during implementation is a spec bug.

1. Copy the durable artifacts into `plans/` with the `-{slug}` suffix
   (`workspace-layout.md` §Lifecycle): `plans/spec-{slug}.md`,
   `plans/decisions-{slug}.md`, and `plans/comprehension-{slug}.md` when it
   exists.
2. Append `SPEC_READY` to `status.md`.
3. Report to the user: the path of `spec-{slug}.md`, then one row per PR
   (number, branch, scenarios, new `test_that()` blocks, estimated
   hand-written lines), then the next step, `pipeline-ship`.

Done when the `plans/` copies match the run directory and `status.md` ends
in `SPEC_READY`.

## Signal handling

- HOLD from any stage, or a NEEDS-DECISION verdict: pause, write to
  `decisions.md`, ask the user with `AskUserQuestion`, then resume.
- FAIL from methods review routes to Stage 2r; FAIL from spec review routes
  to Stage 3r.
- This skill raises no BLOCK and no STOP; those belong to `pipeline-ship`.

## References

- `.claude/skills/pipeline-shared/references/artifact-schemas.md`
- `.claude/skills/pipeline-shared/references/state-model.md`
- `.claude/skills/pipeline-shared/references/signals.md`
- `.claude/skills/pipeline-shared/references/workspace-layout.md`
