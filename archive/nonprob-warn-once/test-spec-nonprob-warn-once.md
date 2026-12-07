# Test-spec — nonprob-warn-once

**Issue**: #388
**Version**: 0.3 (once per R session; 0.1 was once per call; 0.3 applies spec-review pass 2)

## What is under test

`surveycore_warning_nonprob_srs_fallback` is raised once per R session. The
first call that uses the SRS approximation on a `survey_nonprob` design built
with no replicate weights raises it. Every later call in the same session
raises nothing, on that design or on any other design. A call that does not
use the approximation does not use up the session's copy. On every other
design the warning never appears. The text gains one bullet; nothing else in
it changes. No estimate changes.

The sixteen in-scope functions (closed list):

`get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`,
`get_quantiles()`, `get_variance()`, `get_covariance()`, `get_diffs()`,
`get_t_test()`, `get_pairwise()`, `get_effective_n()`, `get_anova()`,
`anova()` on a `survey_glm_fit`, `update()` on a `survey_glm_fit`,
`survey_glm()`.

## Session state in tests

Two pieces of test infrastructure control the session state. Both are part
of this change. Check that both exist and behave as stated:

- `tests/testthat/setup-nonprob-srs.R` marks the warning as already raised
  at the start of every test run and restores the earlier state when the run
  ends. So, under a test runner (`devtools::test()`,
  `testthat::test_local()`, `testthat::test_file()`, `R CMD check`), a block
  that does nothing sees no copy. A block run on its own, interactively or
  after `devtools::load_all()`, does not source setup files.
- `local_nonprob_srs_armed()`, defined in
  `tests/testthat/helper-nonprob-srs.R`, re-arms the warning: the next call
  that uses the approximation raises it. When the calling frame exits (the
  end of the `test_that()` block, or of the helper function that called it)
  the state goes back to what it was before the call.

**Rule A.** Every block that asserts the warning (count 1) or asserts that a
call does not raise it (count 0) calls `local_nonprob_srs_armed()` before
its first counted call. A block may build designs and data before it arms;
building a design never touches the session state. A helper function that
loops over counted calls calls it immediately before each call.

**Rule B.** Inside an armed block, the first call that uses the
approximation uses up the copy. A row that needs a second fresh copy calls
`local_nonprob_srs_armed()` again, at the point the row says.

## Reference oracle

None numerical. The oracle is the warning count and the warning text. The
expected count is a literal in every row: 1 or 0.

The expected text, verbatim as the snapshot renders it:

```
Condition
  Warning:
  ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
  i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
  i This warning is displayed once per session.
```

## How to count warnings

Use `expect_warning_count(expr, class, n)`, defined in
`tests/testthat/helper-cell-golden.R` and loaded for every test file. It
passes only when `expr` raises exactly `n` warnings, one of each class in
`class` (recycled to length `n`), and no other warning of any class. It does
not check order. It returns the value of `expr`.

- A count-1 row: `r <- expect_warning_count(<call>,
  "surveycore_warning_nonprob_srs_fallback", 1L)`.
- A count-1 row that also raises another class: put both classes in the
  vector and set `n` to 2. The rows below give the vector.
- A count-0 row: `expect_no_warning(<call>, class =
  "surveycore_warning_nonprob_srs_fallback")`.

Do not count with `withCallingHandlers()`, `tryCatch()` or
`suppressWarnings()` (`.claude/rules/testing-standards.md` §Assertions).

If a row raises a warning of a class the row does not name, the row fails.
Do not suppress it. Add the class to the vector, raise `n` to match, and
record the class and the call in the audit as a finding. A count-0 row that
raises another warning asserts it with `expect_warning(class = )`, so the
suite's warning baseline gains nothing.

Order is tested only by the snapshot rows 5.5 and 5.6.

## Datasets

All rows use `make_survey_data()` from `tests/testthat/helper-test-data.R`.
Build these once at the top of the new file:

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

`grp` has 3 levels (`A`, `B`, `C`). `f2` has 2 levels. Every call that takes
`min_cell_n` passes `min_cell_n = 0L`, unless the row gives another value, so
no small-cell warning fires.

