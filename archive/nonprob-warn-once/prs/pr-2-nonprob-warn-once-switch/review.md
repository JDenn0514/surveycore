# Review — PR 2: fix/nonprob-warn-once-switch

**Verdict**: PASS
**Reviewer**: opus, slim-pipeline trial (no tester; this review is the only check)
**Tree**: branch `fix/nonprob-warn-once-switch`, uncommitted diff against `d60aec9`. The four `plans/` files are the leader's bookkeeping and are not reviewed.
**Date**: 2026-12-07

## Summary

The code meets the spec. All eight acceptance criteria and all 12 assigned rows (5.2, 5.4, 6.1 to 6.6, 6.8 to 6.11) hold. Two breaks of my own choosing left every test green. Neither is a builder defect:

- Break A (flag set after the signal) has no test anywhere in the arc. The test-spec gives a reason for leaving it untested, and that reason is wrong. This is a planner gap for PR 3, not a PR 2 gap. See §Break-it and §Routed finding.
- Break B (one site raises inline again) is caught by the static boundary check in AC-7, and PR 3's planned `get_corr()` block will catch it at run time.

## Acceptance criteria

| AC | Result | Evidence |
|---|---|---|
| 1 | Holds | The five `cell_golden_noisy` entries hold one element each. `variance/np_srs` and `covariance/np_srs` are untouched. The comment carries the #388 sentence. It says "below", which is correct; see erratum R-1. |
| 2 | Holds | `srs_fixture_counts` asserts 2, 3, 3, 3, 3 against the fixture and 1 against the pin. The sorted comparison runs on every other id (`setdiff()`). The three name checks and `expect_length(..., 261L)` are unchanged. |
| 3 | Holds | `test-analysis-cell-equivalence.R`: FAIL 0, PASS 2943 (my run). `git status` shows no change under `tests/testthat/fixtures/`. |
| 4 | Holds | `rep(..., 1L)`. The comment reads "One fallback warning per session, re-armed before each call." `expect_na_marker_matches()` arms on its own line before `ca[[fn]]()` and before `cb[[fn]]()`. |
| 5 | Holds | Both blocks arm, then use `expect_warning_count(..., 1L)`, and keep the result assignment. Each comment says "fires once per session". In the totals block the arm comes after the Taylor/replicate/two-phase loop and before the nonprob call. |
| 6 | Holds | `_snaps/glm.md` diff is one added line, `      i This warning is displayed once per session.`, LF ending like the rest of the file. `test-glm.R`: FAIL 0, PASS 594 (my run). |
| 7 | Holds | `grep -rl surveycore_warning_nonprob_srs_fallback R/` gives `R/utils.R` only. `.warn_nonprob_srs_fallback()` occurs 8 times under `R/`: one definition and seven calls. The flag check is the first statement, and the flag write comes before `cli::cli_warn()`. `R/methods-conversion.R` and `R/glm-anova.R` are unchanged. The eight changed `R/` files equal the plan's list. |
| 8 | Holds | Gate log: FAIL 0, WARN 222 against base 326. Check: 1 NOTE (CRAN incoming feasibility, pre-approved). `air` clean on the PR's files. |

The `cli::cli_warn()` call in the helper matches `spec.md` §`.warn_nonprob_srs_fallback()` byte for byte, third bullet included. Each of the seven site diffs is −14/+1, at the same point in the branch.

## Test-spec rows

| Row | Result |
|---|---|
| 5.2 | Holds (AC-6) |
| 5.4 | Holds (AC-3). The golden comparison keeps its own `tolerance = 1e-12`. |
| 6.1 to 6.5 | Hold (AC-1) |
| 6.6 | Holds. The wording is "below", not "above" (R-1). |
| 6.8 | Holds (AC-2) |
| 6.9 | Holds (AC-4) |
| 6.10, 6.11 | Hold, read with test-spec erratum E-2 (`expect_warning_count(..., 1L)` in place of one `expect_warning()`) |

Row 6.7's second sentence (the T1 erratum carried from PR 1): the builder confirmed it after the switch by stubbing both arms. That gave 7 failures, the variance and covariance noisy blocks among them. I did not repeat the measurement.

## My test runs

`NOT_CRAN=true`, `devtools::load_all()` + `testthat::test_file()`, Windows, no locale variables. All four edited files pass:

