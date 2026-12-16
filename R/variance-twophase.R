# ---------------------------------------------------------------------------
# R/variance-twophase.R
# ---------------------------------------------------------------------------
# Two-phase sampling variance estimation for survey_twophase designs.
#
# ATTRIBUTION — VENDORED CODE:
# The functions .twophasevar(), .twophase_phase1_var(), .twophase_phase2_var(),
# .twophase_same_scale(), .twophase_full_var() and .compute_phase2_probs() are
# adapted from the survey package by Thomas Lumley
# (https://cran.r-project.org/package=survey), licensed under GPL-2 | GPL-3.
# Modifications: integrated with S7 classes; three-method dispatch made
# explicit; RCPP path removed; error messages converted to cli format;
# data access via @variables instead of survey's internal list structure;
# the twophase2 check matrices reduced to grouped sums.
# ---------------------------------------------------------------------------

# ===========================================================================
# Section 1: General two-phase variance engine
# ===========================================================================

# General two-phase variance engine. Dispatches to phase 1 and optionally
# phase 2 variance components based on method stored in design@variables$method.
# Returns a numeric scalar.
#
# `dropped` marks the phase 2 rows that the analysis drops as NA outcomes
# (full length, or NULL for none). Under "approx" and "simple" a phase 1 unit
# or a stratum whose phase 2 rows are all dropped leaves the design, as
# survey's na.rm = TRUE does: survey subsets the design and pads the unit with
# a zero row and a phase 2 fraction of 1 (issue #485). Other zero-influence
# rows, such as rows outside a domain, keep the unit in the design.
#' @noRd
.twophasevar <- function(
  influence,
  design,
  lonely_psu = getOption("survey.lonely.psu", "remove"),
  dropped = NULL,
  call = rlang::caller_env()
) {
  vars <- design@variables
  method <- vars$method
  subset <- design@data[[vars$subset]] # logical vector, length = nrow(data)

  # method = "full" needs no phase 2 column: with no ids2, strata2 or probs2,
  # phase 2 is a simple random sample of the phase 1 rows, drawn at n2 / n1 or
  # at the fpc2 rate, as in survey::twophase2() (issue #527)

  # method = "full" is survey::twophase2()'s Horvitz-Thompson variance;
  # "approx" and "simple" are survey::twophase()'s, and "simple" is "approx":
  # survey documents the two as the same method and never branches on
  # "simple" (issue #330)
  v <- if (identical(method, "full")) {
    .twophase_full_var(influence, design)
  } else {
    # Phase 1 and Phase 2 variance contributions
    if (is.null(dropped)) {
      dropped <- rep(FALSE, length(subset))
    }
    .twophase_phase1_var(influence, design, lonely_psu, dropped) +
      .twophase_phase2_var(
        influence,
        design,
        subset,
        lonely_psu,
        dropped,
        call = call
      )
  }

  .twophase_negative_to_na(v, influence)
}


# A negative two-phase variance means the design information contradicts
# itself, for example Phase 2 probabilities that do not describe the Phase 2
# sample. survey reports the standard error as NaN; the analysis functions
# take sqrt(max(0, v)) and would report 0. Return NA with a warning instead
# (issue #484). The tolerance is the rounding error of a quadratic form in
# the influence whose matrix entries are at most 1 in size, so a variance
# that is zero up to rounding is kept.
#' @noRd
.twophase_negative_to_na <- function(v, influence) {
  tol <- length(influence) * .Machine$double.eps * sum(abs(influence))^2
  if (is.na(v) || v >= -tol) {
    return(v)
  }
  cli::cli_warn(
    c(
      "!" = "The two-phase variance estimate is negative ({signif(v, 3)}).",
      "i" = paste0(
        "The phase 1 and phase 2 design information disagree, for example ",
        "phase 2 probabilities that do not describe the phase 2 sample."
      ),
      "i" = "The standard error is set to {.code NA}."
    ),
    class = "surveycore_warning_twophase_negative_variance"
  )
  NA_real_
}


# ===========================================================================
# Section 2: Phase 1 and Phase 2 variance components
# ===========================================================================

