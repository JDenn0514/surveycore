# PR 5 — docs/nonprob-warn-once-baseline: implementation notes

## Write surface

- Modified: `CLAUDE.md` (line 59, the "Test warning baseline" paragraph). Nothing else.
- Not committed, not pushed (per brief).
- Measurement artifacts in this directory: `measure-baseline.R`, `run1.log`,
  `run1-warnings.csv`, `run2.log`, `run2-warnings.csv`, `run0-46c2b4d.log`,
  `run0-46c2b4d-warnings.csv`.

## SHAs

- Run 1 (arc base, from PR #392's description): `1c726d309971b4fa6b13c6c4f095c3ed5be0d919`,
  in a detached worktree `../surveycore-pr5-run1` (removed and pruned after).
- Run 2 (this branch, develop with PRs 1–4): `34b8382e21d1abab35b5854352b95701efb4c034`.
- `git log 1c726d3..34b8382` holds only the four arc commits (#392–#395). No
  out-of-arc commits, so the task-3 re-run rule did not apply.

## Figures

Windows 11 x64 (build 26300), R 4.6.1, testthat 3.3.2, devtools 2.5.2, no
`LANG`/`LC_ALL`, `surveytidy` 0.6.2 and `srr` installed. Same machine, 2026-12-07.

| Run | Commit | glm "contrasts dropped" | SRS fallback | AAPOR small-cell | Others | Total (WARN) |
|---|---|---|---|---|---|---|
| 1 | `1c726d3` | 120 | 104 | 80 | 22 | 326 |
| 2 | `34b8382` | 120 | 0 | 80 | 22 | 222 |

Corrected after reviewer BLOCK B-1 (see "BLOCK 1 fix"). The first
classification gave 78 / 24 in both runs.

- Both runs: FAIL 0, SKIP 4. PASS 16,719 (run 1) and 16,963 (run 2).
- Each run's four figures sum to its WARN total (script check TRUE).
- The non-SRS warnings in the two runs are the same set, message by message
  (a per-message diff of the two CSVs is empty).
- Run 1's total, 326, equals the leader's covr gate figure at the arc base.
  Run 2's total, 222, equals T4's gate figure.

## Method

`measure-baseline.R <pkg dir> <out prefix>` runs `devtools::test(pkg = )`,
walks the returned `testthat_results`, and collects every
`expectation_warning`. testthat drops the original condition class when it
records a warning, so the script classifies by message text, with whitespace
collapsed:

- glm: "contrasts dropped"
- SRS fallback: "for correct SEs". This is the "i" bullet of
  `surveycore_warning_nonprob_srs_fallback` at both commits.
  `surveycore_warning_nonprob_srs_conversion` shares the head line but not
  this bullet, so it would count as "others". It raised no unasserted copy in
  either run.
- small-cell: the class `surveycore_warning_small_cell`, matched by its two
  message forms. "AAPOR guidance" covers 10 of the 11 emitting sites in `R/`.
  "observation(s) (threshold: N)" covers the `get_diffs()` site,
  `R/analysis-diffs-helpers.R:508-515`. The bare "(threshold: " does not
  work, because `R/glm-anova.R:339` uses it in another warning. Both files
  are the same at `1c726d3` and `34b8382`.
- others: everything else

Run 1's "others" (22): 8 "non-integer #successes in a binomial glm!" and
2 "glm.fit: algorithm did not converge" (10 in `test-glm-anova.R`), plus 12
single surveycore and tibble warnings spread over 9 files.

## Run 1 against 120 / 84 / 61 (row 7.4)

glm matches (120). Small-cell is 80 (−4 from 84). Others is 22 (−39 from
61). The difference predates this arc and was not measured. The old 84 / 61
split used a method that nobody recorded, so run 1 can be compared with it
only by total (reviewer R-2).

Cause, unmeasured:

- **Installed packages do not explain a fall.** The old figure was taken
  with `surveytidy` and `srr` not installed. Installing a Suggests package
  un-skips blocks, so it can add warnings, not remove them.
- **Direct test failed.** A third run at `46c2b4d` on this machine
  (`run0-46c2b4d.log`) is not usable. The old tree gives 10 failures and
  6 errors on S7 1.0.0 (the `@call` defect fixed by `bf0b633`, #383). Also,
  `surveytidy` 0.6.2 needs `surveycore (>= 1.2.0)` and does not load against
  1.1.0.9000, so its blocks skip. It recorded 232 warnings over about 8,300
  passes. No figure from that run is comparable.
- **Likely cause: commits between `46c2b4d` and `1c726d3` (51 commits).**
  Two name the sources that fell:
  - `46c2b4d` is the parent of `fa13d77` (#351). That commit wrote the 369
    figure, and its message says the two-phase no-fpc warning moved from 36
    blocks to 8. So the "others" figure was likely stale on the day it
    merged. Run 1 has no unasserted copy of that warning in "others".
  - `dd4b5e6` (#376) stopped the small-cell warnings in the collection
    tests. This rests on the commit message only.
  This is an inference from the commit messages, not a measurement.

Proposed text for the PR description (the reviewer's wording):

> Run 1 differs from the old 84 / 61: small-cell 80 (−4) and others 22 (−39), with glm equal at 120. The difference predates this arc and was not measured. The old tree `46c2b4d` fails on S7 1.0.0, so it cannot be re-run here. The likely cause is commit history, not installed packages, because installing a Suggests package can only add warnings. `46c2b4d` is the parent of `fa13d77` (#351). That commit wrote the 369 figure, and its message says the two-phase no-fpc warning moved from 36 blocks to 8. `dd4b5e6` (#376) stopped the small-cell warnings in the collection tests.

## HOLDs

None. glm, small-cell and others are equal between runs; SRS fallback in
run 2 is 0; 120 + 0 + 80 + 22 = 222.

## BLOCK 1 fix

Reviewer finding B-1: the small-cell bucket matched "AAPOR guidance" only,
so the two `get_diffs()` small-cell warnings in
`test-analysis-diffs-helpers.R` ("Treatment level "A" has only 2
observations (threshold: 30)" and the "B" one) landed in "others" in both
runs.

- `measure-baseline.R`: small-cell is now the class
  `surveycore_warning_small_cell`, matched by both of its message forms.
  The CSVs hold no class, because testthat drops it, so the match is by
  message. The script gained `--reclassify <csv> ...`, which re-applies the
  rules to saved CSVs.
- No new suite run. `--reclassify` on `run1-warnings.csv` and
  `run2-warnings.csv` gives 120 / 104 / 80 / 22 = 326 and
  120 / 0 / 80 / 22 = 222.
- `CLAUDE.md` line 59: 78 → 80 and 24 → 22. Nothing else changed.
- This file: the figures table, the method, the "others" breakdown, the
  row 7.4 section and the paragraph quote.

## The new paragraph (CLAUDE.md line 59, first part)

> **Test warning baseline: 222.** The full suite (`Rscript -e 'devtools::test()'`, with `LANG=C.UTF-8 LC_ALL=C.UTF-8` in front on Linux and macOS only) raises 222 pre-existing warnings on `develop`, measured 2026-12-07 at `34b8382` on Windows 11, R 4.6.1, with `surveytidy` and `srr` installed (#388). By source: 120 are `glm()`'s "contrasts dropped" warning, 0 the `survey_nonprob` SRS-approximation warning, 80 AAPOR small-cell warnings, and 22 others. The SRS-approximation warning is once per session since #388, and `tests/testthat/setup-nonprob-srs.R` marks it as raised for the run, so a block that asserts it calls `local_nonprob_srs_armed()` first.

The rest of the paragraph is unchanged ("A PR must leave that set unchanged
…", the Windows locale sentences, the 256 sentence).

## Errata

- E-1: plan task 6 says to run `R CMD check`. I did not run it. The trial
  rules give the gates to the leader (same as T4 E-4). A split between the
  plan and the trial rules, not between planning documents. The change is
  one line of `CLAUDE.md`, which `.Rbuildignore` excludes (`^CLAUDE\.md$`,
  line 9), so the built package is unchanged.
- E-2: the plan and spec expect 265 "if run 1 shows 120, 84 and 61". Run 1
  did not, so 265 does not apply; the measured total is 222. The spec
  provides for this (step 5). Not a split.
- E-3: the spec's step 6 says to replace "104 the … warning" with the count.
  Read literally that drops the label; I kept the label: "0 the
  `survey_nonprob` SRS-approximation warning". Not a split.
- E-4: the old paragraph cites issue #167 for the measurement. The new one
  cites #388, the arc's issue, because the brief asks the paragraph to name
  it there too. A judgment call, not a split.

## Lines not asked for by the plan

- "with `surveytidy` and `srr` installed" replaces "not installed". The brief
  asked for it; the plan and spec do not name it.

## Notes for the leader

- The `svydesign-replicate-bridge` archive bullet in `CLAUDE.md` still says
  "369 as of 2026-10-29; see CI / Package Development". It is dated, so it
  stays true, but it now points at a paragraph that says 222. Not edited:
  outside the plan's paragraph.
- No `_snaps/` file showed modified after either run in this checkout, so
  there was nothing to restore.
