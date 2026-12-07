# Impact — nonprob-warn-once

## Estimated scope
- Files touched: about 12 to 20. Source: `R/analysis-corr-helpers.R`,
  `R/analysis-covariance-helpers.R`, `R/analysis-freqs-helpers.R`,
  `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`,
  `R/analysis-variance-helpers.R`, `R/glm.R`, and the exported entry points
  that call them (possibly `R/analysis-helpers.R` or `R/utils.R` for a shared
  helper). Tests that assert the warning: `helper-cell-golden.R`,
  `test-analysis-cell-equivalence.R`, `test-analysis-methods-coef-vcov.R`,
  `test-analysis-totals.R`, `test-conversion.R`, `test-glm.R`,
  `test-nonprob-bootstrap-variance.R`, plus new count tests. Docs:
  `plans/error-messages.md`, `NEWS.md`, `CLAUDE.md`.
- Exported functions added/changed: none added. Changed (warning count only):
  `get_means()`, `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`,
  `get_quantiles()`, `get_diffs()`, `get_variance()`, `get_covariance()`,
  `survey_glm()`.
- New dependencies: none
- CRAN-relevant: no

## Smallness test (criteria: pipeline-simplified/SKILL.md §Smallness criteria)
- Result: full-required
- Rationale: the change reaches more than 3 files.
