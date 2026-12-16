# End-to-end check of the plain-R fix for the top hotspot. Swaps three
# internal helpers in the loaded namespace for versions that make integer
# codes with match(unique()) in place of factor()/interaction()/tapply(),
# then times the exported functions before and after and checks that every
# estimate and standard error is unchanged.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/07-patched-end-to-end.R
#
# The patch is a measurement aid, not a proposed diff. It covers lonely.psu
# "remove", "adjust" and "certainty" and falls back to the package code for
# "average", "fail" and a stratum with fewer observed PSUs than its sampsize.
source("bench/setup.R")
sc <- asNamespace("surveycore")
orig <- list(
  bcm = sc$.build_cluster_matrices,
  onestage = sc$.svy_onestage,
  degf_taylor = sc$.degf_taylor
)

# Dense integer codes for one vector, or for the pairs of two vectors.
fcode <- function(a, b = NULL) {
  ca <- match(a, unique(a))
  if (is.null(b)) {
    return(ca)
  }
  cb <- match(b, unique(b))
  key <- ca * (max(cb) + 1) + cb
  match(key, unique(key))
}

# Units of `cluster` within each `parent`, on every row.
units_per_parent <- function(parent, cluster) {
  pair <- fcode(parent, cluster)
  first <- !duplicated(pair)
  cnt <- tabulate(parent[first], nbins = max(parent))
  cnt[parent]
}

fast_bcm <- function(data, vars) {
  n <- nrow(data)
  k <- max(1L, if (!is.null(vars$ids)) length(vars$ids) else 0L)
  strata_id <- if (!is.null(vars$strata)) data[[vars$strata]] else rep(1L, n)
  psu_id <- if (!is.null(vars$ids)) {
    raw_ids <- data[[vars$ids[[1L]]]]
    if (isTRUE(vars$nest) && !is.null(vars$strata)) {
      fcode(strata_id, raw_ids)
    } else {
      fcode(raw_ids)
    }
  } else {
    seq_len(n)
  }
  cols <- list(psu_id)
  if (k > 1L) {
    for (j in seq(2L, k)) {
      cols[[j]] <- fcode(cols[[j - 1L]], data[[vars$ids[[j]]]])
    }
  }
  clusters_mat <- matrix(unlist(cols), nrow = n, ncol = k)
  strata_col1 <- fcode(strata_id)
  strata_mat <- matrix(c(strata_col1, unlist(cols[-k])), nrow = n, ncol = k)
  sampsize_cols <- lapply(seq_len(k), function(j) {
    parent <- if (j == 1L) strata_col1 else clusters_mat[, j - 1L]
    units_per_parent(parent, clusters_mat[, j])
  })
  sampsize_mat <- matrix(unlist(sampsize_cols), nrow = n, ncol = k)
  popsize_mat <- NULL
  if (!is.null(vars$fpc)) {
    n_fpc <- length(vars$fpc)
    popsize_cols <- lapply(seq_len(k), function(j) {
      if (j > n_fpc) {
        return(rep(Inf, n))
      }
      fpc_vals <- data[[vars$fpc[[j]]]]
      if (any(fpc_vals > 1, na.rm = TRUE)) {
        as.numeric(fpc_vals)
      } else {
        as.numeric(sampsize_cols[[j]] / fpc_vals)
      }
    })
    popsize_mat <- matrix(unlist(popsize_cols), nrow = n, ncol = k)
  }
  list(
    clusters_mat = clusters_mat,
    strata_mat = strata_mat,
    fpcs = list(sampsize = sampsize_mat, popsize = popsize_mat)
  )
}

# One stage, all strata at once: PSU totals by rowsum(), stratum centres by
# a second rowsum(), one crossprod(). No loop over strata.
fast_onestage <- function(
  x,
  strata,
  clusters,
  nPSU, # nolint: object_name_linter. Same name as .svy_onestage().
  fpc,
  lonely.psu = "remove", # nolint: object_name_linter. Caller names it.
  stage = 0L
) {
  if (NROW(x) == 0L || !lonely.psu %in% c("remove", "adjust", "certainty")) {
    return(orig$onestage(x, strata, clusters, nPSU, fpc, lonely.psu, stage))
  }
  s <- fcode(strata)
  p <- fcode(s, clusters)
  first <- !duplicated(p)
  sp <- s[first]
  nh <- nPSU[first]
  nsub <- tabulate(sp, nbins = max(s))
  if (any(nsub[sp] != nh)) {
    return(orig$onestage(x, strata, clusters, nPSU, fpc, lonely.psu, stage))
  }
  f <- if (is.null(fpc)) {
    rep(1, length(sp))
  } else {
    fp <- fpc[first]
    ifelse(fp == Inf, 1, (fp - nh) / fp)
  }
  scale <- ifelse(nh > 1L, f * nh / (nh - 1L), f)
  # A stratum whose every f is below 1e-7 contributes exactly zero.
  zero_h <- tapply_free_all_small(f, sp, max(s))
  scale[zero_h[sp]] <- 0
  tot <- rowsum(x, p, reorder = TRUE)
  ctr <- (rowsum(tot, sp, reorder = TRUE) / nsub[nsub > 0])[
    match(sp, sort(unique(sp))),
    ,
    drop = FALSE
  ]
  if (lonely.psu == "adjust") {
    lone <- nh == 1L
    if (any(lone)) {
      n_psus_all <- sum(nh[!duplicated(sp)]) # sum over strata of n_h
      rec <- colSums(x) / n_psus_all
      ctr[lone, ] <- matrix(rec, sum(lone), ncol(x), byrow = TRUE)
    }
  }
  crossprod((tot - ctr) * sqrt(scale))
}

