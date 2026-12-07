# Spec — nonprob-warn-once

**Status**: SPEC_READY (2026-12-04), spec-review passes 1 and 2 resolved; errata E-1 and E-3
**Version**: 0.3 (0.1 was the per-call draft; 0.2 applies decision U2, once per session; 0.3 applies spec-review pass 2)
**Target version**: 1.2.1.9000
**PR range**: PR 1 (one PR; the implementation plan confirms)
**Issue**: #388

This document is the builder's source of truth for this change.

## Scope

### In

`surveycore_warning_nonprob_srs_fallback` is raised once per R session. The
first time any call reaches the SRS-approximation branch of a design-class
dispatcher on a `survey_nonprob` design with no replicate weights, the
warning is raised. Every later call in the same session raises nothing, on
the same design or on any other design. Today the seven raising sites raise
one copy each time they run, which is once per cell in most functions.

- A package-level session flag records that the warning was raised. One
  shared internal helper checks the flag, sets it and raises the warning.
  The seven inline `cli::cli_warn()` blocks are replaced by calls to it.
- An internal reset function sets the flag. Tests use it through one test
  helper.
- The warning text gains one bullet that says it is shown once per session.
- The test suite starts each run with the flag set, so no test sees the
  warning unless it asks for it. Every test that asserts the warning, or
  asserts its absence, re-arms the flag first.
- `plans/error-messages.md` row NB-2 names every raising function and the new
  text.
- `NEWS.md` records the change.
- `.claude/rules/testing-surveycore.md` records the re-arm rule for test
  authors.
- The test warning baseline in `CLAUDE.md` is measured again and updated.

### Out

- A warning at construction. Rejected in closed issue #391 (decision U1); do
  not reopen.
- `surveycore_warning_nonprob_srs_conversion` (row CN-3), raised by
  `as_svydesign()` and `as_tbl_svy()`. It is a different class, it does not
  read or set the session flag, and its text does not change.
- `surveycore_warning_nonprob_inference`, raised by `get_anova()` and
  `anova()`. It does not read or set the session flag and stays once per
  call.
- Which calls reach the SRS approximation. No call gains or loses the
  approximation, and no estimate, standard error or interval changes.
- Other warnings that fire once per cell, such as
  `surveycore_warning_domain_replicates_na` and
  `surveycore_warning_small_cell`.
- An exported function to reset the flag. Users who want the warning again
  restart R.
- Roxygen text. No help page states a warning count today.
- New fields on the condition object.

## Architecture

### Where the warning is raised today

Seven sites, one per file, each in the `survey_nonprob` branch of a
design-class dispatcher where `design@variables$repweights` is `NULL`:

| File | Dispatcher | Runs once per |
|---|---|---|
| `R/analysis-means-helpers.R` | `.mean_cell()` | cell; `get_quantiles()` also calls it once per probability per cell |
| `R/analysis-totals-helpers.R` | `.total_cell()` | cell; `get_ratios()` calls it three times per cell |
| `R/analysis-freqs-helpers.R` | `.freq_cell()` | level per group combination |
| `R/analysis-variance-helpers.R` | `.variance_cell()` | variable per group combination |
| `R/analysis-covariance-helpers.R` | `.covariance_pair_result()` | variable pair per group combination |
| `R/analysis-corr-helpers.R` | `.corr_vcov_pair()` | variable pair per group combination (Pearson) |
| `R/glm.R` | `.glm_vcov_dispatch()` | `survey_glm()` call |

Exported routes that reach a site through another exported function:
`get_diffs()`, `get_t_test()`, `get_pairwise()`,
`get_effective_n(method = "deff")`, `get_anova()`, `anova()` on a
`survey_glm_fit`, `update()` on a `survey_glm_fit` (it re-evaluates the
stored `survey_glm()` call), and every collection-aware `get_*()` on a
`survey_collection`. Under the session rule the nesting no longer matters:
the first site reached sets the flag, and every later site returns.

### Files touched

Source:

- `R/utils.R` — add the session environment `.surveycore_session`, the
  helper `.warn_nonprob_srs_fallback()` and the reset function
  `.reset_nonprob_srs_fallback()`.
