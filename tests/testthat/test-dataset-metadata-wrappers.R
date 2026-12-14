# tests/testthat/test-dataset-metadata-wrappers.R
#
# Dataset-level metadata: the convenience wrappers.
#
# Covers the ten wrappers (set_ and extract_ for vendor, survey_name,
# data_name, field_period and field_dates), the effective date pair through
# the wrappers, stale objects and guard order, inheritance, imports and
# conversion, and how the data-frame setter feeds construction.
#
# The read path is in test-dataset-metadata-read.R. The write path is in
# test-dataset-metadata-write.R.
#
# Sections:
#   1. Convenience wrappers - vendor pair (spec sections VII and IX)
#   2. Convenience wrappers - name pairs (spec sections II.1, VII, IX)
#   3. Convenience wrappers - period pair (spec sections II.1, VII, IX)
#   4. Convenience wrappers - dates pair (spec sections VII.2, IX)
#   5. Effective date pair through the wrappers (spec section VI.5)
#   6. Wrappers on a stale object, and wrapper guard order (spec section IV)
#   7. Wrapper class guards and read-path completions (spec sections I.3, IX)
#   8. Inheritance, imports, and conversion (spec sections I.3, V.1)
#   9. The data-frame setter feeds construction (spec sections VI.4, V)

# ==============================================================================
# 1. Convenience wrappers - vendor pair (spec sections VII and IX)
# ==============================================================================

test_that("set_vendor() stores the vendor on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_vendor(d, "Ipsos KnowledgePanel Omnibus")
  expect_identical(extract_dataset_metadata(d), full_keys["vendor"])
})

test_that("set_vendor() stores the vendor on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_vendor(df, "Ipsos KnowledgePanel Omnibus")
  expect_identical(extract_dataset_metadata(df), full_keys["vendor"])
})

test_that("set_vendor() returns the modified object invisibly", {
  df <- make_dataset_df(keys = list())
  expect_invisible(set_vendor(df, "Cint"))
})

test_that("set_vendor() with NULL deletes the key on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_vendor(d, NULL)
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[setdiff(names(full_keys), "vendor")]
  )
})

test_that("set_vendor() with NULL deletes the key on a frame", {
  df <- make_dataset_df()

  df <- set_vendor(df, NULL)
  expect_identical(
    extract_dataset_metadata(df),
    full_keys[setdiff(names(full_keys), "vendor")]
  )
})

test_that("set_vendor() writes only the vendor key on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_vendor(d, "Cint")
  stored <- extract_dataset_metadata(d)
  others <- setdiff(names(full_keys), "vendor")
  expect_identical(stored[["vendor"]], "Cint")
  expect_identical(stored[others], full_keys[others])
})

test_that("set_vendor() with no value raises the wrapper setter_empty", {
  d <- make_dataset_design("taylor", "none")

  expect_error(set_vendor(d), class = "surveycore_error_setter_empty")
  expect_snapshot(error = TRUE, set_vendor(d))
})

test_that("set_vendor() with no value raises setter_empty on a frame", {
  df <- make_dataset_df(keys = list())

  expect_error(set_vendor(df), class = "surveycore_error_setter_empty")
})

test_that("set_vendor() rejects a non-character value on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_vendor(d, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_snapshot(error = TRUE, set_vendor(d, 1L))
})

test_that("set_vendor() rejects a non-character value on a frame", {
  df <- make_dataset_df(keys = list())

  expect_error(
    set_vendor(df, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("a rejected set_vendor() call writes nothing on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(set_vendor(d, 1L))
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("extract_vendor() returns the stored vendor on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(extract_vendor(d), full_keys[["vendor"]])
})

test_that("extract_vendor() returns the stored vendor on a frame", {
  df <- make_dataset_df()
  expect_identical(extract_vendor(df), full_keys[["vendor"]])
})

test_that("extract_vendor() returns NA_character_ when unset on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_identical(extract_vendor(d), NA_character_)
})

test_that("extract_vendor() returns NA_character_ when unset on a frame", {
  df <- make_dataset_df(keys = list())
  expect_identical(extract_vendor(df), NA_character_)
})

test_that("extract_vendor() raises no condition on an unset key", {
  df <- make_dataset_df(keys = list())
  expect_no_condition(extract_vendor(df))
})

test_that("the vendor pair round-trips on every design class", {
  designs <- c("taylor", "replicate", "twophase", "nonprob", "nonprob_rep")
  for (design in designs) {
    d <- make_dataset_design(design, "none")

    d <- set_vendor(d, "Ipsos KnowledgePanel Omnibus")
    expect_identical(extract_vendor(d), full_keys[["vendor"]])
  }
})


# ==============================================================================
# 2. Convenience wrappers - name pairs (spec sections II.1, VII, IX)
# ==============================================================================

test_that("set_survey_name() stores the survey name on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_survey_name(d, "Antisemitic Attitudes in America 2026")
  expect_identical(extract_dataset_metadata(d), full_keys["survey_name"])
})

test_that("set_survey_name() stores the survey name on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_survey_name(df, "Antisemitic Attitudes in America 2026")
  expect_identical(extract_dataset_metadata(df), full_keys["survey_name"])
})

test_that("set_data_name() stores the data name on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_data_name(d, "AAA Ipsos (February-March 2026)")
  expect_identical(extract_dataset_metadata(d), full_keys["data_name"])
})

test_that("set_data_name() stores the data name on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_data_name(df, "AAA Ipsos (February-March 2026)")
  expect_identical(extract_dataset_metadata(df), full_keys["data_name"])
})

