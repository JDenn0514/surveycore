# marginaleffects cannot recover the training data from a survey_glm_fit, so
# the first get_diffs() call on its path in a session warns, once, through
# marginaleffects' warn_once(). Which block made that call first depended on
# file order, and each parallel worker raised it again. Mark the warning as
# raised for the whole test run, as setup-nonprob-srs.R does for the SRS
# fallback. The block that asserts the warning in test-analysis-diffs.R sets
# the option back to TRUE first. The option goes back to its old value when
# the run ends.
old_marginaleffects_modeldata <- options(
  marginaleffects_modeldata_from_environment = FALSE
)
withr::defer(
  options(old_marginaleffects_modeldata),
  envir = testthat::teardown_env()
)
