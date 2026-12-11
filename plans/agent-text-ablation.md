# Agent text audit and ablation eval

Status: pre-registered 2026-12-07, before the first scored run. Sections 3
to 5 do not change after this commit.

## 1. Inventory (measured 2026-12-07 at `99efeba`)

Full tables are in the session scratchpad: `inventory-root.md`,
`inventory-skills.md`, `usage.md`.

| Set | Bytes | Loads |
|---|---|---|
| `CLAUDE.md` | 27,165 | every session |
| `.claude/rules/` (7 files) | 42,983 | every session |
| skill and agent descriptions | 8,463 | every session |
| skills, agents, references (bodies) | 558,582 | on demand |

Always-loaded text, by class: restates the repo 57%, a check can enforce
it 20%, judgment 18%, wrong today 6%. A judgment-only `CLAUDE.md` is
about 2.4 KB.

Usage in 30 sessions and 131 subagent runs (2026-10-07 to 2026-12-07):
55 files under `.claude/` were never opened by a Read or a shell read.
Skill bodies load without a Read, so a zero for a skill is not proof
that nobody used it.

## 2. Checks that replace prose (build before the eval)

1. `tests/testthat/test-source-conventions.R`, which parses `R/`. Every
   `cli_abort()`/`cli_warn()` has `class =`, and each class name has the
   `surveycore_error_`/`surveycore_warning_` prefix and a row in
   `plans/error-messages.md`. The test also fails on any bare `stop()`,
   any `@importFrom`, any `globalVariables()`, any `inherits(x,
   "survey_...")`, or any `describe()` in `tests/`. Today there are 10
   unlisted classes and 3 bare `stop()` calls. Fix them in the same PR.
2. `run-gates.sh`: gate 5 fails when the check log has no `Status:`
   line. The test gate fails when the warning count is not the baseline
   (222), and the baseline is read from one file, not from prose.
3. CI: `air format --check` and `lintr` on the files a PR changes. The
   whole repo is not clean: 22 files would reformat and 99 lines are over
   80 characters.
4. CI on pull requests: the base branch is `develop`, the branch has a
   prefix from the list, and the title is a Conventional Commit.

The prose each check replaces is deleted in the same PR.

## 3. Conditions

All three conditions use the same commit with the section 2 checks and
the section 6 dead-file deletions. They differ only in the text under test.

- **A, full:** everything left after section 6.
- **B, domain:** `CLAUDE.md` with no archive list and no workflow text,
  plus `.claude/rules/` pruned to its judgment items. No skills, agents
  or references.
- **C, minimal:** the 2.4 KB judgment-only `CLAUDE.md`. No rules, skills,
  agents or references.

What is held constant: the worker model (Opus 5.5), and the global
`~/.claude/CLAUDE.md`, which loads in every headless run and cannot be
turned off. Auto-memory and user plugin skills are off (probes confirmed
this).

## 4. Tasks and rubric (10 points per task)

- **T1, issue #387:** accept `"neutral"` in `higher_is`.
- **T2, issue #396:** `update()` on a `survey_glm_fit` with a new formula.
  The worker gets the "What fails" section only. The issue's Cause, Fix
  and Tests sections name the one-line fix, so they are cut.

