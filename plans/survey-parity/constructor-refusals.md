# Constructor refusals: surveycore against survey

Measured 2026-12-15 on `develop` at `3799493`, with survey 4.5 under R 4.6.1.
Rerun with `Rscript plans/survey-parity/scripts/sweep-refusals.R` from the
package root. The script prints the table below and writes
`plans/survey-parity/results/constructor-refusals.csv` (not committed).

The phase 1 parity inventory (`plans/survey-parity.md`, PR #468) compared
output numbers on valid designs only. This sweep compares the other side: the
inputs that survey refuses when it builds a design. For each input, the
script builds the design in both packages and records what each one does.

## Result

115 inputs: 36 for `as_survey()`, 45 for `as_survey_replicate()`, 23 for
`as_survey_twophase()` and 11 for `as_survey_nonprob()`. The four valid
designs (rows ending `00`) are controls and are not counted.

The 104 inputs with a survey counterpart:

| survey \ surveycore | typed error | untyped error | warns, builds | builds |
|---|---|---|---|---|
| refuses | 34 | 12 | 3 | 12 |
| warns | 1 | 0 | 1 | 2 |
| accepts | 25 | 1 | 0 | 13 |

- **Agree, 34.** Both refuse, and surveycore raises a typed class.
- **Gap, 27.** survey refuses, and surveycore builds the design (15) or
  refuses with no surveycore class (12). 22 are new and are filed as #516 to
  #524. Five were already open: #514, #486 (three rows, PR #511) and #515.
- **surveycore stricter, 27.** surveycore refuses where survey builds (25
  typed, 1 untyped) or only warns (1 typed). Not gaps; listed below.
- **Other, 16.** Both build (13), both warn (1), or survey warns and
  surveycore builds (2).

The 11 `as_survey_nonprob()` inputs compare against the matching
`as_survey()` row, because survey has no non-probability design. All 11
agree. Two of them (N08, N36) agree with an `as_survey()` gap and carry its
issue.

All 23 two-phase inputs were run with `method = "full"` (survey's
`twophase2` object) and again with `method = "approx"`. The verdict is the
same under both methods on every row, so the table shows `"full"` only.

## Issues filed

| Issue | Rows | Input | Proposed class |
|---|---|---|---|
| #516 | T17, W19 | `NA` in `ids` and in `ids2` on a phase 2 row | new `surveycore_error_ids_na` |
| #517 | T18 | One PSU in the whole design | new `surveycore_error_single_psu` |
| #518 | T19 | PSUs not nested in strata, `nest = FALSE` (surveycore warns) | decision: error, or keep the warning |
| #519 | T15 | `weights` and `probs` together, values agree | decision: reuse `surveycore_error_weights_probs_both` |
| #520 | W06 | A `strata2` level with no phase 2 row (the general case of #515) | new `surveycore_error_phase2_stratum_empty` |
| #521 | W15, W16, W17 | `fpc2` below the phase 2 count, negative, or zero | reuse `surveycore_error_fpc_smaller_than_n`, `surveycore_error_fpc_nonpositive` |
| #522 | T14, T31, W18 | Character `probs`, `fpc`, `fpc2` | new `surveycore_error_probs_not_numeric`, `surveycore_error_fpc_not_numeric` |
| #523 | T08, T20, T22, T32, R43, R45, W22, W23, N08 | A named column not in the data (tidyselect's `vctrs_error_subscript_oob`) | reuse `surveycore_error_variable_not_found` |
| #524 | R12, W20, T36, R44, N36 | Unknown `type`, `method`, `na_weights` (untyped `match.arg()`) | reuse `surveycore_error_type_invalid`; new `_method_invalid`, `_na_weights_invalid` |

Already open before the sweep: #514 (T21, `NA` in `strata`), #486 (W05, W13,
W14; PR #511) and #515 (W21).

#523 is the least serious gap. The tidyselect message names the missing
column clearly; only the class is missing.

## Tests added

Eight agreeing inputs had no test. Each now has a block at the end of
`tests/testthat/test-constructors.R`, with `expect_error(class = )` plus
`expect_snapshot(error = TRUE)`: T07, T25, T26, T27, T28, N04, N07 and R09.
Every other agreeing row already had a test that names its class and its
input. All eight errors are constructor checks (Layer 3), so none is a
`class =`-only validator test.

## Not gaps

**surveycore stricter (27 rows).** survey builds these designs and
surveycore refuses them on purpose: a negative, zero or infinite weight or
probability (T02-T05, T10, T11, T13, R02-R04, W08, W09, W11), an `NA` main
weight in a replicate design (R01), a 0-row frame
(T34), a 1-row replicate frame (R42), `nest = TRUE` with no strata (T23), a
Fay `rho` outside [0, 1) or `NA` (R14-R17), an `rscales` with `NA`, a
negative entry or characters (R27-R29), a `subset` that is `TRUE` on every
row (W03), and character weights in a replicate design, where survey only
warns (R05). R44 is the one untyped refusal here; it is part of #524.

**Both build, and surveycore fails later (4 rows).** survey builds these too,
so they are outside the gap rule. On a replicate design, `scale = NA` gives
an `NA` SE (R22), `scale = Inf` an infinite SE (R23), and a character or
length-2 `scale` stops `get_means()` with an untyped error (R24, R25). A
follow-up could check `scale` at construction.

**survey warns, surveycore is silent (2 rows).** An `fpc` that varies within
a stratum (T30) and an ACS design with `mse = FALSE` (R33).

**Conversions.** When survey builds a design, the script also runs
`from_svydesign()` on it. Two findings are outside the gap rule, because
survey accepts the object:

- R01: `svrepdesign()` with an `NA` main weight keeps 120 rows of data but
  119 weights. `from_svydesign()` then stops with an untyped error,
  "replacement has 119 rows, data has 120".
- R14-R17 and R27-R29: `from_svydesign()` keeps a Fay `rho` and an `rscales`
  that `as_survey_replicate()` refuses, so the conversion builds a design the
  direct constructor would not.

## How to read the table

- **survey**: `refuse`, `warn` or `accept`, with survey's first message.
- **surveycore**: `typed` (a `surveycore_error_*` class), `untyped` (any
  other error; a class from another package is named), `warn` (built, with
  the warning shown) or `accept`.
- **get_means()**: run on the design when surveycore builds it. `ok` means a
  finite standard error.
- **from_svydesign()**: run on survey's object when survey builds it.
- **verdict**: `agree` both refuse and surveycore is typed; `GAP: accepts`
  survey refuses and surveycore builds, with or without a warning;
  `GAP: untyped` survey refuses and surveycore's error has no surveycore
  class. For an `as_survey_nonprob()` row, `agree` means the same outcome as
  the `as_survey()` row it names.
- **issue**: the issue that covers a gap.

Some survey refusals come from an internal failure, not a check (for
example W04, "subscript out of bounds"). The table counts them as refusals,
because survey still builds no design. R11 is the opposite case: survey
accepts one replicate column given as a data frame, so the script passes it
that way; the regex form `"repwt_1$"` fails inside survey on an unrelated
error.

## Table

| id | argument | input | survey | surveycore | get_means() | from_svydesign() | verdict | issue |
|---|---|---|---|---|---|---|---|---|
| T00 | (valid) | valid design | accept | accept | ok | accept | agree (accept) |  |
| T01 | weights | NA in one row | refuse: missing values in weights and na_weights='fail' | typed: `surveycore_error_na_weights` |  |  | agree |  |
| T02 | weights | negative in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| T03 | weights | zero in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| T04 | weights | zero in every row | accept | typed: `surveycore_error_weights_all_zero` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| T05 | weights | Inf in one row | accept | typed: `surveycore_error_weights_nonfinite` |  | typed surveycore_error_weights_nonfinite | surveycore stricter |  |
| T06 | weights | character column | refuse: non-numeric argument to binary operator | typed: `surveycore_error_weights_not_numeric` |  |  | agree |  |
| T07 | weights | factor column | refuse: non-numeric argument to binary operator | typed: `surveycore_error_weights_not_numeric` |  |  | agree |  |
| T08 | weights | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| T09 | probs | NA in one row | refuse: missing values in `prob' | typed: `surveycore_error_na_weights` |  |  | agree |  |
| T10 | probs | negative in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| T11 | probs | zero in one row | accept | typed: `surveycore_error_weights_nonfinite` |  | typed surveycore_error_weights_nonfinite | surveycore stricter |  |
| T12 | probs | above 1 in one row | accept | accept | ok | accept | agree (accept) |  |
| T13 | probs | Inf in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| T14 | probs | character column | refuse: invalid 'type' (character) of argument | untyped: `non-numeric argument to binary operator` |  |  | GAP: untyped | #522 |
| T15 | weights + probs | both given, consistent | refuse: Can't specify both sampling weights and probabilities | accept | ok |  | GAP: accepts | #519 |
| T16 | weights + probs | both given, inconsistent | refuse: Can't specify both sampling weights and probabilities | typed: `surveycore_error_probs_weights_conflict` |  |  | agree |  |
| T17 | ids | NA in one row | refuse: missing values in `id' | accept | ok |  | GAP: accepts | #516 |
| T18 | ids | one PSU in the whole design (no strata) | refuse: Design has only one primary sampling unit | accept | error surveycore_error_lonely_psu |  | GAP: accepts | #517 |
| T19 | ids | not nested in strata, nest = FALSE | refuse: Clusters not nested in strata at top level; you may want nest=TRUE. | warn: `surveycore_warning_psu_multi_strata` | ok |  | GAP: accepts | #518 |
| T20 | ids | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| T21 | strata | NA in one row | refuse: missing values in `strata' | warn: `surveycore_warning_psu_multi_strata` | ok |  | GAP: accepts | #514 |
| T22 | strata | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| T23 | nest | nest = TRUE with no strata | accept | typed: `surveycore_error_nest_without_strata` |  | accept | surveycore stricter |  |
| T24 | fpc | NA in one row | refuse: missing values in `fpc' | typed: `surveycore_error_fpc_na` |  |  | agree |  |
| T25 | fpc | below the stratum's PSU count | refuse: FPC implies >100% sampling in some strata | typed: `surveycore_error_fpc_smaller_than_n` |  |  | agree |  |
| T26 | fpc | mixes sizes and fractions | refuse: Must have all fpc>=1 or all fpc<=1 | typed: `surveycore_error_fpc_ambiguous` |  |  | agree |  |
| T27 | fpc | zero in one stratum | refuse: Must have all fpc>=1 or all fpc<=1 | typed: `surveycore_error_fpc_nonpositive` |  |  | agree |  |
| T28 | fpc | negative in one stratum | refuse: Must have all fpc>=1 or all fpc<=1 | typed: `surveycore_error_fpc_nonpositive` |  |  | agree |  |
| T29 | fpc | Inf in one stratum | accept | accept | ok | accept | agree (accept) |  |
| T30 | fpc | varies within a stratum | warn: `fpc' varies within strata: stratum stratum_1 at stage 1 | accept | ok | accept | survey warns only |  |
| T31 | fpc | character column | refuse: FPC implies >100% sampling in some strata | typed: `surveycore_error_fpc_smaller_than_n` |  |  | agree | #522 |
| T32 | fpc | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| T33 | fpc | more fpc stages than ids stages | refuse: need at least as many id as fpc stages | typed: `surveycore_error_fpc_too_many_stages` |  |  | agree |  |
| T34 | data | 0 rows | accept | typed: `surveycore_error_empty_data` |  | typed surveycore_error_empty_data | surveycore stricter |  |
| T35 | data | 1 row | refuse: Design has only one primary sampling unit | typed: `surveycore_error_single_row` |  |  | agree |  |
| T36 | na_weights | not a known choice | refuse: 'arg' should be one of "fail", "warn", "allow" | untyped: `'arg' should be one of "fail", "warn", "allow"` |  |  | GAP: untyped | #524 |
| N00 | (valid) | valid design | as_survey(): accept | accept | ok |  | agree |  |
| N01 | weights | NA in one row | as_survey(): typed: surveycore_error_na_weights | typed: `surveycore_error_na_weights` |  |  | agree |  |
| N02 | weights | negative in one row | as_survey(): typed: surveycore_error_weights_nonpositive | typed: `surveycore_error_weights_nonpositive` |  |  | agree |  |
| N03 | weights | zero in one row | as_survey(): typed: surveycore_error_weights_nonpositive | typed: `surveycore_error_weights_nonpositive` |  |  | agree |  |
| N04 | weights | zero in every row | as_survey(): typed: surveycore_error_weights_all_zero | typed: `surveycore_error_weights_all_zero` |  |  | agree |  |
| N05 | weights | Inf in one row | as_survey(): typed: surveycore_error_weights_nonfinite | typed: `surveycore_error_weights_nonfinite` |  |  | agree |  |
| N06 | weights | character column | as_survey(): typed: surveycore_error_weights_not_numeric | typed: `surveycore_error_weights_not_numeric` |  |  | agree |  |
| N07 | weights | factor column | as_survey(): typed: surveycore_error_weights_not_numeric | typed: `surveycore_error_weights_not_numeric` |  |  | agree |  |
| N08 | weights | column not in data | as_survey(): untyped: vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist. | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | agree | #523 |
| N34 | data | 0 rows | as_survey(): typed: surveycore_error_empty_data | typed: `surveycore_error_empty_data` |  |  | agree |  |
| N35 | data | 1 row | as_survey(): typed: surveycore_error_single_row | typed: `surveycore_error_single_row` |  |  | agree |  |
| N36 | na_weights | not a known choice | as_survey(): untyped: 'arg' should be one of "fail", "warn", "allow" | untyped: `'arg' should be one of "fail", "warn", "allow"` |  |  | agree | #524 |
| R00 | (valid) | valid JK1 design | accept | accept | ok | accept | agree (accept) |  |
| R01 | weights | NA in one row | accept | typed: `surveycore_error_na_weights` |  | untyped replacement has 119 rows, data has 120 | surveycore stricter |  |
| R02 | weights | negative in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| R03 | weights | zero in one row | accept | typed: `surveycore_error_weights_nonpositive` |  | typed surveycore_error_weights_nonpositive | surveycore stricter |  |
| R04 | weights | Inf in one row | accept | typed: `surveycore_error_weights_nonfinite` |  | typed surveycore_error_weights_nonfinite | surveycore stricter |  |
| R05 | weights | character column | warn: argument is not numeric or logical: returning NA | typed: `surveycore_error_weights_not_numeric` |  | typed surveycore_error_weights_not_numeric | surveycore stricter |  |
| R06 | repweights | NA in one cell | refuse: Missing values not allowed in 'repweights' | typed: `surveycore_error_repweights_nonfinite` |  |  | agree |  |
| R07 | repweights | Inf in one cell | refuse: NA/NaN/Inf in foreign function call (arg 1) | typed: `surveycore_error_repweights_nonfinite` |  |  | agree |  |
| R08 | repweights | negative in one cell | accept | accept | ok | accept | agree (accept) |  |
| R09 | repweights | character column | refuse: missing value where TRUE/FALSE needed | typed: `surveycore_error_repweights_not_numeric` |  |  | agree |  |
| R10 | repweights | selects no column | refuse: missing value where TRUE/FALSE needed | typed: `surveycore_error_repweights_empty` |  |  | agree |  |
| R11 | repweights | one column | accept | accept | ok | accept | agree (accept) |  |
| R12 | type | not a known type | refuse: 'arg' should be one of "BRR", "Fay", "JK1", "JKn", "bootstrap", "AC... | untyped: `'arg' should be one of "JK1", "JK2", "JKn", "BRR", "Fay", "bootstra...` |  |  | GAP: untyped | #524 |
| R13 | rho | Fay with no rho | refuse: With type='Fay' you must supply the correct rho | typed: `surveycore_error_fay_rho_missing` |  |  | agree |  |
| R14 | rho | Fay with rho = 1 | accept | typed: `surveycore_error_fay_rho_invalid` |  | accept | surveycore stricter |  |
| R15 | rho | Fay with rho = -0.1 | accept | typed: `surveycore_error_fay_rho_invalid` |  | accept | surveycore stricter |  |
| R16 | rho | Fay with rho = 1.5 | accept | typed: `surveycore_error_fay_rho_invalid` |  | accept | surveycore stricter |  |
| R17 | rho | Fay with rho = NA | accept | typed: `surveycore_error_fay_rho_invalid` |  | accept | surveycore stricter |  |
| R18 | rho | Fay with rho = "0.5" | refuse: non-numeric argument to binary operator | typed: `surveycore_error_fay_rho_invalid` |  |  | agree |  |
| R19 | rho | rho with type JK1 | warn: rho not relevant to JK1 design: ignored. | warn: `surveycore_warning_rho_ignored` | ok | accept | agree (warn) |  |
| R20 | scale | negative | accept | accept | ok | accept | agree (accept) |  |
| R21 | scale | zero | accept | accept | ok | accept | agree (accept) |  |
| R22 | scale | NA | accept | accept | se NA | accept | agree (accept) |  |
| R23 | scale | Inf | accept | accept | se Inf | accept | agree (accept) |  |
| R24 | scale | character | accept | accept | error: non-numeric argument to binary operator | accept | agree (accept) |  |
| R25 | scale | length 2 | accept | accept | error: number of items to replace is not a multiple of... | accept | agree (accept) |  |
| R26 | rscales | wrong length | refuse: rscales has length 3, should be ncol(repweights) | typed: `surveycore_error_rscales_length` |  |  | agree |  |
| R27 | rscales | NA in one entry | accept | typed: `surveycore_error_rscales_na` |  | accept | surveycore stricter |  |
| R28 | rscales | negative entry | accept | typed: `surveycore_error_rscales_na` |  | accept | surveycore stricter |  |
| R29 | rscales | character | accept | typed: `surveycore_error_rscales_na` |  | accept | surveycore stricter |  |
| R30 | rscales | JKn with no rscales | refuse: Must provide rscales for combined JKn weights | typed: `surveycore_error_stratified_jk_rscales_unset` |  |  | agree |  |
| R31 | mse | NA | accept | accept | ok | accept | agree (accept) |  |
| R32 | mse | "yes" | accept | accept | ok | accept | agree (accept) |  |
| R33 | mse | ACS with mse = FALSE | warn: The ACS uses MSE standard errors but you have specified mse=FALSE | accept | ok | accept | survey warns only |  |
| R34 | fpc | fpc with no fpctype | refuse: Must specify fpctype | typed: `surveycore_error_replicate_fpc_invalid` |  |  | agree |  |
| R35 | fpc | fpc with type BRR | refuse: fpc not available for this type | typed: `surveycore_error_replicate_fpc_type_unsupported` |  |  | agree |  |
| R36 | fpc | fpc with type bootstrap | refuse: Separate fpc not needed for bootstrap | typed: `surveycore_error_replicate_fpc_type_unsupported` |  |  | agree |  |
| R37 | fpc | wrong length | refuse: fpc is wrong length | typed: `surveycore_error_replicate_fpc_invalid` |  |  | agree |  |
| R38 | fpc | fraction above 1 | refuse: Illegal fpc value | typed: `surveycore_error_replicate_fpc_invalid` |  |  | agree |  |
| R39 | fpc | NA | refuse: missing value where TRUE/FALSE needed | typed: `surveycore_error_replicate_fpc_invalid` |  |  | agree |  |
| R40 | fpctype | not a known fpctype | refuse: 'arg' should be one of "fraction", "correction" | typed: `surveycore_error_replicate_fpc_invalid` |  |  | agree |  |
| R41 | data | 0 rows | refuse: missing value where TRUE/FALSE needed | typed: `surveycore_error_empty_data` |  |  | agree |  |
| R42 | data | 1 row | accept | typed: `surveycore_error_single_row` |  | typed surveycore_error_single_row | surveycore stricter |  |
| R43 | weights | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| R44 | na_weights | not a known choice | accept | untyped: `'arg' should be one of "fail", "warn", "allow"` |  | accept | surveycore stricter, untyped | #524 |
| R45 | repweights | a named column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| W00 | (valid) | valid design | accept | accept | ok | accept | agree (accept) |  |
| W01 | subset | NA on one row | refuse: missing values in 'subset' | typed: `surveycore_error_subset_na` |  |  | agree |  |
| W02 | subset | numeric 0/1 column | refuse: 'length = 2' in coercion to 'logical(1)' | typed: `surveycore_error_subset_not_logical` |  |  | agree |  |
| W03 | subset | TRUE on every row | accept | typed: `surveycore_error_subset_degenerate` |  | accept | surveycore stricter |  |
| W04 | subset | FALSE on every row | refuse: subscript out of bounds | typed: `surveycore_error_subset_degenerate` |  |  | agree |  |
| W05 | strata2 | NA on a phase 2 row | refuse: missing values in `strata' | warn: `surveycore_warning_psu_multi_strata` | error: missing value where TRUE/FALSE needed |  | GAP: accepts | #486 |
| W06 | strata2 | a stratum with no phase 2 row | refuse: Some phase-2 strata have zero sampling fraction | accept | ok |  | GAP: accepts | #520 |
| W07 | probs2 | NA on a phase 2 row | refuse: missing values in `prob' | typed: `surveycore_error_probs2_invalid` |  |  | agree |  |
| W08 | probs2 | zero on a phase 2 row | accept | typed: `surveycore_error_probs2_invalid` |  | typed surveycore_error_probs2_invalid | surveycore stricter |  |
| W09 | probs2 | negative on a phase 2 row | accept | typed: `surveycore_error_probs2_invalid` |  | typed surveycore_error_probs2_invalid | surveycore stricter |  |
| W10 | probs2 | above 1 on a phase 2 row | accept | accept | ok | accept | agree (accept) |  |
| W11 | probs2 | Inf on a phase 2 row | accept | typed: `surveycore_error_probs2_invalid` |  | typed surveycore_error_probs2_invalid | surveycore stricter |  |
| W12 | probs2 | character column | refuse: invalid 'type' (character) of argument | typed: `surveycore_error_probs2_invalid` |  |  | agree |  |
| W13 | fpc2 | NA on a phase 2 row | refuse: missing values in `fpc' | accept | error: missing value where TRUE/FALSE needed |  | GAP: accepts | #486 |
| W14 | fpc2 | mixes sizes and fractions | refuse: Must have all fpc>=1 or all fpc<=1 | accept | ok |  | GAP: accepts | #486 |
| W15 | fpc2 | below the phase 2 count in a stratum | refuse: FPC implies >100% sampling in some strata | accept | ok |  | GAP: accepts | #521 |
| W16 | fpc2 | negative in one stratum | refuse: Must have all fpc>=1 or all fpc<=1 | accept | ok |  | GAP: accepts | #521 |
| W17 | fpc2 | zero in one stratum | refuse: Must have all fpc>=1 or all fpc<=1 | accept | se NaN |  | GAP: accepts | #521 |
| W18 | fpc2 | character column | refuse: Weights not supplied and can't be computed from fpc. | accept | ok |  | GAP: accepts | #522 |
| W19 | ids2 | NA on a phase 2 row | refuse: missing values in `id' | accept | ok |  | GAP: accepts | #516 |
| W20 | method | not a known method | refuse: 'arg' should be one of "full", "approx", "simple" | untyped: `'arg' should be one of "full", "approx", "simple"` |  |  | GAP: untyped | #524 |
| W21 | strata2 | NA on a phase-1-only row | refuse: Some phase-2 strata have zero sampling fraction | accept | ok |  | GAP: accepts | #515 |
| W22 | subset | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
| W23 | strata2 | column not in data | refuse: object 'nope' not found | untyped: `vctrs_error_subscript_oob: Can't select columns that don't exist. Column `nope` doesn't exist.` |  |  | GAP: untyped | #523 |