- `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`,
  `R/analysis-freqs-helpers.R`, `R/analysis-variance-helpers.R`,
  `R/analysis-covariance-helpers.R`, `R/analysis-corr-helpers.R`,
  `R/glm.R` — replace each inline `cli::cli_warn()` block with one call to
  `.warn_nonprob_srs_fallback()`. Nothing else in these files changes.

Documentation:

- `plans/error-messages.md` — row NB-2.
- `NEWS.md` — one entry.
- `CLAUDE.md` — the test warning baseline paragraph under "CI / Package
  Development".
- `.claude/rules/testing-surveycore.md` — one new section.

Test infrastructure (new):

- `tests/testthat/helper-nonprob-srs.R` — the test helper
  `local_nonprob_srs_armed()`.
- `tests/testthat/setup-nonprob-srs.R` — sets the flag at the start of a test
  run and restores it at the end.

Tests:

- `tests/testthat/test-nonprob-warn-once.R` (new) and its snapshot file
  `tests/testthat/_snaps/nonprob-warn-once.md` (new).
- `tests/testthat/_snaps/glm.md` — the one snapshot that shows this warning
  gains the new bullet line.
- The existing files in the table below.

Existing blocks and helpers edited (closed list; every file is under
`tests/testthat/`). "Arm" means: call `local_nonprob_srs_armed()` before the
first counted call of the block, or, inside a looping helper, immediately
before each counted call. "Pin one" means: the block or entry pins one copy
of this warning per call, not the base-commit count.

| File | Block or helper | Edit |
|---|---|---|
| `helper-cell-golden.R` | `cell_golden_noisy` entries `freqs/np_srs`, `means/np_srs`, `means/np_srs_dom`, `totals/np_srs`, `ratios/np_srs` | pin one |
| `helper-cell-golden.R` | the comment above `cell_golden_noisy` | add one sentence: after #388 the five `np_srs` entries above record one copy, not the fixture's per-cell count |
| `test-analysis-cell-equivalence.R` | `expect_quiet_golden()` and `expect_noisy_golden()` | arm before each scenario call in the loop |
| `test-analysis-cell-equivalence.R` | `expect_na_marker_matches()` | arm before each counted call |
| `test-analysis-cell-equivalence.R` | `every golden scenario is asserted by at least one block` | for the five ids above, check the fixture's base-commit record and the pinned single copy separately; keep the comparison for every other id and keep the name checks |
| `test-analysis-cell-equivalence.R` | `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` | pin one; comment: one fallback warning per session, re-armed before each call |
| `test-analysis-methods-coef-vcov.R` | `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals` | arm; pin one; comment: fires once per session |
| `test-analysis-totals.R` | `get_totals() factor level totals sum to the population size on every design class` | arm; pin one; comment: fires once per session |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: emits surveycore_warning_nonprob_srs_fallback` | arm |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text` | arm |
| `test-glm.R` | `survey_glm() nonprob NULL repweights: warning emitted exactly once` | arm; pin one with the suite's counting helper, not a calling handler |
| `test-glm.R` | `survey_glm() nonprob with repweights: no surveycore_warning_nonprob_srs_fallback emitted` | arm |
| `test-glm.R` | `get_means() on survey_nonprob with repweights: finite mean and se, no SRS fallback warning` | arm |
| `test-conversion.R` | `as_svydesign() reproduces a plain nonprob's mean and SE [numerical]` | arm |
| `test-conversion.R` | `default confint() on a converted plain nonprob matches [numerical]` | arm |
| `test-conversion.R` | `as_svydesign() converts a nonprob design carrying a zero weight [numerical]` | arm |
| `test-conversion.R` | `as_svydesign() converts a filtered plain-shaped nonprob to the domain [numerical]` | arm |
| `test-conversion.R` | `the rebuilt design no longer warns about the SRS approximation` | arm |
| `test-nonprob-bootstrap-variance.R` | `as_survey_nonprob() does not emit nonprob_srs_fallback at construction` | arm; its no-warning assertion names this warning's class |
| `test-nonprob-bootstrap-variance.R` | `get_means() on no-repweights survey_nonprob emits nonprob_srs_fallback` | arm |
| `test-nonprob-bootstrap-variance.R` | `SRS fallback warning still fires for JK1 nonprob without replicates` | arm |
| `test-nonprob-bootstrap-variance.R` | the five blocks `get_means()`, `get_freqs()`, `get_totals()`, `get_corr()`, `get_covariance()` `on repweight-equipped survey_nonprob emits no srs_fallback`, and `get_means() with domain filter emits no srs_fallback when repweights present` | arm |

