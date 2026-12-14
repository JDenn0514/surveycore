# tests/testthat/test-dataset-metadata-write.R
#
# Dataset-level metadata: the write path.
#
# Covers set_dataset_metadata() on a survey design and on a data frame: the
# class guard and argument conventions, the structural, unknown-key and
# per-key value rules, merge and deletion, the field-date pair check, the
# guarantees of each write path, and stale (pre-1.2.0) objects.
#
# The read path is in test-dataset-metadata-read.R. The convenience wrappers
# are in test-dataset-metadata-wrappers.R.
#
# Sections:
#   1. set_dataset_metadata() — class guard and conventions
#   2. set_dataset_metadata() — the minimal write
#   3. set_dataset_metadata() — structural key rules
#   4. set_dataset_metadata() — unknown keys
#   5. set_dataset_metadata() — per-key value rules
#   6. set_dataset_metadata() — merge, deletion, and the date pair
#   7. set_dataset_metadata() — survey write-path guarantees
#   8. set_dataset_metadata() — data-frame write-path guarantees
#   9. set_dataset_metadata() — stale (pre-1.2.0) objects

# ── 1. set_dataset_metadata() — class guard and conventions ───────────────────

test_that("set_dataset_metadata() rejects a non-survey, non-frame x", {
  expect_error(
    set_dataset_metadata(1L, vendor = "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
  expect_error(
    set_dataset_metadata("a", vendor = "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
})

test_that("set_dataset_metadata() rejects a survey_collection", {
  d <- make_dataset_design("taylor", "none")
  coll <- survey_collection(list(a = d, b = d))

  expect_error(
    set_dataset_metadata(coll, vendor = "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
})

test_that("set_dataset_metadata() rejects both ... and key on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vendor = "Ipsos", key = "vendor"),
    class = "surveycore_error_setter_ambiguous"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, vendor = "Ipsos", key = "vendor")
  )
})

test_that("set_dataset_metadata() rejects both ... and key on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, vendor = "Ipsos", key = "vendor"),
    class = "surveycore_error_setter_ambiguous"
  )
})

test_that("set_dataset_metadata() rejects a call with no key at all", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d),
    class = "surveycore_error_setter_empty"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d))
})

test_that("set_dataset_metadata() rejects an empty call on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df),
    class = "surveycore_error_setter_empty"
  )
})

test_that("set_dataset_metadata() warns and no-ops for a length-0 key", {
  d <- make_dataset_design("taylor", "full")

  expect_warning(
    result <- set_dataset_metadata(d, key = character(0)),
    class = "surveycore_warning_setter_empty_variables"
  )
  expect_identical(extract_dataset_metadata(result), full_keys)
  expect_snapshot(set_dataset_metadata(d, key = character(0)))
})

test_that("a length-0 key on a frame warns and leaves attributes alone", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  df <- set_dataset_metadata(df, vendor = "Ipsos")

  expect_warning(
    result <- set_dataset_metadata(df, key = character(0)),
    class = "surveycore_warning_setter_empty_variables"
  )
  expect_identical(extract_dataset_metadata(result), list(vendor = "Ipsos"))
})

test_that("set_dataset_metadata() rejects mismatched key and value lengths", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(
      d,
      key = c("vendor", "data_name"),
      value = list("Ipsos")
    ),
    class = "surveycore_error_setter_mismatched_lengths"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(
      d,
      key = c("vendor", "data_name"),
      value = list("Ipsos")
    )
  )
})

test_that("mismatched key and value lengths are rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(
      df,
      key = c("vendor", "data_name"),
      value = list("Ipsos")
    ),
    class = "surveycore_error_setter_mismatched_lengths"
  )
})

test_that("set_dataset_metadata() rejects unnamed ... elements", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, "vendor", "data_name"),
    class = "surveycore_error_setter_mixed_dots"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, "vendor", "data_name")
  )
})

test_that("unnamed ... elements are rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, "vendor", "data_name"),
    class = "surveycore_error_setter_mixed_dots"
  )
})

# ── 2. set_dataset_metadata() — the minimal write ─────────────────────────────

test_that("Convention 1 writes one key on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, vendor = "Ipsos KnowledgePanel Omnibus")

  expect_identical(
    extract_dataset_metadata(d),
    list(vendor = "Ipsos KnowledgePanel Omnibus")
  )
})

test_that("Convention 1 writes one key on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(df, vendor = "Ipsos KnowledgePanel Omnibus")

  expect_identical(
    extract_dataset_metadata(df),
    list(vendor = "Ipsos KnowledgePanel Omnibus")
  )
  expect_identical(
    attr(df, "vendor", exact = TRUE),
    "Ipsos KnowledgePanel Omnibus"
  )
})

