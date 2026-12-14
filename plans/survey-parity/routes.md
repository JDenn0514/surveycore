# Route map of the exported analysis functions

This map shows which code gives each estimate and each variance, per design
route. Use it to pick the smallest set of tests: one test per shared code
path, one test per function's own code.

All paths are under `R/`. A citation is `file:line` of the function
definition or of the line that does the work. The map was made by reading
the code on branch `docs/survey-parity-inventory` (commit 14938c1). No code
was run. Where the reading could not settle a route, the text says
"not traced".

Routes:

1. `survey_taylor` without calibration (`@calibration` is `NULL`).
2. `survey_taylor` with calibration (`@calibration` holds `as_caldata()`
   elements). Calibrated, post-stratified and raked designs are the same
   route: all three are a caldata list, and only the model matrix differs
   (`calibration.R:111`, projection at `calibration.R:380`). No code
   branches on the kind of calibration.
3. `survey_replicate`.
4. `survey_twophase`. `method = "full"` and `"approx"` split at
   `variance-twophase.R:64`. `"simple"` takes the `"approx"` code
   (`variance-twophase.R:60-63`).
5. `survey_nonprob` without replicate weights (the SRS fallback).
6. `survey_nonprob` with replicate weights. It takes the replicate code of
   route 3 everywhere except where noted.

Route 5 versus 6 is decided by `.nonprob_has_repweights()` (`utils.R:66`).
`.cell_context()` (`analysis-helpers.R:1368`) sets `ctx$taylor` for routes
1-2 and `ctx$replicate` for routes 3 and 6.

## Shared engines

### Engines and their callers

| Engine | Location | Callers |
|---|---|---|
| Taylor linearization `.svy_recvar()` (vendored) | `variance-taylor.R:199`, with `.svy_multistage()` `:149`, `.svy_onestage()` `:93`, `.svy_onestrat()` `:21` | Every Taylor route. Also the phase-2 part of two-phase approx (`variance-twophase.R:280`). |
| Cluster, strata and FPC matrices `.build_cluster_matrices()` | `utils.R:1466` | `.cell_context()` `analysis-helpers.R:1373`; `.taylor_mean_cell()` and `.taylor_total_cell()` when `mats` is NULL (`analysis-means-helpers.R:100`, `analysis-totals-helpers.R:79`); `.vcov_pair_taylor()` `variance-taylor.R:441`; `.corr_taylor_variance_latent()` `analysis-corr-latent.R:1388`; `.taylor_var_score_matrix()` `glm.R:253`; `.joint_vcov()` `analysis-helpers.R:1286`. Two-phase phase 2 builds its own one-stage matrices (`variance-twophase.R:226-278`). |
| Stacked Taylor SE `.taylor_cell_se()` | `analysis-helpers.R:1407` | `.taylor_se_step()` `:1488` (get_means, get_totals, get_freqs); `.variance_flush_se()` `:1464` (get_variance, get_covariance); get_ratios `analysis-ratios.R:408`. |
| Joint covariance `.joint_vcov()` / `.attach_joint_vcov()` | `analysis-helpers.R:1271`, `:1330` | get_means, get_totals, get_freqs, get_ratios. Taylor: `.svy_recvar()` on stacked influence columns. Replicate: `.svy_rep_vcov()`. |
| Replicate variance `.svy_rep_var()` (vendored) | `variance-replicate.R:26` | Every replicate cell: means `:231`, totals `:178`, freqs `:144`, ratios `:64`, variance `:282`, covariance `:371`, latent corr `analysis-corr-latent.R:1518`, `:1608`. |
| Replicate covariance matrix `.svy_rep_vcov()` | `variance-replicate.R:60` | `.joint_vcov()` `analysis-helpers.R:1298`; `.vcov_pair_replicate()` `variance-replicate.R:283`. |
| Replicate NA-replicate warning `.nonprob_rep_na_warn()` | `analysis-helpers.R:1521` | Replicate cells of means, totals, freqs, variance, covariance, corr Pearson. Acts on route 6 only (returns at `:1522` for other classes). Not called by `.replicate_ratio_cell()`. |
| Two-phase variance `.twophasevar()` | `variance-twophase.R:25` | Two-phase cells of means `:307`, totals `:259`, freqs `:239`, variance `:378`, covariance `:459`; `.vcov_pair_twophase()` `:597-605`; `.twophase_var_score_matrix()` `glm.R:282`, `:290`. |
| Two-phase phase-2 probabilities `.compute_phase2_probs()` | `variance-twophase.R:451` | Every two-phase cell (weights `w1 / pi2`), `.get_quantile_weights()`, `.get_analysis_weights()`, `.get_glm_weights()`. |
| Calibration projection `.maybe_apply_calibration()` | `calibration.R:449` -> `.apply_caldata_projection()` `:380` | Only `.taylor_mean_cell()` `analysis-means-helpers.R:94`, `.taylor_total_cell()` `analysis-totals-helpers.R:73`, `.taylor_freq_cell()` `analysis-freqs-helpers.R:57`. Dead copies in `.taylor_mean()` / `.taylor_total()` (`variance-taylor.R:276`, `:323`). |
| Calibration df reduction `.get_calibration_df_reduction()` | `calibration.R:467` | Only `.taylor_mean_cell()` `analysis-means-helpers.R:124` (and the dead `.taylor_mean()` / `.taylor_total()`). |
| Nonprob SRS warning `.warn_nonprob_srs_fallback()` | `utils.R:41` | Route-5 branch of each dispatcher: `.mean_cell()`, `.total_cell()`, `.freq_cell()`, `.variance_cell()`, `.covariance_pair_result()`, `.corr_vcov_pair()`, `.glm_vcov_dispatch()`. Raised once per session. |
| Nonprob SRS variance | no shared function | Each function has its own formula with factor `n/(n-1)`, `n = nrow(data)`: `.calibrated_mean_cell()` `analysis-means-helpers.R:337`, `.calibrated_total_cell()` `analysis-totals-helpers.R:296`, `.calibrated_freq_cell()` `analysis-freqs-helpers.R:302`, `.nonprob_variance_cell()` `analysis-variance-helpers.R:421`, `.covariance_pair_nonprob()` `analysis-covariance-helpers.R:491`, `.vcov_pair_calibrated()` `analysis-corr-helpers.R:64`, `.glm_calibrated_vcov()` `glm.R:461`. |
| Design df `.degf()` | `analysis-helpers.R:1079` (`.degf_taylor()` `:359`) | get_quantiles `analysis-quantiles.R:278`, get_corr `analysis-corr.R:837`, survey_glm `glm.R:508`. `.degf_taylor()` direct: `.taylor_mean_cell()` `analysis-means-helpers.R:122`. |
| Uncertainty columns `.add_variance_cols()` | `analysis-helpers.R:975` | get_means, get_totals, get_freqs, get_ratios, get_variance, get_covariance. Not get_quantiles, get_corr (own copies). |
| Domain mask `.apply_domain()` | `analysis-helpers.R:434` | All functions (13 call sites). NA marker reads as FALSE (`:437`). |
| Group combos `.build_group_combos()` / `.match_group_combo()` | `analysis-helpers.R:277`, `:322` | All `get_*()` functions with `group`. NA group values kept as a group when `na.rm = FALSE` (`:278-284`, `:327-328`). |
| Levels `.get_levels()` | `analysis-helpers.R:1137` | get_freqs, get_totals (categorical `x`). Drops unused factor levels (`:1142-1144`). |

