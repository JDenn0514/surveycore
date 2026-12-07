# State Model

Hard-gated per-request state machine. Each request has a run directory under `.surveycore-workspace/runs/{request-id}/` (see `workspace-layout.md`) with a `status.md` file recording transitions.

## States

```
NEW → COMPREHENDED → SPEC_READY → DONE
```

`pipeline-spec` ends at SPEC_READY: the spec, its PR map included, is reviewed and frozen. SPEC_READY is the hand-off to `pipeline-ship`.

Simplified workflow uses a shorter chain:

```
NEW → PLANNED → DONE
```

(See `.claude/skills/pipeline-simplified/SKILL.md`.)

Per-PR progress between SPEC_READY and DONE is recorded in the per-PR artifacts (`implementation.md`, `review.md`, the gate logs) and the §PR map checkboxes in `spec.md`, not as pipeline states.

### Runs started before the slim pipeline

A run whose `status.md` ends in `PLAN_READY` reads as SPEC_READY. Its `spec.md`, `test-spec.md` and `implementation-plan.md` together stand in for the one `spec.md`, and the plan's PR map is the §PR map. Older archives also hold `audit.md` and `shipper.md`; see `artifact-schemas.md` §Retired artifacts.

## Transitions and preconditions

Every transition must satisfy ALL preconditions. A skill that attempts to advance without them MUST refuse and return to the user.

### Full workflow

| From | To | Preconditions |
|---|---|---|
| NEW | COMPREHENDED | `request.md` exists. If the request is methods-heavy (see `planner.md`), `comprehension.md` exists and is non-empty. For a request with no methods, this state is entered automatically with no artifact. |
| COMPREHENDED | SPEC_READY | `spec.md` exists with §Test scenarios, §Not tested and §PR map. `spec-review.md` verdict = PASS. If methods-heavy: `methods-review.md` verdict = PASS. |
| SPEC_READY | DONE | For every PR in §PR map: `implementation.md` exists, `review.md` verdict = PASS, the PR is merged to `develop`, and its checkbox is `[x]`. All worktrees are removed. |

### Simplified workflow

| From | To | Preconditions |
|---|---|---|
| NEW | PLANNED | `request.md` exists with acceptance criteria. `impact.md` exists and routes the change to the simplified workflow. |
| PLANNED | DONE | `implementation.md` exists. `review.md` verdict = PASS (the reviewer is the quality gate). The PR is merged to `develop`. |

## Rules

1. **`status.md` is append-only.** Every transition appends a line:
   ```
   2026-04-21T14:32:11Z  SPEC_READY  (spec-review PASS, methods-review PASS)
   ```
2. **Only orchestrating skills mutate `status.md`.** Agents never write to it.
3. **BLOCK returns the PR to the builder.** Routing and the cycle limit are defined once in `signals.md §BLOCK`.
4. **STOP halts the pipeline.** A reviewer STOP terminates processing; the user must explicitly authorize resume.
5. **HOLD pauses the current state.** Recorded in `decisions.md`; user resolves; pipeline resumes from where it paused.

## Refusal protocol

If a skill or agent is invoked when preconditions are not met, it MUST:

1. Read `status.md`
2. Identify the missing precondition
3. Return to user with:
   - Current state
   - Target state requested
   - Which precondition is missing
   - What artifact or verdict is needed to satisfy it

No silent downgrades. No partial advancement.
