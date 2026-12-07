# Decisions — nonprob-warn-once

## U1 — The warning stays in the analysis functions (user, 2026-12-04)

Moving `surveycore_warning_nonprob_srs_fallback` to `as_survey_nonprob()` was
rejected; issue #391 is closed with the reasons. surveywts builds calibrated
designs with `surveycore::survey_nonprob()` directly, so a constructor warning
never reaches those users. The surveywts examples call
`as_survey_nonprob(df, weights = ...)` and then `create_bootstrap_weights()`,
so a constructor warning would be false for them.

## U2 — Once per R session, not once per call (user, 2026-12-04; resolves spec-review N-1)

Spec-review pass 1 found that "once per call" (the draft's D1, a stack-walk
marker) still gives one copy per iteration of a user loop, and one copy per
internal `get_freqs()` call inside one `surveyreports::export_crosstab()` call.
The user chose once per session: the first analysis call on any
`survey_nonprob` design with no replicate weights raises the warning; later
calls in the same session do not. Accepted cost: a second, different design in
the same session gets no warning; `print()` still shows its variance line.

Supersedes the draft's D1 (stack-walk marker) and D2 (one copy per collection
call); both fall out of the session rule.

## E1 — rlang's `.frequency = "once"` cannot be the mechanism as-is (measured, 2026-12-04)

Measured with rlang 1.3.0, cli 3.6.6, testthat under R 4.6.1 (Windows):

- `cli::cli_warn(..., .frequency = "once", .frequency_id = "t")` called in two
  `test_that()` blocks of one file run with `testthat::test_file()`: the first
  block's `expect_warning(class = )` passes, the second fails ("Expected `f()`
  to produce warnings"). `getOption("rlib_warning_verbosity")` is `NULL`
  inside the test. testthat does not reset or bypass the gate.
- `rlang:::needs_signal()` returns TRUE for every call when
  `rlib_warning_verbosity = "verbose"`. Setting that option in tests would
  restore every per-cell copy, so the tests could not observe the new
  behaviour.
- The sentinel lives in an rlang-internal environment; resetting it from a
  test means touching rlang internals.

Consequence for the spec (planner decides the detail): keep the session flag in
surveycore's own state (for example a package-level environment), checked
before the message is formatted, with an internal reset helper the tests call.
The planner may still use rlang's footer wording if it wants the "once per
session" note in the message; any text change must be stated.

## P1–P5 — Session-flag design (planner, 2026-12-04; spec-review pass 1 resolution)

Recorded in full in `spec.md` §Decisions D1–D5. Summary:

- **P1 (spec D1):** the flag is `.surveycore_session$nonprob_srs_warned` in
  an environment at the top of `R/utils.R`, beside
  `.warn_nonprob_srs_fallback()` and `.reset_nonprob_srs_fallback(warned =
  FALSE)`. The flag check is the helper's first statement. An R option was
  rejected: users can touch it and it survives `load_all()`.