### Dead code

`.taylor_mean()`, `.taylor_total()`, `.taylor_build_inputs()`
(`variance-taylor.R:227-358`), `.replicate_estimate()`, `.replicate_mean()`,
`.replicate_total()` (`variance-replicate.R:90-156`) have no caller in `R/`.
Only `tests/testthat/test-variance-taylor.R` and
`test-variance-replicate.R` call them. Tests of these functions do not prove
any exported analysis.

### Design variants: where each is handled

"Shared engine" means every route that reaches that engine handles the
variant in the same lines. A named function means it has its own code.

| Variant | Taylor routes 1-2 | Two-phase route 4 | Replicate routes 3, 6 | Nonprob SRS route 5 |
|---|---|---|---|---|
| Strata | Shared engine: `.svy_onestage()` `variance-taylor.R:115`; matrix `utils.R:1473`. | approx: phase 1 own loop `variance-twophase.R:159`; phase 2 `.svy_recvar()` `:227-232`. full: own `.twophase_full_var()` `:360-364`. | Not read by the engine; built into the replicate weights. | Not supported (no strata on `survey_nonprob`). |
| Clusters | Shared engine: `rowsum()` `variance-taylor.R:48`; matrix `utils.R:1482-1491`. | approx phase 1 `variance-twophase.R:107-117`, phase 2 `:234-238`; full `:365-370`. | In the weights. | None. |
| `nest = TRUE` | Shared: `utils.R:1484-1486`; df `analysis-helpers.R:368-371`. | Phase 1 approx `variance-twophase.R:109`; full keys units by stratum always (`:370`). | n/a | n/a |
| Multistage (ids with 2+ stages) | Shared: `utils.R:1496-1511`; `.svy_multistage()` recursion `variance-taylor.R:172-190` runs only when FPC is given. Without FPC only stage 1 enters. df reads stage 1 only (`analysis-helpers.R:366`). | Phase 1 approx and full use stage-1 ids only (`variance-twophase.R:108`, `:366`); full keys `.twophase_same_scale()` by every stage (`:312`). Multistage phase 2 refused at construction (`utils.R:533`). | n/a | n/a |
| FPC, one stage | Shared: popsize matrix `utils.R:1559-1586` (values > 1 are sizes, else fractions); factor `variance-taylor.R:35-39`. | Phase 1 approx `variance-twophase.R:152-192`; phase 2 `:251-254`; full `:399-403`; pi2 from fpc2 `:460-465`. | Folded into `rscales` at construction for JK1, JKn, other (`core-constructors.R:1321-1352`). Engine reads `rscales` only. | None. |
| FPC, two stages | Shared: `utils.R:1564-1579`, `variance-taylor.R:172-190`. | n/a (phase 2 is one stage). | n/a | n/a |
| Lonely PSU option | Shared engine reads `getOption("survey.lonely.psu", "remove")`: `.cell_context()` `analysis-helpers.R:1383`, `.joint_vcov()` `:1293`, cells that call `.svy_recvar()` themselves (`analysis-means-helpers.R:107`, `analysis-totals-helpers.R:86`, `variance-taylor.R:442`, `analysis-corr-latent.R:1389`, `glm.R:254`). | Phase 2 approx passes the option to `.svy_recvar()` (`variance-twophase.R:285`). Phase 1 approx ignores it: a one-PSU stratum adds 0 (`:176-178`). full has no lonely rule (`:348-349`). | n/a | n/a |
| `remove` | `.svy_onestrat()` `variance-taylor.R:77` (centred on itself, adds 0). | see above | n/a | n/a |
| `adjust` | Recentring `variance-taylor.R:106-113`, `:58-61`, `:78`. | phase 2 only | n/a | n/a |
| `average` | `variance-taylor.R:79` (NA) and rescale `nstrat / nokstrat` `:133-143`. | phase 2 only | n/a | n/a |
| `certainty` | `variance-taylor.R:76`. | phase 2 only | n/a | n/a |
| `fail` | `variance-taylor.R:80-83`, class `surveycore_error_lonely_psu`. Fires in the stacked SE step for means, totals, freqs (`analysis-helpers.R:1488`), in the flush for variance and covariance (`:1464`), in call 1 of get_ratios (`analysis-ratios.R:293-302`). | phase 2 only | n/a | n/a |
| Lonely PSU in a domain | Shared: sampsize comes from the full design (`utils.R:1534-1556`), and rows outside the domain carry 0. A stratum lonely only inside the domain is not treated as lonely. No support for `survey.adjust.domain.lonely` (no reference in `R/`). | Same: full-design counts (`variance-twophase.R:125-127`, `:244-248`). | n/a | n/a |
| Replicate type (BRR, Fay, JK1, JK2, JKn, bootstrap, ACS, SDR, other) | n/a | n/a | No code in the analysis path reads `type`. Type sets `scale` and `rscales` at construction (`core-constructors.R:1288`, `:1402-1432`). Engine: shared `.svy_rep_var()` / `.svy_rep_vcov()`. Only use of `type` after construction is a `.meta` label in `glm-anova.R:940`. Nonprob replicate scale: `utils.R:1636` (bootstrap `1/R`, JK1 `(R-1)/R`, JK2 and JKn 1). | n/a |
| `mse` TRUE/FALSE | n/a | n/a | Shared: `variance-replicate.R:40-44`, `:62-70`. Own copy in `.glm_replicate_vcov()` `glm.R:392`, `:429-432`. Latent corr ignores the flag and uses `mse = TRUE` (`analysis-corr-latent.R:1522`, `:1612`). | n/a |
| `scale` / `rscales` | n/a | n/a | Every replicate cell reads `vars$scale` and `vars$rscales %||% rep(1, R)`: means `analysis-means-helpers.R:233-234`, totals `analysis-totals-helpers.R:180-181`, freqs `analysis-freqs-helpers.R:146-147`, ratios `analysis-ratios-helpers.R:66-67`, variance `analysis-variance-helpers.R:284-285`, covariance `analysis-covariance-helpers.R:373-374`, corr `variance-replicate.R:237-238`, latent `analysis-corr-latent.R:1442-1443`, glm `glm.R:373-374`, joint `analysis-helpers.R:1300-1305`. | n/a |
| Calibration (route 2) | Projection only in means, totals, freqs cells (and in ratios and quantiles through them). No projection in get_variance, get_covariance, get_corr, survey_glm (and so get_diffs, get_t_test, get_pairwise, get_anova). df reduction only in get_means. | n/a | `survey_replicate` has a `@calibration` slot (`core-classes.R:778`), but no replicate cell projects. | n/a |
| Zero weights | Main weight 0 refused: taylor `core-classes.R:615-624`, replicate `:837-846`, two-phase `:1074-1083`. Replicate columns may hold 0. Main weight 0 allowed only on `survey_nonprob` (`core-classes.R:1531-1551`), so routes 5-6 are the only routes where a zero-weight row reaches a cell. | | | |