tapply_free_all_small <- function(f, sp, n_strata) {
  big <- tabulate(sp[f >= 1e-7], nbins = n_strata)
  big == 0L
}

fast_degf_taylor <- function(data, vars) {
  ids_var <- vars$ids
  strata_var <- vars$strata
  if (!is.null(strata_var) && !is.null(ids_var)) {
    s <- fcode(data[[strata_var]])
    pairs <- fcode(s, data[[ids_var[[1L]]]])
    max(pairs) - max(s)
  } else {
    orig$degf_taylor(data, vars)
  }
}

patch <- function(on) {
  fns <- if (on) {
    list(
      .build_cluster_matrices = fast_bcm,
      .svy_onestage = fast_onestage,
      .degf_taylor = fast_degf_taylor
    )
  } else {
    list(
      .build_cluster_matrices = orig$bcm,
      .svy_onestage = orig$onestage,
      .degf_taylor = orig$degf_taylor
    )
  }
  for (nm in names(fns)) {
    f <- fns[[nm]]
    environment(f) <- sc
    utils::assignInNamespace(nm, f, "surveycore")
  }
}

# --- Cases -------------------------------------------------------------------
d_nh <- sc_taylor_nh()
nh_cc <- nh[
  stats::complete.cases(nh[, c("bpxsy1", "ridageyr", "race_f", "gender_f")]),
]
d_cc <- as_survey(
  nh_cc,
  ids = sdmvpsu,
  weights = wtint2yr,
  strata = sdmvstra,
  nest = TRUE
)
big <- make_big(1e6)
d_big <- sc_taylor_big(big)

cases <- list(
  list("get_means", "nhanes", quote(get_means(d_nh, bpxsy1, variance = "se"))),
  list(
    "get_means",
    "nhanes by race x gender",
    quote(get_means(d_nh, bpxsy1, group = c(race_f, gender_f), variance = "se"))
  ),
  list(
    "get_freqs",
    "nhanes race",
    quote(get_freqs(d_nh, race_f, variance = "se"))
  ),
  list("get_quantiles", "nhanes", quote(get_quantiles(d_nh, bpxsy1))),
  list(
    "get_ratios",
    "nhanes",
    quote(get_ratios(d_nh, bpxsy1, bpxdi1, variance = "se"))
  ),
  list(
    "get_corr",
    "nhanes 3 vars",
    quote(get_corr(d_nh, c(bpxsy1, bpxdi1, bpxpls)))
  ),
  list(
    "survey_glm",
    "nhanes gaussian",
    quote(coef(summary(survey_glm(
      d_cc,
      bpxsy1 ~ ridageyr + race_f + gender_f
    ))))
  ),
  list("get_means", "1e6 rows", quote(get_means(d_big, y1, variance = "se"))),
  list("get_freqs", "1e6 rows", quote(get_freqs(d_big, cat5, variance = "se"))),
  list(
    "survey_glm",
    "1e6 rows",
    quote(coef(summary(survey_glm(d_big, y2 ~ y3 + g1 + g2))))
  )
)

nums <- function(x) {
  x <- as.data.frame(x)
  unlist(x[vapply(x, is.numeric, logical(1L))])
}

res <- list()
for (lonely in c("adjust", "remove")) {
  options(survey.lonely.psu = lonely)
  for (cs in cases) {
    big_case <- grepl("1e6", cs[[2]])
    it <- if (big_case) 3L else 15L
    patch(FALSE)
    ref <- eval(cs[[3]])
    t_before <- time_it("before", eval(cs[[3]]), 0, max_iter = it)
    patch(TRUE)
    new <- eval(cs[[3]])
    t_after <- time_it("after", eval(cs[[3]]), 0, max_iter = it)
    a <- nums(ref)
    b <- nums(new)
    rel <- max(abs(a - b) / pmax(abs(a), 1e-300), na.rm = TRUE)
    out <- data.frame(
      fn = cs[[1]],
      case = cs[[2]],
      lonely = lonely,
      before_ms = t_before$median_ms,
      after_ms = t_after$median_ms,
      speedup = t_before$median_ms / t_after$median_ms,
      max_rel_diff = rel
    )
    print(out, digits = 3, row.names = FALSE)
    res[[length(res) + 1L]] <- out
  }
}
patch(FALSE)
res <- do.call(rbind, res)
write_results(res, "prototype-end-to-end.csv")
cat("Done.\n")
