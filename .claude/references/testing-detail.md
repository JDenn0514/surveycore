# Testing: worked examples

The rules are in `.claude/rules/testing-standards.md` and
`.claude/rules/testing-surveycore.md`. This file shows how to apply them.
Read it when you write a new test file and the rule tables do not make the
pattern clear. `tests/testthat/test-source-conventions.R` checks some rules
automatically, for example that no test uses `describe()`.

## Test data

`make_survey_data()` and `test_invariants()` are in
`tests/testthat/helper-test-data.R`. Read the generator's formals there.
Do not copy them into a spec or a plan.

Build edge-case data inline in the test. Never add an edge-case parameter
to the generator:

```r
# Correct: inline, and the reader sees the atypical value
test_that("as_survey() rejects a weight column with a zero", {
  df <- data.frame(x = 1:5, w = c(1, 0, 1, 1, 1))
  expect_error(
    as_survey(df, weights = w),
    class = "surveycore_error_weights_nonpositive"
  )
})

# Wrong
df <- make_survey_data(edge = "zero_weight", seed = 1)
```

## Where `test_invariants()` goes

Call it in the first block of the file that builds with a constructor.
Later blocks in the same file that use that constructor do not call it:

```r
# First as_survey() block in the file: it carries the call.
test_that("as_survey() creates a survey_taylor for a stratified design", {
  df <- make_survey_data(seed = 1)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata)
  test_invariants(d)
  expect_true(S7::S7_inherits(d, survey_taylor))
})

# A later as_survey() block in the same file: no call.
test_that("as_survey() records the strata column", {
  df <- make_survey_data(seed = 1)
  d <- as_survey(df, ids = psu, weights = wt, strata = strata)
  expect_identical(d@variables$strata, "strata")
})
```

A file that also builds with `as_survey_replicate()` has one more call, in
its first replicate block.

## Private helpers

Test a helper through the public API first. Write a direct test only when
no public call reaches the branch, and mark the title `[direct]`.
`tests/testthat/test-calibration.R` has examples:

```r
test_that(".apply_caldata_projection() errors on dimension mismatch between u and cd$w [direct]", {
  ...
})
```

## `# nocov`

The comment on the line after `# nocov start` says why no public call can
reach the branch. From `R/analysis-corr-latent.R`:

```r
# nocov start
# Defensive: ρ is clamped by stats::optimize() bounds to (-1 + eps, 1 - eps),
# so sqrt(1 - rho^2) > 0 whenever this helper is invoked from the MLE path.
if (!is.finite(denom) || denom <= 0) {
  return(list(ll = -Inf, any_floor_active = TRUE))
}
# nocov end
```

## Oracle tests against `survey`

Oracle tests are in these files:

- `tests/testthat/test-variance-taylor.R`
- `tests/testthat/test-variance-replicate.R`
- `tests/testthat/test-variance-twophase.R`
- `tests/testthat/*-numerical.R`

Read the oracle rule in `.claude/rules/testing-surveycore.md` before you
write one. This block from `test-variance-taylor.R` shows the shape: both
sides built from the same data, and the SE and bounds asserted.

```r
test_that("get_means() Taylor SE matches survey::svymean() — NHANES", {
  skip_if_not_installed("survey")
  d <- nhanes_2017[nhanes_2017$ridstatr == 2, ]
  sc <- as_survey(
    d, ids = sdmvpsu, strata = sdmvstra, weights = wtmec2yr, nest = TRUE
  )
  sv <- survey::svydesign(
    ids = ~sdmvpsu, strata = ~sdmvstra, weights = ~wtmec2yr,
    data = d, nest = TRUE
  )
  sc_mean <- get_means(sc, bpxsy1, variance = c("se", "ci"))
  sv_mean <- survey::svymean(~bpxsy1, sv, na.rm = TRUE)
  expect_equal(sc_mean$mean, coef(sv_mean)[["bpxsy1"]], tolerance = 1e-10)
  expect_equal(sc_mean$se, as.numeric(survey::SE(sv_mean)), tolerance = 1e-8)
  expect_equal(sc_mean$ci_low, confint(sv_mean)[1], tolerance = 1e-6)
  expect_equal(sc_mean$ci_high, confint(sv_mean)[2], tolerance = 1e-6)
})
```

## Section order in a test file

`test-constructors.R`:

1. Happy paths: one block per design type per constructor.
2. Error paths: one block per class in `plans/error-messages.md`.
3. Edge cases: one-row data, NAs in outcomes, one stratum.
4. The tidy-select interface: bare names, `c()`, `everything()`.
5. Round trips: `as_survey()` then `update_design()` returns a valid
   object.

`test-validators.R`:

1. Happy paths: validators return `invisible(TRUE)` on valid input.
2. Error paths: one block per error class.
3. Direct tests for branches that no constructor reaches.
