# Code style: worked examples

The rules are in `.claude/rules/code-style.md` and
`.claude/rules/engineering-preferences.md`. This file shows how to apply
them. Read it when the rule tables do not make the application clear.

Automatic checks cover part of the style:

- `tests/testthat/test-source-conventions.R` checks condition classes,
  `@importFrom`, `globalVariables()`, bare `stop()` and string class tests.
- `.github/workflows/lint.yaml` runs `air` and `lintr` on changed files.
- `.lintr` and `.editorconfig` in the package root hold the linter and
  editor settings.

## Formatting

`air` is a command-line tool here, not an R package. Format the files you
changed:

```bash
air format R/core-constructors.R tests/testthat/test-constructors.R
air format --check R/
```

Do not adjust spacing by hand after `air` runs. When the `air` output looks
wrong, look for a syntax error. Put a reformat-only change in its own
commit.

For a long signature, break after the opening `(`, one argument per line:

```r
as_survey <- function(
  data,
  ids = NULL,
  probs = NULL,
  weights = NULL,
  strata = NULL,
  fpc = NULL,
  nest = FALSE,
  calibration = NULL
) {
```

For a long `cli_abort()` call, break the named vector across lines:

```r
cli::cli_abort(
  c(
    "x" = "Weight column {.field {weights_var}} must be numeric.",
    "i" = "Got class {.cls {class(wt_col)}}.",
    "v" = "Use {.code as.numeric({.field {weights_var}})} to convert."
  ),
  class = "surveycore_error_weights_not_numeric"
)
```

For inline markup, pluralization and progress bars, use the `cli` skill.

## S7 patterns

Each method registration carries a comment that points to the class
definition. `R/methods-print.R` shows the form:

```r
# Class defined in R/core-classes.R
S7::method(print, survey_taylor) <- function(x, ...) {
  ...
}
```

Each constructor writes every `@variables` key, with `NULL` for "not
specified". `as_survey()` in `R/core-constructors.R` writes this list:

```r
variables <- list(
  ids = ids_vars,
  weights = weights_var,
  strata = strata_var,
  fpc = fpc_vars,
  nest = isTRUE(nest),
  probs_provided = probs_provided,
  visible_vars = NULL
)
```

Code checks `is.null(x@variables$strata)`. That check is reliable only when
every key is present.

## Dispatch

```r
# Correct: extend an existing generic
S7::method(print, survey_taylor) <- function(x, ...) { ... }

# Correct: a generic that surveycore owns is a plain function
set_var_label <- function(x, ..., variable = NULL, label = NULL) {
  .check_is_survey_or_df(x, call = rlang::caller_env())
  ...
}

# Wrong: UseMethod() looks for set_var_label.surveycore::survey_base
set_var_label <- function(x, ...) UseMethod("set_var_label")

# Wrong: an S3 method is never dispatched for an S7 object
print.survey_taylor <- function(x, ...) { ... }
```

## Argument order

`as_survey_replicate()` in `R/core-constructors.R`: `data`, then the
required `weights` and `repweights`, then `type`, then optional scalars
(`rho`, `scale`, `rscales`, `fpc`, `fpctype`, `mse`, `calibration`).

Named-only control arguments go after `...`. R then requires the caller to
name them. Examples:

- `get_freqs(design, x, ..., group = NULL, names_to = "name", ...)`
- `get_corr(design, ..., .id = NULL, .if_missing_var = NULL)`, where the
  dot-prefixed arguments apply to a `survey_collection`.

## Helper placement

- A helper that one file uses goes at the top of that file. Example:
  `.replicate_fpc_column()` in `R/core-constructors.R`.
- A helper that two or more files use goes in `R/utils.R`. Example:
  `.get_design_vars_flat()`.
- When a helper gets a second call site, move it to `R/utils.R` in the
  same PR.

## Engineering preferences: how to apply them in review

1. Read for repetition first. Logic repeated in two or more functions
   becomes a shared helper. Repeated validation becomes one validator.
   Repeated test setup goes to a `helper-*.R` file. Raise it in spec
   review, not after the code exists.
2. Check each error condition and edge case in the spec against the test
   scenarios. When you are not sure an edge case needs a test, write the
   test.
3. For each design choice, ask whether the abstraction has two real call
   sites now. A layer for a future need that is not in the spec is too
   much. A contract with no boundary behaviour is too little.
4. For each boundary in the spec, ask whether the behaviour is written down
   or left for the reader to infer. All-NA inputs, zero-weight rows,
   single-level groups and empty domains occur in real survey data.
5. For each shortcut, ask whether a later PR must add the skipped part
   back.
