# surveycore

surveycore is the base package of the surveyverse
(`../survey-standards/ECOSYSTEM.md`): S7 survey design objects, a metadata
system, and vendored variance code. The API is stable; add to it without
breaking changes.

## Checks

These checks enforce the mechanical rules. Read a failing check; do not
restate its rule in prose.

- `tests/testthat/test-source-conventions.R`: error and warning classes,
  `plans/error-messages.md` rows, no bare `stop()`, imports, class tests,
  `describe()`.
- `.claude/scripts/run-gates.sh`: `air`, `lintr` on changed lines and the
  changelog entry (the checks of `lint.yaml`), document drift,
  `check_pkgdown()`, the
  full suite with `--tests`, and `R CMD check` when `man/`, `NAMESPACE`,
  `DESCRIPTION`, `vignettes/` or `inst/` change.
- `.github/workflows/test-coverage.yaml`: tests, the 95% coverage floor,
  the warning count against `.claude/scripts/warning-baseline`, document
  drift. `R-CMD-check.yaml`: `R CMD check` on ubuntu and Windows; macOS
  only on pushes to `develop` and `main` and on PRs into `main`.
- `.github/workflows/lint.yaml`: `air` and `lintr` on changed files; PR base
  branch, branch prefix and Conventional Commit title; on PRs into
  `develop`, a new `changelog/{type}-{slug}.md` and no `NEWS.md` change.

## Design rules

- Never drop or silently rename a design variable. Warn when the weight
  column changes.
- Prefer `gss_2024` for new examples. Unit tests use `make_survey_data()`.

## Git

- PRs target `develop` unless the user says otherwise.
- When the user asks for a plain push, run `git push` only. Do not start
  the commit-and-PR skill.

## History

Each shipped feature has a directory in `archive/` (`ls archive/`). Before
you change an area, read that directory's `decisions*.md` first, then its
`README.md` if one exists. `git log` has the PR numbers.
