# archive/replicate-oracle-tests

## Summary moved from CLAUDE.md (2026-12-07)

This entry was in the root `CLAUDE.md` Reference Documents list until the agent-text cleanup. It is kept here word for word.

`archive/replicate-oracle-tests/` — the oracle rule, and nine oracle blocks that can actually fail: `tests/testthat/test-variance-replicate.R` gains a no-warning and a stored-scale assertion on the eight agreeing blocks, whole rewrites of JK1 and JK2, four new blocks for JKn, bootstrap, `other` and Fay, and its first `test_invariants()` call; `.claude/rules/testing-surveycore.md` gains the oracle rule in three parts (shipped; issues #256, #257; PRs #281–#289). Read `decisions-replicate-oracle-tests.md` first — S1 to S8, P1, P2 and findings F2, N1 to N3 — and note that its archive note at the end explains why twenty citations are marked `[no such file]` when the documents they name are all in this directory. **Nothing under `R/` changed in any of the nine PRs:** the `R` subtree hash is identical at the arc's first and last commit. The arc fixes no wrong default; it makes the tests able to detect one, and issues #253 and #243 own the fixes. Five things a later reader needs. **The arc's central measurement is P2:** doubling a design's stored scale leaves the point estimate bit-for-bit identical on all eight numerical types while moving the standard error by exactly `sqrt(2)` and both bounds by 4.5 × 10⁴ times their tolerance — which is why a block asserting only the point estimate is worthless against a scale defect, and how issue #242 stayed green for 22 releases. **P1 is the other one:** breaking the JK1 default to `1` turns the rewritten block red on the standard error and both bounds and nowhere else, run independently by the builder and the reviewer and agreeing to the digit. **Three planner errata, all the same shape** — a closed count stated in one artifact that the other artifact's prose makes unreachable: S3, the per-type table's fifth column, which the test-spec asks for and `spec.md` §III.3 does not have; S6, row 2.22's "four of four" estimator count where §3.3 fixes the Fay block at two assertions and no estimate; and N3, a title filter that returns four when three is right. A count and the prose governing it should live in the same artifact. **S4 and S5 record a rule the arc cannot satisfy:** the stored-scale comment must carry three elements and the shortest plain-prose form carrying all three is 82 characters, so the 80-column limit in `code-style.md` is unreachable — the 13 comments and two pinned titles breach it deliberately, and `air format --check`, which the plan names as the formatting authority, passes because it does not rewrap comments or strings. **Never count constructs in that test file with `grep -c`:** it discusses its own constructs in comments and titles, so `expect_failure` reads 12 textually against 6 real calls and `svrepdesign` reads 18 against 14; six agents miscounted before three independent parsers agreed. Zero tester BLOCKs and zero reviewer BLOCKs across all nine PRs

## Per-type table moved from .claude/rules/testing-surveycore.md (2026-12-07)

Measured on `survey` 4.5 under R 4.6.1. It records what `survey::svrepdesign()` does with a supplied `scale` and `rscales`. Probe your installed version before you rely on it.

| Type | Default scale | A supplied `scale` | A supplied `rscales` |
|---|---|---|---|
| BRR | `1/R` | warn, discard | honoured |
| Fay | `1/(R * (1 - rho)^2)` | discard, no warning | honoured |
| JK1 | `(R-1)/R`, guessed | honoured | honoured |
| JK2 | `1` | warn, discard | warn, discard |
| JKn | `1` | honoured | required, honoured |
| bootstrap | `1/(R-1)` | honoured | honoured |
| ACS | `4/R` | warn, discard | warn, discard |
| successive-difference | `4/R` | warn, discard | warn, discard |
| other | `1` | honoured | honoured |
