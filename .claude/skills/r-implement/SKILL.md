---
name: r-implement
description: >
  Fixes a surveycore CI failure after a commit-and-pr "CI Failure — Handoff
  to r-implement" block, or makes a small direct code fix that has no spec.
  Trigger on "CI is failing", "fix the CI failure", or a small fix the user
  asks for outside the pipeline skills.
---

# r-implement

Pick the mode first.

- **CI fix**: the user gives a "CI Failure — Handoff to r-implement" block,
  or says CI is failing.
- **Direct fix**: a small fix in one or two functions, with no spec. A
  change with new behaviour to decide goes to `pipeline-simplified` or
  `pipeline-spec`.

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

## Direct fix

1. Run `git branch --show-current`. On `main` or `develop`, propose a
   `fix/` branch from `develop` and wait for a yes.
2. Write a failing test that shows the defect. Run it and make sure it
   fails for the right reason.
3. Fix the code. Run the test, then its whole test file.
4. Run `Rscript -e 'devtools::document()'` after a roxygen change.
5. Before you hand off, run `Rscript -e "devtools::test()"`. Apply the
   3-attempt stop rule above.
6. Tell the user to run `/commit-and-pr`.
