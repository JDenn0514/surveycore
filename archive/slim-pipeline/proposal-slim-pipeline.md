# Proposal: a slimmer pipeline

**Date:** 2026-11-10
**Status:** Applied on `develop` on 2026-12-07, in the commit that moved
this file here (no PR, by the user's choice). Applied after two trials:
analysis-cell-performance (D17 to D31) and nonprob-warn-once (T1 to T6).
Two changes from the text below: the break-it check runs on every PR, not
only numerical PRs, and the leader runs the gates in the foreground, not the
reviewer. `tester.md` and `shipper.md` are kept, marked unused, until token
cost is measured.

## Summary

The pipeline becomes three steps:

1. **Spec and plan.** One document holds the behaviour, the test scenarios,
   and the PR map.
2. **Build.** One builder per PR reads everything.
3. **Review and ship.** One reviewer per PR reads everything, runs the gates,
   and ships with `commit-and-pr`.

This removes the `pipeline-implement` skill, the `tester` and `shipper`
agents, the spec/test-spec split, and the mandatory PR split. It keeps the
spec step, the methods review, `decisions.md`, the archive, the baseline and
post-merge checks, and the calibration ledger.

## Why

The evidence comes from the archive entries in `CLAUDE.md` and from
`plans/pr-budget-calibration.md`.

### The gates now catch little

| Arc | PRs | Tester BLOCKs | Reviewer BLOCKs | Other |
|---|--:|--:|--:|---|
| replicate-oracle-tests | 9 | 0 | 0 | |
| replicate-scale-jkn-bootstrap | 5 | 0 | 0 | |
| replicate-fay-rho | 9 | 0 | 0 | 1 STOP: missing `tolerance =` |
| replicate-supplied-args | 6 | 0 | 1 | BLOCK: older `NEWS.md` advice made false |

The one STOP was a missing argument that a line in the builder brief now
prevents. The one BLOCK needed a reader of the whole change, which the
reviewer already is.

### The isolation rule makes most of the errata

The builder may not read `test-spec.md`. So a value that the test-spec fixes
and the builder needs cannot reach the builder.

- replicate-scale-jkn-bootstrap: 6 of its 10 errata (E-1 to E-10) have this
  cause. Its archive note says a builder task "must transcribe every closed
  value it needs".
- domain-marker-logical: D23 cost a tester BLOCK. Six functions were named in
  `test-spec.md` only.
- replicate-oracle-tests: S3, S6 and N3 have the same shape. The archive note
  says "a count and the prose governing it should live in the same artifact."

The isolation rule was there to stop the builder from writing code that
passes the listed scenarios and nothing else. Two other checks now cover that
risk better (see §What we give up).

### The PR budget forces splits on a weak measure

- A PR must stay at or under 12 test-spec rows and 8 acceptance criteria, or
  it splits.
- The ledger shows the row count ranks PRs backwards on replicate-oracle-tests.
  #284 had 10 rows and 48 added lines. #285 had 3 rows and 84 added lines.
- The ledger has 27 rows. The schema says to re-derive the bound after 20.
  Nobody has done it.
- Each extra PR costs a full CI cycle and a merge. as-svydesign-bridge took
  three CI cycles for one PR because `develop` moved while it waited.

### The review loops are heavy

- `pipeline-spec` runs 5 to 6 methods lenses and 6 spec lenses, each with up
  to 3 passes.
- `pipeline-implement` runs 5 more plan lenses, with up to 3 passes.
- Two of the plan lenses are mechanical (PR Budget, File Completeness). One
  (Acceptance Criteria) exists only because the spec and the test-spec are
  separate.

## The new shape

### Step 1: `pipeline-spec` (changed)

| Stage | Now | Proposed |
|---|---|---|
| 0 Comprehension | When methods-heavy or a paper is attached | Keep as it is |
| 1 Draft | `spec.md` + `test-spec.md`, each sufficient alone | One `spec.md` with a §Test scenarios section. Cross-references allowed. |
| 2 Methods review | 5–6 sonnet lenses | Keep for methods-heavy work. This is where the statistical judgment is. |
| 3 Spec review | 6 sonnet lenses, up to 3 passes | One opus reviewer, plus one optional delta pass |
| New: 4 PR map | Separate skill (`pipeline-implement`) | Planner writes the PR map in the same pass, as §PR map in the spec |
| 5 Freeze | Copies to `plans/` | Keep as it is |

The spec reviewer in stage 3 also checks the PR map, against two questions:

- Does each PR's tests pass on merge without a later PR's code?
- Does every function contract and every test scenario belong to a PR?

### Step 2: build (changed)

- One builder (opus) per PR. It reads the whole spec, the PR's entry in the
  PR map, and `decisions.md`.
- The builder writes the code, the tests, the roxygen, and `implementation.md`.
- For a numerical PR, the builder records one break-it check in
  `implementation.md`: change one default or formula, and name the tests that
  turn red.
- Keep the worktree for risky PRs.

### Step 3: review and ship (changed)

- One reviewer (opus) per PR. It reads everything: spec, decisions, the diff,
  `implementation.md`.
- The reviewer runs the gates itself: full tests, the warning baseline,
  `devtools::check()`, `pkgdown::check_pkgdown()`, `air format --check` on the
  PR's own files.
- For a numerical PR, the reviewer runs its own break-it check, on a default
  or formula that the builder did not pick. A check that leaves every test
  green is a BLOCK.
- The reviewer writes `review.md` with PASS, BLOCK or STOP, as now.
- On PASS, the session runs `commit-and-pr`. It updates the branch from
  `develop` before it opens the PR.
- Keep the baseline check, the post-merge test run, the ledger row, and the
  archive procedure.
- The baseline check is one call:
  `bash .claude/scripts/run-gates.sh {workspace-run-dir}/logs-baseline --baseline`.
  It runs the test suite once and full covr once, and gives the passing
  count, the WARN count and the package coverage %. It does not run
  R CMD check, because CI ran R CMD check on `develop` at the last merge.
  This replaces three commands (`devtools::test()`, `devtools::check()` with
  tests, `covr::package_coverage()`) that ran the suite three times, about
  34 minutes. `pipeline-ship` Step 0 and `pipeline-simplified` Step 1 now
  say this.
- After `chore/gate-speed` merges, the per-PR covr gate runs only the test
  files mapped to the changed `R/` files and reports no package total. The
  95% floor is then enforced by the CI test-coverage job only. A reviewer
  who needs the package figure reads it from that job.

### `pipeline-simplified` (changed)

- Builder and reviewer, no tester. The reviewer is the gate.
- Make it the default for any change without a statistical decision in it.

### PR budget (changed)

- The budget becomes advisory. It does not force a split.
- Measure size by the number of new test blocks and the estimated hand-written
  lines, as the ledger's own note suggests. Keep the row count as a column for
  now, so the ledger can show which measure predicts better.
- Target one PR per unit that one person can review, up to about 700
  hand-written lines.
- The planner may keep a large unit whole. It records the reason in
  `decisions.md`.
- Remove the two "shortcuts to resist" rows that forbid this ("This unit is
  atomic", "PR 3 is over budget").

## What we give up

| Lost | How the new shape covers it |
|---|---|
| A tester that never saw the code's intent | The reviewer runs the gates and its own break-it check. The oracle rule in `testing-surveycore.md` already stops the round-trip tests that let a wrong default pass. |
| Protection against code written to pass the listed scenarios only | The break-it check catches it. A test set that stays green under a broken default is the failure that matters, and P1/P2 on replicate-oracle-tests found it this way. |
| A separate shipper agent | `commit-and-pr` does the same work. PRs 3 to 6 of replicate-supplied-args already shipped without it. |
| Five plan lenses | One reviewer pass. The two mechanical lenses become checklist lines. |

## Files to change

| File | Change |
|---|---|
| `.claude/skills/pipeline-spec/SKILL.md` | One spec document; one spec reviewer; add the PR map stage |
| `.claude/skills/pipeline-implement/` | Delete. Point its triggers to `pipeline-spec`. |
| `.claude/skills/pipeline-ship/SKILL.md` | Remove the tester and shipper steps; the reviewer runs the gates; ship with `commit-and-pr` |
| `.claude/skills/pipeline-simplified/SKILL.md` | Replace the tester with the reviewer |
| `.claude/skills/pipeline-shared/references/pipeline-isolation.md` | Replace with a short note: every agent reads the spec and `decisions.md` |
| `.claude/skills/pipeline-shared/references/artifact-schemas.md` | Merge the spec and test-spec schemas; make §PR budget advisory; add the block-count column |
| `.claude/skills/pipeline-shared/references/state-model.md` | Remove PLAN_READY as its own state, or make it the end of `pipeline-spec` |
| `.claude/agents/tester.md`, `.claude/agents/shipper.md` | Delete, or keep unused until the trial ends |
| `.claude/agents/builder.md`, `.claude/agents/reviewer.md` | Remove the "never reads" lists; add the break-it check |
| `.claude/agents/planner.md` | One spec document plus the PR map |

## Trial before the full change

Try the new shape on one arc before you delete anything.

- The candidate is analysis-cell-performance. Its spec, test-spec and decisions
  are in `plans/` now, not yet committed. Merge its spec and test-spec into one
  document and ship it the new way.
- Compare it with the last two arcs on:
  - errata recorded during the build;
  - BLOCKs and STOPs;
  - PR count and CI cycles;
  - total tokens (`explain-usage` or the profiler from PR #157);
  - defects found after merge.
- If the trial does as well on defects and costs less, apply the file changes
  above in one `chore/` PR.