- **P2 (spec D2):** the message gains a third bullet, `"i" = "This warning
  is displayed once per session."` (rlang's wording). `_snaps/glm.md` gains
  one line; `_snaps/conversion.md` (CN-3) does not change.
- **P3 (spec D3):** the flag is set before the signal. A muffled first copy,
  or one turned into an error by `options(warn = 2)`, uses up the session's
  copy.
- **P4 (spec D4):** `tests/testthat/setup-nonprob-srs.R` marks the warning
  as raised for the whole run; `local_nonprob_srs_armed()` in
  `tests/testthat/helper-nonprob-srs.R` re-arms it for one frame and
  restores the old state with `withr::defer()`. A block that forgets to arm
  fails on every run, in any order. The suite's count of this warning is
  expected to fall from 104 to 0.
- **P5 (spec D5):** `devtools::load_all()` builds a new namespace, so the
  flag clears. No code handles it.

Pass-1 finding dispositions are in the planner's hand-back message; R-6's
total rule is in `spec.md` §Documentation contracts (two-run measurement).

## E-1 — Baseline run 1 is at the arc base commit (planner, 2026-12-04; plan-review pass 1 R-7)

`spec.md` (header PR range; §Documentation contracts baseline step 1) and
`test-spec.md` (rows 7.3, 7.4) were written for one PR and put run 1 at "the
PR's base commit". The plan ships 8 PRs. At the last PR's base the
SRS-fallback count is already 0, so run 1 there cannot show the 104 → 0
change. Run 1 is on the arc base commit, the `develop` commit PR 1 branches
from; PR 1 records the SHA in its description. If out-of-arc commits on
`develop` move a glm, small-cell or "others" figure, run 1 is repeated at the
last PR's base before a HOLD. Appended as erratum E-1 to both documents and
to their `plans/` copies; the bodies are not rewritten.

## E-2 — Rows 6.10 and 6.11 pin one copy with `expect_warning_count()` (planner, 2026-12-04; plan-review pass 1 R-5)

The test-spec rows asked for one `expect_warning(class = )` in place of two
nested ones. Under testthat 3e that passes on two copies, so the repinned
blocks could not fail before the switch. The plan writes them with
`expect_warning_count(..., 1L)`. Appended as erratum E-2 to `test-spec.md`
and its `plans/` copy, so the tester's row matches the builder's task.

## PS-1 — Pass-1 PR 7 splits into PR 7 and PR 8 (planner, 2026-12-04; plan-review pass 1)

Trigger: criteria count. Pass-1 PR 7 sat at 8 criteria, the bound. Pass 1
added three checks to it: the completeness sweep (R-2), the 265 sum check
(R-7), and the run-1 SHA in the description (S-6). R-3 also asked for the
checkable elements of NB-2, the NEWS bullet and the rules section, which
turn three criteria into long compounds. Folded, PR 7 would need 11
criteria or carry compounds that cannot be checked one item at a time.

Split: PR 7 (`docs/nonprob-warn-once-docs`) takes the count-0 arms, the sweep
and the three documentation files: 7 rows, 7 criteria. PR 8
(`docs/nonprob-warn-once-baseline`) takes the baseline measurement and the
`CLAUDE.md` paragraph: 2 rows, 7 criteria, write surface `CLAUDE.md` only.
PR 8 ships last. PR 2 stayed at 8 criteria: S-1 and S-5 folded into criteria
4, 5 and 7 without a compound past one sentence per check.

## U3 — PRs 3 to 6 merge into one PR, over the budget (user, 2026-12-05)

The user chose to merge PRs 3 to 6 of the PLAN_READY plan into one PR. All
four add blocks to one new file, `tests/testthat/test-nonprob-warn-once.R`
(plus its snapshot in PR 6), and change no code. The merge saves three CI and
review cycles. The merged PR carries 46 test-spec rows, past the 12-row bound
in `artifact-schemas.md` §PR budget, by explicit user override. The plan goes
from 8 PRs to 5.

## Slim-pipeline trial (user, 2026-12-07)

This arc ships under the rules of `archive/analysis-cell-performance/`
D17: the builder (opus) reads spec, test-spec, plan and decisions; no
tester and no shipper agent; per PR the leader runs
`.claude/scripts/run-gates.sh` in the foreground, one reviewer (opus)
reads everything plus the gate results, and the leader ships with
`commit-and-pr`. PRs ship one at a time. The proposal under trial is
`plans/proposal-slim-pipeline.md`.

**Baseline** (`develop` at `1c726d3`, the arc base commit; covr run,
`NOT_CRAN=true`, Windows): 0 failures, 326 warnings, 16,719 passing,
coverage 96.32%. The 326 is the covr gate's count. `CLAUDE.md` gives 369
for `devtools::test()`. Every PR compares against the same instrument.

### T1 — PR 1, `fix/nonprob-warn-once-flag` (PR #392)

- **Errata** (all from `review.md`; none changed the code):
  - Row 6.7 says two golden ids "pass only because of the arm". That is
    true only after PR 2. Cause: a split between documents. The plan
    gives the row to PR 1; the row describes the post-switch state.
  - The plan header names test-spec erratum E-1 only; the test-spec also
    carries E-2. Cause: a split between documents.
  - Decisions E-1 and PS-1 still speak of 8 PRs. Cause: U3 changed the
    PR count after they were written. Stale history, not a split.
  - The baseline is 326 here, against 369 in `CLAUDE.md` and row 7.3.
    Cause: a different instrument and machine, not a split. PR 5 must
    measure by source.
- **BLOCKs and STOPs**: none.
- **CI cycles**: 1. All seven checks passed on the first run. Merged as
  `d60aec9` on 2026-12-07, +97 −7. The merged tree equals the gated tree.
- **Gates**: all pass. `R CMD check` Status line read by the leader:
  `1 NOTE` (CRAN incoming feasibility). `air` fails on
  `test-nonprob-bootstrap-variance.R` on lines this PR does not touch,
  and fails the same way on `develop`.
- **Lines not asked for by the plan**: two banner comments and the
  three-line body of `.reset_nonprob_srs_fallback()` in `R/utils.R`. The
  reviewer accepted both.
- **What the old tester would have caught**: nothing the reviewer missed.
  The reviewer did not run the full suite and used the gate log. The
  builder once saw 24 warnings in one file-level run and could not
  reproduce it; a tester running its own suite might have explained it.

### T2 — PR 2, `fix/nonprob-warn-once-switch` (PR #393)

- **Errata** (builder E-a to E-e, reviewer R-1 to R-4; none changed the
  code):
  - R-1: spec, plan task 2 and row 6.6 say "the five np_srs entries
    above"; they sit below the comment. Same wording in all three
    documents, so not a split.
  - R-2: test-spec §Not tested drops `options(warn = 2)` because row 3.3
    "is the same state". It is not: row 3.3 stops after the signal
    returns, `warn = 2` stops at the signal. Row 3.1's muffled copy also
    holds under either order. A reasoning error in the test-spec that the
    plan copied, not a split.
  - R-3: rows 6.10 and 6.11 against plan tasks 6 and 7. A split between
    documents, already resolved by test-spec E-2.
  - R-4: plan task 11 says `snapshot_review()`, which is interactive. The
    builder printed the diff, confirmed the one line, then ran
    `snapshot_accept('glm')`. A process limit, not a split.
  - Row 6.7 (T1) confirmed: with the two golden-loop arms removed, the
    `variance/np_srs` and `covariance/np_srs` blocks fail.
- **BLOCKs and STOPs**: none.
- **CI cycles**: 1. All seven checks passed on the first run. Merged as
  `9c106a0` on 2026-12-07, +128 −141. The merged tree equals the PR head.
- **Break-it checks**:
  - Builder: drop the flag check. 9 expectations in 7 blocks turn red.
  - Reviewer, break A: set the flag after the signal (spec D3). Every
    test stays green, and no block planned for PR 3 catches it. The
    reviewer judged it an accepted gap for PR 2 (the code is correct; no
    PR 2 row covers D3) and routed a `warn = 2` block to PR 3.
  - Reviewer, break B: one site raises inline again. Every test stays
    green; AC 7's grep catches it now and PR 3's `get_corr()` block
    catches it after PR 3.
- **Gates**: all pass. `R CMD check` Status line read by the leader:
  `1 NOTE` (CRAN incoming feasibility). Warnings 326 → 222. Coverage
  96.32% → 96.31%; none of the 62 uncovered lines in the changed files is
  new.
- **Lines not asked for by the plan**: a 7-line banner comment above the
  helper; a 2-line comment and a named vector `srs_fixture_counts` in the
  golden-coverage block; the #388 sentence names the five ids. All
  accepted.
- **What the old tester would have caught**: nothing on PR 2's rows. The
  D3 gap is a test-spec error, so a tester reading only the test-spec
  would not have found it. The reviewer's own break-it check found it.

## U4 — PR 3 gains a block for spec D3 (user, 2026-12-07)

PR 2's reviewer moved the flag assignment after the signal (break A in
T2) and every test stayed green. The user chose to add one block to PR 3:
a first copy stopped by `options(warn = 2)` keeps the session copy used,
and the next call raises nothing. The PR 3 builder first checks which
error class `warn = 2` makes from the classed warning, and matches the
message if the class does not carry over. Test-spec §Not tested is wrong
on this point (T2, R-2). PR 3 goes from 46 to 47 rows.

