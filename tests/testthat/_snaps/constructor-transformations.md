# the dropped-record warning names every malformed column once

    Code
      d <- as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
    Condition
      Warning:
      ! 2 transformation records were malformed and not copied: a and b.
      i A record is a list whose fn is a single string. The optional fields are source_cols (or var), expr, output_type and description.
      v Fix or remove the `surveytidy_recode` attribute on those columns.