## get_means

Entry `analysis-means.R:104`. Dispatcher `.mean_cell()`
`analysis-means-helpers.R:403`. Domain vector `.mean_domain_vec()`
`analysis-means-helpers.R:28`.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.taylor_mean_cell()` `analysis-means-helpers.R:58` (Hajek mean `:87`). | Influence `:91-93`, `compute_se = FALSE` (`analysis-means.R:239`), then `.taylor_se_step()` `analysis-helpers.R:1488` -> `.joint_vcov()` -> `.svy_recvar()`; SE from its diagonal via `.taylor_cell_se()`. | t with `df = Inf` (normal), `analysis-means.R:166`, `.add_variance_cols()` `analysis-helpers.R:1019`. |
| 2 | Same cell. | Same, plus projection `analysis-means-helpers.R:94`. | t with per-cell df = `.degf_taylor()` over the cell rows minus the calibration rank (`:117-140`); warning `surveycore_warning_zero_df_after_calibration` when `<= 0`. Used at `analysis-means.R:286-289`, stored as `.survey_result` df `:343-349`, and as a `df` column `:304-306`. |
| 3 | `.replicate_mean_cell()` `analysis-means-helpers.R:177`. | Per-replicate means `:208-211` -> `.svy_rep_var()` `:231`; joint `.joint_rep()` -> `.svy_rep_vcov()` at attach. | Normal (`df = Inf`). |
| 4 | `.twophase_mean_cell()` `analysis-means-helpers.R:270` (weights `w1/pi2`, phase-2 rows). | Influence `:304` -> `.twophasevar()` `:307`. No joint: `vcov()` off-diagonals NA. | Normal. |
| 5 | `.calibrated_mean_cell()` `analysis-means-helpers.R:337`. | Own HT formula `:366-370`. No joint. | Normal. |
| 6 | `.replicate_mean_cell()` (same as 3) `analysis-means-helpers.R:425`. | Same as 3, plus `.nonprob_rep_na_warn()` `:216-229`. | Normal. |

Options:

- `variance` (se, var, cv, ci, moe, deff): shared `.add_variance_cols()`.
  `deff` uses `se_srs` from each cell (`analysis-means-helpers.R:143-149`,
  `:241-247`, `:312-318`, `:374-379`).
- `conf_level`: shared, `analysis-helpers.R:1019`.
- `na.rm`: shared `.mean_domain_vec()`; also passed to
  `.build_group_combos()`.
- `n_weighted`: column only (`analysis-means.R:309-311`).
- `min_cell_n`: own warning `analysis-means.R:269-281`.
- `decimals`, `name_style`, `label_values`, `label_vars`: output only.

Edge cases:

- Domain: shared `.apply_domain()`; out-of-domain rows carry 0 in the
  influence (`analysis-means-helpers.R:91`).
- `group` with 1 and 2 variables: shared `.build_group_combos()` /
  `.match_group_combo()` (`analysis-means.R:193-229`).
- NA in outcome, `na.rm = TRUE`: shared `.mean_domain_vec()`.
- NA in outcome, `na.rm = FALSE`: NA rows stay in the domain; the mean is
  NA and `.taylor_cell_se()` takes its non-finite path
  (`analysis-helpers.R:1418-1433`). Not traced to the final SE value on
  routes 3-6.
- All-NA outcome: no own check. `n_d == 0` returns an NA row in each cell
  (`analysis-means-helpers.R:74-83`, `:188-197`, `:287-295`, `:344-352`).
- NA in group: shared `.build_group_combos()`.
- Zero weights (routes 5-6 only): own code in each cell; the row counts in
  `n`; `N_d <= 0` gives an NA row (`:74`, `:188`); route 5 has no `N_d`
  check (`:344`).
- Empty domain: NA row, as all-NA.
- One-row domain: route 5 se = 0 and se_srs = NA (`:368-379`); routes 1-4
  se_srs = 0 (`:144-149`).
- Single-level group: own warning copy `analysis-means.R:169-190`.
- Factor with unused levels (group): `.build_group_combos()` uses observed
  values only (`analysis-helpers.R:285`).
- Logical or character outcome: refused by `.check_numeric_variable()`
  (`utils.R:122`). haven-labelled outcome: class stripped at construction
  (`utils.R:203`, `core-constructors.R:221`), then numeric.

## get_totals

Entry `analysis-totals.R:120`. Dispatcher `.total_cell()`
`analysis-totals-helpers.R:374`.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.taylor_total_cell()` `analysis-totals-helpers.R:31`. | Influence `w*y` `:69-72` -> `.taylor_se_step()` -> `.svy_recvar()`. | Normal, `analysis-totals.R:201`. |
| 2 | Same. | Same, plus projection `:73`. | Normal. No calibration df reduction (get_means has one). |
| 3 | `.replicate_total_cell()` `:125`. | `:158` -> `.svy_rep_var()` `:178`. | Normal. |
| 4 | `.twophase_total_cell()` `:218`. | `:256` -> `.twophasevar()` `:259`. No joint. | Normal. |
| 5 | `.calibrated_total_cell()` `:296`. | Own full-sample HT formula `:331-335`. No joint. | Normal. |
| 6 | `.replicate_total_cell()` `:396`. | As 3, plus `.nonprob_rep_na_warn()` `:163-176`. | Normal. |