Building the designs raises no warning; construction never touches the
session state.

## Per-function test plan

New tests go in `tests/testthat/test-nonprob-warn-once.R`. Each row is one
`test_that()` block unless the row says otherwise. Every block in sections 1
to 5 and the edge-case section follows Rule A.

### Invariants

- `test_invariants()` once for each constructor this file uses, in the first
  block that builds with it: `as_survey_nonprob()` (on `d_np`), `as_survey()`
  (on `d_tay`), `as_survey_replicate()` (on `d_rep`), `as_survey_twophase()`
  (on `d_tph`). Not in later blocks.

### Section 1 — one copy on a multi-cell call

Each row arms, then asserts count 1 on `d_np`. The "copies before #388"
column is the measured count on `develop` at `6316319` (R 4.6.1, Windows); it
shows the row can fail.

| Row | Call | Copies before #388 |
|---|---|---|
| 1.1 | `get_means(d_np, y1, group = grp, min_cell_n = 0L)` | 3 |
| 1.2 | `get_totals(d_np, y1, group = grp, min_cell_n = 0L)` | 3 |
| 1.3 | `get_freqs(d_np, f2, group = grp, min_cell_n = 0L)` | 6 |
| 1.4 | `get_corr(d_np, c(y1, y2, y3), min_cell_n = 0L)` | 3 |
| 1.5 | `get_ratios(d_np, y3, y1, group = grp, min_cell_n = 0L)` | 9 |
| 1.6 | `get_quantiles(d_np, y1, group = grp, min_cell_n = 0L)` | 9 |
| 1.7 | `get_variance(d_np, c(y1, y2), group = grp, min_cell_n = 0L)` | 6 |
| 1.8 | `get_covariance(d_np, c(y1, y2, y3), min_cell_n = 0L)` | 3 |
| 1.9 | `survey_glm(d_np, y1 ~ y2 + grp)` | 1 |

### Section 2 — one copy on a nested call

Each row arms, then asserts on `d_np`.

Rows 2.5, 2.6, 2.7 and 2.10 need a fit. Build it in the block, after the
first arm, with `fit <- expect_warning_count(survey_glm(d_np, y1 ~ y2 + grp),
"surveycore_warning_nonprob_srs_fallback", 1L)`. That call raises only this
warning. The fit uses up the copy, so call `local_nonprob_srs_armed()` again
(Rule B) and then count the row's call alone.

`get_anova()` and `anova()` on a `survey_nonprob` design also raise
`surveycore_warning_nonprob_inference`, once per call, whether or not the
session copy is left. The class vector column gives the full set.

| Row | Call | Class vector, `n` | Copies of the fallback before #388 |
|---|---|---|---|
| 2.1 | `get_diffs(d_np, y1, treats = grp, min_cell_n = 0L)` | fallback; 1 | 1 |
| 2.2 | `get_t_test(d_np, y1, by = f2, group = grp, min_cell_n = 0L)` | fallback; 1 | 3 |
| 2.3 | `get_pairwise(d_np, y1, by = grp, min_cell_n = 0L)` | fallback; 1 | 3 |
| 2.4 | `get_effective_n(d_np, y1, group = grp, method = "deff", min_cell_n = 0L)` | fallback; 1 | 3 |
| 2.5 | `get_anova(fit)` (LRT, 2 terms) | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | 3 |
| 2.6 | `get_anova(fit, method = "Wald")` (2 terms) | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | 1 |
| 2.7 | `anova(fit)` | `c("surveycore_warning_nonprob_inference", "surveycore_warning_nonprob_srs_fallback")`; 2 | 3 |
| 2.8 | `get_anova(d_np, y1 ~ y2 + grp)` (no fit needed) | `c("surveycore_warning_nonprob_srs_fallback", "surveycore_warning_nonprob_inference")`; 2 | 4 |
| 2.9 | `get_means(as_survey_collection(a = d_np, b = d_np), y1, min_cell_n = 0L)` | fallback; 1 | 2 |
| 2.10 | `update(fit, . ~ . - grp)` | fallback; 1 | 1 |
| 2.11 | `get_means(as_survey_collection(a = d_np_rep, b = d_np), y1, min_cell_n = 0L)` (one member with replicate weights) | fallback; 1 | 1 |