Change nothing else in these blocks. If the full suite shows another block
that fails because it expected this warning (an untyped `expect_warning()`,
for example), arm it too and list it in the implementation notes. A search of
`develop` found none.

Not touched: `tests/testthat/fixtures/analysis-cell-golden.rds` stays
byte-identical (D6). `tests/testthat/_snaps/conversion.md` stays
byte-identical: its warning is CN-3.

### Objects and functions added

```r
.surveycore_session
.warn_nonprob_srs_fallback()
.reset_nonprob_srs_fallback(warned = FALSE)
local_nonprob_srs_armed(envir = parent.frame())  # test helper
```

### Functions modified

The seven dispatchers in the table above. Their signatures and return
values do not change.

### Class changes

None.

## Function contracts

### `.surveycore_session`

- **What it is**: an environment created at the top level of `R/utils.R`:

  ```r
  .surveycore_session <- new.env(parent = emptyenv())
  .surveycore_session$nonprob_srs_warned <- FALSE
  ```

- **Key**: `nonprob_srs_warned`, a logical scalar. `FALSE` means no copy was
  raised since the package was loaded. `TRUE` means a copy was raised, or a
  caller marked it as raised.
- **Lifetime**: the environment is created each time the namespace is
  loaded. `library(surveycore)` in a new R session, `devtools::load_all()`
  and `pkgload::load_all()` each build a fresh namespace, so each starts with
  `FALSE`. Detaching without unloading keeps the state. A worker process
  (`parallel`, `future`, `mirai`) loads its own namespace and has its own
  flag.
- **Placement**: `R/utils.R`, beside the two functions that read and write
  it (`.claude/rules/code-style.md` §Internal helpers: used from seven files,
  so `R/utils.R`). No other code reads or writes the key.

### `.warn_nonprob_srs_fallback()`

- **Signature**: `.warn_nonprob_srs_fallback()`
- **Arguments**: none.
- **Returns**: `invisible(NULL)`.
- **Behaviour**, in this order:
  1. If `isTRUE(.surveycore_session$nonprob_srs_warned)`, return
     `invisible(NULL)`. This is the first statement of the body. Nothing is
     formatted, built or allocated before it, so a later call pays one
     environment lookup per cell and no message formatting (the cost #389
     measured).
  2. Set `.surveycore_session$nonprob_srs_warned <- TRUE`.
  3. Raise the warning below.
  4. Return `invisible(NULL)`.

  The flag is set before the warning is signalled (D3). Whatever a handler
  does with the condition, the session copy is used.
- **Warning raised**: class `surveycore_warning_nonprob_srs_fallback`, with
  this exact call. The first two bullets are byte-identical to today's; the
  third bullet is new (D2):

  ```r
  cli::cli_warn(
    c(
      "!" = paste0(
        "{.cls survey_nonprob} object has no bootstrap replicate ",
        "weights. Standard errors use an SRS approximation that ",
        "underestimates calibration uncertainty."
      ),
      "i" = paste0(
        "Run {.fn surveywts::create_bootstrap_weights} on this ",
        "design for correct SEs."
      ),
      "i" = "This warning is displayed once per session."
    ),
    class = "surveycore_warning_nonprob_srs_fallback"
  )
  ```

  The template interpolates no variable. `{.cls}` and `{.fn}` hold literal
  text, so moving the call into a helper, which changes the environment cli
  evaluates in, cannot change the rendered text.
- **Call sites**: each of the seven dispatchers calls it at the exact point
  where its inline `cli::cli_warn()` stands today, before the SRS
  computation. Nothing moves.

### `.reset_nonprob_srs_fallback()`

- **Signature**: `.reset_nonprob_srs_fallback(warned = FALSE)`
- **Arguments**: `warned` — a logical scalar, `TRUE` or `FALSE`. `FALSE`
  re-arms the warning: the next call that reaches the SRS approximation
  raises it. `TRUE` marks it as raised: later calls raise nothing.
