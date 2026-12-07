# Signal System

Three named signals govern all inter-agent and agent-to-user communication during pipeline execution. Every pause, block, or halt in the pipeline MUST use one of these. No ad-hoc `AskUserQuestion` calls.

Planning-stage reviews (methods review, spec review) do NOT use these signals as verdicts — they use the review verdicts defined at the bottom of this file.

## HOLD

**Emitted by:** the planner, the builder, or the leader. The reviewer emits no HOLD.
**Means:** I cannot proceed without a decision from the user.
**Outcome:** pipeline pauses at current state. User resolves. Pipeline resumes.

### Valid triggers

- **planner**: methodology ambiguity; user must choose between two defensible designs
- **builder**: spec is silent on a behavioral decision the implementation forces; or its break-it check leaves every test green
- **leader**: CI failure whose cause is unclear (flake vs real); user approval needed to retry or halt. Also a break-it gap that the reviewer wrote for the user to accept.

### Required body

Write to `decisions.md` AND return to leader:

```
## HOLD — {agent} — {YYYY-MM-DD HH:MM}

**Where**: {stage, file, PR, test name as applicable}
**What**: One-sentence description of the open question
**Why I can't decide**: Which authority or input is missing
**Options** (if any): Enumerate with tradeoffs
**What I need**: One sentence — the exact input required to resume
```

## BLOCK

**Emitted by:** reviewer only (in `review.md`)
**Means:** The PR does not satisfy `spec.md`, or a convergence check failed.
**Outcome:** the leader sends the BLOCK back to the same builder via SendMessage. A BLOCK that traces to the spec routes to pipeline-spec instead.

**Cycle limit (authoritative):** 3 BLOCKs per PR. BLOCKs 1 and 2 trigger re-dispatch; the 3rd escalates to HOLD with classification `repeated-block`. Other documents point here — do not restate the number elsewhere.

### Valid triggers

The trigger list is in `.claude/agents/reviewer.md` Steps 1 to 7. One trigger applies to the builder's check as well as the reviewer's: a break-it check that leaves every test green is a BLOCK. Its two exceptions are in `artifact-schemas.md` §`review.md`.

### Required body

The reviewer writes `review.md` with verdict=BLOCK per `artifact-schemas.md` §`review.md`. Its §Decision names the agent to re-dispatch, builder or planner, and why.

### Escalation

On the 3rd BLOCK for the same PR (see cycle limit above), the orchestrating skill escalates to HOLD with classification `repeated-block` and the user decides: extend cycles, re-spec, or abandon.

## STOP

**Emitted by:** reviewer only
**Means:** The change is unsafe to ship.
**Outcome:** pipeline halts entirely. User must explicitly override in `decisions.md` with justification.

### Valid triggers

- A test in the PR uses a tolerance looser than `spec.md` §Test scenarios fixes (Tolerance Integrity violation)
- A test in the PR skips a required check (e.g., `skip_if_not_installed()` on a non-optional gate)
- Builder implemented behavior not in the spec (scope creep introducing behavioral change)
- The gate summary shows a regression in a test NOT in scope for this PR
- Coverage dropped below 95% AND the uncovered lines are in new code
- A profile gate failed and the gate summary labels it non-blocking (reviewer disagrees)

### Required body

Reviewer writes `review.md` with verdict=STOP and:

```
## STOP — {YYYY-MM-DD HH:MM}

**Category**: {tolerance-relaxation | test-skip | scope-creep | unflagged-regression | coverage-floor | gate-misclassification}
**Evidence**: direct quote or diff from the offending artifact
**Why this is unsafe**: One paragraph
**What must happen before resume**: Exact fix, as a list
```

The leader ships a PR only when its latest `review.md` verdict is PASS.

## Resume protocol

After the user resolves a HOLD or overrides a STOP, the resolving decision is appended to `decisions.md`:

```
## Resolution — {YYYY-MM-DD HH:MM}

**Signal resolved**: {HOLD or STOP reference}
**Decision**: One sentence
**Authorized by**: user
**Resume from state**: {state name}
```

The skill then advances the pipeline from the recorded state.

## Review verdicts (planning stages)

Methods reviews and spec reviews aggregate their lens findings into one of three verdicts. These are verdicts on a document, not pipeline signals — the words BLOCK and HOLD are reserved for the signals above.

| Verdict | Condition | Routing |
|---|---|---|
| **PASS** | No BLOCKING finding, no REQUIRED-UNAMBIGUOUS finding, no JUDGMENT_CALL finding | Freeze stage may run |
| **FAIL** | Any BLOCKING or REQUIRED-UNAMBIGUOUS finding | Route to the stage's resolve counterpart; loop until PASS |
| **NEEDS-DECISION** | Any JUDGMENT_CALL finding | Orchestrating skill raises a HOLD signal; user decides; then resolve and re-review |
