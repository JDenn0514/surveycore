# Changelog: chore/macos-ci-scope

**Branch:** `chore/macos-ci-scope`
**Status:** Complete
**Date:** 2026-12-11

## Summary

`R-CMD-check.yaml` no longer runs macOS on PRs into `develop`. macOS still
runs on pushes to `develop` and `main` and on PRs into `main`, so a bug that
shows on macOS only still shows before a release.

GitHub's macOS runners often have no free machine. The job then waits about
15 minutes and GitHub cancels it, with this annotation on the job:

```
The job was not acquired by Runner of type hosted even after multiple attempts
```

A second annotation on the same job says that macOS arm64 jobs "may
experience longer queue times" because of "capacity constraints". No R code
runs, but the PR shows a failed check. In the last 12 R-CMD-check runs, 2
macOS jobs ended this way (`chore/slim-gates`, run 48852391364, and
`fix/reject-nonfinite-repweights`). The healthy macOS jobs took 6 to 12
minutes, the longest of the four jobs.

The skills that read CI now treat this cancel as "no code ran", not as a
code failure.

## Files Modified

- `.github/workflows/R-CMD-check.yaml` — the matrix is `os` × `r`, and the
  `os` list has macOS only for pushes and PRs into `main`; ubuntu devel is an
  `include` row. The values that were the same on every row
  (`build-args`, `extra-check-args`) are written into the steps. The job
  names do not change, so the required check `ubuntu-latest (release)` still
  matches
- `.claude/skills/merge/SKILL.md` — Step 3 has a "Runner cancel" block: read
  the job's annotations, re-run once, merge on the other checks with the
  user's OK when the cancelled check is not required
- `.claude/skills/commit-and-pr/refs/ci-monitoring.md` — Step 9 checks for a
  runner cancel before it writes a handoff
- `.claude/skills/merge-main/SKILL.md` — a Known CI Issues row: re-run until
  macOS passes, because a release needs it
- `CLAUDE.md`, `.claude/skills/pipeline-shared/references/r-package-profile.md`
  — say which operating systems R-CMD-check runs on, and when
- `changelog/chore-macos-ci-scope.md` — this entry

## Changes

- Run macOS R CMD check on pushes to `develop` and `main` and on PRs into
  `main` only
- Tell the CI skills how to find a runner cancel and what to do with it

## Verification

`.Rbuildignore` excludes `.github`, `.claude` and `changelog`, so the built
package does not change.

| # | Assertion | Result |
|---|---|---|
| 1 | The workflow parses as YAML; the matrix reads back as `os`, `r` and one `include` row | pass |
| 2 | No `matrix.config` reference is left | pass |
| 3 | This PR's own R-CMD-check run (a PR into `develop`) has 3 jobs and no macOS job | see the PR checks |

The push path (macOS on a push to `develop`) runs for the first time when this
PR merges. Check that the `develop` run after the merge has a macOS job.