test_that("Convention 1 writes several keys at once on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, vendor = "Ipsos", data_name = "AAA (Feb 2026)")

  expect_identical(
    extract_dataset_metadata(d),
    list(data_name = "AAA (Feb 2026)", vendor = "Ipsos")
  )
})

test_that("Convention 1 writes several keys at once on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(df, vendor = "Ipsos", data_name = "AAA (Feb 2026)")

  expect_identical(
    extract_dataset_metadata(df),
    list(data_name = "AAA (Feb 2026)", vendor = "Ipsos")
  )
})

test_that("Convention 2 accepts one named list in ... on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, list(vendor = "Ipsos", survey_name = "AAA 2026"))

  expect_identical(
    extract_dataset_metadata(d),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("Convention 2 accepts one named list in ... on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(
    df,
    list(vendor = "Ipsos", survey_name = "AAA 2026")
  )

  expect_identical(
    extract_dataset_metadata(df),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("Convention 2 accepts a spliced list on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, !!!list(vendor = "Ipsos"))

  expect_identical(extract_dataset_metadata(d), list(vendor = "Ipsos"))
})

test_that("Convention 3 writes key and value pairs on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(
    d,
    key = c("vendor", "survey_name"),
    value = list("Ipsos", "AAA 2026")
  )

  expect_identical(
    extract_dataset_metadata(d),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("Convention 3 writes key and value pairs on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(
    df,
    key = c("vendor", "survey_name"),
    value = list("Ipsos", "AAA 2026")
  )

  expect_identical(
    extract_dataset_metadata(df),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("Convention 3 coerces an atomic value with as.list()", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(
    d,
    key = c("vendor", "survey_name"),
    value = c("Ipsos", "AAA 2026")
  )

  expect_identical(
    extract_dataset_metadata(d),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("Convention 3 coerces an atomic value on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(df, key = "vendor", value = "Ipsos")

  expect_identical(extract_dataset_metadata(df), list(vendor = "Ipsos"))
})

test_that("Convention 3 ignores names on value; key wins", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(
    d,
    key = "vendor",
    value = list(survey_name = "Ipsos")
  )

  expect_identical(extract_dataset_metadata(d), list(vendor = "Ipsos"))
})

test_that("set_dataset_metadata() returns the design invisibly", {
  d <- make_dataset_design("taylor", "none")

  # The sibling extractors return visibly; the setters must not.
  seen <- withVisible(set_dataset_metadata(d, vendor = "Ipsos"))

  expect_false(seen$visible)
  expect_identical(extract_dataset_metadata(seen$value), list(vendor = "Ipsos"))
})

test_that("set_dataset_metadata() returns the frame invisibly", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  seen <- withVisible(set_dataset_metadata(df, vendor = "Ipsos"))

  expect_false(seen$visible)
  expect_identical(extract_dataset_metadata(seen$value), list(vendor = "Ipsos"))
})

# ── 3. set_dataset_metadata() — structural key rules ──────────────────────────
#
# A blank or missing name in Conventions 1-2 fails earlier, inside the parser,
# as surveycore_error_setter_mixed_dots. Convention 3 is the only route that
# reaches the blank-name rule, because `key` carries the names directly.

test_that("set_dataset_metadata() rejects a blank key name on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, key = c("")),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, key = c("")))
})

test_that("set_dataset_metadata() rejects a blank key name on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, key = c("")),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
})

test_that("set_dataset_metadata() rejects an NA key name", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, key = NA_character_),
    class = "surveycore_error_dataset_metadata_unnamed"
  )
})

test_that("set_dataset_metadata() counts every blank key name", {
  d <- make_dataset_design("taylor", "none")

  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, key = c("", "vendor", ""))
  )
})

test_that("set_dataset_metadata() rejects a duplicated named ... key", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vendor = "Ipsos", vendor = "Cint"),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, vendor = "Ipsos", vendor = "Cint")
  )
})

test_that("a duplicated named ... key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, vendor = "Ipsos", vendor = "Cint"),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
})

test_that("set_dataset_metadata() rejects a duplicated Convention 3 key", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(
      d,
      key = c("vendor", "vendor"),
      value = list("Ipsos", "Cint")
    ),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(
      d,
      key = c("vendor", "vendor"),
      value = list("Ipsos", "Cint")
    )
  )
})

test_that("a duplicated Convention 3 key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, key = c("vendor", "vendor"), value = NULL),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
})

