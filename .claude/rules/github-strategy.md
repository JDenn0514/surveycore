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
  Branch protection requires every check except `codecov/patch` and
  `ubuntu-latest (devel)`, so `gh pr merge <n> --auto --squash` is safe.
  Read those two after the merge; a red `codecov/patch` gets a follow-up
  PR with the missing tests.
- Put `Closes #n` in the PR body. `close-issues.yaml` closes the issue
  when the PR merges into `develop`; GitHub alone acts only on `main`.
- `develop` into `main`: a regular merge commit, through `/merge-main`.
- Versions: `X.Y.Z.9000` on `develop`, `X.Y.Z` on `main` after a release.

## Which workflow

- The default for any change and any CI failure: direct work with the
  `r-implement` skill. Offer a pipeline only where a line below says to.
- A statistical change: direct work plus one review pass (below). A
  statistical change makes a choice about an estimator, a variance formula,
  linearization, degrees of freedom, a default that moves a published
  number, or a method from a paper.
- `pipeline-simplified` runs only when the user asks for it. Offer it when
  one PR would pass about 700 hand-written lines.
- The full pipeline (`pipeline-spec`, then `pipeline-ship`) runs only when
  the user asks for it. Offer it when a paper is attached or the correct
  behaviour is still undecided.

The evidence for this split is sections 12 and 13 of
`plans/agent-text-ablation.md`. On #399, direct work passed the same probe
as the full pipeline at 8% of its cost, and one review pass found the one
defect that the pipeline avoided. `pipeline-simplified` was not measured.

## Direct work plus one review pass

1. Write down the decision the change follows (the issue and the user's
   choice) before you write code.
2. On a branch, write the change, its tests, an oracle test against
   `survey` where one applies, and the changelog entry. Run the fast loop.
3. Commit. Start one fresh `general-purpose` agent on opus. Give it the
   commit range, the issue text, the decision, and this brief: "Find real
   defects in the change: results that differ from the equivalent `survey`
   analysis, new errors on input the package accepts, and existing
   behaviour that the change breaks. Check `NA`, `Inf` and zero weights,
   empty domains and single-level groups. Show each defect with R code you
   ran and its output. Do not report style. Do not edit package files."
   Do not give it your own conclusions. This review agent is an exception
   to the global rule against subagents for review: run rv01 in section 13
   found a defect this way.
4. Run each reported defect again yourself. Fix each confirmed defect and
   add a test for it.
5. Run `.claude/scripts/run-gates.sh <log-dir> --tests`, then ship with
   `commit-and-pr`.
