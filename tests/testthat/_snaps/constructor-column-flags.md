# the dropped-flag warning names every invalid attribute once

    Code
      d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
    Condition
      Warning:
      ! 2 column attributes were invalid and not copied: y1 (higher_is) and y2 (sata).
      i `higher_is` must be "better", "worse", or "neutral". `reverse_coded` and `sata` must be `TRUE` or `FALSE`.
      v Fix or remove those attributes.