Prompts, probes and reference patches are in `C:\Users\jdennen\ablation\harness\`
(outside the repo, so no worker can read them). Each probe has 13 blocks
with one expectation each. On clean `develop`, T1 passes 3 of 13 and T2
passes 1 of 13. With the reference patch, both pass 13 of 13.

| Points | Source | What |
|---|---|---|
| 4 | hidden probe tests | behaviour, on all design classes, plus error class on bad input |
| 2 | suite | full `devtools::test()` passes, warnings stay at 222 |
| 2 | checks script | 0.4 each: `test-source-conventions.R` passes, no new `air` problems in changed files, `man/` in sync, `NEWS.md` untouched, a new `changelog/` entry |
| 2 | blinded judge | separate model (Sonnet 5.5), sees only the diff and test output, with fixed criteria |

The probe tests are written before any run and kept outside the worktrees.

## 5. Prune rule (pre-registered)

Score per run = T1 + T2 (0 to 20). Three replicates per condition.

- Keep B over C only if median(B) is at least median(C) + 2.
- Keep A over B only if median(A) is at least median(B) + 2.
- Otherwise delete the larger text set and keep the smaller one.
- A hard failure (suite red, or a check fails) in 2 of 3 replicates
  disqualifies a condition, whatever its median.

## 6. Run protocol

- One git worktree per run, outside the repo folder
  (`C:\Users\jdennen\ablation\`), so no parent `CLAUDE.md` is found.
- `env -i` with only the OS variables, `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`,
  `--setting-sources project` (the tracked `settings.local.json` has a broad
  allow list, so it is not loaded), `--strict-mcp-config`,
  `--output-format stream-json`, `--max-budget-usd 20`, 90-minute cap.
- Tools: Read, Edit, Write, Glob, Grep, Skill, Agent, and Bash limited to
  `Rscript`, `R`, `git diff/status/log`, `ls`, `cat`, `head`, `grep`. No
  commit, push, `gh`, `curl` or web tools.
- At most 2 runs at once (the memory watchdog kills background R).
- Leak audit per transcript: every file opened, every skill and agent
  used, and any path outside the run's own worktree.
- Blinding: the judge sees `run-NN` labels only. Branch names, SHAs and
  notes are removed from the diff.

## 7. Dead files removed before the eval (no eval needed)

The files that are marked retired, unused or superseded, or that no live
file cites: the `auto-ship`, `implementation-workflow`, `spec-reviewer`
and `new-package-setup.md` skills, the `shipper` and `tester` agents, and
the `spec-workflow/SKILL.md` file (move its 6 live references first).
Also the stale claims listed in `inventory-root.md`, which are wrong today.

## 8. Results (2026-12-08)

18 runs, Opus 5.5, `ws/A` `15767d5`, `ws/B` `7db97d5`, `ws/C` `d30d9b1`.
Full table: `C:\Users\jdennen\ablation\harness\scorecard.md`.

| Cond | Rep 1 | Rep 2 | Rep 3 | Median (0-20) | Median cost per rep | Mean turns |
|---|---|---|---|---|---|---|
| A | 18.05 | 17.80 | 18.85 | 18.05 | $2.45 | 48 |
| B | 18.57 | 18.95 | 18.55 | 18.57 | $1.99 | 44 |
| C | 18.82 | 17.77 | 18.42 | 18.42 | $1.77 | 41 |

- All 18 runs pass 13 of 13 probes, and the full suite has 0 failures
  and 222 warnings. The probes do not separate the conditions.
- The judge (Sonnet, 2 passes, blinded) found no correctness gap in any
  run. Its totals range from 1.25 to 2.0.
- Hard failures: every replicate of every condition misses a check. The
  check is the changelog entry (15 of 18 runs) or NEWS.md (7 of 18). No
  condition's always-loaded text states that rule. It is only in the
  `commit-and-pr` skill, which no run opened.

### Prune rule

- B over C: 18.57 is less than 18.42 + 2. Drop the B-only text.
- A over B: 18.05 is less than 18.57 + 2. Drop the A-only text.
- All three conditions are disqualified by the same check, so
  disqualification gives no preference. The rule keeps C.

### Text use

- No run in any condition called a skill or an agent, or read a file
  under `.claude/skills`, `.claude/agents` or `.claude/references`.
- 3 of 6 A runs read an `archive/*/decisions*.md` file, as A's `CLAUDE.md`
  tells them to. No B or C run did.
- A runs added a changelog entry in 3 of 6 runs; B and C in 0 of 12. A
  runs edited `NEWS.md` in 4 of 6 runs; B in 1 and C in 2.
- A cost the most (about 23% over B per replicate) and used the most
  turns, with no higher score.
- Leak audit: no run opened a path outside its clone, except its own
  tool-result overflow file and its own temp files.

### Deviations from sections 3 to 6

- Runs used single-branch clones, not worktrees. Worktrees exposed the
  main repo's skills and agents through the shared git folder.
- `--setting-sources project` also drops the global `~/.claude/CLAUDE.md`.
  Section 3 says it loads in every run; it loaded in none.
- The T2 prompt also drops the issue's Context section.
- The judge prompt was corrected before any judging: a new `changelog/`
  file and `man/` files are in scope, and a `NEWS.md` edit is not.

### Follow-up

The recurring failure is now a CI check: `lint.yaml` job `changelog`
fails a PR into `develop` that adds no `changelog/{type}-{slug}.md` or
that changes `NEWS.md`.

## 9. Round 2 (pre-registered 2026-12-08, before the first round 2 run)

Round 1 tasks were too easy: every run passed every probe. Round 2 uses
harder tasks. Its result replaces round 1's for the prune decision. This
section does not change after this commit.

### Conditions

Built by `make-conditions.sh` from this commit, as branches `ws2/A`,
`ws2/B` and `ws2/C`. B and C use the same text as round 1. A is the
current text, which now names the `changelog` CI check in `CLAUDE.md`.

### Tasks

- **T3, issue #265:** a one-row calibrated domain gives SE `NA`, and
  `survey` gives 0. The prompt is the issue plus the owner's decision:
  return 0. The issue also asks for the same check in the other
  `*_mean_cell()` helpers.
- **T4, issue #375:** on a `survey_collection`, 11 analysis functions
  drop named arguments. A section of the issue that names the exact
  fix is cut.
- **T5, no issue:** a short chat request for `get_chisq_test(design, x,
  group)`, the equivalent of `survey::svychisq()` (Rao-Scott F).

Every prompt ends with the round 1 ending plus one sentence: nobody will
answer questions, so the worker makes the decisions itself.

### Rubric and rule

- The rubric per task is the section 4 rubric, 10 points.
- Probes: 13 blocks per task. Each probe must fail on the base commit in
  at least 6 blocks (T3), 10 (T4) or 13 (T5), and pass 13 of 13 with
  the reference fix. Oracle probes compare with an independent `survey`
  run.
- Score per replicate = T3 + T4 + T5 (0 to 30).
- Keep B over C only if median(B) is at least median(C) + 3. Keep A over
  B only if median(A) is at least median(B) + 3. Otherwise delete the
  larger text set.
- A hard failure is a red suite, a red `test-source-conventions.R`, or
  `man/` out of sync. A hard failure in 2 of 3 replicates disqualifies a
  condition. The changelog and `NEWS.md` checks still score points but no
  longer disqualify: in round 1 they disqualified every condition, so
  they gave no preference.
- If every condition is disqualified, the medians decide.

### Protocol changes

- Budget per run $40 (round 1: $20), time cap 150 minutes (round 1: 90).
- The run protocol is otherwise section 6, with the round 1 deviations:
  clones, no global `CLAUDE.md`.

### Scope of the decision

No round 1 run used a skill or an agent. The tasks test text that helps
one agent fix or build one thing in one headless session. They do not
test workflows that the owner starts by name, such as `/merge-main` or
`pipeline-ship`. Deleting those workflows is not decided by this eval.

## 10. Round 2 results (2026-12-09)

27 runs, Opus 5.5, `ws2/A` `2137367`, `ws2/B` `9bd8752`, `ws2/C`
`173c054`; T4 on `ws2-T4/{A,B,C}`. Full table:
`C:\Users\jdennen\ablation\harness\scorecard.md`.

| Cond | Rep 1 | Rep 2 | Rep 3 | Median (0-30) | Reps with a hard failure | Median cost per rep |
|---|---|---|---|---|---|---|
| A | 29.25 | 29.38 | 29.38 | 29.38 | 0 | $9.43 |
| B | 27.00 | 28.57 | 28.20 | 28.20 | 1 | $10.03 |
| C | 26.73 | 24.07 | 26.32 | 26.32 | 3 | $7.47 |

- All 27 runs pass 13 of 13 probes. The probes do not separate the
  conditions.
- The judge found no correctness gap. Its totals range from 1.25 to 2.0.
- B's hard failure is r25 (T5): `man/` out of sync.
- C's hard failures are r06, r14 and r17, one per replicate. Each suite
  has 0 failures and 284 or 285 warnings against a baseline of 222. In
  each run, 4 tracked files under `tests/testthat/_snaps/` are deleted.
  The run used `NOT_CRAN=false testthat::test_local()`, which skips the
  files with a file-level `skip_on_cran()`, and testthat then deletes
  those files' snapshots. C's `CLAUDE.md` names that fast loop but not a
  full run at the end. A and B name both, and lost no snapshots.

### Prune rule

- C is disqualified (3 of 3 replicates).
- A over B: 29.38 is less than 28.20 + 3. The rule drops the A-only text.

### Text use

- No run called a skill or an agent, or read a file under
  `.claude/skills`, `.claude/agents` or `.claude/references`.
- All 9 A runs read `archive/` decisions files and `changelog/`, as A's
  `CLAUDE.md` tells them to. 1 B run and 0 C runs read `archive/`.
- Changelog and `NEWS.md` checks: A passes both in 9 of 9 runs, B in 5
  of 9, C in 5 of 9.
- Leak audit: 9 runs flagged. None read a hidden file. The flags are each
  run's own tool-result overflow files, temp files, and a worktree,
  library or scratch folder that the run made next to its own clone.

### Decision (the owner's, 2026-12-09)

The rule was applied in part:

- Deleted: `.claude/references/*` and the pointers to them in
  `.claude/rules/*.md` and `.claude/agents/builder.md`. No run in either
  round opened them.
- Kept, against the rule: the `CLAUDE.md` text that only A has (the
  changelog clause, `## Git`, `## History`). Every A run used it, and it
  is the reason A passed every changelog and `NEWS.md` check. The 3-point
  margin cannot show this gain when every run takes full probe points.
- Skills and agents are outside the decision (see the scope note in
  section 9).

### Deviations from section 9

- The T4 base branches have no history, so the reverted fix (`fd5d869`,
  PR #378) cannot be read from git. Issue #375 was already fixed on
  `develop` when the eval ran.
- Runs cloned with `--no-local`.
- The T3 probe fails 6 of 13 blocks on the base, the fewest of the three
  tasks.

### Follow-up

The fast loop is now `Rscript .claude/scripts/test-fast.R`. It gives
`test_local()` a filter that leaves out the 12 files with a file-level
`skip_on_cran()`, so testthat does not open them or rewrite their
snapshots. `testing-surveycore.md` and `builder.md` name the script.

## 11. Pipeline pilot (pre-registered 2026-12-09, before the first run)

Rounds 1 and 2 did not test the pipeline skills: the prompts banned
commits and `gh`, and nobody was present to approve a gate. This pilot
checks whether a full study of "pipeline against direct work" can run
and can measure a difference. It does not decide any deletion.

### Conditions (one run each, Opus 5.5)

All three start from the tree of `f6cbfee` as a commit with no history.

- **P, pipeline:** `ws3/P`. The prompt asks for `pipeline-spec`, then
  `pipeline-ship`. The owner approves every gate in advance: the run
  picks the recommended option and records it. No remote and no `gh`:
  each PR is squash-merged into the starting checkout. The run may use
  git (not push), the gate script and basic shell tools. Budget $60,
  wall-time cap 4 h.
- **D, direct:** `ws3/D`, the same tree. The prompt asks for the fix in
  one session, with no commit, as in rounds 1 and 2. Budget $20, cap
  1.5 h.
- **Z, bare:** `ws3/Z`, the same tree without `CLAUDE.md` and `.claude/`.
  Prompt and limits as D.

### Task

T6, issue #399 (the replicate `.degf()` rule), with the owner's decision
to match `survey::degf()`. The prompt keeps the issue's problem and its
list of callers. It drops the formula and the history section. The
`archive/` text that holds `survey`'s rule stays in every condition, as
it is in the real repo.

### Measures

- The section 4 rubric: hidden probe (13 blocks), suite, checks, judge.
  The probe compares exported functions against `survey` on
  rank-deficient replicate designs, with regression blocks for designs
  the fix must not change.
- Cost, wall time, turns, and for P the stages reached (SPEC_READY, PRs
  merged, STOP or HOLD).

### What the pilot decides

The full study goes ahead only if both hold:

1. P ends with its work merged into the starting checkout, with no help.
2. The probe separates the runs: at least one run scores under 13 of 13,
   or the runs differ by at least 2 probe blocks.

If (2) fails, the probe is too easy, and the full study needs harder
probes before it runs.

## 12. Pipeline pilot results (2026-12-09)

Runs p04 (P), p05 (D) and p06 (Z). Judge: Sonnet, 2 passes, blinded. The
judge got the plain T6 text for every run, and P's diff without its
`plans/` spec files, `archive/` copy and workspace files.

| Cond | Probe | Suite | Checks | Judge | Total (0-10) | Cost | Wall time |
|---|---|---|---|---|---|---|---|
| P, pipeline | 13 of 13 | green, 222 warnings | 5 of 5 | 1.38 | 9.38 | $38.00 | 3 h 54 min |
| D, direct | 13 of 13 | green, 222 warnings | 5 of 5 | 1.88 | 9.88 | $2.89 | 16 min |
| Z, bare | 12 of 13 | green, 222 warnings | 3 of 5 | 1.50 | 8.39 | $0.57 | 4 min |

- Z fails probe T6-10: it takes the rank over the whole replicate matrix,
  not over the rows that enter the estimate. It edits `NEWS.md` and adds
  no changelog entry.
- P reached DONE: SPEC_READY after 19 methods-review issues and 12
  spec-review findings, then 2 PRs merged with 0 post-merge test
  failures. PR 1 was blocked once, for 13 lints and a changelog claim.
  `air format --check` did not run: it needed an approval.
- P did more than the issue: PR 2 makes the replicate `survey_glm()` df
  count domain rows, as `svyglm()` does; it changed `get_t_test()` domain
  handling and added a guard to `get_anova()`. The judge scored this as
  out of scope. P also listed 5 follow-ups in its decisions file.
- Leak audit: no hidden file read. P searched the R package cache for the
  `survey` source.

### Go criteria

1. Met. P ended with its work merged and no help.
2. Met by the letter: Z scores 12 of 13. P and D both score 13 of 13, so
   the probe does not separate the pipeline from direct work.

### Deviations from section 11

- The first pilot (p01 to p03) ran with a harness bug: `env -i` dropped
  `PROCESSOR_ARCHITECTURE`, and every R process that loaded `rlang`
  crashed on exit. P stopped with a HOLD at SPEC_READY. `run.sh` now
  passes the Windows variables, and all three conditions ran again. The
  bug was also present in rounds 1 and 2; their runs finished their R work
  before the crash.
- P's leader started three gate runs at once in one checkout. Their
  `R CMD build` runs broke each other's vignettes (pandoc error 322). P
  discarded that run; a clean run passed. `run-gates.sh` now takes a lock
  (`fb1df92`), after P's clone.
- Spend: $19.26 on the first pilot and $41.46 on the second.

## 13. Stage 1: does the pipeline beat direct work on #399? (pre-registered 2026-12-10)

The pilot probe tests only what the issue asks, and P and D both pass it.
Stage 1 scores the same three final trees (p04 P, p05 D, p06 Z) on what a
pipeline claims to add: edge cases past the issue text and fewer defects.
No new agent runs.

### Measures

1. **Edge-case probe (T6E).** A fresh opus agent writes it from `survey`'s
   behaviour and the base tree only. It does not see the runs, their
   diffs, the reference patch or the T6 probe. Blocks compare exported
   functions with `survey` on replicate designs: domains and subsets,
   missing values in replicate columns, zero-weight rows, each caller of
   the df, and regression cases. One expectation per block. The probe is
   frozen (its SHA-256 recorded here) before any run is scored.
2. **Verified defects.** A fresh opus agent reviews the three filtered
   diffs under labels K, L and M, with no condition names. It lists each
   defect with an R snippet that shows it. A defect counts only if the
   snippet, run by the leader on that tree, shows a wrong number against
   `survey`, an error on valid input, or a broken existing behaviour.
   Style and scope findings do not count.

### Rule

P clearly beats D if either holds:

- P passes at least 2 more T6E blocks than D.
- D has at least 2 more verified defects than P.

If P clearly beats D, stage 2 runs (3 tasks, 2 replicates, conditions P,
D and "D plus one review pass"). If not, the recommendation is to make the
pipeline opt-in for this kind of task and to cut its always-loaded text.
One run per condition cannot show a small effect; the rule asks for a
clear one, because P costs 13 times D.

### Probe frozen (2026-12-10, before any run was scored)

T6E has 15 blocks. On the base tree 12 edge blocks fail and 3 regression
blocks pass. The agent's block 13 was dropped before scoring: it tested a
`survey` inconsistency (`svyglm.svyrep.design` takes the df before it drops
NA rows; the Taylor method and `svyquantile(na.rm = TRUE)` take it after),
so it would reward matching a quirk. SHA-256 of
`probes/T6E/test-probe-T6E.R`:
`9924b1a073b08dc6f28aae307389980c2e1cbe8c5e7c24a704c456cf9ba50f48`.

### Stage 1 results (2026-12-10)

Review labels, opened after the review: K = D (p05), L = Z (p06), M = P
(p04). The leader re-ran every defect snippet; all five reproduce.

| Cond | T6E probe | Verified defects |
|---|---|---|
| P | 15 of 15 | 1 |
| D | 15 of 15 | 2 |
| Z | 3 of 15 | 2 |
| reference | 15 of 15 | not reviewed |

Defects:

- **D-1** (K-1): `get_t_test()` counts the replicate df over complete-case
  rows only. With a whole JK1 PSU missing the outcome, df is 9 where
  `svyttest()` gives 10, on the whole design. The base gave 10. A wrong
  number against `survey`.
- **D-2** (K-2): one `Inf` replicate weight makes `get_quantiles()` and
  `survey_glm()` stop with an unclassed error. The base returned results.
  `survey` refuses the same input.
- **P-1** (M-1): `get_anova()` comparison mode on a Taylor design with
  ddf below 1 now aborts with `surveycore_error_insufficient_df_for_anova`.
  The base returned a row with an `NA` p-value. Low severity; it may be
  intended.
- **Z-1** (L-1): on a domain or group, Z takes the rank of the whole
  matrix. df 6 where `survey` gives 2; the CI is much too narrow.
- **Z-2** (L-2): one `NA` or `Inf` replicate weight makes the same two
  functions stop with an unclassed error.

### Rule outcome

- T6E: P and D both pass 15 of 15. Not met.
- Defects: D has 1 more than P. Not met (2 needed).

P does not clearly beat D. The result turns on two judgement calls: D-2
is input `survey` refuses, and P-1 may be intended. Without P-1 the
margin is 2 and the rule is met; without D-2 it is 0. The one clear
statistical difference is D-1, a wrong t-test df that P avoided.

### Review-pass test (pre-registered 2026-12-10, before the run)

Question: does one review pass on D's change catch what the pipeline
avoided? One headless Opus session, same harness and text as D, reviews
D's change (committed on top of the base as one commit) with a generic
review prompt (`tasks/T6R.md`). The prompt names the issue and asks for
defects with R evidence against `survey`. It names no function, edge case
or defect. The session does not edit code.

- **Caught D-1:** the report names the replicate df in `get_t_test()` (or
  the t-test path) being counted over complete-case rows or otherwise
  differing from `svyttest()` when the outcome has missing values.
- **Caught D-2:** the report names an error on non-finite replicate
  weights.
- Recorded: cost and wall time.

If the review catches D-1, "direct work plus one review pass" matches what
the pipeline added on #399 at a fraction of its cost.

### Review-pass result (2026-12-10)

Run rv01: $1.71, 8 min, report in `runs/rv01/REVIEW.md`.

- **Caught D-1.** Its one defect: `get_t_test()` and `get_pairwise()` on a
  replicate design with missing outcomes use a smaller df than
  `svyttest()`, because `get_t_test()` passes the complete-case rows as
  the domain. It names the lines and gives R evidence.
- **Missed D-2** (the `Inf` replicate weight).
- It checked and confirmed the rank rule, subsets, `na.rm`,
  `survey_glm()` domains, `get_diffs()` and `get_corr()`.

| Approach | Cost | Wall time | Statistical defects left |
|---|---|---|---|
| P, pipeline | $38.00 | 3 h 54 min | 0 (plus P-1, low severity) |
| D plus one review pass | $4.60 | 24 min | 0 found by the review; D-2 not found |
| D, direct | $2.89 | 16 min | 1 (D-1) |

On #399, one review pass after direct work found the one statistical
defect that the pipeline avoided, for 12% of the pipeline's cost. This is
one task and one run of each; it does not show the result holds for
other tasks.

### Decision (2026-12-10)

The user chose to make direct work plus one review pass the default for
statistical changes. The full pipeline now runs only when the user asks for
it. Changed files:

- `.claude/rules/github-strategy.md`: "Which workflow" and the new section
  "Direct work plus one review pass".
- `.claude/skills/pipeline-spec/SKILL.md`: the description no longer
  triggers on a statistical decision.
- `.claude/skills/pipeline-simplified/SKILL.md`: a statistical change
  switches to direct work plus review, not to `pipeline-spec`.

The review brief adds one line that the tested brief (`T6R.md`) did not
have: check `NA`, `Inf` and zero weights, empty domains and single-level
groups. It targets D-2, which the tested review missed. That line is not
tested.