test_that("set_survey_name() never writes data_name on a design", {
  d <- make_dataset_design("taylor", "none")

  # Independence rule: the two keys are separate and never fill each other.
  d <- set_survey_name(d, "Antisemitic Attitudes in America 2026")
  expect_false("data_name" %in% names(extract_dataset_metadata(d)))
  expect_identical(extract_data_name(d), NA_character_)
})

test_that("set_survey_name() never writes data_name on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_survey_name(df, "Antisemitic Attitudes in America 2026")
  expect_false("data_name" %in% names(extract_dataset_metadata(df)))
  expect_identical(extract_data_name(df), NA_character_)
})

test_that("set_data_name() never writes survey_name on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_data_name(d, "AAA Ipsos (February-March 2026)")
  expect_false("survey_name" %in% names(extract_dataset_metadata(d)))
  expect_identical(extract_survey_name(d), NA_character_)
})

test_that("set_data_name() never writes survey_name on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_data_name(df, "AAA Ipsos (February-March 2026)")
  expect_false("survey_name" %in% names(extract_dataset_metadata(df)))
  expect_identical(extract_survey_name(df), NA_character_)
})

test_that("set_survey_name() leaves an unrelated data_name alone", {
  d <- make_dataset_design("taylor", "data_name")

  # The two values may drift; no function reconciles them.
  d <- set_survey_name(d, "A Completely Unrelated Survey Title")
  expect_identical(
    extract_survey_name(d),
    "A Completely Unrelated Survey Title"
  )
  expect_identical(extract_data_name(d), full_keys[["data_name"]])
})

test_that("set_survey_name() leaves an unrelated data_name alone on a frame", {
  df <- make_dataset_df(keys = full_keys["data_name"])

  # The frame arrives with a genuine data_name, not an absent one, so a
  # setter that reconciled the two keys would change it visibly.
  df <- set_survey_name(df, "A Completely Unrelated Survey Title")
  expect_identical(
    extract_survey_name(df),
    "A Completely Unrelated Survey Title"
  )
  expect_identical(extract_data_name(df), full_keys[["data_name"]])
  expect_identical(
    extract_dataset_metadata(df),
    list(
      survey_name = "A Completely Unrelated Survey Title",
      data_name = full_keys[["data_name"]]
    )
  )
})

test_that("set_data_name() leaves an unrelated survey_name alone", {
  d <- make_dataset_design("taylor", "survey_name")

  # Mirror of the set_survey_name() case. The design arrives with a genuine
  # survey_name, so a setter that filled or overwrote it would fail here.
  d <- set_data_name(d, "A Completely Unrelated Data Source (2026)")
  expect_identical(
    extract_data_name(d),
    "A Completely Unrelated Data Source (2026)"
  )
  expect_identical(extract_survey_name(d), full_keys[["survey_name"]])
  expect_identical(
    extract_dataset_metadata(d),
    list(
      survey_name = full_keys[["survey_name"]],
      data_name = "A Completely Unrelated Data Source (2026)"
    )
  )
})

test_that("set_data_name() leaves an unrelated survey_name alone on a frame", {
  df <- make_dataset_df(keys = full_keys["survey_name"])

  df <- set_data_name(df, "A Completely Unrelated Data Source (2026)")
  expect_identical(
    extract_data_name(df),
    "A Completely Unrelated Data Source (2026)"
  )
  expect_identical(extract_survey_name(df), full_keys[["survey_name"]])
  expect_identical(
    extract_dataset_metadata(df),
    list(
      survey_name = full_keys[["survey_name"]],
      data_name = "A Completely Unrelated Data Source (2026)"
    )
  )
})

test_that("set_survey_name() with NULL deletes only survey_name", {
  d <- make_dataset_design("taylor", "full")

  d <- set_survey_name(d, NULL)
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[setdiff(names(full_keys), "survey_name")]
  )
})

test_that("set_data_name() with NULL deletes only data_name on a frame", {
  df <- make_dataset_df()

  df <- set_data_name(df, NULL)
  expect_identical(
    extract_dataset_metadata(df),
    full_keys[setdiff(names(full_keys), "data_name")]
  )
})

test_that("set_survey_name() returns the modified object invisibly", {
  df <- make_dataset_df(keys = list())
  expect_invisible(set_survey_name(df, "Example Survey 2026"))
})

test_that("set_data_name() returns the modified object invisibly", {
  df <- make_dataset_df(keys = list())
  expect_invisible(set_data_name(df, "Example (2026)"))
})

test_that("set_survey_name() with no value raises setter_empty", {
  d <- make_dataset_design("taylor", "none")

  expect_error(set_survey_name(d), class = "surveycore_error_setter_empty")
  expect_snapshot(error = TRUE, set_survey_name(d))
})

test_that("set_data_name() with no value raises setter_empty", {
  d <- make_dataset_design("taylor", "none")

  expect_error(set_data_name(d), class = "surveycore_error_setter_empty")
  expect_snapshot(error = TRUE, set_data_name(d))
})

test_that("set_survey_name() with no value raises setter_empty on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(set_survey_name(df), class = "surveycore_error_setter_empty")
})

test_that("set_data_name() with no value raises setter_empty on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(set_data_name(df), class = "surveycore_error_setter_empty")
})

test_that("set_survey_name() rejects a non-character value on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_survey_name(d, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_snapshot(error = TRUE, set_survey_name(d, 1L))
})

test_that("set_data_name() rejects a non-character value on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_data_name(d, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_snapshot(error = TRUE, set_data_name(d, 1L))
})

