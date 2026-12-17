# Round-2 second pass: the finite check of the replicate weights.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/33-finite-check.R
# Writes bench/results/round2-finite-check.csv.
#
# Ideas:
#   package    sum() of each column; the full scan only when a sum is not
#              finite (today's .validate_repweights_finite())
#   min-max    plain R: min() and max() of each column. Exact: a column is
#              finite exactly when both are, and no sum can overflow.
#   c-pre      one C pass (all_finite_cols), the package check on a failure
#   fused      the check inside the C totals pass (rep_cell_sums_chk) of the
#              cell engine; on a failure the package check runs there. The
#              check then runs after the argument checks, not before them:
#              a call with bad replicate weights and a second bad argument
#              raises the other error first.
# Each idea must raise the package's error class on a design with one NA
# replicate weight (set with attr(), which skips the S7 validator).
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")

pr_finite_minmax <- function(data, repweights_vars,
  call = rlang::current_env()) {
  rw <- intersect(repweights_vars, names(data))
  rw <- rw[vapply(rw, function(v) is.numeric(data[[v]]), logical(1L))]
  ok <- all(vapply(data[rw], function(x) {
    is.finite(min(x)) && is.finite(max(x))
  }, logical(1L)))
  if (ok) return(invisible(TRUE))
  orig_validate_repweights_finite(data, repweights_vars, call = call)
}
environment(pr_finite_minmax) <- sc_ns
no_check <- function(data, repweights_vars, call = rlang::current_env()) {
  invisible(TRUE)
}

rw <- d_rep@variables$repweights
cols <- unclass(d_rep@data[rw])
key1 <- rep(1L, nrow(d_rep@data))
y0 <- d_rep@data$y2
pass <- mark25(
  package = orig_validate_repweights_finite(d_rep@data, rw),
  min_max = pr_finite_minmax(d_rep@data, rw),
  c_pre = fast_validate_repweights_finite(d_rep@data, rw),
  c_totals_alone = .Call("rep_cell_sums", cols, key1, 1L, y0,
    PACKAGE = "round2_kernels"),
  c_totals_with_check = .Call("rep_cell_sums_chk", cols, key1, 1L, y0,
    PACKAGE = "round2_kernels")
)
pass$case <- "check_alone"
pass$idea <- pass$label
pass$max_rel_diff <- NA_real_
print(pass, digits = 4, row.names = FALSE)

# The same error class on a design with one NA replicate weight.
d_bad <- d_rep
dat <- d_bad@data
dat$rep_5[7L] <- NA_real_
attr(d_bad, "data") <- dat
err_class <- function(expr) {
  tryCatch({
    expr
    "no error"
  }, error = function(e) class(e)[[1L]])
}
want <- err_class(get_means(d_bad, y1, group = c(g1, g2)))
variants <- list(
  min_max = list(.validate_repweights_finite = pr_finite_minmax),
  c_pre = list(.validate_repweights_finite = fast_validate_repweights_finite),
  fused = list(.validate_repweights_finite = no_check)
)
for (v in names(variants)) {
  undo <- patch_ns(variants[[v]])
  if (v == "fused") options(round2.fused_check = TRUE)
  got <- err_class(pr_get_means(d_bad, y1, group = c(g1, g2),
    rep_method = "c"))
  options(round2.fused_check = NULL)
  undo()
  cat(v, ": package", want, "/ prototype", got, "\n")
  stopifnot(identical(got, want))
}

res <- pass
for (v in c("package", names(variants))) {
  undo <- if (v == "package") function() NULL else patch_ns(variants[[v]])
  if (v == "fused") options(round2.fused_check = TRUE)
  res <- rbind(
    res,
    check_and_time("means_rep", paste0("engine-c+check-", v),
      get_means(d_rep, y1), pr_get_means(d_rep, y1, rep_method = "c")),
    check_and_time("means_rep_g24", paste0("engine-c+check-", v),
      get_means(d_rep, y1, group = c(g1, g2)),
      pr_get_means(d_rep, y1, group = c(g1, g2), rep_method = "c"))
  )
  options(round2.fused_check = NULL)
  undo()
}
save_results(res, "round2-finite-check.csv")