# Compute phase 1 variance contribution, for "approx" and "simple".
# Adapted from survey:::svyrecvar.phase1(), multistage.phase1(),
# onestage.phase1() and onestrat.phase1(). Within each stratum of a stage,
#   V_s = f_s * nfull_s / (nfull_s - 1) *
#         sum_j { ((x_j * pi2_j - xcenter_s) / sqrt(pi2_j))^2 }
# where j runs over the stage's units with a phase 2 row, x_j is the unit's
# total of the influence, n_s and nfull_s count the stratum's units in phase 2
# and in phase 1, xcenter_s = mean(x_j * n_s / nfull_s), pi2_j is the unit's
# phase 2 fraction (survey's `usu`, from .twophase_usu()) and
# f_s = (N_s - nfull_s) / N_s is the stage's fpc factor (1 with no fpc).
#
# With a phase 1 fpc and more than one stage, each first-stage unit adds the
# same term for the stages below it, times nfull / N of its stratum, as the
# Taylor path's .svy_multistage() does; a stage with no fpc column of its own
# is sampled with replacement (N = Inf). Without a phase 1 fpc, phase 1 is
# one stage of ultimate clusters (issues #512 and #513).
#
# A stratum with one phase 2 unit follows options(survey.lonely.psu) as
# survey:::onestrat.phase1() does; see .twophase_lonely_phase1().
#
# A unit whose phase 2 rows are all `dropped` keeps its zero total and takes
# a phase 2 fraction of 1; a stratum whose phase 2 rows are all `dropped`
# leaves the sum (issue #485).
# Returns a numeric scalar.
#' @noRd
.twophase_phase1_var <- function(influence, design, lonely_psu, dropped) {
  data <- design@data
  ph1_vars <- design@variables$phase1
  subset <- data[[design@variables$subset]]

  # Phase 1 units, strata, unit counts and population sizes for every stage,
  # over all phase 1 rows; a fraction fpc becomes the phase 1 unit count over
  # the fraction (issue #484)
  mats <- .build_cluster_matrices(data, ph1_vars)
  usu <- .twophase_usu(design, mats$clusters_mat, mats$strata_mat, subset)

  # The labels that name a lonely stratum in the "fail" error, one column per
  # stage: the stage 1 strata, then the parent unit of each lower stage
  strata_lab <- if (!is.null(ph1_vars$strata)) {
    as.character(data[[ph1_vars$strata]])
  } else {
    rep("1", nrow(data))
  }
  parent_lab <- lapply(ph1_vars$ids, function(v) as.character(data[[v]]))
  labels <- do.call(cbind, c(list(strata_lab), parent_lab))
  labels <- labels[, seq_len(ncol(mats$clusters_mat)), drop = FALSE]

  ph2 <- which(subset)
  usu <- .twophase_usu_dropped(
    usu,
    mats$clusters_mat[ph2, , drop = FALSE],
    dropped[ph2]
  )
  popsize <- mats$fpcs$popsize
  .twophase_phase1_stages(
    x = influence[ph2],
    clusters = mats$clusters_mat[ph2, , drop = FALSE],
    strata = mats$strata_mat[ph2, , drop = FALSE],
    n_full = mats$fpcs$sampsize[ph2, , drop = FALSE],
    popsize = if (is.null(popsize)) NULL else popsize[ph2, , drop = FALSE],
    usu = usu,
    labels = labels[ph2, , drop = FALSE],
    dropped = dropped[ph2],
    lonely_psu = lonely_psu,
    stage = 1L
  )
}


# survey's usu after na.rm = TRUE: 1 for every phase 2 row of a stage j unit
# whose phase 2 rows are all dropped. A unit is keyed by its stage 1 to j
# labels, since lower-stage labels may repeat across parents.
#' @noRd
.twophase_usu_dropped <- function(usu, clusters, dropped) {
  if (!any(dropped)) {
    return(usu)
  }
  for (j in seq_len(ncol(clusters))) {
    key <- interaction(
      as.data.frame(clusters[, seq_len(j), drop = FALSE]),
      drop = TRUE
    )
    emptied <- as.logical(stats::ave(dropped, key, FUN = all))
    usu[emptied, j] <- 1
  }
  usu
}


