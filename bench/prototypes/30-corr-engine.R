# Round-2 second pass: get_corr() ideas (round2-corr.R), added one at a time
# on top of the previous best (the .degf() and pair-variance patches of
# round2-patches.R).
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/30-corr-engine.R
# Writes bench/results/round2-corr-engine.csv.
#
# Taylor: +cells (.build_group_cells() without the data-frame row subset),
# +engine (all pairs and cells from keyed sums, one .svy_onestage() call),
# +c-sums (the dense sums in C), +stored-codes (the cluster matrices and
# the degrees of freedom from codes stored on the design).
# Replicate, general weights: +all-pairs-c (one C pass for all pairs),
# +degf-rank (.degf() without the copy of the replicate matrix).
# Replicate pattern: +engine (all pairs and cells by pattern), +degf-rank.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-corr.R")

cases <- list(
  corr_tay = quote(get_corr(d_tay, c(y1, y2, y3))),
  corr_tay_g4 = quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
  corr_rep = quote(get_corr(d_rep, c(y1, y2, y3))),
  corr_rep_g4 = quote(get_corr(d_rep, c(y1, y2, y3), group = g1))
)
ref <- lapply(cases, eval)
gc_pkg <- sc_ns$.build_group_cells(d_tay@data, "g1",
  sc_ns$.apply_domain(d_tay), TRUE)
gc_pr <- pr_build_group_cells(d_tay@data, "g1", sc_ns$.apply_domain(d_tay),
  TRUE)
stopifnot(identical(gc_pkg, gc_pr))

time_case <- function(nm, idea) {
  got <- eval(cases[[nm]])
  diff <- rel_diff(got, ref[[nm]])
  if (!(diff < 1e-10)) stop(nm, " / ", idea, ": max relative difference ",
    diff)
  b <- mark25(prototype = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- idea
  b$max_rel_diff <- diff
  print(b, digits = 4, row.names = FALSE)
  flush.console()
  b
}
res <- NULL
for (nm in names(cases)) {
  b <- mark25(package = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}

# Stored codes: the cluster matrices of d_tay made once; .degf() from them.
mats_st <- sc_ns$.build_cluster_matrices(d_tay@data, d_tay@variables)
stored_bcm <- function(data, vars) {
  if (identical(data, d_tay@data)) mats_st else
    orig_bcm(data, vars)
}
orig_bcm <- sc_ns$.build_cluster_matrices
stored_degf <- function(design, rows = .apply_domain(design)) {
  if (S7::S7_inherits(design, survey_taylor) &&
    identical(design@data, d_tay@data)) {
    idx <- which(rows)
    return(pr_degf_taylor_cells(design, mats_st, idx, rep(1L, length(idx)),
      1L))
  }
  pr_degf2(design, rows)
}
environment(stored_degf) <- sc_ns

base <- list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .vcov_pair_replicate = pr_vcov_pair_replicate,
  .validate_repweights_finite = fast_validate_repweights_finite
)
tay_steps <- list(
  "prev-best" = list(),
  "+cells" = list(get_corr = pr_make_get_corr(cells = TRUE, engine = FALSE)),
  "+engine" = list(get_corr = pr_make_get_corr(cells = TRUE, engine = TRUE)),
  "+c-sums" = list(),
  "+stored-codes" = list(.build_cluster_matrices = stored_bcm,
    .degf = stored_degf)
)
set <- base
for (st in names(tay_steps)) {
  set[names(tay_steps[[st]])] <- tay_steps[[st]]
  if (st == "+c-sums") options(round2.psu_method = "c")
  options(round2.no_fallback = st %in% c("+engine", "+c-sums",
    "+stored-codes"))
  undo <- patch_ns(set)
  for (nm in c("corr_tay", "corr_tay_g4")) {
    res <- rbind(res, time_case(nm, paste0("taylor:", st)))
  }
  undo()
}
options(round2.psu_method = NULL)

options(round2.rep_method = "c", round2.rank_method = "c")
rep_steps <- list(
  "prev-best" = list(),
  "+all-pairs-c" = list(get_corr = pr_make_get_corr(TRUE, TRUE)),
  "+degf-rank" = list(.degf = pr_degf2)
)
set <- base
for (st in names(rep_steps)) {
  set[names(rep_steps[[st]])] <- rep_steps[[st]]
  undo <- patch_ns(set)
  for (nm in c("corr_rep", "corr_rep_g4")) {
    # The general C route covers ungrouped calls only; grouped falls back.
    options(round2.no_fallback = st != "prev-best" && nm == "corr_rep")
    res <- rbind(res, time_case(nm, paste0("general:", st)))
  }
  undo()
}

pat <- pr_build_pattern(d_rep)
options(round2.pattern = pat, round2.rep_method = "pattern",
  round2.rank_method = "pattern")
pat_steps <- list(
  "prev-best" = list(),
  "+engine" = list(get_corr = pr_make_get_corr(TRUE, TRUE)),
  "+degf-rank" = list(.degf = pr_degf2),
  "+c-sums" = list()
)
set <- base
for (st in names(pat_steps)) {
  set[names(pat_steps[[st]])] <- pat_steps[[st]]
  if (st == "+c-sums") options(round2.psu_method = "c")
  options(round2.no_fallback = st != "prev-best")
  undo <- patch_ns(set)
  for (nm in c("corr_rep", "corr_rep_g4")) {
    res <- rbind(res, time_case(nm, paste0("pattern:", st)))
  }
  undo()
}
options(round2.pattern = NULL, round2.rep_method = NULL,
  round2.rank_method = NULL, round2.psu_method = NULL)
options(round2.no_fallback = NULL)
save_results(res, "round2-corr-engine.csv")
