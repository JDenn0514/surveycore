# Code health review: group C

Scope: R/core-metadata.R, R/core-constructors.R, R/core-validators.R,
R/core-classes.R, R/utils.R, R/methods-conversion.R, R/methods-print.R,
R/metadata-infer.R, R/update-design.R. Read only. Worktree at origin/develop.
Every copy count below comes from a Grep on one distinctive line.

## Triage

Every function with CCN > 20 has a verdict. Rows below the line (CCN 20 and
under) are the ones I read anyway.

| file:line | function | CCN | verdict | reason |
|---|---|---|---|---|
| R/core-constructors.R:209 | as_survey | 59 | Simplify: extract function | Lines 449-621 are one 170-line job at nesting 5 (the multi-stage FPC checks: too-many-stages, partial-stages, NA, non-positive, ambiguous, smaller-than-n, not-constant); move it to `.validate_multistage_fpc(fpc_vars, ids_vars, strata_var, nest, data)`, and the two-variant SRS warning (349-379) to `.warn_srs_no_weights(ids_vars)`. |
| R/core-metadata.R:4027 | .extract_haven_metadata | 45 | Simplify: named predicate | The preface, note and universe blocks are the same 8-line `!is.null && is.character && nzchar(x[[1L]])` test on three attributes; one `.first_nonempty_string()` predicate removes most of the CCN (see C6). |
| R/utils.R:965 | .as_transformation_record | 43 | The metric misleads | 33 lines, one level deep; the CCN is five `%||%` defaults and one already-named `ok` predicate with one term per line. |
| R/core-metadata.R:107 | .parse_setter_input | 42 | Leave it | A parser for three calling conventions with five typed conditions; the guards already return early and run flat. Small cut: `is_named_char_vec` and `is_named_list` share three of four terms. |
| R/core-metadata.R:3774 | classify_question_type | 40 | Simplify: extract function | Lines 3776-3827 are the dots-or-variable resolution copied in four other functions (C4); the group-numbering loop at 3864-3881 is `match(key, unique(key))` with NA prefaces given unique keys. |
| R/core-constructors.R:2215 | as_survey_nonprob | 39 | Simplify: extract function | The repweights branch (2281-2449) is one job (type alias, type check, rscales, scale, provenance) and fits `.resolve_nonprob_repweights()`; the reference_sample check is copied in both branches (C11). |
| R/metadata-infer.R:180 | infer_question_prefaces | 39 | Simplify: extract function | Detection (separator pass and LCP pass) and application are two jobs in one body; `.detect_preface_groups(labels, sep, min_vars, lcp_min)` returns the group list the apply loop reads. The inline class check copies `.check_is_survey_or_df()` (C17). |
| R/core-metadata.R:2973 | set_var_extra | 35 | Simplify: named predicate | The 7-term ambiguous-wrap condition (2985-2993) needs its comment to read; the rest is the setter loop of C3. |
| R/core-constructors.R:1160 | as_survey_replicate | 31 | Simplify: extract function | The Fay step (1330-1390) is one job, `.resolve_fay_rho(type, rho, n_rep)` returning rho and scale; the scale `switch()` is already a lookup and stays. |
| R/update-design.R:95 | update_design | 31 | Simplify: split by responsibility | Each class branch is its own function; the calibration warning and the validate-and-commit block are copied in both branches (C9). |
| R/core-metadata.R:2372 | set_var_label | 29 | Simplify: named predicate | The old-positional test (2379-2385) nests `if (!is.null(nms[[1L]]))` inside `nzchar()` inside `&&`; name it `.is_old_positional_call(dot_quos)`. The loop is C3. |
| R/core-metadata.R:2485 | set_val_labels | 27 | Simplify: extract function | Only the labels-named check and `.validate_val_labels()` call are its own; the rest is C3. |
| R/utils.R:2071 | .validate_phase2_fpc_strata | 27 | Simplify: extract function | Three independent column checks in a row (ids2 2084-2104, strata2 2106-2163, fpc2 2165-2265); one helper per column keeps each under 60 lines. |
| R/core-metadata.R:3312 | set_higher_is | 26 | Simplify: extract function | Its own ambiguous and no-vars checks (3320-3340) fire before `.parse_setter_input()`, so the parser's checks for the same cases are dead for this caller (C4). |
| R/core-metadata.R:2803 | set_missing_codes | 25 | Simplify: extract function | Only the not-a-list check is its own; the bare-vector wrap and loop are C3. |
| R/core-metadata.R:3103 | set_sata | 25 | Simplify: extract function | Line-for-line the same body as set_reverse_coded (C4). |
| R/core-metadata.R:3550 | set_reverse_coded | 25 | Simplify: extract function | Line-for-line the same body as set_sata (C4). |
| R/core-metadata.R:1625 | set_dataset_metadata | 24 | Leave it | Twelve numbered validation rules, each a separate condition, run before any write so a rejected call is atomic. |
| R/metadata-infer.R:20 | .collect_labels_survey | 23 | Simplify: named predicate | 21 lines at nesting 3; the 4-term label test is the C6 predicate, and the function is `.collect_labels_df(x@data)` with metadata labels laid over it. |
| R/utils.R:1303 | .coerce_field_date | 23 | The metric misleads | 25 lines of guard clauses, each one early `return(NULL)`. |
| R/utils.R:1635 | .build_cluster_matrices | 23 | Leave it | Six numbered steps build four matrices for a k-stage design; the `stopifnot()` block adds 7 to the CCN by itself. |
| R/core-constructors.R:2608 | as_survey_collection | 22 | Simplify: extract function | The explicit-group and adopt-from-members branches (2643-2770) are one job, `.resolve_collection_groups(surveys, group_quo)`; the divergence loop is `any(!vapply(..., identical))`. |
| R/methods-conversion.R:677 | .find_col_by_value | 22 | The metric misleads | 20 lines, one loop, one 4-term condition and one early return. |
| R/methods-print.R:531 | print(survey_twophase) | 22 | The metric misleads | A flat run of one-line `if (!is.null(p2$x)) cli_bullets(...)` field lines; C10 removes the shared header and footer blocks. |
| --- | --- | --- | --- | --- |
| R/methods-conversion.R:1236 | .from_svydesign_phase2 | 20 | Leave it | Two source shapes (call present or not) for four phase 2 fields, then one collision check per generated column. |
| R/methods-print.R:108 | .print_dataset_block | 20 | Leave it | Display rules for three lines with one-sided date ranges; each branch is one output case. |
| R/methods-conversion.R:498 | .as_svydesign_twophase | 19 | The metric misleads | Flat `if (!is.null(p2)) .to_formula(...) else NULL` field lines. |
| R/methods-print.R:258 | print(survey_taylor) | 19 | The metric misleads | Flat section flags; C10 covers the copied sections. |
| R/utils.R:1026 | .promote_column_flags | 19 | Leave it | Per-attribute validity rules and one collected warning. |
| R/utils.R:1377 | .check_dataset_key_value | 19 | Leave it | Two modes and two key types with distinct messages; already the single source for the value table. |
| R/utils.R:1468 | .read_dataset_attributes | 17 | Leave it | The seven-attribute read order and legacy fallback are the spec. |
| R/utils.R:1809 | .is_valid_rho | 16 | The metric misleads | The whole body is one named predicate. |
| R/core-metadata.R:846 | extract_missing_codes | 15 | Simplify: extract function | Its data_frame branch is `.format_list_result()` with two column names changed (C5). |

