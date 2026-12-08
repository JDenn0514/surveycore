# archive/haven-labelled

## Summary moved from CLAUDE.md (2026-12-07)

This entry was in the root `CLAUDE.md` Reference Documents list until the agent-text cleanup. It is kept here word for word.

`archive/haven-labelled/` — `haven_labelled` handling: designs strip the class on every `@data` write and on entry to all four constructors, `survey_data(haven_class = TRUE)` rebuilds it, the `survey`-package conversion routes capture metadata, `set_val_labels()` accepts a labelled column, and polychoric accepts whole-valued doubles (shipped; PRs #186–#204). Read `decisions-haven-labelled.md` first: it records seven SETTLED decisions, D1 to D7, and three of them resolve a HOLD. The planning documents were corrected nine times against measurement during the build. Nine documents the decisions cite are not in the repository — the pipeline archived no measurement artifacts until issue #217. Every citation of them carries `[not archived]`, and each affected file lists them below its title
