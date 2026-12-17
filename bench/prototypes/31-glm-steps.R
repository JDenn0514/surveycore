# Round-2 second pass: the cost of each step of a Taylor survey_glm() call
# (y2 ~ y3 + g1 + g2, 1e5 rows) with the round2-patches.R patches, each step
# timed alone with its inputs made before the timing. Also Rprof by.self
# for the whole call, to find where `[.data.frame` is called from.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/31-glm-steps.R
# Writes bench/results/round2-glm-steps.csv and
# bench/results/round2-glm-steps-byself.txt.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-patches.R")

d <- d_tay
fml <- y2 ~ y3 + g1 + g2
undo <- patch_ns(list(
  .degf = pr_degf,
  .taylor_var_score_matrix = pr_taylor_var_score_matrix
))
dm <- sc_ns$.glm_fit_domain(d)
fit_data <- pr_fit_data(d, dm, fml)
domain_idx <- which(dm)
wt_all <- sc_ns$.get_glm_weights(d)
wt_fit <- wt_all[domain_idx]
wt_scale <- sc_ns$.glm_weight_scale(d, wt_all, domain_idx)
fit <- stats::glm(fml, family = gaussian(), data = fit_data,
  weights = wt_fit / wt_scale, na.action = na.omit)
dfs <- logical(nrow(d@data))
dfs[domain_idx] <- TRUE
score <- sc_ns$.glm_score(fit, d, domain_idx, dfs)
mf <- stats::model.frame(fit)
mt <- attr(mf, "terms")
X <- stats::model.matrix(mt, mf)
y <- stats::model.response(mf)
w <- wt_fit / wt_scale

steps <- mark25(
  whole_patched = sc_ns$survey_glm(d, fml),
  glm_fit_domain = sc_ns$.glm_fit_domain(d),
  fit_data_columns = pr_fit_data(d, dm, fml),
  fit_data_package = d@data[dm, , drop = FALSE],
  check_predictor_levels = sc_ns$.glm_check_predictor_levels(fml, fit_data,
    na.omit),
  stats_glm = stats::glm(fml, family = gaussian(), data = fit_data,
    weights = w, na.action = na.omit),
  glm_model_frame = stats::model.frame(fml, data = fit_data,
    weights = w, na.action = na.omit),
  glm_model_matrix = stats::model.matrix(mt, mf),
  glm_fit_only = stats::glm.fit(X, y, weights = w, family = gaussian()),
  one_qr_lm_fit = .lm.fit(X * sqrt(w), y * sqrt(w)),
  model_frame_of_fit = stats::model.frame(fit),
  summary_glm = summary(fit)$cov.unscaled,
  cov_unscaled_chol2inv = chol2inv(fit$qr$qr[seq_len(fit$rank),
    seq_len(fit$rank), drop = FALSE]),
  glm_score = sc_ns$.glm_score(fit, d, domain_idx, dfs),
  taylor_var_score_matrix = pr_taylor_var_score_matrix(score, d),
  degrees_of_freedom = sc_ns$.glm_degrees_of_freedom(d, n_coef = 10L,
    rows = dfs),
  model_matrix_of_fit = stats::model.matrix(fit)
)
steps$case <- "glm_tay_steps"
steps$idea <- steps$label
steps$max_rel_diff <- NA_real_
print(steps[, 1:3], digits = 4, row.names = FALSE)
save_results(steps, "round2-glm-steps.csv")

f <- pr_make_survey_glm()
undo2 <- patch_ns(list(survey_glm = f))
out <- file.path(tempdir(), "g.prof")
Rprof(out, interval = 0.002)
for (i in 1:10) sc_ns$survey_glm(d, fml)
Rprof(NULL)
sp <- summaryRprof(out)$by.self
writeLines(utils::capture.output(print(head(sp, 30))),
  "bench/results/round2-glm-steps-byself.txt")
print(head(sp, 30))
undo2()
undo()
