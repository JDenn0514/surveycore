# as_survey() refuses weights and probs that agree [row 56]

    Code
      as_survey(df, probs = prob, weights = wt, strata = strata)
    Condition
      Error in `as_survey()`:
      x Supply `weights` or `probs`, not both.
      i A weight is 1 / the sampling probability; one sets the other.
      v Drop `probs`, or drop `weights`.

# as_survey() errors when data is not a data frame [row 1]

    Code
      as_survey(list(x = 1:5), weights = x)
    Condition
      Error in `as_survey()`:
      x `data` must be a data frame, not <list>

# as_survey() errors when data has 0 rows [row 2]

    Code
      as_survey(empty_df, weights = w)
    Condition
      Error in `as_survey()`:
      x `data` must have at least one row

# as_survey() errors when data has duplicate column names [row 3]

    Code
      df2 <- data.frame(x = 1:3, y = 4:6)
      names(df2) <- c("x", "x")
      as_survey(df2, weights = x)
    Condition
      Error in `as_survey()`:
      x Column names in `data` must be unique. Duplicates: x

# as_survey() errors when data has 1 row [row 4]

    Code
      as_survey(single_row, weights = w)
    Condition
      Error in `as_survey()`:
      x `data` has only 1 row. A survey design requires at least 2 observations.

# as_survey() errors when weights helper matches no columns [row 8]

    Code
      as_survey(df, weights = starts_with("zzz"))
    Condition
      Error in `as_survey()`:
      x `weights` matched no columns in `data`

# as_survey() errors when weights expression selects multiple columns [row 9]

    Code
      as_survey(df, weights = starts_with("wt"))
    Condition
      Error in `as_survey()`:
      x `weights` must select exactly one column, not 2

# as_survey() errors when a weight is non-positive [row 33]

    Code
      as_survey(df, weights = wt)
    Condition
      Error in `.validate_weights()`:
      x Weight column wt has 2 non-positive value(s).
      i All non-NA weights must be strictly greater than 0.
      v Remove or replace rows where wt is 0 or negative.

# as_survey() errors when a weight is Inf [row IW-1]

    Code
      as_survey(df, weights = wt)
    Condition
      Error in `.validate_weights()`:
      x Weight column wt has 2 infinite values.
      i All non-NA weights must be finite.
      v Remove or replace rows where wt is `Inf`.

# as_survey() errors when strata expression selects multiple columns [row 11]

    Code
      as_survey(df, weights = wt, strata = starts_with("st"))
    Condition
      Error in `as_survey()`:
      x `strata` must select exactly one column, not 2

# as_survey() errors when fpc expression selects multiple columns [row 13]

    Code
      as_survey(df, weights = wt, fpc = starts_with("fpc"))
    Condition
      Error in `as_survey()`:
      x `fpc` selected 2 column(s) but `ids` has only 1 stage(s).
      i FPC columns must correspond 1-to-1 with ID stages. Supply at most 1 FPC column(s).

# as_survey() errors when fpc column has NA values [row 14]

    Code
      as_survey(df, weights = wt, fpc = fpc)
    Condition
      Error in `.validate_fpc()`:
      x `fpc` column fpc contains 1 NA value(s). FPC must be fully observed.
      v Remove rows with missing FPC or set `fpc = NULL` to omit the correction.

# as_survey() errors when nest = TRUE and strata is NULL [row 15]

    Code
      as_survey(df, ids = psu, weights = wt, nest = TRUE)
    Condition
      Error in `as_survey()`:
      x `nest = TRUE` requires `strata` to be specified

# as_survey() refuses an NA main weight by default

    Code
      as_survey(df, weights = wt)
    Condition
      Error in `as_survey()`:
      x Column wt has 2 missing weights (`NA` or `NaN`).
      i Every row of a survey design needs a weight.
      v Remove those rows, or build the design with `na_weights = "warn"` to drop them.

# as_survey() names the probs column when a probs value is missing

    Code
      as_survey(df, probs = p)
    Condition
      Error in `as_survey()`:
      x Column p has 1 missing weight (`NA` or `NaN`).
      i Every row of a survey design needs a weight.
      v Remove those rows, or build the design with `na_weights = "warn"` to drop them.

# the na_weights drop warning names the column and both counts

    Code
      d <- as_survey(df, weights = wt, na_weights = "warn")
    Condition
      Warning in `as_survey()`:
      ! Dropped 1 row with a missing weight in column wt.
      i The design keeps the other 4 rows.

# as_survey() refuses a PSU in two strata with nest = FALSE (#518)

    Code
      as_survey(df, ids = psu, weights = wt, strata = strata)
    Condition
      Error in `as_survey()`:
      x psu has 1 PSU in more than one stratum: "1".
      i With `nest = FALSE`, a PSU id names one cluster in the whole design, so it must sit in one stratum.
      v Set `nest = TRUE` if PSU ids restart within each stratum.

# as_survey_replicate() refuses JKn with no rscales

    Code
      as_survey_replicate(df, weights = wt, repweights = tidyselect::all_of(
        repwt_cols), type = "JKn")
    Condition
      Error in `as_survey_replicate()`:
      x `type = "JKn"` requires `rscales`.
      i JKn replicate weights are combined weights, so the stratum factor `(n_h - 1) / n_h` reaches the variance only through `rscales`. `survey::svrepdesign()` refuses the same input.
      v Pass `rscales` with one entry per replicate column: `(n_h - 1) / n_h`, where `n_h` is the number of PSUs in the stratum the replicate drops a PSU from.

# as_survey_replicate() refuses type = "Fay" with no rho

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "Fay")
    Condition
      Error in `as_survey_replicate()`:
      x `type = "Fay"` requires `rho`.
      i `rho` is the Fay shrinkage factor the replicate weights were built with, and the Fay scale `1 / (R * (1 - rho)^2)` needs it.
      v Pass the value the survey's technical documentation gives, for example `rho = 0.5`.

# as_survey_replicate() refuses type = "Fay" with rho = 1.5

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "Fay",
      rho = 1.5)
    Condition
      Error in `as_survey_replicate()`:
      x `rho` must be a single finite number in `[0, 1)`.
      i Got <numeric>: 1.5.
      v Pass the Fay shrinkage factor as one number, for example `rho = 0.5`.

