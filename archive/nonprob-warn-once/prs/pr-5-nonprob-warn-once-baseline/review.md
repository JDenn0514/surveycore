# Review: PR 5, `docs/nonprob-warn-once-baseline`

**Verdict: BLOCK.** Route to: builder. One cause: two warnings sit in the wrong bucket.

Reviewed tree: branch HEAD `34b8382` plus the uncommitted `CLAUDE.md` line 59. `git diff` shows that one line and nothing else under review. The `plans/` changes are leader bookkeeping and are not reviewed.

## BLOCK finding B-1: the small-cell bucket misses two `surveycore_warning_small_cell` warnings

`measure-baseline.R` puts a warning in "small-cell" only when its message contains "AAPOR guidance". `get_diffs()` raises the same class with a different message. The message is `R/analysis-diffs-helpers.R:508-515`, "Treatment level {.val} has only {n} observation{?s} (threshold: {min_cell_n})", with `class = "surveycore_warning_small_cell"`. `plans/error-messages.md` row 49 lists one small-cell warning, AAPOR guidance, for "all `get_*()`". So these two warnings are the AAPOR small-cell warning:

- `test-analysis-diffs-helpers.R`: Treatment level "A" has only 2 observations (threshold: 30).
- `test-analysis-diffs-helpers.R`: Treatment level "B" has only 1 observation (threshold: 30).

Both are in "others" in run 1 and in run 2.

The correct split is 120 / 0 / **80** / **22** = 222. Every other figure stays true: the total, the glm count, the SRS count, and the run-1/run-2 equality. A later PR that fixes the diffs fixture would see "others" fall by 2 and small-cell stay at 78. The paragraph would then mislead that reader.

Fix. No re-run is necessary, because the CSVs hold every message.

1. In `CLAUDE.md` line 59, write "80 AAPOR small-cell warnings, and 22 others".
2. In `measure-baseline.R`, classify small-cell by "AAPOR guidance" OR "(threshold: ". Alternatively, state in the script comment that the bucket is the `surveycore_warning_small_cell` class, matched by its two message forms.
3. In `implementation.md`, correct the two tables and the "others" breakdown. Run 1 is then 120 / 104 / 80 / 22 = 326. Its difference from the old figures is −4 small-cell and −39 others.

The old 84/61 split used an unrecorded method. Nobody can say which rule produced it, so the class rule is the one to state.

## Step 1: Classification and convergence (the tester's job, done from the CSVs)

Probe: `Rscript` on `run1-warnings.csv` and `run2-warnings.csv`, which re-applies the three patterns on its own.

| Check | Run 1 | Run 2 |
|---|---|---|
| Rows in CSV | 326 | 222 |
| WARN in devtools summary line | 326 | 222 |
| Rows matching 0 patterns ("others") | 24 | 24 |
| Rows matching exactly 1 pattern | 302 | 198 |
| Rows matching 2 or more patterns | 0 | 0 |
| glm / SRS / small-cell (message rule) | 120 / 104 / 78 | 120 / 0 / 78 |

- Each warning is in exactly one bucket, and the buckets add up to the totals.
- glm matches only "contrasts dropped from factor ..." (4 message forms). The two `glm.fit` warnings and the 8 "non-integer #successes" warnings are correctly in "others".
- SRS: one message form, which is the fallback warning with its "for correct SEs" bullet. No message in either run contains "SRS", "nonprob" or "bootstrap replicate" outside this bucket.
- I sorted file|test|message for every non-SRS row. The lists from the two runs are `identical()`. The builder's claim that the three unchanged sources match message for message holds.
- B-1 above is the one matching error.
- The totals are confirmed by two other instruments. The leader's covr gate gave 326 at `1c726d3` (T1) and 222 on this tree (`logs/gate-2-test-covr.log`).
- The script's printed "passed" line (17049 and 17189) uses a wrong formula. The notes cite the devtools line (16719 and 16963), which is correct. This has no effect on the result.

## Step 2: Acceptance criteria

| AC | Result | Evidence |
|---|---|---|
| 1 run-1 SHA = arc base | Met | PR #392 body line 5 is `1c726d309971...`, the same as the notes. `1c726d3..34b8382` holds only #392 to #395, so the re-run rule did not apply. |
| 2 glm/small-cell/others equal | Met | Identical message lists (Step 1). This holds under either small-cell rule. |
| 3 SRS in run 2 = 0 | Met | 0 rows. |
| 4 total = sum of four | Met | 120+0+78+24 = 222, and also 120+0+80+22. The 265 clause does not apply. |
| 5 run-1 difference recorded | Met in the notes | The leader must copy it into the description, with the figures corrected per B-1 and the cause marked as unmeasured (see Step 3). |
| 6 paragraph content | Not met until B-1 is fixed | It has the date, the commit (`34b8382`, on `origin/develop`), Windows 11, R 4.6.1 (from the run logs), #388, the setup file and the helper. The four figures must be true, and two of them are wrong by 2. |
| 7 check clean | Met | `gate-5-00check.log`: `Status: 1 NOTE`, CRAN incoming feasibility (pre-approved). `CLAUDE.md` is in `.Rbuildignore`. |