test_that("a duplicated key in a Convention 2 list is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, list(vendor = "Ipsos", vendor = "Cint")),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
})

test_that("the dates alias resolves before the duplicate check", {
  d <- make_dataset_design("taylor", "none")

  # `dates` and `field_period` are two spellings of one key, so naming both in
  # one call names that key twice.
  expect_error(
    set_dataset_metadata(d, dates = NULL, field_period = "Feb 2026"),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, dates = NULL, field_period = "Feb 2026")
  )
})

test_that("the dates alias resolves before the duplicate check on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, dates = NULL, field_period = "Feb 2026"),
    class = "surveycore_error_dataset_metadata_duplicate_key"
  )
})

# ── 4. set_dataset_metadata() — unknown keys ──────────────────────────────────

test_that("set_dataset_metadata() rejects an unknown key on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, mode = "web"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, mode = "web"))
})

test_that("set_dataset_metadata() rejects an unknown key on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, mode = "web"),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("an unknown key with the wrong case shows the did-you-mean hint", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, Vendor = "Ipsos"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, Vendor = "Ipsos"))
})

test_that("a misspelled unknown key shows the did-you-mean hint", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vender = "Ipsos"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, vender = "Ipsos"))
})

test_that("the did-you-mean hint also fires on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_snapshot(error = TRUE, set_dataset_metadata(df, vender = "Ipsos"))
})

test_that("a non-NULL dates value is an unknown key naming field_period", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, dates = "February-March 2026"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, dates = "February-March 2026")
  )
})

test_that("a non-NULL dates value is an unknown key on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, dates = "February-March 2026"),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("an unknown key equal to a data column leaves the column alone", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  before <- df$y1

  expect_error(
    set_dataset_metadata(df, y1 = "not a key"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_identical(df$y1, before)
  expect_null(attr(df, "y1", exact = TRUE))
})

test_that("a non-character key is coerced and then fails as unknown", {
  d <- make_dataset_design("taylor", "none")

  # A non-character `key` passes through as.character() and then fails the
  # closed-vocabulary check, matching the extractor's convention.
  expect_error(
    set_dataset_metadata(d, key = 1L, value = list("Ipsos")),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(d, key = 1L, value = list("Ipsos"))
  )
})

test_that("a non-character key is coerced and fails as unknown on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, key = 1L, value = list("Ipsos")),
    class = "surveycore_error_dataset_key_unknown"
  )
})

test_that("the extractor renders the completed unknown-key hint on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(
    extract_dataset_metadata(d, vender),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, extract_dataset_metadata(d, vender))
})

test_that("the extractor renders the completed unknown-key hint on a frame", {
  df <- make_dataset_df()

  expect_error(
    extract_dataset_metadata(df, vender),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_snapshot(error = TRUE, extract_dataset_metadata(df, vender))
})

# ── 5. set_dataset_metadata() — per-key value rules ───────────────────────────

test_that("a non-character value for a character key is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vendor = 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, vendor = 1L))
})

