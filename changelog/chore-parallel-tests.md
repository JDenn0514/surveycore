# Changelog: chore/parallel-tests

**Branch:** `chore/parallel-tests`
**Status:** Complete
**Date:** 2026-12-11

## Summary

`devtools::test()` took 474 s on a Windows laptop (Ryzen 7 PRO 8840U, 8
cores, R 4.6.1). It now takes 113-118 s with `TESTTHAT_CPUS=8`. The tests
assert the same things, and no test was removed.

The test files now run in testthat's parallel workers. Three test-side
changes cut the work that the workers share:

- `test-source-conventions.R` parsed all of `tests/testthat/` (78,000 lines)
  to look for `describe()`, and parsed `R/` five times. It now parses only
  the files whose text contains `describe`, and parses `R/` once. 29 s
  became 8 s.
- The invariant helpers (`test_invariants()`, `test_result_invariants()`,
  `test_collection_invariants()`, `test_collection_groups_invariant()`,
  `test_glm_fit_invariants()`, `test_glm_tidy_invariants()`) made one
  expectation per check. They now run the same checks and make one
  expectation per call; its failure message names every failed check. The
  golden-fixture helper `expect_matches_golden()` compares its `is.nan()`
  maps in one `expect_identical()`. Each testthat expectation costs about
  5 ms of setup on this machine, because testthat resets the gettext cache
  by making and deleting a temp directory. The passing expectation count
  fell from 16,964 to 12,145.
- Category 14 of `test-analysis-corr-latent.R` (the whole-valued double
  rows, issue #175) moved to `test-analysis-corr-latent-ordinal.R`, with its
  snapshots. The old file took 62 s, which was most of the target time once
  8 workers compete for the CPU. The Y-15 title lost one word ("r = NA,
  n = 0") to fit lintr's 80 columns in the new file; it has no snapshot.

## Files Modified

- `DESCRIPTION`: adds `Config/testthat/parallel: true` and
  `Config/testthat/start-first`
- `tests/testthat/helper-test-data.R`: adds `.check_holds()` and
  `expect_all_checks()`; rewrites the six invariant helpers on them
- `tests/testthat/helper-cell-golden.R`: one `is.nan()` comparison per
  scenario
- `tests/testthat/test-source-conventions.R`: caches the parse of a
  directory and pre-filters files by text
- `tests/testthat/test-analysis-corr-latent.R`,
  `tests/testthat/test-analysis-corr-latent-ordinal.R` and their
  `_snaps/` files: the split
- `.claude/scripts/covr-report.R`: runs the suite serially under covr, so
  the warning count stays comparable with `warning-baseline`
- `.claude/rules/testing-surveycore.md`, `.claude/scripts/run-gates.sh`:
  the parallel run, `TESTTHAT_CPUS`, and the Windows worker crash

## Limits

- testthat starts 2 workers unless `TESTTHAT_CPUS` or `getOption("Ncpus")`
  is set. Set `TESTTHAT_CPUS=8` in `~/.Renviron` to get the time above.
  On CRAN the default of 2 keeps the check inside the 2-core limit.
- 6 workers took 127 s, 10 took 116 s and 14 took 150 s. More workers do
  not help: CPU contention on the laptop and worker start-up (about 13 s)
  set the floor.
- A parallel worker crashed with an access violation (exit code
  -1073741819) in 2 of 16 runs, in a different file each time. testthat
  then stops the run. CRAN's Windows checks show the same crash in other
  packages.
- 225 test warnings remain (issue #374). In a parallel run each one costs
  more, because its backtrace (about 3.4 MB here) is sent to the main
  process. Muffling the 120 "contrasts dropped" warnings from `get_diffs()`
  saved 9 s in a trial; that fix is in the package, not the tests.

## Verification

- Serial `devtools::test()` before and after: `[ FAIL 0 | SKIP 4 ]` both
  times. The suite still has 4 skips.
- The latent split: 254 passing expectations before and after, and no
  snapshot changed.
- `test_invariants()` still fails on each broken design in
  `test-invariants.R`, and its message lists the failed checks.
- The `describe()` rule still fails on a planted `describe()` file.
