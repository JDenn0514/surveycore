---
name: merge
description: >
  Merges an open pull request targeting `develop` after CI passes. Trigger on
  "merge this" or any phrase combining "merge" with a branch or PR reference
  (e.g., `/merge 42`). Never merges to `main` — use `/merge-main` for
  releases.
---

# Merge Skill

## Limits

- **Never merge to `main`.** If the PR targets `main`, abort immediately and
  redirect the user to `/merge-main`.
- **Never merge when any CI check is failing.** If CI has failures, stop and
  hand off to `r-implement`. A runner cancel (Step 3) is not a failure.
- **Always require explicit user confirmation** before executing the merge.
- Cannot write or edit `.R` source files or test files.

---

## Step 1 — Find the PR

```bash
gh pr view --json number,title,baseRefName,headRefName,url,statusCheckRollup
```

- If an explicit PR number was passed (e.g., `/merge 42`), use:
  ```bash
  gh pr view 42 --json number,title,baseRefName,headRefName,url,statusCheckRollup
  ```
- If no PR exists for the current branch, report:
  > "No open PR found for this branch. Open a PR first (e.g., with
  > `/commit-and-pr`), then re-invoke `/merge`."
  Stop.

Store: `prNumber`, `prTitle`, `baseRefName`, `prUrl`, `statusCheckRollup`.

---

## Step 2 — Verify target is `develop`

If `baseRefName != "develop"`:

> "PR #N targets `{baseRefName}`, not `develop`. This skill only merges
> feature branches to `develop`. For releases, use `/merge-main`."

Stop immediately.

---

## Step 3 — Check CI status

Inspect `statusCheckRollup` from Step 1:

| Check state | Action |
|---|---|
| All checks `SUCCESS` | Proceed to Step 4 |
| Any check `IN_PROGRESS` or `QUEUED` | Wait — see below |
| Any check `FAILURE` | Show failure summary, stop — see CI failure block below |
| No checks (empty rollup) | Warn user that CI has not run yet; ask whether to proceed or wait |
| A check `CANCELLED`, or `FAILURE` with no failed step | Check for a runner cancel — see below |

**Runner cancel:** GitHub had no free machine for the job, so no R code ran.
Read the job's annotations (the job id ends the check's `detailsUrl`):

```bash
gh api repos/{owner}/{repo}/check-runs/<job-id>/annotations --jq '.[].message'
```

- The text "The job was not acquired by Runner" is a runner cancel. Run the
  job again once: `gh run rerun <run-id> --failed`.
- If the cancelled check is not required (on `develop`, only
  `ubuntu-latest (release)` is), tell the user which check it is and that
  no code ran. Merge on the other checks if the user agrees.
- If it is required, wait for the re-run to pass.
- Any other annotation text is a failure: use the row above.

**Waiting for in-progress CI:**

Find the run ID from the rollup (or via `gh run list --branch <branch> --limit 1`)
and watch it:

```bash
gh run watch <run-id> --exit-status
```

This blocks until the run completes. If it exits non-zero, treat as FAILURE.

**CI failure handoff block:**

```
CI check failed for PR #N.

Failed check: <check-name>
Run URL: <run-url>

Invoke `/r-implement` to diagnose and fix the failure, then re-invoke
`/merge` after the fix is pushed and CI passes.
```

Stop.

---

## Step 4 — Confirmation gate

Show and wait for explicit user approval:

> "CI passed. PR #N (`{headRefName}` → `develop`): *{prTitle}*
>
> Squash-merge this PR?"

Do not proceed until the user says yes (or equivalent affirmative). If the
user says no or asks to cancel, stop and report: "Merge cancelled."

---

## Step 5 — Squash merge

The merge runs through the GitHub API; no local checkout is needed:

```bash
gh pr merge <prNumber> --squash
```

If the command fails, report the error verbatim and stop.

**Do not add `--delete-branch`.** It tries to check out `develop` in the
current worktree, which fails when another worktree holds `develop`, and the
branch cleanup half-fails after a good merge.

**Branch cleanup** (after a successful merge):

When `git worktree list` shows another worktree with `headRefName` checked
out, remove it first:

```bash
git worktree remove <worktree-path>
```

Then delete the remote and local branches:

```bash
git push origin --delete <headRefName>
git branch -D <headRefName>
```

---

## Step 6 — Done

Report:

> "Merged: {prUrl}"