test_that("set_survey_name() rejects a non-character value on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(
    set_survey_name(df, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("set_data_name() rejects a non-character value on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(
    set_data_name(df, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("extract_survey_name() returns the stored name on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(extract_survey_name(d), full_keys[["survey_name"]])
})

test_that("extract_survey_name() returns the stored name on a frame", {
  df <- make_dataset_df()
  expect_identical(extract_survey_name(df), full_keys[["survey_name"]])
})

test_that("extract_data_name() returns the stored name on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(extract_data_name(d), full_keys[["data_name"]])
})

test_that("extract_data_name() returns the stored name on a frame", {
  df <- make_dataset_df()
  expect_identical(extract_data_name(df), full_keys[["data_name"]])
})

test_that("extract_survey_name() returns NA_character_ when unset", {
  d <- make_dataset_design("taylor", "data_name")

  expect_identical(extract_survey_name(d), NA_character_)
})

test_that("extract_data_name() returns NA_character_ when unset", {
  d <- make_dataset_design("taylor", "survey_name")

  expect_identical(extract_data_name(d), NA_character_)
})

test_that("extract_data_name() never composes a label on a design", {
  # Strictness rule: every other key is set, and data_name is still NA.
  others <- setdiff(names(full_keys), "data_name")
  d <- make_dataset_design("taylor", "none")
  d <- set_dataset_metadata(d, !!!full_keys[others])

  expect_identical(extract_dataset_metadata(d), full_keys[others])
  expect_identical(extract_data_name(d), NA_character_)
})

test_that("extract_data_name() never composes a label on a frame", {
  others <- setdiff(names(full_keys), "data_name")
  df <- make_dataset_df(keys = full_keys[others])

  expect_identical(extract_dataset_metadata(df), full_keys[others])
  expect_identical(extract_data_name(df), NA_character_)
})

test_that("extract_survey_name() does not fall back to data_name", {
  d <- make_dataset_design("taylor", "data_name")

  expect_identical(extract_survey_name(d), NA_character_)
})

test_that("the name pairs round-trip on every design class", {
  designs <- c("taylor", "replicate", "twophase", "nonprob", "nonprob_rep")
  for (design in designs) {
    d <- make_dataset_design(design, "none")

    d <- set_survey_name(d, full_keys[["survey_name"]])
    d <- set_data_name(d, full_keys[["data_name"]])
    expect_identical(extract_survey_name(d), full_keys[["survey_name"]])
    expect_identical(extract_data_name(d), full_keys[["data_name"]])
  }
})


# ==============================================================================
# 3. Convenience wrappers - period pair (spec sections II.1, VII, IX)
# ==============================================================================

test_that("set_field_period() stores the period on a design", {
  d <- make_dataset_design("taylor", "none")

  # The argument is `period`; the STORED key is still `field_period`.
  d <- set_field_period(d, "February-March 2026")
  expect_identical(extract_dataset_metadata(d), full_keys["field_period"])
})

test_that("set_field_period() stores the period on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_field_period(df, "February-March 2026")
  expect_identical(extract_dataset_metadata(df), full_keys["field_period"])
})

test_that("set_field_period() accepts the value by position", {
  df <- make_dataset_df(keys = list())

  df <- set_field_period(df, period = "February-March 2026")
  expect_identical(extract_field_period(df), full_keys[["field_period"]])
})

test_that("set_field_period() returns the modified object invisibly", {
  df <- make_dataset_df(keys = list())
  expect_invisible(set_field_period(df, "Q1 2026"))
})

test_that("set_field_period() with NULL deletes the key on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_period(d, NULL)
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[setdiff(names(full_keys), "field_period")]
  )
})

test_that("set_field_period() with NULL clears the legacy name too", {
  df <- make_dataset_df(keys = list(dates = "February-March 2026"))
  expect_identical(extract_field_period(df), "February-March 2026")

  df <- set_field_period(df, NULL)
  expect_identical(extract_field_period(df), NA_character_)
  expect_null(attr(df, "dates", exact = TRUE))
})

test_that("set_field_period() never touches the field dates", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_period(d, "Spring 2026")
  expect_identical(
    extract_field_dates(d),
    full_keys[c("field_start", "field_end")]
  )
})

test_that("set_field_period() with no value raises setter_empty", {
  d <- make_dataset_design("taylor", "none")

  expect_error(set_field_period(d), class = "surveycore_error_setter_empty")
  expect_snapshot(error = TRUE, set_field_period(d))
})

test_that("set_field_period() with no value raises setter_empty on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(set_field_period(df), class = "surveycore_error_setter_empty")
})

test_that("set_field_period() rejects a non-character value on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_period(d, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  # The message names the delegated key, `field_period`, not the argument.
  expect_snapshot(error = TRUE, set_field_period(d, 1L))
})

test_that("set_field_period() rejects a non-character value on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(
    set_field_period(df, 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("extract_field_period() returns the stored period on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(extract_field_period(d), full_keys[["field_period"]])
})

test_that("extract_field_period() returns the stored period on a frame", {
  df <- make_dataset_df()
  expect_identical(extract_field_period(df), full_keys[["field_period"]])
})

test_that("extract_field_period() returns NA_character_ when unset", {
  d <- make_dataset_design("taylor", "none")

  expect_identical(extract_field_period(d), NA_character_)
})

test_that("extract_field_period() reads the legacy attribute name", {
  df <- make_dataset_df(keys = list(dates = "February-March 2026"))
  expect_identical(extract_field_period(df), "February-March 2026")
})

test_that("the period pair round-trips on every design class", {
  designs <- c("taylor", "replicate", "twophase", "nonprob", "nonprob_rep")
  for (design in designs) {
    d <- make_dataset_design(design, "none")

    d <- set_field_period(d, full_keys[["field_period"]])
    expect_identical(extract_field_period(d), full_keys[["field_period"]])
  }
})


# ==============================================================================
# 4. Convenience wrappers - dates pair (spec sections VII.2, IX)
# ==============================================================================

test_that("set_field_dates() stores both dates on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_field_dates(
    d,
    field_start = as.Date("2026-02-10"),
    field_end = as.Date("2026-03-04")
  )
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[c("field_start", "field_end")]
  )
})