Options:

- `x = NULL`: population size mode, own code: `y = 1`, domain without NA
  filter (`analysis-totals.R:316-318`; cells `:43-46`, `:130-132`,
  `:230-231`, `:315-317`).
- Categorical `x` (factor or character): own code, one 0/1 indicator column
  per level, then the numeric cell path (`analysis-totals.R:244-286`); `n`
  and `n_weighted` per level `:335-344`.
- `variance`, `conf_level`, `n_weighted`, `min_cell_n`, `na.rm`: as
  get_means.

Edge cases:

- All-NA categorical `x`: own checks `analysis-totals.R:246-269`
  (`surveycore_error_all_na` with `na.rm = FALSE`, warning
  `surveycore_warning_all_na_totals` with `na.rm = TRUE`). Numeric all-NA:
  no own check; cells return NA.
- Factor with unused levels: shared `.get_levels()`.
- One-row domain route 5: finite variance `T^2` (`:325-335`), se_srs NA
  (`:339-344`).
- Zero weights: as get_means.
- Logical `x`: refused, own check `analysis-totals.R:184-195`. Character
  accepted as categorical.
- Single-level group: own warning copy `analysis-totals.R:204-225`.

## get_freqs

Entry `analysis-freqs.R:131`. Dispatcher `.freq_cell()`
`analysis-freqs-helpers.R:373`, routed by `ctx` flags, not by class, for
routes 1-3, 5, 6.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.taylor_freq_cell()` `analysis-freqs-helpers.R:29` (ratio `Y/N_d`). | Influence `num - p*denom` `:54-56` -> `.taylor_se_step()` `analysis-freqs.R:412`. | Normal, Wald, symmetric (`analysis-freqs.R:179`). |
| 2 | Same. | Same, plus projection `:57`. | Normal. No df reduction. |
| 3 | `.replicate_freq_cell()` `:93`. | `.freq_rep_total()` `:184`, denominators once per group (`analysis-freqs.R:360-362`) -> `.svy_rep_var()` `:144`. | Normal. |
| 4 | `.twophase_freq_cell()` `:201`. | `:236` -> `.twophasevar()` `:239`. No joint. | Normal. |
| 5 | `.calibrated_freq_group()` `:270` once per group, `.calibrated_freq_cell()` `:302`. | Own HT formula `:326-329`. No joint. | Normal. |
| 6 | `.replicate_freq_cell()` (as 3). | As 3, plus `.nonprob_rep_na_warn()` `:129-142`. | Normal. |

Options:

- Several `x` variables: own long-format code (`names_to`, `values_to`),
  `analysis-freqs.R:287`, `:445-459`; mixed-preface warning `:217-246`.
- `na.rm = FALSE`: NA becomes a level (`analysis-helpers.R:1145-1146`) and
  the denominator keeps NA rows (`analysis-freqs.R:352-356`).
- `variance` default `NULL` (no uncertainty columns).
- Others as get_means.

Edge cases:

- All-NA `x`: own code, abort with `na.rm = FALSE` (`analysis-freqs.R:296-309`),
  warning and 0 rows with `na.rm = TRUE` (`:314-325`).
- Single-level group: own warning copy, with a separate "no non-NA levels"
  text (`analysis-freqs.R:185-214`).
- Factor with unused levels: shared `.get_levels()`.
- Logical, character, numeric `x`: all accepted; levels from `sort(unique())`
  (`analysis-helpers.R:1152`). haven-labelled: stripped at construction;
  value labels shown through `.value_label_map()` `analysis-helpers.R:1196`.
- One-row group route 5: se = 0, se_srs = NA (`analysis-freqs-helpers.R:325`,
  `:333-334`).

## get_ratios

Entry `analysis-ratios.R:108`. No class dispatcher of its own: it calls
`.total_cell()` twice, then picks the SE path on `ctx$replicate`
(`analysis-ratios.R:354`).

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.total_cell()` for denominator (`analysis-ratios.R:295`, with its own SE call) and numerator (`:339`); ratio `:348`. | `.delta_ratio_cell()` `analysis-ratios-helpers.R:122`: `z = y - R x` -> `.total_cell()` -> `.taylor_total_cell()` (`compute_se = FALSE`); own stacked SE step `analysis-ratios.R:401-416` -> `.taylor_cell_se()` / `abs(total_x)`; joint `.joint_vcov()` `:415`. | Normal, `analysis-ratios.R:204`. |
| 2 | Same. | Same; projection applied inside `.taylor_total_cell()` (`analysis-totals-helpers.R:73`). | Normal. No df reduction. |
| 3 | Same two `.total_cell()` calls (replicate cells). | Own: `.replicate_ratio_cell()` `analysis-ratios-helpers.R:24` -> per-replicate ratios `:59-61` -> `.svy_rep_var()` `:64`. | Normal. |
| 4 | Same (two-phase cells). | `.delta_ratio_cell()` -> `.twophase_total_cell()` (`compute_se = TRUE`) -> `.twophasevar()`. No joint. | Normal. |
| 5 | Same (route-5 cells, SRS warning). | `.delta_ratio_cell()` -> `.calibrated_total_cell()` on `z`. No joint. | Normal. |
| 6 | Same (replicate cells). | `.replicate_ratio_cell()` as 3. No `.nonprob_rep_na_warn()`: NA replicate ratios are dropped silently by `.svy_rep_var()` (`variance-replicate.R:28-38`), and all NA aborts with `surveycore_error_all_replicates_na`. | Normal. |

