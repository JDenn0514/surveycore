# S4 hand-over: the freqs engine (branch refactor/s4-freqs-engine)

For the worker of the quantiles engine (S5). Read `s3-cell-engine.md`
first; this note adds what S4 changed and learned.

## What S4 added to the engine (R/analysis-helpers.R)

- `.cell_engine_keep(eng, keep)`: the setup list restricted to the rows
  where `keep` is TRUE, with n_g, w_sum and live computed again. get_freqs()
  calls `.cell_engine_setup(design, cells, NULL, na.rm)` once, then keeps
  each variable's non-NA rows. The PSU frame and the 1e5 x 80 replicate
  matrix are built once per call, not once per variable. A quantiles engine
  with several variables can do the same.
- `.cell_engine_counts(eng)`: the n_g / w_sum / live lines, shared by setup
  and keep.
- `.cell_engine_psu_totals()`: with one cell, `rowsum(infl, psu)` directly,
  no zero-padded n x k copy (same bits). This took ungrouped freqs from 67 to
  49 ms. Ungrouped totals of a factor take the same path.

## The freqs step (R/analysis-freqs-helpers.R)

- `.freq_cells()` -> `.freq_cells_engine()` %||% `.freq_cells_by_cell()`.
- `.freq_cells_engine()` does every silent step for every variable first
  (levels, setup, `.freq_var_engine()`), and returns NULL before any
  condition. Only then does it raise the all-NA warning of each variable
  with no level, in variable order, then the variance step. This keeps the
  per-cell order when there are several variables.
- One column per (variable, cell, level). Taylor: the PSU totals of every
  variable are cbind()ed into one `.cell_engine_taylor_se()` call, so the
  vcov holds the cross-variable covariances. Replicate: one
  `.cell_engine_rep_se()` over the cbind()ed theta.
- Level codes: `match()` of the variable on `.get_levels()`; a factor maps
  through `match(levels(x), levels_vn)[as.integer(x)]`.
- Indicator matrix: `ind <- matrix(0, n, L); ind[cbind(seq_len(n), lvl)] <- 1`
  is much cheaper than `outer(lvl, seq_len(L), "==") * 1`.
- SRS variance: `.cell_engine_srs_var(eng, ind)` gives the per-cell bits.
  The closed form `A(1-p)^2 + (B-A)p^2` of the prototype is cheaper but not
  bit-identical; S4 kept the helper.
- Replicate denominators: one keyed sum by cell (`crossprod()` for one
  cell), numerators one `rowsum()` keyed by (cell, level). Deriving the
  denominators from the level sums saves a pass but changes the order of
  the sums.

## Things learned

- PR #588. The review pass found two inputs where `match()` or an early
  step broke parity; both now go per-cell:
  - a factor with an explicit NA level (`addNA()`): `match()` matches NA,
    `==` does not. Use `match(..., incomparables = NA)`. A quantiles engine
    that codes a factor with match() has the same trap.
  - a non-atomic column: computing every variable's levels up front raised
    its error before an earlier variable's all-NA warning. Check
    `is.atomic()` first and return NULL.

- A for loop over levels drops a class: `for (lvl in dates)` gives numbers.
  The per-cell path builds the display strings that way, so a Date variable
  shows "19723" in place of "2024-01-01" (an old defect, not fixed in S4;
  reported to the leader). `.freq_level_display()` copies the for loop so the
  engine gives the same strings. Quantiles may have the same for loop.
- A live column whose replicate estimates are all NA: the per-cell path
  aborts inside its loop. With several variables that abort comes before the
  all-NA warning of a later variable, so S4 returns NULL there and lets the
  per-cell path raise it.
- After #587 a zero, negative or infinite main weight never reaches the
  engine. An infinite weight makes the per-cell freqs path fail with a base
  R "missing value where TRUE/FALSE needed" error (old, unchanged).
- Tests: the fixtures of `test-analysis-cell-engine.R` now live in
  `tests/testthat/helper-cell-engine.R` (engine_frame, engine_taylor,
  engine_replicate, engine_lonely, engine_setup_of, by_cell,
  expect_engine_matches, engine_svyby_index). `test-analysis-freqs-engine.R`
  has `freqs_path(fn)`, which mocks the per-cell function to report the
  path a call took; copy it for quantiles.
- Grouped calls on the 600-row fixture with `group = c(group, g2)` raise the
  small-cell warning; pass `min_cell_n = 1L` where the block does not test
  it, or the suite's warning count moves.
- `svyby(~f, ~g, svymean)`: coef() names are "<g1>.<g2>:<var><level>",
  level-major; `SE()` is a groups x levels data frame, so
  `as.vector(as.matrix(SE(b)))` lines up with coef().