## DRY findings

### C1. Survey-slot vs column-attribute read and write branch

- Copies: 19 reads and 12 writes of the form
  `if (S7::S7_inherits(x, survey_base)) x@metadata@<slot>[[v]] else attr(x[[v]], "<attr>", exact = TRUE)`.
  Reads: R/core-metadata.R extract_var_label:519, extract_val_labels:583,
  extract_question_preface:659, extract_var_note:727, extract_universe:796,
  extract_missing_codes:862, extract_var_extra:973, extract_metadata:1090
  (six slots in one block), extract_sata:3252, extract_higher_is:3491,
  extract_reverse_coded:3704, classify_question_type:3845 and 3861;
  R/metadata-infer.R infer_question_prefaces:318.
  Writes: R/core-metadata.R set_var_label:2435, set_val_labels:2546,
  set_question_preface:2617, set_var_note:2689, set_universe:2761,
  set_missing_codes:2865, set_var_extra:3044, set_sata:3164,
  set_higher_is:3400, set_reverse_coded:3615; R/metadata-infer.R:343-350.
- What differs: only the slot name and the attribute name, and the pairing is
  fixed (variable_labels/label, value_labels/labels,
  question_prefaces/question_preface, notes/note, universe, missing_codes,
  var_extra, sata, higher_is, reverse_coded).
- Helper: a constant `.metadata_attr_names` (named character vector, slot to
  attribute), plus `.get_var_meta(x, slot, var)` and
  `.set_var_meta(x, slot, var, value)` using `S7::prop()`. Two files use it, so
  R/utils.R.
