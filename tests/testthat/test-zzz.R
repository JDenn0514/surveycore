# tests/testthat/test-zzz.R
#
# Namespace hygiene after R/zzz.R runs S7::S7_on_build() (issue #380).
#
# testthat runs tests in a child of the package namespace, so a bare print()
# in a test finds any `print` binding in the namespace. These blocks look up
# methods from the global environment, which is where a user calls print().

test_that("registers the S3 print methods in base's S3 methods table", {
  # getS3method() would also find print.<cls> on the search path, where
  # load_all() puts every function, so read base's table directly.
  table <- get(".__S3MethodsTable__.", envir = asNamespace("base"))
  classes <- c(
    "survey_result",
    "survey_diffs",
    "survey_t_test",
    "survey_pairwise",
    "survey_anova",
    "survey_effective_n",
    "survey_glm_summary"
  )
  for (cls in classes) {
    name <- paste0("print.", cls)
    expect_true(exists(name, envir = table, inherits = FALSE), label = name)
  }
})

test_that("leaves no copies of base generics in the namespace", {
  ns <- asNamespace("surveycore")
  for (generic in c("print", "summary", "names", "dim", "length", "[[")) {
    expect_false(
      exists(generic, envir = ns, inherits = FALSE),
      label = generic
    )
  }
})

test_that("print() from the global environment shows the result header", {
  d <- as_survey(make_survey_data(), weights = wt)
  r <- get_means(d, y1)
  out <- evalq(utils::capture.output(print(r)), list(r = r), globalenv())
  expect_match(out[[1]], "survey_means", fixed = TRUE)
})
