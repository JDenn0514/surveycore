# Stage 1: Drafting a Spec Sheet

## Before Writing Anything

Use the `AskUserQuestion` tool to gather context before reading or writing
anything:

```
questions:
  - question: "Is there an existing roadmap or upstream spec to reference?"
    header: "Reference docs"
    multiSelect: false
    options:
      - label: "Yes — I'll share the path or paste the content"
        description: "Provide the document before the draft begins."
      - label: "No — draft from scratch based on this conversation"
        description: "This spec is self-contained."

  - question: "Do earlier specs in plans/ constrain this one?"
    header: "Upstream specs"
    multiSelect: false
    options:
      - label: "Yes — I'll share them"
        description: "Share before drafting so constraints are captured."
      - label: "No upstream constraints"
        description: "This spec is self-contained."
```

Wait for the user to provide any referenced documents. If a `comprehension.md`
exists from Stage 0, read it before drafting. Read all provided context before
writing a single line of the spec.

Stage 1 produces one output file, `spec.md` in the run directory (frozen
later to `plans/spec-{slug}.md`). The slug comes from `pipeline-spec`
§Setup.

---

## One-document rule

The spec holds the contracts, §Test scenarios, §Not tested and §PR map in
one document. The section list is in
`.claude/skills/pipeline-shared/references/artifact-schemas.md` §`spec.md`.
Where this file differs from that schema, `artifact-schemas.md` wins.

---

## `spec.md` writing rules

- Every public function gets a full argument table: name, type, default,
  one-sentence description. Argument order must follow `code-style.md`:
  `x`/`data` first → required NSE → required scalar → optional NSE →
  optional scalar → `...`.
- Every function gets an explicit output contract: column names, types, and the
  S3 class hierarchy.
- Every result class or S3 class with a `print()` or `format()` method must
  include a verbatim console example showing exactly what the user sees —
  including any header line (e.g., `# A <survey_means> [5 × 4]`). "Prints as
  an ordinary tibble" or similar vague description is not sufficient; if that
  is the intentional design, state it explicitly and show the exact output.
- Every error condition is listed in a table with: error class, trigger
  condition, and the message template. Class names follow:
  `"surveycore_error_{snake_case}"` or `"surveycore_warning_{snake_case}"`.
- "TBD" and "to be determined" are not allowed — flag as **GAP** with
  `> ⚠️ GAP: [description]` so they're easy to find.
- Domain estimation and grouping behavior must be specified for every analysis
  function.
- Do not restate rules already defined in `code-style.md` or
  `r-package-conventions.md`. Reference them.

---

## §Test scenarios content

These subsections go in `spec.md` §Test scenarios (schema in
`artifact-schemas.md`):

| Section | Content |
|---------|---------|
| Reference oracle | Which package/function provides the ground truth (e.g., `survey::svymean`, `survey::svyglm`) |
| Datasets | Which datasets to use for each test scenario (real datasets for numerical oracle tests; `make_survey_data()` for unit tests) |
| Per-function test plan | Happy path, error paths, warning paths, edge cases, invariants |
| Tolerances | Default: point 1e-10, SE 1e-8, CI 1e-6. Deviations require justification. |
| Profile gates | Full list per `.claude/scripts/run-gates.sh` |

---

## §Test scenarios writing rules

- Every error class in the spec gets: `expect_error(class = ...)` and
  `expect_snapshot(error = TRUE)` (dual pattern from `testing-surveycore.md` §Error layers)
- S7 validator errors (Layer 1) get `expect_error(class = ...)` only, no snapshot
- Every edge case in the spec gets a test row
- `test_invariants(obj)` runs once per constructor per test FILE — in the
  first block that builds with `as_survey()`, `as_survey_replicate()`,
  `as_survey_twophase()` or `as_survey_nonprob()`, not in every such block
- A row runs in both input modes only where the mode changes what it asserts
  (`rules/testing-surveycore.md` §both-modes rule)
- Every numerical oracle test cites the oracle function (e.g., `survey::svymean`)
  and states the tolerance
- If `comprehension.md` exists: every gotcha listed there gets a test row or
  a §Not tested entry with its reason

---

## After the Draft

Return to the leader per `.claude/agents/planner.md` §Output. The leader
runs the reviews; resolve nothing before they are complete.
