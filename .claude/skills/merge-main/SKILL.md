---
name: merge-main
description: >
  Use when all feature work is merged to `develop` and the batch is ready to
  ship to `main`. Handles the full release workflow: NEWS.md update, version
  bump, develop → main PR, CI monitoring, merge, tagging, and post-release
  dev version bump. Trigger when the user says "merge to main", "release time",
  "prepare release", "release vX.Y.Z", or "merge develop to main".
  This skill edits only NEWS.md and DESCRIPTION, never R source files, test
  files or other source code.
---

# Merge-Main Skill

## Write scope

The only files you may edit are `NEWS.md` and the `Version:` field of
`DESCRIPTION`. If a `.R` file needs a change, stop, report what you found,
and ask the user how to proceed.

---

## Session Recovery — Check This Before Starting

```bash
grep "^Version:" DESCRIPTION
gh pr list --base main --head develop --state all --limit 1
git tag -l "v*" --sort=-creatordate | head -3
```

| Observation | Resume point |
|---|---|
| Version is `X.Y.Z.9000`, no release PR | Step 1 (fresh start) |
| Version bumped to `X.Y.Z`, no release PR yet | Step 4 (check, then commit and PR) |
| Release PR open, CI pending or running | Step 7 (monitor CI) |
| Release PR merged, tag `vX.Y.Z` absent | Step 9 (tag) |
| Tag exists, `develop` version not yet `.9000` | Step 10 (dev bump) |
| Tag exists, `develop` version back to `.9000` | Release is done — report, nothing to do |

---

## Step 1: Pre-flight

```bash
git branch --show-current
git status
```

- **Not on `develop`: STOP.** Tell the user to `git checkout develop` first.
- **Working tree not clean:** report what is uncommitted. Ask the user
  whether to stash or commit it.
- The repo must allow merge commits (GitHub → Settings → General → Pull
  Requests). If only squash is enabled, Step 8's `--merge` fails; ask the
  user to enable merge commits first.

Ask the user for the release version:

> "What version is this release? (Current DESCRIPTION version: X.Y.Z.9000)"

Do not infer it. Then show what changed since the last release tag:

```bash
git describe --tags --abbrev=0 origin/main
git log <last-tag>..develop --oneline
```

---

## Step 2: Draft NEWS.md

List the changelog files added since the last release tag, and read each one:

```bash
git diff <last-tag>..develop --name-only | grep "^changelog/"
```

Draft the new section per `refs/news-format.md`. **Show the draft to the
user.** Do not write `NEWS.md` until the user approves it.

---

## Step 3: Write NEWS.md and Bump DESCRIPTION

1. Insert the approved section at the very top of `NEWS.md`, above the
   previous `# surveycore` header.
2. In `DESCRIPTION`, change `Version: X.Y.Z.9000` to `Version: X.Y.Z`.

---

## Step 4: Run devtools::check()

```bash
Rscript -e "devtools::check()"
```

**Required:** 0 errors, 0 warnings, ≤2 notes. **If it fails: STOP.** Report
the failure. A fix in R source belongs to the user. Re-run after the fix.

---

## Step 5: Commit and Push to develop

```bash
git add NEWS.md DESCRIPTION
git status   # verify only those two files are staged
git commit -m "$(cat <<'EOF'
chore(release): bump version to X.Y.Z

Co-Authored-By: <trailer from session guidance>
EOF
)"
git push origin develop
```

---

## Step 6: Create PR develop → main

```bash
gh pr list --base main --head develop
```

If a PR exists, report its URL and skip to Step 7.

Draft the body from `refs/release-pr-template.md`, with the new NEWS.md
section under "What's in this release". **Show the draft to the user.** Do
not create the PR until the user approves.

```bash
gh pr create \
  --base main \
  --title "chore(release): bump version to X.Y.Z" \
  --body "$(cat <<'EOF'
<approved-body>
EOF
)"
```

Report the PR URL.

---

## Step 7: Monitor CI

```bash
gh run list --branch develop --limit 3
gh run watch <run-id> --exit-status > /dev/null 2>&1
echo "CI exit: $?"
```

**If CI fails:** check the Known CI Issues appendix first. Otherwise read
`gh run view <run-id> --log-failed 2>&1 | tail -40` and report the failure.
A fix to `.R` files belongs to the user; resume monitoring after it is
pushed to `develop`.

**If CI passes:** go to Step 8.

---

## Step 8: Merge the PR

Ask the user explicitly:

> "CI passed. Ready to merge `develop` → `main` and release vX.Y.Z?
> This will merge PR #N and tag the release."

Do not merge without a yes. Use a regular merge, not a squash:

```bash
gh pr merge <pr-number> --merge
```

---

## Step 9: Tag on main

```bash
git fetch origin main
git checkout main
git pull
```

Confirm the tag message with the user. Suggested format:
`Phase N complete: <one-line summary of what this release adds>`.

```bash
git tag -a vX.Y.Z -m "<confirmed-tag-message>"
git push origin vX.Y.Z
```

---

## Step 10: Post-release Dev Bump

```bash
git checkout develop
git pull
```

In `DESCRIPTION`, change `Version: X.Y.Z` to `Version: X.Y.Z.9000`.

```bash
git add DESCRIPTION
git commit -m "$(cat <<'EOF'
chore(post-release): bump version to X.Y.Z.9000

Co-Authored-By: <trailer from session guidance>
EOF
)"
git push origin develop
```

---

## Step 11: Done

Report: the PR merged to `main`, the tag pushed, `develop` bumped to
`X.Y.Z.9000`. Suggest a GitHub Release with the NEWS.md section as its body,
at `https://github.com/<owner>/surveycore/releases/tag/vX.Y.Z`.

---

## Appendix: Known CI Issues & Fixes

| Log signature | Cause | Fix |
|---|---|---|
| `GPG verification failed` or `error verifying signature` in the Codecov upload step | Codecov signing key rotation | `skip_validation: true` on the `codecov/codecov-action` step in `.github/workflows/test-coverage.yaml` (applied in `8012e5e`); if it recurs, confirm the flag is still there |
| `pkgdown` build fails with `Error in curl::curl_fetch_memory` | Network timeout during the pkgdown build | Re-trigger the run; if it fails twice, check the URL |
| A job cancelled with no failed step; its annotation reads `The job was not acquired by Runner of type hosted` | No free GitHub runner, most often for macOS; no R code ran | `gh run rerun <run-id> --failed`. A release ships only after macOS passes, so re-run until it does; if it keeps failing, report it to the user |
