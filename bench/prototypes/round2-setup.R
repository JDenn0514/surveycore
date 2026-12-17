# Shared setup for the round-2 prototypes (bench/prototypes/11-*.R and up).
# Source it from the repository root, after bench/setup.R:
#   source("bench/setup.R"); source("bench/prototypes/round2-setup.R")
#
# Builds the 1e5-row Taylor and replicate designs of the round-2 brief and
# gives two helpers:
#   rel_diff(a, b)   max relative difference over the numeric columns of two
#                    results (or two numeric vectors), with |b| floored at 1.
#   mark25(...)      bench::mark() with 25 runs, filter_gc = FALSE, as a
#                    data frame of label, median_ms, mem_mb.

N_ROWS <- as.integer(Sys.getenv("ROUND2_ROWS", "100000"))
big_df <- make_big(N_ROWS, n_rep = 80L)
d_tay <- sc_taylor_big(big_df)
d_rep <- as_survey_replicate(
  big_df,
  weights = wt,
  repweights = starts_with("rep_"),
  type = "bootstrap",
  mse = TRUE
)
sc_ns <- asNamespace("surveycore")

# Max relative difference between two results. Compares every numeric
# column present in both, plus the .vcov attribute when both carry one.
rel_diff <- function(a, b) {
  num <- function(x) {
    if (is.data.frame(x)) {
      cols <- names(x)[vapply(x, is.numeric, logical(1L))]
      out <- unlist(lapply(cols, function(cl) x[[cl]]))
      v <- attr(x, ".vcov")
      if (!is.null(v)) out <- c(out, as.vector(v))
      out
    } else {
      as.numeric(unlist(x))
    }
  }
  x <- num(a)
  y <- num(b)
  if (length(x) != length(y)) {
    return(Inf)
  }
  both_na <- is.na(x) & is.na(y)
  if (any(xor(is.na(x), is.na(y)))) {
    return(Inf)
  }
  x <- x[!both_na]
  y <- y[!both_na]
  if (length(x) == 0L) {
    return(0)
  }
  max(abs(x - y) / pmax(1, abs(y)))
}

# One bench::mark() call per expression, 25 runs each, no GC filtering.
# ROUND2_ITER (a quick dry run) sets fewer runs; save_results() then writes
# nothing.
mark25 <- function(..., n_iter = as.integer(Sys.getenv("ROUND2_ITER", "25")),
  env = parent.frame()) {
  gc(verbose = FALSE)
  b <- bench::mark(
    ...,
    env = env,
    iterations = n_iter,
    check = FALSE,
    filter_gc = FALSE,
    memory = TRUE
  )
  data.frame(
    label = as.character(b$expression),
    median_ms = as.numeric(b$median) * 1000,
    mem_mb = as.numeric(b$mem_alloc) / 2^20,
    stringsAsFactors = FALSE
  )
}

# Write a results CSV under bench/results/ (overwrites) and print it.
save_results <- function(res, file) {
  if (nzchar(Sys.getenv("ROUND2_ITER"))) return(invisible(NULL))
  path <- file.path("bench/results", file)
  dir.create("bench/results", showWarnings = FALSE)
  utils::write.csv(res, path, row.names = FALSE)
  print(res, digits = 4, row.names = FALSE)
  flush.console()
}

# Check a prototype against the package, then time both (25 runs each).
# Stops when the max relative difference is not below `tol`. Returns one row
# per expression: case, idea, label (package or prototype), median_ms,
# mem_mb, max_rel_diff.
check_and_time <- function(case, idea, ref, proto, tol = 1e-10) {
  ref_q <- substitute(ref)
  pr_q <- substitute(proto)
  env <- parent.frame()
  r <- eval(ref_q, env)
  p <- eval(pr_q, env)
  diff <- rel_diff(p, r)
  if (!(diff < tol) || !identical(dim(p), dim(r))) {
    stop(case, " / ", idea, ": max relative difference ", diff)
  }
  b <- mark25(package = eval(ref_q, env), prototype = eval(pr_q, env))
  b$case <- case
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  b
}

# The C kernels of round2_kernels.c, when built (R CMD SHLIB).
kernel_dll <- "bench/prototypes/round2_kernels.dll"
# ROUND2_NO_C=1 leaves them unloaded, so any C call in a route fails: a
# plain-R run is then proved to use no C.
if (file.exists(kernel_dll) && !nzchar(Sys.getenv("ROUND2_NO_C"))) {
  dyn.load(kernel_dll)
}

# Swap internal functions in the loaded surveycore namespace. Returns a
# function that puts the originals back. Used to measure a changed helper
# inside the unchanged exported function.
patch_ns <- function(fns) {
  old <- lapply(names(fns), function(nm) get(nm, envir = sc_ns))
  names(old) <- names(fns)
  # An exported function is also swapped in the attached package
  # environment: a top-level call such as get_corr(...) finds it there, not
  # in the namespace. (Before the second pass this was missing, so the
  # survey_glm() and get_corr() swaps reached only calls from inside the
  # package.)
  pkg_env <- if ("package:surveycore" %in% search()) {
    as.environment("package:surveycore")
  }
  set <- function(lst) {
    for (nm in names(lst)) {
      unlockBinding(nm, sc_ns)
      assign(nm, lst[[nm]], envir = sc_ns)
      lockBinding(nm, sc_ns)
      if (!is.null(pkg_env) && exists(nm, envir = pkg_env, inherits = FALSE)) {
        unlockBinding(nm, pkg_env)
        assign(nm, lst[[nm]], envir = pkg_env)
        lockBinding(nm, pkg_env)
      }
    }
  }
  for (nm in names(fns)) {
    if (identical(environment(fns[[nm]]), globalenv())) {
      environment(fns[[nm]]) <- sc_ns
    }
  }
  set(fns)
  function() set(old)
}

# .validate_repweights_finite() with a one-pass C pre-check: the R validator
# (and its error) runs only when some value is not finite.
orig_validate_repweights_finite <- sc_ns$.validate_repweights_finite
fast_validate_repweights_finite <- function(
  data,
  repweights_vars,
  call = rlang::current_env()
) {
  rw <- intersect(repweights_vars, names(data))
  if (all(vapply(data[rw], is.double, logical(1L))) &&
    .Call("all_finite_cols", PACKAGE = "round2_kernels", unclass(data[rw]))) {
    return(invisible(TRUE))
  }
  orig_validate_repweights_finite(data, repweights_vars, call = call)
}

# check_and_time() with the C replicate kernels switched on: the replicate
# totals from rep_cell_sums() and the finite pre-check from
# all_finite_cols().
check_and_time_c <- function(case, idea, ref, proto, tol = 1e-10) {
  old <- options(round2.rep_method = "c")
  undo <- patch_ns(list(
    .validate_repweights_finite = fast_validate_repweights_finite
  ))
  on.exit({
    undo()
    options(old)
  })
  eval(substitute(check_and_time(case, idea, ref, proto, tol)))
}