# Phase 1 term of one stage and, with an fpc, of the stages below it
# (survey:::multistage.phase1()). Every argument holds the phase 2 rows only;
# the matrices hold one column per remaining stage.
#' @noRd
.twophase_phase1_stages <- function(
  x,
  clusters,
  strata,
  n_full,
  popsize,
  usu,
  labels,
  dropped,
  lonely_psu,
  stage
) {
  v <- .twophase_phase1_onestage(
    x,
    cluster = clusters[, 1L],
    strata = strata[, 1L],
    n_full = n_full[, 1L],
    popsize = if (is.null(popsize)) NULL else popsize[, 1L],
    usu = usu[, 1L],
    labels = labels[, 1L],
    dropped = dropped,
    lonely_psu = lonely_psu,
    stage = stage
  )

  if (!is.null(popsize) && ncol(clusters) > 1L) {
    rest <- -1L
    for (idx in split(seq_along(x), clusters[, 1L])) {
      first <- idx[[1L]]
      v <- v +
        .twophase_phase1_stages(
          x[idx],
          clusters = clusters[idx, rest, drop = FALSE],
          strata = strata[idx, rest, drop = FALSE],
          n_full = n_full[idx, rest, drop = FALSE],
          popsize = popsize[idx, rest, drop = FALSE],
          usu = usu[idx, rest, drop = FALSE],
          labels = labels[idx, rest, drop = FALSE],
          dropped = dropped[idx],
          lonely_psu = lonely_psu,
          stage = stage + 1L
        ) *
          n_full[first, 1L] /
          popsize[first, 1L]
    }
  }
  v
}


# Phase 1 term of one stage, summed over its strata (survey:::
# onestage.phase1() and onestrat.phase1()). "average" leaves a lonely stratum
# NA; survey scales the other strata's sum by the share of strata that gave a
# value.
#' @noRd
.twophase_phase1_onestage <- function(
  x,
  cluster,
  strata,
  n_full,
  popsize,
  usu,
  labels,
  dropped,
  lonely_psu,
  stage
) {
  by_stratum <- split(seq_along(x), strata)
  kept <- vapply(by_stratum, function(idx) !all(dropped[idx]), logical(1L))
  if (!any(kept)) {
    return(0)
  }
  v <- vapply(
    by_stratum[kept],
    function(idx) {
      first <- idx[[1L]]

      # Unit totals of the influence. The unit's fraction is the mean over
      # its rows, deliberately not survey's rule: onestrat.phase1() pairs
      # rowsum()'s sorted unit totals with usu in row order, so its SE moves
      # with row order and unit labels when the fraction varies inside a unit
      # (issue #341).
      x_agg <- as.numeric(tapply(x[idx], cluster[idx], sum))
      pi2 <- as.numeric(tapply(usu[idx], cluster[idx], mean))
      n_s <- length(x_agg)
      nfull_s <- n_full[[first]]
      lonely <- n_s <= 1L

      # xcenter = colMeans(x * n / nfull), before multiplying by pi2; survey
      # leaves a lonely unit uncentred under "adjust" only
      x_scaled <- x_agg * pi2
      if (!lonely || lonely_psu != "adjust") {
        x_scaled <- x_scaled - mean(x_agg * n_s / nfull_s)
      }

      f_s <- if (is.null(popsize) || is.infinite(popsize[[first]])) {
        1
      } else {
        (popsize[[first]] - nfull_s) / popsize[[first]]
      }

      # A lonely stratum takes no n / (n - 1) factor, as in survey
      scale_s <- if (lonely) f_s else f_s * nfull_s / (nfull_s - 1)
      v_s <- sum((x_scaled / sqrt(pi2))^2) * scale_s
      if (lonely) {
        .twophase_lonely_phase1(v_s, f_s, lonely_psu, labels[[first]], stage)
      } else {
        v_s
      }
    },
    numeric(1L)
  )

  ok <- !is.na(v)
  sum(v[ok]) * length(v) / sum(ok)
}


# Phase 2 fraction of the phase 1 units of each stage, for the phase 2 rows
# (survey's `usu`): a matrix with one column per stage. Column j counts the
# stage j units with a phase 2 row over all stage j units, within the row's
# phase 2 stratum when strata2 is given and within its stage j stratum
# otherwise. Each stage reads its own column.
#
# Deliberately not survey's rule at stage 1. survey::twophase() takes every
# stage's fraction from the last-stage units (issue #526). With no phase 1
# fpc a two-stage phase 1 is the same design as its one-stage form, and
# survey's phase 1 term then changes with the stage declaration alone; the
# PSU fraction keeps it the same. The two fractions agree only where phase 2
# takes whole PSUs, strata2 is the phase 1 strata and every PSU has the same
# number of SSUs. Without strata2, survey counts SSUs within each PSU, so its
# fraction is 1 for a PSU that phase 2 takes whole.
#' @noRd
.twophase_usu <- function(design, clusters, strata, subset) {
  strata2_var <- design@variables$phase2$strata
  every_row <- rep(TRUE, length(subset))
  fracs <- lapply(seq_len(ncol(clusters)), function(j) {
    group <- if (is.null(strata2_var)) {
      as.character(strata[, j])
    } else {
      as.character(design@data[[strata2_var]])
    }
    .count_units(clusters[, j], group, subset)[subset] /
      .count_units(clusters[, j], group, every_row)[subset]
  })
  matrix(unlist(fracs), ncol = ncol(clusters))
}


