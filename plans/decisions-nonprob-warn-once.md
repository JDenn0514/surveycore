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
