# Round-2 idea: replicate-pattern compression.
#
# Bootstrap and jackknife replicate weights are the base weight times a
# multiplier that is constant within a PSU: W[i, r] = w[i] * F[p(i), r]. Then
# every replicate total of a per-row value v is
#   sum_i W[i, r] v[i] = sum_p F[p, r] * sum_{i in p} w[i] v[i],
# so one rowsum() of w * v by pattern (Q rows) and a Q x R product replace a
# pass over the n x R matrix. Calibrated replicate weights break the pattern;
# the build step then returns NULL and every function keeps today's route.
#
# The pattern (pid per row, F as Q x R) is found once, at build time, and
# simulated here by the option round2.pattern. In the package it would be
# stored on the design. update_design(), subsetting and every write to the
# weight or replicate columns would have to rebuild it: pr_build_pattern()
# is that cost (round2-pattern.csv, "build" rows).
#
# The rows of one pattern are found by hashing the multipliers of the first
# 3 replicates (rounded to 12 significant digits), then every row and every
# replicate is checked: |W - w F[pid, ]| <= 8 eps |W|. A row with weight 0
# must have all replicate weights 0. Any failure returns NULL.

pr_build_pattern <- function(design) {
  if (!S7::S7_inherits(design, survey_replicate)) return(NULL)
  data <- design@data
  w <- data[[design@variables$weights]]
  cols <- unclass(data[design@variables$repweights])
  if (!is.double(w) || !all(vapply(cols, is.double, logical(1L)))) {
    return(NULL)
  }
  if (anyNA(w) || any(w < 0)) return(NULL)
  zero <- w == 0
  inv <- ifelse(zero, 0, 1 / w)
  k <- min(3L, length(cols))
  keys <- lapply(cols[seq_len(k)], function(x) signif(x * inv, 12L))
  pid <- vctrs::vec_group_id(vctrs::new_data_frame(keys))
  Q <- attr(pid, "n")
  pid <- as.integer(pid)
  first <- match(seq_len(Q), pid)
  winv_first <- inv[first]
  Fm <- vapply(cols, function(x) x[first] * winv_first, numeric(Q))
  if (Q == 1L) Fm <- matrix(Fm, nrow = 1L)
  tol <- 8 * .Machine$double.eps
  # Option round2.pattern_check = "c": the same test in one C pass.
  if (identical(getOption("round2.pattern_check"), "c")) {
    ok <- .Call("pattern_check", cols, w, pid, Fm, tol,
      PACKAGE = "round2_kernels")
    return(if (ok) list(pid = pid, Fm = Fm, Q = Q, w = w))
  }
  for (r in seq_along(cols)) {
    x <- cols[[r]]
    fit <- w * Fm[pid, r]
    if (!all(abs(x - fit) <= tol * abs(x))) return(NULL)
  }
  list(pid = pid, Fm = Fm, Q = Q, w = w)
}

# K x R replicate totals of mult (or 1) over `rows`, by cell k (1..K).
pr_pattern_cell_sums <- function(pat, rows, k, K, mult = NULL) {
  v <- pat$w[rows]
  if (!is.null(mult)) v <- v * mult
  Q <- pat$Q
  key <- (k - 1L) * Q + pat$pid[rows]
  # Option round2.psu_method = "c": the dense key needs no hash (group_sums).
  s <- if (identical(getOption("round2.psu_method"), "c")) {
    .Call("group_sums", as.double(v), as.integer(key), as.integer(Q * K),
      PACKAGE = "round2_kernels")
  } else {
    rowsum(c(v, numeric(Q * K)), c(key, seq_len(Q * K)), reorder = TRUE)
  }
  crossprod(matrix(s, Q, K), pat$Fm)
}

pr_pattern_active <- function() {
  identical(getOption("round2.rep_method"), "pattern") &&
    !is.null(getOption("round2.pattern"))
}

# The engine entry points, with the pattern route in front.
pr_rep_rowsum_base <- pr_rep_rowsum
pr_rep_rowsum <- function(design, rows, k, K, mult = NULL) {
  if (pr_pattern_active()) {
    return(pr_pattern_cell_sums(getOption("round2.pattern"), rows, k, K, mult))
  }
  pr_rep_rowsum_base(design, rows, k, K, mult)
}
pr_rep_totals_base <- pr_rep_totals
pr_rep_totals <- function(design, rows, g, y, G, method = "plain") {
  if (method == "pattern" || pr_pattern_active()) {
    pat <- getOption("round2.pattern")
    return(list(
      N = pr_pattern_cell_sums(pat, rows, g, G),
      Y = pr_pattern_cell_sums(pat, rows, g, G, y)
    ))
  }
  pr_rep_totals_base(design, rows, g, y, G, method)
}
environment(pr_build_pattern) <- sc_ns