# Phase 1 term of a stratum with one phase 2 PSU, under
# options(survey.lonely.psu). Follows survey:::onestrat.phase1(), which keeps
# the term for "remove", "certainty" and "adjust" (v1_s is already built with
# the option's centring) and drops it for "average". The term is not zero
# under "remove" when the PSU's phase 2 fraction is not 1 / nPSUfull, i.e.
# when its strata2 stratum is not its phase 1 stratum (issue #465). The two
# errors carry the classes of the Taylor path's .svy_onestrat().
#' @noRd
.twophase_lonely_phase1 <- function(
  v1_s,
  f_s,
  lonely_psu,
  stratum,
  stage = 1L
) {
  if (f_s < 1e-7) {
    return(0)
  }
  switch(
    lonely_psu,
    certainty = v1_s,
    remove = v1_s,
    adjust = v1_s,
    average = NA_real_,
    fail = cli::cli_abort(
      c("x" = "Stratum {.val {stratum}} has only one PSU at stage {stage}."),
      class = "surveycore_error_lonely_psu"
    ),
    cli::cli_abort(
      c("x" = "Unknown {.arg lonely.psu} value: {.val {lonely_psu}}."),
      class = "surveycore_error_lonely_psu_unknown_option"
    )
  )
}


# Compute phase 2 variance contribution (used by "approx" and "simple").
# Adapted from the phase 2 component of survey:::twophasevar.
# The Phase 2 score is the influence itself when no Phase 1 sampling unit
# holds more than one Phase 2 unit (survey's `samescale`), and the influence
# times sqrt(1 / w1) otherwise.
# Returns a numeric scalar (extracts [1L, 1L] from the .svy_recvar() matrix).
#' @noRd
.twophase_phase2_var <- function(
  influence,
  design,
  subset,
  lonely_psu,
  dropped = rep(FALSE, length(subset)),
  call = rlang::caller_env()
) {
  ph1_vars <- design@variables$phase1
  ph2_vars <- design@variables$phase2
  ph2_data <- design@data[subset, , drop = FALSE]
  n_ph2 <- nrow(ph2_data)

  # Phase 2 score
  score_ph2 <- if (.twophase_same_scale(design, subset)) {
    influence[subset]
  } else {
    w1 <- design@data[[ph1_vars$weights]]
    influence[subset] * sqrt(1 / w1[subset])
  }
  score_mat <- matrix(score_ph2, ncol = 1L)

  # Phase 2 strata column
  strata2_col <- if (!is.null(ph2_vars$strata)) {
    ph2_data[[ph2_vars$strata]]
  } else {
    rep(1L, n_ph2)
  }

  # Phase 2 PSU column (each row is own PSU if no ids2)
  psu2_col <- if (!is.null(ph2_vars$ids)) {
    ph2_data[[ph2_vars$ids[[1L]]]]
  } else {
    seq_len(n_ph2)
  }

  clusters2_mat <- matrix(psu2_col, ncol = 1L)
  # Integer codes, as the Taylor path passes: .svy_onestage() counts PSUs by
  # as.numeric(strata) for "adjust", which turns character codes into NA and
  # made a lonely phase 2 stratum's term infinite (issue #465)
  strata2_mat <- matrix(
    as.integer(interaction(strata2_col, drop = TRUE)),
    ncol = 1L
  )

  # Phase 2 sampsize: unique PSU IDs per Phase 2 stratum among subset == TRUE
  psu2_per_stratum <- tapply(psu2_col, strata2_col, function(ps) {
    length(unique(ps))
  })
  sampsize2_vec <- as.integer(psu2_per_stratum[as.character(strata2_col)])
  sampsize2_mat <- matrix(sampsize2_vec, ncol = 1L)

  # Phase 2 popsize
  popsize2_mat <- if (!is.null(ph2_vars$fpc)) {
    # Explicit FPC column, as population sizes or sampling fractions (issue
    # #466: as.integer() read every fraction as 0)
    fpc2_vals <- as.numeric(ph2_data[[ph2_vars$fpc]])
    popsize2_vec <- if (.fpc_is_fraction(fpc2_vals, rep(TRUE, n_ph2))) {
      sampsize2_vec / fpc2_vals
    } else {
      fpc2_vals
    }
    matrix(popsize2_vec, ncol = 1L)
  } else if (!is.null(ph2_vars$strata) || !is.null(ph2_vars$ids)) {
    # Auto-compute popsize from all Phase 1 rows
    strata2_all <- if (!is.null(ph2_vars$strata)) {
      design@data[[ph2_vars$strata]]
    } else {
      rep(1L, nrow(design@data))
    }
    psu2_all <- if (!is.null(ph2_vars$ids)) {
      design@data[[ph2_vars$ids[[1L]]]]
    } else {
      seq_len(nrow(design@data))
    }
    pop2_per_stratum <- tapply(psu2_all, strata2_all, function(ps) {
      length(unique(ps))
    })
    popsize2_vec <- as.integer(pop2_per_stratum[as.character(strata2_col)])
    matrix(popsize2_vec, ncol = 1L)
  } else {
    # No explicit Phase 2 structure (probs2, strata2, ids2, or fpc2):
    # treat Phase 1 sample as the Phase 2 population (standard two-phase FPC)
    matrix(rep(as.integer(nrow(design@data)), n_ph2), ncol = 1L)
  }

  fpcs2 <- list(sampsize = sampsize2_mat, popsize = popsize2_mat)

  # A phase 2 stratum whose rows are all dropped as NA outcomes leaves the
  # design, as in survey's na.rm = TRUE (issue #485). Its rows have zero
  # influence, so only the lonely-stratum rules see the difference.
  emptied <- as.logical(stats::ave(
    dropped[subset],
    strata2_mat[, 1L],
    FUN = all
  ))
  if (any(emptied)) {
    if (all(emptied)) {
      return(0)
    }
    keep <- !emptied
    score_mat <- score_mat[keep, , drop = FALSE]
    clusters2_mat <- clusters2_mat[keep, , drop = FALSE]
    strata2_mat <- strata2_mat[keep, , drop = FALSE]
    fpcs2 <- list(
      sampsize = fpcs2$sampsize[keep, , drop = FALSE],
      popsize = fpcs2$popsize[keep, , drop = FALSE]
    )
  }

  v <- .svy_recvar(
    score_mat,
    clusters2_mat,
    strata2_mat,
    fpcs2,
    lonely.psu = lonely_psu,
    call = call
  )
  v[1L, 1L]
}