test_that("a non-character value for a character key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, vendor = 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("a length-2 value for a character key is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vendor = c("Ipsos", "Cint")),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("a length-2 value for a character key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, vendor = c("Ipsos", "Cint")),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("an NA value for a character key is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, vendor = NA_character_),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("a zero-length value is rejected rather than treated as deletion", {
  d <- make_dataset_design("taylor", "full")

  # character(0) is not a deletion. Only NULL deletes.
  expect_error(
    set_dataset_metadata(d, vendor = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a zero-length value is rejected on a frame", {
  df <- make_dataset_df()

  expect_error(
    set_dataset_metadata(df, vendor = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
})

test_that("a zero-length value is rejected for character keys on a design", {
  d <- make_dataset_design("taylor", "full")

  # character(0) is not a deletion for any of the three remaining character
  # keys either. Only NULL deletes.
  expect_error(
    set_dataset_metadata(d, survey_name = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    set_dataset_metadata(d, data_name = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    set_dataset_metadata(d, field_period = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  # Atomic: none of the rejected calls wrote anything.
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a zero-length value is rejected for character keys on a frame", {
  df <- make_dataset_df()

  expect_error(
    set_dataset_metadata(df, survey_name = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    set_dataset_metadata(df, data_name = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_error(
    set_dataset_metadata(df, field_period = character(0)),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_identical(extract_dataset_metadata(df), full_keys)
})

test_that("a zero-length value is rejected for date keys on a design", {
  d <- make_dataset_design("taylor", "full")

  # The date keys carry their own class, so a zero-length Date is rejected as
  # an invalid field date rather than as a bad type.
  expect_error(
    set_dataset_metadata(d, field_start = as.Date(character(0))),
    class = "surveycore_error_field_date_invalid"
  )
  expect_error(
    set_dataset_metadata(d, field_end = as.Date(character(0))),
    class = "surveycore_error_field_date_invalid"
  )
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a zero-length value is rejected for date keys on a frame", {
  df <- make_dataset_df()

  expect_error(
    set_dataset_metadata(df, field_start = as.Date(character(0))),
    class = "surveycore_error_field_date_invalid"
  )
  expect_error(
    set_dataset_metadata(df, field_end = as.Date(character(0))),
    class = "surveycore_error_field_date_invalid"
  )
  expect_identical(extract_dataset_metadata(df), full_keys)
})

test_that("a bare number for a date key is rejected", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, field_start = 20260210),
    class = "surveycore_error_field_date_invalid"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, field_start = 20260210))
})

test_that("a bare number for a date key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, field_start = 20260210),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("an NA value for a date key is rejected with the NA bullet", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, field_start = NA),
    class = "surveycore_error_field_date_invalid"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, field_start = NA))
})

test_that("an NA value for a date key is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, field_start = NA),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("a Date value for a date key is stored as given on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, field_start = as.Date("2026-02-10"))

  expect_identical(
    extract_dataset_metadata(d),
    list(field_start = as.Date("2026-02-10"))
  )
})

test_that("an ISO string for a date key is stored as a Date on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, field_start = "2026-02-10")

  stored <- extract_dataset_metadata(d)
  expect_s3_class(stored$field_start, "Date")
  expect_identical(stored$field_start, as.Date("2026-02-10"))
})

test_that("an ISO string for a date key is stored as a Date on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(df, field_start = "2026-02-10")

  expect_identical(attr(df, "field_start", exact = TRUE), as.Date("2026-02-10"))
  expect_identical(
    extract_dataset_metadata(df),
    list(field_start = as.Date("2026-02-10"))
  )
})

test_that("a non-strict slash date is rejected on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, field_start = "2026/02/10"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("a non-strict slash date is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, field_start = "2026/02/10"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("an unpadded date string fails the round trip on a design", {
  d <- make_dataset_design("taylor", "none")

  # as.Date() parses "2026-2-1", but it does not round-trip through format(),
  # so the strict ISO rule rejects it.
  expect_error(
    set_dataset_metadata(d, field_start = "2026-2-1"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("an unpadded date string fails the round trip on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, field_start = "2026-2-1"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("an impossible calendar date is rejected on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(d, field_start = "2026-02-30"),
    class = "surveycore_error_field_date_invalid"
  )
})

test_that("no base as.Date() condition escapes an invalid date value", {
  d <- make_dataset_design("taylor", "none")

  # The only condition raised is surveycore's own.
  expect_error(
    set_dataset_metadata(d, field_start = "not a date"),
    class = "surveycore_error_field_date_invalid"
  )
  expect_no_warning(
    try(set_dataset_metadata(d, field_start = "not a date"), silent = TRUE)
  )
})

# ── 6. set_dataset_metadata() — merge, deletion, and the date pair ────────────

test_that("a second call merges into the stored keys on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, vendor = "Ipsos")
  d <- set_dataset_metadata(d, survey_name = "AAA 2026")

  expect_identical(
    extract_dataset_metadata(d),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("a second call merges into the stored keys on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(df, vendor = "Ipsos")
  df <- set_dataset_metadata(df, survey_name = "AAA 2026")

  expect_identical(
    extract_dataset_metadata(df),
    list(survey_name = "AAA 2026", vendor = "Ipsos")
  )
})

test_that("overwriting a key keeps its canonical position on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, vendor = "Cint")

  expect_identical(names(extract_dataset_metadata(d)), names(full_keys))
  expect_identical(extract_dataset_metadata(d)$vendor, "Cint")
})

test_that("overwriting a key keeps its canonical position on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  df <- set_dataset_metadata(df, !!!full_keys)

  df <- set_dataset_metadata(df, vendor = "Cint")

  expect_identical(names(extract_dataset_metadata(df)), names(full_keys))
  expect_identical(extract_dataset_metadata(df)$vendor, "Cint")
})

test_that("keys written out of order are stored canonically on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(
    d,
    field_period = "February-March 2026",
    vendor = "Ipsos",
    survey_name = "AAA 2026"
  )

  expect_identical(
    names(extract_dataset_metadata(d)),
    c("survey_name", "vendor", "field_period")
  )
})

test_that("keys written out of order are read canonically on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  df <- set_dataset_metadata(
    df,
    field_period = "February-March 2026",
    vendor = "Ipsos",
    survey_name = "AAA 2026"
  )

  expect_identical(
    names(extract_dataset_metadata(df)),
    c("survey_name", "vendor", "field_period")
  )
})