Options: as get_means. `na.rm = TRUE` drops rows with NA in either
variable (`analysis-ratios.R:277-290`).

Edge cases:

- Zero denominator total: own abort `surveycore_error_ratio_zero_denominator`
  (`analysis-ratios.R:306-320`).
- Empty cell, or NA with `na.rm = FALSE`: own NA row (`:323-336`).
- `n` counts rows with both values non-NA, also when `na.rm = FALSE`
  (`:277-278`).
- Logical or character: refused (`:189-200`).
- Single-level group: own warning copy `:207-228`.

## get_quantiles

Entry `analysis-quantiles.R:117`. Per cell `.quantile_woodruff_cell()`
`analysis-quantiles-helpers.R:115`. Quantile rule `.wtd_qs()`
`analysis-quantiles-helpers.R:46` (vendored `survey:::qs`, `qrule_math`).
Weights `.get_quantile_weights()` `:73`. The SE of the CDF proportion comes
from `.mean_cell()` called without `ctx` (`:154`), so the Taylor cell runs
its own `.svy_recvar()` call.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.wtd_qs()` on domain rows. | `.mean_cell()` -> `.taylor_mean_cell()` on `I(y <= q)`. | Woodruff, t with `df = .degf(design, rows)` over the cell's non-NA rows (`analysis-quantiles.R:278`, `analysis-quantiles-helpers.R:172-177`). |
| 2 | Same. | Same, with projection (`analysis-means-helpers.R:94`). | Woodruff, t with `.degf()`; the calibration df reduction from `.taylor_mean_cell()` is not used. |
| 3 | Same. | `.replicate_mean_cell()`. | Woodruff, t with `.degf()` = rank of the replicate weights minus 1 (`analysis-helpers.R:1094-1102`). |
| 4 | Same, weights `w1/pi2`; domain restricted to phase-2 rows (`analysis-quantiles.R:203-205`). | `.twophase_mean_cell()`. | Woodruff, t with phase-2 clusters minus strata (`analysis-helpers.R:1103-1117`). |
| 5 | Same. | `.calibrated_mean_cell()`. | Woodruff, normal (`.degf()` is Inf, `analysis-helpers.R:1118-1119`). |
| 6 | Same. | `.replicate_mean_cell()` with NA-replicate warning. | Woodruff, normal (`.degf()` Inf: the nonprob branch). |

Options:

- `probs`: own check `analysis-quantiles.R:157-174`; labels `:245`.
- `variance`: own code `:344-386`. `se = (ci_high - ci_low) / (2 t)`
  (`analysis-quantiles-helpers.R:177`). `deff` is always NA (`:384`).
- Quantile CI method: Woodruff only. No `interval.type` or `qrule`
  argument.
- `conf_level`: Woodruff `analysis-quantiles-helpers.R:172`.

Edge cases:

- `na.rm = FALSE` with NA in the cell: own NA row (`analysis-quantiles.R:289-299`).
- All-NA or empty cell: NA row, no warning
  (`analysis-quantiles-helpers.R:127-137`).
- Zero weights (route 5-6): pass into `.wtd_qs()`; counted in `n`.
- Single-level group: own warning copy `analysis-quantiles.R:208-229`.
- Logical or character: refused (`:195`).
- `confint()`: symmetric t interval. `.survey_result` df is the Woodruff df
  on routes 1, 2, 4 (`:439-445`); routes 3, 5, 6 keep `Inf`. On route 3 the
  `ci_low`/`ci_high` columns use a finite df, so `confint()` does not match
  them. On every route `confint()` is symmetric and the Woodruff columns are
  not.

## get_variance

Entry `analysis-variance.R:120`. Dispatcher `.variance_cell()`
`analysis-variance-helpers.R:498`. Score `.score_variance()` `:38`
(Kish factor `n_d/(n_d-1)`, active rows need `w > 0`).

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.taylor_variance_cell()` `:126`. | Influence `:162`, buffered; `.variance_flush_se()` `analysis-helpers.R:1464` -> `.taylor_cell_se()` (`analysis-variance.R:343-360`). | Normal, `analysis-variance.R:184`. |
| 2 | Same. | Same. No calibration projection. | Normal. |
| 3 | `.replicate_variance_cell()` `:198`. | Per-replicate variance `:249-264` -> `.svy_rep_var()` `:282`. | Normal. |
| 4 | `.twophase_variance_cell()` `:326`. | `:371-378` -> `.twophasevar()`. | Normal. |
| 5 | `.nonprob_variance_cell()` `:421`. | Own HT formula `:460-464`. | Normal. |
| 6 | `.replicate_variance_cell()` `:507`. | As 3, plus `.nonprob_rep_na_warn()` `:268-280`. | Normal. |

No joint covariance. The result has no `.survey_result` attribute
(`analysis-variance.R:458-465`), so `coef()`, `vcov()`, `SE()` and
`confint()` abort with `surveycore_error_result_method_unsupported`.

Options:

- `na_handling` (`pairwise`, `listwise`): own code `analysis-variance.R:160`,
  `:239-248`, `:285-293`. Only acts with `na.rm = TRUE`.
- `na.rm = FALSE`: own override, NaN estimate when the cell holds any NA;
  `n` is the active-row count (`:303-312`). The cell still joins the stacked
  SE call, so lonely-PSU `fail` can abort (`analysis-helpers.R:1457`).
