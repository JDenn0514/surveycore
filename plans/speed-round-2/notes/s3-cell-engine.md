# S3 hand-over: the cell engine (branch refactor/s3-cell-engine)

For the workers of the freqs engine and the quantiles engine. Read
`s1-cell-loop-interface.md` first: the engine sits inside the `compute`
step of `.run_cells()`, and nothing in `.run_cells()` changed.

## Where it is

`R/analysis-helpers.R`, section "The cell engine", after `.run_cells()`.
Plain R. Nothing is stored on the design, nothing is cached.

## How a statistic uses it

The pattern in `.mean_cells()`, `.total_cells()`, `.ratio_cells()`:

```r
eng <- .cell_engine_setup(design, cells, keep, na.rm)
out <- if (!is.null(eng)) .xxx_cells_engine(eng, ..., cells$min_cell_n, call = call)
out %||% .xxx_cells_by_cell(...)   # the old body, unchanged
```

Conditions that must come before the engine (freqs: the mixed-preface
warning; totals: the all-NA abort/warning of `.expand_level_indicators()`)
run before `.cell_engine_setup()`.

The statistic's engine step must return NULL *before it raises any
condition* when it cannot finish (a non-finite value or influence value, a
zero ratio denominator). The per-cell path then raises everything in its
own order.

## The parts

- `.cell_engine_setup(design, cells, keep, na.rm)`: NULL for na.rm = FALSE,
  a class other than survey_taylor / survey_replicate, a calibrated design,
  zero cells, a non-finite weight, and (Taylor) what
  `.cell_engine_psu_frame()` refuses. `keep` is a full-length logical (the
  rows whose values may enter, e.g. `!is.na(x)`), or NULL. Returns `eng`:
  route ("taylor"/"replicate"), rows (data rows in a cell, ascending), g
  (cell of each row, 1..n_cells), n_cells, w (weights on rows), n_g (rows
  per cell), w_sum (weight total per cell), live (`n_g > 0 & w_sum > 0`:
  the cells the per-cell path does not return empty), lonely_psu, vars.
  The class, na.rm and calibration checks are in `.cell_engine_route()`. Taylor adds pf
  (the PSU frame) and psu (PSU of each row). Replicate adds rep_mat (n x R
  double).
- `.cell_engine_psu_frame(mats, lonely_psu)`: one row per stage-1 PSU;
  fields psu, n_psus, strata, n_psu, fpc. NULL for: a later stage with a
  population size; an unknown lonely.psu value
  (`.cell_engine_lonely_known()`); an FPC that is NA or not constant in a
  stratum (`.cell_engine_f_ok()`; the vendored loop is row-order dependent
  there).
- `.cell_engine_sums(x, g, n_cells)`: n_cells x k sums by dense key. Each
  sum is `colSums()` over the cell's rows in row order (rows sorted by a
  stable `order(g)`). Do not use `rowsum()` for a value that is compared
  with 0 or divided by: it adds in double precision, while `sum()` and
  `colSums()` add in extended precision. The review found two defects
  from `rowsum()` sums: a ratio denominator that cancels to exactly 0
  came out 5.6e-17 (no abort), and a group of one repeated value got a
  noisy mean and a made-up deff (1.87 in place of NaN). Freqs
  proportions and quantile cumulative weights have the same risk.
  `rowsum()` stays right for the PSU totals of influence values, because
  `.svy_onestage()` on the per-cell path uses `rowsum()` there too.
- A design whose main weight fails the class validator (0 or below,
  infinite, not numeric; a file saved before the check) must take the
  per-cell path: `.cell_engine_route()` returns NULL for it through
  `.cell_engine_weights_valid()` (fix/engine-weight-abort). The per-cell
  path's column write aborts with `surveycore_error_weights_nonpositive`
  there, and that abort must stay. A freqs or quantiles engine that uses
  `.cell_engine_setup()` gets this for free; one that does not must make
  the same check.
- `.cell_engine_psu_totals(eng, infl)`: infl is n_rows x k; returns
  n_psus x (n_cells*k), column `(cell-1)*k + j`. Built as an n_b x cols matrix (zero
  outside the row's cell) summed by PSU in blocks of `ENGINE_PSU_BLOCK`
  (32) columns. Do not key a `rowsum()` by (cell, PSU): with 24 cells and
  3,000 PSUs it hashes 72,000 keys, 36 ms against 16 ms. One column uses a
  padded vector `rowsum()`.
- `.cell_engine_taylor_se(eng, tot, live, call)`: one `.svy_onestage()` on
  the live columns. Lonely-PSU aborts fire here, only when a column is
  live (as the per-cell path). Returns se (NA where not live) and v (NA
  rows/cols where not live).
- `.cell_engine_rep_sums(eng, mult = NULL, ones = FALSE, key = eng$g,
  n_keys = eng$n_cells)`: list of R x n_keys replicate totals, `ones` first
  then one per column of mult. One key is one `crossprod()` (as the per-cell
  path); more keys
  is `rowsum()` of `rep_mat * m` by key. A categorical statistic can key
  by (cell, level) with `ones = TRUE` and read every level in one pass
  (`.total_cells_engine()` does).
- `.cell_engine_rep_se(eng, theta, est, live, call)`: one `.svy_rep_var()`
  per live column in column order (NA replicates dropped, all-NA aborts as
  before), one `.svy_rep_vcov()` for v.
- `.cell_engine_srs_var(eng, y)`: `.srs_mean_var()` of every cell and
  column; n is the nonzero-weight count (Taylor) or the row count
  (replicate).
- `.cell_engine_small(n, min_cell_n)`: the small-cell counts.

Return v (not NULL) on both routes: `get_*()` passes `run$v` to
`.attach_joint_vcov()`, which then ignores `run$joint`. The engine steps
return `joint = NULL`.

## Things learned

- Output order of a k-column statistic is cell by cell, columns inside:
  `as.vector(t(cells_by_k_matrix))`.
- The per-cell paths of factor totals and Taylor ratios write columns to
  `design@data`, which runs the weight validator. On a legacy design with a
  zero main weight that aborts (`surveycore_error_weights_nonpositive`).
  The engine writes nothing, so those calls now return a result. Freqs
  may have the same write; decide whether to keep or drop that abort.
- `.svy_onestage()` gets clusters `seq_len(n_psus)` on the PSU frame, so
  its own PSU `rowsum()` is on n_psus rows.
- Equivalence harness: `tests/testthat/test-analysis-cell-engine.R` has
  `by_cell(fn)` (mocks `.cell_engine_setup()` to NULL) and
  `expect_engine_matches(fn, warn)`. The golden file
  `test-analysis-cell-equivalence.R` (tolerance 1e-12) passed unchanged.
