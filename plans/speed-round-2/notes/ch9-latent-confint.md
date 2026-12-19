# CH-9: latent correlation and confint

PR: https://github.com/JDenn0514/surveycore/pull/583 (branch `refactor/latent-corr-confint-helpers`, auto-merge squash). Details: `changelog/refactor-latent-corr-confint-helpers.md`.

- `R/` files changed: `R/analysis-corr-latent.R`, `R/analysis-methods-coef-vcov.R` only.
- For other workers: a 1,133-case before/after harness compared values, condition classes, messages and `conditionCall()`. It caught one trap worth knowing. Moving a `cli_abort()` into a helper needs `call = call`, and that edits the source of the enclosing `if`. A base R error raised by that `if` condition then prints a different call. Here `confint(r, parm = 0)` raises "missing value where TRUE/FALSE needed" from the df loop, so that loop stayed inline.
- Pre-existing defect, not fixed: `confint()` with `parm = 0` or a negative `parm` ends in an untyped base R error from the df check loop.
- cli_warn() records no call (conditionCall is NULL), so moving a warning into a helper is safe.