| File | FAIL | WARN | PASS |
|---|---|---|---|
| `test-analysis-cell-equivalence.R` | 0 | 0 | 2943 |
| `test-analysis-methods-coef-vcov.R` | 0 | 0 | 341 |
| `test-analysis-totals.R` | 0 | 7 | 436 |
| `test-glm.R` | 0 | 2 | 594 |

These figures equal the builder's. I did not check the source of the 7 warnings in the totals file. They cannot be SRS-fallback copies: the setup file marks the warning as raised, and the one armed call in that file pins exactly one copy.

## Gate figures explained

**PASS 16720 → 16712 (−8).** `expect_warning_count(expr, class, n)` records n + 1 expectations: n `expect_warning()` and one `expect_no_warning()`. The count follows from that:

- The five golden pins go from 2 or 3 copies to 1, which removes 1 + 2 + 2 + 2 + 2 = 9 expectations.
- The NA-marker block goes from 3 copies to 1 on each of two sides, which removes 4.
- The golden-coverage block goes from 1 to 2 checks on each of five ids, which adds 5.
- Tasks 6 and 7 replace two nested `expect_warning()` with a count of 1, which is 2 expectations before and after.
- Net change: −9 − 4 + 5 = −8. This agrees with the builder.

**WARN 326 → 222 (−104).** This is the 104 SRS-fallback copies `CLAUDE.md` gives for the suite.

**Coverage 96.32% → 96.31%.** None of the 62 uncovered lines is a line this PR added or changed:

- `R/utils.R`: lines 527, 637 and 687–690 are PR 1's uncovered lines 497, 607 and 657–660, each moved down by the 30 added lines.
- The seven changed call lines are not in the list. Each is reached, because the golden noisy blocks, the glm block and the corr tests reach all seven sites.
- `R/analysis-covariance-helpers.R:594`, `R/analysis-variance-helpers.R:507` and `R/glm.R:332` sit next to the hunks. Each is the first line of the defensive `cli::cli_abort()` for an unknown design class, which the PR does not change.

The fall comes from the denominator. The PR deletes seven covered 14-line `cli::cli_warn()` blocks and adds one covered helper. That removes more covered lines than it adds, and leaves the uncovered count where it was. Percent = 1 − uncovered / total, so a smaller total with the same uncovered count gives a lower percent. I did not measure the line totals. The size of the fall fits a net loss of a few dozen covered lines. The figure is above the 95% floor, and no new line is uncovered.

## Break-it

I backed up each file byte for byte, made each break with a script that keeps CRLF, and restored by byte copy. `cmp` confirmed each restore. `git diff --stat` before and after my work is identical. No `_snaps/` file other than `glm.md` changed.

### Break A — flag set after `cli::cli_warn()` (spec D3, rule 7)

I moved `.surveycore_session$nonprob_srs_warned <- TRUE` from before the signal to after it.

- The four PR files: **all green**. Same counts as the table above.
- Probe (`get_means()` on a plain nonprob design, flag re-armed before each case):

| Case | PR tree | Break A |
|---|---|---|
| `options(warn = 2)`: first call | error | error |
| `options(warn = 2)`: second call | runs, flag `TRUE` | **error again**, flag `FALSE` |
| `tryCatch(warning = )` on the first call, then flag | `TRUE` | **`FALSE`** |
| `suppressWarnings()` on the first call, then flag | `TRUE` | `TRUE` |

The PR tree meets spec rule 7. Break A breaks it: under `options(warn = 2)` every later call errors again. Rule 6 (a muffled copy is used) holds under both orders. A muffling handler resumes the signal, so the code after `cli::cli_warn()` still runs.

**PR 3 coverage of D3.** PR 3 does not cover it:

- Plan PR 3 task 9 / test-spec row 3.1 claim that "a muffled copy uses up the session's copy". The claim is true, but it holds under either order, so the block does not test D3.
- Row 3.3 (`expect_warning(expect_error(...))`) also resumes the signal. It passes under Break A.
- Test-spec §Not tested drops `options(warn = 2)` because "Row 3.3 already proves that a call stopped after the copy keeps it used, which is the same state". It is not the same state. Row 3.3 stops at a later error, after the signal has returned. `options(warn = 2)` and an exiting handler stop at the signal itself. Only these two cases tell the two orders apart.

