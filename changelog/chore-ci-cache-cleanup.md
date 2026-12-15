# Changelog: chore/ci-cache-cleanup

**Branch:** `chore/ci-cache-cleanup`
**Status:** Complete
**Date:** 2026-12-15

## Summary

A new workflow, `cache-cleanup`, deletes a PR's GitHub Actions caches when
the PR is merged or closed.

Each PR run of `setup-r-dependencies` saves an R package cache under
`refs/pull/N/merge`. Only that PR can restore it. GitHub keeps it after the
PR closes, until it is 7 days unused or the repo passes its 10 GB cache
limit. Then GitHub removes the caches used longest ago first. Each PR adds
about 200 MB: the lint and pkgdown workflows never run on a push to
`develop`, so they save a cache per PR. On 2026-12-15 the repo held 99
caches, 10,075 MB.

The measured gain is small. From 2026-12-13 to 2026-12-15 one pkgdown job
missed its cache (job 151708690597, about 2 minutes). The workflow keeps the
repo under the limit, so a busy day of PRs does not remove a `develop`
cache that every PR restores.

## Files Modified

- `.github/workflows/cache-cleanup.yaml` — on `pull_request: closed`, lists
  the caches for `refs/pull/N/merge` and deletes each one. It needs
  `actions: write` and runs no R
- `changelog/chore-ci-cache-cleanup.md` — this entry

## Changes

- Delete a PR's Actions caches when the PR closes

## Verification

`.Rbuildignore` excludes `.github` and `changelog`, so the built package
does not change.

| # | Assertion | Result |
|---|---|---|
| 1 | The workflow parses as YAML | pass |
| 2 | The first `cache-cleanup` run deletes the caches of the PR that closed | see the first run |

The workflow runs only on a `closed` event, so the PR checks do not run it.
Check the first `cache-cleanup` run, on this PR's merge or the next PR that
closes, for `Deleted N caches`.
