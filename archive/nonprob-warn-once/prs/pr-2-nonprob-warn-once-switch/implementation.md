# Implementation — PR 2: fix/nonprob-warn-once-switch

**Issue**: #388
**Base**: branch `fix/nonprob-warn-once-switch` at `d60aec94bb4274c4ca9bfdd429824a9057b18679`, checked before the first edit. Nothing committed.
**HOLDs raised**: none.

## Summary

- `R/utils.R` gains `.warn_nonprob_srs_fallback()`: the flag check is the first statement, the flag is set before `cli::cli_warn()`, and the `cli::cli_warn()` call is the spec's, with the third bullet.
- The seven inline `cli::cli_warn()` blocks are replaced by one call to the helper at the same point. The class string now appears in `R/utils.R` only.
- The five multi-copy `cell_golden_noisy` pins move to one copy. The golden-coverage block checks the fixture's 2/3/3/3/3 and the pinned 1 separately.
- Three more pins move to one copy with `expect_warning_count(..., 1L)` after an arm. `_snaps/glm.md` gains one line.

## Tasks

- [x] 1. `helper-cell-golden.R`: `freqs/np_srs`, `means/np_srs`, `means/np_srs_dom`, `totals/np_srs`, `ratios/np_srs` each set to `c("surveycore_warning_nonprob_srs_fallback")`. `variance/np_srs` and `covariance/np_srs` untouched.
- [x] 2. One sentence added to the comment above `cell_golden_noisy` (see erratum E-c for "above").
- [x] 3. `every golden scenario is asserted by at least one block` rewritten: the three name checks and `expect_length(..., 261L)` kept; a named vector `srs_fixture_counts` (2, 3, 3, 3, 3) drives two `expect_identical()` per id (fixture holds `rep(class, n)`; `cell_golden_noisy` holds the one class); the sorted comparison runs for every other id (`setdiff()`).
- [x] 4. `expect_na_marker_matches()`: `local_nonprob_srs_armed()` on its own line before `ca[[fn]]()` and before `cb[[fn]]()`.
- [x] 5. The nonprob NA-marker block: `3L` to `1L`; comment now "One fallback warning per session, re-armed before each call."
- [x] 6. `test-analysis-methods-coef-vcov.R`, `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals`: arm, then `r <- expect_warning_count(get_totals(d, f2, variance = "se"), "surveycore_warning_nonprob_srs_fallback", 1L)`; comment says the warning fires once per session.
- [x] 7. `test-analysis-totals.R`, `get_totals() factor level totals sum to the population size on every design class`: arm before the nonprob call; `by_level <- expect_warning_count(get_totals(np, f2, variance = "se"), ..., 1L)`; comment says the warning fires once per session. The result assignment is kept as an outer assignment, the same form task 6 prescribes.
- [x] 8. Failing first, before task 9 (see below).
- [x] 9. `.warn_nonprob_srs_fallback()` added in `R/utils.R` after `.reset_nonprob_srs_fallback()`.
- [x] 10. Seven sites replaced: `.mean_cell()`, `.total_cell()`, `.freq_cell()`, `.variance_cell()`, `.covariance_pair_result()`, `.corr_vcov_pair()`, `.glm_vcov_dispatch()`. Each diff is −14/+1; the seven removed blocks were byte-identical (same md5 after CR strip). CRLF kept.
- [x] 11. Snapshot accepted after the diff check (below).
- [x] 12. No other block failed. No file found; no file added to the write surface.
- [x] 13. Full suite 0 failures; `grep -rl surveycore_warning_nonprob_srs_fallback R/` returns `R/utils.R` only; `.warn_nonprob_srs_fallback()` is called once in each of the seven files.

## Files changed

- `R/utils.R` (+30)
- `R/analysis-corr-helpers.R`, `R/analysis-covariance-helpers.R`, `R/analysis-freqs-helpers.R`, `R/analysis-means-helpers.R`, `R/analysis-totals-helpers.R`, `R/analysis-variance-helpers.R`, `R/glm.R` (each +1 −14)
- `tests/testthat/helper-cell-golden.R` (+9 −25)
- `tests/testthat/test-analysis-cell-equivalence.R` (+27 −3)
- `tests/testthat/test-analysis-methods-coef-vcov.R` (+7 −7)
- `tests/testthat/test-analysis-totals.R` (+7 −8)
- `tests/testthat/_snaps/glm.md` (+1)

Not changed: `R/methods-conversion.R`, `R/glm-anova.R`, `tests/testthat/fixtures/analysis-cell-golden.rds`, `_snaps/conversion.md`. No other `_snaps` file showed a change after the runs, so no line-ending restore was needed.

## Failing-first evidence (task 8)

File runs, `NOT_CRAN=true`, `devtools::load_all()` + `testthat::test_file()`, after tasks 1 to 7 and before task 9:

| File | Result |
|---|---|
| `test-analysis-cell-equivalence.R` | FAIL 7, PASS 2936 |
| `test-analysis-methods-coef-vcov.R` | FAIL 1, PASS 340 |
| `test-analysis-totals.R` | FAIL 1, PASS 435 |

Failing blocks, every failure the same shape: `expect_no_warning(nest(1L))` inside `expect_warning_count()` reports "Actually got a <surveycore_warning_nonprob_srs_fallback>", that is, a second copy past the pinned one.

