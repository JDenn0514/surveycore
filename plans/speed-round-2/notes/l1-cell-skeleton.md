# L1 hand-over: shared skeleton helpers (branch refactor/l1-cell-skeleton)

For the workers of the next two code-health steps (the variance, covariance,
correlation and effective-n files). Read `s1-cell-loop-interface.md` first.

Every helper below is in `R/analysis-helpers.R`, at the end of the file,
under "Shared steps of the get_*() skeleton". None changes a result, a
condition class, a message or a `call`. Old against new: 9,207 calls of the
five cell functions, results and all 9,033 conditions (class, message,
call) identical.

## Helpers and the copies outside L1's files they can replace

| Helper | Arguments | Copies left outside L1's files |
|---|---|---|
| `.require_one_var()` | `x_names, fn, call = rlang::caller_env()` | none with the same text. `get_variance()` (analysis-variance.R:167) says "requires at least one variable" and tests `== 0L`; t-test, diffs and ratios have other wordings. Do not use it there without a text change. |
| `.twophase_cal_weights()` | `design, subset = <subset column>` | analysis-variance-helpers.R:353-354, analysis-covariance-helpers.R:426-427, analysis-effective-n.R:20-22, variance-twophase.R:752-753 (`.vcov_pair_twophase`, in CH-7's file). glm.R:248-252 (`.get_glm_weights`) then zeroes rows outside phase 2: call the helper, keep the zeroing line. |
| `.twophase_scalar_se()` | `influence, design, dropped = NULL, call = rlang::caller_env()` | analysis-variance-helpers.R:398-404, analysis-covariance-helpers.R:472-478. It reads `options(survey.lonely.psu)` itself and returns `sqrt(max(0, v))`. |
| `.rep_rscales()` | `vars, n_rep` | analysis-variance-helpers.R:300, analysis-covariance-helpers.R:379, analysis-corr-latent.R:1557, variance-replicate.R:138. glm.R:530 writes `rep(1.0, n_rep)` (double, not integer): the same numbers, but check `identical()` on anything that stores it. |
| `.design_rep_se()` | `design, thetas, coef, call = rlang::caller_env()` | analysis-variance-helpers.R:~296-304, analysis-covariance-helpers.R:~375-383. R is `length(thetas)`, one estimate per replicate. |
| `.nonprob_rep_all_na()` | `design, thetas` | analysis-variance-helpers.R:~282-294, analysis-covariance-helpers.R:~359-371. TRUE = every replicate NA; the caller returns its own NA list. variance-replicate.R:150 passes its own `scale` argument, not `vars$scale`: check before using it there. |
| `.check_all_na_levels()` / `.warn_all_na_levels()` | `x_domain, name, na.rm, warn_class, call` / `name, warn_class` | none outside freqs and totals. |
| `.cv_col()` | `se_vec, estimate_vec` | analysis-corr.R:~768-785 is the same block but says "where the correlation is 0 or negative": not a drop-in without a text change. |
| `.add_count_cols()` | `col_vecs, n, n_w, n_weighted` | analysis-variance.R:~428-431, analysis-covariance.R:~640-643, analysis-corr.R:~822-825 (`acc_n`, `acc_nw`). A NULL `n` adds no column. Check the column order in each before swapping. |
| `.attach_cell_inference()` | `result, design, run, estimate, se` | `.attach_joint_vcov()` then `.store_confint_inputs()`. The other files call only `.store_confint_inputs()`; use it only where both run. |
| `.apply_display()` | `result, decimals, name_style` | analysis-variance.R:~474-477, analysis-covariance.R:~688-691, analysis-corr.R:~891-894, analysis-effective-n.R:~386-389, analysis-diffs.R:~495-498, analysis-t-test.R:~699-702 and ~1055-1058. Check each passes no `exclude =` to `.apply_name_style()`. |

Line numbers are on `develop` at 981e7c6b (after #589), before this PR.

## In the function files (not shared)

- `.resolve_totals_x(design, x_quo, call)` in analysis-totals-helpers.R.
- `.check_probs(probs, call)`, `.quantile_variance_cols(variance, estimate,
  se, ci_low, ci_high)`, `.store_quantile_inference(result, design, run,
  conf_level)` in analysis-quantiles-helpers.R.
- `.warn_all_na_freqs()` is gone; the freqs engine calls
  `.warn_all_na_levels(vn, "surveycore_warning_all_na_freqs")`.

## Things learned

- `cli::cli_warn()` records no call (`conditionCall()` is NULL), so moving a
  warning into a helper changes nothing. `cli::cli_abort()` without `call =`
  takes the frame that calls it: a moved abort needs `call = call`, with
  `call = rlang::caller_env()` as the helper's default.
- `.twophasevar()` returns a plain number on every route (phase-2 part ends
  in `v[1L, 1L]`, the full method in `sum()`), so the `is.matrix()` branch of
  the scalar SE is never taken. `get_freqs()` indexed it `[1L, 1L]`, the
  others `[1L]`; with a number both give the same value.
- `_snaps/` must stay identical in these steps, so pin a moved message with
  `expect_error(class =)` plus `expect_match(conditionMessage(cnd), ...)` and
  `conditionCall(cnd)[[1L]]`, not a new snapshot.
- Comparison harness (scratch, not committed): install the base and the
  branch into two libraries with `R CMD INSTALL --no-docs --library=`, run
  the same call list in each through `bash .claude/scripts/r-job-lock.sh
  Rscript`, save `list(value, conds)` per call and compare with
  `identical()`. The golden helpers (`cell_golden_design()`) give 28 designs;
  source `tests/testthat/helper-*.R` into an env whose parent is the
  namespace.
- Timing traps: separate processes run old-then-new read the second one
  up to 6% slower on a noisy machine. In one process, with the old and new
  files both sourced into envs under the namespace, compiled with
  `compiler::cmpfun()`, and the call order alternated, the gap is gone.
  Sourcing only the new side gives it an extra env hop on every lookup and
  makes it look about 1% slower.
- A targeted `testthat::test_file()` on a file that skips every test (the
  golden equivalence file without NOT_CRAN=true) deletes that file's
  `_snaps/` entry. Check `git status` for a deleted snapshot afterwards.