# as_survey_replicate() warning for rho with type = "BRR" shows the FR-3 text

    Code
      d <- as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"),
      type = "BRR", rho = 0.3)
    Condition
      Warning:
      ! `rho` applies only to `type = "Fay"` and was ignored.
      i The design has type "BRR" and stores no `rho`.
      v Remove `rho`, or use `type = "Fay"` if the replicate weights are Fay weights.

# as_survey_replicate() invalid-rho message names the class and at most five values

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "Fay",
      rho = "0.5")
    Condition
      Error in `as_survey_replicate()`:
      x `rho` must be a single finite number in `[0, 1)`.
      i Got <character>: 0.5.
      v Pass the Fay shrinkage factor as one number, for example `rho = 0.5`.

---

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "Fay",
      rho = numeric(0))
    Condition
      Error in `as_survey_replicate()`:
      x `rho` must be a single finite number in `[0, 1)`.
      i Got <numeric>: a value of length 0.
      v Pass the Fay shrinkage factor as one number, for example `rho = 0.5`.

---

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "Fay",
      rho = c(0.1, 0.2, 0.3, 0.4, 0.5, 0.6))
    Condition
      Error in `as_survey_replicate()`:
      x `rho` must be a single finite number in `[0, 1)`.
      i Got <numeric>: 0.1, 0.2, 0.3, 0.4, 0.5.
      v Pass the Fay shrinkage factor as one number, for example `rho = 0.5`.

# as_survey_replicate() discard warning names scale alone

    Code
      d <- as_survey_replicate(df, weights = wt, repweights = tidyselect::all_of(
        repwt_cols), type = "BRR", scale = 0.6)
    Condition
      Warning:
      ! `scale` has no effect for this replicate type and was ignored.
      i For type "BRR", the design stores the type's own value, as `survey::svrepdesign()` does.
      v Remove `scale` from the call.

# as_survey_replicate() discard warning names scale and rscales together

    Code
      d <- as_survey_replicate(df, weights = wt, repweights = tidyselect::all_of(
        repwt_cols), type = "JK2", scale = 0.6, rscales = rep(0.5, 20))
    Condition
      Warning:
      ! `scale` and `rscales` have no effect for this replicate type and were ignored.
      i For type "JK2", the design stores the type's own values, as `survey::svrepdesign()` does.
      v Remove `scale` and `rscales` from the call.

# as_survey_replicate() discard warning names rscales alone

    Code
      d <- as_survey_replicate(df, weights = wt, repweights = tidyselect::all_of(
        repwt_cols), type = "ACS", rscales = rep(0.5, 20))
    Condition
      Warning:
      ! `rscales` has no effect for this replicate type and was ignored.
      i For type "ACS", the design stores the type's own value, as `survey::svrepdesign()` does.
      v Remove `rscales` from the call.

# as_survey_replicate() raises the rho warning before the discard warning

    Code
      d <- as_survey_replicate(df, weights = wt, repweights = tidyselect::all_of(
        repwt_cols), type = "BRR", rho = 0.3, scale = 0.6)
    Condition
      Warning:
      ! `rho` applies only to `type = "Fay"` and was ignored.
      i The design has type "BRR" and stores no `rho`.
      v Remove `rho`, or use `type = "Fay"` if the replicate weights are Fay weights.
      Warning:
      ! `scale` has no effect for this replicate type and was ignored.
      i For type "BRR", the design stores the type's own value, as `survey::svrepdesign()` does.
      v Remove `scale` from the call.

# as_survey_replicate() refuses an fpc column [RF-1]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = fpc, fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` names the column fpc, and `as_survey_replicate()` does not accept an FPC column.
      i No replicate variance formula reads a finite population correction column, so a column `fpc` never changed a standard error.
      i A replicate FPC is one value per replicate: `survey::svrepdesign()` multiplies `rscales` by `1 - f`, where `f` is the sampling fraction.
      i For a Taylor series design with an FPC, use `as_survey()`.
      v Pass a number or one value per replicate column, for example `fpc = 0.05`, or write `.env$fpc` to use a variable of that name from the calling environment.

# as_survey_replicate() reads a bare column name as the column when a variable shares it [RF-1]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = fpc, fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` names the column fpc, and `as_survey_replicate()` does not accept an FPC column.
      i No replicate variance formula reads a finite population correction column, so a column `fpc` never changed a standard error.
      i A replicate FPC is one value per replicate: `survey::svrepdesign()` multiplies `rscales` by `1 - f`, where `f` is the sampling fraction.
      i For a Taylor series design with an FPC, use `as_survey()`.
      v Pass a number or one value per replicate column, for example `fpc = 0.05`, or write `.env$fpc` to use a variable of that name from the calling environment.

# as_survey_replicate() refuses fpctype on its own [RF-1b]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "BRR",
      fpctype = "correction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpctype` was supplied without `fpc`.
      i `fpctype` says how to read `fpc`: "fraction" for the sampling fraction `f`, "correction" for `1 - f`.
      v Remove `fpctype`, or pass `fpc` with it.

# as_survey_replicate() refuses a numeric fpc for every type survey refuses [RF-2]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "BRR",
      fpc = 0.1, fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` applies to `type = "JK1"`, `"JKn"` and `"other"` only.
      i The design has type "BRR", and `survey::svrepdesign()` refuses `fpc` for it too.
      v Remove `fpc`.

# as_survey_replicate() points a bootstrap fpc at the replicate weights [RF-2]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "bootstrap",
      fpc = 0.1, fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` applies to `type = "JK1"`, `"JKn"` and `"other"` only.
      i A bootstrap FPC belongs in the replicate weights, built in when the weights are drawn. `survey::svrepdesign()` also refuses a separate one.
      v Remove `fpc`.