- `get_freqs()` / `get_means()` (2 failures: `np_srs`, `np_srs_dom`) / `get_totals()` / `get_ratios()` `raises the base-commit warnings and results on every noisy scenario` (task 1 pins)
- `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` (2 failures, sides `ca` and `cb`; task 5)
- `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals` (task 6)
- `get_totals() factor level totals sum to the population size on every design class` (task 7)

`every golden scenario is asserted by at least one block` passed before the switch, as the plan says.

## Snapshot diff (task 11)

Before accepting, `diff _snaps/glm.md _snaps/glm.new.md` gave exactly:

```
145a146
>       i This warning is displayed once per session.
```

Accepted with `testthat::snapshot_accept('glm')` (leader's instruction, after the diff check). `git diff --stat` on `_snaps/glm.md`: 1 insertion, 0 deletions. No other `.new.md` [no such file] file appeared.

## Test results

After the switch, file runs: `test-analysis-cell-equivalence.R` FAIL 0 WARN 0 PASS 2943; `test-analysis-methods-coef-vcov.R` FAIL 0 WARN 0 PASS 341; `test-analysis-totals.R` FAIL 0 WARN 7 PASS 436; `test-glm.R` FAIL 1 (the snapshot, before accept) PASS 593.

Full suite, one run, `NOT_CRAN=true Rscript -e "devtools::test()"`, Windows, no locale variables:

`[ FAIL 0 | WARN 222 | SKIP 4 | PASS 16712 ]`

- WARN 222 against the base figure 326: 104 fewer, which matches the 104 SRS-fallback copies `CLAUDE.md` gives. The log holds no warning with the fallback text (the one match is a `print()` line, "Variance: SRS approximation (no bootstrap replicate weights)").
- PASS 16712 against 16720: −8, all accounted for by expectation counts: the five golden pins lose 9 nested `expect_warning()` (1+2+2+2+2), the NA-marker block loses 4 (2 per side), and the golden-coverage block gains 5 (two checks per id for five ids, against one before). Tasks 6 and 7 are net 0.

`air format --check` on all 12 edited R and test files: exit 0.
`R CMD check`: not run; the leader runs the gates. No roxygen changed, so `devtools::document()` is not needed.

## Row 6.7 check (decisions T1 erratum)

Confirmed. After the switch, I replaced the two arms in `expect_quiet_golden()` and `expect_noisy_golden()` with `NULL` and ran `test-analysis-cell-equivalence.R`: FAIL 7. The noisy blocks for `get_variance()` and `get_covariance()` fail ("Expected `nest(i + 1L)` to throw a warning with class <surveycore_warning_nonprob_srs_fallback>"), together with the freqs, means (×2), totals and ratios noisy blocks. The quiet blocks still pass. The file was restored from a byte copy afterwards.

## Break-it check

Removed the flag check (the `if (isTRUE(...)) return(invisible(NULL))` lines) from `.warn_nonprob_srs_fallback()`, so every site raises again. Ran the four edited test files. Red:

- the `get_freqs()`, `get_means()` (2), `get_totals()`, `get_ratios()` noisy golden blocks
- `an NA domain marker gives the same results as FALSE on a nonprob design without replicate weights` (2)
- `vcov() on a survey_nonprob result without replicate weights has NA off-diagonals`
- `get_totals() factor level totals sum to the population size on every design class`

`test-glm.R` stayed green: `survey_glm()` raises one copy per call with or without the flag. Reverted; `git diff R/utils.R` shows only the intended +30 lines, with the flag check restored as the first statement.

Not measured: moving the flag write after the signal. testthat 3e muffles and resumes, so the code after `cli::cli_warn()` still runs, and I expect none of this PR's blocks to catch that change. Only a test that stops at the signal (`options(warn = 2)`, or a handler that exits) would see it; no such block is in PR 2's or PR 3's task list.

## Errata

- **E-a — Row 6.7 confirmed in PR 2.** The T1 erratum holds: the claim is a post-switch fact, and it is true at this PR (see Row 6.7 check). Cause: a split between documents (row given to PR 1, describes PR 2 state).
- **E-b — Task 11 says accept with `snapshot_review()`; the plan rules say never `snapshot_accept()`.** I used `snapshot_accept('glm')` on the leader's instruction, after printing the diff. Cause: `snapshot_review()` is interactive and cannot run in this agent shell. Not a split between documents.
- **E-c — "the five np_srs entries above" (task 2, row 6.6, spec table).** The comment sits above `cell_golden_noisy`, so the entries are below it. I wrote "below" and named the five ids, because `variance/np_srs` and `covariance/np_srs` are also np_srs entries and hold one copy already. Cause: wording carried from the spec into the plan and test-spec unchanged; not a split.
- **E-d — Test-spec rows 6.10 and 6.11 say one `expect_warning(class = )`; the plan says `expect_warning_count(..., 1L)`.** I followed the plan. Decisions E-2 records this and says erratum E-2 was appended to the test-spec. Cause: a split between documents, already resolved.
- **E-e — Untested design choice: set-after-signal.** See the break-it note. No current or planned block guards spec D3 (flag set before the signal). Not a split; a gap in the test-spec.

## Lines not asked for by the plan

- `R/utils.R`: a 7-line banner comment above `.warn_nonprob_srs_fallback()`, in the file's banner style.
- `test-analysis-cell-equivalence.R`: a 2-line comment above `srs_fixture_counts` in the golden-coverage block, and the name `srs_fixture_counts` itself (the plan gives the assertions, not the form).