- Several `x` variables: own loop `:262`.

Edge cases:

- All-NA: own warning `surveycore_warning_variance_all_na` (`:318-323`,
  `:363-376`).
- One row: NaN and `surveycore_warning_variance_insufficient_n`
  (`analysis-variance-helpers.R:145-153`, `analysis-variance.R:377-390`).
- Zero weights: excluded from `n` and from the estimate by
  `.score_variance()` (`analysis-variance-helpers.R:40`). Other functions
  count them.
- Constant variable: snap to 0 (`:88-89`, `:258-259`).
- Single-level group: own warning copy `analysis-variance.R:187-208`.
- Logical or character: refused (`:178-180`).

## get_covariance

Entry `analysis-covariance.R:145`. Dispatcher `.covariance_pair_result()`
`analysis-covariance-helpers.R:568`. Score `.score_covariance()` `:51`.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.covariance_pair_taylor()` `:193`. | Influence `:241`, buffered; `.variance_flush_se()` (`analysis-covariance.R:436-482`). | Normal, `analysis-covariance.R:242`. |
| 2 | Same. | Same. No calibration projection. | Normal. |
| 3 | `.covariance_pair_replicate()` `:272`. | `:329-351` -> `.svy_rep_var()` `:371`. | Normal. |
| 4 | `.covariance_pair_twophase()` `:406`. | `.twophasevar()` `:459`. | Normal. |
| 5 | `.covariance_pair_nonprob()` `:491`. | Own HT formula `:533-537`. | Normal. |
| 6 | `.covariance_pair_replicate()` `:584`. | As 3, plus `.nonprob_rep_na_warn()` `:353-369`. | Normal. |

No `.attach_joint_vcov()` call, so `vcov()` returns the diagonal from the
`se` column with NA off-diagonals and `surveycore_warning_vcov_incomplete`
(`analysis-methods-coef-vcov.R:447-484`).

Options:

- `redundant`, `diagonal`: own row expansion `analysis-covariance.R:328-357`.
- `deff`: SRS reference `.se_srs_cov()` `analysis-covariance-helpers.R:158`;
  own 0/0 override to 0 (`analysis-covariance.R:617-625`).
- `na.rm = FALSE`: own override as get_variance (`:418-432`).

Edge cases:

- Non-numeric `x`: dropped with `surveycore_warning_covariance_non_numeric`
  (`:207-225`); fewer than 2 numeric: abort (`:194-204`, `:227-238`).
- All-NA pair, one-row pair: own warnings (`:485-528`).
- Zero weights: excluded by `.score_covariance()` (`:53-56`).
- Single-level group: own warning copy `:271-292`.

## get_corr

Entry `analysis-corr.R:268`. `method = "pearson"` and the latent methods
take different code from the pair loop on (`analysis-corr.R:461`).

### Pearson

Dispatcher `.corr_vcov_pair()` `analysis-corr-helpers.R:20`, then
`.corr_pair_result()` `:136` (delta method on `b / sqrt(a c)`).

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.vcov_pair_taylor()` `variance-taylor.R:390`. | Own 3-column influence `:436-438` -> own `.build_cluster_matrices()` and `.svy_recvar()` `:441-452`. Not the stacked SE step. | CI: Fisher z with `qnorm` (`analysis-corr.R:774-776`). `statistic`, `df`, `p_value`: SRS t test `r sqrt(n-2)/sqrt(1-r^2)` on `n - 2` df (`:695-704`), which ignores the design SE. |
| 2 | Same. | Same. No calibration projection. | Same. |
| 3 | `.vcov_pair_replicate()` `variance-replicate.R:177`. | Loop over replicates `:221-235` -> `.svy_rep_vcov()` `:283`. | Same. |
| 4 | `.vcov_pair_twophase()` `variance-twophase.R:531`. | Six `.twophasevar()` calls and the polarization identity `:597-609`. | Same. |
| 5 | `.vcov_pair_calibrated()` `analysis-corr-helpers.R:64`. | Own `n/(n-1) crossprod()` `:111-112`. | Same. |
| 6 | `.vcov_pair_replicate()` (`analysis-corr-helpers.R:29`). | As 3, with `.nonprob_rep_na_warn()` `variance-replicate.R:246-266`. | Same. |

### Polychoric and polyserial

Pair function `.corr_latent_pair()` `analysis-corr-latent.R:1647`. Routes 4
and 5 abort with `surveycore_error_polychoric_design_unsupported`
(`:1657-1692`).

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `.corr_polychoric_mle()` `:624` or `.corr_polyserial_mle()` `:893`. | `.corr_numerical_influence()` `:1288` (one refit per active row, relative weight perturbation `:1184`, `:1327`) -> `.corr_taylor_variance_latent()` `:1372` -> `.svy_recvar()` on `w * IF` (`:1391`). | Fisher z, normal; `df = NA`; Wald z p-value (`analysis-corr.R:680-694`), `.corr_fisher_ci()` `:1056`. |
| 2 | Same. | Same. No calibration projection. | Same. |
| 3 | Same. | `.corr_replicate_variance_latent()` `:1430`: refit per replicate -> `.svy_rep_var()` with `mse = TRUE` fixed (`:1518-1524`). | Same. |
| 4 | Abort. | | |
| 5 | Abort. | | |
| 6 | Same as 3 (`:1959-1970`). | Same as 3. | Same. |

Options:

- `format = "wide"`: own matrix build `.corr_build_matrix_col_vecs()`
  `analysis-corr-helpers.R:199`; result has no `.survey_result`, so the
  result methods abort (`analysis-methods-coef-vcov.R:50-70`).
- `redundant`, `diagonal`: own (`analysis-corr.R:582-596`); diagonal row
  `r = 1`, `se = 0` (`:640-657`).
- `variance`: own copy of the column code `:740-791`.
- `confint()`: symmetric t. Routes 1, 2, 4 store `.degf(design)` over the
  whole domain, not per group (`:834-843`); others `Inf`. The `ci_low` /
  `ci_high` columns are Fisher z with `qnorm`, so `confint()` does not match
  them on any route.

Edge cases:

- Non-numeric with Pearson: dropped with warning (`:323-341`).
- `n < 2` or zero variance: NA (`analysis-corr-helpers.R:143-151`).
- Latent: unordered factor warning, zero-count level warning, boundary
  warning (`analysis-corr-latent.R:1739-1774`, `:1863-1914`, `:2004-2039`).
- Single-level group: own warning copy `analysis-corr.R:400-421`.

## get_effective_n

Entry `analysis-effective-n.R:116`.

| Route | `method = "kish"` | `method = "deff"` |
|---|---|---|
| 1, 2, 3, 5, 6 | `.get_analysis_weights()` `:17` (main weight) -> `.kish_effective_n()` `:7`. No variance. | Calls `get_means(variance = "deff")` (`:317-325`); `n_eff = n / deff` (`:329-333`). All variance comes from get_means routes. |
| 4 | Weights `w1/pi2`, domain restricted to phase-2 rows (`:207-210`). | As above (get_means route 4). |

Options: `method` (own branch `:247`, `:315`); `x` ignored with a message
for Kish (`:197-199`); `na.rm` drops NA group rows and NA two-phase weights
(`:266-269`).

Edge cases: zero weights count in `n` for Kish (`:266-272`). No
`.survey_result`; the result methods abort. Single-level group: own warning
copy `:213-234`.

## survey_glm and survey_glm_fit

Entry `glm.R:689`. Fit: `stats::glm()` on in-domain rows with design
weights (`glm.R:880-890`, `:1005-1023`); two-phase fits on phase-2 rows
only with `w1/pi2` (`:884-888`, `.get_glm_weights()` `:208`). Variance
dispatcher `.glm_vcov_dispatch()` `:314`. Score `.glm_score()` `:157`.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| 1 | `stats::glm()`. | Sandwich: bread `cov.unscaled` (`:315`), meat `.taylor_var_score_matrix()` `:252` -> `.svy_recvar()`. | `.degf()` over fitted rows (`:1111-1120`, `.glm_degrees_of_freedom()` `:507`); CI t with `degf - (p - 1)` (`.glm_confint()` `utils.R:151`). |
| 2 | Same. | Same. No calibration projection. | Same; no calibration df reduction. |
| 3 | Same. | `.glm_replicate_vcov()` `:365`: refit per replicate on the same rows; non-converged replicate gets zero deviation with `surveycore_warning_glm_convergence` (`:413-424`). | `.degf()` over in-domain rows before the NA drop (`:1111-1113`). |
| 4 | Same, phase-2 rows. | `.twophase_var_score_matrix()` `:276`: `p` diagonal and `p(p-1)/2` polarization `.twophasevar()` calls. | `.degf()` phase-2 clusters minus strata. |
| 5 | Same. | `.glm_calibrated_vcov()` `:461`, own SRS sandwich with `n = nrow(data)`. | Inf. |
| 6 | Same. | `.glm_replicate_vcov()`. | Inf. |

Options: `family` (passed to `stats::glm()`; binomial and quasibinomial
suppress glm warnings and check separation, `:997-999`, `:1049-1062`);
`na.action` (`na.fail` pre-check `:963-994`); `quiet` (`:1019`,
`:1082-1093`); `formula` versus `response`/`predictors` (`:737-781`).

Methods (`glm-methods.R`): `coef` `:234`, `vcov` `:244` (returns `@vcov`),
`confint` `:320` -> `.glm_confint()`; `summary` p-values on
`degf - (p-1)` df (`:118-120`). `clean()` `glm-clean.R:360` uses the same
`.glm_confint()` (`:438`) and df (`:441-443`).

Edge cases: empty domain aborts `surveycore_error_empty_domain`
(`glm.R:892-903`); singular matrix aborts (`:1038-1046`); groups on the
design are ignored with a warning (`:719-730`); unused factor levels are
dropped by `stats::glm()`'s model frame (not surveycore code).

## get_diffs

Entry `analysis-diffs.R:160`. Builds `x ~ treats [* group] [+ covariates]`
(`:374-387`) and calls `survey_glm()` (`:391`). All variance is survey_glm
routes.

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| all | No group, no covariates, gaussian or `scale = "link"`: coefficients through `clean()` (`.extract_clean_estimates()` `analysis-diffs-helpers.R:62`). Otherwise `marginaleffects::avg_slopes()` / `avg_predictions()` (`.extract_me_estimates()` `:135`), choice at `analysis-diffs.R:399-402`. | survey_glm route (see above). marginaleffects reads `vcov` through `get_vcov.survey_glm_fit()` `glm-marginaleffects.R:58`. | t with `fit@degf - (p - 1)` in both paths (`glm-clean.R:438-443`; `analysis-diffs-helpers.R:145`). `confint()` uses `fit@degf` without `- (p - 1)` (`analysis-diffs.R:609-617`), so it does not match the `ci_low`/`ci_high` columns. |

Options: `scale`, `covariates`, `group`, `ref_level` (`:336-355`),
`pval_adj` (`.build_diffs_output()` `analysis-diffs-helpers.R:316`),
`show_means`, `show_pct_change`, `show_favorability` (`analysis-diffs.R:499-529`),
`alpha`; `variance` limited to `se`, `ci` (`:207`).

Edge cases: `treats` coerced to factor with a warning (`:277-284`); one
level aborts (`:289-299`); `n` per level counts domain rows by `treats` and
group, NA `x` included (`analysis-diffs-helpers.R:438-448`); route 4
`n_weighted` falls back to the row count because `design@variables$weights`
is NULL on two-phase designs (`analysis-diffs.R:427`,
`analysis-diffs-helpers.R:371-378`).

## get_t_test

Entry `analysis-t-test.R:103`. Per group: sets the domain column to the
group mask (`:318`) and fits `x ~ by` with `survey_glm()` (`:324-328`).

| Route | Estimate path | Variance path | df / CI |
|---|---|---|---|
| all | Slope of the fit (`:348-363`). | survey_glm route; `se = sqrt(V[2, 2])` (`:351`). | t with `fit@degf - 1` (`:353-359`). Route 3 df counts NA rows (`:315-317`). Routes 5-6: `Inf`. |