"fallback" is `"surveycore_warning_nonprob_srs_fallback"`.

### Section 3 — the session rule

| Row | Scenario | Assertion |
|---|---|---|
| 3.1 | Arm. Run `get_means(d_np, y1, group = grp, min_cell_n = 0L)` twice | The first call has count 1. The second has count 0. The first `expect_warning_count()` muffles its copy, so this row also proves that a muffled copy uses up the session's copy |
| 3.2 | Arm. Run `get_means(d_np, y1, min_cell_n = 0L)`. Then build `d_np_b <- as_survey_nonprob(make_survey_data(seed = 7L), weights = wt)` and run `get_means(d_np_b, y1, min_cell_n = 0L)` | The first call has count 1. The call on the second design has count 0 |
| 3.3 | A call that stops after the warning. Build `df_z <- df; df_z$zero <- 0` and `d_z <- as_survey_nonprob(df_z, weights = wt)`. Arm. Run `expect_warning(expect_error(get_ratios(d_z, y1, zero, min_cell_n = 0L), class = "surveycore_error_ratio_zero_denominator"), class = "surveycore_warning_nonprob_srs_fallback")`. Then run `get_means(d_z, y1, min_cell_n = 0L)` | The warning is raised before the error, and both are asserted. The order is measured: on `develop` at `6316319` (R 4.6.1, Windows) this call raises one copy of the fallback, then stops with the zero-denominator error. The second call has count 0: the stopped call kept the copy used |
| 3.4 | A call that stops before any variance. Arm. Run `expect_no_warning(expect_error(get_means(d_np, f2, min_cell_n = 0L), class = "surveycore_error_non_numeric_variable"), class = "surveycore_warning_nonprob_srs_fallback")`. Then run `get_means(d_np, y1, min_cell_n = 0L)` | The first call raises the error and no copy. The second call has count 1 |
| 3.5 | A call on another design. Arm. Run `get_means(d_tay, y1, min_cell_n = 0L)`, then `get_means(d_np, y1, min_cell_n = 0L)` | The first call has count 0. The second has count 1 |
| 3.6 | A call that computes no variance. Arm. Run `get_effective_n(d_np, y1, group = grp, method = "kish", min_cell_n = 0L)`, then `get_means(d_np, y1, min_cell_n = 0L)` | The first call has count 0. The second has count 1 |
| 3.7 | A call that aborts before any variance. Build two ordered columns and a design from them, as the existing block `get_corr() polychoric raises PC-7 for survey_nonprob without repweights` (`tests/testthat/test-analysis-corr.R` lines 1645–1655) does: `df_o <- df; df_o$ord1 <- factor(cut(df_o$y1, breaks = 5, labels = FALSE, include.lowest = TRUE), ordered = TRUE); df_o$ord2 <- factor(cut(df_o$y2, breaks = 5, labels = FALSE, include.lowest = TRUE), ordered = TRUE); d_o <- as_survey_nonprob(df_o, weights = wt)`. Arm. Run `expect_no_warning(expect_error(get_corr(d_o, x = c(ord1, ord2), method = "polychoric"), class = "surveycore_error_polychoric_design_unsupported"), class = "surveycore_warning_nonprob_srs_fallback")`. Then run `get_means(d_o, y1, min_cell_n = 0L)` | No copy from the first call. The second has count 1 |
| 3.8 | A one-term Wald ANOVA refits nothing. Arm. Build `fit1 <- expect_warning_count(survey_glm(d_np, y1 ~ y2), "surveycore_warning_nonprob_srs_fallback", 1L)`. Arm again. Run `get_anova(fit1, method = "Wald")`, then `get_means(d_np, y1, min_cell_n = 0L)` | The ANOVA call raises exactly `"surveycore_warning_nonprob_inference"`, `n` = 1, and no copy of the fallback. The `get_means()` call has count 1 |
| 3.9 | No arm in this block. Run `get_means(d_np, y1, min_cell_n = 0L)` | Count 0. The setup file and the restore at the end of every earlier armed block leave the warning marked as raised |
| 3.10 | The helper restores the "raised" state when its frame exits. Define `arm_and_leave <- function() { local_nonprob_srs_armed(); invisible(NULL) }` inside the block. Call `arm_and_leave()`. Then run `get_means(d_np, y1, min_cell_n = 0L)` | Count 0 |
| 3.11 | The helper restores an earlier armed state too. Arm the block. Define `arm_and_leave` as in row 3.10 and call it. Then run `get_means(d_np, y1, min_cell_n = 0L)` | Count 1. The inner frame found the warning armed and left it armed. A helper that always restored "raised" would give 0 here |