**Judgment: accepted for PR 2, not a BLOCK. It is routed to the planner for PR 3.** My reasons:

- The proposal's rule that "a check that leaves every test green is a BLOCK" is written for numerical PRs. This PR is a behaviour PR.
- The code is correct. The probe shows that the PR tree meets rule 7.
- No test-spec row assigned to PR 2 covers D3. The missing scenario is a test-spec error (§Not tested), and the plan has no place for it in PR 2's write surface. The natural home is PR 3's new file.
- A BLOCK would send PR 2 back for no code change.

### Break B — one site raises inline again

In `.corr_vcov_pair()` (`R/analysis-corr-helpers.R`) I replaced the helper call with an inline `cli::cli_warn(..., class = "surveycore_warning_nonprob_srs_fallback")`.

- `test-analysis-corr.R`: FAIL 0, WARN 3 → 9. `test-nonprob-bootstrap-variance.R`, `test-analysis-variance-twophase-nonprob.R` and `test-analysis-cell-equivalence.R`: all green.
- No PR 2 test asserts the corr site. The golden scenarios cover covariance but not corr.
- AC-7's boundary grep catches the break, because the class string would then be in two `R/` files.
- PR 3's planned block `get_corr() raises the SRS-fallback warning once on a three-variable nonprob call` would catch it at run time, with 3 copies before the switch.

**Judgment: accepted gap.** A check catches it in this PR, and a test catches it after PR 3.

## Routed finding (planner, before PR 3's builder starts)

Add one block to PR 3 that tests D3 / spec rule 7, and correct test-spec §Not tested. A form that needs no `options()` change:

```r
test_that("a first copy stopped by an exiting handler keeps the session copy used", {
  local_nonprob_srs_armed()
  expect_error(
    withr::with_options(
      list(warn = 2),
      get_means(d_np, y1, min_cell_n = 0L)
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  expect_no_warning(
    get_means(d_np, y1, min_cell_n = 0L),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
})
```

I have not run this block. Before PR 3's builder writes it, the planner must confirm that `expect_error(class = )` matches the class of the error that `warn = 2` makes from a classed rlang warning. If the class does not carry over, match the message.

## Scope

The write surface equals the plan's Files touched exactly: eight `R/` files, four test files and `_snaps/glm.md`. Task 12 found no other file. Nothing extra and nothing missing.

## Lines the plan did not ask for

- `R/utils.R`: a 7-line banner comment above `.warn_nonprob_srs_fallback()`. It matches the file's banner style. Its claim about `options(warn = 2)` is true; my probe confirms it.
- `test-analysis-cell-equivalence.R`: a 2-line comment and the named vector `srs_fixture_counts`. The plan gives the assertions, not their form.
- `helper-cell-golden.R`: the #388 sentence names the five ids. The plan asks for one sentence, and this is one sentence over four lines.

All are accepted.

## Errata

| Id | Erratum | Split between documents? |
|---|---|---|
| R-1 | Spec, plan task 2 and row 6.6 say "the five np_srs entries above". The entries are below the comment. The builder wrote "below" and named the five ids. | No. The same wording is in all three documents. |
| R-2 | Test-spec §Not tested gives a wrong reason for leaving `options(warn = 2)` untested (see Break A). Row 3.1 and plan PR 3 task 9 present the muffled copy as evidence for D3, but it holds under either order. | No. It is a reasoning error in the test-spec, and the plan copied it. |
| R-3 | Rows 6.10 and 6.11 against plan tasks 6 and 7 (`expect_warning()` against `expect_warning_count()`). Test-spec erratum E-2 already resolves it. | Yes, already resolved. |
| R-4 | Plan task 11 says accept with `snapshot_review()`. The builder used `snapshot_accept('glm')` after it printed the diff, because `snapshot_review()` is interactive. The diff is exactly the one line. | No. It is a process limit. |

## What a separate tester working from the test-spec alone might have caught

- Probably nothing more on PR 2's rows. Every assigned row is mechanical, and I checked each one against the diff and a test run.
- A test-spec-only tester would accept §Not tested as written. It would therefore not have found R-2. R-2 needed the code and a probe of how R resumes a signal.
- A tester would have run its own full suite. I used the leader's gate log for the full-suite figures and ran only the four edited files and three corr/nonprob files.
