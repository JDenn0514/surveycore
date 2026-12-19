# CH-7: variance engines and utils

PR: https://github.com/JDenn0514/surveycore/pull/586 (branch `refactor/variance-shared-helpers`, auto-merge squash). CI was pending when this note was written. Details: `changelog/refactor-variance-shared-helpers.md`.

- `R/` files changed: `R/utils.R`, `R/variance-taylor.R`, `R/variance-replicate.R`, `R/variance-twophase.R` only.
- New in `R/utils.R` (section "Pair variance helpers", after `.build_cluster_matrices()`): `.pair_domain(x, y, w, domain, na.rm)`, `.pair_moments()` and `.pair_influence()` (moved, same signatures), `.pair_result(a, b, c, n, n_weighted, sigma = NA 3x3)`. `.vcov_pair_calibrated()` in `R/analysis-corr-helpers.R` could use them in a later step.
- New in `R/utils.R`: `.validate_phase2_ids()`, `.validate_phase2_strata()`, `.validate_phase2_fpc()`; `.validate_phase2_fpc_strata()` keeps its signature.
- New in `R/variance-twophase.R`: `.phase_columns(data, vars)` and `.phase_units(data, vars)`. B4 (the 3x3 covariance) is untouched.
- Removed (B15): `.taylor_build_inputs()`, `.taylor_mean()`, `.taylor_total()`, `.replicate_estimate()`, `.replicate_mean()`, `.replicate_total()`. I12 needs nothing more: the only copy of the calibration df warning left is in `.taylor_mean_cell()`.
- Unchanged signatures: `.svy_onestage()`, `.svy_recvar()`, `.svy_rep_var()`, `.svy_rep_vcov()`, `.build_cluster_matrices()`, the three `.vcov_pair_*()`.
- Harness: 2,698 old-against-new cases, all identical. Scripts in this session's scratchpad `cmp/` (harness.R, compare.R, bench.R).
