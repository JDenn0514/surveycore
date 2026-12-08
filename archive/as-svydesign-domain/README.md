# archive/as-svydesign-domain

## Summary moved from CLAUDE.md (2026-12-07)

This entry was in the root `CLAUDE.md` Reference Documents list until the agent-text cleanup. It is kept here word for word.

`archive/as-svydesign-domain/` — `as_svydesign()` on a filtered design returns the domain and not the full stored sample: one internal helper indexes the converted object with `[` on the marker column, each of the three routes calls it once, the two-phase route removes no row and gives excluded rows an infinite probability (true of `twophase2` only — corrected in `archive/domain-marker-logical/`, PR #279), and the roxygen and changelog landed last (shipped; issue #245; PRs #263, #266, #267, #268, #269, #270). Read `decisions-as-svydesign-domain.md` first: D1 to D17, then one record per PR. Three things a later reader needs. PR 4 drew the arc's only tester BLOCK, for three blocks that asserted nothing about conditions. Gates 4 and 5 of PR 4's first run died to the host's memory watchdog and were re-run as a detached process, so the gate logs stay in the run directory and are not archived. One deferred item carries no GitHub issue, unlike #246, #261, #262 and #265: the stored call surviving the restriction is pinned on the Taylor route only
