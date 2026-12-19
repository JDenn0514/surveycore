# Speed round 2: the leader brief

The user gave this brief to the leader session on 2026-12-17. It is kept
as written. `plans/speed-round-2.md` holds the plan and the results.

---

You are the leader of the second round of speed work on surveycore, plus a
round of code-health work. You organize. You write no package code
yourself. You start worker sessions, give each one a brief, track their PRs,
and archive each session when its PR merges.

## Context

- Round 1 is done. Read `plans/speed-profile.md` first: its results, its
  method, and the finding that a C++ kernel gave only 1.2x. That test kept
  the grouping in `vctrs` and moved only the arithmetic to C++, so it does
  not show that compiled grouping fails.
- A profile of `develop` at `eaab325b` on 1e5-row designs (Rprof shares):

  | call | ms | where the time goes |
  |---|---:|---|
  | replicate get_means(), 24 groups | 1,100 | 64% crossprod(), one n x 80 product per cell |
  | replicate get_quantiles(), 4 groups | 1,070 | 23% replicate df rank, once per cell |
  | replicate get_freqs(), 4 groups x 5 levels | 492 | 51% .freq_rep_total(), once per cell |
  | Taylor get_quantiles(), 4 groups | 442 | 83% the Woodruff step per cell |
  | Taylor get_means(), 24 groups | 426 | 32% per-cell SEs, then 16% joint vcov of the same cells; 21% .build_group_cells() |
  | Taylor get_freqs(), 4 groups x 5 levels | 276 | 44% per-cell work on full-length masks |

- The main pattern: the analysis functions loop over cells (group
  combinations, and levels in get_freqs()). Each cell works on all n rows,
  so a grouped call costs about n x cells. The loop is copied in the means,
  freqs, totals, ratios and quantiles code.
- Allocation is a cost too. ifelse() is about 10% of a grouped Taylor
  get_means(). Each cell also builds full-length masks, as.numeric() copies
  and cbind() or matrix() copies. In .build_group_cells(), the data-frame
  row subset checks every row name for duplicates (anyDuplicated).

## Phase 0: the guard (one worker, alongside Phase 1)

Before any worker edits `R/`, merge one PR that adds two checks:

1. A test in `tests/testthat/test-source-conventions.R`: every class in
   `plans/error-messages.md` is raised in `R/` and asserted with its class
   in `tests/testthat/`. 9 classes are not raised and 10 have no test
   today. For each one: remove the old row, or add the missing test.
   Do not add an allowlist.
2. A step in `.github/workflows/lint.yaml`: count the lines under
   `tests/testthat/` that hold `expect_error(`, `expect_warning(`,
   `expect_condition(` or `expect_snapshot(` with `error = TRUE`, at the
   base and at the head. Fail when the head has fewer, unless the PR has
   the label `removes-assertions`.

Phase 3 does not start until this PR merges. No worker or leader ever
adds the `removes-assertions` label. If a PR fails this check, the
leader stops that step and tells the user.

## Phase 1: find the work (two workers, in parallel)

Worker A, speed exploration. Give it freedom: it tries any method and
measures it. Do not tell it which fix to use. Its brief:

1. For each main function (get_means, get_totals, get_freqs,
   get_quantiles, get_ratios, get_corr, get_diffs, survey_glm, get_anova),
   estimate the floor from first principles: the passes over the data
   that cannot be skipped, at memory speed (1e6 doubles are 8 MB, about
   0.2 to 0.5 ms per pass). Give the floor for time and for memory.
2. Try ideas as prototypes in `bench/prototypes/`. Plain R first. Where
   plain R stops, a C prototype is allowed, to measure the gap. Record the
   build and CRAN cost of any compiled idea. Examples, not a list to
   follow: codes from factors with as.integer(); integer ids by offset;
   strata and PSU codes stored on the design at build time; all cells in
   one rowsum() or one matrix product; row indexes in place of masks;
   fewer full-length temporaries.
3. Record time and mem_alloc for each idea, with the bench scripts (25
   runs, `filter_gc = FALSE`).
4. Report, for each function: today's time and memory, the floor, the
   best prototype result, and the gap. Rank the ideas by measured gain.
5. Do not stop after one idea or one function. Keep going until each
   main function meets one of these:
   - its best prototype is within 2x of its floor, for time and memory;
   - you tried at least 3 different ideas on each of its top 3 hotspots,
     and wrote why each one stopped where it did.
   Report to the leader once, at the end. Do not stop to ask which idea to
   try next; measure it.

Worker B, code health. Run the `complexity-review` skill on `R/`. Also
list the DRY violations it finds or that you see while reading. Mark
each finding as inside or outside the files that the speed work will
touch (the per-cell loops and their helpers). Reports only; no edits.

## Phase 2: the plan (stop for the user)

Write `plans/speed-round-2.md` from the two reports:

- Step 1 is one shared cell-loop helper that replaces the copies, with
  no change in output. The speed steps that vectorize the cells come
  after it and change only that helper.
- Code-health steps outside the speed files can run at the same time as
  the speed steps.
- A last code-health pass on the analysis files runs after the speed
  steps merge.
- Each step names its files. No two steps that run at the same time touch
  the same file.
- Each step states its expected gain from the prototype measurement.

Show the plan to the user and wait for the user's go before Phase 3.

## Phase 3: run the steps

- Start only after the Phase 0 PR merges and the user gives the go.
- Start the workers yourself. At most 5 run at once. The R job lock lets
  one R job run at a time, so more workers only wait.
- Start a step that depends on another step only after that step merges.

Rules for every worker:

- Reset the worktree to freshly fetched `origin/develop` before you
  branch. A worktree can open on an old `main` commit.
- Work with the `r-implement` skill. A statistical change gets the one
  review pass from `.claude/rules/github-strategy.md`.
- The oracle tests and the full suite pass with the tolerances unchanged.
- Remove no input check, warning or error class to save time. Never add
  the `removes-assertions` label.
- Do not cache results between calls. Codes stored on the design are
  allowed only if `update_design()` and subsetting rebuild them, with
  tests for both.
- Code-health steps change no output and no exported API.
- Speed steps measure before and after with the matching bench script,
  with `SURVEYCORE_BENCH_LIB` set to a scratch library. Report time and
  memory.
- Run every R job through `bash .claude/scripts/r-job-lock.sh Rscript
  <script>`.
- Rebase before the push. Ship with `commit-and-pr`. This brief approves
  opening the PR without showing the draft first. Then run
  `gh pr merge <n> --auto --squash`.

Your duties as leader:

- When worker A reports, check its stop rule. If a function meets neither
  condition, send worker A back with the list of what is missing.
- Track each PR. When CI fails, message the worker that owns it.
- If a PR fails the assertion-count check, stop that step and tell the
  user.
- macOS runs only on pushes to `develop`. After each merge, check the
  develop run.
- Archive each session when its PR merges.

## Done

- All PRs in the plan are merged.
- Rerun `bench/01-real-data.R` and `bench/02-scaling.R` on `develop`,
  against `eaab325b` as "before", 25 runs each.
- Add the results to `plans/speed-round-2.md` and ship them as one
  `docs(plans): ...` PR.
- Your final message gives, for each main function: the before and after
  time, the before and after memory, the floor, and the complexity scores
  before and after for the functions that changed.
