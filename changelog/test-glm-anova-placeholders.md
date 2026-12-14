# Changelog: test/glm-anova-placeholders

**Branch:** `test/glm-anova-placeholders`
**Status:** Complete
**Date:** 2026-12-13
**Issue:** #382

## Summary

The two placeholder blocks in `tests/testthat/test-glm-anova.R` held only a
bare `skip()`, so they skipped on every machine. This PR removes both.

A-20 was a guard in `.refit_drop_terms()` that aborted with
`surveycore_error_domain_mismatch` when the domain column differed between
the full fit and the reduced refit. The refit uses the full fit's own design
object (`model@design`), so the check compared one column with itself and no
public route could reach it. The guard, its placeholder test and its row in
`plans/error-messages.md` are removed. No other code in `R/` used the class.

A-13 now has a real test. `tolerance` is a user argument and `rcond()` is
never above 1, so `get_anova(fit, tolerance = 2)` forces the singular-V0
branch. The test fits `y1 ~ grp` (a factor with three or more levels, so V0
is a matrix) and asserts `surveycore_warning_singular_v0`, a finite p-value,
and a p-value equal to the default path's. V0 is well conditioned there, so
its pseudoinverse equals its inverse.

## Files Modified

- `R/glm-anova.R` — `.refit_drop_terms()` loses the A-20 guard and returns
  the refit directly.
- `tests/testthat/test-glm-anova.R` — the A-20 placeholder is deleted; the
  A-13 placeholder is replaced by a real block; the block titled "runs
  without A-20" is retitled "runs on a domain-filtered design"; the header
  comment names rows A-2..A-19.
- `plans/error-messages.md` — row A-20 is deleted and the test-file map
  names A-7..A-19.

## Changes

- Remove the unreachable `surveycore_error_domain_mismatch` guard from
  `.refit_drop_terms()`.
- Replace the A-13 placeholder with a test that reaches the singular-V0
  branch and the pseudoinverse.

## Release note

None. No user-visible behaviour changes: the removed error could not fire.

## Verification

- `devtools::test(filter = "^glm-anova$")`: 0 failures, 0 skips.
- Full suite (`devtools::test()`, R 4.6.1, Windows): 0 failures, 2 skips
  (was 4), 105 warnings. The new block raises only the warning it asserts.
  The local count moves by one between runs in files this PR does not touch
  (`test-glm-marginaleffects.R`, `test-analysis-diffs-numerical.R`), because
  some warnings fire once per test process.
- A separate commit runs `air format` on `test-glm-anova.R`. It reflows one
  older `expect_true()` call and changes no code.
