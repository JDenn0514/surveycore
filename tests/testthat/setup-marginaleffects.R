# marginaleffects cannot recover the training data from a survey_glm_fit.
# get_diffs() attaches it with set_modeldata() (#452), but a block that calls
# avg_slopes() or avg_predictions() on a fit directly, as
# test-glm-marginaleffects.R and the model-frame block in
# test-analysis-diffs.R do, warns once per session through marginaleffects'
# warn_once(). Which block made that call first depended on file order, and
# each parallel worker raised it again. Mark the warning as raised for the
# whole test run, as setup-nonprob-srs.R does for the SRS fallback. The block
# in test-analysis-diffs.R that asserts get_diffs() raises no such warning
# sets the option back to TRUE first. The option goes back to its old value
# when the run ends.
old_marginaleffects_modeldata <- options(
  marginaleffects_modeldata_from_environment = FALSE
)
withr::defer(
  options(old_marginaleffects_modeldata),
  envir = testthat::teardown_env()
)
