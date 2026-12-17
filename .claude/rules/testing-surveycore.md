# surveycore testing

Extends `testing-standards.md`.

## Tolerances

Always pass an explicit `tolerance =`. Point estimates 1e-10, SE and
variance 1e-8, CI bounds 1e-6. A spec may fix another value with a reason.

## Test runs

- Fast loop: `Rscript .claude/scripts/test-fast.R`. It leaves out the 12
  files with a file-level `skip_on_cran()`. Do not use
  `NOT_CRAN=false testthat::test_local()`: it deletes the snapshot files
  of 4 of those files. `devtools::test()` runs all files, because it
  forces `NOT_CRAN = "true"`.
- Full run before a push or PR: `.claude/scripts/run-gates.sh <log-dir>
  --tests`, or
  `bash .claude/scripts/r-job-lock.sh Rscript -e "devtools::test()"`.
- `test-fast.R` and `run-gates.sh` wait for one R job lock per machine,
  so sessions in other worktrees do not run test workers at the same
  time. A bare `devtools::test()` or `R CMD check` skips the lock; run it
  through `r-job-lock.sh`. A waiting job never takes the lock from a job
  that is still running, however long that job runs.
- `devtools::test()` runs the test files in parallel
  (`Config/testthat/parallel` in `DESCRIPTION`). testthat starts
  `TESTTHAT_CPUS` workers, or 2 when it is unset. 8 workers run the suite
  in about 100 s on a Ryzen 7 8840U laptop; 2 workers take far longer.
  Set `TESTTHAT_CPUS=8` in `~/.Renviron`, or `TESTTHAT_PARALLEL=false` for
  one process. `Config/testthat/start-first` lists the slowest files first;
  update it when a file becomes one of the slowest.
- On Windows a parallel worker sometimes crashes with exit code
  -1073741819 (an access violation), in a different file each time. It hit
  2 of 22 runs. Other packages show the same crash in their CRAN Windows
  checks. Run again; it is not a test failure.
- `.claude/scripts/covr-report.R` runs serially. Run it with
  `NOT_CRAN=true`, as CI does: without it, it deletes the same snapshot
  files as `test_local()` does.
- The test-coverage CI job compares the warning count with
  `.claude/scripts/warning-baseline`. The baseline is 0 since #374: every
  warning the suite raises is asserted in its block. A serial run on
  Windows 11 with R 4.6.1 gave 0 on the tree of the last #374 PR (#481),
  cut from `develop` at `5867138`, and the ubuntu CI run of that PR gave
  0. `test-fast.R` and gate 2 of `run-gates.sh` pass
  `stop_on_warning = TRUE`, so a warning that no `expect_warning()`
  catches fails them before the push. Assert a new warning with
  `expect_warning(r <- fn(...), class = )`. A warning with no class (base
  R, `survey`, marginaleffects) is asserted by its message. A call that
  raises two warnings needs two nested `expect_warning()` calls: each one
  catches the first warning that matches it. On a mismatch, the job log
  lists `WARN_FILE` and `WARN_TEXT` lines.
- On Windows, do not set `LANG` or `LC_ALL` to `C.UTF-8`. R falls back to
  the C locale and 10 UTF-8 snapshot tests fail.

## Error layers

- Layer 1, S7 class validators in `R/core-classes.R`: `class =` only.
- Layer 3, constructor input checks in `R/core-constructors.R`: the dual
  pattern, `expect_error(class = )` plus `expect_snapshot(error = TRUE)`.

## Test data

- `make_survey_data(seed = N)` in `tests/testthat/helper-test-data.R` for
  unit tests. Read its formals there. Use `with_labels = TRUE` for label
  round trips.
- `nhanes_2017` and `acs_pums_wy` for numerical checks against `survey`.

## `test_invariants()`

Call `test_invariants(design)` once per constructor per test file, in the
first block that builds with that constructor. Later blocks do not repeat
it.

## Both modes

Dataset-metadata functions take a design or a data frame. Run a row in both
modes only when the mode changes what it asserts: a value read back from
storage, state left after the call, behaviour that depends on stored state,
or behaviour that exists in one mode only. A row that aborts before the
function reads `x` runs in one mode. Keep the second mode where it exists.

## The SRS-fallback warning

`surveycore_warning_nonprob_srs_fallback` is raised once per R session.
`tests/testthat/setup-nonprob-srs.R` marks it as raised for the test run.
A block that asserts the warning, or asserts its absence, calls
`local_nonprob_srs_armed()` before its first counted call. A helper that
loops over calls arms before each one. A count-0 block that forgets to arm
passes without testing anything.

## The marginaleffects model-data warning

marginaleffects warns once per session that it could not extract the
training data from the model, the first time `get_diffs()` takes its
marginaleffects path. `tests/testthat/setup-marginaleffects.R` sets the
option `marginaleffects_modeldata_from_environment` to `FALSE` for the test
run, so no block sees it by accident and each parallel worker does not raise
it again. A parallel run and a serial run now give the same WARN count. A
block that asserts the warning first calls
`withr::local_options(marginaleffects_modeldata_from_environment = TRUE)`.

## Oracle tests against `survey`

An oracle test proves surveycore's number by an independent `survey` run.

1. Build both sides from the same data, weights, replicate columns, `type`
   and `mse`. Pass `mse` to both sides.
2. Pass `scale` to neither side. `survey::svrepdesign()` honours a supplied
   `scale` for JK1, JKn, bootstrap and `other`, so passing surveycore's
   value in hides a wrong default (issue #242).
3. Pass `rscales` to JKn only, as the same literal on both sides. Never
   read it off the surveycore design.
4. Assert the SE and the CI bounds, not the point estimate alone. A wrong
   scale leaves the point estimate unchanged.
5. Do not wrap an oracle call in `suppressWarnings()`. Match `survey`'s
   conditions by message text; they carry no class.

Rules 2 and 3 apply to `svrepdesign()` only. Assert each side's stored
scale against a literal, never against the other side. A formula banned as
an argument is allowed as an assertion literal.

- Both sides build CIs with `df = Inf` today. A PR that moves replicate CIs
  to design-based degrees of freedom breaks every bound in
  `tests/testthat/test-variance-replicate.R` and must update it.
- A red oracle block: check the installed `survey` version first. The
  per-type behaviour table for `survey` 4.5 is in
  `archive/replicate-oracle-tests/`.
- A round-trip conversion test (does `as_svydesign()` carry the stored
  value across) is not an oracle test, and rule 2 does not reach it.
- `as_survey_nonprob()` has no `survey` oracle.
- No `testthat::expect_failure()` wrappers in `test-variance-replicate.R`.

## Simulating `haven`'s absence

`.ls_without_haven()` in `tests/testthat/test-labelled-storage.R` removes
haven's S3 methods from other namespaces for one call. It does not unload
haven. Before a passing row counts as evidence, check that every generic on
its failure path lost haven's method. A claim that code works "with haven
not installed" is measured only in a library without haven.
