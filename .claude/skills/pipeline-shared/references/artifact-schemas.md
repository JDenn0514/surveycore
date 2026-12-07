# Artifact Schemas

Every `.md` artifact in the workspace follows a fixed schema. Orchestrating skills validate these sections before advancing state.

## `request.md`

```
# Request — {slug}

## Intent
{1–3 sentences: what the user asked for}

## Acceptance criteria
- {bullet list of observable outcomes}

## Attachments
- {any papers, PDFs, external references the user provided}
```

## `impact.md`

```
# Impact — {slug}

## Estimated scope
- Files touched: {count and list}
- Exported functions added/changed: {list}
- New dependencies: {list or "none"}
- CRAN-relevant: {yes/no — DESCRIPTION change, export change, new vignette}

## Smallness test (criteria: pipeline-simplified/SKILL.md)
- Result: eligible-simplified | full-required
- Rationale: {one sentence}
```

## `comprehension.md` (methods-heavy only)

```
# Comprehension — {slug}

## Problem
{one paragraph in your own words}

## Formulas
{restated math; bind symbols to args/columns}

## Gotchas
- {edge case} — {what to watch for}

## Reference mapping
- {paper/package} §{section} → {design decision}

## Assumptions
- {implicit constraint} — {why it matters}
```

## `spec.md`

One document per request. The builder and the reviewer of every PR read all
of it. Cross-references inside it are allowed. A count and the prose that
governs it live in the same section.

```
# Spec — {slug}

**Status**: DRAFT | METHODS_REVIEWED | SPEC_READY
**Target version**: X.Y.Z.9000

## Scope
### In
### Out

## Architecture
- Files touched: {list}
- Functions added: {signatures}
- Functions modified: {signatures}
- Class changes: {list or "none"}

## Function contracts
For each function:
### `fn_name(args)`
- **Signature**: {full signature}
- **Arguments**: each with semantics, NULL behavior, valid range
- **Returns**: class, shape, columns, attributes
- **Errors**: one row per named error class (see plans/error-messages.md)
- **Warnings**: one row per named warning class
- **Edge cases**: empty, single-row, all-NA, degenerate — behavior specified

## Quality gates
- {invariants that must hold}

## Test scenarios
### Reference oracle
- {package/function/version}
### Datasets
- {dataset → purpose}
### `fn_name`
| Row | Scenario | Data | Assertion | Tolerance |
|---|---|---|---|---|
| {section.n} | {happy path, error class, edge case, invariant} | {dataset} | {what the block asserts} | {value or —} |
### Tolerances
- Point estimates: 1e-10
- SE / variance: 1e-8
- CI bounds: 1e-6
- Deviations, each with its reason: {list}

## Not tested
| Case | Reason | Line a broken version would change |
|---|---|---|
| {case} | {why no scenario is needed} | {file:line} |

## PR map
{entries per §PR map below}

## Pipeline tier
recommended | optional — {justification}
```

Row ids (`{section.n}`) are stable: the PR map, `implementation.md` and
`review.md` cite rows by id.

The per-PR gates are those of `.claude/scripts/run-gates.sh`. The spec does
not list them.

### PR map

```
## PR map
- [ ] PR 1: feature/{branch-slug} — {one-line goal}
  - **Size** — {n} scenario rows | {n} new test_that() blocks | ~{n} hand-written lines (see §PR budget)
  - **Covers** — contracts: {fn names}; rows: {row ids}
  - **Tasks** — TDD sub-steps explicit
    1. Write failing test for {behavior}
    2. Implement {function}
    3. Verify test passes
  - **Acceptance criteria** — observable outcomes before merge
  - **Files touched** — exact write surface, `changelog/{type}-{slug}.md` included
  - **Depends on** — {earlier PR numbers, or "none"}
  - **Pipeline tier**: recommended | optional
- [ ] PR 2: ...
```

Rules for the map:

- Each PR's tests pass on merge without a later PR's code.
- Every function contract and every §Test scenarios row belongs to exactly
  one PR.
- Files touched lists every file the PR changes: source, tests, `man/`,
  `NAMESPACE`, the `changelog/` entry. `NEWS.md` is never in it; the user
  writes `NEWS.md` from the `changelog/` entries at the merge to `main`
  (nonprob-warn-once U5).
- Two PRs that share a file state which one comes first.
- A PR of one task and one row merges into its neighbour.
- PRs ship one at a time, in map order.

### PR budget

The budget is advisory. It never forces a split.

| Measure | How to count |
|---|---|
| New `test_that()` blocks | The blocks the PR adds. |
| Hand-written lines | The planner's estimate of added lines in `R/` and `tests/`, excluding `tests/testthat/_snaps/`. |
| Scenario rows | The §Test scenarios rows the PR covers. Kept for the ledger only. |

Target: one PR per unit that one person can review, up to about 700
hand-written lines. The planner may keep a larger unit whole and records the
reason in `decisions.md`.

