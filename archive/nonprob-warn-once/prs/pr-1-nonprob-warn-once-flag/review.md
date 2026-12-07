# Review — PR 1: fix/nonprob-warn-once-flag

**Issue**: #388
**Reviewer run**: 2026-12-07, slim-pipeline trial (no tester; this review also does the tester's checks)
**Arc base commit**: `1c726d309971b4fa6b13c6c4f095c3ed5be0d919`
**Verdict**: PASS

## Step 1 — Convergence

| Item | Result |
|---|---|
| `spec.md` §`.surveycore_session` | The two lines are verbatim in `R/utils.R` (lines 18–19). Parent is `emptyenv()`, measured. |
| `spec.md` §`.reset_nonprob_srs_fallback()` | Sets the flag, returns the old value invisibly. Probe: `withVisible()` gives `visible = FALSE`, value = old flag. No validation, as the spec says. |
| `spec.md` §`local_nonprob_srs_armed()` | `tests/testthat/helper-nonprob-srs.R` is byte-identical to spec lines 279–286 (`diff` empty). Probe: two arms in one frame, then exit, restore the value the first arm found (LIFO). |
| `spec.md` §`setup-nonprob-srs.R` | Byte-identical to spec lines 292–301 (`diff` empty). After `testthat::test_file()` on four files the flag reads `FALSE` again, so the teardown restore runs. |
| `.warn_nonprob_srs_fallback()` absent | `grep -rn warn_nonprob_srs_fallback R/` finds nothing. Correct for PR 1. |
| Write surface vs plan | 7 files, the same 7 the plan lists. No extra, none missing. |

Test-spec rows for this PR, checked in the diff and by a run:

| Row | Block | Arm placed before first counted call | Passes |
|---|---|---|---|
| 6.7 | `expect_quiet_golden()`, `expect_noisy_golden()` | yes, first line in the `for` body, before `scenarios[[id]]()` | yes |
| 6.12 | glm "emits" | yes | yes |
| 6.13 | glm "snapshot matches NB-2 text" | yes, before `expect_snapshot()` | yes |
| 6.14 | glm "emitted exactly once" | yes; `withCallingHandlers()` gone; `expect_warning_count(..., "surveycore_warning_nonprob_srs_fallback", 1L)` | yes |
| 6.17–6.20 | four conversion `[numerical]` blocks | yes, after the design build, before `get_means()` | yes |
| 6.21 | conversion "rebuilt design no longer warns" | yes, after `from_svydesign(as_svydesign(d))`, which is not a counted call (replicate design) | yes |
| 6.22, 6.23 | two bootstrap-variance blocks | yes | yes |

`expect_na_marker_matches()` is untouched, as task 6 says.

My file-level run (`NOT_CRAN=true`, `load_all()` then `test_file()`, Windows):

| File | Blocks | FAIL | WARN | PASS |
|---|---|---|---|---|
| `test-glm.R` | 101 | 0 | 2 | 594 |
| `test-nonprob-bootstrap-variance.R` | 27 | 0 | 3 | 82 |
| `test-analysis-cell-equivalence.R` | 65 | 0 | 0 | 2951 |
| `test-conversion.R` | 227 | 0 | 0 | 1178 |

These equal the builder's figures. The +1 PASS in `test-glm.R` is the extra expectation from `expect_warning_count()`.

## Step 2 — Tolerance integrity

No new `expect_equal()`. The one removed (`expect_equal(count, 1L)`) became `expect_warning_count()`. No tolerance moved. Clean.

## Step 3 — Scope discipline

The diff touches only the plan's 7 files. No `R/` file other than `R/utils.R` changes. Full suite FAIL 0 on base and branch; PASS 16719 → 16720 (the +1 above); WARN 326 → 326. No out-of-scope block changed state. `git status tests/testthat/_snaps` is clean after my runs (AC 7).

## Step 4 — Check and profile gates

| Gate | Result |
|---|---|
| `document()` | wrote nothing |
| tests + covr | FAIL 0, WARN 326 (= base 326) |
| R CMD check `--as-cran --no-manual --no-tests` | `Status: 1 NOTE`, CRAN incoming feasibility (pre-approved). The status line is present, so the check did not die. |
| `pkgdown::check_pkgdown()` | No problems found |
| `air format --check` | 6 files pass (I re-ran them, rc 0). `test-nonprob-bootstrap-variance.R` fails identically on `develop`; the 2 added lines are air-clean. Read under the D16 precedent. |

No cookbook violation in the diff: no new `cli_abort()`/`cli_warn()`, no export, no roxygen.

## Step 5 — Coverage

96.32% on branch and base. `R/utils.R` 98.66%. The 6 uncovered lines (497, 607, 657–660) are base lines 474, 584 and 634–637 moved down 23 lines by the insert; I compared the text at both positions. The new lines 11–33 are covered (the setup file and the helper call the reset function). No uncovered new line.

## Step 6 — Comprehension alignment

No `comprehension.md` [no such file] in the run. Not applicable.

## Acceptance criteria

| AC | Result |
|---|---|
| 1 | met |
| 2 | met |
| 3 | met |
| 4 | met |
| 5 | met |
| 6 | met, with one open item: the arc base SHA is in `implementation.md`; the shipper must copy it into the PR description |
| 7 | met (WARN 326 = base; no `_snaps/` change) |
| 8 | met under D16 (see Step 4) |

## Findings for the trial record

### Errata

1. **Row 6.7's second sentence cannot be checked in PR 1.** "`variance/np_srs` and `covariance/np_srs` ... now pass only because of the arm" is true only after PR 2's switch. In PR 1 the arm is a no-op. Source: a split between the row-to-PR map in the plan (row 6.7 to PR 1) and the test-spec row, which describes the post-switch state. No effect on this verdict; PR 2's reviewer should confirm the claim.
2. **The plan header names test-spec "with erratum E-1"; the test-spec carries E-1 and E-2.** Split between documents. No effect on PR 1.
3. **`decisions-nonprob-warn-once.md` E-1 and PS-1 still speak of 8 PRs and PR 7/PR 8.** U3 later made it 5 PRs. Stale history, not wrong at the time. No effect on PR 1.
4. **Warning baseline mismatch for PR 5 (not a PR 1 defect).** This machine measures WARN 326 at the arc base. `CLAUDE.md` says 369, and test-spec row 7.3 expects 120 + 84 + 61 + 104 = 369. The 43-warning gap probably comes from installed Suggests packages (`CLAUDE.md` measured with `surveytidy` and `srr` not installed). PR 5 must measure by source and report the gap under row 7.4.

### Lines the plan did not ask for

- `R/utils.R`: two banner comment blocks (5 lines each). Accurate and in the file's banner style. The spec allows "a comment" for the reset function.
- The three-line body of `.reset_nonprob_srs_fallback()`. The spec gives the contract, not the text; the body meets it.

Nothing else outside the tasks.

### Builder process notes

- Task 5 (full suite before the arms) was not run separately. The end-of-PR full run covers what it checks, because no code reads the flag.
- The builder saw WARN 24 once in `test-analysis-cell-equivalence.R` and could not reproduce it. My run gives WARN 0. Not explained; no evidence it relates to this diff.

### What a separate tester might have caught that this review might not

- I did not run the full suite myself. I used the leader's gate log (FAIL 0, WARN 326). A tester would have run it independently, which also might have reproduced or excluded the builder's WARN 24.
- A tester working from the test-spec alone would read row 6.7's "only because of the arm" as a PR 1 claim and might have tried a counterfactual (remove the arm after a switch). I can see the claim is a PR 2 fact; a tester might instead have raised a HOLD on it. Either way the arms' effect is not proved until PR 2.
- I checked the plan's closed list of blocks for PR 1, not the test-spec's completeness sweep, which belongs to PR 4.
