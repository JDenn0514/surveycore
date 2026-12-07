# The SRS-fallback warning is raised once per session. Mark it as raised for
# the whole test run, so no block sees it by accident and test order cannot
# decide which block does. A block that asserts the warning, or its absence,
# calls local_nonprob_srs_armed() first. The flag goes back to its old value
# when the run ends.
old_nonprob_srs <- .reset_nonprob_srs_fallback(warned = TRUE)
withr::defer(
  .reset_nonprob_srs_fallback(warned = old_nonprob_srs),
  envir = testthat::teardown_env()
)
