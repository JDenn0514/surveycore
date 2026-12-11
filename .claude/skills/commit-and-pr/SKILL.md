---
name: commit-and-pr
description: >
  Commits staged changes, opens a pull request against develop, and monitors CI
  for surveycore feature branches. Does not write or edit R source files or
  test files; use r-implement for code changes first.
  Trigger when the user says "commit", "make a PR", "open PR", "submit this
  work", "PR time", "commit and PR", "commit and merge", "commit, PR, and merge",
  "ship it", or "land it".
---

# Commit and PR Skill

## Write scope

**Your write surface is exactly one file:**
`changelog/{type}-{slug}.md` — the changelog entry for this branch.
Everything else in this skill is git and `gh` commands.

If you notice code that should change, add a `TODO:` note to the PR body,
report it to the user, and ask whether to invoke `r-implement` or note it as
a TODO.

---

## Session Recovery — Check This Before Starting

Derive the resume point from the environment:

```bash
gh pr view --json state,mergedAt,url 2>/dev/null
gh run list --branch <branch-name> --limit 1
```

| Observation | Resume point |
|---|---|
| No PR for this branch | Step 1 (fresh start) |
| PR open, CI queued or running | Step 8 (monitor CI) |
| PR open, latest CI run failed | Step 9 (handoff — see `refs/ci-monitoring.md`) |
| PR open, CI passed, not merged | Step 10 |
| PR merged | Step 12 (archive), then done |

---

## Step 1: Orientation

```bash
git branch --show-current
git log develop..HEAD --oneline
git status
```

**If on `main` or `develop`: STOP.** Tell the user that the work must be on a
feature branch cut from `develop`.

**Detect merge intent:** if the invocation included "commit and merge",
"commit, PR, and merge", "ship it" or "land it", announce: "Merge after CI
will be performed." Remember it for Step 10. A resumed session loses the
intent; the user re-requests the merge or runs `/merge`.

---

## Step 2: Changelog Entry (REQUIRED before any commit)

Read `refs/changelog-workflow.md` for the name, format and validation rules.

1. Check whether `changelog/{type}-{slug}.md` already exists for this work.
2. **If not:** create it per `refs/changelog-workflow.md`, using
   `git log develop..HEAD --oneline` for `## Changes`.
3. **If it exists:** check it against §Validation Rules there.

**If the entry is missing or empty, STOP** and report the expected path,
`changelog/{type}-{slug}.md`. Do not commit until it exists and is populated.

---

## Step 3: Pre-flight Checks

When the gates ran with `--tests` on this tree in this session
(`pipeline-ship` 2d does this), skip this step. Otherwise run
`bash .claude/scripts/run-gates.sh <log-dir> --tests` in the foreground, with
a Bash `timeout` of 600000. CI runs the rest (`r-package-profile.md`
§Validation commands).

**If a gate fails: STOP.** Report the failure and ask the user to invoke
`r-implement`, then re-invoke `commit-and-pr`.

---

## Step 4: Stage and Commit

```bash
git status
```

If a `.R` source or test file appears that was not part of this task, stop
and report it to the user before staging.

Stage SPECIFIC files by name — never `git add -A` or `git add .`. Always
include the changelog file.

Commit format, types and scopes: `.claude/rules/github-strategy.md`. End the
message with the Co-Authored-By trailer the session guidance gives. Pass the
message via HEREDOC:

```bash
git commit -m "$(cat <<'EOF'
feat(variance): implement two-phase Taylor variance estimation

Co-Authored-By: <trailer from session guidance>
EOF
)"
```

- Never amend; create a new commit for a fix.
- Never skip pre-commit hooks (`--no-verify`). When a hook fails, fix the
  issue, re-stage, and create a NEW commit.

---

## Step 5: Check for Existing PR

```bash
gh pr view 2>/dev/null && echo "PR EXISTS" || echo "NO PR"
```

If a PR exists: report its URL and skip to Step 8.

---

## Step 6: Draft and Approve PR

Draft a Conventional Commit title and a body from
`.github/PULL_REQUEST_TEMPLATE.md`. **Show the draft to the user.** Revise if
asked. Do not create the PR until the user approves.

---

## Step 7: Push and Create PR

```bash
git push -u origin <branch-name>

gh pr create \
  --base develop \
  --title "<approved-title>" \
  --body "$(cat <<'EOF'
<approved-body>
EOF
)"
```

Report the PR URL to the user.

---

## Step 8: Monitor CI

Follow `refs/ci-monitoring.md` (it holds Step 9). Return here for Step 10
when CI passes.

---

## Step 10: CI Passed — Merge Check

- **Merge requested in Step 1:** go to Step 11.
- **No merge requested, or in doubt:** report the PR URL and stop.

---

## Step 11: Optional Merge (only when merge was requested at invocation)

Invoke the `merge` skill (`/merge <prNumber>`). It asks the user for
explicit confirmation. If the user declines, stop — do not retry. After a
successful merge, go to Step 12.

---

## Step 12: Archive Plan Files (post-merge only)

Take the slug from the branch name (`feature/get-variance` →
`get-variance`). Run `.claude/skills/pipeline-shared/references/archive-plans.md`.
When its step 4 stops closeout, report the script's output and let the user
pick each name's exit.