test_that("a NULL value deletes a stored key on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, vendor = NULL)

  expect_false("vendor" %in% names(extract_dataset_metadata(d)))
  expect_identical(
    names(extract_dataset_metadata(d)),
    setdiff(names(full_keys), "vendor")
  )
})

test_that("a NULL value deletes a stored key on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(df, vendor = NULL)

  expect_null(attr(df, "vendor", exact = TRUE))
  expect_false("vendor" %in% names(extract_dataset_metadata(df)))
})

test_that("deleting an unset key is a silent no-op on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_no_condition(result <- set_dataset_metadata(d, vendor = NULL))
  expect_identical(extract_dataset_metadata(result), list())
})

test_that("deleting an unset key is a silent no-op on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_no_condition(result <- set_dataset_metadata(df, vendor = NULL))
  expect_identical(extract_dataset_metadata(result), list())
})

test_that("one call can set one key and delete another on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, vendor = "Cint", data_name = NULL)

  stored <- extract_dataset_metadata(d)
  expect_identical(stored$vendor, "Cint")
  expect_false("data_name" %in% names(stored))
})

test_that("one call can set one key and delete another on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(df, vendor = "Cint", data_name = NULL)

  stored <- extract_dataset_metadata(df)
  expect_identical(stored$vendor, "Cint")
  expect_false("data_name" %in% names(stored))
})

test_that("bulk deletion via key and a NULL value works on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, key = c("vendor", "data_name"), value = NULL)

  expect_identical(
    names(extract_dataset_metadata(d)),
    setdiff(names(full_keys), c("vendor", "data_name"))
  )
})

test_that("bulk deletion tolerates an absent key among the names", {
  d <- make_dataset_design("taylor", "survey_name")

  d <- set_dataset_metadata(d, key = c("vendor", "data_name"), value = NULL)

  expect_identical(extract_dataset_metadata(d), full_keys["survey_name"])
})

test_that("bulk deletion via key and a NULL value works on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(df, key = c("vendor", "data_name"), value = NULL)

  expect_identical(
    names(extract_dataset_metadata(df)),
    setdiff(names(full_keys), c("vendor", "data_name"))
  )
})

test_that("bulk deletion mixes a present and an absent key on a design", {
  d <- make_dataset_design("taylor", "partial")

  # The "partial" state sets `vendor` but not `survey_name`, so this one call
  # covers both halves of the rule: the set key is deleted, and the absent key
  # is a silent no-op rather than an error.
  expect_no_condition(
    result <- set_dataset_metadata(
      d,
      key = c("survey_name", "vendor"),
      value = NULL
    )
  )

  expect_identical(
    extract_dataset_metadata(result),
    full_keys[c("data_name", "field_start", "field_period")]
  )
})

test_that("bulk deletion mixes a present and an absent key on a frame", {
  df <- make_dataset_df(
    keys = full_keys[c("data_name", "vendor", "field_start", "field_period")]
  )

  expect_no_condition(
    result <- set_dataset_metadata(
      df,
      key = c("survey_name", "vendor"),
      value = NULL
    )
  )

  expect_identical(
    extract_dataset_metadata(result),
    full_keys[c("data_name", "field_start", "field_period")]
  )
})

test_that("a NULL element inside a value list deletes that key", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(
    d,
    key = c("vendor", "data_name"),
    value = list("Cint", NULL)
  )

  stored <- extract_dataset_metadata(d)
  expect_identical(stored$vendor, "Cint")
  expect_false("data_name" %in% names(stored))
})

test_that("a NULL element inside a value list deletes that key on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(
    df,
    key = c("vendor", "data_name"),
    value = list("Cint", NULL)
  )

  stored <- extract_dataset_metadata(df)
  expect_identical(stored$vendor, "Cint")
  expect_false("data_name" %in% names(stored))
})

test_that("a reversed date pair in one call is rejected on a design", {
  d <- make_dataset_design("taylor", "none")

  expect_error(
    set_dataset_metadata(
      d,
      field_start = "2026-03-04",
      field_end = "2026-02-10"
    ),
    class = "surveycore_error_field_dates_reversed"
  )
  expect_snapshot(
    error = TRUE,
    set_dataset_metadata(
      d,
      field_start = "2026-03-04",
      field_end = "2026-02-10"
    )
  )
})

