# Changelog: chore/slim-local-gates

**Branch:** `chore/slim-gates`
**Status:** Complete
**Date:** 2026-12-11

## Summary

The local gate script `.claude/scripts/run-gates.sh` ran the same work as
CI before every PR: the full test suite under covr, `R CMD build` and
`R CMD check`. One gate run took 14 to 17 minutes in the nonprob-warn-once
ship (2026-12-07), and CI then took 10 to 18 minutes more on the same tree.
In fix #401, gate runs took 38 of about 120 minutes. Across the logged gate
runs, the gates caught one real defect, a test that failed after the merge
of `develop`, which CI also caught. Their other failures came from the gate
script itself.

The local gates now keep what is fast or what only a local run gives before
the push:

- Gate 1, the `document()` drift check, on every run.
- Gate 2, `devtools::test()` on the whole suite, only with `--tests`. The
  leader runs it once per change, on the tree it pushes, after the merge of
  `develop`.
- Gates 4 and 5, `R CMD build` and `R CMD check --no-tests`, only when the
  change touches `man/`, `NAMESPACE`, `DESCRIPTION`, `vignettes/`, `inst/`
  or `_pkgdown.yml`, or with `--check`. Those are the problems only the
  check finds. For any other change, CI's check on four operating systems
  is the check.
- Gate 6, `check_pkgdown()`.

The `--baseline` run is gone. `pipeline-ship` Step 0 and
`pipeline-simplified` Step 1 now read the baseline from the last CI run on
`develop`.

### What moved to CI

The test-coverage job now runs `.claude/scripts/covr-report.R`, the script
gate 2 used, so local and CI coverage come from one method. The job now:

- fails on a failed test, coverage below 95%, or a test warning count that
  differs from `.claude/scripts/warning-baseline`;
- checks `man/` and `NAMESPACE` against roxygen2 when the installed roxygen2
  is the version `DESCRIPTION` records, and skips with a notice otherwise;
- lists the uncovered lines of the PR's changed `R/` files in the job
  summary and the log.

The reviewer no longer reads coverage. After CI passes, the leader reads
the uncovered lines (`pipeline-ship` 2d) and raises a HOLD for an added line
that no test reaches.

This follows the "check early and often" advice of R Packages (2e), in the
form that matters here: the builder's targeted and fast test runs, one full
suite before the push, and `R CMD check` locally when the change can break
what only the check sees.

## Files Modified

- `.claude/scripts/run-gates.sh` — gate 2 is `devtools::test()` behind
  `--tests`; gates 4 and 5 run only for the listed paths or `--check`;
  `--baseline` and the covr gate are removed; unknown options exit 2
- `.claude/scripts/covr-report.R` — writes Cobertura XML when
  `COBERTURA_FILE` is set; prints a `WARN_FILE` line per test file with
  warnings; the header names its two users
- `.claude/scripts/warning-baseline` — 222 → 224, the count on the ubuntu
  CI job
- `.github/workflows/test-coverage.yaml` — full-history checkout; a
  roxygen2 drift step; the coverage step runs `covr-report.R` with the PR's
  changed `R/` files; one check step for failures, the coverage floor and
  the warning count, which writes the job summary; the report log is
  uploaded on failure
- `.claude/skills/pipeline-ship/SKILL.md` — Step 0 reads the baseline from
  CI; 2b runs without `--tests`; 2d runs the `--tests` gate run after the
  merge of `develop` and reads the CI coverage detail before the merge
- `.claude/skills/pipeline-simplified/SKILL.md` — the baseline step points
  to `pipeline-ship` Step 0; Step 5 names the new 2d steps
- `.claude/skills/commit-and-pr/SKILL.md` — Step 3 runs the gates with
  `--tests`, and skips when such a run covered the tree
- `.claude/skills/pipeline-shared/references/r-package-profile.md` — the
  gate list, what CI checks, and how to read the CI coverage detail
- `.claude/skills/pipeline-shared/references/artifact-schemas.md` — the
  review.md gate section drops the warning count
- `.claude/skills/pipeline-shared/references/signals.md` — the coverage
  STOP trigger is removed; CI fails below the floor
- `.claude/agents/reviewer.md`, `.claude/agents/builder.md`,
  `.claude/agents/coverage-gap-finder.md` — the reviewer reads no coverage;
  the other two name CI
- `CLAUDE.md`, `.claude/rules/github-strategy.md`,
  `.claude/rules/r-package-conventions.md`,
  `.claude/rules/testing-standards.md`,
  `.claude/rules/testing-surveycore.md`,
  `.claude/rules/engineering-preferences.md` — say which check now runs
  where
- `changelog/chore-slim-local-gates.md` — this entry

## Changes

- Cut the local gates to the document drift check, `check_pkgdown()`, the
  full suite once per change with `--tests`, and `R CMD check` only for
  changes to `man/`, `NAMESPACE`, `DESCRIPTION`, `vignettes/`, `inst/` or
  `_pkgdown.yml`
- Remove the `--baseline` gate run; read the baseline from CI on `develop`
- Move the warning count and the document drift check into the
  test-coverage CI job, which now runs `covr-report.R`
- Move the check for added lines that no test reaches from the reviewer to
  the leader, after CI

## Verification

| # | Assertion | Result |
|---|---|---|
| 1 | `run-gates.sh` with no options on this branch | PASS in 26 s; tests and check SKIPPED with reasons |
| 2 | `run-gates.sh --tests --check`, every gate forced | PASS in 848 s; `[ FAIL 0 \| WARN 222 \| SKIP 4 \| PASS 16964 ]`, 222 = baseline; check Status 1 NOTE, the pre-approved CRAN incoming NOTE |
| 3 | The workflow parses as YAML, and its steps read back in order | pass |
| 4 | The CI check step on a good report log | exit 0; the job summary lists the changed-file lines |
| 5 | The same step on a failed test, coverage 94.10%, a warning count of baseline + 1, and an empty log | exit 1 each, with the matching error |
| 6 | `air format --check` and `lintr` on `covr-report.R` | pass |

| 7 | The first test-coverage run on GitHub (run 48837441969) | FAIL: 224 warnings against the baseline of 222 |
| 8 | `WARN_FILE` lines from CI against the same count on Windows | the 2 extra warnings are in `test-analysis-diffs-helpers.R` (29 against 28) and `test-analysis-diffs.R` (20 against 19); all other files match |

Assertions 4 and 5 ran the step's script with bash on hand-written logs, not
on GitHub. The 222 came from Windows with R 4.6.1 and data.table 1.18.4. CI
has R 4.6.2 and data.table 1.18.6.1; marginaleffects and insight are the
same. Most warnings in the two files are "contrasts dropped from factor"
from the marginaleffects path, and their count changes with the platform or
the package versions. Only CI checks the count now, so the baseline is the
CI count, 224.