# Does each Phase 1 sampling unit hold at most one Phase 2 unit? This is
# survey::twophase()'s `samescale`: it takes the last-stage Phase 1 cluster of
# the first row of each Phase 2 first-stage unit and checks for repeats. It
# holds for an unclustered Phase 1 and when ids2 names the Phase 1 cluster; it
# fails when Phase 2 subsamples rows or smaller units within Phase 1 clusters.
# A Phase 1 unit is keyed by its stratum and every id stage, so nested ids
# count once per stratum.
#' @noRd
.twophase_same_scale <- function(design, subset) {
  ph1_vars <- design@variables$phase1
  data <- design@data
  n <- nrow(data)

  unit1 <- if (is.null(ph1_vars$ids)) {
    as.character(seq_len(n))
  } else {
    strata1 <- if (!is.null(ph1_vars$strata)) {
      as.character(data[[ph1_vars$strata]])
    } else {
      rep("1", n)
    }
    stages <- lapply(ph1_vars$ids, function(v) as.character(data[[v]]))
    do.call(paste, c(list(strata1), stages, sep = "\r"))
  }
  unit2 <- .phase2_units(design)$psu

  first_rows <- !duplicated(unit2[subset])
  anyDuplicated(unit1[subset][first_rows]) == 0L
}


# Compute the method = "full" variance: the double-expansion
# Horvitz-Thompson estimator of survey:::twophase2var(),
#   V = sum_ij x_i x_j * (D1 + D2 - D1 o D2)_ij,
# over Phase 2 rows, where x is the (already weighted) influence and D1, D2
# are survey's "check" matrices (pi_ij - pi_i pi_j) / pi_ij for each phase
# (survey:::Dcheck_subset, survey:::Dcheck_strat, survey:::twophaseDcheck).
# Each D takes one of three values for a pair of rows:
#   same sampling unit            1 - p
#   same stratum, other unit      -(1 - p) / (n_h - 1)
#   otherwise                     0
# where p is the unit's inclusion probability and n_h the number of units
# sampled in the stratum. Each value is a function of the row i's unit, so
# the quadratic form reduces to sums of x within groups and needs no n x n
# matrix.
#
# Phase 1: p = 1 / w1 taken from each unit's first Phase 2 row (as survey
# does); the off-diagonal term applies only with a Phase 1 fpc, because
# survey treats a design without one as sampled with replacement. A Phase 1
# with no weights, probs, strata or fpc and no repeated cluster is iid, as in
# survey (phase1_is_iid): D1 is the identity, i.e. p = 0.
# n_h counts the stratum's Phase 1 units. survey 4.5 reads n_h from the wrong
# rows here (Dcheck_multi_subset passes a row-length sampsize that
# Dcheck_subset indexes by unit), which changes the answer when a Phase 1 fpc
# meets strata with unequal unit counts; this function uses the stratum's own
# count.
#
# Both phases use their first-stage clusters only, and lonely PSUs need no
# rule: a stratum with one unit has no off-diagonal pair.
# Returns a numeric scalar.
#' @noRd
.twophase_full_var <- function(influence, design) {
  data <- design@data
  vars <- design@variables
  ph1_vars <- vars$phase1
  subset <- data[[vars$subset]]
  n <- nrow(data)

  # Phase 1 units (keyed by stratum, so nested and unique ids agree)
  strata1 <- if (!is.null(ph1_vars$strata)) {
    as.character(data[[ph1_vars$strata]])
  } else {
    rep("1", n)
  }
  ids1 <- if (!is.null(ph1_vars$ids)) {
    as.character(data[[ph1_vars$ids[[1L]]]])
  } else {
    as.character(seq_len(n))
  }
  psu1 <- paste(strata1, ids1, sep = "\r")
  n1_h <- .count_units(psu1, strata1, rep(TRUE, n))

  phase1_is_iid <- .twophase_phase1_is_iid(design)

  # Phase 2 units and probabilities
  units2 <- .phase2_units(design)
  pi2 <- .compute_phase2_probs(design, subset)
  n2_h <- .count_units(units2$psu, units2$strata, subset)

  # Restrict everything to Phase 2 rows
  x <- influence[subset]
  strata1 <- strata1[subset]
  psu1 <- psu1[subset]
  n1_h <- n1_h[subset]
  strata2 <- units2$strata[subset]
  psu2 <- units2$psu[subset]
  n2_h <- n2_h[subset]

  # Unit-level probabilities, from each unit's first Phase 2 row
  first_of <- function(v, unit) v[match(unit, unit)]
  p1 <- if (phase1_is_iid) {
    rep(0, length(x))
  } else {
    first_of(1 / data[[ph1_vars$weights]][subset], psu1)
  }
  p2 <- first_of(pi2[subset], psu2)

  same_unit1 <- 1 - p1
  same_strat1 <- if (is.null(ph1_vars$fpc)) {
    rep(0, length(x))
  } else {
    -(1 - p1) / (n1_h - 1)
  }
  same_strat1[n1_h <= 1] <- 0
  same_unit2 <- 1 - p2
  same_strat2 <- -(1 - p2) / (n2_h - 1)
  same_strat2[n2_h <= 1] <- 0

  # Sums of x over each row's groups
  group_sum <- function(...) stats::ave(x, ..., FUN = sum)
  s_u1 <- group_sum(psu1)
  s_s1 <- group_sum(strata1)
  s_u2 <- group_sum(psu2)
  s_s2 <- group_sum(strata2)
  s_u1u2 <- group_sum(psu1, psu2)
  s_u1s2 <- group_sum(psu1, strata2)
  s_s1u2 <- group_sum(strata1, psu2)
  s_s1s2 <- group_sum(strata1, strata2)

  # (D1 x)_i, (D2 x)_i and ((D1 o D2) x)_i; "other unit" sums subtract the
  # same-unit part
  d1x <- same_unit1 * s_u1 + same_strat1 * (s_s1 - s_u1)
  d2x <- same_unit2 * s_u2 + same_strat2 * (s_s2 - s_u2)
  d12x <- same_unit1 *
    same_unit2 *
    s_u1u2 +
    same_unit1 * same_strat2 * (s_u1s2 - s_u1u2) +
    same_strat1 * same_unit2 * (s_s1u2 - s_u1u2) +
    same_strat1 * same_strat2 * (s_s1s2 - s_u1s2 - s_s1u2 + s_u1u2)

  sum(x * (d1x + d2x - d12x))
}


