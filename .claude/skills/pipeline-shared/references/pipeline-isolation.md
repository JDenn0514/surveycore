# Pipeline isolation

The pipeline has no information barriers. Every agent reads `spec.md` and
`decisions.md`. The builder and the reviewer read everything for their PR:
the whole spec, the diff, `implementation.md`, earlier PRs' errata, and for
the reviewer the leader's gate results.

Why: the old rule kept the builder from the test scenarios, and it caused
most of the errata. replicate-scale-jkn-bootstrap traced 6 of its 10 errata
to it; domain-marker-logical D23 cost a BLOCK the same way. The break-it
check in `builder.md` and `reviewer.md` now guards against tests written to
pass the listed scenarios only.

Source: `archive/slim-pipeline/proposal-slim-pipeline.md`. Archives before
the slim pipeline used the old rule; their `test-spec.md`, `audit.md` and
`shipper.md` files come from it.
