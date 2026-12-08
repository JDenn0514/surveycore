# R package conventions: worked examples

The rules are in `.claude/rules/r-package-conventions.md`. This file
shows how to apply them. Read it when you write roxygen and the rule tables do not make the
form clear. `tests/testthat/test-source-conventions.R` checks the import
rules (no `@importFrom`, no `globalVariables()`) automatically.

## `@param`: how much to write

Write one sentence for a plain argument:

```r
#' @param data A data.frame.
#' @param label A character string.
```

Write more for an argument with a constraint, a non-obvious `NULL`, or an
interaction with another argument. `@param nest` of `as_survey()` in
`R/core-constructors.R` is the model:

```r
#' @param nest Logical. If `TRUE`, PSU IDs are treated as nested within
#'   strata — i.e., the same ID value in two different strata refers to two
#'   distinct PSUs. Set `nest = TRUE` when PSU IDs are not globally unique
#'   (e.g., NHANES, where PSU IDs restart from 1 in each stratum). Requires
#'   `strata` to be specified. Default `FALSE`.
```

Survey arguments such as `ids`, `weights`, `strata`, `fpc`, `nest`, `type`
and `scale` get the longer form. Read the constructors' roxygen in
`R/core-constructors.R` before you document a new one.

## `@return`

```r
#' @return A `survey_taylor` object.
#' @return A character string, or `NULL` if not set.
#' @return The modified object, invisibly.
```

## `@examples`

Examples run during `R CMD check`. When an example is slow, use a small
inline data set in place of `\dontrun{}`:

```r
#' @examples
#' df <- data.frame(y = rnorm(10), w = runif(10, 0.5, 2))
#' d <- as_survey(df, weights = w)
```

## Internal helpers

```r
# A one-liner gets no roxygen.
.get_col <- function(x, col) x[[col]]

# A complex helper gets roxygen but no .Rd file.
#' Validate the design structure
#'
#' @param x A survey design object.
#' @return Invisibly, `TRUE` on success.
#' @keywords internal
#' @noRd
.validate_design <- function(x) { ... }
```

## `@family` names

The package uses six families: `accessors`, `analysis`, `collections`,
`constructors`, `conversion` and `metadata`. Use one of these. Run
`grep -rh "@family" R/` to see the current set.

## `@seealso`

In the current source, these functions carry `@seealso`:

- The constructors link to the other constructors.
- Each `extract_*()` function links to its `set_*()` function, and each
  `set_*()` function links back.
- Each S7 class links to its constructor.

## Version bounds

Give each `Imports` entry a lower bound: the oldest version that has the
feature you need. See `DESCRIPTION` for the current bounds. Never pin an
exact version.

`devtools::document()` writes `Config/roxygen2/version` in `DESCRIPTION`.
Do not set it by hand. Commit the change when it appears.

## Before you commit a roxygen change

- Run `Rscript -e 'devtools::document()'`.
- Commit `NAMESPACE` and `man/` with the source.
- Give each export `@return` and a `@family` tag.
- Make each `@examples` block runnable.
- Add a new export to `_pkgdown.yml`. pkgdown fails when an export is
  missing from the reference index.
