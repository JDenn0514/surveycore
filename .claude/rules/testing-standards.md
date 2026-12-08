# Testing standards

`tests/testthat/test-source-conventions.R` fails on `describe()`. CI and
gate 2 fail below 95% line coverage and on any snapshot mismatch.

## Structure

- `R/x.R` maps to `tests/testthat/test-x.R` where a same-name file exists.
  Large source files may split across several test files.
- One observable behaviour per `test_that()`. The title is a present-tense
  claim: "rejects data frames with 0 rows", not "validates input".
- `skip_if_not_installed()` goes inside the block that needs it, never at
  file level.

## Coverage

- Test every export for the happy path, every typed error class, and edge
  cases: boundaries, `NA`, empty inputs, single-row inputs.
- Reach private helpers through the public API. Test one directly only when
  the public API cannot reach a material branch.
- `# nocov` needs an explanatory comment on the line before it. Acceptable:
  a defensive branch the public API cannot reach, a platform path, a
  documented non-goal. Never use it to skip a hard-to-trigger error.

## Assertions

- User-facing constructor errors: `expect_error(class = )` plus
  `expect_snapshot(error = TRUE)`. S7 validator errors: `class =` only.
- Accept a snapshot change only after `testthat::snapshot_review()`, one
  diff at a time. Never a blind `snapshot_accept()`.
- Capture warnings with `expect_warning(result <- fn(...), class = )`. Do
  not add new `withCallingHandlers()` or `tryCatch()` to tests.
- `expect_identical()` for strings, names, `NULL`, `NA`, integers and list
  structure. `expect_equal()` for any computed number.

## Test data

- Unit tests use the seeded generator in `tests/testthat/helper-test-data.R`.
- Real datasets are for numerical checks against a reference only.
- Build edge-case data inline in the test. Never add a generator parameter
  for an edge case.

Worked examples: `.claude/references/testing-detail.md`.
