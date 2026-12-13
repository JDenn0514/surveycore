# surveycore code style

Checks enforce most of the style. Read a failing check; do not restate it.

- `tests/testthat/test-source-conventions.R`: `class =` on every
  `cli_abort()` and `cli_warn()`, the `surveycore_error_` and
  `surveycore_warning_` prefixes, every class listed in
  `plans/error-messages.md`, no bare `stop()`, no `@importFrom` or
  `globalVariables()`, no string class tests, no `describe()`.
- `.github/workflows/lint.yaml`: `air format --check` and `lintr` (the
  repo `.lintr`) on the files a PR changes. Gate 0 of
  `.claude/scripts/run-gates.sh` runs the same checks before the push.
  `air` is a CLI here
  (`air format <files>`), not an R package. Keep reformat-only commits
  apart from functional changes.

## S7

- `@data` and `@metadata` have exported accessors (`survey_data()`,
  `survey_metadata()`). Other properties use `@` in internal code. Never
  show `@` in user-facing docs or examples.
- Class definitions and validators live in `R/core-classes.R`, print and
  summary methods in `R/methods-print.R`, conversion methods in
  `R/methods-conversion.R`. Put `# Class defined in R/core-classes.R` above
  each `S7::method()` registration.
- Test membership with `S7::S7_inherits(x, survey_taylor)`: the class
  object, never a string and never `is()`.
- Every constructor sets every `@variables` key. Use `NULL` for "not
  specified"; code tests `is.null(x@variables$key)`.
- Dispatch: extend a generic that another package owns with
  `S7::method(generic, class)`. For a generic surveycore owns, write a plain
  function with an `S7::S7_inherits()` check. `UseMethod()` cannot dispatch
  on S7 objects, because S7 class names carry a `surveycore::` prefix.

## Errors and warnings

```r
cli::cli_abort(
  c(
    "x" = "What went wrong (declarative, the object is the subject).",
    "i" = "Context or diagnosis (declarative, the system is the subject).",
    "v" = "How to fix it (imperative)."
  ),
  class = "surveycore_error_{condition}"
)
```

- A new class: add its row to `plans/error-messages.md` first, then use it,
  then add an `expect_error(class = )` test.
- Never address the user ("You must ...").

## Functions

- Setters, `update_design()` and print methods return `invisible(x)`.
  Constructors, extractors and `get_*()` return visibly. Internal
  validators return `invisible(TRUE)`.
- Argument order: `x` or `data` first, then required arguments before
  optional ones (tidy-select before scalar), then `...`, then named-only
  control arguments such as `.id` and `.if_missing_var`.
- Exception: a unified per-variable metadata setter puts `...` right after
  `x`: `set_var_label(x, ..., variable = NULL, label = NULL)`.
- Internal helpers are `.`-prefixed. Define a helper in the one file that
  uses it. Move it to `R/utils.R` in the PR that adds a second caller.
- Use rlang patterns over `deparse()`.
