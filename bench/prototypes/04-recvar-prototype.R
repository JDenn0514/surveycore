# Prototype of the top hotspot: the Taylor variance kernel and the cluster
# matrices it needs. Compares four versions on the same input and checks that
# each gives the same variance as the package code.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/04-recvar-prototype.R
#
# The prototypes cover one stage, nested PSUs, no FPC, and lonely.psu =
# "remove" or "adjust". The package kernel also handles FPCs, later stages,
# "average", "certainty" and "fail"; a real change must keep all of them.
source("bench/setup.R")
sc <- asNamespace("surveycore")

# --- Version A: the package code ---------------------------------------------
pkg_var <- function(d, infl) {
  mats <- sc$.build_cluster_matrices(d@data, d@variables)
  sc$.svy_recvar(
    infl,
    mats$clusters_mat,
    mats$strata_mat,
    mats$fpcs,
    lonely.psu = getOption("survey.lonely.psu", "remove")
  )
}

# --- Shared step: dense integer codes, without factor() ---------------------
# unique() and match() hash doubles directly; factor() formats every value
# with as.character() first, which is the cost the profile shows.
codes_of <- function(x) match(x, unique(x))

design_codes <- function(strata, psu) {
  s <- codes_of(strata)
  # Nested PSU: a PSU id is unique only within its stratum.
  p <- codes_of(s * (max(codes_of(psu)) + 1) + codes_of(psu))
  first <- !duplicated(p)
  sp <- integer(max(p))
  sp[p[first]] <- s[first]
  list(psu = p, strat_of_psu = sp)
}

psu_scale <- function(strat_of_psu) {
  nh <- tabulate(strat_of_psu)[strat_of_psu]
  ifelse(nh > 1, nh / (nh - 1), 1)
}

# --- Version B: plain R, vectorised (no loop over strata) ---------------------
plain_var <- function(x, strata, psu, lonely = "remove") {
  cd <- design_codes(strata, psu)
  tot <- rowsum(x, cd$psu, reorder = TRUE) # P x p, rows in code order
  sp <- cd$strat_of_psu
  nh <- tabulate(sp)
  mh <- rowsum(tot, sp, reorder = TRUE) / nh
  ctr <- mh[sp, , drop = FALSE]
  if (lonely == "adjust") {
    lone <- nh[sp] == 1L
    ctr[lone, ] <- matrix(
      colSums(tot) / nrow(tot),
      sum(lone),
      ncol(tot),
      byrow = TRUE
    )
  }
  crossprod((tot - ctr) * sqrt(psu_scale(sp)))
}

# --- Version C: collapse grouped sums ----------------------------------------
collapse_var <- function(x, strata, psu, lonely = "remove") {
  g_s <- collapse::GRP(strata, sort = FALSE)$group.id
  g_p <- collapse::GRP(list(g_s, psu), sort = FALSE)$group.id
  first <- !duplicated(g_p)
  sp <- integer(max(g_p))
  sp[g_p[first]] <- g_s[first]
  tot <- collapse::fsum(x, g_p, use.g.names = FALSE)
  nh <- tabulate(sp)
  mh <- collapse::fsum(tot, sp, use.g.names = FALSE) / nh
  ctr <- mh[sp, , drop = FALSE]
  if (lonely == "adjust") {
    lone <- nh[sp] == 1L
    ctr[lone, ] <- matrix(
      colSums(tot) / nrow(tot),
      sum(lone),
      ncol(tot),
      byrow = TRUE
    )
  }
  crossprod((tot - ctr) * sqrt(psu_scale(sp)))
}

# --- Version D: C++ kernel (Rcpp), same R code step -------------------------
Rcpp::sourceCpp("bench/prototypes/recvar_kernel.cpp")
cpp_var <- function(x, strata, psu, lonely = "remove") {
  cd <- design_codes(strata, psu)
  recvar_onestage_cpp(
    x,
    cd$psu,
    cd$strat_of_psu,
    psu_scale(cd$strat_of_psu),
    lonely == "adjust"
  )
}

# --- Run ---------------------------------------------------------------------
res <- list()
for (case in c("nhanes", "big1e5", "big1e6")) {
  if (case == "nhanes") {
    d <- sc_taylor_nh()
    strata <- nh$sdmvstra
    psu <- nh$sdmvpsu
    y <- nh$bpxsy1
    w <- nh$wtint2yr
  } else {
    n <- if (case == "big1e5") 1e5 else 1e6
    df <- make_big(n)
    d <- sc_taylor_big(df)
    strata <- df$strata
    psu <- df$psu
    y <- df$y1
    w <- df$wt
  }
  ok <- !is.na(y)
  ybar <- sum(w[ok] * y[ok]) / sum(w[ok])
  infl <- cbind(
    a = ifelse(ok, w * (y - ybar) / sum(w[ok]), 0),
    b = w * (w - mean(w)) / sum(w)
  )
  for (lonely in c("adjust", "remove")) {
    options(survey.lonely.psu = lonely)
    ref <- pkg_var(d, infl)
    dimnames(ref) <- NULL
    fns <- list(
      plain_r = function() plain_var(infl, strata, psu, lonely),
      collapse = function() collapse_var(infl, strata, psu, lonely),
      cpp = function() cpp_var(infl, strata, psu, lonely)
    )
    diffs <- vapply(
      fns,
      function(f) {
        v <- f()
        dimnames(v) <- NULL
        max(abs(v - ref) / abs(ref))
      },
      numeric(1L)
    )
    b <- bench::mark(
      package = pkg_var(d, infl),
      plain_r = fns$plain_r(),
      collapse = fns$collapse(),
      cpp = fns$cpp(),
      check = FALSE,
      min_iterations = 3L,
      max_iterations = 20L,
      min_time = 0.5,
      filter_gc = FALSE
    )
    out <- data.frame(
      case = case,
      rows = nrow(d@data),
      lonely = lonely,
      version = as.character(b$expression),
      median_ms = as.numeric(b$median) * 1000,
      mem_mb = as.numeric(b$mem_alloc) / 2^20,
      max_rel_diff = c(0, diffs)
    )
    out$speedup <- out$median_ms[1] / out$median_ms
    print(out, digits = 3, row.names = FALSE)
    res[[length(res) + 1L]] <- out
  }
}
res <- do.call(rbind, res)
write_results(res, "prototype-recvar.csv")
cat("Done.\n")