# as_survey_replicate() requires fpctype with a numeric fpc [RF-3a]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = 0.1)
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` needs `fpctype`.
      i The same value reads as the sampling fraction `f` or as the correction `1 - f`, and the two give different standard errors.
      v Pass `fpctype = "fraction"` or `fpctype = "correction"`.

# as_survey_replicate() refuses an fpctype that is not exactly one of the two strings [RF-3b]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = 0.1, fpctype = "frac")
    Condition
      Error in `as_survey_replicate()`:
      x `fpctype` must be "fraction" or "correction".
      i Got "frac".
      v Pass `fpctype = "fraction"` or `fpctype = "correction"`.

# as_survey_replicate() wraps an fpc that fails to evaluate [RF-3c]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = no_such_variable, fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` could not be evaluated.
      i Only a bare column name is read as a column. Any other `fpc` is evaluated in the calling environment.
      v Pass a number or one value per replicate column.
      Caused by error:
      ! object 'no_such_variable' not found

# as_survey_replicate() refuses a non-numeric fpc [RF-3d]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = "0.1", fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` must be a numeric vector.
      i Got <character>.
      v Pass a number or one value per replicate column.

# as_survey_replicate() refuses an fpc of the wrong length [RF-3e]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = c(0.1, 0.2), fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` must have length 1 or 5, one value per replicate column.
      i Got length 2.

# as_survey_replicate() refuses an fpc holding NA or a non-finite value [RF-3f]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = c(0.1, NA, 0.1, Inf, 0.1), fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` contains 2 missing or non-finite values.
      i Every replicate needs a finite correction.

# as_survey_replicate() refuses an fpc outside its range [RF-3g]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = c(0.1, 1, 0.1, 1.5, 0.1), fpctype = "fraction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` has 2 values outside `[0, 1)`.
      i With `fpctype = "fraction"` each value is a sampling fraction `f` in `[0, 1)`; with `fpctype = "correction"` it is `1 - f`, in `(0, 1]`.
      v Check `fpctype`, or pass `n / N` for each replicate.

---

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "JK1",
      fpc = 0, fpctype = "correction")
    Condition
      Error in `as_survey_replicate()`:
      x `fpc` has 1 value outside `(0, 1]`.
      i With `fpctype = "fraction"` each value is a sampling fraction `f` in `[0, 1)`; with `fpctype = "correction"` it is `1 - f`, in `(0, 1]`.
      v Check `fpctype`, or pass `n / N` for each replicate.

# as_survey_replicate() errors when data is not a data frame [row 1]

    Code
      as_survey_replicate(list(x = 1:5), weights = x, repweights = starts_with("r"),
      type = "JK1")
    Condition
      Error in `as_survey_replicate()`:
      x `data` must be a data frame, not <list>

# as_survey_replicate() errors when data has 0 rows [row 2]

    Code
      as_survey_replicate(empty_df, weights = w, repweights = r1, type = "JK1")
    Condition
      Error in `as_survey_replicate()`:
      x `data` must have at least one row

# as_survey_replicate() errors when all weights are zero [row 10]

    Code
      as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
    Condition
      Error in `.validate_weights()`:
      x All values in weight column wt are zero or missing.
      i No valid (non-NA, positive) weights found.
      v Check wt for data issues or supply a different column.

# as_survey_replicate() errors when a weight is non-positive [row 33]

    Code
      as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
    Condition
      Error in `.validate_weights()`:
      x Weight column wt has 2 non-positive value(s).
      i All non-NA weights must be strictly greater than 0.
      v Remove or replace rows where wt is 0 or negative.

# as_survey_replicate() errors when a weight is Inf [row IW-1]

    Code
      as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
    Condition
      Error in `.validate_weights()`:
      x Weight column wt has 1 infinite value.
      i All non-NA weights must be finite.
      v Remove or replace rows where wt is `Inf`.

# as_survey_replicate() errors when repweights matches no columns [row 16]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("zzz"), type = "JK1")
    Condition
      Error in `as_survey_replicate()`:
      x `repweights` must select at least one column

# as_survey_replicate() errors when rscales length doesn't match n_rep [row 17]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "BRR",
      rscales = c(1, 2))
    Condition
      Error in `.validate_rscales()`:
      x Length of `rscales` (2) must equal number of replicate weights (10).

# as_survey_twophase() full-no-fpc warning message

    Code
      invisible(as_survey_twophase(phase1, subset = subset, method = "full"))
    Condition
      Warning:
      ! Phase 1 has no `fpc`, so `method = "full"` treats its sampling units as Poisson-sampled.
      i Standard errors are then conservative, often several times too large for a total.
      i With an `fpc` on the phase 1 design, the variance is that of a fixed-size sample.

# as_survey_twophase() errors when phase1 is a data.frame [row 19]

    Code
      as_survey_twophase(df, subset = subset)
    Condition
      Error in `as_survey_twophase()`:
      x `phase1` must be a survey design object (<survey_base>), not <data.frame>.
      i Create it first with `as_survey()`.

# as_survey_twophase() refuses a survey_replicate phase-1

    Code
      as_survey_twophase(phase_rep, subset = in_phase2)
    Condition
      Error in `as_survey_twophase()`:
      x `as_survey_twophase()` does not accept a <survey_replicate> phase 1.
      i Phase 1 variance for a replicate design is not implemented, and survey has no two-phase design with a replicate phase 1.
      v Build phase 1 with `as_survey()` from the design's cluster, strata and weight columns.

# as_survey_twophase() errors when subset is not provided [row 20]

    Code
      as_survey_twophase(phase1)
    Condition
      Error in `as_survey_twophase()`:
      x `subset` is required: a logical column indicating Phase 2 membership

# as_survey_twophase() errors when subset selects multiple columns [row 21]

    Code
      as_survey_twophase(phase1, subset = starts_with("subset"))
    Condition
      Error in `as_survey_twophase()`:
      x `subset` must select exactly one column, not 2

# as_survey_twophase() errors when subset column is not logical [row 22]

    Code
      as_survey_twophase(phase1, subset = phase2_int)
    Condition
      Error in `as_survey_twophase()`:
      x `subset` column phase2_int must be logical, not <integer>

# as_survey_twophase() errors when subset is all TRUE [row 23]

    Code
      as_survey_twophase(phase1, subset = all_true)
    Condition
      Error in `as_survey_twophase()`:
      x `subset` column all_true must contain both TRUE and FALSE values (non-NA). Found 200 TRUE and 0 FALSE (non-NA) value(s).