Rows 3.9 and 3.10 are the only blocks in the file that do not follow
Rule A. Each carries a comment that says why.

Provenance of row 3.7: that the polychoric call aborts with
`surveycore_error_polychoric_design_unsupported` on a plain `survey_nonprob`
design is proved by the existing block it copies, which passes on `develop`.
That the abort comes before any variance, so no copy is raised, was read from
the code, not measured. If row 3.7 sees a copy, report it as a finding.

### Section 4 — no copy on other designs

One block per design. Each block arms once at the top, runs every call
below on the named design, and asserts count 0 on each with
`expect_no_warning(class = "surveycore_warning_nonprob_srs_fallback")`. No
call in this section uses up the copy, so one arm covers the block.

| Row | Design |
|---|---|
| 4.1 | `d_np_rep` (nonprob with replicate weights) |
| 4.2 | `d_tay` |
| 4.3 | `d_rep` |
| 4.4 | `d_tph` |

Calls, with `d` replaced by the design:

- `get_means(d, y1, group = grp, min_cell_n = 0L)`
- `get_totals(d, y1, group = grp, min_cell_n = 0L)`
- `get_freqs(d, f2, group = grp, min_cell_n = 0L)`
- `get_corr(d, c(y1, y2, y3), min_cell_n = 0L)`
- `get_ratios(d, y3, y1, group = grp, min_cell_n = 0L)`
- `get_quantiles(d, y1, group = grp, min_cell_n = 0L)`
- `get_variance(d, c(y1, y2), group = grp, min_cell_n = 0L)`
- `get_covariance(d, c(y1, y2, y3), min_cell_n = 0L)`
- `survey_glm(d, y1 ~ y2 + grp)`
- `get_diffs(d, y1, treats = grp, min_cell_n = 0L)`
- `get_t_test(d, y1, by = f2, group = grp, min_cell_n = 0L)`
- `get_pairwise(d, y1, by = grp, min_cell_n = 0L)`
- `get_effective_n(d, y1, group = grp, method = "deff", min_cell_n = 0L)`
- `get_anova(d, y1 ~ y2 + grp)`

On `d_np_rep` (row 4.1), `get_anova()` also raises
`surveycore_warning_nonprob_inference`: wrap that call in
`expect_warning(class = "surveycore_warning_nonprob_inference")` inside the
`expect_no_warning()`. On the other three designs it raises no inference
warning.

If any other call raises another warning on one of these designs, assert it
with `expect_warning(class = )` and record it. If a call errors on one
design, record the error class and drop that call from that block only.

### Section 5 — text, order and estimates

| Row | Scenario | Assertion |
|---|---|---|
| 5.1 | Arm. `expect_snapshot(r <- get_means(d_np, y1, group = grp, min_cell_n = 0L))` | The snapshot shows exactly one `Warning:` block, and its text matches the oracle text above character for character, three bullet lines |
| 5.2 | The existing snapshot `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text` | Passes. `tests/testthat/_snaps/glm.md` differs from `develop` by exactly one added line, `  i This warning is displayed once per session.`, in that snapshot and nowhere else |
| 5.3 | The existing snapshot `as_svydesign() reports the plain-shape nonprob conversion` | Passes with `tests/testthat/_snaps/conversion.md` byte-identical to `develop`. That warning is a different class and gains no line |
| 5.4 | Every block in `tests/testthat/test-analysis-cell-equivalence.R` | Passes. The golden results file `tests/testthat/fixtures/analysis-cell-golden.rds` is byte-identical to `develop` |
| 5.5 | Order with the small-cell warning. Arm. `expect_snapshot(r <- get_means(d_np, y1, group = grp, min_cell_n = 10000L))` | Two `Warning:` blocks: first the fallback text, then the small-cell warning |
| 5.6 | Order with the inference warning. Arm, build `fit` as in section 2, arm again. `expect_snapshot(r <- get_anova(fit))` | Two `Warning:` blocks: first the inference warning ("Variance for nonprob designs is model-based; ..."), then the fallback text |

