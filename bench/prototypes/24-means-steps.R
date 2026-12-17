# Round-2 breakdown: the cost of each step of the ungrouped Taylor
# get_means() prototype (pr_get_means()) at 1e5 rows, to set against the
# floor. Each step is timed alone with its inputs made before the timing.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/24-means-steps.R
# Writes bench/results/round2-means-steps.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")

d <- d_tay
dm <- sc_ns$.apply_domain(d)
ctx <- sc_ns$.cell_context(d)
pf <- pr_psu_frame(ctx$mats)
y_all <- d@data$y1
w_all <- d@data$wt
id <- as.integer(dm)
rows <- which(id > 0L & !is.na(y_all))
g <- id[rows]
y <- y_all[rows]
w <- w_all[rows]
ybar <- sum(w * y) / sum(w)
infl <- w * (y - ybar) / sum(w)
Z <- pr_psu_cell_totals(infl, rows, g, pf, 1L)
res <- pr_means_taylor(d, y_all, id, 1L, ctx, TRUE)
x_quo <- rlang::quo(y1)

steps <- mark25(
  whole_prototype = pr_get_means(d, y1),
  checks_and_tidyselect = {
    sc_ns$.check_unsupported_class(d, "get_means")
    sc_ns$.validate_shared_args("ci", 0.95, "surveycore", decimals = NULL,
      na.rm = TRUE)
    sc_ns$.resolve_tidy_select(x_quo, d@data)
  },
  apply_domain = sc_ns$.apply_domain(d),
  cell_context_codes = sc_ns$.cell_context(d),
  psu_frame = pr_psu_frame(ctx$mats),
  rows_and_subsets = {
    r <- which(id > 0L & !is.na(y_all))
    list(id[r], y_all[r], w_all[r])
  },
  cell_sums_rowsum = rowsum(cbind(w, w * y), g, reorder = TRUE),
  influence = w * (y - ybar[g]) / sum(w),
  psu_totals_rowsum = pr_psu_cell_totals(infl, rows, g, pf, 1L),
  onestage_variance = pr_taylor_v(Z, pf, ctx$lonely.psu),
  srs_variance = pr_srs_var(y, w, g, 1L),
  whole_engine = pr_means_taylor(d, y_all, id, 1L, ctx, TRUE),
  result_tibble = {
    vc <- sc_ns$.add_variance_cols(se_vec = res$se, estimate_vec = res$mean,
      se_srs_vec = res$se_srs, conf_level = 0.95, degf = Inf,
      variance = "ci")
    meta_args <- list(conf_level = 0.95, call = quote(get_means(d, y1)),
      group = sc_ns$.build_group_meta(d, character(0)),
      x = list(y1 = sc_ns$.extract_var_meta(d, "y1")))
    r <- sc_ns$.make_result_tibble(c(list(mean = res$mean), vc, list(n = res$n)),
      data.frame(), "survey_means", d, meta_args, sc_ns$MEANS_META_KEYS,
      estimate_cols = "mean", statistic = "mean", cell_df = NULL)
    r <- sc_ns$.attach_joint_vcov(r, d, NULL, v = res$v)
    sc_ns$.store_confint_inputs(r, res$mean, res$se)
  }
)
steps$case <- "means_tay_steps"
steps$idea <- steps$label
steps$max_rel_diff <- NA_real_
print(steps, digits = 4, row.names = FALSE)
save_results(steps, "round2-means-steps.csv")