# as_survey_twophase() errors for NA in subset column [row 23b]

    Code
      as_survey_twophase(phase1, subset = phase2_na, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `subset` column phase2_na contains 1 NA value(s).
      i The phase 2 membership indicator must be fully observed for all phase 1 units.
      v Remove rows with missing `subset` values before calling `as_survey_twophase()`.

# as_survey_twophase() refuses probs2 = 0 in phase 2 [row TP-4]

    Code
      as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `probs2` column p2 has 1 invalid value in phase 2 rows.
      i Phase 2 inclusion probabilities must be finite and greater than 0: no `NA`, `NaN`, `Inf`, 0 or negative value.
      v Remove or replace the phase 2 rows where p2 is not a positive number.

# as_survey_twophase() refuses a non-numeric probs2 [row TP-4]

    Code
      as_survey_twophase(phase1, probs2 = p2, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `probs2` column p2 must be numeric, not <character>.
      i Phase 2 inclusion probabilities must be numbers.
      v Supply a numeric column of phase 2 inclusion probabilities.

# as_survey_twophase() refuses NA strata2 in phase 2 [row TP-6]

    Code
      as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `strata2` column s2 has 1 `NA` value.
      i Every row needs a phase 2 stratum, phase 1-only rows included.
      v Remove or replace the rows where s2 is `NA`.

# as_survey_twophase() refuses NA fpc2 in phase 2 [row TP-7]

    Code
      as_survey_twophase(phase1, strata2 = s2, fpc2 = N2, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `fpc2` column N2 has 1 `NA` value in phase 2 rows.
      i Every phase 2 row needs a population size or a fraction.
      v Remove or replace the phase 2 rows where N2 is `NA`.

# as_survey_twophase() refuses mixed-form fpc2 [row TP-8]

    Code
      as_survey_twophase(phase1, strata2 = s2, fpc2 = N2, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `fpc2` column N2 mixes values above 1 (population sizes) and below 1 (sampling fractions) in phase 2 rows.
      i A column holds population sizes or fractions, not both.
      v Use population sizes in every phase 2 row, or sampling fractions in every phase 2 row.

# as_survey_twophase() refuses NA ids2 in phase 2 [row CR-6]

    Code
      as_survey_twophase(phase1, ids2 = psu, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `ids2` column psu has 1 `NA` value in phase 2 rows.
      i Every phase 2 row needs a phase 2 cluster.
      v Remove or replace the phase 2 rows where psu is `NA`.

# as_survey_twophase() refuses an empty strata2 stratum [row CR-7]

    Code
      as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `strata2` column s2 has 1 stratum with no phase 2 row: "zz".
      i Each phase 2 stratum needs a phase 2 row to represent its phase 1 rows.
      v Merge each empty stratum into one that holds phase 2 rows.

# as_survey_twophase() refuses NA strata2 in a phase 1-only row

    Code
      as_survey_twophase(phase1, strata2 = s2, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `strata2` column s2 has 1 `NA` value.
      i Every row needs a phase 2 stratum, phase 1-only rows included.
      v Remove or replace the rows where s2 is `NA`.

# as_survey_twophase() refuses a zero fpc2 in phase 2 [row CR-8]

    Code
      as_survey_twophase(phase1, strata2 = s2, fpc2 = N2, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `fpc2` column N2 has 1 non-positive value in phase 2 rows.
      i `fpc2` must be population sizes (> 1) or sampling fractions (0 < f ≤ 1).
      v Remove or replace the phase 2 rows where N2 is 0 or negative.

# as_survey_twophase() refuses fpc2 below the count [row CR-9]

    Code
      as_survey_twophase(phase1, strata2 = s2, fpc2 = N2, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `fpc2` column N2 is below the phase 2 unit count of its stratum in 23 phase 2 rows.
      i A population size must be at least the number of phase 2 units sampled from it.
      v Give each stratum's population size in N2.

# as_survey_twophase() refuses a character fpc2 [row CR-10]

    Code
      as_survey_twophase(phase1, strata2 = s2, fpc2 = N2, subset = subset, method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `fpc2` column N2 must be numeric.
      i Got <character>.
      v Convert N2 to a numeric column.

# as_survey_twophase() refuses a multi-stage ids2

    Code
      as_survey_twophase(phase1, ids2 = c(psu, rowid), strata2 = strata, subset = subset,
      method = "full")
    Condition
      Error in `as_survey_twophase()`:
      x `as_survey_twophase()` does not support a multi-stage phase 2.
      i `ids2` names more than one phase 2 sampling stage, and the two-phase variance uses only the first, so the standard error would be wrong.
      v Use a single-stage phase 2: one cluster, one strata and one fpc column. Multi-stage phase 2 is not supported.

# as_survey_nonprob() rejects non-data-frame input

    Code
      as_survey_nonprob(list(y = 1:10, w = rep(1, 10)), weights = w)
    Condition
      Error in `as_survey_nonprob()`:
      x `data` must be a data frame, not <list>

# as_survey_nonprob() rejects empty data

    Code
      as_survey_nonprob(empty, weights = w)
    Condition
      Error in `as_survey_nonprob()`:
      x `data` must have at least one row

# as_survey_nonprob() rejects duplicate column names

    Code
      as_survey_nonprob(df, weights = w)
    Condition
      Error in `as_survey_nonprob()`:
      x Column names in `data` must be unique. Duplicates: w

# as_survey_nonprob() rejects missing weights argument

    Code
      as_survey_nonprob(df)
    Condition
      Error in `as_survey_nonprob()`:
      x `weights` is required for `as_survey_nonprob()`.
      i Supply the column name of your calibration weight variable (e.g., `weights = cal_wt`).

# as_survey_nonprob() rejects weights selecting multiple columns

    Code
      as_survey_nonprob(df, weights = c(w1, w2))
    Condition
      Error in `as_survey_nonprob()`:
      x `weights` must select exactly one column, not 2

# as_survey_nonprob() rejects non-positive weights

    Code
      as_survey_nonprob(df, weights = w)
    Condition
      Error in `.validate_weights()`:
      x Weight column w has 1 non-positive value(s).
      i All non-NA weights must be strictly greater than 0.
      v Remove or replace rows where w is 0 or negative.

# as_survey_nonprob() rejects an Inf weight [row IW-1]

    Code
      as_survey_nonprob(df, weights = w)
    Condition
      Error in `.validate_weights()`:
      x Weight column w has 1 infinite value.
      i All non-NA weights must be finite.
      v Remove or replace rows where w is `Inf`.

# print() produces correct output for survey_nonprob (default)

    Code
      print(d)
    Message
      
      -- Survey Design ---------------------------------------------------------------
      <survey_nonprob> (non-probability) [experimental]
      * Variance: SRS approximation (no bootstrap replicate weights)
      Sample size: 10
      
    Output
      # A tibble: 10 x 2
             y     w
         <int> <dbl>
       1     1     1
       2     2     1
       3     3     1
       4     4     1
       5     5     1
       6     6     1
       7     7     1
       8     8     1
       9     9     1
      10    10     1

# print(d, full = TRUE) produces correct output for survey_nonprob

    Code
      print(d, full = TRUE)
    Message
      
      -- Survey Design ---------------------------------------------------------------
      <survey_nonprob> (non-probability) [experimental]
      * Variance: SRS approximation (no bootstrap replicate weights)
      Sample size: 10
      Weighted N: 10
      
      
      -- Design specification --
      
      * Weights: w
      * Calibration provenance: none stored
      
      Design variables: w
      
      
      -- Weight distribution --
      
      * Range: 1 – 1
      * Mean: 1
      * CV: 0
      
      
      -- Metadata --
      
      0 variable(s) labeled
      
    Output
      # A tibble: 10 x 2
             y     w
         <int> <dbl>
       1     1     1
       2     2     1
       3     3     1
       4     4     1
       5     5     1
       6     6     1
       7     7     1
       8     8     1
       9     9     1
      10    10     1

# print(d, design_info = TRUE) produces correct output for survey_nonprob

    Code
      print(d, design_info = TRUE)
    Message
      
      -- Survey Design ---------------------------------------------------------------
      <survey_nonprob> (non-probability) [experimental]
      * Variance: SRS approximation (no bootstrap replicate weights)
      Sample size: 10
      
      
      -- Design specification --
      
      * Weights: w
      * Calibration provenance: none stored
      
      Design variables: w
      
    Output
      # A tibble: 10 x 2
             y     w
         <int> <dbl>
       1     1     1
       2     2     1
       3     3     1
       4     4     1
       5     5     1
       6     6     1
       7     7     1
       8     8     1
       9     9     1
      10    10     1

# print(d, weights_info = TRUE) produces correct output for survey_nonprob

    Code
      print(d, weights_info = TRUE)
    Message
      
      -- Survey Design ---------------------------------------------------------------
      <survey_nonprob> (non-probability) [experimental]
      * Variance: SRS approximation (no bootstrap replicate weights)
      Sample size: 10
      Weighted N: 10
      
      
      -- Weight distribution --
      
      * Range: 1 – 1
      * Mean: 1
      * CV: 0
      
    Output
      # A tibble: 10 x 2
             y     w
         <int> <dbl>
       1     1     1
       2     2     1
       3     3     1
       4     4     1
       5     5     1
       6     6     1
       7     7     1
       8     8     1
       9     9     1
      10    10     1

# print(d, metadata_info = TRUE) produces correct output for survey_nonprob

    Code
      print(d, metadata_info = TRUE)
    Message
      
      -- Survey Design ---------------------------------------------------------------
      <survey_nonprob> (non-probability) [experimental]
      * Variance: SRS approximation (no bootstrap replicate weights)
      Sample size: 10
      
      
      -- Metadata --
      
      1 variable(s) labeled
      
    Output
      # A tibble: 10 x 2
             y     w
         <int> <dbl>
       1     1     1
       2     2     1
       3     3     1
       4     4     1
       5     5     1
       6     6     1
       7     7     1
       8     8     1
       9     9     1
      10    10     1

# summary() produces correct output for survey_nonprob

    Code
      summary(d)
    Message
      
      -- Survey Design Summary -------------------------------------------------------
      Type: non-probability [experimental]
      Sample size: 10
      Weighted N: 10
      
      
      -- Design --
      
      Weights: w
      * Range: 1 – 1
      * Mean: 1
      * CV: 0
      Calibration provenance: none stored
      
      Metadata: 0 of 2 variable(s) labeled

# as_survey_nonprob() rejects non-numeric weight column

    Code
      as_survey_nonprob(df, weights = w)
    Condition
      Error in `.validate_weights()`:
      x Weight column w must be numeric.
      i Got <character>.
      v Convert with `as.numeric(w)`.

# as_survey_nonprob() rejects repweights selecting 0 columns

    Code
      as_survey_nonprob(df, weights = w, repweights = starts_with("rw"))
    Condition
      Error in `as_survey_nonprob()`:
      x `repweights` must select at least one column

# as_survey_nonprob() rejects repweights selecting exactly 1 column

    Code
      as_survey_nonprob(df, weights = w, repweights = rw1)
    Condition
      Error in `as_survey_nonprob()`:
      x `repweights` must name at least 2 replicate weight columns.
      i Replicate variance requires >= 2 replicates. Got "1".

# as_survey_nonprob() rejects type != 'bootstrap' (legacy — superseded by NB-1 blocks)

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), type = "BRR")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "BRR".

# as_survey_nonprob() rejects rscales length mismatch

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), rscales = c(1, 1,
        1))
    Condition
      Error in `.validate_rscales()`:
      x Length of `rscales` (3) must equal number of replicate weights (2).

# as_survey_nonprob() rejects rscales with NA values

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), rscales = c(1,
        NA_real_))
    Condition
      Error in `.validate_rscales()`:
      x `rscales` must be a non-negative numeric vector with no NA values.
      i Got 1 NA value(s) and/or 0 negative value(s).
      v Supply a numeric vector of length 2 with all values >= 0.

# as_survey_nonprob() rejects rscales with negative values

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), rscales = c(1,
        -0.5))
    Condition
      Error in `.validate_rscales()`:
      x `rscales` must be a non-negative numeric vector with no NA values.
      i Got 0 NA value(s) and/or 1 negative value(s).
      v Supply a numeric vector of length 2 with all values >= 0.

# as_survey_nonprob() rejects reference_sample that is not survey_taylor

    Code
      as_survey_nonprob(df, weights = w, reference_sample = data.frame(x = 1:5))
    Condition
      Error in `as_survey_nonprob()`:
      x `reference_sample` must be a <survey_taylor> object.
      i Got <data.frame>.
      v Pass the <survey_taylor> object used to estimate propensity scores.

# as_survey_nonprob() rejects calibration$bootstrap = FALSE with repweights

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), calibration = cal)
    Condition
      Error in `as_survey_nonprob()`:
      x `calibration` indicates the replicate weights were not produced by re-running the adjustment procedure.
      i `calibration$bootstrap` must be "TRUE" for bootstrap variance to be valid.
      v Use `surveywts::create_bootstrap_weights()` to produce repweights with re-calibration.

