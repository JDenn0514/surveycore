## Spec Review: nonprob-warn-once — Pass 1 (2026-12-04)

Archive note: the changelog this review cites is in the surveyreports
repository, not in surveycore, so its citation carries `[no such file]`.

Six lenses, run as four Explore agents (sonnet): DRY + Engineering (L1, L5),
Test Completeness (L2), Contract + Edge Cases (L3, L4), API Coherence (L6).
Each finding below keeps its lens tag. Full agent text is summarised, not
copied.

Verdict on D1 (frame-walk marker), all lenses: sound and proportionate. No
lens found a simpler mechanism that meets the contract without editing about
15 functions. L3/L4 confirmed in R that `environment(f)` is identical to
`asNamespace("surveycore")` for the 14 raising functions,
`anova.survey_glm_fit` and `update.survey_glm_fit`.

### BLOCKING

**B-1 (L2 T-1): The anova rows leave out the second warning class.**
Section: test-spec "How to count warnings", rows 2.5–2.8. `get_anova()` and
`anova()` also raise `surveycore_warning_nonprob_inference`
(`R/glm-anova.R:756`), so the rows fail as written. The tester cannot read
measurements.md. Fix: write the class vector and `n` into each row; state what
the setup `survey_glm()` call raises; drop "in the order the call raises it"
(the helper ignores order).

### NEEDS-DECISION

**N-1 (L6 1, 2; L3/L4 3; L1/L5 2): What "one user-facing call" means across
callers outside surveycore.** Under D1 the outermost surveycore frame is the
call. So a user loop or wrapper calling `get_freqs()` N times gives N copies,
and one `surveyreports::export_crosstab()` call gives one copy per internal
`get_freqs()` / `get_effective_n()` call (one per variable per banner). The
surveyreports changelog `test-quiet-suite-warnings.md` [no such file] counts 622 copies of
this class in its suite. Options: (A) keep D1, state the limit in Scope, D1,
NB-2 and NEWS, add edge rows and tests, file a surveyreports issue to muffle
and re-raise once; (B) add an exported scope helper a downstream package wraps
its body in; (C) do nothing.

### REQUIRED

- **R-1 (L3/L4 1):** `update()` on a `survey_glm_fit` re-runs `survey_glm()`
  and raises the warning today. Add it to the function list (16), NB-2, the
  nested-routes table, and one test.
- **R-2 (L3/L4 2):** The warning table's "When" column says "computes at least
  one variance". The real trigger is reaching the SRS branch of a dispatcher;
  `min_cell_n` above every cell, an empty domain and an all-NA outcome still
  raise one copy. Reword; add edge rows with count 1.
- **R-3 (L1/L5 1):** State how the helper gets the namespace
  (`environment(.warn_nonprob_srs_fallback)` or `topenv(environment())`), that
  frames compare by `identical()`, and why a skipped anonymous closure is safe.
- **R-4 (L1/L5 2):** Re-entrant code (a handler or `on.exit` hook that calls
  `get_means()` while another surveycore call is on the stack) shares the outer
  call's single copy. State it as accepted, or as out of scope.
- **R-5 (L2 T-2):** Row 3.2 nests `expect_warning()` inside `expect_error()`,
  so the warning is never asserted. Invert the nesting, record the measured
  order, and add a row for an error raised before any warning.
- **R-6 (L2 T-3):** Row 7.3 compares the baseline to figures the builder writes
  itself. Close it with a rule: the other three figures (120, 84, 61) stay
  unchanged, and total = 265 + the new SRS count.
- **R-7 (L2 T-4):** Rule 5 (warning position unchanged) has no test row, and
  `expect_warning_count()` cannot test order. Add a row or state that order is
  untested and why.

### SUGGESTION

- **S-1 (L1/L5 3, L3/L4 4):** Require tests that a second call after an error
  and after a muffled call raises its own copy; specify
  `exists(..., inherits = FALSE)`; state that a muffled first copy silences the
  rest of that call.
- **S-2 (L1/L5 4):** Remove restatements: rule 1 vs the count table, rules 6/7
  vs D1, the dispatcher list in three places, the function list in two.
- **S-3 (L1/L5 5):** D4: say the template has no interpolated variable, so
  moving `cli_warn()` into a helper (new `.envir`) leaves the text unchanged.
- **S-4 (L2 T-5, T-6, T-8; L6 3, 4; L3/L4 5):** More collection rows (nested
  function, mixed members); count-0 anova rows on a taylor fit; extra
  multi-variable and multi-term rows; an inference co-raise edge row; a row
  for a function in another namespace calling `get_freqs()` twice (2 copies);
  NB-2/NEWS note that a collection copy names no member.
- **S-5 (L2 T-7):** Row 3.3 uses `suppressWarnings()` against the test rules;
  replace it or drop it.
- **S-6 (L3/L4 6, L6 5):** NEWS wording: not every route was "per cell"
  (`survey_glm()` was per call; the nested routes repeated by nesting). Add a
  class-based `suppressWarnings(classes = )` tip.
- **S-7 (L3/L4 7):** The baseline paragraph should record the OS that produced
  the figures.

## Summary (Pass 1)

| Severity | Count |
|---|---|
| BLOCKING | 1 |
| NEEDS-DECISION | 1 |
| REQUIRED | 7 |
| SUGGESTION | 7 |

**Verdict: NEEDS-DECISION.** The mechanism is sound. The gaps are one missed
route, a wrongly worded trigger, untested or wrongly nested test rows, and the
unstated meaning of "per call" for callers outside surveycore.