- **Returns**: the previous value of the flag, invisibly, so a caller can
  restore it.
- **Errors**: none of its own. It is internal and takes only literal
  `TRUE`/`FALSE` from the test helper and the setup file. It does not
  validate `warned`.
- **Not exported.** No roxygen block beyond a comment; `@noRd` is not needed
  because it has no roxygen.

### `local_nonprob_srs_armed()` (test helper)

- **File**: `tests/testthat/helper-nonprob-srs.R`.
- **Signature**: `local_nonprob_srs_armed(envir = parent.frame())`
- **Behaviour**: calls `.reset_nonprob_srs_fallback(warned = FALSE)`, keeps
  the returned old value, and registers
  `withr::defer(.reset_nonprob_srs_fallback(warned = old), envir = envir)`.
  When the calling frame exits (the end of a `test_that()` block, or of the
  helper function that called it), the flag goes back to the value it had
  before the call.
- **Returns**: the old value, invisibly.
- Calling it more than once in one frame is allowed. The deferred restores
  run last-in first-out, so the frame exits with the value the first call
  found.
- The body calls the internal function without `surveycore:::`, as other
  test files do with internal helpers.

```r
# Re-arms surveycore_warning_nonprob_srs_fallback for the rest of the calling
# frame: the next call that reaches the SRS approximation raises it. On exit
# the session flag goes back to the value it had before this call.
local_nonprob_srs_armed <- function(envir = parent.frame()) {
  old <- .reset_nonprob_srs_fallback(warned = FALSE)
  withr::defer(.reset_nonprob_srs_fallback(warned = old), envir = envir)
  invisible(old)
}
```

### `tests/testthat/setup-nonprob-srs.R`

```r
# The SRS-fallback warning is raised once per session. Mark it as raised for
# the whole test run, so no block sees it by accident and test order cannot
# decide which block does. A block that asserts the warning, or its absence,
# calls local_nonprob_srs_armed() first. The flag goes back to its old value
# when the run ends.
old_nonprob_srs <- .reset_nonprob_srs_fallback(warned = TRUE)
withr::defer(
  .reset_nonprob_srs_fallback(warned = old_nonprob_srs),
  envir = testthat::teardown_env()
)
```

A setup file and not a helper file, because `devtools::load_all()` sources
helper files. A helper that set the flag would silence the warning in a
developer's interactive session. testthat sources setup files for
`devtools::test()`, `testthat::test_local()`, `testthat::test_file()` and
`R CMD check`.

### The sixteen raising functions

The contract below holds for each of these exported functions:

`get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`,
`get_quantiles()`, `get_variance()`, `get_covariance()`, `get_diffs()`,
`get_t_test()`, `get_pairwise()`, `get_effective_n()`, `get_anova()`,
`anova()` on a `survey_glm_fit`, `update()` on a `survey_glm_fit`, and
`survey_glm()`.

- **Signature, arguments, returns**: unchanged.
- **Errors**: unchanged.
- **Warnings**:

  | Class | When | Count |
  |---|---|---|
  | `surveycore_warning_nonprob_srs_fallback` (NB-2) | the call reaches the SRS-approximation branch of one of the seven dispatchers, and no copy was raised earlier in the session | 1 for the call, then 0 for the rest of the session |
  | `surveycore_warning_nonprob_srs_fallback` | a copy was already raised in the session | 0 |
  | `surveycore_warning_nonprob_srs_fallback` | the call does not reach the SRS-approximation branch | 0, and the flag stays as it was |