# as_survey_nonprob() rejects calibration$R mismatch with repweights count

    Code
      as_survey_nonprob(df, weights = w, repweights = c(rw1, rw2), calibration = cal)
    Condition
      Error in `as_survey_nonprob()`:
      x Provenance records 5 replicates but 2 replicate weight columns were found.
      i The `calibration` object and `repweights` columns must come from the same `surveywts::create_bootstrap_weights()` call.

# surveycore_error_provenance_not_bootstrap still fires for bootstrap + calibration$bootstrap = FALSE

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "bootstrap",
      calibration = list(bootstrap = FALSE))
    Condition
      Error in `as_survey_nonprob()`:
      x `calibration` indicates the replicate weights were not produced by re-running the adjustment procedure.
      i `calibration$bootstrap` must be "TRUE" for bootstrap variance to be valid.
      v Use `surveywts::create_bootstrap_weights()` to produce repweights with re-calibration.

# surveycore_error_provenance_R_mismatch fires for JK1 with mismatched calibration$R

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = "JK1",
      calibration = list(R = 5L))
    Condition
      Error in `as_survey_nonprob()`:
      x Provenance records 5 replicates but 3 replicate weight columns were found.
      i The `calibration` object and `repweights` columns must come from the same `surveywts::create_bootstrap_weights()` call.

