# Engineering preferences

Use these as the tiebreaker, in this order.

1. Extract repeated logic in the same PR. Do not defer it.
2. Add tests freely. CI and gate 2 fail below 95% line coverage.
3. Build what the spec needs. Add no abstraction for a future need.
4. Handle and test all-NA inputs, zero-weight rows, single-level groups and
   empty domains. Real survey data has them.
5. Prefer the explicit form: class objects in `S7_inherits()`, named error
   classes, documented assumptions.

Review checklist: `.claude/references/code-style-detail.md`.
