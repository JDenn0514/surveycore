# Changelog: fix/replicate-degf-rank

**Branch:** `fix/replicate-degf-rank`
**Status:** Complete
**Date:** 2026-12-10
**Issue:** #399

## Summary

Closes #399. `.degf()` gave `R - 1` for a `survey_replicate` design, where
`R` is the number of replicate weight columns. By the owner's decision it now
matches `survey::degf()`: `qr(w, tol = 1e-5)$rank - 1`, where `w` is the
replicate weight matrix over the rows that enter the estimate. surveycore
stores combined replicate weights, so `w` is what
`weights(design, "analysis")` returns in `survey`.

The two rules agree when the replicate weights have full column rank over
those rows. They differ when columns are duplicated or collinear, when a BRR
Hadamard matrix is padded, and when a domain, a group or the `na.rm` drop
leaves fewer rows than replicates or makes replicates coincide. In those
cases the old df was too large, and t critical values, CIs and p-values were
too narrow.

## Which rows count

`survey` takes `degf()` again on every reduced design, so the rows differ by
caller. surveycore follows each:

- `get_quantiles()`: the rows in the domain and the group, without the rows
  that miss the outcome, as `svyquantile(na.rm = TRUE)` inside `svyby()` on
  a `subset()` design.
- `survey_glm()`, and so `get_t_test()`, `get_pairwise()`, `get_diffs()` and
  `get_anova()`: the rows in the domain, including the rows that the model
  drops for a missing value. `svyglm.svyrep.design` takes `degf(design)`
  before it drops the NA rows. That is a quirk of `survey`:
  `svyglm.survey.design` (Taylor) drops the NA rows first. This change
  matches the quirk for replicate designs and leaves the Taylor and two-phase
  rule (complete cases, #326) as it was. With a JK1 design of 12 PSUs where
  every row of one PSU misses the outcome, `svyttest()` reports 10 df; a df
  over complete cases would report 9.
- `get_t_test()` now sets the fit's domain to the group rows and lets
  `survey_glm()` drop the NA rows. Before, it set the domain to the complete
  cases. Only the replicate df moves; the estimate, the SE and the Taylor and
  two-phase df are unchanged.
- `get_corr()` does not call `.degf()` for a replicate design and is
  unchanged.

A replicate column that holds `NA`, `NaN` or `Inf` in the rows is left out of
the rank. The constructor accepts such values and `survey::svrepdesign()`
refuses them, so there is no `survey` result to match. `.svy_rep_var()`
drops a replicate whose estimate is `NA` and keeps every row, so the df
drops the column too. The review pass found that the first version dropped
the rows instead: one all-`NA` column of 20 then cut the df from 19 to 1
while the variance still used 19 replicates.

The floor of 1 stays. `survey` can return a df of 0 or less (rank 1, or no
rows); surveycore returns 1, as it does for Taylor and two-phase designs.

## Files Modified

- `R/analysis-helpers.R` — the replicate branch of `.degf()` uses the rank
  over `rows`; roxygen corrected
- `R/glm.R` — `survey_glm()` passes the in-domain rows to the df for a
  replicate design; `@param degf` and the helper comment corrected
- `R/analysis-t-test.R` — `get_t_test()` sets the fit domain to the group
  rows, not the complete cases
- `man/survey_glm_fit.Rd` — regenerated
- `tests/testthat/test-degf-replicate.R` — new: 31 oracle blocks against
  `survey`. 28 come from the frozen probes T6 and T6E of the agent-text
  ablation study; 3 cover the NA-outcome case for `get_t_test()`,
  `get_pairwise()` and `survey_glm()`
- `tests/testthat/test-analysis-helpers.R` — the block that pinned "rows are
  ignored" now pins "only the rows supplied count"; three new blocks for a
  duplicated column, for non-finite replicate weights and for no rows
- `archive/nonprob-bootstrap-variance/spec-methods-review-nonprob-bootstrap-variance.md`
  — correction note on the wrong `ncol(repweights) - 1` claim

## Release note

- The degrees of freedom of a replicate design now match `survey::degf()`:
  the rank of the replicate weights over the rows in the estimate, minus 1,
  in place of the number of replicates minus 1 (#399). CIs and p-values from
  `get_quantiles()`, `survey_glm()`, `get_t_test()`, `get_pairwise()`,
  `get_diffs()` and `get_anova()` widen when the replicate weights are rank
  deficient over those rows. Full-rank designs are unchanged.