test_that("set_field_dates() stores both dates on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_field_dates(
    df,
    field_start = as.Date("2026-02-10"),
    field_end = as.Date("2026-03-04")
  )
  expect_identical(
    extract_dataset_metadata(df),
    full_keys[c("field_start", "field_end")]
  )
})

test_that("set_field_dates() coerces ISO strings to Date on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_field_dates(d, "2026-02-10", "2026-03-04")
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[c("field_start", "field_end")]
  )
})

test_that("set_field_dates() coerces ISO strings to Date on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_field_dates(df, "2026-02-10", "2026-03-04")
  expect_identical(
    extract_dataset_metadata(df),
    full_keys[c("field_start", "field_end")]
  )
})

test_that("set_field_dates() returns the modified object invisibly", {
  df <- make_dataset_df(keys = list())
  expect_invisible(set_field_dates(df, "2026-02-10"))
})

test_that("set_field_dates() sets the start alone on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_field_dates(d, field_start = "2026-02-10")
  expect_identical(extract_dataset_metadata(d), full_keys["field_start"])
})

test_that("set_field_dates() sets the end alone on a frame", {
  df <- make_dataset_df(keys = list())

  df <- set_field_dates(df, field_end = "2026-03-04")
  expect_identical(extract_dataset_metadata(df), full_keys["field_end"])
})

test_that("an unsupplied set_field_dates() argument leaves the key alone", {
  d <- make_dataset_design("taylor", "full")

  # Only field_start is forwarded, so the stored field_end must survive.
  d <- set_field_dates(d, field_start = "2026-01-05")
  expect_identical(
    extract_field_dates(d),
    list(
      field_start = as.Date("2026-01-05"),
      field_end = full_keys[["field_end"]]
    )
  )
})

test_that("an unsupplied set_field_dates() argument leaves a frame key alone", {
  df <- make_dataset_df()

  df <- set_field_dates(df, field_end = "2026-04-01")
  expect_identical(
    extract_field_dates(df),
    list(
      field_start = full_keys[["field_start"]],
      field_end = as.Date("2026-04-01")
    )
  )
})

test_that("set_field_dates() leaves the other keys alone on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_dates(d, "2026-02-11", "2026-03-05")
  others <- setdiff(names(full_keys), c("field_start", "field_end"))
  expect_identical(extract_dataset_metadata(d)[others], full_keys[others])
})

test_that("set_field_dates() never touches field_period", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_dates(d, field_start = NULL, field_end = NULL)
  expect_identical(extract_field_period(d), full_keys[["field_period"]])
})

test_that("an explicit NULL deletes the start on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_dates(d, field_start = NULL)
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[setdiff(names(full_keys), "field_start")]
  )
})

test_that("an explicit NULL deletes the end on a frame", {
  df <- make_dataset_df()

  df <- set_field_dates(df, field_end = NULL)
  expect_identical(
    extract_dataset_metadata(df),
    full_keys[setdiff(names(full_keys), "field_end")]
  )
})