- Safe: yes. Pure lookup; no message or class involved.

### C2. Extractor variable selection and per-variable lookup

- Copies (distinctive line `var_names <- if (...length() == 0L) {`, 9 copies):
  R/core-metadata.R extract_var_label:509, extract_val_labels:573,
  extract_question_preface:649, extract_var_note:717, extract_universe:786,
  extract_missing_codes:852, extract_var_extra:963, extract_metadata:1080,
  extract_sata:3239. Each is 8 lines, followed by an 8-line
  `stats::setNames(lapply(...))` lookup (C1).
- Four whole functions are the same 30 lines: extract_var_label,
  extract_question_preface, extract_var_note, extract_universe. They differ in
  three values: fn_name, slot, and output column name.
- Helper: `.select_var_names(x, ..., error_call = rlang::caller_env())` in
  R/core-metadata.R; and `.extract_scalar_meta(x, ..., slot, col_name,
  fn_name, format, fill, call)` for the four scalar extractors.
- Safe: only with care. `tidyselect::eval_select()` names the function that
  called it in its errors. Today that is the exported extractor. The helper
  must pass `error = error_call` through, or a bad selection reports
  `.select_var_names()`. Run the snapshot tests.

### C3. Unified setter loop (not-found warning, validate, write)

- Copies (distinctive line `"Variable {.field {var_name}} not found in "`, 7
  copies, 22 lines each): R/core-metadata.R set_var_label:2419,
  set_val_labels:2513, set_question_preface:2601, set_var_note:2673,
  set_universe:2745, set_missing_codes:2831, set_var_extra:3027.
- Also copied: the Convention 3 bare-vector wrap, 10 lines, in
  set_val_labels:2491 and set_missing_codes:2809.
- set_question_preface, set_var_note and set_universe are whole-body copies
  (40 lines). They differ in fn_name, content argument name and slot.
- What differs in the loop: slot (C1) and the content check
  (`.validate_scalar_content()`, labels-named plus `.validate_val_labels()`,
  missing-codes not-a-list, `.validate_var_extra_content()`). Pass the check as
  a function argument, not a flag.
- Helper: `.apply_setter_pairs(x, pairs, slot, check_content, call)` in
  R/core-metadata.R; `.wrap_single_vector(variable, content)` for the wrap.
- Safe: only with care. set_var_extra loops by index, so a repeated variable
  name stores the last value. The other six loop by name and
  `pairs[[var_name]]` returns the first match, so they store the first value
  twice. One loop must pick one rule, and that changes the other side's
  result for a repeated name.

### C4. Flag-style variable resolution (dots or `variable`)

- Copies (distinctive line `"{length(missing)} variable{?s} not found in {.arg x}"`,
  5 copies, about 35 lines each): R/core-metadata.R set_sata:3136-3160,
  extract_higher_is:3446-3485, set_reverse_coded:3567-3611,
  extract_reverse_coded:3659-3698, classify_question_type:3776-3827.
  The ambiguous-input abort alone has 6 copies (adds set_higher_is:3320); the
  no-vars abort has 4 (set_sata:3133, set_higher_is:3335,
  set_reverse_coded:3584, classify_question_type:3798).
- set_sata and set_reverse_coded are the same 60-line body. They differ in the
  argument name, the class prefix and the slot.
- What differs across all five: the class prefix (`sata`, `higher_is`,
  `reverse_coded`, `detect`), the fn name in the no-vars message, and what no
  input means (error for the setters and classify, all columns for the two
  extractors). Three plain values; acceptable.
- Helper: `.resolve_flag_vars(x, ..., variable, fn_name, class_prefix,
  if_empty = c("error", "all"), call)` and
  `.set_logical_flag(x, var_names, slot, value)`, both in R/core-metadata.R.
- Safe: yes, if `call` and the tidyselect error call are passed through
  (see C2). Side note: set_higher_is runs its own ambiguous and no-vars checks
  before `.parse_setter_input()`, so the parser's checks for those two cases
  never fire for it.

### C5. Long-format list result: two copies

- Copies: R/core-metadata.R .format_list_result:325-358 and
  extract_missing_codes:876-910 (30 lines each).
- What differs: two column names (`label`/`value` against
  `description`/`code`). The missing-codes copy also re-drops NULL entries the
  loop already skips.
- Second copy inside .format_list_result: its format check (306-319) is the
  same message and class as `.check_extractor_format()` (443-456). Its one
  caller, extract_val_labels:571, has already run that check, so the copy is
  reached only by the direct test in tests/testthat/test-metadata-system.R:2863.