Accept every new or changed snapshot with `testthat::snapshot_review()`, not
`snapshot_accept()`. Row 5.4 is the estimate-unchanged guard. The golden
results compare at `tolerance = 1e-12`, the file's own setting.

### Section 6 — existing tests that change

Each of these existing blocks or test helpers must now follow Rule A. Blocks
that pinned more than one copy now pin one. Check every row in the diff.
Nothing else in these blocks changes. All files are under `tests/testthat/`.

| Row | File | Block or helper | After |
|---|---|---|---|
| 6.1 | `helper-cell-golden.R` | `cell_golden_noisy[["freqs/np_srs"]]` | exactly one element, `"surveycore_warning_nonprob_srs_fallback"` (was 2). Rows 6.2 to 6.5 likewise hold one element each, not 2 or 3 |
| 6.2 | same | `cell_golden_noisy[["means/np_srs"]]` | 1 (was 3) |
| 6.3 | same | `cell_golden_noisy[["means/np_srs_dom"]]` | 1 (was 3) |
| 6.4 | same | `cell_golden_noisy[["totals/np_srs"]]` | 1 (was 3) |
| 6.5 | same | `cell_golden_noisy[["ratios/np_srs"]]` | 1 (was 3) |
| 6.6 | same | the comment above `cell_golden_noisy` | one added sentence: after #388 the five `np_srs` entries above record one copy, not the fixture's per-cell count |
| 6.7 | `test-analysis-cell-equivalence.R` | `expect_quiet_golden()` and `expect_noisy_golden()` | arm immediately before each scenario call in the loop. `variance/np_srs` and `covariance/np_srs` still hold 1 and now pass only because of the arm |
| 6.8 | same | `every golden scenario is asserted by at least one block` | keeps the comparison for every other id. For the five ids in rows 6.1 to 6.5 it asserts that the fixture records 2, 3, 3, 3 and 3 copies and that `cell_golden_noisy` holds 1. Keeps the set-equality checks on the names |
| 6.9 | same | `expect_na_marker_matches()` and the block `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` | the helper arms immediately before each of its two counted calls; the block passes `list(means = rep("surveycore_warning_nonprob_srs_fallback", 1L))` (was `3L`), and its comment says one fallback warning per session, re-armed before each call |
| 6.10 | `test-analysis-methods-coef-vcov.R` | `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals` | arm; one `expect_warning(class = "surveycore_warning_nonprob_srs_fallback")` in place of the two nested ones; comment says the warning fires once per session |
| 6.11 | `test-analysis-totals.R` | `get_totals() factor level totals sum to the population size on every design class` | arm; one `expect_warning(class = "surveycore_warning_nonprob_srs_fallback")` in place of the two nested ones; comment says the warning fires once per session |
| 6.12 | `test-glm.R` | `survey_glm() nonprob NULL repweights: emits surveycore_warning_nonprob_srs_fallback` | arm |
| 6.13 | same | `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text` | arm (row 5.2 checks the snapshot) |
| 6.14 | same | `survey_glm() nonprob NULL repweights: warning emitted exactly once` | arm; counts with `expect_warning_count(survey_glm(fx$nonprob_no_rep, y1 ~ y2), "surveycore_warning_nonprob_srs_fallback", 1L)` in place of `withCallingHandlers()` |
| 6.15 | same | `survey_glm() nonprob with repweights: no surveycore_warning_nonprob_srs_fallback emitted` | arm |
| 6.16 | same | `get_means() on survey_nonprob with repweights: finite mean and se, no SRS fallback warning` | arm |
| 6.17 | `test-conversion.R` | `as_svydesign() reproduces a plain nonprob's mean and SE [numerical]` | arm |
| 6.18 | same | `default confint() on a converted plain nonprob matches [numerical]` | arm |
| 6.19 | same | `as_svydesign() converts a nonprob design carrying a zero weight [numerical]` | arm |
| 6.20 | same | `as_svydesign() converts a filtered plain-shaped nonprob to the domain [numerical]` | arm |
| 6.21 | same | `the rebuilt design no longer warns about the SRS approximation` | arm |
| 6.22 | `test-nonprob-bootstrap-variance.R` | `get_means() on no-repweights survey_nonprob emits nonprob_srs_fallback` | arm |
| 6.23 | same | `SRS fallback warning still fires for JK1 nonprob without replicates` | arm |
| 6.24 | same | the five blocks titled `get_means()`, `get_freqs()`, `get_totals()`, `get_corr()` and `get_covariance()` `on repweight-equipped survey_nonprob emits no srs_fallback`, and `get_means() with domain filter emits no srs_fallback when repweights present` | arm each |
| 6.25 | same | `as_survey_nonprob() does not emit nonprob_srs_fallback at construction` (line 56 on `develop`) | arm before the constructor call; change its untyped `expect_no_warning(as_survey_nonprob(df, weights = wt))` to `expect_no_warning(as_survey_nonprob(df, weights = wt), class = "surveycore_warning_nonprob_srs_fallback")` |

