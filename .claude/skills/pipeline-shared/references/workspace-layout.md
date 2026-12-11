# Workspace Layout

Per-request runtime artifacts live under `.surveycore-workspace/`, a gitignored directory at the repo root. Durable documentation artifacts (specs, archived plans) live in `plans/` and are committed.

## Directory structure

```
<repo-root>/
├── .surveycore-workspace/          (gitignored)
│   └── runs/
│       └── {request-id}/
│           ├── status.md           state transitions (append-only)
│           ├── request.md          user intent
│           ├── impact.md           scope assessment
│           ├── comprehension.md    optional — methods-heavy only
│           ├── spec.md             contracts, test scenarios, PR map
│           ├── methods-review.md   Stage 2 verdict
│           ├── spec-review.md      Stage 3 verdict
│           ├── decisions.md        HOLD/STOP resolutions log
│           ├── {measurement}.md    any measured evidence — see below
│           └── prs/
│               └── pr-{n}-{slug}/
│                   ├── implementation.md   builder output
│                   ├── review.md           reviewer output
│                   └── logs/               leader's gate logs and summary
└── plans/                          (committed)
    ├── spec-{slug}.md                shipped spec, copied from workspace
    ├── comprehension-{slug}.md       shipped comprehension (if exists)
    └── decisions-{slug}.md           shipped decisions log
```

A `pipeline-simplified` run has one PR and no `prs/` level. Its
`implementation.md`, `review.md` and `logs/` sit in the run directory, and
`request.md` replaces `spec.md`.

Runs and archives from before the slim pipeline also hold `test-spec.md`,
`implementation-plan.md`, `plan-review.md`, `audit.md` and `shipper.md`.
The slim pipeline writes none of them.

## What each agent reads

The pipeline has no information barriers. Every agent reads `spec.md` and
`decisions.md`. The builder and the reviewer read everything for their PR:
the whole spec, the diff, `implementation.md` and earlier PRs' errata. The
reviewer also reads the leader's gate results.

The old rule kept the builder from the test scenarios, and it caused most of
the errata: replicate-scale-jkn-bootstrap traced 6 of its 10 errata to it,
and domain-marker-logical D23 cost a BLOCK. The break-it check in
`builder.md` and `reviewer.md` now guards against tests written to pass the
listed scenarios only. Source: `archive/slim-pipeline/proposal-slim-pipeline.md`.

## Measurement documents

A document holding measured evidence goes in the run directory, beside
`spec.md`. Name it for what it measures — `measurements.md`,
`verification-d4.md`, `audit-empirical.md`.

The archive step copies every `.md` in the run directory, so a measurement
written here survives the feature. One written anywhere else does not, and a
decision that cites it becomes an argument a reader cannot check. That is
what happened to seven SETTLED decisions in `archive/haven-labelled/`
(issue #217).

## Request ID

Format: `YYYY-MM-DD-{slug}` where slug is a short kebab-case name for the change. Example: `2026-04-21-get-anova`. All artifacts for this request go in `runs/2026-04-21-get-anova/`.

Durable artifact filenames in `plans/` use the slug alone: `spec-{slug}.md`, not `spec-{id}.md`.

## Lifecycle

- **At request start**: the orchestrating skill creates `runs/{id}/` and writes `request.md`, `impact.md` and `status.md` (with line `NEW`).
- **During work**: agents write their outputs into the run directory. Status transitions are appended to `status.md`.
- **At each freeze**: the orchestrating skill copies the durable artifacts into `plans/` with a `-{slug}` suffix, so each phase's output survives a fresh session:
  - At SPEC_READY: `spec.md`, `comprehension.md` (if present), `decisions.md`
  - At DONE: final `decisions.md`
  A later copy overwrites the earlier one.
- **Archiving**: after the final PR merges, `archive-plans.md` moves the `plans/` artifacts into `archive/{slug}/` and copies every `.md` in the run directory in beside them. Gate logs and `status.md` stay untracked.

## Per-PR subdirectories

`prs/pr-{n}-{slug}/` holds the builder output, the reviewer output and the leader's gate logs for one PR, so one PR's agents never overwrite another's.

## What NOT to put in workspace

- Production code (lives in `R/`, `tests/testthat/`)
- Release notes (in the PR's `changelog/` entry, committed)
- CRAN submission docs (`cran-comments.md`, committed)
