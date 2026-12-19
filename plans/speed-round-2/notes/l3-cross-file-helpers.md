# L3: helpers that span files

PR https://github.com/JDenn0514/surveycore/pull/591, branch `refactor/l3-cross-file-helpers`, auto-merge squash set. CI was pending when this note was written. Details, timing and complexity:
`changelog/refactor-l3-cross-file-helpers.md`.

- `R/` files changed: `R/utils.R`, `R/glm.R`, `R/glm-anova-dispatch.R`,
  `R/glm-clean.R`, `R/glm-methods.R`, `R/variance-twophase.R`,
  `R/analysis-diffs.R`, `R/analysis-diffs-helpers.R`.
- New in `R/utils.R`: `.check_not_collection(x, fn_name, call)` (the
  `collection_not_supported_by_fn` guard of `survey_glm()` and
  `get_anova()`), `.glm_resid_df(degf, n_coef)` (the clamped df, 5 callers),
  and `.twophase_var_score_matrix()` (moved from `R/glm.R`, now also called
  by `.vcov_pair_twophase()` for its 3x3 covariance).
- `.get_glm_weights()` and `.vcov_pair_twophase()` call
  `.twophase_cal_weights()`; `.glm_replicate_vcov()` calls `.rep_rscales()`.
  Both helpers stay in `R/analysis-helpers.R`.
- `.build_diffs_output(result, ctx, opts)`: `get_diffs()` builds the lists.
- Left out: B8's third copy in `.anova_dispatch_list()`. Its family branch
  has no `NA` fallback, so a hand-built fit with a family-classed `@family`
  and no `family` element gets `NULL` in `.meta$models` on develop and would
  get `NA` through `.anova_fit_summary()`. That input reaches the build.
- Harness (scratch, session 968813508593 `cmp/`): the CH-5 harness plus
  `harness-extra.R` (962 cases), CH-7 (2,698) and CH-8 (79); 0 differ.
  `run-all.sh <label> <tree>` installs and runs all three; `compare-all.sh`
  compares. The CH-5 harness's "glm low df" formula is singular (`o` is
  collinear with `g`); use `y1 ~ y2 + g + h + y3` on `d_negdf` for a
  clamped-df fit.
