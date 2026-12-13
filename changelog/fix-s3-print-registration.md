# Changelog: fix/s3-print-registration

**Branch:** `fix/s3-print-registration`
**Status:** Complete
**Date:** 2026-12-13
**Issue:** #380

## Summary

Seven S3 `print()` methods were never found by a user's `print()` call:
`survey_result`, `survey_diffs`, `survey_t_test`, `survey_pairwise`,
`survey_anova`, `survey_effective_n` and `survey_glm_summary`. A result from
`get_means()` printed as a plain tibble, without the
`# A <survey_means> [1 × 4]` header.

The cause was in the namespace. Each `S7::method(<base generic>, cls) <- fn`
line is a replacement assignment, so it also left a binding named `print`,
`summary`, `names`, `dim`, `length` or `[[` in surveycore's namespace. When R
loads a namespace, it registers each `S3method(print, ...)` entry in the S3
table of the environment where it finds `print`. It found the stray binding,
so the methods went into surveycore's own table, not base's.

`R/zzz.R` now calls `S7::S7_on_build()` at the top level, after every method
registration. This function removes the stray bindings when the package is
built. It is the method that S7 1.0.0 documents in its NEWS and in
`vignette("packages", package = "S7")`. The function does not exist before
S7 1.0.0, so the S7 minimum in `DESCRIPTION` moves from 0.1.0 to 1.0.0. The
maintainer chose that over a version check, so that every user gets the
fix.

## Files Modified

- `R/zzz.R`: a top-level `S7::S7_on_build()` call after `.onLoad()`, with a
  comment that says why it must stay at the top level and run last.
- `DESCRIPTION`: `S7 (>= 1.0.0)` in `Imports`.
- `tests/testthat/test-zzz.R`: new file, three blocks. It checks that the
  seven methods are in base's S3 methods table, that the namespace holds no
  binding for the six base generics, and that `print()` evaluated in the
  global environment shows the result header.
- `tests/testthat/_snaps/analysis-covariance.md`,
  `tests/testthat/_snaps/analysis-helpers.md`,
  `tests/testthat/_snaps/survey-collection-dispatch.md`: six snapshots gain
  the `# A <class> [n × m]` header line. Each diff adds that one line only.

## Changes

- Register the seven S3 print methods where `print()` called by a user finds
  them.
- Require S7 1.0.0 or later.

## Release note

- Results from `get_means()`, `get_diffs()`, `get_t_test()`, `get_anova()`,
  `get_effective_n()` and other analysis functions, and `summary()` of a
  `survey_glm_fit`, now print with their surveycore header. Before, the
  print methods were registered in surveycore's own namespace, and a user's
  `print()` call never found them (#380).
- surveycore now requires S7 1.0.0 or later.

## Verification

- Before the fix, all three blocks of `test-zzz.R` fail under `load_all()`.
  `getS3method(envir = globalenv())` does not show the bug there, because
  `load_all()` puts every function on the search path. The test reads base's
  S3 methods table instead.
- Installed build (`R CMD INSTALL` into a scratch library, R 4.6.1, S7
  1.0.0), in a plain `Rscript` session: no stray bindings; `getS3method()`
  from the global environment finds all seven methods; `print()` of a
  `get_means()` result shows the header. The S7 methods still dispatch:
  `print()` and `summary()` of a design, `names()` and `dim()` of a design,
  and `length()`, `names()`, `[[` and `dim()` of a `survey_collection`.
  `print()` and `summary()` of a `survey_glm_fit` are unchanged.
