# CH-8 t-test and diffs — hand-over

PR #582, branch `refactor/ch8-ttest-diffs`, auto-merge (squash) set. Files: `R/analysis-t-test.R`, `R/analysis-diffs-helpers.R`, `tests/testthat/test-analysis-t-test.R`, `changelog/refactor-ch8-ttest-diffs.md`.

- `.build_diffs_output()` keeps its 15-argument signature. The caller is `R/analysis-diffs.R:436`, which CH-8 may not edit. The function builds `ctx` and `opts` lists itself. Whoever owns `analysis-diffs.R` can pass the lists straight in later.
- `.abort_by_one_level()` gained a `call` argument (default `rlang::caller_env()`, as before).
- The comparison script I used (79 calls, old against new tree) is reusable for other analysis steps: scratchpad `golden.R` + `summ.R`. Note: `git archive` on this machine writes CRLF, so compare files with `--strip-trailing-cr`. `identical()` on captured error calls fails on srcref attributes alone; compare `deparse()`.
- B17 (clamped df) in `analysis-diffs-helpers.R` was not touched: it is deferred to the last pass.