After row 6.8, the five scenarios still run against the golden results, so
the estimates stay pinned.

Completeness check: in the PR branch, every `test_that()` block that
asserts `surveycore_warning_nonprob_srs_fallback` or its absence calls
`local_nonprob_srs_armed()` before its first counted call, except rows 3.9
and 3.10. A block whose title merely mentions an SRS fallback of another
kind (for example `test-methods-compat.R` line 445, about
`surveycore_warning_srs_no_weights`) is not in scope. Any block outside this table that the builder armed is listed in
the implementation notes; confirm each one expected this warning.

### Section 7 — documentation

| Row | File | Assertion |
|---|---|---|
| 7.1 | `plans/error-messages.md` | Row NB-2's function column lists exactly these sixteen entries, and no others: `get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`, `get_quantiles()`, `get_variance()`, `get_covariance()`, `get_diffs()`, `get_t_test()`, `get_pairwise()`, `get_effective_n()` (`method = "deff"`), `get_anova()`, `anova()` on a `survey_glm_fit`, `update()` on a `survey_glm_fit`, `survey_glm()`. Its condition column says the warning is raised once per R session. Its class column is unchanged. Its message template has the two old bullets unchanged and a third, `"i" = "This warning is displayed once per session."` |
| 7.2 | `NEWS.md` | Under `# surveycore (development version)`, `## Bug fixes` holds one new bullet that names `surveycore_warning_nonprob_srs_fallback` and `survey_nonprob`; says "once per R session"; says the old behaviour was many copies per call, once per cell in most functions and once per inner call; says later calls raise nothing, also on a different design; says `print()` still shows the variance method; mentions the new line in the warning; gives `suppressWarnings(classes = "surveycore_warning_nonprob_srs_fallback")` and says a silenced copy counts as the session's copy; ends with `(#388)` |
| 7.3 | `CLAUDE.md` | Run the full suite with the command the baseline paragraph names (on Windows, without the two locale variables), on `develop` at the base commit and on the PR branch, on the same machine. Count warnings by source. Expected: the glm "contrasts dropped", AAPOR small-cell and "others" figures are equal between the two runs; the count of `surveycore_warning_nonprob_srs_fallback` on the PR branch is 0; the PR-branch total equals the sum of its four figures (265 if the base commit matches 120, 84 and 61). The paragraph states the PR-branch figures, the date and commit of the PR-branch run, its operating system and R version, and names #388 and `local_nonprob_srs_armed()` |
| 7.4 | `CLAUDE.md` | If the base-commit run differs from 120, 84 or 61, report the difference as a finding. It predates this change |
| 7.5 | `.claude/rules/testing-surveycore.md` | Holds a section titled "The SRS-fallback warning is once per session" between "The both-modes rule" and "The oracle rule", which names the setup file and `local_nonprob_srs_armed()`, says the quiet state holds when the suite runs through a test runner and not for a block run on its own, and says count-0 blocks arm too. The Quick Reference table has one new row for it |

