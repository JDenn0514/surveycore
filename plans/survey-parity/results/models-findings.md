# Model and test functions: parity with survey 4.5

Measured 2026-12-14 on `docs/survey-parity-inventory` at `14938c1`, R 4.6.1,
survey 4.5, surveytidy 0.6.2, marginaleffects installed. Every number below
comes from the scripts and result files named here.

| Family | Script | Result file | Rows |
|---|---|---|---|
| `survey_glm()` and its methods | `scripts/glm.R` | `results/glm.csv` | 12,132 |
| `get_diffs()` | `scripts/diffs.R` | `results/diffs.csv` | 7,812 |
| `get_t_test()`, `get_pairwise()` | `scripts/ttest.R` | `results/ttest.csv` | 9,665 |
| `get_anova()`, `anova.survey_glm_fit()` | `scripts/anova.R` | `results/anova.csv` | 4,454 |

The four scripts share `scripts/_models.R`. It sources `_harness.R` without
changing it and adds a long result shape (one row per number, so a cell can
compare a coefficient table, a vcov matrix and a scalar AIC in one pass), plan
helpers, and the cause labels. Every row that does not agree carries a cause
in the `note` column (`cause=...`). No non-agreeing row is unlabelled.
`scripts/models_causes.R` prints the counts; `scripts/models_unlabelled.R`
lists any unlabelled row. `PARITY_RELABEL=1 Rscript scripts/<family>.R`
re-applies the labels without measuring again.

