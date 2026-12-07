## Plan Review: nonprob-warn-once — Pass 1 (2026-12-04)

Five lenses, four Explore agents (sonnet): PR Budget; Dependency Ordering;
Acceptance Criteria; Spec Coverage + File Completeness.

- **PR Budget:** no findings. All 14 figures recompute equal; 78 rows, each in
  exactly one PR; none over budget.
- **Spec Coverage / Files:** no REQUIRED. Every contract item and every implied
  file is scheduled.

### REQUIRED

- **R-1 (AC 1, 2):** PR 5 criterion 6 and PR 7 task 4 name three unarmed
  blocks. There are two: the starts-marked-as-raised block (PR 5 task 10) and
  the restore-the-raised-state block (task 11). Task 12 arms.
- **R-2 (AC 3):** PR 7 task 4 (the completeness sweep) has no acceptance
  criterion.
- **R-3 (AC 4):** PR 7 criteria 3–5 do not state the checkable elements of the
  NB-2 row, the NEWS bullet and the rules section.
- **R-4 (AC 5):** PR 1 has no criterion for its core deliverable: the session
  env, `.reset_nonprob_srs_fallback()` (returns the previous value
  invisibly), the helper and setup files, `.warn_nonprob_srs_fallback()`
  absent from `R/`, and the arc base SHA recorded.
- **R-5 (Dep 1):** PR 2 task 8 says the repinned `vcov()` and `get_totals()`
  blocks (tasks 6, 7) fail before the switch. A single `expect_warning()`
  passes on 2–3 copies in testthat 3e. Write them with
  `expect_warning_count(..., 1L)` so they fail first.
- **R-6 (Dep 2; AC 6):** The warning-total criterion in PRs 1–6 names an
  undefined "pipeline baseline figure". Define it as a run on the PR's own
  base commit, same machine; PRs 3–6 equal the post-PR-2 figure.
- **R-7 (Dep 5; AC 12):** The spec header ("one PR") and its baseline step 1,
  and test-spec rows 7.3–7.4, say "the PR's base commit" for run 1. The plan
  uses the arc base commit. Record the deviation as an erratum in both
  documents (and their `plans/` copies), and add the 265 sum check to PR 7.

### SUGGESTION

- **S-1 (Cov 1; AC 9):** PR 2: fold the two quality gates (flag check is the
  helper's first statement, flag set before the signal; no unlisted `R/` file
  changed) into an existing criterion. PR 2 is at the 8-criteria bound.
- **S-2 (Cov 3; AC 13):** PR 2 Files touched lacks the "plus any test file
  task 12 finds" clause that PR 7 has.
- **S-3 (AC 7):** Point "pre-approved notes only" at
  `.claude/rules/r-package-conventions.md`.
- **S-4 (AC 8; Dep 3):** PR 3/4 "copies before" checks: rows at 1 copy pass
  before; the domain-filtered "3" and the E1/E6 values are unmeasured; check
  the before counts at the PR 1 merge commit, not the arc base.
- **S-5 (AC 10, 11):** Comment requirements (PR 2 tasks 2, 5–7; PR 3 header)
  in no criterion; PR 6 task 4 elides the inference line.
- **S-6 (Dep 4):** Record the run-1 SHA in the PR 7 description too.
- **S-7 (Cov 2):** Single-level group and zero-weight edge rows have no new
  block — matches the test-spec; confirm intentional.

## Summary (Pass 1)

| Severity | Count |
|---|---|
| REQUIRED | 7 |
| SUGGESTION | 7 |

**Verdict: FAIL.** No decision needs the user. Note for the resolver: PR 2
and PR 7 sit at the 8-criteria bound, so new checks fold into existing
criteria or the PR splits.
