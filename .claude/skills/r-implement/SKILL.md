---
name: r-implement
description: >
  The default way to make a surveycore code change: direct work in this
  session, with no planner or builder agent. Also fixes a CI failure after a commit-and-pr
  "CI Failure — Handoff to r-implement" block. Trigger on a bug fix, a new
  argument, error class, test, doc or refactor the user asks for, on "CI is
  failing" or "fix the CI failure". A statistical change adds one review
  pass (.claude/rules/github-strategy.md).
---

# r-implement

Pick the mode first.

- **CI fix**: the user gives a "CI Failure — Handoff to r-implement" block,
  or says CI is failing.
- **Direct change**: any other change. A statistical change also follows
  "Direct work plus one review pass" in `.claude/rules/github-strategy.md`.

## CI fix

1. Read the handoff block. Find the job (OS and R version), the step, and
   the exact error.
2. Reproduce it locally with the command that matches the step:
   `Rscript -e "devtools::test()"` or `Rscript -e "devtools::check()"`.
   When it does not reproduce, report what you see. Do not guess.
3. Fix it. Then run the same command again.
4. After 3 failed attempts on the same failure, stop. Report the exact
   error, what you tried, and why it still fails.
5. When it passes, tell the user: "Fixed. Re-invoke `/commit-and-pr`. It
   pushes the fix and resumes CI monitoring."

## Direct change

1. Run `git branch --show-current`. On `main` or `develop`, propose a
   branch from `develop` with a prefix from
   `.claude/rules/github-strategy.md`, and wait for a yes.
2. When the request leaves a behaviour choice open, ask the user. Record
   the answer in the changelog entry.
3. For a bug, write a failing test that shows the defect first. Run it and
   make sure it fails for the right reason.
4. Make the change and its tests. Run the changed test files, then the fast
   loop (`Rscript .claude/scripts/test-fast.R`).
5. Run `Rscript -e 'devtools::document()'` after a roxygen change.
6. Write `changelog/{type}-{slug}.md`. Put the release note there, not in
   `NEWS.md`.
7. Run `bash .claude/scripts/run-gates.sh <log-dir> --tests`, with the
   log directory in the scratchpad. Apply the 3-attempt stop rule above.
8. Tell the user to run `/commit-and-pr`.