- Helper: add `cols = c("label", "value")` to `.format_list_result()` and call
  `.check_extractor_format()` inside it.
- Safe: yes. The rendered format message is the same text, so the snapshot at
  tests/testthat/_snaps/metadata-system.md:538 holds.

### C6. Non-empty string attribute test

- Copies (6): R/core-metadata.R .extract_haven_metadata:4042 (label),
  4065 (question_preface), 4075 (note), 4085 (universe);
  R/metadata-infer.R .collect_labels_survey:26, .collect_labels_df:49.
- What differs: three copies (preface, note, universe) leave out
  `length(x) > 0L`. On a `character(0)` attribute, `nzchar(x[[1L]])` raises a
  base "subscript out of bounds" error inside `as_survey()`.
- Helper: `.first_nonempty_string(a)`, returning `a[[1L]]` or NULL, in
  R/utils.R (two files use it). `.collect_labels_survey()` then becomes
  `.collect_labels_df(x@data)` with stored labels laid over it.
- Safe: only with care. The three short copies change from a base error to a
  silent skip for a zero-length attribute. That is a fix, and it needs a test.

### C7. Per-column slot lists that drifted apart

- Copies: R/core-validators.R .rename_metadata_keys:708 (7 slots) and
  .delete_metadata_col:750 (6 slots). `survey_metadata` (R/core-classes.R:189)
  has 11 per-column slots.
- What differs: rename skips universe, missing_codes, higher_is and
  reverse_coded. Delete skips those four and sata. After a surveytidy
  `rename()`, those values stay keyed under the old name. After `select()`,
  they stay for a removed column. CLAUDE.md says metadata renames and deletes
  with the column, so this reads as a defect, not a choice.
- Helper: a constant `.per_column_metadata_slots` in R/utils.R, and one
  `for (s in slots) S7::prop(md, s) <- ...` loop in each function.
- Safe: no. The fix changes rename and delete behaviour for four or five
  slots. Confirm with the surveytidy side, and add tests.

### C8. Class validator weight and design-variable checks

- Weight block, 3 copies of 28 lines (distinctive line
  `wt_col <- self@data[[weights_var]]`): R/core-classes.R survey_taylor
  validator:629, survey_replicate validator:833, survey_twophase
  validator:1068. Same text and classes: weights_not_numeric,
  weights_nonpositive, then `.validate_weights_finite()`. The survey_nonprob
  copy (1505) differs on purpose (it allows zero weights) and stays.
- Design-variable block, 2 copies of 25 lines: survey_taylor validator:587 and
  survey_replicate validator:802 (missing columns, then list-columns). A third
  near copy is `.validate_design_vars()` in R/core-validators.R:318. Its
  missing-variable message ends with a period, and the validator copies do not.
- Helper: `.validate_class_weights(weights_var, data)` and
  `.validate_class_design_vars(vars, data)` in R/core-classes.R (one file).
- Safe: yes with the validator text kept. Reusing `.validate_design_vars()` is
  only with care: the message gains a final period.

### C9. update_design(): calibration warning and commit

- Copies: R/update-design.R:189-212 (taylor branch) and 263-286 (replicate
  branch). Each has the 14-line `surveycore_warning_weight_change_invalidates_calibration`
  warning and the 7-line `.should_validate` commit. They are identical.
- Helper: no new function. Move both blocks after the class dispatch, before
  the `cli_inform()`.
- Safe: yes. The order stays warning, commit, inform, and both branches
  already set `new_weights`, `new_variables` and `changed_vars`.

### C10. Print and summary sections

All in R/methods-print.R. All copies are the same cli calls in the same order.

- "Dataset:" line, 4 lines, 8 copies: 277, 447, 560, 701, 801, 859, 913, 983.
  Helper `.print_dataset_line(metadata)`, returning the display name
  invisibly.
- Metadata section of print(), 6 lines, 4 copies: 364, 495, 613, 749.
  Helper `.print_metadata_section(x, display_name)`.