### T3 — PR 3, `test/nonprob-warn-once` (PR #394)

- **Errata**:
  - `update(fit, . ~ . - grp)` (row 2.10, plan task 6) cannot run, before
    or after the switch. `R/glm-methods.R` line 500 writes the new formula
    into position 2 of the stored call, which is always the design, so
    every formula update fails on every design class. A defect older than
    this arc, outside this PR's files. The block uses
    `update(fit, family = stats::gaussian())`, which runs the same
    `eval()` line and raises one copy. Not a split: no document checked
    the call ran.
  - `get_anova(d_np_rep, y1 ~ y2 + grp)` (row 4.1, task 22) stops in
    `stats::uniroot()`. The fixture's replicate columns are fixed
    multiples of `wt`, so the replicate SEs are near 1e-14;
    `survey::regTermTest` stops too. A fixture property, not a defect.
    The call is dropped from that one block, as the plan allows. Not a
    split.
  - The "copies before" figure for the `update()` and collection rows:
    test-spec gives 1, plan says unmeasured. A split between documents.
    Measured: 1, 1, 1 and 3 (domain-filtered).
  - The U4 block matches the message, not the class: under
    `options(warn = 2)` the error is a plain `simpleError`. Expected by U4.
- **BLOCKs and STOPs**: none.
- **CI cycles**: 1. All seven checks passed on the first run. Merged as
  `d81a2f6` on 2026-12-07, +914 −0. The merged tree equals the PR head;
  the one change after the gates is the leader's comment fix.
