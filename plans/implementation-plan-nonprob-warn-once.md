# Implementation plan — nonprob-warn-once

**Issue**: #388
**Status**: PLAN_READY (2026-12-05)
**Spec**: `spec.md` v0.3 (SPEC_READY), with errata E-1 and E-3
**Test-spec**: `test-spec.md` v0.3, with erratum E-1
**PR count**: 5, shipped in order 1 to 5. No two PRs run at the same time.
**Branch base**: every branch cuts from `develop` and targets `develop`.
**Revision**: pass 3. Pass 2 resolved plan-review pass 1 (R-1 to R-7, S-1 to
S-7) and split the pass-1 PR 7 into two PRs, now PR 4 (tests and
documentation) and PR 5 (the baseline); `decisions.md` PS-1 records why.
Pass 3 merges pass-2 PRs 3 to 6 into one PR 3 by user decision;
`decisions.md` U3 records why.

## Shipping order and why

The change has one step that cannot split: the moment the seven inline
`cli::cli_warn()` sites start to read the session flag. At that moment every
existing block that pins more than one copy goes red unless its pin moves to
one in the same PR. So the plan builds everything that is harmless before
that step, makes the step in one PR, and adds everything that depends on it
after.

- **PR 1 lands the parts that change no behaviour.** The session environment,
  the reset function, the test helper `local_nonprob_srs_armed()` and the
  setup file `tests/testthat/setup-nonprob-srs.R` all land here. While the
  seven sites still call `cli::cli_warn()` inline, nothing reads the flag. So
  the setup file marking the warning as raised changes nothing, and an arm
  call in an existing block changes nothing. PR 1 arms every existing block
  that asserts count 1 and does not change its pin. The suite stays green and
  the warning total stays at the base figure.
- **PR 2 is the switch.** It adds `.warn_nonprob_srs_fallback()`, replaces the
  seven sites, and in the same PR moves every pin that held more than one copy
  to one, rewrites the golden-coverage block, and accepts the one-line
  `_snaps/glm.md` change. Because PR 1 already armed every count-1 block, the
  blocks that keep their pin pass on the first run after the switch. This is
  12 test-spec rows, at the bound.
- **PR 3 adds the new file** `tests/testthat/test-nonprob-warn-once.R` and
  its snapshot file. Its blocks pass on merge because PR 2's code is already
  in `develop`. PR 3 carries 46 test-spec rows, over the 12-row bound, because
  the user chose to ship the four pass-2 PRs for this file as one
  (`decisions.md` U3).
- **PR 4 finishes the tests and the documentation.** It arms the nine
  remaining existing count-0 blocks, sweeps the suite for any block left
  unarmed, and writes `plans/error-messages.md`, `NEWS.md` and
  `.claude/rules/testing-surveycore.md`.
- **PR 5 measures and rewrites the `CLAUDE.md` warning baseline.** It goes
  last because it must be measured after every test change is in.

The nine count-0 blocks armed in PR 4 pass with or without the arm, before
and after the switch: they run on designs that never reach the SRS branch.
Arming them earlier would not change a result. Between PR 2 and PR 4 they
would not catch a regression that raised the warning on a
replicate-weighted design. That gap is accepted to keep PR 1 inside the
budget.

### Base commit for the baseline measurement

Run 1 of the baseline measurement is on the **arc base commit**: the
`develop` commit PR 1 branches from. PR 1 records that SHA. At PR 5's base
the SRS-fallback count is already 0, so a run there cannot show the 104 → 0
move. `spec.md` and `test-spec.md` carry this as erratum E-1.

## Rules for every builder in this arc

- Read `spec.md` for the code contracts. This plan transcribes every test
  value you need. Do not look for test values anywhere else.
- Do not name a test block after a row number.
- Every new `expect_equal()` carries an explicit `tolerance =`. This arc adds
  none outside the existing golden comparison.
- Count warnings with `expect_warning_count(expr, class, n)` from
  `tests/testthat/helper-cell-golden.R`. It passes only when `expr` raises
  exactly `n` warnings, one of each class in `class` (recycled to length `n`),
  and no other warning. It does not check order. It returns the value of
  `expr`. For count 0 use `expect_no_warning(<call>, class =
  "surveycore_warning_nonprob_srs_fallback")`. Never use
  `withCallingHandlers()`, `tryCatch()` or `suppressWarnings()` to count.
- A single `expect_warning(class = )` passes when the call raises two or
  three copies: testthat 3e catches the first and lets the others through.
  To pin exactly one copy, use `expect_warning_count(..., 1L)`.
- If a call raises a warning of a class the task does not name, do not
  suppress it. Add the class to the vector, raise `n` to match, and record
  the class and the call in the implementation notes.
- Accept new or changed snapshots with `testthat::snapshot_review()`, never
  `snapshot_accept()`.
- On Windows, run the suite without `LANG` and `LC_ALL` (`CLAUDE.md`).
- "Arm" means: call `local_nonprob_srs_armed()` on its own line before the
  first counted call of the block. In a looping helper, call it immediately
  before each counted call.
- **Base warning figure.** The warning total that `devtools::test()` reports
  on the PR's own base commit, run on the same machine as the branch run.
  The criteria of PRs 1 to 4 compare the branch run against this figure.
  For PRs 3 and 4 the base commit already holds PR 2, so the figure is the
  post-switch figure.
- **Check clean.** `R CMD check` gives 0 errors, 0 warnings, and only the
  pre-approved notes in `.claude/rules/r-package-conventions.md` §Package
  check hygiene.

## PR map