Label key. The model scripts write labels K1 to K7 for the causes found
before them; `plans/survey-parity/causes.csv` maps every label to a cause id:
K1 = `CALCI` (calibrated CI df), K2 = `TP341`, K3 = `FPC` (#447),
K4 = `NPBOOT`, K6 = `EMPTY`, K7 = `NP443` (#443). The issues filed from this
file: G1 #453, G2 #454, G3 #455, G4 G6 G7 G8 #456, G5 #457, D2 #458,
D3 #459, T1 #460, D4 and T2 #461, A1 #462. D1 is numerical (`MEFD`, not
filed).

## What agrees

On every design key outside K2, K3, K4, K7 and the calibrated keys, and on
every domain subset that both sides can fit, these agree to the oracle
tolerances (estimate 1e-10, SE 1e-8, CI 1e-6, df exactly):

- `survey_glm()` gaussian: coefficients, SE, the full vcov, `confint()`, and
  the `summary()` t value, p-value and t df. `confint()` uses
  `qt(df = degf - p + 1)` on both sides.
- `get_diffs()` on the coefficient path (gaussian with no covariates and no
  group, any family with `scale = "link"`): estimate, SE, CI, p, with
  `ref_level`, `pval_adj`, `conf_level = 0.9` and `show_pct_change`.
- `get_t_test()` against `svyttest()`: estimate, SE, CI, t, df, p, with and
  without `group`, on every domain.
- `get_pairwise()` against one `svyttest()` per pair plus `p.adjust()`:
  holm, none and bonferroni.
- `get_anova()` LRT and Wald, F and Chisq, design form and fit form, the
  nested form `get_anova(list(fit0, fit1))`, `anova(fit1, fit0)` and the Wald
  `null =` test, on the whole sample.

**K1 does not reach the models.** On the CAL keys the model df agrees: both
sides use `degf - p + 1`, with no calibration df reduction. The calibrated
model differences are G1, a variance difference.

**K7 reaches all four families.** Every `NP_*` key stores `df = Inf` where
`svyglm()` has `degf - p + 1`, so df, p and CI differ (label K7). Point
estimates and SEs agree there.

## survey_glm() and its methods

### G1. The calibrated Taylor GLM variance skips the calibration projection

- **What differs:** SE and vcov, and through them CI, t, p. Relative SE
  difference 0.07% to 17%, median 0.5% (glm.csv). The same cause reaches
  `get_diffs()` (SE median 0.7%), `get_t_test()` and `get_pairwise()` (SE
  median 0.55%), and `get_anova()` (statistic median 0.6%, p up to 17%).
- **Cells:** `CAL_lin`, `CAL_post`, `CAL_rake`, every family, every subset.
- **Mechanism:** `.glm_vcov_dispatch()` sends a `survey_taylor` design to
  `.taylor_var_score_matrix()` with the raw score matrix. The descriptive
  path (`R/variance-taylor.R`) first calls `.maybe_apply_calibration()`. The
  GLM path does not. Adding that one call reproduces `svyglm()` to 2e-15.
- **Reading:** survey is right. Calibrated weights are random, and the
  linearised variance must use the residuals of the scores on the calibration
  variables. surveycore's own `get_means()` does this and agrees with survey
  on the same designs.

```r
source("plans/survey-parity/scripts/_harness.R")
df <- parity_frame()
p <- parity_design("CAL_post", df)
fs <- survey_glm(p$sc, y1 ~ g1 + y2)
fv <- svyglm(y1 ~ g1 + y2, p$sv)
rbind(sc = sqrt(diag(vcov(fs))), sv = SE(fv))   # y2: 0.4752 vs 0.4575
U <- surveycore:::.glm_score(fs@fit_, p$sc, NULL, rep(TRUE, nrow(df)))
U <- surveycore:::.maybe_apply_calibration(U, p$sc)
B <- summary(fs@fit_)$cov.unscaled
M <- surveycore:::.taylor_var_score_matrix(U, p$sc)
sqrt(diag(B %*% M %*% B)) / SE(fv)              # 1 to 2e-15
```

### G2. predict(se_fit = TRUE) returns the model-based SE

- **What differs:** `pred_link_se`, `pred_resp_se`. 8.7% on `T_sc` whole,
  median 11%, up to 420% (glm.csv). The fitted values agree.
- **Cells:** every design and subset (1,320 rows).
- **Mechanism:** `predict.survey_glm_fit()` calls `stats::predict.glm()` on
  the inner glm, which uses the glm's own covariance. `sqrt(diag(X V X'))`
  with `V = vcov(fit)` reproduces `predict.svyglm()` to 2e-15.
- **Reading:** survey is right. A design-based fit needs the design-based
  covariance for prediction SEs.

```r
p <- parity_design("T_sc", parity_frame())
fs <- survey_glm(p$sc, y1 ~ g1 + y2)
fv <- svyglm(y1 ~ g1 + y2, p$sv)
nd <- parity_frame()[1:6, ]
predict(fs, new_data = nd, type = "link", se_fit = TRUE)$se_fit  # 0.904 ...
SE(predict(fv, newdata = nd, type = "link", se.fit = TRUE))      # 0.925 ...
```

### G3. df.residual() returns n - p

- **What differs:** `df.residual()`: 396 against 33 on `T_sc` whole.
- **Cells:** every design except where `degf = n - 1` by chance (598 rows).
- **Mechanism:** `df.residual.survey_glm_fit()` returns `@df_residual`, the
  inner glm's `n - p`. `svyglm()` sets `df.residual` to `degf - p + 1`.
  surveycore's own `summary()` and `confint()` use `degf - p + 1`.
- **Reading:** survey is right. Tools that read `df.residual()` (broom,
  emmeans, lmtest) get the iid df and produce intervals that are too narrow.

### G4. glm() gets the raw weights: deviance and logLik scale with the weights

- **What differs:** `deviance()` is survey's times the mean weight (13.514 on
  `T_sc`, exactly `mean(wt)`). `logLik()` is the inner glm's weighted
  likelihood, returned with no warning; `logLik.svyglm()` warns "not fitted by
  maximum likelihood" and returns `-deviance / 2`, and `svrepglm` refuses
  (281 `sv_error` rows).
- **Cells:** every design (1,292 rows).
- **Mechanism:** `svyglm()` passes `weights / mean(weights)` to `glm()`;
  `survey_glm()` passes the raw weights.
- **Reading:** survey is right. A survey-weighted fit is not a likelihood
  fit, and a deviance that changes when every weight is multiplied by 10 has
  no meaning. G7 and G8 come from the same raw weights.

### G5. AIC() and BIC() are the glm likelihood criteria

- **What differs:** `AIC()`: 2986.9 against survey's design-based 2975.1 on
  `T_sc` (median relative difference 0.8%, up to 460x when the mean weight is
  large). `BIC()` likewise.
- **Mechanism:** surveycore calls `stats::AIC()` on the inner glm.
  `AIC.svyglm()` is the design-based AIC of Lumley and Scott (2015), with
  `eff.p` and `deltabar`; `BIC.svyglm()` needs a maximal model.
- **Reading:** survey is right. The glm AIC uses the sum of the raw weights
  as if it were n, so two surveycore models compared by AIC differ by a
  multiple of the mean weight.

### G6. summary()$dispersion is the glm estimate on raw weights

- **What differs:** gaussian `T_sc`: 1329.2 against 97.62 (658 rows).
- **Mechanism:** surveycore returns `summary(inner glm)$dispersion`, the
  weighted residual sum of squares over `n - p` with raw weights. survey
  returns `svyvar()` of the Pearson residuals.
- **Reading:** survey is right. surveycore's figure scales with the weights.
  It does not enter the SEs, which use the sandwich.

### G7. IRLS start and stop depend on the weight scale (numerical)

- **What differs:** binomial, quasibinomial, poisson and quasipoisson
  coefficients by about 1e-9 relative, SE by 1e-8 to 5e-6 (1,110 glm rows,
  178 anova rows, part of D1).
- **Mechanism:** the binomial `initialize` sets
  `mustart = (w * y + 0.5) / (w + 1)`, and the glm stopping rule adds 0.1 to
  the deviance; both depend on the weight scale (G4). surveycore needs 6
  iterations where `svyglm()` needs 4. With
  `control = list(epsilon = 1e-14)` on both sides the SEs agree to 2e-10.
- **Reading:** neither side is wrong at the default tolerance. It goes away
  if G4 is fixed.

### G8. Binomial IRLS diverges on raw weights where svyglm converges

- **What differs:** coefficients of order 1e14 to 1e15, SE 1e15, with
  `surveycore_warning_glm_convergence` and a false
  `surveycore_warning_perfect_separation`. `svyglm()` converges in 4
  iterations to finite values.
- **Cells:** `binom_interact` (`y3 ~ f * g1`, quasibinomial) on `TP_full`,
  `TP_approx`, `TP_simple` whole sample (mean weight 31), and `get_diffs()`
  `binom_ame` with `group = g1` or `c(g1, g2)` on `TP_approx`.
- **Reach:** the same model on `T_sc` converges with the parity weights
  (mean 13.5) and diverges when every weight is multiplied by 10, 100 or
  1000. Real survey weights are often in the hundreds or thousands, so this
  reaches ordinary use: any logistic model with sparse cells.
- **Mechanism:** G4. Plain `glm()` on the same 180 rows diverges with the raw
  weights and converges with `w / mean(w)`.
- **Reading:** survey is right. The fix is to rescale the weights before the
  `glm()` call (the coefficients do not depend on the scale), which also
  removes G4 to G7 from the deviance and the iteration path.

```r
source("plans/survey-parity/scripts/_harness.R")
df <- parity_frame()
df$wk <- df$wt * 10
s <- as_survey(df, ids = psu, strata = strata, weights = wk, nest = TRUE)
fs <- survey_glm(s, y3 ~ f * g1, family = quasibinomial())  # convergence warning
max(abs(coef(fs)))                                          # about 2e15
sv <- svydesign(ids = ~psu, strata = ~strata, weights = ~wk, data = df,
  nest = TRUE)