# ===========================================================================
# Section 3: Phase 2 probability computation
# ===========================================================================

# Derive conditional Phase 2 inclusion probabilities (pi2|1,i).
# Adapted from the phase 2 design survey::twophase() and survey::twophase2()
# build from data[subset, ].
#
# Priority: an explicit probs2 column, then fpc2, then the fraction of Phase 2
# sampling units drawn within each Phase 2 stratum. A Phase 2 sampling unit is
# the first-stage ids2 cluster when ids2 is given, and the row otherwise, so
# cluster subsampling gets the cluster fraction (m_h / M_h) and not the row
# fraction. With no strata2 the whole Phase 1 sample is one stratum.
# Returns numeric vector of length nrow(design@data), with 1 for Phase 1-only
# rows (influence = 0 there, so the placeholder value does not affect results).
#' @noRd
.compute_phase2_probs <- function(design, subset) {
  vars <- design@variables
  data <- design@data

  if (!is.null(vars$phase2$probs)) {
    pi2 <- as.numeric(data[[vars$phase2$probs]])
  } else {
    units <- .phase2_units(design)
    n2_h <- .count_units(units$psu, units$strata, subset)
    pi2 <- if (!is.null(vars$phase2$fpc)) {
      fpc2 <- as.numeric(data[[vars$phase2$fpc]])
      if (.fpc_is_fraction(fpc2, subset)) fpc2 else n2_h / fpc2
    } else {
      n2_h / .count_units(units$psu, units$strata, rep(TRUE, nrow(data)))
    }
  }

  pi2[!subset] <- 1 # Phase 1-only rows: placeholder 1
  pi2
}