- Summary footer (blank line, Dataset line, "Metadata: n of N variable(s)
  labeled"), 8 lines, 4 copies: 800, 858, 912, 982.
  Helper `.print_summary_footer(x)`.
- Data section of print() (blank line, `.data_for_print()`, `print()`,
  `.print_hidden_note()`), 4 copies: 373, 504, 622, 758. What differs: the
  design-variable vector. Helper `.print_data_section(x, n, full,
  design_vars, ...)`.
- Smaller: "Weight distribution" section, 3 copies (356, 487, 742);
  "Groups:" line, 4 copies in this group's file (284, 454, 570, 708) plus
  1019; phase 2 count, 2 copies (549, 936); IDs and strata with counts,
  4 copies in two styles (300/309, 580/584 as bullets; 837/845, 954/960 as
  text). The style split can reuse the `style` argument pattern of
  `.print_replicate_fpc()`.
- Safe: yes. Snapshot tests for print() must stay byte-identical.

### C11. as_survey_nonprob(): reference_sample check

- Copies: R/core-constructors.R:2392-2410 and 2472-2490, 17 lines each,
  identical text and class (`surveycore_error_reference_sample_nonprob`).
- Helper: `.check_reference_sample(reference_sample)` in
  R/core-constructors.R, called at both places.
- Safe: yes with the call at both places. Moving one check above the
  repweights branch instead changes which error fires first when both inputs
  are bad.

### C12. Package-installed guard

- Copies (distinctive line `must be installed to use`, 6 copies, 10 lines
  each): R/methods-conversion.R as_svydesign:239, as_tbl_svy:599 and 610,
  from_svydesign:788, from_tbl_svy:1397 and 1408. No other copy in R/.
- What differs: package name and function name.
- Helper: `.require_pkg(pkg, fn, call = rlang::caller_env())` in
  R/methods-conversion.R.
- Safe: yes, if the helper passes `call` so the error header still names the
  exported function. All six are `# nocov`.

### C13. FPC value checks: as_survey() against phase 2 (not worth it)

- Copies: R/core-constructors.R as_survey:504-619 and R/utils.R
  .validate_phase2_fpc_strata:2195-2263 share three classes
  (fpc_nonpositive, fpc_ambiguous, fpc_smaller_than_n).
- What differs: every message text, the ambiguous threshold (`<= 1` against
  `< 1`), the row scope (all rows against phase 2 rows), and the grouping
  (per-stage parents against strata2). More than two values.
- Safe: no. A shared helper would need flags for each difference. Leave both.

### C14. Inline copies of `.is_one_string()`

- Copies of `is.character(v) && length(v) == 1L && !is.na(v)` besides the
  helper at R/utils.R:1002: R/core-metadata.R .dataset_key_from_expr:1253,
  R/utils.R .match_arg_typed:663, R/utils.R .check_dataset_key_value:1390.
- Helper: call `.is_one_string()`.
- Safe: yes.

### C15. The nine replicate types

- Copies: R/core-constructors.R as_survey_replicate formals:1163-1173 and
  R/methods-conversion.R .from_svydesign_replicate:900-910 (11 lines each).
- Helper: in the conversion route, use
  `eval(formals(as_survey_replicate)$type)`, as `.match_arg_typed()` already
  does at core-constructors.R:1187. Do not move the literal out of the
  formals: the Rd usage line would then show a symbol.
- Safe: yes.

### C16. Weight column name written as a literal

- `"..surveycore_wt.."` is written out at R/methods-conversion.R:852 and 1074
  and R/methods-print.R:322. `.SURVEYCORE_WT_COL` (R/utils.R:472) holds it.
- Safe: yes. A constant, not logic; listed so the copies stay in step.

### C17. Survey-or-data-frame class check, and a dead guard

- Copies: `.check_is_survey_or_df()` R/core-metadata.R:47 and an inline copy
  in R/metadata-infer.R infer_question_prefaces:191-202. Same class and "x"
  text. The inline copy has no "v" bullet and no `call`.
- A third guard, `.check_is_survey()` (R/core-metadata.R:384, class
  `surveycore_error_not_survey`), has no caller in R/. Only
  tests/testthat/test-metadata-system.R:4325 calls it directly.
- Helper: call `.check_is_survey_or_df()`; delete `.check_is_survey()` and its
  test.
- Safe: only with care. infer_question_prefaces() gains a "v" bullet, so its
  error snapshot changes.

## Other notes

- The from_svydesign routes (R/methods-conversion.R:869 and 1129) build
  metadata with `.extract_haven_metadata(data)`. The three data-frame
  constructors use `.metadata_from_data()` and `.remove_promoted_attrs()`,
  which also promote weighting history, dataset metadata, transformation
  records and the three column flags. Not a copy, but the two routes read
  different attribute sets from the same kind of frame. Check whether that is
  intended before unifying.
- Cross-group: none of the copies above has a twin in R/analysis-*.R or the
  glm, variance, calibration or collection files. The `var_names <- if
  (...length() == 0L)` and `not found in {.arg x}` greps hit core-metadata.R
  only.
