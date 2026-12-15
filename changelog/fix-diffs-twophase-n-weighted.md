# Changelog: fix/diffs-twophase-n-weighted

**Branch:** `fix/diffs-twophase-n-weighted`
**Status:** Complete
**Date:** 2026-12-15

## Summary

Closes #500. `get_diffs(n_weighted = TRUE)` on a two-phase design returned
`n_weighted` equal to `n`. A two-phase design has no single weight column
(`@variables$weights` is `NULL`), so the sum fell back to counting rows.

## Change

`get_diffs()` now sums the weights the fit uses, from `.get_glm_weights()`
in `R/glm.R`, over the rows that `n` counts. On a two-phase design these are
the phase 1 weight over the phase 2 probability on the phase-2 rows. On
every other design they are the weight column, as before. The fallback to
the row count is gone: every other constructor stores a weight column.

## Checked first

On the issue's frame (`n = 300`, seed 1, `method = "approx"`), before the
change:

| group | `n` | `get_diffs()` | `get_means()` | `get_freqs()` |
|---|---|---|---|---|
| A | 54 | 54 | 1332.6665 | 1332.6665 |
| B | 40 | 40 | 890.7890 | 890.7890 |
| C | 39 | 39 | 942.4313 | 942.4313 |

`get_means()` and `get_freqs()` already agreed. After the change
`get_diffs()` gives the same three values, and all three equal
`survey::svytotal(~group, d)` on the matching `survey::twophase()` design.
`method = "full"` was not checked: `get_diffs()` refuses it on a design
with no phase 2 structure, through the two-phase variance code.

## Output that moves

- `n_weighted` from `get_diffs()` on a two-phase design. No other design
  and no other column changes.

## Tests

`tests/testthat/test-analysis-diffs.R`: `get_diffs()`, `get_means()` and
`get_freqs()` agree to 1e-10 on methods `"approx"` and `"simple"`, and
`get_diffs()` matches `survey::svytotal()` to 1e-10.
