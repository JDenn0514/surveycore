# GitHub strategy: which workflow to use

Two skills carry the live workflows:

- `pipeline-simplified` is the default for a change with no statistical
  decision in it.
- `pipeline-spec`, then `pipeline-ship`, is for a change with a statistical
  decision: a new estimator, a variance formula, a moved default, or an
  attached paper.

`merge-main` holds the release steps.

Examples:

- **Add `method =` to `get_quantiles()`.** The literature has several
  interpolation methods. The choice is a statistical decision, so use
  `pipeline-spec`.
- **Add `sort =` to `get_freqs()`.** The default and the tie order need a
  decision, but not a statistical one. Use `pipeline-simplified`.
- **`get_means()` gives a wrong SE that `survey::svymean()` shows.** The
  correct value is known. Use `pipeline-simplified`, or `r-implement` for
  a fix in one or two functions.
- **A typo in `@param fpc`.** Commit it directly to `develop`.