- [ ] PR 1: `fix/nonprob-warn-once-flag` — add the session flag, its reset
  function and the test infrastructure, and arm the existing count-1 blocks,
  with no change in behaviour
  - **Budget** — 11 test-spec rows | 8 criteria
  - **Test-spec rows** — §6 rows 6.7, 6.12, 6.13, 6.14, 6.17, 6.18, 6.19,
    6.20, 6.21, 6.22, 6.23
  - **Tasks**
    1. Record the arc base commit: the SHA of `develop` that this branch cuts
       from. Write it in the implementation notes and in the PR description.
    2. In `R/utils.R`, add `.surveycore_session` exactly as `spec.md`
       §`.surveycore_session` shows, and `.reset_nonprob_srs_fallback(warned
       = FALSE)` per `spec.md` §`.reset_nonprob_srs_fallback()`: it sets
       `.surveycore_session$nonprob_srs_warned` to `warned` and returns the
       previous value invisibly. Do not add `.warn_nonprob_srs_fallback()` in
       this PR; PR 2 adds it with its seven callers.
    3. Create `tests/testthat/helper-nonprob-srs.R` with the comment and body
       `spec.md` §`local_nonprob_srs_armed()` gives, verbatim.
    4. Create `tests/testthat/setup-nonprob-srs.R` with the comment and body
       `spec.md` §`tests/testthat/setup-nonprob-srs.R` gives, verbatim.
    5. Run the full suite. Verify 0 failures and that the warning total equals
       the base warning figure. Nothing reads the flag yet, so nothing may
       move.
    6. In `tests/testthat/test-analysis-cell-equivalence.R`, arm in
       `expect_quiet_golden()` and `expect_noisy_golden()` immediately before
       each `scenarios[[id]]()` call inside the `for` loop. Do not touch
       `expect_na_marker_matches()` (PR 2 arms it).
    7. In `tests/testthat/test-glm.R`, arm these three blocks:
       - `survey_glm() nonprob NULL repweights: emits surveycore_warning_nonprob_srs_fallback`
       - `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text`
       - `survey_glm() nonprob NULL repweights: warning emitted exactly once`
    8. In the third block above, replace the `withCallingHandlers()` count
       with `expect_warning_count(survey_glm(fx$nonprob_no_rep, y1 ~ y2),
       "surveycore_warning_nonprob_srs_fallback", 1L)`. Before the switch,
       `survey_glm()` already raises one copy, so this passes now.
    9. In `tests/testthat/test-conversion.R`, arm these five blocks:
       - `as_svydesign() reproduces a plain nonprob's mean and SE [numerical]`
       - `default confint() on a converted plain nonprob matches [numerical]`
       - `as_svydesign() converts a nonprob design carrying a zero weight [numerical]`
       - `as_svydesign() converts a filtered plain-shaped nonprob to the domain [numerical]`
       - `the rebuilt design no longer warns about the SRS approximation`
    10. In `tests/testthat/test-nonprob-bootstrap-variance.R`, arm these two
        blocks:
        - `get_means() on no-repweights survey_nonprob emits nonprob_srs_fallback`
        - `SRS fallback warning still fires for JK1 nonprob without replicates`
    11. Change nothing else in any of these blocks.
    12. Verify: run each edited file with `testthat::test_file()`, then the
        full suite. Every edited block passes, and the warning total equals
        the base warning figure.

    No test in this PR can fail first: the PR changes no behaviour, and every
    arm is a no-op until PR 2. The failing-first step of the arc is PR 2
    task 1.
  - **Acceptance criteria**
    1. The three `test-glm.R` blocks in task 7 pass, and each calls
       `local_nonprob_srs_armed()` before its first counted call.
    2. `survey_glm() nonprob NULL repweights: warning emitted exactly once`
       contains no `withCallingHandlers()` and counts with
       `expect_warning_count(..., "surveycore_warning_nonprob_srs_fallback", 1L)`.
    3. The five `test-conversion.R` blocks in task 9 pass, and each arms before
       its first counted call.
    4. The two `test-nonprob-bootstrap-variance.R` blocks in task 10 pass, and
       each arms before its first counted call.
    5. Every block in `test-analysis-cell-equivalence.R` passes, and
       `expect_quiet_golden()` and `expect_noisy_golden()` arm immediately
       before each scenario call.
    6. `R/utils.R` defines `.surveycore_session` with
       `nonprob_srs_warned = FALSE` and `.reset_nonprob_srs_fallback()`, which
       returns the previous flag value invisibly;
       `.warn_nonprob_srs_fallback()` is defined nowhere under `R/`;
       `tests/testthat/helper-nonprob-srs.R` and
       `tests/testthat/setup-nonprob-srs.R` match `spec.md` verbatim; the arc
       base SHA is in the PR description.
    7. `devtools::test()`: 0 failures, and the warning total equals the base
       warning figure. No file under `tests/testthat/_snaps/` changes.
    8. Check clean. The PR's own files pass `air format --check`.
  - **Files touched** — `R/utils.R`; `tests/testthat/helper-nonprob-srs.R`
    (new); `tests/testthat/setup-nonprob-srs.R` (new);
    `tests/testthat/test-analysis-cell-equivalence.R`;
    `tests/testthat/test-glm.R`; `tests/testthat/test-conversion.R`;
    `tests/testthat/test-nonprob-bootstrap-variance.R`
  - **Pipeline tier**: recommended