Options: `variance` limited to `se`, `ci`; `conf_level`.

Edge cases:

- `na.rm` is validated (`:137-144`) but not used: NA rows are always
  dropped (`:247-249`), and group combos always use `na.rm = TRUE`
  (`:224`).
- Empty `by` level: abort `surveycore_error_by_empty_cell` (`:258-291`).
- Not exactly 2 levels: abort (`:331-345`).
- Unused factor levels: `droplevels()` (`:256`, `:319-322`).
- Logical or character `by`: coerced with a warning (`:191-212`). Non-numeric
  `x`: abort (`:163-174`).
- No `.survey_result`; the result methods abort on purpose
  (`analysis-methods-coef-vcov.R:29-46`).

## get_pairwise

Entry `analysis-t-test.R:664`. For each pair of active levels it sets the
domain to the pair's rows (`:815-816`) and calls `get_t_test()` (`:825`).
All estimate, variance and df code is get_t_test's.

Own code: active levels by `tabulate()` (`:783-797`; NA `x` not excluded
here); `pval_adj` per group stratum (`:871-888`); labels (`:852-866`).

## get_anova

Entry `glm-anova-dispatch.R:89`. Three inputs: a fit (`.get_anova_single()`
`glm-anova.R:648`), a list of fits (`.anova_dispatch_list()`
`glm-anova-dispatch.R:214`), or a design (`.anova_dispatch_design()` `:396`,
which calls `survey_glm()`). Per term `.reg_term_test()` `glm-anova.R:86`.

| Route | Wald | LRT (Rao-Scott working LRT) | df |
|---|---|---|---|
| all | `beta' V^-1 beta` from the fit's `@vcov` (`glm-anova.R:167-185`), so the variance is the survey_glm route. | Refit without the term (`.refit_drop_terms()` `:27`), deviances on rescaled weights (`:228-297`), eigenvalues of `V0^-1 V` (`:316-347`), saddlepoint `.pchisqsum_sad()` / `.pFsum_sad()` (`variance-vendored-saddlepoint.R:79`, `:123`). | `ddf = degf - (p - 1)` (`glm-anova.R:149-152`); `Inf` on routes 5-6. |

Route detail: the LRT weight mean reads `design@variables$weights`
(`:228-238`); on route 4 that is NULL, so it falls back to
`mean(model@weights)`. Not traced whether this matches `survey` on two-phase
designs.

Options: `method`, `test`, `null` (Wald only, `:687-699`), `tolerance`
(`:319-331`), sequential mode `.anova_sequential()` `:392` (refits for both
methods), comparison mode `.anova_compare()` `:441`.

## Result methods (coef, vcov, SE, confint)

File `analysis-methods-coef-vcov.R`. Preconditions
`.check_result_preconditions()` `:27`.

- `coef.survey_result()` `:350`: the estimate column, named by
  `.build_coef_names()` `:138`.
- `vcov.survey_result()` `:419`: the stored `.vcov` matrix when present
  (`:437-444`), else `se^2` on the diagonal with NA off-diagonals and a
  warning (`:447-484`); all NA when no `se` column (`:447-451`).
- `SE.survey_result()` `:517`: `sqrt(diag(vcov()))`.
- `confint.survey_result()` `:567`: symmetric t with `.survey_result$df`
  per row.

Which results have what:

| Function | `.survey_result` | `.vcov` stored | `confint()` matches the CI columns |
|---|---|---|---|
| get_means | yes | routes 1-3, 6 | yes (route 2 per-cell df) |
| get_totals | yes | routes 1-3, 6 | yes |
| get_freqs | yes | routes 1-3, 6 | yes |
| get_ratios | yes | routes 1-3, 6 | yes |
| get_quantiles | yes | no | no (Woodruff is asymmetric; route 3 df differs) |
| get_covariance | yes | no | yes |
| get_corr long | yes | no | no (Fisher z versus symmetric t) |
| get_corr wide | no (abort) | | |
| get_variance | no (abort) | | |
| get_effective_n | no (abort) | | |
| get_diffs | yes | no | no (df `degf` versus `degf - (p - 1)`) |
| get_t_test, get_pairwise | abort on purpose | | |

## Findings for the test phase

These come from reading only. Each needs a run before it counts as a
defect.

1. Calibration (route 2) reaches only means, totals, freqs, ratios and
   quantiles. get_variance, get_covariance, get_corr, survey_glm and the
   four functions built on survey_glm give uncalibrated Taylor SEs on a
   calibrated design. The df reduction exists in get_means only; get_totals,
   get_freqs, get_ratios use `Inf` and get_quantiles uses `.degf()`.
2. Latent Taylor variance multiplies the perturbation influence by `w`
   (`analysis-corr-latent.R:1391`). The perturbation is relative
   (`w_i (1 + eps)`, `:1184`, `:1327`), so the influence already carries one
   factor of `w_i`. With weights far from 1 the SE may scale with the
   weights. An oracle with constant weights of, for example, 1000 would show
   it.
3. Latent replicate variance fixes `mse = TRUE`
   (`analysis-corr-latent.R:1522`), whatever the design's `mse`.
4. Pearson `p_value` and `statistic` use the SRS t test on `n - 2` df
   (`analysis-corr.R:695-704`), not the design SE.
5. `get_t_test(na.rm = FALSE)` behaves as `na.rm = TRUE`.
6. get_ratios on route 6 has no NA-replicate warning, unlike every other
   replicate cell.
7. Two-phase approx phase-2 FPC is read with `as.integer(fpc2)`
   (`variance-twophase.R:254`). An `fpc2` given as fractions would become 0.
   `.compute_phase2_probs()` accepts fractions (`:464`).
8. Two-phase phase-1 approx ignores the lonely-PSU option; a one-PSU
   stratum always adds 0 (`variance-twophase.R:176-178`).
9. `.degf()` on two-phase counts unique `ids2` values over all strata
   (`analysis-helpers.R:1107-1108`), not within each stratum.
10. The single-level group warning is copied into nine functions. One test
    per copy is needed, or the copies should be one helper.