- **Behaviour rules**:
  1. The trigger is reaching the dispatcher branch, not producing a finite
     standard error. A call reaches the branch, and so raises the copy when
     the flag is clear, in each of these cases: `min_cell_n` above every
     cell, an empty domain, an all-`NA` outcome column, zero-weight rows.
  2. The number of variables, levels, groups, pairs, probabilities, model
     terms, refits, inner calls and collection members does not change the
     count.
  3. A call that never reaches the branch leaves the flag unchanged. This
     covers every call on a `survey_taylor`, `survey_replicate`,
     `survey_twophase`, or replicate-weighted `survey_nonprob` design;
     `get_effective_n(method = "kish")`; `get_corr(method = "polychoric")`
     and `"polyserial"`, which abort first; a one-term `get_anova(method =
     "Wald")`, which refits nothing; and any call that errors in validation
     before its first cell.
  4. A call that raises the copy and then stops with an error keeps the flag
     set. The next call raises nothing.
  5. The copy is raised where today's first copy is raised: at the first
     dispatcher branch the call reaches. Its position relative to the other
     warnings of the same call does not change. Three orders, read from the
     code at `6316319`:
     `get_means()` with `min_cell_n` above every cell raises this warning,
     then `surveycore_warning_small_cell` (the small-cell check runs after
     the cell loop); `get_anova()` on a fit raises
     `surveycore_warning_nonprob_inference` (in validation, before any
     refit), then this warning; `get_anova()` on a design raises this
     warning (in the initial fit), then the inference warning.
  6. A muffled copy is used. `suppressWarnings()` or a calling handler that
     muffles the first copy leaves the flag set, and the rest of the session
     is silent (D3).
  7. Under `options(warn = 2)` the first copy becomes an error and stops
     that call. The flag is already set, so later calls run without a
     warning and without that error.
  8. On a `survey_nonprob` design with replicate weights, and on
     `survey_taylor`, `survey_replicate` and `survey_twophase` designs, no
     function raises the warning. This does not change.
  9. Every estimate, standard error, interval and attribute is identical to
     today's.

- **Edge cases**:

  | Case | Behaviour |
  |---|---|
  | One cell (no group, one variable) | 1 copy if the flag is clear |
  | Domain-filtered design | 1 copy if the flag is clear |
  | Empty domain | Reaches the branch; 1 copy if the flag is clear |
  | All-`NA` outcome column | Reaches the branch; 1 copy if the flag is clear |
  | `min_cell_n` above every cell | Reaches the branch; 1 copy, then the small-cell warning |
  | Zero-weight rows | Reaches the branch; 1 copy if the flag is clear |
  | Single-level group | 1 copy if the flag is clear; the single-level warning does not change |
  | A second, different `survey_nonprob` design without replicate weights in the same session | 0 copies (decision U2); `print()` on it still shows "Variance: SRS approximation" |
  | A `survey_collection` with members with and without replicate weights | 1 copy if the flag is clear |
  | `get_corr(method = "polychoric")` or `"polyserial"` | Aborts with `surveycore_error_polychoric_design_unsupported`; 0 copies; flag unchanged |
  | `get_effective_n(method = "kish")` | Computes no variance; 0 copies; flag unchanged |
  | `get_anova(method = "Wald")` on a one-term fit | Refits nothing; 0 copies of this warning, 1 inference warning; flag unchanged |
  | `survey_glm(quiet = TRUE)` | `quiet` muffles only convergence warnings; 1 copy if the flag is clear |
  | `update()` on a `survey_glm_fit` built on this design | 1 copy if the flag is clear |
  | User muffles the first copy | The session copy is used (rule 6) |
  | `options(warn = 2)` | Rule 7 |
  | Package re-loaded with `devtools::load_all()` | Flag clear again; the next qualifying call raises 1 copy |
  | Worker processes | Each worker has its own flag and raises its own copy |
  | Single-row and zero-row input | Refused by the constructors before any analysis call; no change |

### Documentation contracts

**`plans/error-messages.md` row NB-2.** Replace the row with this text. The
class column does not change:

```
| NB-2 | `get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`, `get_quantiles()`, `get_variance()`, `get_covariance()`, `get_diffs()`, `get_t_test()`, `get_pairwise()`, `get_effective_n()` (`method = "deff"`), `get_anova()`, `anova()` on a `survey_glm_fit`, `update()` on a `survey_glm_fit`, `survey_glm()` | A call reaches the SRS approximation on a `survey_nonprob` object with no bootstrap replicate weights. Raised once per R session: the first such call raises it, and later calls raise nothing, on any design | WARN | `surveycore_warning_nonprob_srs_fallback` | `"!" = "{.cls survey_nonprob} object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.", "i" = "Run {.fn surveywts::create_bootstrap_weights} on this design for correct SEs.", "i" = "This warning is displayed once per session."` |
```

Leave the CN-3 note in the same file as it is. Its statement that CN-3's
first bullet repeats NB-2's word for word stays true: only a third bullet was
added.