# Does an fpc column hold sampling fractions? survey::as.fpc() reads a column
# whose values are all <= 1 as sampling fractions (population size = sample
# size / fraction) and any other column as population sizes. `rows` selects
# the rows of the phase the column describes: the Phase 2 rows for fpc2, every
# row for the Phase 1 fpc. The Phase 2 probabilities and the Phase 2 variance
# both read fpc2 through this test, so they cannot disagree on its form
# (issue #466); the Phase 1 variance reads the Phase 1 fpc through it
# (issue #484).
#' @noRd
.fpc_is_fraction <- function(fpc, rows) {
  all(fpc[rows] <= 1)
}


# Phase 2 stratum and first-stage sampling-unit keys for every row. The unit
# key carries the stratum, so a unit is counted within its own stratum.
#' @noRd
.phase2_units <- function(design) {
  vars <- design@variables$phase2
  data <- design@data
  n <- nrow(data)

  strata <- if (!is.null(vars$strata)) {
    as.character(data[[vars$strata]])
  } else {
    rep("1", n)
  }
  ids <- if (!is.null(vars$ids)) {
    as.character(data[[vars$ids[[1L]]]])
  } else {
    as.character(seq_len(n))
  }

  list(strata = strata, psu = paste(strata, ids, sep = "\r"))
}


# Number of distinct units per stratum among the rows `keep` selects, returned
# for every row (0 for a stratum with no selected row).
#' @noRd
.count_units <- function(psu, strata, keep) {
  counts <- tapply(psu[keep], strata[keep], function(p) length(unique(p)))
  out <- as.numeric(counts[strata])
  out[is.na(out)] <- 0
  out
}


# ===========================================================================
# Section 5: Variance-covariance pair estimation for survey_twophase
# (used by get_corr())
# ===========================================================================