# calibration = list() with type = 'bootstrap' raises surveycore_error_provenance_not_bootstrap

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "bootstrap",
      calibration = list())
    Condition
      Error in `as_survey_nonprob()`:
      x `calibration` indicates the replicate weights were not produced by re-running the adjustment procedure.
      i `calibration$bootstrap` must be "TRUE" for bootstrap variance to be valid.
      v Use `surveywts::create_bootstrap_weights()` to produce repweights with re-calibration.

# surveycore_error_rscales_length fires for wrong-length rscales with JK1

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "JK1",
      rscales = c(1, 1))
    Condition
      Error in `.validate_rscales()`:
      x Length of `rscales` (2) must equal number of replicate weights (4).

# surveycore_error_rscales_na fires for NA in rscales with JK1

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "JK1",
      rscales = c(1, NA_real_, 1, 1))
    Condition
      Error in `.validate_rscales()`:
      x `rscales` must be a non-negative numeric vector with no NA values.
      i Got 1 NA value(s) and/or 0 negative value(s).
      v Supply a numeric vector of length 4 with all values >= 0.

# surveycore_error_reference_sample_nonprob fires for non-taylor reference_sample with JK1

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "JK1",
      reference_sample = data.frame(x = 1:5))
    Condition
      Error in `as_survey_nonprob()`:
      x `reference_sample` must be a <survey_taylor> object.
      i Got <data.frame>.
      v Pass the <survey_taylor> object used to estimate propensity scores.

# as_survey() errors when fpc has more columns than ID stages

    Code
      as_survey(df, ids = c(psu, ssu), weights = wt, fpc = c(fpc, fpc2, fpc3))
    Condition
      Error in `as_survey()`:
      x `fpc` selected 3 column(s) but `ids` has only 2 stage(s).
      i FPC columns must correspond 1-to-1 with ID stages. Supply at most 2 FPC column(s).

# as_survey() rejects NA in stage-2 FPC column [dual-pattern]

    Code
      as_survey(df, ids = c(psu, ssu), weights = wt, fpc = c(fpc, fpc2_bad))
    Condition
      Error in `.validate_fpc()`:
      x `fpc` column fpc2_bad contains 1 NA value(s). FPC must be fully observed.
      v Remove rows with missing FPC or set `fpc = NULL` to omit the correction.

# as_survey() rejects nonpositive stage-2 FPC value [dual-pattern]

    Code
      as_survey(df, ids = c(psu, ssu), weights = wt, fpc = c(fpc, fpc2_bad))
    Condition
      Error in `as_survey()`:
      x `fpc` column fpc2_bad has 1 non-positive value(s). FPC values must be > 0.
      i FPC must be either population sizes (> 1) or sampling fractions (0 < f ≤ 1).

# as_survey() rejects stage-2 FPC smaller than stage-2 cluster count [dual-pattern]

    Code
      as_survey(df, ids = c(psu, ssu), weights = wt, fpc = c(fpc, fpc2_bad))
    Condition
      Error in `as_survey()`:
      x Stage-2 FPC column fpc2_bad has population sizes smaller than the observed cluster count in 20 parent group(s).
      i Population size must be >= the number of sampled units within each parent cluster.

# as_survey() rejects non-constant stage-2 FPC fraction within PSU [dual-pattern]

    Code
      as_survey(df, ids = c(psu, ssu), weights = wt, fpc = c(fpc, fpc2_bad))
    Condition
      Error in `as_survey()`:
      x Stage-2 FPC column fpc2_bad is not constant within parent clusters.
      i FPC fractions must be the same for all units within each parent cluster.

# as_survey_nonprob() rejects type = 'BRR' with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = "BRR")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "BRR".

# as_survey_nonprob() rejects type = 'Fay' with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = "Fay")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "Fay".

# as_survey_nonprob() rejects type = 'bootstrap2' with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = "bootstrap2")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "bootstrap2".

