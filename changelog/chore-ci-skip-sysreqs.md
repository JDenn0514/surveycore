# Changelog: chore/ci-skip-sysreqs

**Branch:** `chore/ci-skip-sysreqs`
**Status:** Complete
**Date:** 2026-12-15

## Summary

The ubuntu CI jobs no longer apt-install system libraries in
`setup-r-dependencies`. The step sets `PKG_SYSREQS: false`, the pak setting
that prints the system requirements but does not install them.

pak ran `apt-get install` for about 83 MB of `-dev` libraries, cmake and
pandoc on every ubuntu job, also when the R package cache hit. Some runners
got the Azure Ubuntu mirror at 53 to 260 kB/s, so the step took 5 to 25
minutes instead of 30 to 70 seconds. From 2026-12-13 to 2026-12-15, 13 of
379 jobs were slow this way. About 130 of their extra minutes were in
required checks. Examples: job 151887185099
(`Fetched 82.9 MB in 24min 8s (57.2 kB/s)`) and job 152666456732, on the
same runner image (`Fetched 82.9 MB in 30s (2729 kB/s)`).

P3M serves binaries for R release on ubuntu 26.04, so the headers are not
used. `setup-pandoc` installs pandoc for R-CMD-check and pkgdown. The R-devel
job keeps the install, because R-devel may build packages from source.
r-lib/actions v2.14.1 (the current `@v2`) has no input for this.

## Files Modified

- `.github/workflows/R-CMD-check.yaml` — `PKG_SYSREQS` is `false` for R
  release and `true` for R-devel. On Windows and macOS pak installs no
  system packages, so the setting changes nothing there
- `.github/workflows/test-coverage.yaml` — `PKG_SYSREQS: false`
- `.github/workflows/lint.yaml` — `PKG_SYSREQS: false` on the lintr job
- `.github/workflows/pkgdown.yaml` — `PKG_SYSREQS: false`
- `changelog/chore-ci-skip-sysreqs.md` — this entry

## Changes

- Skip pak's apt install of system libraries in the ubuntu R release jobs

## Verification

`.Rbuildignore` excludes `.github` and `changelog`, so the built package
does not change.

| # | Assertion | Result |
|---|---|---|
| 1 | The four workflows parse as YAML | pass |
| 2 | This PR's ubuntu release, test-coverage, lintr and pkgdown logs show `Will install N system packages` and no `apt-get -y install` | see the PR checks |
| 3 | Those jobs pass | see the PR checks |
| 4 | The ubuntu devel log still runs `apt-get -y install` | see the PR checks |

If a package has no P3M binary yet (a CRAN release from the last few hours),
pak builds it from source without the headers and the job fails. The log
then shows a compiler error for a missing header. Re-run the job later, or
set `PKG_SYSREQS` back to `true` in that workflow.
