---
name: pipeline-shared
description: Shared reference files for the pipeline-* skill family. Not invoked directly — the orchestrating skills read the references by path.
disable-model-invocation: true
---

# Skill: Pipeline Shared

Shared references for `pipeline-spec`, `pipeline-ship` and `pipeline-simplified`. The orchestrating skills and the dispatched agents read them by path.

| File | Purpose |
|---|---|
| `references/state-model.md` | States, transitions and preconditions |
| `references/signals.md` | HOLD / BLOCK / STOP vocabulary and review verdicts |
| `references/workspace-layout.md` | `.surveycore-workspace/` structure and what each agent reads |
| `references/artifact-schemas.md` | Required sections for each `.md` artifact |
| `references/r-package-profile.md` | Gate meanings and R-specific rules not in `.claude/rules/` |
| `references/archive-plans.md` | Post-merge archiving of `plans/` docs to `archive/{slug}/` |
| `scripts/check-citations.sh` | Citation check used by `archive-plans.md` |