# as_survey_nonprob() rejects type = c('JK1', 'JK2') (vector) with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = c("JK1",
        "JK2"))
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "JK1" and "JK2".

# as_survey_nonprob() rejects type = NA_character_ with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = NA_character_)
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got NA.

# as_survey_nonprob() rejects type = 'jk1' (lowercase) with surveycore_error_type_unsupported_for_nonprob

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3), type = "jk1")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` must be one of "bootstrap", "JK1", "JK2", "JKn", or "jackknife" for <survey_nonprob> objects.
      i Got "jk1".

# surveycore_error_repweights_single message says 'Replicate variance' for JK1

    Code
      as_survey_nonprob(df, weights = wt, repweights = r1, type = "JK1")
    Condition
      Error in `as_survey_nonprob()`:
      x `repweights` must name at least 2 replicate weight columns.
      i Replicate variance requires >= 2 replicates. Got "1".

# surveycore_error_repweights_single message says 'Replicate variance' for bootstrap

    Code
      as_survey_nonprob(df, weights = wt, repweights = r1, type = "bootstrap")
    Condition
      Error in `as_survey_nonprob()`:
      x `repweights` must name at least 2 replicate weight columns.
      i Replicate variance requires >= 2 replicates. Got "1".

# surveycore_error_stratified_jk_rscales_unset fires for JK2 with rscales = NULL

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JK2")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` = "JK2" requires explicit `rscales`.
      i Stratified jackknife rscales are stratum-specific: `(n_h - 1) / n_h`. Supplying `NULL` would silently use `rep(1, R)`, which is statistically incorrect for JK2/JKn.
      v Compute `rscales` as `(n_h - 1) / n_h` where `n_h` is the number of units in stratum `h`, indexed to replicate order.

# surveycore_error_stratified_jk_rscales_unset fires for JKn with rscales = NULL

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2), type = "JKn")
    Condition
      Error in `as_survey_nonprob()`:
      x `type` = "JKn" requires explicit `rscales`.
      i Stratified jackknife rscales are stratum-specific: `(n_h - 1) / n_h`. Supplying `NULL` would silently use `rep(1, R)`, which is statistically incorrect for JK2/JKn.
      v Compute `rscales` as `(n_h - 1) / n_h` where `n_h` is the number of units in stratum `h`, indexed to replicate order.

# surveycore_error_scale_negative fires for negative scale with JK1

    Code
      as_survey_nonprob(df, weights = wt, repweights = c(r1, r2, r3, r4), type = "JK1",
      scale = -0.5)
    Condition
      Error in `as_survey_nonprob()`:
      x `scale` must be >= 0. Got -0.5.
      i A negative scale factor produces negative variance, which is nonsensical.
      v Use `scale = 0` to exclude a replicate's contribution, or omit `scale` to use the type-specific default.

# as_survey() warns and drops a wrong-typed canonical attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute vendor has an invalid value and was not promoted.
      i Expected a single non-NA character string; got <numeric> of length 1.
      v Fix the attribute on the data frame, or set the key later with `set_dataset_metadata()`.

# as_survey() warns and drops a canonical attribute of length > 1

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute vendor has an invalid value and was not promoted.
      i Expected a single non-NA character string; got <character> of length 2.
      v Fix the attribute on the data frame, or set the key later with `set_dataset_metadata()`.

# as_survey() warns and drops an NA canonical attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute vendor has an invalid value and was not promoted.
      i Expected a single non-NA character string; got <character> of length 1.
      v Fix the attribute on the data frame, or set the key later with `set_dataset_metadata()`.

# as_survey() warns and drops an unparseable date attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute field_start has an invalid value and was not promoted.
      i Expected a Date scalar or an ISO 8601 date string (YYYY-MM-DD); got <character> of length 1.
      v Fix the attribute on the data frame, or set the key later with `set_dataset_metadata()`.

# as_survey() warns and drops a zero-length canonical attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute vendor has a zero-length value and was not promoted.
      v Set a single non-NA value, or remove the attribute.

# as_survey() warns once and drops both dates when the pair is reversed

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attributes field_start and field_end are reversed (2026-03-04 is after 2026-02-10); neither was promoted.
      v Correct the dates on the data frame, or set them later with `set_field_dates()`.

# as_survey() warns with the legacy variant for a wrong-typed dates attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Legacy dataset attribute dates has an invalid value and was not promoted to "field_period".
      v Set the period with `set_field_period()`.

# as_survey() warns with the legacy variant for a zero-length dates attribute

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Legacy dataset attribute dates has an invalid value and was not promoted to "field_period".
      v Set the period with `set_field_period()`.

# as_survey() warns with the legacy variant for a dates attribute of length > 1

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Legacy dataset attribute dates has an invalid value and was not promoted to "field_period".
      v Set the period with `set_field_period()`.

# as_survey() warns once for an invalid field_period and never falls back to dates

    Code
      d2 <- .promo_design(keys)
    Condition
      Warning:
      ! Dataset attribute field_period has an invalid value and was not promoted.
      i Expected a single non-NA character string; got <numeric> of length 1.
      v Fix the attribute on the data frame, or set the key later with `set_dataset_metadata()`.

# as_survey() refuses a factor weight column

    Code
      as_survey(df, weights = wt)
    Condition
      Error in `.validate_weights()`:
      x Weight column wt must be numeric.
      i Got <factor>.
      v Convert with `as.numeric(wt)`.

# as_survey() refuses a stage-1 fpc below the stratum's PSU count

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
    Condition
      Error in `as_survey()`:
      x Stage-1 FPC column fpc has population sizes smaller than the observed cluster count in 1 parent group(s).
      i Population size must be >= the number of sampled units within each parent cluster.

# as_survey() refuses an fpc that mixes sizes and fractions

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
    Condition
      Error in `as_survey()`:
      x `fpc` column fpc mixes values > 1 (population sizes) and values ≤ 1 (sampling fractions). All FPC values must be consistently one type.
      i Use all values > 1 for population sizes, or all values in (0, 1] for sampling fractions.

# as_survey() refuses a zero stage-1 fpc

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
    Condition
      Error in `as_survey()`:
      x `fpc` column fpc has 29 non-positive value(s). FPC values must be > 0.
      i FPC must be either population sizes (> 1) or sampling fractions (0 < f ≤ 1).