test_that("a reversed date pair in one call is rejected on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(
      df,
      field_start = "2026-03-04",
      field_end = "2026-02-10"
    ),
    class = "surveycore_error_field_dates_reversed"
  )
})

test_that("a new start after the stored end is rejected on a design", {
  d <- make_dataset_design("taylor", "full")

  expect_error(
    set_dataset_metadata(d, field_start = "2026-06-01"),
    class = "surveycore_error_field_dates_reversed"
  )
  # Atomic: the rejected call wrote nothing.
  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("a new start after the stored end is rejected on a frame", {
  df <- make_dataset_df()

  expect_error(
    set_dataset_metadata(df, field_start = "2026-06-01"),
    class = "surveycore_error_field_dates_reversed"
  )
  expect_identical(extract_dataset_metadata(df), full_keys)
})

test_that("deleting the end date frees a later start on a design", {
  d <- make_dataset_design("taylor", "full")

  # The deleted date is absent from the effective pair, so no comparison runs.
  d <- set_dataset_metadata(
    d,
    field_end = NULL,
    field_start = as.Date("2026-06-01")
  )

  stored <- extract_dataset_metadata(d)
  expect_identical(stored$field_start, as.Date("2026-06-01"))
  expect_false("field_end" %in% names(stored))
})

test_that("deleting the end date frees a later start on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(
    df,
    field_end = NULL,
    field_start = as.Date("2026-06-01")
  )

  stored <- extract_dataset_metadata(df)
  expect_identical(stored$field_start, as.Date("2026-06-01"))
  expect_false("field_end" %in% names(stored))
})

test_that("deleting the start date frees an earlier end on a design", {
  d <- make_dataset_design("taylor", "full")

  # The mirror of the delete-end case. The stored start is 2026-02-10, so
  # 2026-01-05 would reverse the pair; the deletion removes the start from the
  # effective pair, so no comparison runs.
  d <- set_dataset_metadata(
    d,
    field_start = NULL,
    field_end = as.Date("2026-01-05")
  )

  stored <- extract_dataset_metadata(d)
  expect_identical(stored$field_end, as.Date("2026-01-05"))
  expect_false("field_start" %in% names(stored))
})

test_that("deleting the start date frees an earlier end on a frame", {
  df <- make_dataset_df()

  df <- set_dataset_metadata(
    df,
    field_start = NULL,
    field_end = as.Date("2026-01-05")
  )

  stored <- extract_dataset_metadata(df)
  expect_identical(stored$field_end, as.Date("2026-01-05"))
  expect_false("field_start" %in% names(stored))
})

test_that("deleting both dates always succeeds on a design", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, field_start = NULL, field_end = NULL)

  stored <- extract_dataset_metadata(d)
  expect_false(any(c("field_start", "field_end") %in% names(stored)))
})

test_that("an equal start and end pair is accepted on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(
    d,
    field_start = "2026-02-10",
    field_end = "2026-02-10"
  )

  expect_identical(
    extract_dataset_metadata(d),
    list(
      field_start = as.Date("2026-02-10"),
      field_end = as.Date("2026-02-10")
    )
  )
})

test_that("one date alone never triggers the pair check on a design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, field_end = "2026-02-10")

  expect_identical(
    extract_dataset_metadata(d),
    list(field_end = as.Date("2026-02-10"))
  )
})

test_that("a rejected value in a multi-key call writes nothing on a design", {
  d <- make_dataset_design("taylor", "survey_name")

  expect_error(
    set_dataset_metadata(d, vendor = "Ipsos", data_name = 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_identical(extract_dataset_metadata(d), full_keys["survey_name"])
})

test_that("a rejected value in a multi-key call writes nothing on a frame", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  df <- set_dataset_metadata(df, survey_name = full_keys$survey_name)

  expect_error(
    set_dataset_metadata(df, vendor = "Ipsos", data_name = 1L),
    class = "surveycore_error_dataset_metadata_bad_type"
  )
  expect_identical(extract_dataset_metadata(df), full_keys["survey_name"])
  expect_null(attr(df, "vendor", exact = TRUE))
})

test_that("a rejected unknown key in a multi-key call writes nothing", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)

  expect_error(
    set_dataset_metadata(df, vendor = "Ipsos", mode = "web"),
    class = "surveycore_error_dataset_key_unknown"
  )
  expect_identical(extract_dataset_metadata(df), list())
  expect_null(attr(df, "vendor", exact = TRUE))
})

# ── 7. set_dataset_metadata() — survey write-path guarantees ──────────────────

