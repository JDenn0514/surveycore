# Request — nonprob-warn-once

## Intent
GitHub issue #388 (reopened 2026-12-04; its latest comment widens the scope).
A `survey_nonprob` design with no replicate weights raises
`surveycore_warning_nonprob_srs_fallback` once per cell in some analysis
functions (for example inside `.freq_cell()` in `get_freqs()`). The warning
must be raised exactly once per user-facing analysis call.

## Acceptance criteria
- Each of these functions, called once on a `survey_nonprob` design with no
  replicate weights, raises `surveycore_warning_nonprob_srs_fallback` exactly
  once, whatever the number of cells, variables or groups: `get_means()`,
  `get_totals()`, `get_freqs()`, `get_corr()`, `get_ratios()`,
  `get_quantiles()`, `get_diffs()`, `get_variance()`, `get_covariance()`,
  `survey_glm()`. Any other exported function that raises the warning today
  is in scope too.
- A user-facing call that calls another analysis function internally (for
  example `get_diffs()` calling `get_means()`) still raises exactly one copy.
- On a `survey_nonprob` design with replicate weights, and on every other
  design class, no function raises the warning (unchanged).
- The warning class and message text are unchanged.
- `plans/error-messages.md` row NB-2 lists every function that raises the
  warning.
- `NEWS.md` records the change.
- The test warning baseline in `CLAUDE.md` (369) is measured again and
  updated.

## Decided (do not reopen)
- The warning stays in the analysis functions. Moving it to
  `as_survey_nonprob()` was rejected (closed issue #391): surveywts builds
  calibrated designs with `surveycore::survey_nonprob()` directly, so a
  constructor warning never reaches those users; and the surveywts examples
  call `as_survey_nonprob(df, weights = ...)` and then
  `create_bootstrap_weights()`, so a constructor warning would be false for
  them.

## Open approach question
How a nested call stays at one warning: for example a check once at the top
of each exported function, a flag passed down to the helpers, or a dynamic
scope marker. The spec decides.

## Attachments
- GitHub issue #388 and its comments; closed issue #391 for the rejected
  alternative.
- Related: issue #389 (formatting cost of the per-cell copies).
