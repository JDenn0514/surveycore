# Round-2 prototype: the cost of the strata and PSU codes per call, two ways
# to cut it, and what each would cost at build time.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/18-codes.R
# Writes bench/results/round2-codes.csv.
#
# Ideas:
#   int-codes   .group_codes() for whole-number or factor ids in a small
#               range: codes from tabulate() and cumsum(), no hashing and no
#               sort. The codes are identical to .group_codes() (checked).
#   stored      the .build_cluster_matrices() list made once at build time
#               and read by .cell_context(). Simulated by swapping
#               .cell_context() for one that returns a list made before the
#               timing. update_design(), subset() and every write to a design
#               column would have to rebuild it: the build-time cost below.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-means.R")
source("bench/prototypes/round2-freqs.R")
source("bench/prototypes/round2-linear.R")
source("bench/prototypes/round2-quantiles.R")

# Dense codes 1..G in the order .group_codes() gives, for one whole-number or
# factor column in a small range; NULL otherwise.
pr_int_code1 <- function(x) {
  if (is.factor(x)) {
    if (anyNA(x)) return(NULL)
    xi <- as.integer(x)
    present <- tabulate(xi, nbins = nlevels(x)) > 0L
    return(cumsum(present)[xi])
  }
  if (!is.numeric(x) || anyNA(x)) return(NULL)
  r <- range(x)
  if (!is.integer(x) && !all(x == trunc(x))) return(NULL)
  span <- r[[2L]] - r[[1L]] + 1
  if (span > 4 * length(x) + 16) return(NULL)
  xi <- as.integer(x - r[[1L]] + 1)
  present <- tabulate(xi, nbins = span) > 0L
  cumsum(present)[xi]
}

# .group_codes() with the integer fast path. order(rev(cols)) in the package
# makes the last column the primary key, so the pair key is
# (code of the last column - 1) * G1 + code of the first.
pr_group_codes_fast <- function(...) {
  cols <- list(...)
  codes <- lapply(cols, pr_int_code1)
  if (any(vapply(codes, is.null, logical(1L)))) {
    return(orig_group_codes(...))
  }
  if (length(codes) == 1L) {
    return(codes[[1L]])
  }
  key <- codes[[1L]]
  for (j in seq.int(2L, length(codes))) {
    key <- (codes[[j]] - 1) * max(key) + key
  }
  pr_int_code1(key) %||% orig_group_codes(...)
}
orig_group_codes <- sc_ns$.group_codes
environment(pr_group_codes_fast) <- sc_ns

# .build_cluster_matrices() with the fast .group_codes().
pr_bcm_fast <- sc_ns$.build_cluster_matrices
environment(pr_bcm_fast) <- list2env(
  list(.group_codes = pr_group_codes_fast),
  parent = sc_ns
)

mats_pkg <- sc_ns$.build_cluster_matrices(d_tay@data, d_tay@variables)
mats_fast <- pr_bcm_fast(d_tay@data, d_tay@variables)
stopifnot(identical(mats_pkg, mats_fast))

res <- mark25(
  build_cluster_matrices = sc_ns$.build_cluster_matrices(
    d_tay@data, d_tay@variables),
  build_cluster_matrices_int = pr_bcm_fast(d_tay@data, d_tay@variables),
  as_survey = sc_taylor_big(big_df),
  as_survey_plus_codes = {
    d <- sc_taylor_big(big_df)
    sc_ns$.build_cluster_matrices(d@data, d@variables)
  },
  as_survey_plus_int_codes = {
    d <- sc_taylor_big(big_df)
    pr_bcm_fast(d@data, d@variables)
  }
)
res$case <- "codes"
res$idea <- res$label
res$max_rel_diff <- 0

# Stored codes: .cell_context() returns a list made before the timing.
stored_ctx <- function(design) {
  list(
    taylor = TRUE,
    replicate = FALSE,
    mats = mats_pkg,
    rep_mat = NULL,
    lonely.psu = getOption("survey.lonely.psu", "remove")
  )
}
calls <- list(
  means_tay = quote(pr_get_means(d_tay, y1)),
  means_tay_g24 = quote(pr_get_means(d_tay, y1, group = c(g1, g2))),
  freqs_tay = quote(pr_get_freqs(d_tay, cat5)),
  quantiles_tay = quote(pr_get_quantiles(d_tay, y1)),
  pkg_means_tay = quote(get_means(d_tay, y1))
)
for (idea in c("engine", "engine+int-codes", "engine+stored")) {
  undo <- switch(
    idea,
    engine = function() NULL,
    "engine+int-codes" = patch_ns(list(.group_codes = pr_group_codes_fast)),
    "engine+stored" = patch_ns(list(.cell_context = stored_ctx))
  )
  for (nm in names(calls)) {
    b <- mark25(x = eval(calls[[nm]]))
    b$label <- if (grepl("^pkg", nm)) "package" else "prototype"
    b$case <- sub("^pkg_", "", nm)
    b$idea <- idea
    b$max_rel_diff <- NA_real_
    print(b, digits = 4, row.names = FALSE)
    res <- rbind(res, b)
  }
  undo()
}
save_results(res, "round2-codes.csv")