- [ ] PR 2: `fix/nonprob-warn-once-switch` — raise the SRS-fallback warning
  once per session, and move every pin that held more than one copy to one
  - **Budget** — 12 test-spec rows | 8 criteria
  - **Test-spec rows** — §5 rows 5.2, 5.4; §6 rows 6.1, 6.2, 6.3, 6.4, 6.5,
    6.6, 6.8, 6.9, 6.10, 6.11
  - **Depends on** — PR 1 merged (the helper, the setup file, and the arms in
    `test-glm.R`, `test-conversion.R`, `test-nonprob-bootstrap-variance.R` and
    the two golden loop helpers).
  - **Tasks**
    1. Write the failing pins in `tests/testthat/helper-cell-golden.R`. Set
       each of these five `cell_golden_noisy` entries to exactly one element,
       `"surveycore_warning_nonprob_srs_fallback"`:
       - `"freqs/np_srs"` (was 2 elements)
       - `"means/np_srs"` (was 3)
       - `"means/np_srs_dom"` (was 3)
       - `"totals/np_srs"` (was 3)
       - `"ratios/np_srs"` (was 3)

       Leave `"variance/np_srs"` and `"covariance/np_srs"` as they are (one
       element each).
    2. Add one sentence to the comment above `cell_golden_noisy`: after #388
       the five `np_srs` entries above record one copy, not the fixture's
       per-cell count.
    3. In `tests/testthat/test-analysis-cell-equivalence.R`, rewrite the block
       `every golden scenario is asserted by at least one block`:
       - Keep `expect_setequal()` on the scenario names, `expect_length(...,
         261L)`, and both other `expect_setequal()` name checks.
       - For every id in `cell_golden_noisy` except the five in task 1, keep
         the `expect_identical(sort(...), sort(...))` comparison.
       - For the five ids, assert separately that the fixture records
         `"freqs/np_srs"` 2, `"means/np_srs"` 3, `"means/np_srs_dom"` 3,
         `"totals/np_srs"` 3 and `"ratios/np_srs"` 3 copies of
         `"surveycore_warning_nonprob_srs_fallback"`, and that
         `cell_golden_noisy` holds exactly one copy for each.
    4. In the same file, arm in `expect_na_marker_matches()` immediately
       before each of its two counted calls (`ca[[fn]]()` and `cb[[fn]]()`).
    5. In the block `an NA domain marker gives the same results as FALSE on a
       nonprob design without replicate weights`, change `3L` to `1L` in
       `rep("surveycore_warning_nonprob_srs_fallback", 3L)`, and replace the
       comment with one that says: one fallback warning per session,
       re-armed before each call.
    6. In `tests/testthat/test-analysis-methods-coef-vcov.R`, block `vcov() on
       a survey_nonprob result without replicate weights has NA
       off-diagonals`: arm before the `get_totals()` call; replace the two
       nested `expect_warning()` calls with `r <-
       expect_warning_count(get_totals(d, f2, variance = "se"),
       "surveycore_warning_nonprob_srs_fallback", 1L)`; replace the comment
       with one that says the warning fires once per session.
    7. In `tests/testthat/test-analysis-totals.R`, block `get_totals() factor
       level totals sum to the population size on every design class`: arm
       before the nonprob call; replace the two nested `expect_warning()`
       calls on the nonprob design with one `expect_warning_count(<the same
       call>, "surveycore_warning_nonprob_srs_fallback", 1L)` that keeps the
       result assignment; add a comment that says the warning fires once per
       session.
    8. Run the four edited test files. Verify the pins from tasks 1, 5, 6
       and 7 fail (the task 3 block compares fixture data only, so it passes
       before the switch): the sites still raise one copy per cell, two or three per
       call.
    9. In `R/utils.R`, add `.warn_nonprob_srs_fallback()` per `spec.md`
       §`.warn_nonprob_srs_fallback()`: the flag check is the first statement
       of the body, the flag is set before the signal, and the
       `cli::cli_warn()` call is the spec's, verbatim, with the third bullet.
    10. Replace the inline `cli::cli_warn()` block with one call to
        `.warn_nonprob_srs_fallback()` at the same point in each of the seven
        dispatchers: `.mean_cell()` in `R/analysis-means-helpers.R`,
        `.total_cell()` in `R/analysis-totals-helpers.R`, `.freq_cell()` in
        `R/analysis-freqs-helpers.R`, `.variance_cell()` in
        `R/analysis-variance-helpers.R`, `.covariance_pair_result()` in
        `R/analysis-covariance-helpers.R`, `.corr_vcov_pair()` in
        `R/analysis-corr-helpers.R`, and `.glm_vcov_dispatch()` in `R/glm.R`.
        Nothing else in these files changes.
    11. Run the full suite. Verify the pins now pass. The snapshot `survey_glm()
        nonprob NULL repweights: warning snapshot matches NB-2 text` fails on
        one added line. Review it with `testthat::snapshot_review()` and
        accept it only if the diff is exactly one added line, `  i This
        warning is displayed once per session.`
    12. If another block fails because it expected this warning, arm it, list
        it in the implementation notes, and stop to report it if the block is
        not an obvious case of this warning.
    13. Verify: full suite 0 failures; the class string
        `surveycore_warning_nonprob_srs_fallback` appears in exactly one file
        under `R/`.
  - **Acceptance criteria**
    1. The five `cell_golden_noisy` entries `freqs/np_srs`, `means/np_srs`,
       `means/np_srs_dom`, `totals/np_srs` and `ratios/np_srs` each hold
       exactly one element, `"surveycore_warning_nonprob_srs_fallback"`, and
       the comment above the list carries the #388 sentence.
    2. `every golden scenario is asserted by at least one block` passes and
       asserts fixture counts 2, 3, 3, 3, 3 and a pinned count of 1 for those
       five ids, with the comparison kept for every other id.
    3. Every block in `test-analysis-cell-equivalence.R` passes, and
       `tests/testthat/fixtures/analysis-cell-golden.rds` is byte-identical to
       `develop`.
    4. `an NA domain marker gives the same results as FALSE on a nonprob
       design without replicate weights` passes with a one-copy pin, and its
       comment says one fallback warning per session, re-armed before each
       call.
    5. `vcov() on a survey_nonprob result without replicate weights has NA
       off-diagonals` and `get_totals() factor level totals sum to the
       population size on every design class` pass, each pinning exactly one
       copy with `expect_warning_count(..., 1L)` after an arm, and each with
       a comment that says the warning fires once per session.
    6. `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2
       text` passes, and `tests/testthat/_snaps/glm.md` differs from
       `develop` by exactly the one added line in that snapshot.
    7. Source boundary: `surveycore_warning_nonprob_srs_fallback` appears in
       `R/utils.R` and in no other `R/` file; the first statement in the body
       of `.warn_nonprob_srs_fallback()` is the flag check, and the flag is
       set before `cli::cli_warn()`; no `R/` file outside the eight in Files
       touched changes, so `R/methods-conversion.R` and `R/glm-anova.R` are
       unchanged.
    8. `devtools::test()`: 0 failures, and the warning total is lower than the
       base warning figure. Check clean. The PR's own files pass `air format
       --check`.
  - **Files touched** — `R/utils.R`; `R/analysis-means-helpers.R`;
    `R/analysis-totals-helpers.R`; `R/analysis-freqs-helpers.R`;
    `R/analysis-variance-helpers.R`; `R/analysis-covariance-helpers.R`;
    `R/analysis-corr-helpers.R`; `R/glm.R`;
    `tests/testthat/helper-cell-golden.R`;
    `tests/testthat/test-analysis-cell-equivalence.R`;
    `tests/testthat/test-analysis-methods-coef-vcov.R`;
    `tests/testthat/test-analysis-totals.R`;
    `tests/testthat/_snaps/glm.md`; plus any test file task 12 finds, listed
    in the implementation notes
  - **Pipeline tier**: recommended

- [ ] PR 3: `test/nonprob-warn-once` — create the new test file and prove the
  once-per-session rule: one copy on each multi-cell function and on calls
  that run other functions inside them, the session rule and the test
  helper's restore, no copy on other designs, and the text and the warning
  order in snapshots
  - **Budget** — 46 test-spec rows | 23 criteria, over the 12-row bound by
    user override, decision U3
  - **Test-spec rows** — §Invariants (the one bullet); §1 rows 1.1 to 1.9;
    §2 rows 2.1 to 2.11; §3 rows 3.1 to 3.11; §4 rows 4.1 to 4.4; §5 rows
    5.1, 5.3, 5.5, 5.6; §Edge cases rows E1, E2, E3, E4, E5, E6
  - **Depends on** — PR 2 merged.
  - **Tasks**
    1. Create `tests/testthat/test-nonprob-warn-once.R`. At the top level,
       build the fixtures with exactly this code:

       ```r
       df <- make_survey_data(seed = 42L)
       df$f2 <- factor(ifelse(df$y3 == 1L, "yes", "no"))
       df$grp <- factor(df$group)

       d_np <- as_survey_nonprob(df, weights = wt)

       df_rw <- df
       df_rw$rw1 <- df_rw$wt * 1.02
       df_rw$rw2 <- df_rw$wt * 0.98
       df_rw$rw3 <- df_rw$wt * 1.01
       d_np_rep <- as_survey_nonprob(
         df_rw,
         weights = wt,
         repweights = tidyselect::all_of(c("rw1", "rw2", "rw3")),
         type = "bootstrap"
       )

       d_tay <- as_survey(
         df,
         ids = psu,
         weights = wt,
         strata = strata,
         fpc = fpc,
         nest = TRUE
       )

       df_rep <- make_survey_data(design = "replicate", type = "brr", seed = 42L)
       df_rep$f2 <- factor(ifelse(df_rep$y3 == 1L, "yes", "no"))
       df_rep$grp <- factor(df_rep$group)
       d_rep <- as_survey_replicate(
         df_rep,
         weights = wt,
         repweights = tidyselect::starts_with("repwt_"),
         type = "BRR"
       )

       df_tph <- make_survey_data(design = "twophase", seed = 42L)
       df_tph$f2 <- factor(ifelse(df_tph$y3 == 1L, "yes", "no"))
       df_tph$grp <- factor(df_tph$group)
       d_tph <- as_survey_twophase(
         as_survey(
           df_tph,
           ids = psu,
           weights = wt,
           strata = strata,
           fpc = fpc,
           nest = TRUE
         ),
         subset = subset,
         method = "approx"
       )
       ```

       Add a file header comment that says the file covers the once-per-session
       rule for `surveycore_warning_nonprob_srs_fallback` (#388) and that
       every block arms first.
    2. Write the first block, `the fixture designs pass the design
       invariants`, which calls `test_invariants()` once on each of `d_np`,
       `d_tay`, `d_rep` and `d_tph`. No later block in the file calls it.
    3. Write one block per row of this table. Each block arms, then runs
       `r <- expect_warning_count(<call>,
       "surveycore_warning_nonprob_srs_fallback", 1L)`. The last column is the
       copy count before the switch, measured at `6316319` (R 4.6.1, Windows)
       unless marked unmeasured. A block whose count before is 1 passes
       before the switch too; it guards against a regression and does not
       show the change.

       | Block name | Call | Copies before |
       |---|---|---|
       | `get_means() raises the SRS-fallback warning once on a grouped nonprob call` | `get_means(d_np, y1, group = grp, min_cell_n = 0L)` | 3 |
       | `get_totals() raises the SRS-fallback warning once on a grouped nonprob call` | `get_totals(d_np, y1, group = grp, min_cell_n = 0L)` | 3 |
       | `get_freqs() raises the SRS-fallback warning once on a grouped nonprob call` | `get_freqs(d_np, f2, group = grp, min_cell_n = 0L)` | 6 |
       | `get_corr() raises the SRS-fallback warning once on a three-variable nonprob call` | `get_corr(d_np, c(y1, y2, y3), min_cell_n = 0L)` | 3 |
       | `get_ratios() raises the SRS-fallback warning once on a grouped nonprob call` | `get_ratios(d_np, y3, y1, group = grp, min_cell_n = 0L)` | 9 |
       | `get_quantiles() raises the SRS-fallback warning once on a grouped nonprob call` | `get_quantiles(d_np, y1, group = grp, min_cell_n = 0L)` | 9 |
       | `get_variance() raises the SRS-fallback warning once on a grouped two-variable nonprob call` | `get_variance(d_np, c(y1, y2), group = grp, min_cell_n = 0L)` | 6 |
       | `get_covariance() raises the SRS-fallback warning once on a three-variable nonprob call` | `get_covariance(d_np, c(y1, y2, y3), min_cell_n = 0L)` | 3 |
       | `survey_glm() raises the SRS-fallback warning once on a nonprob design` | `survey_glm(d_np, y1 ~ y2 + grp)` | 1 |
       | `get_means() raises the SRS-fallback warning once on a one-cell nonprob call` | `get_means(d_np, y1, min_cell_n = 0L)` | 1 |
       | `get_means() raises the SRS-fallback warning once on a domain-filtered nonprob design` | build `d_dom <- .testhelper_mark_domain(d_np, survey_data(d_np)$y2 > 0)` before the arm, then count `get_means(d_dom, y1, group = grp, min_cell_n = 0L)` | unmeasured |

    4. Verify: run the file with `testthat::test_file()`, then the full suite.
       To see the grouped blocks fail first, run the file in a worktree at the
       PR 1 merge commit (before the switch), not at the arc base commit,
       where the test helper does not exist.
    5. Append to `tests/testthat/test-nonprob-warn-once.R` one block per row of
       the table below. "fallback" means
       `"surveycore_warning_nonprob_srs_fallback"`; "inference" means
       `"surveycore_warning_nonprob_inference"`. Each block arms, then runs
       `r <- expect_warning_count(<call>, <class vector>, <n>)`.
    6. For the four blocks marked "needs fit": after the first arm, build the
       fit with `fit <- expect_warning_count(survey_glm(d_np, y1 ~ y2 + grp),
       "surveycore_warning_nonprob_srs_fallback", 1L)`. The fit uses up the
       copy, so arm again on the next line, then count the block's call alone.

       The last column is the fallback copy count before the switch, measured
       at `6316319` (R 4.6.1, Windows) unless marked unmeasured. A block whose
       count before is 1 passes before the switch too.

       | Block name | Call | Class vector; `n` | Needs fit | Copies before |
       |---|---|---|---|---|
       | `get_diffs() raises the SRS-fallback warning once on a nonprob design` | `get_diffs(d_np, y1, treats = grp, min_cell_n = 0L)` | fallback; 1 | no | 1 |
       | `get_t_test() raises the SRS-fallback warning once on a grouped nonprob call` | `get_t_test(d_np, y1, by = f2, group = grp, min_cell_n = 0L)` | fallback; 1 | no | 3 |
       | `get_pairwise() raises the SRS-fallback warning once on a nonprob design` | `get_pairwise(d_np, y1, by = grp, min_cell_n = 0L)` | fallback; 1 | no | 3 |
       | `get_effective_n(method = "deff") raises the SRS-fallback warning once on a nonprob design` | `get_effective_n(d_np, y1, group = grp, method = "deff", min_cell_n = 0L)` | fallback; 1 | no | 3 |
       | `get_anova() on a nonprob fit raises one SRS-fallback and one inference warning` | `get_anova(fit)` | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | yes | 3 |
       | `get_anova(method = "Wald") on a two-term nonprob fit raises one SRS-fallback and one inference warning` | `get_anova(fit, method = "Wald")` | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | yes | 1 |
       | `anova() on a nonprob fit raises one SRS-fallback and one inference warning` | `anova(fit)` | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | yes | 3 |
       | `get_anova() on a nonprob design raises one SRS-fallback and one inference warning` | `get_anova(d_np, y1 ~ y2 + grp)` | `c("surveycore_warning_nonprob_srs_fallback", "surveycore_warning_nonprob_inference")`; 2 | no | 4 |
       | `get_means() on a collection of two plain nonprob designs raises the SRS-fallback warning once` | `get_means(as_survey_collection(a = d_np, b = d_np), y1, min_cell_n = 0L)` | fallback; 1 | no | 2 |
       | `update() on a nonprob fit raises the SRS-fallback warning once` | `update(fit, . ~ . - grp)` | fallback; 1 | yes | unmeasured |
       | `get_means() on a collection with one replicate-weighted member raises the SRS-fallback warning once` | `get_means(as_survey_collection(a = d_np_rep, b = d_np), y1, min_cell_n = 0L)` | fallback; 1 | no | unmeasured |
       | `survey_glm(quiet = TRUE) still raises the SRS-fallback warning once` | `survey_glm(d_np, y1 ~ y2, quiet = TRUE)` | fallback; 1 | no | unmeasured |

    7. Verify: run the file with `testthat::test_file()`, then the full suite.
       To see a block fail first, run it in a worktree at the PR 1 merge
       commit, not at the arc base commit.
    8. Append to `tests/testthat/test-nonprob-warn-once.R` the blocks of
       tasks 9 to 20, in this order. "Count 1" means
       `expect_warning_count(<call>,
       "surveycore_warning_nonprob_srs_fallback", 1L)`. "Count 0" means
       `expect_no_warning(<call>, class =
       "surveycore_warning_nonprob_srs_fallback")`.
    9. `a second get_means() call in the session raises no SRS-fallback
       warning`: arm. `get_means(d_np, y1, group = grp, min_cell_n = 0L)`
       count 1, then the same call count 0. Comment: the first
       `expect_warning_count()` muffles its copy, so the block also shows that
       a muffled copy uses up the session's copy.
    10. `a call on a second nonprob design in the session raises no
        SRS-fallback warning`: arm. `get_means(d_np, y1, min_cell_n = 0L)`
        count 1. Then `d_np_b <- as_survey_nonprob(make_survey_data(seed =
        7L), weights = wt)` and `get_means(d_np_b, y1, min_cell_n = 0L)`
        count 0.
    11. `a call that stops after the SRS-fallback warning keeps the session
        copy used`: build `df_z <- df; df_z$zero <- 0` and `d_z <-
        as_survey_nonprob(df_z, weights = wt)`. Arm. Run
        `expect_warning(expect_error(get_ratios(d_z, y1, zero, min_cell_n =
        0L), class = "surveycore_error_ratio_zero_denominator"), class =
        "surveycore_warning_nonprob_srs_fallback")`. Then `get_means(d_z, y1,
        min_cell_n = 0L)` count 0.
    12. `a call that stops before any variance leaves the SRS-fallback warning
        armed`: arm. Run `expect_no_warning(expect_error(get_means(d_np, f2,
        min_cell_n = 0L), class = "surveycore_error_non_numeric_variable"),
        class = "surveycore_warning_nonprob_srs_fallback")`. Then
        `get_means(d_np, y1, min_cell_n = 0L)` count 1.
    13. `a call on a Taylor design leaves the SRS-fallback warning armed`: arm.
        `get_means(d_tay, y1, min_cell_n = 0L)` count 0, then
        `get_means(d_np, y1, min_cell_n = 0L)` count 1.
    14. `get_effective_n(method = "kish") leaves the SRS-fallback warning
        armed`: arm. `get_effective_n(d_np, y1, group = grp, method = "kish",
        min_cell_n = 0L)` count 0, then `get_means(d_np, y1, min_cell_n = 0L)`
        count 1.
    15. `a polychoric abort leaves the SRS-fallback warning armed`: build,
        before the arm,

        ```r
        df_o <- df
        df_o$ord1 <- factor(
          cut(df_o$y1, breaks = 5, labels = FALSE, include.lowest = TRUE),
          ordered = TRUE
        )
        df_o$ord2 <- factor(
          cut(df_o$y2, breaks = 5, labels = FALSE, include.lowest = TRUE),
          ordered = TRUE
        )
        d_o <- as_survey_nonprob(df_o, weights = wt)
        ```

        Arm. Run `expect_no_warning(expect_error(get_corr(d_o, x = c(ord1,
        ord2), method = "polychoric"), class =
        "surveycore_error_polychoric_design_unsupported"), class =
        "surveycore_warning_nonprob_srs_fallback")`. Then `get_means(d_o, y1,
        min_cell_n = 0L)` count 1. If the polychoric call raises a copy, record
        it in the implementation notes; do not change the assertion.
    16. `a one-term Wald get_anova() leaves the SRS-fallback warning armed`:
        arm. `fit1 <- expect_warning_count(survey_glm(d_np, y1 ~ y2),
        "surveycore_warning_nonprob_srs_fallback", 1L)`. Arm again.
        `expect_warning_count(get_anova(fit1, method = "Wald"),
        "surveycore_warning_nonprob_inference", 1L)`. Then `get_means(d_np, y1,
        min_cell_n = 0L)` count 1.
    17. `the test run starts with the SRS-fallback warning marked as raised`:
        no arm. `get_means(d_np, y1, min_cell_n = 0L)` count 0. Comment: this
        block does not arm on purpose; the setup file and the restore at the
        end of every armed block leave the warning marked as raised, and the
        block fails when run on its own outside a test runner.
    18. `local_nonprob_srs_armed() restores the raised state when its frame
        exits`: no arm at block level. Define `arm_and_leave <- function() {
        local_nonprob_srs_armed(); invisible(NULL) }` inside the block. Call
        `arm_and_leave()`. Then `get_means(d_np, y1, min_cell_n = 0L)` count
        0. Comment: no block-level arm on purpose; the block tests that the
        helper's restore puts back "raised".
    19. `local_nonprob_srs_armed() restores an armed state when its frame
        exits`: arm at block level. Define `arm_and_leave` as in task 18 and
        call it. Then `get_means(d_np, y1, min_cell_n = 0L)` count 1. Comment:
        a helper that always restored "raised" would give 0 here.
    20. `get_means() raises the SRS-fallback warning once on an empty domain`:
        build `d_empty <- .testhelper_mark_domain(d_np, rep(FALSE, nrow(df)))`
        before the arm. Arm. `get_means(d_empty, y1, min_cell_n = 0L)` count
        1.
    21. Verify: run the file with `testthat::test_file()`, then the full
        suite.
    22. Append four blocks to `tests/testthat/test-nonprob-warn-once.R`, one
        per design. Each arms once at the top, then runs every call in the
        list below with `d` replaced by the design, each wrapped in
        `expect_no_warning(<call>, class =
        "surveycore_warning_nonprob_srs_fallback")`.

        | Block name | Design |
        |---|---|
        | `no analysis function raises the SRS-fallback warning on a replicate-weighted nonprob design` | `d_np_rep` |
        | `no analysis function raises the SRS-fallback warning on a Taylor design` | `d_tay` |
        | `no analysis function raises the SRS-fallback warning on a replicate design` | `d_rep` |
        | `no analysis function raises the SRS-fallback warning on a two-phase design` | `d_tph` |

        Calls:

        ```r
        get_means(d, y1, group = grp, min_cell_n = 0L)
        get_totals(d, y1, group = grp, min_cell_n = 0L)
        get_freqs(d, f2, group = grp, min_cell_n = 0L)
        get_corr(d, c(y1, y2, y3), min_cell_n = 0L)
        get_ratios(d, y3, y1, group = grp, min_cell_n = 0L)
        get_quantiles(d, y1, group = grp, min_cell_n = 0L)
        get_variance(d, c(y1, y2), group = grp, min_cell_n = 0L)
        get_covariance(d, c(y1, y2, y3), min_cell_n = 0L)
        survey_glm(d, y1 ~ y2 + grp)
        get_diffs(d, y1, treats = grp, min_cell_n = 0L)
        get_t_test(d, y1, by = f2, group = grp, min_cell_n = 0L)
        get_pairwise(d, y1, by = grp, min_cell_n = 0L)
        get_effective_n(d, y1, group = grp, method = "deff", min_cell_n = 0L)
        get_anova(d, y1 ~ y2 + grp)
        ```

        On `d_np_rep` only, `get_anova()` also raises
        `surveycore_warning_nonprob_inference`: wrap that call in
        `expect_warning(class = "surveycore_warning_nonprob_inference")` inside
        the `expect_no_warning()`. If any other call raises another warning on
        a design, assert it with `expect_warning(class = )` and record it. If a
        call errors on one design, record the error class and drop that call
        from that block only.
    23. Append `the SRS-fallback warning text has three bullets`: arm, then
        `expect_snapshot(r <- get_means(d_np, y1, group = grp, min_cell_n =
        0L))`. The accepted snapshot must show exactly one `Warning:` block
        with this text:

        ```
        Condition
          Warning:
          ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
          i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
          i This warning is displayed once per session.
        ```

    24. Append `the SRS-fallback warning comes before the small-cell warning`:
        arm, then `expect_snapshot(r <- get_means(d_np, y1, group = grp,
        min_cell_n = 10000L))`. The accepted snapshot shows two `Warning:`
        blocks: the fallback text of task 23 first, then the small-cell
        warning.
    25. Append `the inference warning comes before the SRS-fallback warning on
        a fit`: arm; `fit <- expect_warning_count(survey_glm(d_np, y1 ~ y2 +
        grp), "surveycore_warning_nonprob_srs_fallback", 1L)`; arm again;
        `expect_snapshot(r <- get_anova(fit))`. The accepted snapshot shows
        two `Warning:` blocks. The first is the inference warning, with these
        three bullet lines in this order:
        - `!` Variance for nonprob designs is model-based; inference assumes
          the fitted model is correctly specified.
        - `i` ANOVA p-values do not account for selection bias.
        - `v` Treat results as model-based inference; for design-based ANOVA
          use a probability-sample design.

        The second is the fallback text of task 23.
    26. Append `get_means() raises the SRS-fallback warning once on an all-NA
        outcome`: build `df_na <- df; df_na$y_na <- NA_real_; d_na <-
        as_survey_nonprob(df_na, weights = wt)` before the arm. Arm.
        `expect_warning_count(get_means(d_na, y_na, min_cell_n = 0L),
        "surveycore_warning_nonprob_srs_fallback", 1L)`.
    27. Append `get_means() with min_cell_n above every cell raises one
        SRS-fallback and one small-cell warning`: arm.
        `expect_warning_count(get_means(d_np, y1, group = grp, min_cell_n =
        10000L), c("surveycore_warning_nonprob_srs_fallback",
        "surveycore_warning_small_cell"), 2L)`.
    28. Run the file. Review the new snapshot file
        `tests/testthat/_snaps/nonprob-warn-once.md` with
        `testthat::snapshot_review()` and accept each snapshot only if it
        matches tasks 23 to 25.
    29. Verify: the full suite passes, and `tests/testthat/_snaps/conversion.md`
        is byte-identical to `develop` and its snapshot `as_svydesign() reports
        the plain-shape nonprob conversion` passes.
  - **Acceptance criteria**
    1. `tests/testthat/test-nonprob-warn-once.R` exists, builds the fixtures
       of task 1 at the top level, and opens with a header comment that names
       #388 and says every block arms first.
    2. `the fixture designs pass the design invariants` passes, calls
       `test_invariants()` once on each of the four designs, and no other
       block in the file calls `test_invariants()`.
    3. The nine blocks named in task 3 for `get_means()` (grouped),
       `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`,
       `get_quantiles()`, `get_variance()`, `get_covariance()` and
       `survey_glm()` pass, each asserting exactly one copy.
    4. `get_means() raises the SRS-fallback warning once on a one-cell nonprob
       call` and `get_means() raises the SRS-fallback warning once on a
       domain-filtered nonprob design` pass.
    5. Every block of task 3 calls `local_nonprob_srs_armed()` before its
       first counted call.
    6. The four blocks for `get_diffs()`, `get_t_test()`, `get_pairwise()` and
       `get_effective_n(method = "deff")` in task 6 pass, each asserting
       exactly one copy.
    7. The four blocks for `get_anova()` on a fit, `get_anova(method =
       "Wald")`, `anova()` and `get_anova()` on a design pass, each asserting
       exactly one copy and one `surveycore_warning_nonprob_inference`.
    8. The two collection blocks and the `update()` block pass, each asserting
       exactly one copy.
    9. `survey_glm(quiet = TRUE) still raises the SRS-fallback warning once`
       passes.
    10. Every block of task 6 arms before its first counted call, and each
        block that builds a fit arms a second time after the fit and before
        its counted call.
    11. `a second get_means() call in the session raises no SRS-fallback
        warning` and `a call on a second nonprob design in the session raises
        no SRS-fallback warning` pass, each asserting count 1 then count 0.
    12. `a call that stops after the SRS-fallback warning keeps the session
        copy used` passes, asserting the copy, the zero-denominator error, and
        count 0 on the next call.
    13. The five blocks of tasks 12 to 16 (validation abort, Taylor design,
        `method = "kish"`, polychoric abort, one-term Wald ANOVA) pass, each
        asserting count 0 or the one inference warning on the first call and
        count 1 on the `get_means()` call after it.
    14. `the test run starts with the SRS-fallback warning marked as raised`
        passes under `devtools::test()` and `testthat::test_file()`.
    15. Both `local_nonprob_srs_armed() restores ...` blocks pass: count 0
        after the inner frame exits in the unarmed block, count 1 in the
        armed block.
    16. `get_means() raises the SRS-fallback warning once on an empty domain`
        passes. Exactly two blocks in the file have no block-level arm — `the
        test run starts with the SRS-fallback warning marked as raised` and
        `local_nonprob_srs_armed() restores the raised state when its frame
        exits` — and each says why in a comment.
    17. The four `no analysis function raises the SRS-fallback warning on ...`
        blocks pass, each asserting count 0 on all fourteen calls (less any
        call recorded as erroring), with one arm at the top.
    18. `the SRS-fallback warning text has three bullets` passes, and its
        accepted snapshot holds one `Warning:` block with the three bullet
        lines of task 23, character for character.
    19. `the SRS-fallback warning comes before the small-cell warning` passes,
        and its snapshot shows the fallback block first.
    20. `the inference warning comes before the SRS-fallback warning on a fit`
        passes, and its snapshot shows the inference block of task 25 first.
    21. `get_means() raises the SRS-fallback warning once on an all-NA
        outcome` and `get_means() with min_cell_n above every cell raises one
        SRS-fallback and one small-cell warning` pass.
    22. `as_svydesign() reports the plain-shape nonprob conversion` passes,
        and `tests/testthat/_snaps/conversion.md` is byte-identical to
        `develop`.
    23. `devtools::test()`: 0 failures, and the warning total equals the base
        warning figure. Check clean. The PR's own files pass `air format
        --check`.
  - **Files touched** — `tests/testthat/test-nonprob-warn-once.R` (new);
    `tests/testthat/_snaps/nonprob-warn-once.md` (new)
  - **Pipeline tier**: recommended

- [ ] PR 4: `docs/nonprob-warn-once-docs` — arm the last count-0 blocks,
  sweep for unarmed blocks, and write the documentation
  - **Budget** — 7 test-spec rows | 7 criteria
  - **Test-spec rows** — §6 rows 6.15, 6.16, 6.24, 6.25; §7 rows 7.1, 7.2,
    7.5
  - **Depends on** — PR 3 merged.
  - **Tasks**
    1. In `tests/testthat/test-glm.R`, arm these two blocks:
       - `survey_glm() nonprob with repweights: no surveycore_warning_nonprob_srs_fallback emitted`
       - `get_means() on survey_nonprob with repweights: finite mean and se, no SRS fallback warning`
    2. In `tests/testthat/test-nonprob-bootstrap-variance.R`, arm these six
       blocks:
       - `get_means() on repweight-equipped survey_nonprob emits no srs_fallback`
       - `get_freqs() on repweight-equipped survey_nonprob emits no srs_fallback`
       - `get_totals() on repweight-equipped survey_nonprob emits no srs_fallback`
       - `get_corr() on repweight-equipped survey_nonprob emits no srs_fallback`
       - `get_covariance() on repweight-equipped survey_nonprob emits no srs_fallback`
       - `get_means() with domain filter emits no srs_fallback when repweights present`
    3. In the same file, block `as_survey_nonprob() does not emit
       nonprob_srs_fallback at construction`: arm before the constructor call,
       and change `expect_no_warning(as_survey_nonprob(df, weights = wt))` to
       `expect_no_warning(as_survey_nonprob(df, weights = wt), class =
       "surveycore_warning_nonprob_srs_fallback")`.
    4. Sweep the test suite for any `test_that()` block that asserts
       `surveycore_warning_nonprob_srs_fallback` or its absence and does not
       arm before its first counted call. Two blocks in
       `test-nonprob-warn-once.R` are exempt by design: `the test run starts
       with the SRS-fallback warning marked as raised` and
       `local_nonprob_srs_armed() restores the raised state when its frame
       exits`. Arm every other block found and list it in the implementation
       notes, or write "none found". A block about
       `surveycore_warning_srs_no_weights` (for example
       `test-methods-compat.R` near line 445) is a different warning; leave
       it.
    5. Replace row NB-2 in `plans/error-messages.md` with the text in
       `spec.md` §Documentation contracts, verbatim. Leave the CN-3 note as
       it is.
    6. Add the bullet in `spec.md` §Documentation contracts to the end of
       `## Bug fixes` under `# surveycore (development version)` in
       `NEWS.md`, verbatim.
    7. Add the section and the Quick Reference row in `spec.md`
       §Documentation contracts to `.claude/rules/testing-surveycore.md`:
       the section goes after "The both-modes rule" and before "The oracle
       rule".
    8. Verify: full suite passes; `R CMD check` passes.

    The test edits in tasks 1 to 3 cannot fail first: the blocks run on
    designs that never reach the SRS branch, so they pass with or without
    the arm.
  - **Acceptance criteria**
    1. The two `test-glm.R` blocks of task 1, the six
       `test-nonprob-bootstrap-variance.R` blocks of task 2, and `as_survey_nonprob()
       does not emit nonprob_srs_fallback at construction` pass and each arm
       before the first counted call; the construction block names
       `surveycore_warning_nonprob_srs_fallback` in its `expect_no_warning()`.
    2. Sweep: in the whole test suite, every block that asserts
       `surveycore_warning_nonprob_srs_fallback` or its absence arms before
       its first counted call, except the two exempt blocks of task 4. The
       implementation notes list each block the sweep armed, or say "none
       found".
    3. Row NB-2 in `plans/error-messages.md`: the function column lists
       exactly `get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`,
       `get_ratios()`, `get_quantiles()`, `get_variance()`,
       `get_covariance()`, `get_diffs()`, `get_t_test()`, `get_pairwise()`,
       `get_effective_n()` (`method = "deff"`), `get_anova()`, `anova()` on a
       `survey_glm_fit`, `update()` on a `survey_glm_fit` and `survey_glm()`.
    4. Row NB-2, other columns: the condition says the warning is raised once
       per R session; the class column is unchanged; the template keeps the
       two old bullets unchanged and adds `"i" = "This warning is displayed
       once per session."`. The CN-3 note is unchanged.
    5. `NEWS.md`: the last bullet of `## Bug fixes` under the development
       version heading names `surveycore_warning_nonprob_srs_fallback` and
       `survey_nonprob`, says "once per R session", says one call used to
       raise it once per cell and once per inner call, says later calls raise
       nothing also on a different design, says `print()` still shows the
       variance method, mentions the new line, gives
       `suppressWarnings(classes = "surveycore_warning_nonprob_srs_fallback")`
       and says a silenced copy counts as the session's copy, and ends with
       `(#388)`.
    6. `.claude/rules/testing-surveycore.md`: the section "The SRS-fallback
       warning is once per session" sits between "The both-modes rule" and
       "The oracle rule"; it names `tests/testthat/setup-nonprob-srs.R` and
       `local_nonprob_srs_armed()`, says the quiet state holds under a test
       runner and not for a block run on its own, and says count-0 blocks arm
       too; the Quick Reference table has the new row.
    7. `devtools::test()`: 0 failures, and the warning total equals the base
       warning figure. Check clean. The PR's own R files pass `air format
       --check`.
  - **Files touched** — `tests/testthat/test-glm.R`;
    `tests/testthat/test-nonprob-bootstrap-variance.R`;
    `plans/error-messages.md`; `NEWS.md`;
    `.claude/rules/testing-surveycore.md`; plus any test file task 4 finds,
    listed in the implementation notes
  - **Pipeline tier**: recommended

- [ ] PR 5: `docs/nonprob-warn-once-baseline` — measure the test warning
  baseline and rewrite the `CLAUDE.md` paragraph
  - **Budget** — 2 test-spec rows | 7 criteria
  - **Test-spec rows** — §7 rows 7.3, 7.4
  - **Depends on** — PR 4 merged. This PR is last: the baseline needs every
    test change in.
  - **Tasks**
    1. Read the arc base SHA from PR 1's description.
    2. Measure in two runs on the same machine, with `Rscript -e
       'devtools::test()'` (on Windows without the two locale variables):
       - Run 1 on the arc base commit (use a separate worktree).
       - Run 2 on this branch.
       - In each run, count warnings by source: glm "contrasts dropped",
         `surveycore_warning_nonprob_srs_fallback`, AAPOR small-cell, and all
         others.
    3. Check the counts:
       - The glm, small-cell and "others" figures are equal between the runs.
         If one differs, check whether `develop` gained commits from outside
         this arc between the arc base and this PR's base. If it did, run
         run 1 again on this PR's base commit and compare those three figures
         there. If a figure still differs, stop and raise a HOLD.
       - The SRS-fallback count in run 2 is 0. If it is not, stop, raise a
         HOLD, and name the blocks that raise it.
       - The run-2 total equals the sum of its four figures. If run 1 shows
         120, 84 and 61 for the three other sources, the run-2 total is 265.
       - If run 1 differs from 120, 84 or 61, write the difference in the PR
         description. It predates this change.
    4. Rewrite the baseline paragraph under "CI / Package Development" in
       `CLAUDE.md` per `spec.md` §Documentation contracts step 6: run 2's
       figures and total, run 2's date and commit, its operating system and
       R version, the measured SRS-fallback count in place of "104 the
       `survey_nonprob` SRS-approximation warning", and the spec's added
       sentence that names #388, `tests/testthat/setup-nonprob-srs.R` and
       `local_nonprob_srs_armed()`. Keep the sentence structure.
    5. Write both runs' four figures, both SHAs, and run 1's commit SHA in
       the PR description.
    6. Verify: `R CMD check` passes.

    No test changes in this PR.
  - **Acceptance criteria**
    1. The PR description names the run-1 SHA, and it equals the arc base SHA
       in PR 1's description (or, under task 3's re-run rule, also names the
       re-run SHA and the out-of-arc commits that caused it).
    2. The glm "contrasts dropped", AAPOR small-cell and "others" figures are
       equal between run 1 and run 2.
    3. The `surveycore_warning_nonprob_srs_fallback` count in run 2 is 0.
    4. The run-2 total equals the sum of its four figures, and is 265 when
       run 1 shows 120, 84 and 61.
    5. Any run-1 difference from 120, 84 or 61 is in the PR description.
    6. The `CLAUDE.md` baseline paragraph states run 2's four figures and
       their sum, run 2's date, commit, operating system and R version, and
       names #388, `tests/testthat/setup-nonprob-srs.R` and
       `local_nonprob_srs_armed()`.
    7. Check clean.
  - **Files touched** — `CLAUDE.md`
  - **Pipeline tier**: optional

## Edge cases with no new block

The single-level-group and zero-weight edge cases in `spec.md` have no new
block in this arc, by test-spec choice.

## Row coverage check

Every row in `test-spec.md` goes to exactly one PR.

| Test-spec section | Rows | PR |
|---|---|---|
| §Invariants | the one bullet | 3 |
| §1 | 1.1–1.9 | 3 |
| §2 | 2.1–2.11 | 3 |
| §3 | 3.1–3.11 | 3 |
| §4 | 4.1–4.4 | 3 |
| §5 | 5.2, 5.4 | 2 |
| §5 | 5.1, 5.3, 5.5, 5.6 | 3 |
| §6 | 6.1–6.6, 6.8–6.11 | 2 |
| §6 | 6.7, 6.12–6.14, 6.17–6.23 | 1 |
| §6 | 6.15, 6.16, 6.24, 6.25 | 4 |
| §7 | 7.1, 7.2, 7.5 | 4 |
| §7 | 7.3, 7.4 | 5 |
| §Edge cases | E1, E2, E3, E4, E5, E6 | 3 |

Total: 78 rows (11 + 12 + 46 + 7 + 2).

## Shared files across PRs

All five PRs ship in sequence, so no two run at the same time. These files
are touched by more than one PR, in the order shown:

| File | PRs |
|---|---|
| `R/utils.R` | 1, then 2 |
| `tests/testthat/test-analysis-cell-equivalence.R` | 1, then 2 |
| `tests/testthat/test-glm.R` | 1, then 4 |
| `tests/testthat/test-nonprob-bootstrap-variance.R` | 1, then 4 |