Estimated line counts have run 2.5x to 6x under the real diff (five trial
plans). The ledger records the real additions, so read an estimate as a
lower bound. Why the budget is advisory: the old bound of 12 rows forced
splits, and on replicate-oracle-tests the row count ranked PRs backwards
(#284: 10 rows, 48 lines; #285: 3 rows, 84 lines). Source:
`archive/slim-pipeline/proposal-slim-pipeline.md`.

### PR budget calibration ledger

`plans/pr-budget-calibration.md` holds one row per merged PR. The leader in
`pipeline-ship` adds the row after the merge, when the real diff is known.

```
| Merged | PR | Rows | Blocks | Additions | Adds/row | Tester BLOCKs | Reviewer BLOCKs | Follow-up fixes |
|---|---|---|---|---|---|---|---|---|
| 2026-09-08 | #241 | 9 | — | 232 | 25.8 | 0 | 1 | — |
```

- **Rows**: the scenario rows the PR covered.
- **Blocks**: the new `test_that()` blocks in the PR. Rows written before
  the slim pipeline read `—`. The first leader to add a row after this
  change adds the column and fills `—` for the older rows.
- **Tester BLOCKs**: `n/a` for slim-pipeline PRs.
- **Reviewer BLOCKs**: the run's own count for the PR.
- **Follow-up fixes**: not known at merge time, so it starts as `—`.

Read Additions and Blocks from the merge commit:

```bash
git diff --numstat "{merge_sha}^1" "{merge_sha}" -- R tests \
  ':(exclude)tests/testthat/_snaps' | awk '{a += $1} END {print a+0}'
git diff "{merge_sha}^1" "{merge_sha}" -- tests | grep -cE '^\+test_that\('
```

The second command counts calls that start a line. A comment or a title that
names `test_that(` does not start a line, so it does not count.

To backfill `Follow-up fixes`, list the later merged PRs that name the ledger
PR:

```bash
gh pr list --state merged --limit 100 --json number,title,body --jq '.[] | select((.title + .body) | test("#241")) | .number'
```

Count a follow-up fix only when the later PR changed behaviour the ledger PR
shipped. A PR that only archives plans names earlier PRs too (#204 and #227
name #194).

The ledger shows which size measure, rows or blocks, predicts additions and
rework, and whether a larger PR draws more BLOCKs and follow-up fixes.

## `implementation.md` (per PR)

```
# Implementation — PR {n} — {slug}

## Write surface
- {file} — {created | modified | deleted}

## Summary
{what was implemented, in 3–5 bullets}

## Task checklist
- [x] {task 1}
- [x] {task 2}

## Break-it check
- Line changed: {file:line} — {before} → {after}
- Tests run: {files}
- Turned red: {count} expectations in {count} blocks — {block titles}
- Reverted: yes
- Result: {red | all green — raised as HOLD}

## Errata
- {E-a}: {where the build departs from spec.md} — cause: {why}
  (or "none")

## Signals raised
- {HOLD references, if any}
```

The break-it check runs on every PR. A check that leaves every test green is
recorded as such and raised as a HOLD to the leader.

The builder runs the targeted and fast test runs it needs. It does not run
`R CMD check` or `run-gates.sh`; the leader's gate run is the gate record.

## `review.md` (per PR)

```
# Review — PR {n} — {slug}

**Verdict**: PASS | BLOCK | STOP
**Date**: {YYYY-MM-DD HH:MM}

## Gate results read
- Summary: {path of the leader's gate summary}
- Logs: {log directory}
- R CMD check Status line: {as the leader read it}
- Test warnings: {n} against baseline {n}

## Convergence checks
- Spec coverage: {the PR covers its §PR map contracts and rows — y/n}
- Test coverage of spec: {every covered row has a block that asserts it — y/n}
- Tolerance integrity: {tests use the §Test scenarios tolerances — y/n}
- Scope discipline: {the write surface matches Files touched — y/n}
- Regression safety: {the gate summary shows no test outside scope changed state — y/n}
- NEWS.md check: {NEWS.md untouched, release note in the changelog/ entry — y/n}

## Break-it check
- Builder's check: {red | all green}
- Line changed: {file:line} — {before} → {after} (a point the builder did not pick)
- Turned red: {count} expectations in {count} blocks — {block titles}
- Reverted: yes
- Gap: {none | caught by planned block {title} in PR {m} | open — the leader asks the user}

## Errata
- {R-n}: {fact later PRs need, or a spec error} — cause: {why}
  (or "none")

## Decision
{1–3 sentences: why PASS, BLOCK, or STOP}

## STOP (if verdict=STOP)
(See signals.md STOP schema)
```

A break-it check, the builder's or the reviewer's, that leaves every test
green is a BLOCK. Two exceptions: the reviewer names a planned block in a
later PR that catches it, or the user accepts the gap. The reviewer cannot
accept a gap; it writes the gap under Gap, and the leader asks the user.

## `status.md`

Append-only log. One line per transition:

```
{timestamp ISO8601}  {state}  ({justification})
```

Example:

```
2026-04-21T14:32:11Z  NEW
2026-04-21T14:38:00Z  COMPREHENDED  (no methods — auto)
2026-04-21T15:10:22Z  SPEC_READY    (spec-review PASS)
2026-04-21T17:55:00Z  DONE          (PR 1, PR 2 merged)
```

## `decisions.md`

Append-only log of HOLD and STOP signals and their resolutions. See `signals.md` for body schemas.

## Retired artifacts

The slim pipeline no longer produces `test-spec.md`,
`implementation-plan.md`, `plan-review.md`, `audit.md` or `shipper.md`.
Archives written before it contain them. Their schemas are in the git
history of this file, and the reasons for the change are in
`archive/slim-pipeline/proposal-slim-pipeline.md`.