- **Break-it checks**:
  - Builder: flag set after the signal (spec D3). Only the U4 block turns
    red, out of 46.
  - Reviewer: the reset function ignores its argument; the two unarmed
    blocks turn red. The reset function returns `TRUE`; the "restores an
    armed state" block turns red.
- **Gates**: all pass. `R CMD check` Status line read by the leader:
  `1 NOTE` (CRAN incoming feasibility). Warnings 222 = base. Coverage
  96.31% → 96.34%.
- **Lines not asked for by the plan**: six section banners and short
  comments in the `update()`, `d_np_rep` and U4 blocks. The U4 block is
  asked for by U4. The `d_np_rep` comment first blamed the replicate count;
  the leader corrected it to the fixture's fixed multiples before commit.
- **What the old tester would have caught**: the same two calls that
  cannot run. Possibly the lost count-0 check for `get_anova()` on a
  replicate-weighted nonprob design, which a `method = "Wald"` call could
  fill. The reviewer found it by reading the row against the block.

### T4 — PR 4, `docs/nonprob-warn-once-docs` (PR #395)

- **Errata**:
  - E-1: NB-2 names `update()` on a `survey_glm_fit`, and a formula
    `update()` cannot run (T3). The reviewer judged the row true as
    written: a formula update stops with an error before it reaches the
    warning, which spec rule 3 covers. No change. Not a split.
  - E-2: one line of the spec's testing-rules section is 99 characters.
    A wrap slip in one document; copied verbatim. Not a split.
  - E-3: neither document places the Quick Reference row. The builder put
    it after "Both input modes". Not a split.
  - E-4: plan task 8 says to run `R CMD check`; the trial rules give the
    gates to the leader. A split between the plan and the trial rules, not
    between planning documents.
  - R-1: AC 7 asks that the PR's own files pass `air`;
    `test-nonprob-bootstrap-variance.R` fails on `develop`. Read as "the
    PR's own lines", as in T1 and the archived D16. Not a split.
- **BLOCKs and STOPs**: none.
- **CI cycles**: 2, both green. The second came from the user's U5
  change (the `NEWS.md` revert), not from a failure. Merged as `34b8382`
  on 2026-12-07, +85 −2.
- **Break-it check** (reviewer): removing the construction arm leaves the
  file green, as the plan says. With the constructor made to raise the
  warning, the armed block turns red and the unarmed version stays green.
  The arm is what makes the count-0 block able to fail.
- **Sweep**: builder and reviewer each parsed every test file. 59 blocks
  name the class; none needed an arm beyond the plan's list.
- **Gates**: all pass. `R CMD check` Status line read by the leader:
  `1 NOTE` (CRAN incoming feasibility). Warnings 222 = base.
- **Lines not asked for by the plan**: none.
- **What the old tester would have caught**: nothing more. The sweep is a
  parser task either agent does the same way.

## U5 — No `NEWS.md` edit; issue #396 for `update()` (user, 2026-12-07)

- Feature PRs do not edit `NEWS.md`. The user writes it from the
  `changelog/` entries at the merge to `main`. PR 4 task 6 and AC 5 are
  void: the spec's #388 bullet moved into
  `changelog/docs-nonprob-warn-once-docs.md` in a second commit on PR 4.
- The `update()` formula defect found in PR 3 (T3) is issue #396. It is
  outside this arc.

### T5 — PR 5, `docs/nonprob-warn-once-baseline` (PR #397)

| Run | Commit | glm | SRS fallback | small-cell | others | total |
|---|---|---|---|---|---|---|
| 1 | `1c726d3` | 120 | 104 | 80 | 22 | 326 |
| 2 | `34b8382` | 120 | 0 | 80 | 22 | 222 |

- **Errata**:
  - Rows 7.3 and 7.4 and plan task 3 expect run 1 to show 120, 84 and 61
    (total 369; run-2 total 265). Run 1 shows 120, 80 and 22. The fall
    predates the arc: likely commits since `46c2b4d` such as #351
    (unmeasured). Installed Suggests packages cannot explain a fall. Not a
    split: the figures were right when written and went stale.
  - The leader's covr gate and `devtools::test()` agree at both commits
    (326, 222), so the T1 note that the gap came from the instrument was
    wrong. The gap is in the code base, not the tool.
  - Plan task 6 asks the builder to run `R CMD check`; the trial gives it
    to the leader. Same process split as T4 E-4.
