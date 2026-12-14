# Times the cost of phase 2 tests for two families, so the plan can give a
# measured cost: building every paired design once, the surveycore calls a
# golden sweep makes, and the survey calls an oracle test adds.
#
# Run from the package root:
#   Rscript plans/survey-parity/scripts/timing.R

suppressMessages(source("plans/survey-parity/scripts/_harness.R"))
options(warn = -1)
df <- parity_frame()
keys <- parity_design_keys()

elapsed <- function(expr) {
  t0 <- proc.time()[["elapsed"]]
  force(expr)
  proc.time()[["elapsed"]] - t0
}

pairs <- list()
t_build <- elapsed(
  for (k in keys) {
    pairs[[k]] <- parity_design(k, df, "wt")
  }
)
cat(sprintf("build %d paired designs: %.1f s\n", length(keys), t_build))

subsets <- c("whole", "dom_col", "grp1", "grp2")
sc_call <- function(fun, p, s) {
  g <- switch(s, grp1 = "g1", grp2 = c("g1", "g2"), NULL)
  q <- if (is.null(g)) NULL else rlang::syms(g)
  d <- if (s == "dom_col") {
    parity_apply_domain(p, parity_subset_spec("dom_col"))$sc
  } else {
    p$sc
  }
  args <- list(d, rlang::sym("y1"), variance = c("se", "ci"))
  if (!is.null(q)) {
    args$group <- rlang::expr(c(!!!q))
  }
  if (fun == "get_quantiles") {
    args$probs <- c(0.25, 0.5)
  }
  try(do.call(fun, args), silent = TRUE)
}
sv_call <- function(fun, p, s) {
  d <- if (s == "dom_col") {
    parity_apply_domain(p, parity_subset_spec("dom_col"))$sv
  } else {
    p$sv
  }
  by <- switch(s, grp1 = ~g1, grp2 = ~ g1 + g2, NULL)
  f <- switch(
    fun,
    get_means = survey::svymean,
    get_quantiles = function(x, design, ...) {
      survey::svyquantile(x, design, c(0.25, 0.5), ci = TRUE)
    }
  )
  try(
    if (is.null(by)) {
      r <- f(~y1, d)
      confint(r)
    } else {
      r <- survey::svyby(~y1, by, d, f, keep.var = TRUE)
      confint(r)
    },
    silent = TRUE
  )
}

for (fun in c("get_means", "get_quantiles")) {
  n <- 0L
  err_sc <- 0L
  err_sv <- 0L
  t_sc <- elapsed(
    for (k in keys) {
      for (s in subsets) {
        r <- sc_call(fun, pairs[[k]], s)
        err_sc <- err_sc + inherits(r, "try-error")
        n <- n + 1L
      }
    }
  )
  t_sv <- elapsed(
    for (k in keys) {
      for (s in subsets) {
        r <- sv_call(fun, pairs[[k]], s)
        err_sv <- err_sv + inherits(r, "try-error")
      }
    }
  )
  cat(sprintf("  errors: surveycore %d, survey %d\n", err_sc, err_sv))
  cat(sprintf(
    "%s: %d cells; surveycore %.1f s (%.0f ms a cell), survey %.1f s\n",
    fun,
    n,
    t_sc,
    1000 * t_sc / n,
    t_sv
  ))
}
