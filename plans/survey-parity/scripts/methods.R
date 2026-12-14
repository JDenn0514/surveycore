# coef(), vcov() and confint() on survey_result objects against the same
# methods on survey's svystat / svyby(covmat = TRUE) objects. Each vcov
# entry is one value of the "vcov" output, keyed "row,col" by survey's
# coefficient names.
# Run from the package root: Rscript plans/survey-parity/scripts/methods.R
source("plans/survey-parity/scripts/_harness.R")

m_variants <- list(
  means = list(
    name = "means",
    kind = "default",
    edge = "none",
    fn = "get_means",
    y = "y1",
    svyfun = "svymean"
  ),
  totals = list(
    name = "totals",
    kind = "default",
    edge = "none",
    fn = "get_totals",
    y = "y1",
    svyfun = "svytotal"
  ),
  freqs = list(
    name = "freqs",
    kind = "default",
    edge = "none",
    fn = "get_freqs",
    y = "f",
    svyfun = "svymean",
    level = TRUE
  ),
  totals_factor = list(
    name = "totals_factor",
    kind = "default",
    edge = "none",
    fn = "get_totals",
    y = "f",
    svyfun = "svytotal",
    level = TRUE
  ),
  ratios = list(
    name = "ratios",
    kind = "default",
    edge = "none",
    fn = "get_ratios",
    y = "y1",
    den = "y4",
    svyfun = "svyratio"
  )
)

.flat <- function(key, est, vc, lo, hi) {
  vk <- outer(key, key, paste, sep = ",")
  rbind(
    data.frame(
      key = paste0("coef:", key),
      coef = est,
      vcov = NA,
      ci_low = lo,
      ci_high = hi
    ),
    data.frame(
      key = paste0("vcov:", as.vector(vk)),
      coef = NA,
      vcov = as.vector(vc),
      ci_low = NA,
      ci_high = NA
    )
  )
}

f_sc <- function(pair, spec, v) {
  fn <- get(v$fn)
  args <- list(pair$sc, rlang::sym(v$y))
  if (!is.null(v$den)) {
    args <- c(args, list(rlang::sym(v$den)))
  }
  res <- rlang::inject(fn(
    !!!args,
    group = !!parity_group_arg(spec),
    variance = c("se", "ci"),
    min_cell_n = 0L
  ))
  key <- if (isTRUE(v$level)) {
    parity_key(res, spec, level_col = v$y, level_prefix = v$y)
  } else {
    parity_key(res, spec)
  }
  ci <- stats::confint(res, level = 0.90)
  .flat(key, as.numeric(stats::coef(res)), stats::vcov(res), ci[, 1L], ci[, 2L])
}

f_sv <- function(pair, spec, v) {
  svyfun <- get(v$svyfun)
  fml <- stats::reformulate(v$y)
  if (length(spec$group) == 0L) {
    r <- if (!is.null(v$den)) {
      svyfun(fml, stats::reformulate(v$den), pair$sv)
    } else {
      svyfun(fml, pair$sv)
    }
  } else {
    extra <- if (!is.null(v$den)) {
      list(denominator = stats::reformulate(v$den))
    } else {
      list()
    }
    r <- do.call(
      svyby,
      c(
        list(fml, stats::reformulate(spec$group), pair$sv, svyfun),
        extra,
        list(covmat = TRUE)
      )
    )
  }
  est <- stats::coef(r)
  key <- names(est)
  if (length(spec$group) == 0L && length(est) == 1L) {
    key <- "all"
  }
  vc <- as.matrix(stats::vcov(r))
  ci <- stats::confint(r, level = 0.90)
  .flat(key, as.numeric(est), vc, ci[, 1L], ci[, 2L])
}

designs <- parity_design_keys()
subsets <- c("whole", "dom_col", "grp1", "grp2", "grp_dom")
plan <- expand.grid(
  design = designs,
  subset = subsets,
  variant = names(m_variants),
  stringsAsFactors = FALSE
)
plan$lonely <- NA_character_
t0 <- Sys.time()
rows <- parity_run("methods", "coef/vcov/confint", plan, m_variants, f_sc, f_sv)
parity_write(rows, "methods")
cat(
  "methods:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