- **BLOCKs and STOPs**: 1 reviewer BLOCK. The builder's classifier
  matched small-cell warnings by the text "AAPOR guidance" and missed the
  `get_diffs()` form of the same class ("(threshold: N)"), so 2 per run
  went to "others" (78/24 in place of 80/22). The totals were right. The
  builder fixed it from the saved CSVs without a new run; the leader
  checked the counts (78 + 2 = 80 in each run) and did not re-review.
- **CI cycles**: 1. All seven checks passed on the first run. Merged as
  `21bfd00` on 2026-12-07, +40 −1.
- **Gates**: all pass. `R CMD check` Status line read by the leader:
  `1 NOTE`. Warnings 222.
- **Lines not asked for by the plan**: the `CLAUDE.md` paragraph states
  that `surveytidy` and `srr` were installed, at the leader's request,
  because the old text said they were not.
- **What the old tester would have caught**: the old tester checked a
  figure against the test-spec, which said 84 and 61, so it would have
  flagged the run-1 difference but not the misclassified two. The
  reviewer caught the misclassification by reading the source of the
  class.

### T6 — Trial result and comparison (leader, 2026-12-07)

All five PRs merged on 2026-12-07: #392, #393, #394, #395, #397. Suite
16,719 → 16,963 passing; warnings 326 → 222; coverage 96.32% → 96.34%.
`develop` CI is green at `34b8382`; the run for `9c106a0` shows a
cancelled macOS job, not a test failure.

The archive rows are from `plans/proposal-slim-pipeline.md` §"The gates
now catch little" and `CLAUDE.md`. The analysis-cell-performance row is
the first trial (D17 to D31 in its archive). "—" means the archive does
not record the figure.

| Arc | Pipeline | PRs | Tester BLOCKs | Reviewer BLOCKs | STOPs | Errata | CI cycles |
|---|---|--:|--:|--:|--:|--:|--:|
| replicate-oracle-tests | full | 9 | 0 | 0 | 0 | — | — |
| replicate-scale-jkn-bootstrap | full | 5 | 0 | 0 | 0 | 10 | — |
| replicate-fay-rho | full | 9 | 0 | 0 | 1 | — | — |
| replicate-supplied-args | full | 6 | 0 | 1 | 0 | — | — |
| analysis-cell-performance | slim, trial 1 | 8 | n/a | 0 | 0 | 53 | 9 (one failure, D19) |
| nonprob-warn-once | slim, trial 2 | 5 | n/a | 1 | 0 | 20 | 6 (no failure) |

What this arc shows:

- **Errata by cause.** 20 recorded. 4 come from a split between the
  planning documents (T1 ×2, T2 R-3, T3 copies-before); one of those was
  already resolved by test-spec E-2. 2 are process splits between the plan
  and the trial rules (T4 E-4, T5). The rest are stale figures, wording
  slips, a test-spec reasoning error (T2 R-2) and facts no document
  checked (T3 `update()`, `get_anova()`). With the builder reading every
  document, none of the 20 reached the code as a defect.
- **BLOCKs.** One, on PR 5: a classifier that matched a warning class by
  message text and missed one of its two forms. Fixed from saved data in
  one round.
- **CI cycles.** 6 for 5 PRs. The one extra cycle came from a user scope
  change (U5), not a failure.
- **The reviewer's break-it check found the arc's only real test gap.**
  On PR 2 it moved the flag after the signal (spec D3) and every test
  stayed green, including every block planned for PR 3. The test-spec's
  stated reason for leaving that case out was wrong, so a tester reading
  the test-spec alone would not have found it. U4 added the block; it is
  the only one of 46 that turns red under that break.
- **Defects found outside the arc.** #396: `update()` with a new formula
  overwrites the design on every `survey_glm_fit`. Found by the PR 3
  builder running a planned call.
- **Where the old tester might have added something.** It would have run
  the full suite itself; every reviewer used the leader's gate log. It
  might have asked for a substitute for the dropped `get_anova()` call on
  the replicate-weighted design (T3). Neither changed a result here.
- **Not measured.** Total tokens. The proposal asks for them; this run did
  not use `explain-usage` or the PR #157 profiler.
