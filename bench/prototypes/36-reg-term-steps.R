# Round-2 second pass: the cost of each step of one LRT .reg_term_test()
# call (Taylor, y2 ~ y3 + g1 + g2, testing g2), each step timed alone with
# its inputs made before the timing. Also the reduced refit (with and
# without the variance) against the floor of a reduced fit made by dropping
# columns of the full model matrix (one weighted QR, no new model frame).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/36-reg-term-steps.R
# Writes bench/results/round2-reg-term-steps.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-glm2.R")

fml <- y2 ~ y3 + g1 + g2
best <- list(
  .degf = pr_degf2,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix,
  survey_glm = pr_make_survey_glm2(one_qr = TRUE),
  .glm_vcov_dispatch = pr_make_cov(".glm_vcov_dispatch")
)
undo <- patch_ns(best)
fit <- survey_glm(d_tay, fml)
red <- sc_ns$.refit_drop_terms(fit, "g2", call = NULL, variance = FALSE)
undo()

mf <- stats::model.frame(fit@fit_)
y <- stats::model.response(mf)
X <- stats::model.matrix(fit@fit_)
w_mean <- sc_ns$.lrt_weight_divisor(fit@design)
w <- fit@weights / w_mean
fam <- if (inherits(fit@family, "family")) fit@family else
  do.call(stats::family, list(fit@family$family, link = fit@family$link))
keep <- which(fit@term_assign != 3L)
X_red <- X[, keep, drop = FALSE]
sw <- sqrt(w)
idx <- which(fit@term_assign == 3L)
fit_scale <- sum(fit@weights) / sum(fit@fit_$prior.weights)
V0 <- summary(fit@fit_)$cov.unscaled[idx, idx] / fit_scale * w_mean
V <- fit@vcov[idx, idx]
orig_fw <- sc_ns$.glm_fit_weighted

rtt_pkg <- function() {
  sc_ns$.reg_term_test(fit, "g2", method = "LRT", test = "F",
    reduced = red, call = NULL)
}
rtt_best <- pr_make_reg_term_test(cov = TRUE, rowids = TRUE)
rtt_proto <- function() {
  rtt_best(fit, "g2", method = "LRT", test = "F", reduced = red,
    call = NULL)
}
stopifnot(identical(rtt_pkg()$term, rtt_proto()$term))
d1 <- rel_diff(rtt_pkg()$p_value, {
  options(round2.anova_lm = TRUE)
  u <- patch_ns(list(.glm_fit_weighted = pr_glm_fit_weighted))
  r <- rtt_proto()$p_value
  u()
  options(round2.anova_lm = NULL)
  r
})
cat("p-value relative difference, best against package:", d1, "\n")

steps <- mark25(
  rtt_package = rtt_pkg(),
  rownames_model_frame_x2 = {
    rownames(stats::model.frame(fit@fit_))
    rownames(stats::model.frame(red@fit_))
  },
  row_ids_x2 = {
    pr_row_ids(stats::model.frame(fit@fit_))
    pr_row_ids(stats::model.frame(red@fit_))
  },
  response_and_matrix_x2 = {
    stats::model.response(stats::model.frame(fit@fit_))
    stats::model.matrix(fit@fit_)
    stats::model.response(stats::model.frame(red@fit_))
    stats::model.matrix(red@fit_)
  },
  deviance_glm_fit_x2 = {
    orig_fw(X, y, w, fam)
    orig_fw(X_red, y, w, fam)
  },
  deviance_one_qr_x2 = {
    .lm.fit(X * sw, y * sw)
    .lm.fit(X_red * sw, y * sw)
  },
  summary_cov_unscaled = summary(fit@fit_)$cov.unscaled,
  chol2inv_cov_unscaled = pr_cov_unscaled(fit@fit_),
  eigen_and_saddlepoint = {
    lam <- Re(eigen(solve(V0) %*% V, only.values = TRUE)$values)
    sc_ns$.pFsum_sad(1, df = rep(1L, length(idx)), a = lam, ddf = 100,
      mean.deff = mean(lam), lower.tail = FALSE)
  },
  lrt_weight_divisor = sc_ns$.lrt_weight_divisor(fit@design)
)
u <- patch_ns(c(best, list(.glm_fit_weighted = pr_glm_fit_weighted)))
options(round2.anova_lm = TRUE)
refit <- mark25(
  rtt_best = rtt_proto(),
  refit_with_variance = sc_ns$.refit_drop_terms(fit, "g2", call = NULL),
  refit_without_variance = sc_ns$.refit_drop_terms(fit, "g2", call = NULL,
    variance = FALSE),
  drop_columns_fit_floor = .lm.fit(X_red * sw, y * sw)
)
u()
options(round2.anova_lm = NULL)
res <- rbind(steps, refit)
res$case <- "reg_term_test_tay_steps"
res$idea <- res$label
res$max_rel_diff <- NA_real_
print(res[, 1:3], digits = 4, row.names = FALSE)
save_results(res, "round2-reg-term-steps.csv")