Tolerances: none apply. This PR has no numeric tests and no new tests. Coverage is 96.34%, above the 95% floor, and no `R/` line changed. Scope: the write surface is `CLAUDE.md` only, which matches the plan. Comprehension: no `comprehension.md` [no such file] exists.

## Step 3: The new paragraph

- It is true apart from B-1. The run logs give R 4.6.1, Windows 11 x64 build 26300, and `surveytidy installed: TRUE  srr installed: TRUE`.
- It is complete per spec step 6 and plan task 4. The spec's added sentence is there word for word.
- The sentence structure is kept. The label stays, so "0 the `survey_nonprob` SRS-approximation warning" still parses (builder E-3).
- The cause claim is fair as an inference and must stay marked as one. The evidence is stronger than the notes say:
  - `46c2b4d` is the direct parent of `fa13d77` (#351).
  - #351 is the commit that wrote the 369 paragraph. Its message says the `twophase_full_no_fpc` warning fires in "8 blocks instead of 36".
  - So the paragraph recorded the tree before its own commit's fixture change. The "others" figure was likely stale from the day it merged.
- The small-cell fall is attributed to `dd4b5e6` (#376) only from its commit title. Run 0 failed on S7 1.0.0, so nothing was measured.

Proposed text for the PR description:

> Run 1 differs from the old 84 / 61: small-cell 80 (−4) and others 22 (−39), with glm equal at 120. The difference predates this arc and was not measured. The old tree `46c2b4d` fails on S7 1.0.0, so it cannot be re-run here. The likely cause is commit history, not installed packages, because installing a Suggests package can only add warnings. `46c2b4d` is the parent of `fa13d77` (#351). That commit wrote the 369 figure, and its message says the two-phase no-fpc warning moved from 36 blocks to 8. `dd4b5e6` (#376) stopped the small-cell warnings in the collection tests.

## Step 4: Stale text elsewhere

A grep of `CLAUDE.md` and `.claude/rules/` for 369, 104, 326, 265, "not installed" and "warning baseline" found one hit.

- `CLAUDE.md` line 90, the `svydesign-replicate-bridge` bullet: "(369 as of 2026-10-29; see CI / Package Development)". It is dated, so it is not false. It now points to a paragraph that says 222. Optional wording: "(369 as of 2026-10-29, 222 as of 2026-12-07; see CI / Package Development)". This line is outside the plan's write surface, so it is the leader's call.

`.claude/rules/testing-surveycore.md` has no baseline figure. Its line 168 is PR 4's new section, which is correct.

## For the trial record

Errata, and whether each comes from a split between documents:

- Builder E-1: the builder did not run `R CMD check` (plan task 6). This is a split between the plan and the trial rules, not between planning documents. The leader's gate covered it.
- Builder E-2: the 265 rule does not apply. The spec provides for this. Not a split.
- Builder E-3: the builder kept the "SRS-approximation warning" label. This is ambiguous wording in spec step 6. Not a split.
- Builder E-4: the citation changed from #167 to #388. The brief asked for it, and the spec is silent. This is a split between the brief and the spec.
- Reviewer R-1 (B-1): spec, test-spec, plan and `CLAUDE.md` all name "AAPOR small-cell" as a bucket, and none defines it. Only the SRS bucket is named by class. This is a definition gap that all four documents share, not a split. The plan should name each bucket by class, as it does for SRS.
- Reviewer R-2: the old 84/61 method was never recorded, so run 1 can be compared with it only by total. This is a gap in the old paragraph.

Lines the plan did not ask for: "with `surveytidy` and `srr` installed" and the citation #388. The leader's brief asked for both. There are no others.

What a separate tester working from the test-spec alone might have caught:

- A tester counts the four buckets from an independent run. A tester who reads row 7.3's "AAPOR small-cell" by class would have found B-1. I found it only by reading the `R/` source for the class.
- A tester also gives a second measurement of the per-source split. The totals here have two independent instruments (builder run and leader covr gate). The split by source has one, the builder's run, which I re-read but did not repeat.