**`NEWS.md`.** Add one bullet at the end of the `## Bug fixes` section under
`# surveycore (development version)`:

```
* `surveycore_warning_nonprob_srs_fallback` is now raised once per R
  session. On a `survey_nonprob` design with no replicate weights, one
  analysis call could raise it many times: once per cell in most functions,
  and once per inner call when one function ran another, such as
  `get_pairwise()` running `get_t_test()`. Now the first call that uses the
  SRS approximation raises it, and later calls in the same session raise
  nothing, also on a different design. `print()` on a design still shows
  which variance method it uses. The warning gains one line that says it is
  shown once per session. To silence it, wrap the call in
  `suppressWarnings(classes = "surveycore_warning_nonprob_srs_fallback")`;
  a silenced copy counts as the session's one copy. (#388)
```

**`.claude/rules/testing-surveycore.md`.** Add this section after "The
both-modes rule" section and before "The oracle rule". Add one row to the
Quick Reference table: `| SRS-fallback warning | Once per session; call
local_nonprob_srs_armed() before asserting it or its absence |`.

```
## The SRS-fallback warning is once per session

`surveycore_warning_nonprob_srs_fallback` is raised once per R session
(#388). `tests/testthat/setup-nonprob-srs.R` marks it as raised for the
whole test run. When the suite runs through a test runner
(`devtools::test()`, `testthat::test_local()`, `testthat::test_file()`,
`R CMD check`), a block that does not ask for the warning never sees it, and
test order cannot decide which block does. A block run on its own,
interactively or after `devtools::load_all()`, does not source setup files,
so there the first qualifying call still raises the warning.

A block that asserts the warning, or asserts that a call does not raise it,
calls `local_nonprob_srs_armed()` before its first counted call. The helper re-arms the warning for
the rest of the block and restores the old state when the block ends. A
helper function that loops over several calls arms before each call, because
the first call that raises the warning uses it up.

A block that forgets the call fails on every run, in every order: its
`expect_warning()` sees nothing. A count-0 block that forgets it passes
without testing anything, so arm those too.
```

**`CLAUDE.md` test warning baseline.** The figures are measured, not
predicted, and the measurement has two runs.

1. On `develop` at the PR's base commit, run the full suite with the command
   the paragraph names. Count the warnings by source as the paragraph does:
   glm "contrasts dropped", this warning, AAPOR small-cell, others.
2. On the PR branch, after every test change is in, run the same command on
   the same machine and count the same way.
3. The glm, small-cell and "others" figures must be equal between the two
   runs. If one differs, raise a HOLD: this change must move only the count
   of this warning.
4. The expected count of this warning on the PR branch is 0, because the
   setup file marks it as raised and every block that arms it asserts it.
   The new total is the sum of the four PR-branch figures. If the count of
   this warning is not 0, raise a HOLD and name the blocks that raise it.
5. If the base-commit figures differ from 120, 84 and 61, the paragraph was
   stale before this change. Use the measured figures and report the
   difference in the PR description.
6. Rewrite the paragraph with the PR-branch figures. Replace the date and
   commit with those of run 2, and add the operating system and R version
   of the run (for example "on Windows 11, R 4.6.1"). Keep the sentence
   structure. Replace "104 the `survey_nonprob` SRS-approximation warning"
   with the measured count and add one sentence: "The SRS-approximation
   warning is once per session since #388, and
   `tests/testthat/setup-nonprob-srs.R` marks it as raised for the run, so a
   block that asserts it calls `local_nonprob_srs_armed()` first."

## Decisions

**D1 — Mechanism: a package-level session flag.** Decision U2 fixes once per
session. Decision E1 rules out rlang's `.frequency = "once"`: under testthat
its sentinel persists between blocks, the only switch
(`rlib_warning_verbosity = "verbose"`) restores every copy, and resetting it
means touching rlang internals. surveycore keeps its own flag in
`.surveycore_session`, an environment in the namespace. The environment is
mutable although the namespace is locked, and it lives exactly as long as the
loaded namespace.

Rejected:

- **An R option (`options(surveycore.nonprob_srs_warned = )`).** A user can
  set or clear it by accident, it survives `devtools::load_all()`, and it is
  visible in `options()`.