fv <- svyglm(y3 ~ f * g1, sv, family = quasibinomial())
max(abs(coef(fv)))                                          # about 1.2
g <- glm(y3 ~ f * g1, quasibinomial(), df, weights = wk)    # diverges
g1 <- glm(y3 ~ f * g1, quasibinomial(), df, weights = wk / mean(wk))
c(g$converged, g1$converged)                                # FALSE TRUE
```

### Other glm cells

- `dom_one` (one row): both sides refuse with the base error "contrasts can
  be applied only to factors with 2 or more levels". The surveycore error is
  untyped (no `surveycore_error_*` class), against the rule in
  `.claude/rules/code-style.md`. On the three CAL keys survey does not refuse:
  `subset()` keeps the rows at weight 0 and `svyglm()` returns an
  intercept-only fit with SE 0, which is a survey defect. The same untyped
  error appears in `get_diffs()` (`dom_one`, `grp_single`: D4),
  `get_t_test()` (`dom_one`: T2) and `get_anova()` (`dom_one`).
- `small_n` (8 rows, 2 strata): surveycore clamps the residual df to 1 with
  `surveycore_warning_insufficient_df`; survey reports df -1 and NaN p and CI.
- `constant` outcome: the slope SEs are rounding noise on both sides, so t
  and p differ. No finding.
- `binom_interact` on `TP_*` `dom_col`: one f x g1 cell is separated; both
  fits run toward infinity (coefficients near 20) and stop at different
  points.

## get_diffs()

The reference is built by hand from one `svyglm()` fit of the same model
(`y ~ treats [* group] [+ covariates]`): each difference is the weighted
average over the fitted rows of `mu(treats = k) - mu(treats = ref)`, with the
delta method on analytic derivatives and `vcov(svyglm)`, and t with svyglm's
df.residual. For a gaussian model with no covariates this is the svyglm
coefficient. For a binomial AME with no covariates it equals the difference
of the two domain means (`svyby()` plus `svycontrast()`), so the reference is
also design-based in the outcome.

### D1. The marginaleffects path uses a forward-difference Jacobian (numerical)

- **What differs:** SE by 1e-8 to 4e-6 relative, p by up to 7e-6. Gaussian
  `covariates = "y2"` on `T_sc`: SE 0.9830879 against 0.983085.
- **Cells:** every variant on the marginaleffects path (covariates, `group`,
  `scale = "ame"` on binomial): 680 rows.
- **Mechanism:** `avg_slopes()` differentiates numerically. With
  `options(marginaleffects_numDeriv = list(method = "Richardson"))` the SE
  matches the analytic value and `svyglm()` to all printed digits.
- **Reading:** survey-side reference is right. The size is below any
  reporting precision, but it fails the 1e-8 oracle tolerance, so oracle
  tests on this path need the Richardson option or a looser tolerance.

### D2. The stored df is the design df, not the residual df the p-values use

- **What differs:** `attr(result, ".survey_result")$df` is `fit@degf` (36 on
  `T_sc`); the p-values and CI columns use `degf - p + 1` (34). `confint()`
  on the result reads the stored df, so it disagrees with the result's own
  CI columns: `b - a` gives -2.306989 against `ci_low` -2.311090.
- **Cells:** every cell (1,085 rows labelled on the df output).
- **Reading:** the residual df is right; it is what `svyglm()` and
  `get_diffs()` itself use. `R/analysis-diffs.R` step 23 passes
  `fit@degf` where it means the residual df.

```r
p <- parity_design("T_sc", parity_frame())
d <- get_diffs(p$sc, y1, f, variance = c("se", "ci"), min_cell_n = 0L)
d$ci_low[2]                       # -2.311090
confint(d)["b - a", 1]            # -2.306989
attr(d, ".survey_result")$df      # 36, where the p-values use 34
```

### D3. n counts rows the model drops

- **What differs:** `n` per level. NA outcome on `T_sc`: 121 and 63 against
  107 and 54 rows in the fit. Two-phase keys: 121 and 63 against 55 and 28
  phase-2 rows.
- **Cells:** `na_y` on every edge design, every `TP_*` cell (90 rows).
- **Mechanism:** `.build_diffs_output()` counts domain rows with `treats` (and
  `group`) observed. It does not drop rows with an NA outcome or covariate,
  or the phase-1-only rows of a two-phase design.
- **Reading:** n should be the rows used in the estimate. `get_means()`
  counts rows with the outcome observed, so surveycore is not consistent with
  itself.

### D4. A single-level group raises an untyped error

`get_diffs(group = g_single)` and the one-row domain fail in
`model.matrix()` with the base "contrasts can be applied only to factors
with 2 or more levels". `get_means()` accepts a single-level group. survey
has no `get_diffs()`; the hand reference fails the same way.

## get_t_test() and get_pairwise()

### T1. get_t_test() n counts the phase-1-only rows of a two-phase design

- **What differs:** `n_a`, `n_b`: 205 and 195 against 86 and 88 phase-2 rows
  on `TP_full` whole (42 rows). The estimate, SE and t use the phase-2 rows
  correctly. The NA-outcome case is counted correctly (it agrees on every
  other design). `get_pairwise()` returns the same columns through
  `get_t_test()`.

```r
pt <- parity_design("TP_full", parity_frame())
get_t_test(pt$sc, y1, g2, min_cell_n = 0L)[, c("n_a", "n_b")]  # 205 195
table(parity_frame()$g2[parity_frame()$subset])                # 86 88
```

### T2. A one-row domain raises an untyped error

`get_t_test()` on `dom_one` raises the base contrasts error. `get_pairwise()`
refuses the same cell with the typed `surveycore_error_by_one_level`.

### Reference choice for get_pairwise()

`get_pairwise()` runs one t-test per pair on the pair's rows, so its df is
the pair's own domain df (`T_wt`: 335, 277, 182). The other common reference,
`svyglm(y ~ by)` on all levels plus `svycontrast()`, gives the same estimate
and SE but df `degf - k + 1` (397). The variant `ref_fullglm` records this
(360 rows). It is a choice, not a defect; the help page could say which df
the test uses.

## get_anova() and anova.survey_glm_fit()

### A1. On a domain, the LRT statistic and deff differ by a weight-normalisation factor

- **What differs:** `statistic` and `deff` for `method = "LRT"` on every
  domain subset, by the factor `mean(w[domain]) / mean(w)` (1.00746 on
  `dom_col`, up to 43% on other cells). The p-value agrees, because the
  statistic and the eigenvalues scale together (609 rows).
- **Mechanism:** `svyglm()` normalises the weights to mean 1 over the rows of
  the design it gets. `subset()` on a plain design drops the rows, so survey
  normalises over the domain. surveycore normalises over the full sample.
  survey is not consistent here either: on a calibrated or two-phase design
  `subset()` keeps the rows at weight 0 and survey normalises over the full
  sample, as surveycore does.
- **Reading:** a scale convention. Neither p-value is wrong. The `deff`
  column is the one a user reads as a number, and on a small domain it moves
  by the ratio of mean weights. Match survey's plain-design convention or
  document it.

```r
p <- parity_design("T_wt", parity_frame())
p <- parity_apply_domain(p, parity_subset_spec("dom_col"))
a <- get_anova(p$sc, y1 ~ g1 + y2, label_vars = FALSE)
s <- anova(svyglm(y1 ~ g1 + y2, p$sv))
a$statistic / c(s[[1]]$chisq, s[[2]]$chisq)  # 1.007462 1.007462
a$p_value - c(s[[1]]$p, s[[2]]$p)            # 0 0
```

G1 (calibrated keys) and G7 (quasibinomial) also reach `get_anova()`.

## Cells with no survey equivalent

| Cells | Nearest reference used |
|---|---|
| `NP_*`, all families | `svydesign(ids = ~1)` (`NP_wt`) or `svrepdesign()` (`NP_boot`, `NP_JK1`, `NP_JKn`) |
| `get_diffs()`, all cells | the hand reference from one `svyglm()` fit, described above |
| `get_diffs()` AME, binomial | the same; with no covariates it equals `svycontrast()` on two `svymean()` domains |
| `get_pairwise()` | `svyttest()` on `subset(by %in% pair)`, plus `p.adjust()`; `ref_fullglm` uses `svyglm()` plus `svycontrast()` |
| `AIC()`, `BIC()`, `logLik()` | `AIC.svyglm()` (dAIC), `BIC.svyglm(maximal = fit)`, `logLik.svyglm()`; the definitions differ (G4, G5) |
| `get_anova()` Chisq `ddf` | survey stores `Inf`, read as NA |
| `survey_glm()`, `get_anova()` with `group` | not applicable: neither function has a `group` argument (rows `not_applicable`) |
| `get_t_test()` `grp2` | not applicable: the group holds the `by` variable |

## Cells surveycore refuses by design

| Cell | Condition class |
|---|---|
| `zero_wt` (12 rows with weight 0), all families | `surveycore_error_weights_nonpositive`, at construction |
| `dom_empty`, glm, diffs, anova, t-test | `surveycore_error_empty_domain` (K6; survey also refuses) |
| `dom_empty`, `dom_one`, `get_pairwise()` | `surveycore_error_by_one_level` |
| `na_fail` (`na.action = na.fail` with NA outcome) | `surveycore_error_na_in_data` (survey also refuses) |
| `LONELY_fail` | `surveycore_error_lonely_psu` (survey also refuses) |
| `small_n`, df `<= 0` | not refused: clamped to 1 with `surveycore_warning_insufficient_df` |

The base contrasts error on a one-level factor (`dom_one`, `grp_single`) is a
refusal with no class; see "Other glm cells", D4 and T2.
