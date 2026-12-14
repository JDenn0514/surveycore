# get_effective_n() against the nearest references. survey has no effective
# sample size function.
#   method = "kish": the hand formula (sum w)^2 / sum(w^2) over the rows in
#     the domain and group, with survey's weights(design) as w.
#   method = "deff": n / deff, with deff from svymean(deff = TRUE).
# Run from the package root: Rscript plans/survey-parity/scripts/effective-n.R
source("plans/survey-parity/scripts/_harness.R")

en_variants <- list(
  default = list(
    name = "default",
    kind = "default",
    edge = "none",
    y = "y1",
    method = "kish"
  ),
  deff = list(
    name = "deff",
    kind = "option",
    edge = "none",
    y = "y1",
    method = "deff"
  ),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    y = "y1",
    method = "kish",
    group_var = "gna"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "y1",
    method = "kish",
    small = TRUE
  ),
  deff_na = list(
    name = "deff_na",
    kind = "edge",
    edge = "na_rm_T",
    y = "yna",
    method = "deff"
  )
)

f_sc <- function(pair, spec, v) {
  x_arg <- if (v$method == "deff") rlang::sym(v$y) else NULL
  res <- suppressMessages(rlang::inject(get_effective_n(
    pair$sc,
    !!x_arg,
    group = !!parity_group_arg(spec),
    method = v$method,
    min_cell_n = 0L
  )))
  out <- data.frame(key = parity_key(res, spec), est = res$n_eff, n = res$n)
  out[!grepl("(^|\\.)NA($|\\.)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  cells <- parity_sv_cells(pair$sv, spec)
  rows <- lapply(names(cells), function(k) {
    d <- cells[[k]]
    if (v$method == "kish") {
      w <- if (inherits(d, "svyrep.design")) {
        stats::weights(d, "sampling")
      } else {
        stats::weights(d)
      }
      w <- w[w > 0]
      data.frame(key = k, est = sum(w)^2 / sum(w^2), n = length(w))
    } else {
      m <- svymean(stats::reformulate(v$y), d, deff = TRUE, na.rm = TRUE)
      vv <- parity_sv_vars(d)
      w <- if (inherits(d, "svyrep.design")) {
        stats::weights(d, "sampling")
      } else {
        stats::weights(d)
      }
      nn <- sum(w > 0 & !is.na(vv[[v$y]]))
      data.frame(key = k, est = nn / as.numeric(survey::deff(m)), n = nn)
    }
  })
  do.call(rbind, rows)
}

plan <- parity_plan(en_variants)
t0 <- Sys.time()
rows <- parity_run(
  "effective_n",
  "get_effective_n",
  plan,
  en_variants,
  f_sc,
  f_sv
)
parity_write(rows, "effective_n")
cat(
  "effective_n:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
