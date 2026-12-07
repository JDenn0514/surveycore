# Records the class sequence of every warning raised by the four anova calls
# and by the survey_glm() setup, on develop. Run from the repository root.
devtools::load_all(quiet = TRUE)
source("tests/testthat/helper-test-data.R")

seq_of <- function(expr) {
  out <- character(0)
  withCallingHandlers(
    expr,
    warning = function(w) {
      out <<- c(out, class(w)[[1L]])
      invokeRestart("muffleWarning")
    }
  )
  sub("^surveycore_warning_", "", out)
}

df <- make_survey_data(seed = 42L)
df$grp <- factor(df$group)
d <- as_survey_nonprob(df, weights = wt)

cat("survey_glm(d, y1 ~ y2 + grp):",
    paste(seq_of(fit <- survey_glm(d, y1 ~ y2 + grp)), collapse = " > "), "\n")
cat("get_anova(fit):",
    paste(seq_of(get_anova(fit)), collapse = " > "), "\n")
cat("get_anova(fit, Wald):",
    paste(seq_of(get_anova(fit, method = "Wald")), collapse = " > "), "\n")
cat("anova(fit):", paste(seq_of(anova(fit)), collapse = " > "), "\n")
cat("get_anova(d, y1 ~ y2 + grp):",
    paste(seq_of(get_anova(d, y1 ~ y2 + grp)), collapse = " > "), "\n")