### Edge cases

Each row arms first.

| Row | Case | Call | Expected |
|---|---|---|---|
| E1 | One cell | `get_means(d_np, y1, min_cell_n = 0L)` | fallback; 1 |
| E2 | Domain-filtered design | `d_dom <- .testhelper_mark_domain(d_np, survey_data(d_np)$y2 > 0)`, then `get_means(d_dom, y1, group = grp, min_cell_n = 0L)` | fallback; 1 |
| E3 | Empty domain | `d_empty <- .testhelper_mark_domain(d_np, rep(FALSE, nrow(df)))`, then `get_means(d_empty, y1, min_cell_n = 0L)` | fallback; 1 |
| E4 | All-`NA` outcome | `df_na <- df; df_na$y_na <- NA_real_; d_na <- as_survey_nonprob(df_na, weights = wt)`, then `get_means(d_na, y_na, min_cell_n = 0L)` | fallback; 1 |
| E5 | `min_cell_n` above every cell | `get_means(d_np, y1, group = grp, min_cell_n = 10000L)` | `c("surveycore_warning_nonprob_srs_fallback", "surveycore_warning_small_cell")`; 2 |
| E6 | `quiet = TRUE` | `survey_glm(d_np, y1 ~ y2, quiet = TRUE)` | fallback; 1 |

`.testhelper_mark_domain()` is a test helper defined in
`tests/testthat/helper-test-data.R`.

### Not tested, with the reason

- Re-loading the package with `devtools::load_all()` clears the state. A
  test cannot re-load the package it runs under.
- A later call pays no message-formatting cost. Timing tests are not
  reliable; the behaviour of rows 3.1 and 3.2 is the observable part.
- `options(warn = 2)` on the first call. Row 3.3 already proves that a call
  stopped after the copy keeps it used, which is the same state.
- Worker processes each having their own state.

## Tolerances

- Point estimates: 1e-10
- SE / variance: 1e-8
- CI bounds: 1e-6
- Deviations (with justification): this test-spec asserts warning counts
  and text, not numbers. The only numeric comparison is row 5.4, which runs
  the existing golden comparison at its own `tolerance = 1e-12`, tighter
  than the defaults.

## Profile gates

- [ ] devtools::document() clean
- [ ] devtools::test() all pass
- [ ] devtools::run_examples() all pass
- [ ] R CMD check --as-cran (0 err, 0 warn, notes reviewed)
- [ ] pkgdown::build_site() clean
- [ ] covr::package_coverage() ≥ 95% (target 98%)
- [ ] CRAN cookbook scan clean (see r-package-profile.md)

## Errata

**E-1 — Rows 7.3 and 7.4: "the base commit" is the arc base commit
(2026-12-04, plan-review pass 1 finding R-7).** The rows above are not
rewritten. Read them with these corrections:

- In rows 7.3 and 7.4, the first run is on the arc base commit: the
  `develop` commit the first PR of this change branches from. That PR records
  the SHA in its description. The second run is on the branch of the last
  PR, after every test change is in.
- If a glm, small-cell or "others" figure differs between the runs, and
  `develop` gained commits from outside this change between the arc base and
  the last PR's base, the first run is repeated at the last PR's base before
  the difference counts as a failure.
- The expected figures do not change: equal glm, small-cell and "others"
  figures; 0 copies of `surveycore_warning_nonprob_srs_fallback` on the
  branch; a total equal to the sum of the four figures, 265 when the first
  run shows 120, 84 and 61.

**E-2 — Rows 6.10 and 6.11 pin one copy with `expect_warning_count()`
(2026-12-04, plan-review pass 1 finding R-5).** Each row says "one
`expect_warning(class = "surveycore_warning_nonprob_srs_fallback")` in place
of the two nested ones". A single `expect_warning()` passes when the call
raises two copies, so it cannot show the change. Read both rows as: one
`expect_warning_count(<call>, "surveycore_warning_nonprob_srs_fallback", 1L)`
in place of the two nested `expect_warning()` calls. Everything else in the
two rows holds.