- **The draft's stack-walk marker (draft D1) and one copy per collection
  call (draft D2).** Superseded by U2.
- **A flag set after the signal returns.** Under `options(warn = 2)` or a
  handler that errors, the flag would never be set, and every call would
  raise again.

**D2 — The message gains a once-per-session bullet.** Decision U2 accepts
that a second design in the session gets no warning. A user who sees the
warning once and then sees nothing on a new design should know why. The line
uses rlang's wording, "This warning is displayed once per session.", which
users of dplyr and tidyselect already see on rlang's own once-per-session
warnings. The first two bullets do not change.

**D3 — The flag is set before the signal, so a muffled copy is used.** This
matches rlang's `.frequency = "once"`, which records the warning before it
signals. A user who wraps the first call in `suppressWarnings()` chose not to
see the warning; raising it again on the next call would contradict that.
The NEWS entry states it.

**D4 — The test suite marks the warning as raised at the start of a run.**
With the flag clear, the first block that reaches the branch would see the
copy, and which block that is would depend on file order. A block that
asserts the warning would pass alone and fail in the suite, or the reverse.
Marking it raised in a setup file and re-arming per block makes every
asserting block independent of order: one that forgets to arm fails on every
run. The deferred restore in the test helper keeps an armed block from
leaking state into the next block.

**D5 — Re-loading the package clears the flag.** `devtools::load_all()`
builds a new namespace and a new `.surveycore_session`. A developer who
re-loads sees the warning again on the next call, which is the expected
behaviour while developing. No code handles it.

**D6 — The golden fixture is not regenerated.**
`tests/testthat/fixtures/analysis-cell-golden.rds` holds the results that
prove the analysis cells unchanged, and its generator refuses any source tree
other than its base commit. The warning counts it recorded on that base
commit stay as history. The tests that read them change instead.

## Quality gates

- `surveycore_warning_nonprob_srs_fallback` appears in exactly one `R/` file,
  `R/utils.R`.
- The first statement in the body of `.warn_nonprob_srs_fallback()` is the
  flag check.
- `R/methods-conversion.R`, `R/glm-anova.R` and every file not in the Files
  touched list are unchanged.
- `tests/testthat/fixtures/analysis-cell-golden.rds` and
  `tests/testthat/_snaps/conversion.md` are byte-identical to `develop`.
- `tests/testthat/_snaps/glm.md` differs from `develop` by one added line,
  `  i This warning is displayed once per session.`, in the snapshot
  `survey_glm() nonprob NULL repweights: warning snapshot matches NB-2 text`.
  Accept snapshot changes with `testthat::snapshot_review()`, not
  `snapshot_accept()`.
- `R CMD check`: 0 errors, 0 warnings, and only the pre-approved notes
  (`.claude/rules/r-package-conventions.md`).
- The `CLAUDE.md` baseline figures come from the two runs above.
- The PR's own files pass `air format --check`.

## Pipeline tier

recommended — the change alters the warning contract of sixteen exported
functions, adds package state, and touches more than three files.

## Errata

**E-1 — Run 1 of the baseline measurement is at the arc base commit
(2026-12-04, plan-review pass 1 finding R-7).** The body above is not
rewritten. Read it with these corrections:

- Header, **PR range**: the implementation plan ships this change in 8 PRs,
  not one.
- §Documentation contracts, `CLAUDE.md` test warning baseline, step 1: run 1
  is on the arc base commit, the `develop` commit PR 1 branches from, not on
  the base commit of the PR that measures. PR 1 records that SHA. At the base
  of the last PR the count of this warning is already 0, so a run there
  cannot show the change. Steps 3 and 5 compare against the run-1 figures.
- If a glm, small-cell or "others" figure differs between the runs, and
  `develop` gained commits from outside this change between the arc base and
  the measuring PR's base, run 1 is repeated at the measuring PR's base
  before step 3 raises a HOLD.

### E-3 — PR count after decision U3 (2026-12-05)

E-1 says the implementation plan ships this change in 8 PRs. Decision U3
merged plan PRs 3 to 6 into one PR, so the plan now ships it in 5 PRs. E-1's
baseline rule is unchanged: run 1 is taken at the arc base commit that PR 1
records.
