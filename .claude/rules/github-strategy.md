# surveycore GitHub strategy

`.github/workflows/lint.yaml` checks each PR: the base branch is `develop`
(or `develop` into `main` for a release), the branch has a prefix from the
list below, and the title is a Conventional Commit. Read a failing check;
do not restate it.

## Branches

- `main` holds releases only. `develop` is the integration branch.
- Cut feature branches from `develop` and merge them back to `develop`.
  Cut `hotfix/` from `main`.
- Prefixes: `feature/`, `fix/`, `hotfix/`, `docs/`, `test/`, `chore/`,
  `refactor/`.
- Any change to `R/`, `tests/`, vendored code or an exported function needs
  a branch and a PR.
- README and doc edits, comments, typos, `.gitignore`, `.Rbuildignore`, and
  release prep (version bump and `NEWS.md`) may go straight to `develop`.
- One PR per logical unit of work.

## Commits and merges

- Format: `{type}({scope}): {short description}`. Types: `feat`, `fix`,
  `docs`, `test`, `chore`, `refactor`. The scope names the area changed,
  for example `analysis`, `constructors`, `variance`, `conversion`,
  `metadata`, `utils`, `plans`, `ci`, `release`.
- Feature into `develop`: squash merge. The squash commit is the PR title.
- `develop` into `main`: a regular merge commit, through `/merge-main`.
- Versions: `X.Y.Z.9000` on `develop`, `X.Y.Z` on `main` after a release.

## Which workflow

- Default for any change without a statistical decision: the
  `pipeline-simplified` skill.
- A new estimator, a variance formula, a moved default, or an attached
  paper: the `pipeline-spec` skill, then `pipeline-ship`.
- A small direct fix or a CI failure: the `r-implement` skill.

Examples: `.claude/references/github-strategy-detail.md`.