test_that("the write leaves the other metadata properties alone", {
  d <- make_dataset_design("taylor", "none")
  d <- set_var_label(d, y1 = "Outcome one")
  d <- set_val_labels(d, y3 = c(No = 0L, Yes = 1L))
  before_labels <- d@metadata@variable_labels
  before_vals <- d@metadata@value_labels
  before_hist <- d@metadata@weighting_history

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(d@metadata@variable_labels, before_labels)
  expect_identical(d@metadata@value_labels, before_vals)
  expect_identical(d@metadata@weighting_history, before_hist)
})

test_that("the write leaves @data and @variables alone", {
  d <- make_dataset_design("taylor", "none")
  before_data <- d@data
  before_vars <- d@variables

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(d@data, before_data)
  expect_identical(d@variables, before_vars)
})

test_that("the write never touches whole-frame attributes on @data", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, vendor = "Ipsos")

  # The stored property is the single source of truth on a survey object.
  expect_null(attr(d@data, "vendor", exact = TRUE))
  expect_identical(extract_dataset_metadata(d), list(vendor = "Ipsos"))
})

test_that("all six keys round-trip on a taylor design", {
  d <- make_dataset_design("taylor", "none")

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("all six keys round-trip on a replicate design", {
  d <- make_dataset_design("replicate", "none")

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("all six keys round-trip on a twophase design", {
  d <- make_dataset_design("twophase", "none")

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("all six keys round-trip on a nonprob design", {
  d <- make_dataset_design("nonprob", "none")

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("all six keys round-trip on a nonprob design with repweights", {
  d <- make_dataset_design("nonprob_rep", "none")

  d <- set_dataset_metadata(d, !!!full_keys)

  expect_identical(extract_dataset_metadata(d), full_keys)
})

test_that("make_dataset_design() applies each state through the setter", {
  d_none <- make_dataset_design("taylor", "none")
  d_full <- make_dataset_design("taylor", "full")
  d_name <- make_dataset_design("taylor", "survey_name")
  d_data <- make_dataset_design("taylor", "data_name")
  d_part <- make_dataset_design("taylor", "partial")

  expect_identical(extract_dataset_metadata(d_none), list())
  expect_identical(extract_dataset_metadata(d_full), full_keys)
  expect_identical(
    extract_dataset_metadata(d_name),
    full_keys["survey_name"]
  )
  # The two single-key states are independent: neither sets the other's key.
  expect_identical(
    extract_dataset_metadata(d_data),
    full_keys["data_name"]
  )
  expect_identical(
    names(extract_dataset_metadata(d_part)),
    c("data_name", "vendor", "field_start", "field_period")
  )
})

test_that("make_dataset_design() applies a state on a nonprob_rep design", {
  d <- make_dataset_design("nonprob_rep", "data_name")

  expect_identical(extract_dataset_metadata(d), full_keys["data_name"])
})

# ── 8. set_dataset_metadata() — data-frame write-path guarantees ──────────────

test_that("deleting field_period also removes the legacy dates attribute", {
  df <- make_dataset_df(keys = list(dates = "February-March 2026"))

  df <- set_dataset_metadata(df, field_period = NULL)

  expect_null(attr(df, "field_period", exact = TRUE))
  expect_null(attr(df, "dates", exact = TRUE))
  expect_identical(extract_dataset_metadata(df), list())
})

test_that("deleting field_period is idempotent", {
  df <- make_dataset_df(
    keys = list(field_period = "Feb 2026", dates = "February-March 2026")
  )

  df <- set_dataset_metadata(df, field_period = NULL)
  df <- set_dataset_metadata(df, field_period = NULL)

  expect_null(attr(df, "field_period", exact = TRUE))
  expect_null(attr(df, "dates", exact = TRUE))
  expect_identical(extract_dataset_metadata(df), list())
})

test_that("dates = NULL is an alias that removes both spellings", {
  df <- make_dataset_df(
    keys = list(field_period = "Feb 2026", dates = "February-March 2026")
  )

  df <- set_dataset_metadata(df, dates = NULL)

  expect_null(attr(df, "field_period", exact = TRUE))
  expect_null(attr(df, "dates", exact = TRUE))
  expect_identical(extract_dataset_metadata(df), list())
})

test_that("dates = NULL on a design deletes field_period", {
  d <- make_dataset_design("taylor", "full")

  d <- set_dataset_metadata(d, dates = NULL)

  expect_false("field_period" %in% names(extract_dataset_metadata(d)))
})

test_that("setting field_period leaves an existing dates attribute alone", {
  df <- make_dataset_df(keys = list(dates = "February-March 2026"))

  df <- set_dataset_metadata(df, field_period = "Feb-Mar 2026")

  # Only a deletion cleans up the legacy name; a write does not.
  expect_identical(attr(df, "dates", exact = TRUE), "February-March 2026")
  expect_identical(
    extract_dataset_metadata(df),
    list(field_period = "Feb-Mar 2026")
  )
})

test_that("the write leaves per-column attributes alone", {
  df <- make_survey_data(
    n = 20L,
    n_psu = 6L,
    n_strata = 2L,
    with_labels = TRUE
  )
  before <- lapply(df, attributes)

  df <- set_dataset_metadata(df, !!!full_keys)

  expect_identical(lapply(df, attributes), before)
})

test_that("the write leaves names, row.names, and class alone", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  before_names <- names(df)
  before_rows <- .row_names_info(df, type = 0L)
  before_class <- class(df)

  df <- set_dataset_metadata(df, !!!full_keys)

  expect_identical(names(df), before_names)
  expect_identical(.row_names_info(df, type = 0L), before_rows)
  expect_identical(class(df), before_class)
})

test_that("the write leaves the column values alone", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  # lapply() over the columns, not as.list(), because as.list() on a data frame
  # carries the whole-frame attributes this setter is expected to change.
  before <- lapply(names(df), function(nm) df[[nm]])

  df <- set_dataset_metadata(df, !!!full_keys)

  expect_identical(lapply(names(df), function(nm) df[[nm]]), before)
})

test_that("a valid key equal to a column name writes only the attribute", {
  df <- make_survey_data(n = 20L, n_psu = 6L, n_strata = 2L)
  df$vendor <- rep("column value", nrow(df))
  before <- df$vendor

  df <- set_dataset_metadata(df, vendor = "Ipsos")

  # The attribute namespace and the column namespace are distinct.
  expect_identical(df$vendor, before)
  expect_identical(attr(df, "vendor", exact = TRUE), "Ipsos")
  expect_identical(extract_dataset_metadata(df), list(vendor = "Ipsos"))
})

test_that("a 0-row data frame accepts dataset metadata", {
  df <- data.frame(
    y = numeric(0L),
    w = numeric(0L),
    stringsAsFactors = FALSE
  )

  df <- set_dataset_metadata(df, !!!full_keys)

  expect_identical(nrow(df), 0L)
  expect_identical(extract_dataset_metadata(df), full_keys)
})

test_that("a single-row data frame accepts dataset metadata", {
  df <- data.frame(y = 1, w = 1, stringsAsFactors = FALSE)

  df <- set_dataset_metadata(df, vendor = "Ipsos")

  expect_identical(extract_dataset_metadata(df), list(vendor = "Ipsos"))
})

test_that("a tibble keeps its class through the write", {
  df <- tibble::tibble(y = 1:3, w = c(1, 1, 1))

  df <- set_dataset_metadata(df, vendor = "Ipsos")

  expect_s3_class(df, "tbl_df")
  expect_identical(extract_dataset_metadata(df), list(vendor = "Ipsos"))
})

# ── 9. set_dataset_metadata() — stale (pre-1.2.0) objects ─────────────────────

test_that("a write on a stale design raises the unavailable error", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_dataset_metadata(d, vendor = "Ipsos"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_snapshot(error = TRUE, set_dataset_metadata(d, vendor = "Ipsos"))
})

test_that("a write on a stale design of any class raises the same error", {
  for (cls in c("taylor", "replicate", "twophase", "nonprob")) {
    d <- make_stale_metadata_design(cls)

    expect_error(
      set_dataset_metadata(d, vendor = "Ipsos"),
      class = "surveycore_error_dataset_metadata_unavailable"
    )
  }
})

test_that("the stale guard runs ahead of the convention rules", {
  d <- make_stale_metadata_design("taylor")

  # An empty call and an ambiguous call both report the stale object, because
  # the property guard runs before any input parsing.
  expect_error(
    set_dataset_metadata(d),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
  expect_error(
    set_dataset_metadata(d, vendor = "Ipsos", key = "vendor"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("the stale guard runs ahead of the unknown-key rule", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_dataset_metadata(d, mode = "web"),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})

test_that("the stale guard runs after the x class check", {
  # A wrong class is reported as a wrong class, not as a stale object.
  expect_error(
    set_dataset_metadata(1L, vendor = "Ipsos"),
    class = "surveycore_error_not_survey_or_df"
  )
})

test_that("a deletion on a stale design raises the unavailable error", {
  d <- make_stale_metadata_design("taylor")

  expect_error(
    set_dataset_metadata(d, vendor = NULL),
    class = "surveycore_error_dataset_metadata_unavailable"
  )
})