# as_survey() refuses a negative stage-1 fpc

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
    Condition
      Error in `as_survey()`:
      x `fpc` column fpc has 33 non-positive value(s). FPC values must be > 0.
      i FPC must be either population sizes (> 1) or sampling fractions (0 < f ≤ 1).

# as_survey_nonprob() refuses a weight column of zeros

    Code
      as_survey_nonprob(df, weights = wt)
    Condition
      Error in `.validate_weights()`:
      x All values in weight column wt are zero or missing.
      i No valid (non-NA, positive) weights found.
      v Check wt for data issues or supply a different column.

# as_survey_nonprob() refuses a factor weight column

    Code
      as_survey_nonprob(df, weights = wt)
    Condition
      Error in `.validate_weights()`:
      x Weight column wt must be numeric.
      i Got <factor>.
      v Convert with `as.numeric(wt)`.

# as_survey_replicate() refuses a character replicate weight column

    Code
      as_survey_replicate(df, weights = wt, repweights = r1, type = "JK1")
    Condition
      Error in `.validate_repweights()`:
      x 1 replicate weight column(s) are not numeric: r1.
      i Classes: <character>.

# as_survey() refuses NA in ids [row CR-1]

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
    Condition
      Error in `as_survey()`:
      x `ids` column psu has 1 `NA` value.
      i Every row needs a cluster at every sampling stage.
      v Remove or replace the rows where psu is `NA`.

# as_survey() refuses NA in strata [row CR-2]

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE)
    Condition
      Error in `as_survey()`:
      x `strata` column strata has 1 `NA` value.
      i Every row needs a stratum.
      v Remove or replace the rows where strata is `NA`.

# as_survey() refuses one PSU with no strata [row CR-3]

    Code
      as_survey(df, ids = one, weights = wt)
    Condition
      Error in `as_survey()`:
      x `ids` column one holds one value on every row, so the design has one primary sampling unit.
      i A variance estimate needs at least two primary sampling units.
      v Supply the column that names each row's cluster, or set `ids = NULL` when each row is its own unit.

# as_survey() refuses a character probs column [row CR-4]

    Code
      as_survey(df, ids = psu, probs = p)
    Condition
      Error in `as_survey()`:
      x `probs` column p must be numeric.
      i Got <character>.
      v Convert p to a numeric column.

# as_survey() refuses a character fpc column [row CR-5]

    Code
      as_survey(df, ids = psu, strata = strata, weights = wt, fpc = fpc)
    Condition
      Error in `as_survey()`:
      x `fpc` column fpc must be numeric.
      i Got <character>.
      v Convert fpc to a numeric column.

# as_survey() refuses a weights column not in data [row CR-11]

    Code
      as_survey(df, ids = psu, weights = nope)
    Condition
      Error in `as_survey()`:
      x `weights` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey() refuses an ids column not in data [row CR-11]

    Code
      as_survey(df, ids = nope, weights = wt)
    Condition
      Error in `as_survey()`:
      x `ids` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey() refuses a strata column not in data [row CR-11]

    Code
      as_survey(df, ids = psu, strata = nope, weights = wt)
    Condition
      Error in `as_survey()`:
      x `strata` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey() refuses an fpc column not in data [row CR-11]

    Code
      as_survey(df, ids = psu, weights = wt, fpc = nope)
    Condition
      Error in `as_survey()`:
      x `fpc` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_replicate() refuses a missing weights name [row CR-11]

    Code
      as_survey_replicate(df, weights = nope, repweights = starts_with("repwt_"),
      type = "BRR")
    Condition
      Error in `as_survey_replicate()`:
      x `weights` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_replicate() refuses c(repwt_1, nope) [row CR-11]

    Code
      as_survey_replicate(df, weights = wt, repweights = c(repwt_1, nope), type = "BRR")
    Condition
      Error in `as_survey_replicate()`:
      x `repweights` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_twophase() refuses a missing subset column [row CR-11]

    Code
      as_survey_twophase(phase1, subset = nope, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `subset` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_twophase() refuses a missing strata2 column [row CR-11]

    Code
      as_survey_twophase(phase1, strata2 = nope, subset = subset, method = "approx")
    Condition
      Error in `as_survey_twophase()`:
      x `strata2` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_nonprob() refuses a missing weights column [row CR-11]

    Code
      as_survey_nonprob(df, weights = nope)
    Condition
      Error in `as_survey_nonprob()`:
      x `weights` selects a column that is not in `data`.
      Caused by error:
      ! Can't select columns that don't exist.
      x Column `nope` doesn't exist.

# as_survey_replicate() refuses an unknown type [row CR-12]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "foo")
    Condition
      Error in `as_survey_replicate()`:
      x `type` must be one of "JK1", "JK2", "JKn", "BRR", "Fay", "bootstrap", "ACS", "successive-difference", or "other".
      i Got "foo".

# as_survey_twophase() refuses an unknown method [row CR-13]

    Code
      as_survey_twophase(phase1, subset = subset, method = "foo")
    Condition
      Error in `as_survey_twophase()`:
      x `method` must be one of "full", "approx", or "simple".
      i Got "foo".

# as_survey() refuses an unknown na_weights [row CR-14]

    Code
      as_survey(df, ids = psu, weights = wt, na_weights = "foo")
    Condition
      Error in `as_survey()`:
      x `na_weights` must be one of "fail", "warn", or "allow".
      i Got "foo".

# as_survey_replicate() refuses an unknown na_weights [row CR-14]

    Code
      as_survey_replicate(df, weights = wt, repweights = starts_with("repwt_"), type = "BRR",
      na_weights = "foo")
    Condition
      Error in `as_survey_replicate()`:
      x `na_weights` must be one of "fail", "warn", or "allow".
      i Got "foo".

# as_survey_nonprob() refuses an unknown na_weights [row CR-14]

    Code
      as_survey_nonprob(df, weights = wt, na_weights = "foo")
    Condition
      Error in `as_survey_nonprob()`:
      x `na_weights` must be one of "fail", "warn", or "allow".
      i Got "foo".

