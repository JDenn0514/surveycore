# Round-2 prototype: get_means() with all cells in one pass.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/12-means-engine.R
#
# Checks every number against the package first (max relative difference
# over all numeric columns and the .vcov attribute), then times the package
# call and each prototype. Writes bench/results/round2-means.csv.
# Replicate methods: see pr_rep_totals() in round2-engine.R. "c" needs
# round2_kernels.dll (R CMD SHLIB) and also swaps in the one-pass C finite
# pre-check for the replicate weights.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")

run <- function(case, d, grp, meth) {
  undo <- if (meth == "c") {
    patch_ns(list(.validate_repweights_finite = fast_validate_repweights_finite))
  } else {
    function() NULL
  }
  on.exit(undo())
  if (is.null(grp)) {
    check_and_time(case, paste0("engine-", meth),
      get_means(d, y1), pr_get_means(d, y1, rep_method = meth))
  } else {
    check_and_time(case, paste0("engine-", meth),
      get_means(d, y1, group = tidyselect::all_of(grp)),
      pr_get_means(d, y1, group = tidyselect::all_of(grp), rep_method = meth))
  }
}
g24 <- c("g1", "g2")
res <- rbind(
  run("means_tay", d_tay, NULL, "plain"),
  run("means_tay_g24", d_tay, g24, "plain"),
  run("means_rep", d_rep, NULL, "plain"),
  run("means_rep", d_rep, NULL, "c"),
  run("means_rep_g24", d_rep, g24, "plain"),
  run("means_rep_g24", d_rep, g24, "unlist"),
  run("means_rep_g24", d_rep, g24, "crossprod"),
  run("means_rep_g24", d_rep, g24, "sparse"),
  run("means_rep_g24", d_rep, g24, "c")
)
save_results(res, "round2-means.csv")
