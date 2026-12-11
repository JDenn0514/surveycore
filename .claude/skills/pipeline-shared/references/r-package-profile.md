# R Package Profile

Gate meanings and R-specific rules that `.claude/rules/` does not hold. The leader runs the gates; the builder follows the rules; the reviewer checks them.

## Validation commands

The leader runs every gate with one foreground command, `bash .claude/scripts/run-gates.sh <log-dir> [--skip-pkgdown]`. The script header lists the gates and their logs. What each gate means:

- **Gate 1**: NAMESPACE and `man/` are byte-identical before and after `devtools::document()`. A change means the builder did not run `document()` → BLOCK.
- **Gate 2**: one covr run of the whole test suite, against the installed package. A failed test or package coverage below 95% → BLOCK. An uncovered line that the PR added → HOLD.
- **Gate 5**: `R CMD check --as-cran --no-manual --no-tests`. Gate 2 already ran the tests. An ERROR or WARNING → BLOCK.
- **Gate 6**: `pkgdown::check_pkgdown()`. An export missing from `_pkgdown.yml` → BLOCK.

Gate 2 needs covr 4.0.0 or later. covr 4.0.0 counts lines differently from 3.6.5 (96.33% against 96.66% on one tree), so measure Before and After on the same covr version.

Bring into context only `tail -25` of a gate log and `grep -E "FAIL|ERROR|WARNING|NOTE"` of it. Read a full log only to diagnose that gate's failure.

### pkgdown skip condition

The leader MAY skip gate 6 with `--skip-pkgdown` only when the PR touches none of `R/`, `NAMESPACE`, `man/`, `_pkgdown.yml` or `vignettes/`. The summary then shows gate 6 as `SKIPPED — scope`.

**No skip when exports change.** When the `NAMESPACE` diff is not empty, gate 6 runs. `R CMD check --as-cran` does not find an export missing from the `_pkgdown.yml` reference index; `check_pkgdown()` does. A skipped gate 6 on an export-changing PR once broke the pkgdown CI job.

## Pre-approved NOTEs

The list is in `.claude/rules/r-package-conventions.md` §Package check hygiene. Any other NOTE goes back to the builder. A new NOTE pattern is a reviewer STOP.

## CRAN cookbook scan

The reviewer greps the changed `.R` files for these. Each hit is a BLOCK, reported in `review.md` §Decision with file, line and violation.

| Violation | Pattern |
|---|---|
| `T`/`F` as logicals | `(?<![a-zA-Z0-9._])[TF](?![a-zA-Z0-9._])` in code |
| Hardcoded `set.seed()` in `R/` | `set\.seed\(` not behind a `seed` argument |
| Bare `print()`/`cat()` outside print/summary methods | `^\s*(print\|cat)\(` |
| Global warning suppression | `options\(warn\s*=\s*-1` |
| `installed.packages()` | `installed\.packages\(` |
| Global assignment | `<<-` |
| Unrestored state | `par\(\|options\(\|setwd\(` with no `on.exit()` in the function |
| Writing to `getwd()` or home | `getwd\|path.expand\|~` in a write call |
| More than 2 cores | `mc.cores\s*=\s*[3-9]` or `makeCluster\([3-9]` |

## Builder compliance rules

Rules not already in `.claude/rules/`:

1. Use `message()` for informational output, not `print()` or `cat()`.
2. Give any function that uses randomness a `seed = NULL` argument.
3. Restore `par()` and `options()` with `on.exit()`.
4. Use `tempdir()` for I/O and clean up with `on.exit(unlink(...))`.
5. Cap parallel workers at 2 in examples and tests.
6. Use `requireNamespace("pkg", quietly = TRUE)`, not `installed.packages()`.
7. A new export goes into the matching `contents:` block of `_pkgdown.yml`. Add `_pkgdown.yml` to the write surface.