test_that("two explicit NULLs delete both dates on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_dates(d, field_start = NULL, field_end = NULL)
  expect_identical(
    extract_dataset_metadata(d),
    full_keys[c("survey_name", "data_name", "vendor", "field_period")]
  )
  expect_identical(
    extract_field_dates(d),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("two explicit NULLs delete both dates on a frame", {
  df <- make_dataset_df()

  df <- set_field_dates(df, field_start = NULL, field_end = NULL)
  expect_identical(
    extract_field_dates(df),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("deleting an unset date raises no condition", {
  df <- make_dataset_df(keys = list())
  expect_no_condition(set_field_dates(df, field_start = NULL))
})

test_that("set_field_dates() with no arguments raises setter_empty", {
  d <- make_dataset_design("taylor", "none")

  expect_error(set_field_dates(d), class = "surveycore_error_setter_empty")
  expect_snapshot(error = TRUE, set_field_dates(d))
})

# nolint next: line_length_linter.
test_that("set_field_dates() with no arguments raises setter_empty on a frame", {
  df <- make_dataset_df(keys = list())
  expect_error(set_field_dates(df), class = "surveycore_error_setter_empty")
})

test_that("set_field_dates() rejects a non-strict ISO start on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_dates(d, field_start = "2026/02/10"),
    class = "surveycore_error_field_date_invalid"
  )
  # The {.arg} register: the message names this function's own argument.
  expect_snapshot(error = TRUE, set_field_dates(d, field_start = "2026/02/10"))
})

test_that("set_field_dates() rejects a non-strict ISO end on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_dates(d, field_end = "2026-3-4"),
    class = "surveycore_error_field_date_invalid"
  )
  expect_snapshot(error = TRUE, set_field_dates(d, field_end = "2026-3-4"))
})

test_that("set_field_dates() rejects an impossible date on a frame", {
  df <- make_dataset_df(keys = list())

  expect_error(
    set_field_dates(df, field_start = "2026-02-30"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("set_field_dates() rejects a numeric date on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_dates(d, field_start = 20260210),
    class = "surveycore_error_field_date_invalid"
  )
  expect_snapshot(error = TRUE, set_field_dates(d, field_start = 20260210))
})

test_that("set_field_dates() rejects an NA date with its own bullet", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_dates(d, field_start = NA),
    class = "surveycore_error_field_date_invalid"
  )
  expect_snapshot(error = TRUE, set_field_dates(d, field_start = NA))
})

test_that("set_field_dates() rejects a zero-length date on a frame", {
  df <- make_dataset_df(keys = list())

  expect_error(
    set_field_dates(df, field_start = as.Date(character(0))),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("set_field_dates() raises no base as.Date() condition", {
  d <- make_dataset_design("taylor", "none")

  # The raised condition is the typed surveycore error and nothing else: a
  # stray base warning from as.Date() would fail expect_no_warning().
  expect_no_warning(
    expect_error(
      set_field_dates(d, field_start = "not a date"),
      class = "surveycore_error_field_date_invalid"
    )
  )
})

test_that("a rejected set_field_dates() call writes nothing on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(set_field_dates(d, field_start = "2026/02/10"))
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a rejected set_field_dates() call writes nothing on a frame", {
  df <- make_dataset_df()

  expect_error(set_field_dates(df, field_end = "bad", field_start = "worse"))
  expect_identical(extract_dataset_metadata(df), full_keys)
})

test_that("extract_field_dates() returns both stored dates on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(
    extract_field_dates(d),
    list(
      field_start = full_keys[["field_start"]],
      field_end = full_keys[["field_end"]]
    )
  )
})

test_that("extract_field_dates() returns both stored dates on a frame", {
  df <- make_dataset_df()

  expect_identical(
    extract_field_dates(df),
    list(
      field_start = full_keys[["field_start"]],
      field_end = full_keys[["field_end"]]
    )
  )
})

test_that("extract_field_dates() names the two entries with field_ prefixes", {
  d <- make_dataset_design("taylor", "full")

  expect_identical(
    names(extract_field_dates(d)),
    c("field_start", "field_end")
  )
})

test_that("extract_field_dates() fills an unset entry with as.Date(NA)", {
  d <- make_dataset_design("taylor", "partial")

  # The "partial" state sets field_start only.
  expect_identical(
    extract_field_dates(d),
    list(field_start = full_keys[["field_start"]], field_end = as.Date(NA))
  )
})

test_that("extract_field_dates() returns the all-NA pair when both unset", {
  d <- make_dataset_design("taylor", "none")

  expect_identical(
    extract_field_dates(d),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("extract_field_dates() returns the all-NA pair on an empty frame", {
  df <- make_dataset_df(keys = list())

  expect_identical(
    extract_field_dates(df),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("extract_field_dates() raises no condition when both unset", {
  df <- make_dataset_df(keys = list())
  expect_no_condition(extract_field_dates(df))
})

test_that("extract_field_dates() ignores field_period entirely", {
  df <- make_dataset_df(keys = full_keys["field_period"])

  expect_identical(
    extract_field_dates(df),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("the dates pair round-trips on every design class", {
  designs <- c("taylor", "replicate", "twophase", "nonprob", "nonprob_rep")
  for (design in designs) {
    d <- make_dataset_design(design, "none")

    d <- set_field_dates(d, "2026-02-10", "2026-03-04")
    expect_identical(
      extract_field_dates(d),
      list(
        field_start = full_keys[["field_start"]],
        field_end = full_keys[["field_end"]]
      )
    )
  }
})


# ==============================================================================
# 5. Effective date pair through the wrappers (spec section VI.5)
# ==============================================================================

test_that("a reversed pair in one set_field_dates() call is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_field_dates(d, "2026-03-04", "2026-02-10"),
    class = "surveycore_error_field_dates_reversed"
  )
  expect_snapshot(
    error = TRUE,
    set_field_dates(d, "2026-03-04", "2026-02-10")
  )
})

test_that("a reversed pair in one call is rejected on a frame", {
  df <- make_dataset_df(keys = list())

  expect_error(
    set_field_dates(df, "2026-03-04", "2026-02-10"),
    class = "surveycore_error_field_dates_reversed"
  )
})

test_that("a start after the STORED end is rejected on a design", {
  d <- make_dataset_design("taylor", "full")

  # Rule branch 3: the unmentioned end contributes its stored value.
  expect_error(
    set_field_dates(d, field_start = "2026-06-01"),
    class = "surveycore_error_field_dates_reversed"
  )
  expect_snapshot(
    error = TRUE,
    set_field_dates(d, field_start = "2026-06-01")
  )
})

test_that("a start after the STORED end is rejected on a frame", {
  df <- make_dataset_df()

  expect_error(
    set_field_dates(df, field_start = "2026-06-01"),
    class = "surveycore_error_field_dates_reversed"
  )
})

test_that("an end before the STORED start is rejected on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(
    set_field_dates(d, field_end = "2026-01-05"),
    class = "surveycore_error_field_dates_reversed"
  )
})

test_that("deleting the end frees a later start on a design", {
  d <- make_dataset_design("taylor", "full")

  # Rule branch 2: an explicit NULL counts as ABSENT, so the pair check has
  # only one effective value and does not run.
  d <- set_field_dates(d, field_start = "2026-06-01", field_end = NULL)
  expect_identical(
    extract_field_dates(d),
    list(field_start = as.Date("2026-06-01"), field_end = as.Date(NA))
  )
})

test_that("deleting the end frees a later start on a frame", {
  df <- make_dataset_df()

  df <- set_field_dates(df, field_start = "2026-06-01", field_end = NULL)
  expect_identical(
    extract_field_dates(df),
    list(field_start = as.Date("2026-06-01"), field_end = as.Date(NA))
  )
})

test_that("deleting the start frees an earlier end on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_field_dates(d, field_start = NULL, field_end = "2026-01-05")
  expect_identical(
    extract_field_dates(d),
    list(field_start = as.Date(NA), field_end = as.Date("2026-01-05"))
  )
})

test_that("deleting both dates always succeeds on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_no_condition(
    d <- set_field_dates(d, field_start = NULL, field_end = NULL)
  )
  expect_identical(
    extract_field_dates(d),
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("equal effective dates are accepted on a design", {
  d <- make_dataset_design("taylor", "none")

  # The rule rejects start AFTER end, so a one-day field period is valid.
  d <- set_field_dates(d, "2026-02-10", "2026-02-10")
  expect_identical(
    extract_field_dates(d),
    list(
      field_start = as.Date("2026-02-10"),
      field_end = as.Date("2026-02-10")
    )
  )
})

test_that("a rejected reversed pair writes neither date on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(set_field_dates(d, "2026-05-01", "2026-04-01"))
  expect_identical(extract_dataset_metadata(d), full_keys)
})


# ==============================================================================
# 6. Wrappers on a stale object, and wrapper guard order (spec section IV)
# ==============================================================================

test_that("the five wrapper setters raise DM-8 on a stale taylor design", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_vendor(d, "Ipsos"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_survey_name(d, "Example Survey"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_data_name(d, "Example (2026)"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_period(d, "February-March 2026"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_dates(d, "2026-02-10"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("set_vendor() on a stale design names the rebuild remedy", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_vendor(d, "x"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_snapshot(error = TRUE, set_vendor(d, "x"))
})

test_that("the wrapper setters raise DM-8 on every stale design class", {
  for (design in c("taylor", "replicate", "twophase", "nonprob")) {
    d <- make_stale_metadata_design(design)

    expect_error(
      set_vendor(d, "Ipsos"),
      class = "surveycore_error_dataset_metadata_unavailable"
    )
    expect_error(
      set_field_dates(d, field_start = "2026-02-10"),
      class = "surveycore_error_dataset_metadata_unavailable"
    )
  }
})

test_that("a wrapper deletion on a stale design also raises DM-8", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_vendor(d, NULL),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_dates(d, field_start = NULL, field_end = NULL),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("the stale guard runs ahead of a wrapper's missing-value guard", {
  d <- make_stale_metadata_design("taylor")

  # Guard order: class check, then DM-8, then the wrapper's own argument
  # guard. A stale object with no value reports the object, not the argument.
  expect_error(
    set_vendor(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_survey_name(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_data_name(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_period(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_dates(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("the x class check runs ahead of the stale guard in a wrapper", {
  # A wrong class is reported as a wrong class, never as a stale object.
  expect_error(
    set_vendor(1L, "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(set_field_dates(1L), class = "surveycore_error_not_survey_or_df")
})

test_that("the stale guard runs ahead of a wrapper's value check", {
  d <- make_stale_metadata_design("taylor")

  # A bad value on a stale object reports the object: the wrapper cannot write
  # anywhere, which is the problem the caller has to fix first.
  expect_error(
    set_vendor(d, 1L),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_field_dates(d, field_start = "2026/02/10"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("the four scalar extractors return NA on a stale design", {
  for (design in c("taylor", "replicate", "twophase", "nonprob")) {
    d <- make_stale_metadata_design(design)

    expect_identical(extract_survey_name(d), NA_character_)
    expect_identical(extract_data_name(d), NA_character_)
    expect_identical(extract_vendor(d), NA_character_)
    expect_identical(extract_field_period(d), NA_character_)
  }
})

test_that("extract_field_dates() returns the all-NA pair on a stale design", {
  for (design in c("taylor", "replicate", "twophase", "nonprob")) {
    d <- make_stale_metadata_design(design)

    expect_identical(
      extract_field_dates(d),
      list(field_start = as.Date(NA), field_end = as.Date(NA))
    )
  }
})

test_that("the wrapper extractors raise no condition on a stale design", {
  d <- make_stale_metadata_design("taylor")

  expect_no_condition(extract_vendor(d))
  expect_no_condition(extract_field_dates(d))
})


# ==============================================================================
# 7. Wrapper class guards and read-path completions (spec sections I.3, IX)
# ==============================================================================

test_that("every wrapper setter rejects a non-survey, non-frame x", {
  setters <- list(
    function(x) set_vendor(x, "Ipsos"),
    function(x) set_survey_name(x, "Example"),
    function(x) set_data_name(x, "Example (2026)"),
    function(x) set_field_period(x, "February 2026"),
    function(x) set_field_dates(x, "2026-02-10")
  )
  for (setter in setters) {
    expect_error(setter(1L), class = "surveycore_error_not_survey_or_df")
    expect_error(setter("a"), class = "surveycore_error_not_survey_or_df")
  }
})

test_that("every wrapper extractor rejects a non-survey, non-frame x", {
  extractors <- list(
    extract_vendor,
    extract_survey_name,
    extract_data_name,
    extract_field_period,
    extract_field_dates
  )
  for (extractor in extractors) {
    expect_error(extractor(1L), class = "surveycore_error_not_survey_or_df")
    expect_error(extractor("a"), class = "surveycore_error_not_survey_or_df")
  }
})

test_that("every wrapper setter rejects a survey_collection", {
  df <- make_survey_data(n = 40L, n_psu = 6L, n_strata = 2L)
  d <- as_survey(df, weights = wt)
  coll <- survey_collection(list(a = d, b = d))

  expect_error(
    set_vendor(coll, "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    set_survey_name(coll, "Example"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    set_data_name(coll, "Example (2026)"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    set_field_period(coll, "February 2026"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    set_field_dates(coll, "2026-02-10"),
    class = "surveycore_error_not_survey_or_df"
  )
})

test_that("every wrapper extractor rejects a survey_collection", {
  df <- make_survey_data(n = 40L, n_psu = 6L, n_strata = 2L)
  d <- as_survey(df, weights = wt)
  coll <- survey_collection(list(a = d, b = d))

  expect_error(
    extract_vendor(coll),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    extract_survey_name(coll),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    extract_data_name(coll),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    extract_field_period(coll),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    extract_field_dates(coll),
    class = "surveycore_error_not_survey_or_df"
  )
})

test_that("extract_vendor() drops a wrong-typed frame attribute silently", {
  df <- make_dataset_df(keys = list(vendor = 1L))

  expect_no_warning(result <- extract_vendor(df))
  expect_identical(result, NA_character_)
})

test_that("extract_survey_name() drops a zero-length frame attribute", {
  df <- make_dataset_df(keys = list(survey_name = character(0)))

  expect_no_warning(result <- extract_survey_name(df))
  expect_identical(result, NA_character_)
})

test_that("extract_data_name() drops a length-2 frame attribute silently", {
  df <- make_dataset_df(keys = list(data_name = c("a", "b")))

  expect_no_warning(result <- extract_data_name(df))
  expect_identical(result, NA_character_)
})

test_that("extract_field_dates() reads ISO string frame attributes as Date", {
  df <- make_dataset_df(
    keys = list(field_start = "2026-02-10", field_end = "2026-03-04")
  )

  expect_identical(
    extract_field_dates(df),
    list(
      field_start = as.Date("2026-02-10"),
      field_end = as.Date("2026-03-04")
    )
  )
})

test_that("extract_field_dates() drops a reversed raw frame pair", {
  df <- make_dataset_df(
    keys = list(
      field_start = as.Date("2026-03-04"),
      field_end = as.Date("2026-02-10")
    )
  )

  # A reversed pair drops BOTH dates, so neither is reported.
  expect_no_warning(result <- extract_field_dates(df))
  expect_identical(
    result,
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("extract_field_dates() drops an unparseable raw frame date", {
  df <- make_dataset_df(keys = list(field_start = "2026/02/10"))

  expect_no_condition(result <- extract_field_dates(df))
  expect_identical(
    result,
    list(field_start = as.Date(NA), field_end = as.Date(NA))
  )
})

test_that("extract_field_period() stops the legacy fallback when set", {
  df <- make_dataset_df(
    keys = list(field_period = "February-March 2026", dates = "Q1 2026")
  )

  # The legacy name is read only when field_period is ABSENT.
  expect_identical(extract_field_period(df), "February-March 2026")
})

test_that("extract_field_period() does not repair an invalid field_period", {
  df <- make_dataset_df(keys = list(field_period = 1L, dates = "Q1 2026"))

  # A present-but-invalid field_period stops the fallback, so the key is unset.
  expect_no_warning(result <- extract_field_period(df))
  expect_identical(result, NA_character_)
})

test_that("the wrapper extractors read a 0-row frame normally", {
  df <- make_dataset_df()[0L, ]
  attributes(df) <- utils::modifyList(
    attributes(df),
    full_keys
  )

  expect_identical(nrow(df), 0L)
  expect_identical(extract_vendor(df), full_keys[["vendor"]])
  expect_identical(
    extract_field_dates(df),
    list(
      field_start = full_keys[["field_start"]],
      field_end = full_keys[["field_end"]]
    )
  )
})

test_that("the wrapper extractors read raw attr()<- writes on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  attr(df, "vendor") <- "Ipsos KnowledgePanel Omnibus"
  attr(df, "field_start") <- as.Date("2026-02-10")

  # The setter is not required: a bare attribute write reads back normally.
  expect_identical(extract_vendor(df), full_keys[["vendor"]])
  expect_identical(
    extract_field_dates(df),
    list(field_start = full_keys[["field_start"]], field_end = as.Date(NA))
  )
})

test_that("a distant unknown key renders the base unknown-key message", {
  d <- make_dataset_design("taylor", "none")

  # `zzz` is far from every valid key, so no did-you-mean hint applies.
  expect_error(
    set_dataset_metadata(d, zzz = "x"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, zzz = "x"))
})

test_that("a distant unknown key is rejected by the extractor too", {
  df <- make_dataset_df()

  expect_error(
    extract_dataset_metadata(df, zzz),
    class = "surveycore_error_dataset_key_unknown"
  )
})


# ==============================================================================
# 8. Inheritance, imports, and conversion (spec sections I.3, V.1)
# ==============================================================================

# as_survey_twophase() is a named no-change surface: it inherits the whole
# metadata object from phase 1, and the phase-1 constructor already promoted.
# from_svydesign() and from_tbl_svy() are named no-change surfaces too: they
# build an empty survey_metadata(), whose default @dataset_metadata is list().

test_that("as_survey_twophase() inherits the phase 1 dataset metadata", {
  df <- make_survey_data(
    n = 100L,
    n_psu = 10L,
    n_strata = 2L,
    design = "twophase",
    seed = 301L
  )
  for (nm in names(full_keys)) {
    attr(df, nm) <- full_keys[[nm]]
  }

  phase1 <- as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
  expect_identical(extract_dataset_metadata(phase1), full_keys)

  d <- as_survey_twophase(phase1, subset = subset, method = "approx")
  expect_identical(extract_dataset_metadata(d), full_keys)
})

# nolint next: line_length_linter.
test_that("as_survey_twophase() reports no dataset metadata when phase 1 has none", {
  d <- make_dataset_design("twophase", "none")

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("from_svydesign() produces a design with no dataset metadata", {
  skip_if_not_installed("survey")
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 302L)
  # The attributes are on the frame handed to survey::svydesign(), so a
  # converter that promoted them would show them here.
  for (nm in names(full_keys)) {
    attr(df, nm) <- full_keys[[nm]]
  }
  sv <- survey::svydesign(
    ids = ~psu,
    weights = ~wt,
    strata = ~strata,
    data = df,
    nest = TRUE
  )
  # Not a vacuous check: the attributes really do reach the frame the
  # converter reads, so a converter that promoted them would show them below.
  expect_identical(attr(sv$variables, "vendor", exact = TRUE), full_keys$vendor)

  d <- from_svydesign(sv)

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("from_tbl_svy() produces a design with no dataset metadata", {
  skip_if_not_installed("survey")
  skip_if_not_installed("srvyr")
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = 303L)
  for (nm in names(full_keys)) {
    attr(df, nm) <- full_keys[[nm]]
  }
  ts <- srvyr::as_survey_design(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    nest = TRUE
  )
  expect_identical(attr(ts$variables, "vendor", exact = TRUE), full_keys$vendor)

  d <- from_tbl_svy(ts)

  expect_identical(extract_dataset_metadata(d), list())
})

test_that("as_tbl_svy() accepts a design carrying dataset metadata", {
  skip_if_not_installed("survey")
  skip_if_not_installed("srvyr")
  d <- make_dataset_design("taylor", "full")
  expect_identical(extract_dataset_metadata(d), full_keys)

  ts <- as_tbl_svy(d)
  expect_true(inherits(ts, "tbl_svy"))

  # The export must not disturb the source design's metadata.
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("as_svydesign() accepts a design carrying dataset metadata", {
  skip_if_not_installed("survey")
  d <- make_dataset_design("taylor", "full")

  sv <- as_svydesign(d)
  expect_true(inherits(sv, "survey.design"))
  expect_identical(extract_dataset_metadata(d), full_keys)
})


# ==============================================================================
# 9. The data-frame setter feeds construction (spec sections VI.4, V)
# ==============================================================================

# Build a taylor design from a frame the setter has already written to.
.build_from_frame <- function(df) {
  as_survey(
    df,
    ids = psu,
    weights = wt,
    strata = strata,
    fpc = fpc,
    nest = TRUE
  )
}

test_that("every key written by the frame setter promotes at construction", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L, seed = 401L)
  df <- set_dataset_metadata(df, !!!full_keys)

  d <- .build_from_frame(df)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a date the frame setter coerced from a string promotes as a Date", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L, seed = 402L)
  df <- set_dataset_metadata(df, field_start = "2026-02-10")
  # The setter stores the coerced value, so the attribute is already a Date.
  expect_identical(
    attr(df, "field_start", exact = TRUE),
    as.Date("2026-02-10")
  )

  d <- .build_from_frame(df)

  expect_identical(
    extract_dataset_metadata(d),
    list(field_start = as.Date("2026-02-10"))
  )
})

# nolint next: line_length_linter.
test_that("deleting field_period on a frame is idempotent through construction", {
  # The frame carries BOTH the canonical name and the legacy one. Deleting
  # field_period removes both attributes, so the legacy name cannot resurrect
  # the period at construction.
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L, seed = 403L)
  attr(df, "field_period") <- "February-March 2026"
  attr(df, "dates") <- "February-March 2026"

  # Positive control: without the deletion the period does promote, so the
  # assertion below cannot pass vacuously.
  control <- .build_from_frame(df)
  expect_identical(extract_field_period(control), "February-March 2026")

  cleaned <- set_dataset_metadata(df, field_period = NULL)
  expect_null(attr(cleaned, "field_period", exact = TRUE))
  expect_null(attr(cleaned, "dates", exact = TRUE))

  d <- .build_from_frame(cleaned)
  expect_identical(extract_field_period(d), NA_character_)
  expect_false("field_period" %in% names(extract_dataset_metadata(d)))
})

test_that("the dates = NULL alias is idempotent through construction too", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L, seed = 404L)
  attr(df, "dates") <- "February-March 2026"

  control <- .build_from_frame(df)
  expect_identical(extract_field_period(control), "February-March 2026")

  cleaned <- set_dataset_metadata(df, dates = NULL)
  d <- .build_from_frame(cleaned)

  expect_identical(extract_field_period(d), NA_character_)
})

test_that("set_field_period(df, NULL) is idempotent through construction", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L, seed = 405L)
  attr(df, "field_period") <- "February-March 2026"
  attr(df, "dates") <- "an older period"

  control <- .build_from_frame(df)
  expect_identical(extract_field_period(control), "February-March 2026")

  cleaned <- set_field_period(df, NULL)
  d <- .build_from_frame(cleaned)

  expect_identical(extract_field_period(d), NA_character_)
})
