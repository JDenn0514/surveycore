# get_freqs() against survey::svymean() on a factor / svyby(svymean).
# A level's pct is survey's proportion for that level; a level's n is the
# count of rows holding it.
# Run from the package root: Rscript plans/survey-parity/scripts/freqs.R
source("plans/survey-parity/scripts/_harness.R")

freqs_variants <- list(
  default = list(name = "default", kind = "default", edge = "none", y = "f"),
  na_rm_T = list(name = "na_rm_T", kind = "edge", edge = "na_rm_T", y = "fna"),
  na_rm_F = list(
    name = "na_rm_F",
    kind = "edge",
    edge = "na_rm_F",
    y = "fna",
    na.rm = FALSE,
    sv_y = "fna_lvl"
  ),
  na_group = list(
    name = "na_group",
    kind = "edge",
    edge = "na_group",
    y = "f",
    group_var = "gna"
  ),
  zero_wt = list(
    name = "zero_wt",
    kind = "edge",
    edge = "zero_wt",
    y = "f",
    wcol = "wt0"
  ),
  constant = list(
    name = "constant",
    kind = "edge",
    edge = "constant",
    y = "g_single"
  ),
  logical = list(
    name = "logical",
    kind = "edge",
    edge = "logical",
    y = "yl",
    sv_y = "yl_f"
  ),
  character = list(
    name = "character",
    kind = "edge",
    edge = "character",
    y = "ych",
    sv_y = "f"
  ),
  factor_unused = list(
    name = "factor_unused",
    kind = "edge",
    edge = "factor_unused",
    y = "f_unused"
  ),
  labelled = list(
    name = "labelled",
    kind = "edge",
    edge = "labelled",
    y = "ylab",
    sv_y = "ylab_f"
  ),
  small_n = list(
    name = "small_n",
    kind = "edge",
    edge = "small_n",
    y = "f",
    small = TRUE
  ),
  conf90 = list(
    name = "conf90",
    kind = "option",
    edge = "conf90",
    y = "f",
    conf = 0.90
  ),
  allvar = list(
    name = "allvar",
    kind = "option",
    edge = "none",
    y = "f",
    variance = c("se", "ci", "var", "deff")
  ),
  n_weighted = list(
    name = "n_weighted",
    kind = "option",
    edge = "none",
    y = "f",
    n_weighted = TRUE
  )
)

f_sc <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  variance <- if (is.null(v$variance)) c("se", "ci") else v$variance
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  res <- rlang::inject(get_freqs(
    pair$sc,
    !!rlang::sym(v$y),
    group = !!parity_group_arg(spec),
    variance = variance,
    conf_level = conf,
    na.rm = na_rm,
    min_cell_n = 0L,
    n_weighted = isTRUE(v$n_weighted)
  ))
  sv_y <- if (is.null(v$sv_y)) v$y else v$sv_y
  out <- data.frame(
    key = parity_key(res, spec, level_col = v$y, level_prefix = sv_y),
    est = res$pct,
    se = res$se,
    ci_low = res$ci_low,
    ci_high = res$ci_high,
    n = res$n
  )
  if ("var" %in% names(res)) {
    out$var <- res$var
  }
  if ("deff" %in% names(res)) {
    out$deff <- res$deff
  }
  # n_weighted goes in the var slot's place as its own output.
  if (isTRUE(v$n_weighted)) {
    out$stat <- res$n_weighted
  }
  out[!grepl("(^|\\.)NA($|\\.|:)", out$key), , drop = FALSE]
}

f_sv <- function(pair, spec, v) {
  conf <- if (is.null(v$conf)) 0.95 else v$conf
  na_rm <- if (is.null(v$na.rm)) TRUE else v$na.rm
  sv_y <- if (is.null(v$sv_y)) v$y else v$sv_y
  fml <- stats::reformulate(sv_y)
  want_deff <- !is.null(v$variance) && "deff" %in% v$variance
  out <- parity_sv_std(
    pair$sv,
    spec,
    fml,
    svymean,
    level = conf,
    deff = want_deff,
    na.rm = TRUE
  )
  # A one-level factor: survey names the single coefficient by the level.
  if (length(spec$group) == 0L && identical(out$key, "all")) {
    out$key <- paste0(sv_y, levels(factor(pair$sc@data[[sv_y]])))
  }
  if (!is.null(v$variance) && "var" %in% v$variance) {
    out$var <- out$se^2
  }
  # Counts per level, over the domain, group and phase 2 rows.
  d <- pair$sc@data
  m <- rep(TRUE, nrow(d))
  if (!is.null(spec$dom)) {
    m <- m & d[[spec$dom]]
  }
  if (S7::S7_inherits(pair$sc, survey_twophase)) {
    m <- m & d$subset
  }
  lev <- paste0(sv_y, as.character(d[[sv_y]]))
  key <- if (length(spec$group)) {
    paste0(
      do.call(paste, c(lapply(spec$group, function(g) d[[g]]), sep = ".")),
      ":",
      lev
    )
  } else {
    lev
  }
  cnt <- tapply(m, key, sum)
  out$n <- as.numeric(cnt[out$key])
  out$n[is.na(out$n)] <- 0
  if (isTRUE(v$n_weighted)) {
    tot <- parity_sv_std(pair$sv, spec, fml, svytotal, na.rm = TRUE)
    if (length(spec$group) == 0L && identical(tot$key, "all")) {
      tot$key <- out$key
    }
    out$stat <- tot$est[match(out$key, tot$key)]
  }
  out
}

plan <- parity_plan(freqs_variants)
t0 <- Sys.time()
rows <- parity_run("freqs", "get_freqs", plan, freqs_variants, f_sc, f_sv)
parity_write(rows, "freqs")
cat(
  "freqs:",
  nrow(rows),
  "rows in",
  round(as.numeric(Sys.time() - t0, units = "secs")),
  "s\n"
)
print(table(rows$status))
