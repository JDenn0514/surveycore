# Re-arms surveycore_warning_nonprob_srs_fallback for the rest of the calling
# frame: the next call that reaches the SRS approximation raises it. On exit
# the session flag goes back to the value it had before this call.
local_nonprob_srs_armed <- function(envir = parent.frame()) {
  old <- .reset_nonprob_srs_fallback(warned = FALSE)
  withr::defer(.reset_nonprob_srs_fallback(warned = old), envir = envir)
  invisible(old)
}