# Compute variance-covariance pair estimates and the 3x3 meta-vcov of
# (Var(X), Cov(X,Y), Var(Y)) for two-phase designs.
#
# Constructs full-length influence vectors for each of the three estimands
# (Var(X), Cov(X,Y), Var(Y)) using calibrated Phase 2 weights, then
# computes the 3x3 meta-vcov using the polarization identity:
#   Cov(T_a, T_b) = (Var(T_a + T_b) - Var(T_a) - Var(T_b)) / 2
# This allows reuse of the scalar .twophasevar() for all variance methods
# (simple, approx, full) without modification.
#
# @param design  A survey_twophase object.
# @param x_col  Character. Name of the first numeric variable.
# @param y_col  Character. Name of the second numeric variable.
# @param domain Numeric 0/1 vector (full length). Domain membership mask.
# @param na.rm  Logical. If TRUE, exclude rows where x or y is NA.
# @return Named list: $a, $b, $c, $sigma (3x3), $n, $n_weighted
#' @noRd
.vcov_pair_twophase <- function(
  design,
  x_col,
  y_col,
  domain,
  # nolint next: object_name_linter.
  na.rm = TRUE,
  call = rlang::caller_env()
) {
  data <- design@data
  ph1_vars <- design@variables$phase1
  subset <- data[[design@variables$subset]] # logical, full length
  n_total <- nrow(data)

  # Calibrated weights (Phase 1 weight / conditional Phase 2 inclusion prob)
  w_full <- data[[ph1_vars$weights]]
  pi2_full <- .compute_phase2_probs(design, subset)
  cal_wt <- w_full / pi2_full

  x_all_full <- data[[x_col]]
  y_all_full <- data[[y_col]]

  # Restrict domain to Phase 2 rows
  dom_ph2 <- domain[subset]
  cal_ph2 <- cal_wt[subset]
  x_ph2 <- x_all_full[subset]
  y_ph2 <- y_all_full[subset]

  # Rows with an NA in x or y leave the design as in survey's na.rm = TRUE
  # (issue #485)
  dropped <- if (na.rm) is.na(x_all_full) | is.na(y_all_full)

  # Pair mask over Phase 2 rows
  if (na.rm) {
    pair_ph2 <- dom_ph2 * as.numeric(!is.na(x_ph2) & !is.na(y_ph2))
  } else {
    pair_ph2 <- dom_ph2
  }

  n_d <- as.integer(sum(pair_ph2))
  W_d <- sum(cal_ph2 * pair_ph2)

  if (n_d < 2L || W_d <= 0) {
    sigma <- matrix(NA_real_, 3L, 3L)
    return(list(
      a = NA_real_,
      b = NA_real_,
      c = NA_real_,
      sigma = sigma,
      n = n_d,
      n_weighted = W_d
    ))
  }

  x_safe <- ifelse(pair_ph2 > 0, x_ph2, 0)
  y_safe <- ifelse(pair_ph2 > 0, y_ph2, 0)
  xbar <- sum(cal_ph2 * pair_ph2 * x_safe) / W_d
  ybar <- sum(cal_ph2 * pair_ph2 * y_safe) / W_d

  cx <- pair_ph2 * (x_safe - xbar)
  cy <- pair_ph2 * (y_safe - ybar)

  a <- sum(cal_ph2 * cx^2) / W_d
  b <- sum(cal_ph2 * cx * cy) / W_d
  c_val <- sum(cal_ph2 * cy^2) / W_d

  # Full-length influence vectors (0 for Phase 1-only rows)
  ph2_idx <- which(subset)
  infl_a <- numeric(n_total)
  infl_b <- numeric(n_total)
  infl_c <- numeric(n_total)
  infl_a[ph2_idx] <- cal_ph2 * pair_ph2 * (cx^2 - a) / W_d
  infl_b[ph2_idx] <- cal_ph2 * pair_ph2 * (cx * cy - b) / W_d
  infl_c[ph2_idx] <- cal_ph2 * pair_ph2 * (cy^2 - c_val) / W_d

  lonely.psu <- getOption("survey.lonely.psu", "remove")

  # Diagonal variances
  var_a <- .twophasevar(infl_a, design, lonely.psu, dropped, call = call)
  var_b <- .twophasevar(infl_b, design, lonely.psu, dropped, call = call)
  var_c <- .twophasevar(infl_c, design, lonely.psu, dropped, call = call)

  # Off-diagonal covariances via polarization identity:
  # Cov(T_a, T_b) = (Var(T_a + T_b) - Var(T_a) - Var(T_b)) / 2
  var_ab <- .twophasevar(
    infl_a + infl_b,
    design,
    lonely.psu,
    dropped,
    call = call
  )
  var_ac <- .twophasevar(
    infl_a + infl_c,
    design,
    lonely.psu,
    dropped,
    call = call
  )
  var_bc <- .twophasevar(
    infl_b + infl_c,
    design,
    lonely.psu,
    dropped,
    call = call
  )

  cov_ab <- (var_ab - var_a - var_b) / 2
  cov_ac <- (var_ac - var_a - var_c) / 2
  cov_bc <- (var_bc - var_b - var_c) / 2

  sigma <- matrix(
    c(var_a, cov_ab, cov_ac, cov_ab, var_b, cov_bc, cov_ac, cov_bc, var_c),
    nrow = 3L,
    ncol = 3L
  )

  list(a = a, b = b, c = c_val, sigma = sigma, n = n_d, n_weighted = W_d)
}
