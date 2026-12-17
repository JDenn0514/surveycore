# Round-2 third pass: survey_glm() hotspots with no idea so far.
#   - the survey_glm_fit constructor and its validator: the cost of each
#     argument and of the constructor alone;
#   - the model frame built twice (predictor-level check and glm());
#   - the PSU frame inside .taylor_var_score_matrix(), without stored codes.
# Then whole calls with the ideas of round2-glm3.R added one at a time on
# top of the second-pass best, and the error class of the predictor check.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/38-glm3.R
# Writes bench/results/round2-glm3.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-glm3.R")

fml <- y2 ~ y3 + g1 + g2
d_rep <- as_survey_replicate(big_df, weights = wt,
  repweights = starts_with("rep_"), type = "bootstrap", mse = TRUE)

# ── Steps ────────────────────────────────────────────────────────────────
best2 <- list(
  .degf = pr_degf2,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  survey_glm = pr_make_survey_glm2(one_qr = TRUE),
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch"),
  .glm_replicate_vcov = pr_glm_replicate_vcov,
  .glm_fit_weighted = pr_glm_fit_weighted
)
undo <- patch_ns(best2)
g <- survey_glm(d_tay, fml)
undo()
fit <- g@fit_
args <- list(
  coefficients = stats::coef(fit), vcov = g@vcov,
  fitted_values = as.numeric(fit$fitted.values),
  residuals = as.numeric(fit$residuals), weights = g@weights,
  design = d_tay, degf = g@degf, family = as.list(fit$family),
  formula = fml, null_deviance = fit$null.deviance,
  deviance = fit$deviance, df_null = as.numeric(fit$df.null),
  df_residual = as.numeric(fit$df.residual), converged = TRUE, fit_ = fit,
  term_assign = as.integer(attr(stats::model.matrix(fit), "assign"))
)
stopifnot(identical(pr_term_assign(fit), args$term_assign))
fit_data <- pr_fit_data(d_tay, sc_ns$.glm_fit_domain(d_tay), fml)
mats <- sc_ns$.build_cluster_matrices(d_tay@data, d_tay@variables)
steps <- mark25(
  constructor_args_ready = do.call(sc_ns$survey_glm_fit, args),
  validator_alone = S7::validate(g),
  assign_model_matrix = as.integer(attr(stats::model.matrix(fit),
    "assign")),
  assign_one_row = pr_term_assign(fit),
  as_numeric_fitted_and_resid = {
    as.numeric(fit$fitted.values)
    as.numeric(fit$residuals)
  },
  set_call = sc_ns$.set_call(g, quote(survey_glm(d_tay, fml))),
  check_levels_own_frame = sc_ns$.glm_check_predictor_levels(fml, fit_data,
    stats::na.omit),
  check_levels_on_fit_frame = pr_levels_ok(fit$model),
  model_frame_in_glm = stats::model.frame(fml, data = fit_data,
    weights = rep(1, nrow(fit_data)), na.action = stats::na.omit),
  cluster_matrices = sc_ns$.build_cluster_matrices(d_tay@data,
    d_tay@variables),
  psu_frame = pr_psu_frame(mats)
)
steps$case <- "glm3_steps"
steps$idea <- steps$label
steps$max_rel_diff <- NA_real_
print(steps[, 1:3], digits = 4, row.names = FALSE)
flush.console()

# ── The predictor-level error class, package against prototype ─────────
small <- make_big(3000L, n_strata = 30L, n_rep = 80L)
small$one_f <- factor(rep("a", nrow(small)), levels = c("a", "b"))
small$one_c <- rep("a", nrow(small))
s_tay <- sc_taylor_big(small)
err_class <- function(expr) {
  tryCatch({
    expr
    "no error"
  }, error = function(e) class(e)[[1L]])
}
pkg_err <- c(err_class(survey_glm(s_tay, y2 ~ y3 + one_f)),
  err_class(survey_glm(s_tay, y2 ~ y3 + one_c)))
undo <- patch_ns(c(best2, list(survey_glm = pr_make_survey_glm3(TRUE,
  TRUE))))
pr_err <- c(err_class(survey_glm(s_tay, y2 ~ y3 + one_f)),
  err_class(survey_glm(s_tay, y2 ~ y3 + one_c)))
undo()
cat("predictor check, package:", pkg_err, "\n")
cat("predictor check, prototype:", pr_err, "\n")
stopifnot(identical(pkg_err, pr_err),
  all(pkg_err == "surveycore_error_predictor_one_level"))

# ── Whole calls ──────────────────────────────────────────────────────────
cases <- list(
  glm_tay = quote(survey_glm(d_tay, fml)),
  glm_rep = quote(survey_glm(d_rep, fml)),
  diffs6_tay = quote(get_diffs(d_tay, y1, treats = g2)),
  diffs6_rep = quote(get_diffs(d_rep, y1, treats = g2))
)
ref <- lapply(cases, eval)
glm_num <- function(f) c(f@coefficients, as.vector(f@vcov), f@degf)
cmp <- function(nm, got) {
  if (grepl("^glm", nm)) rel_diff(glm_num(got), glm_num(ref[[nm]])) else
    rel_diff(got, ref[[nm]])
}
time_case <- function(nm, idea) {
  got <- eval(cases[[nm]])
  diff <- cmp(nm, got)
  if (!(diff < 1e-8)) stop(nm, " / ", idea, ": max relative difference ", diff)
  if (grepl("^glm", nm)) {
    stopifnot(identical(got@term_assign, ref[[nm]]@term_assign))
  }
  b <- mark25(prototype = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  b
}
res <- steps
for (nm in names(cases)) {
  b <- mark25(package = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}
glm_steps <- list(
  "second-pass-best" = list(),
  "+check-on-fit-frame" = list(survey_glm = pr_make_survey_glm3(TRUE,
    FALSE)),
  "+assign-one-row" = list(survey_glm = pr_make_survey_glm3(TRUE, TRUE))
)
for (route in c("plain", "c")) {
  set <- best2
  if (route == "c") {
    set$.validate_repweights_finite <- fast_validate_repweights_finite
    options(round2.rep_method = "c", round2.rank_method = "c")
  }
  for (st in names(glm_steps)) {
    set[names(glm_steps[[st]])] <- glm_steps[[st]]
    undo <- patch_ns(set)
    for (nm in names(cases)) {
      if (route == "c" && !grepl("_rep$", nm)) next
      res <- rbind(res, time_case(nm, paste0(route, ":", st)))
    }
    undo()
  }
  options(round2.rep_method = NULL, round2.rank_method = NULL)
}
save_results(res, "round2-glm3.csv")
