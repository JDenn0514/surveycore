# R package conventions

Checks that enforce these rules: `tests/testthat/test-source-conventions.R`
(no `@importFrom`, no `globalVariables()`), gate 1 of
`.claude/scripts/run-gates.sh` and the test-coverage CI job (`man/` and
`NAMESPACE` in sync with roxygen), CI and gate 5 when it runs
(`R CMD check`, which also runs every example).

## Imports and exports

- Call every external function with `::`. Never edit `NAMESPACE` by hand.
- Export user-facing functions and S7 class objects only. No re-exports
  (no pipe, no tidy-select helpers).
- `Imports` entries carry minimum versions (`cli (>= 3.6.0)`), never exact
  pins.
- `haven` is in Suggests. Read label attributes with base R
  (`attr(col, "label", exact = TRUE)`), never `haven::var_label()`. Guard
  any `haven::` call with `.haven_available()`.

## Documentation

- Every export has `@return` and runnable `@examples`. No `\dontrun{}`.
  An example that calls an Imports package needs `library(pkg)` first.
- Write a fuller `@param` for an argument that interacts with others, has a
  non-obvious `NULL`, has value constraints, or is survey-specific (`nest`,
  `fpc`, `type`).
- `@family` names in use: `accessors`, `analysis`, `collections`,
  `constructors`, `conversion`, `metadata`.
- Internal helpers: a one-liner gets no roxygen; a complex one gets
  `@keywords internal` and `@noRd`.
- Run `devtools::document()` before you commit a roxygen change. Commit
  `NAMESPACE` and `man/` with the source.
- Guard a vignette chunk that needs an optional package with
  `eval = requireNamespace("pkg", quietly = TRUE)`.

## Package check hygiene

`R CMD check` must give 0 errors, 0 warnings, and no NOTE outside these two:

- `no visible binding for global variable 'X'` (tidy-select bare names).
  Accept it; do not silence it with `globalVariables()` or `.data$`.
- `checking CRAN incoming feasibility`.

CI runs `R CMD check --as-cran --no-manual`. Gate 5 runs it with
`--no-tests`, only when `man/`, `NAMESPACE`, `DESCRIPTION`, `vignettes/` or
`inst/` change. Neither counts NOTEs, so read them.
