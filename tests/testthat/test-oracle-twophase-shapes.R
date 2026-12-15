# Two-phase oracle tests against survey::twophase(): every shape of the
# two-phase shape sweep that matches survey.
#
# plans/survey-parity/twophase-sweep.md lists the shapes and the cells that
# differ. Shapes left out here, with the cause:
#   - method = "full" on a two-stage phase 1: survey::twophase2() stops
#   - method = "full" with a phase 1 fpc on a stratified phase 1: survey reads
#     the stratum PSU count from the wrong rows
#   - approx with a phase 1 fpc as fractions, at either stage, where phase 2
#     leaves out units of that stage: survey reads the fraction against the
#     phase 2 count (#484)
#   - strata2 that cuts across phase 1 PSUs under approx (#341); on a
#     two-stage phase 1 the same holds for strata2 that cuts across SSUs,
#     and on a phase 1 of three or more stages for every shape
# Fixtures: helper-oracle-twophase.R.

skip_on_cran()

# ---------------------------------------------------------------------------
# Designs, built once per file
# ---------------------------------------------------------------------------

tpo_frames <- local({
  base <- tpo_base_frame()
  lapply(
    c(base = "base", L1 = "L1", L2 = "L2", L3 = "L3"),
    tpo_frame,
    base = base
  )
})

tpo_grid <- function(...) {
  g <- expand.grid(..., stringsAsFactors = FALSE)
  do.call(
    rbind,
    lapply(seq_len(nrow(g)), function(i) {
      do.call(tpo_shape, as.list(g[i, , drop = FALSE]))
    })
  )
}

# ---------------------------------------------------------------------------
# Phase 1 shapes
# ---------------------------------------------------------------------------

test_that("approx matches survey on one-stage phase 1, fpc none or sizes", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = c("srs", "strat", "clus1", "sclus1"),
    fpc = c("none", "size"),
    p2 = c("rS2", "c1S")
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("approx matches survey with phase 1 fpc fractions, all PSUs kept", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(p1 = c("clus1", "sclus1"), fpc = "frac", p2 = "rS2")
  expect_tpo_shapes(shapes, tpo_frames)
})

# A two-stage phase 1 under approx and simple: the phase 2 fraction counts
# SSUs (#526), and a phase 1 fpc adds the stage 2 term, on one stage (#513)
# or two (#512).
test_that("approx matches survey on a two-stage phase 1, every fpc form", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(
      p1 = c("clus2", "sclus2"),
      fpc = c("none", "size", "s12size"),
      p2 = c("r0", "rS1", "rS2", "c2", "c2S", "c1S")
    ),
    tpo_grid(p1 = c("clus2", "sclus2"), fpc = "frac", p2 = "rS2"),
    tpo_grid(
      p1 = c("clus2", "sclus2"),
      fpc = c("none", "s12size"),
      p2 = c("rS2", "c2S"),
      method = "simple"
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

# Phase 2 leaves some PSUs with one SSU, so the stage 2 term meets lonely
# units. Under "average" both sides give NaN: survey scales a PSU's stage 2
# sum by 1 / 0 when its only stratum is lonely.
test_that("stage 2 lonely SSUs match survey under each lonely.psu", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = c("clus2", "sclus2"),
    fpc = c("size", "s12size"),
    p2 = c("c2", "rS2"),
    lonely = c("remove", "adjust", "average", "certainty")
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("approx matches survey with phase 1 probs in place of weights", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = c("sclus1", "srs"),
    fpc = "size",
    p2 = c("rS2", "c1S"),
    wtype = "probs"
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("two-phase matches survey with nest = TRUE PSU labels", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(
      p1 = "sclus1",
      fpc = c("none", "size"),
      p2 = c("rS2", "c1S"),
      nest = TRUE
    ),
    tpo_grid(
      p1 = "sclus1",
      p2 = c("rS2", "c1S"),
      method = "full",
      nest = TRUE
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

# ---------------------------------------------------------------------------
# Phase 2 shapes
# ---------------------------------------------------------------------------

test_that("approx matches survey on every phase 2 shape and fpc2 form", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = "sclus1",
    p2 = c("r0", "rS1", "rS2", "c2", "c2S", "c1S"),
    fpc2 = c("none", "size", "frac", "probs2")
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("approx matches survey on phase 2 shapes over SRS and fpc phase 1", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(
      p1 = "srs",
      p2 = c("r0", "rS1", "rS2", "rX", "c2", "c2S", "c1S"),
      fpc2 = c("none", "probs2")
    ),
    tpo_grid(
      p1 = "sclus1",
      fpc = "size",
      p2 = c("r0", "rS1", "c2", "c2S", "c1S"),
      fpc2 = c("none", "probs2")
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("simple two-phase matches survey, which runs it as approx", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(p1 = "srs", p2 = c("rS2", "c2S", "c1S"), method = "simple"),
    tpo_grid(
      p1 = "sclus1",
      fpc = "size",
      p2 = c("rS2", "c1S"),
      method = "simple"
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

# ---------------------------------------------------------------------------
# Full method
# ---------------------------------------------------------------------------

test_that("full matches survey::twophase2() on one-stage phase 1 shapes", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(
      p1 = c("srs", "clus1"),
      fpc = c("none", "size", "frac"),
      p2 = c("rS2", "c1S"),
      method = "full"
    ),
    tpo_grid(
      p1 = c("strat", "sclus1"),
      p2 = c("rS2", "c1S"),
      method = "full"
    ),
    tpo_grid(
      p1 = "srs",
      fpc = "size",
      p2 = c("rS2", "c1S"),
      method = "full",
      wtype = "probs"
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("full matches survey::twophase2() on every phase 2 shape and fpc2", {
  skip_if_not_installed("survey")
  shapes <- rbind(
    tpo_grid(
      p1 = "sclus1",
      p2 = c("rS1", "rS2", "rX", "c2", "c2S", "c1S"),
      fpc2 = c("none", "size", "frac", "probs2"),
      method = "full"
    ),
    tpo_grid(
      p1 = c("srs", "sclus1"),
      p2 = "r0",
      fpc2 = "probs2",
      method = "full"
    ),
    # A bare phase 2: no ids2, strata2 or probs2 (#527)
    tpo_grid(
      p1 = c("srs", "sclus1"),
      p2 = "r0",
      fpc2 = c("none", "size", "frac"),
      method = "full"
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

# ---------------------------------------------------------------------------
# Lonely PSUs
# ---------------------------------------------------------------------------

test_that("one-PSU phase 1 stratum matches survey under each lonely.psu", {
  skip_if_not_installed("survey")
  opts <- c("remove", "adjust", "average", "certainty")
  shapes <- rbind(
    tpo_grid(
      p1 = "sclus1",
      fpc = c("none", "size"),
      p2 = c("rS2", "c1S"),
      frame = "L1",
      lonely = opts
    ),
    tpo_grid(
      p1 = "sclus1",
      p2 = c("rS2", "c1S"),
      method = "full",
      frame = "L1",
      lonely = opts
    )
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("lone phase 2 PSU in a stratum matches survey, each lonely.psu", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = "sclus1",
    p2 = c("c1S", "c1S1"),
    method = c("approx", "full"),
    frame = "L2",
    lonely = c("remove", "adjust", "average", "certainty")
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

test_that("one-row phase 2 stratum matches survey under each lonely.psu", {
  skip_if_not_installed("survey")
  shapes <- tpo_grid(
    p1 = "sclus1",
    p2 = "rS3",
    method = c("approx", "full"),
    frame = "L3",
    lonely = c("remove", "adjust", "average", "certainty")
  )
  expect_tpo_shapes(shapes, tpo_frames)
})

# ---------------------------------------------------------------------------
# Domains and groups
# ---------------------------------------------------------------------------

# The domain and group shapes: approx and full, rows and PSUs in phase 2,
# a two-stage phase 1, and the three lonely frames.
tpo_subset_shapes <- rbind(
  tpo_grid(
    p1 = c("srs", "sclus1"),
    fpc = c("none", "size"),
    p2 = c("rS2", "c2S", "c1S")
  ),
  tpo_grid(p1 = c("srs", "sclus1"), p2 = c("rS2", "c1S"), method = "full"),
  tpo_grid(
    p1 = c("clus2", "sclus2"),
    fpc = c("none", "s12size"),
    p2 = c("rS2", "c2S")
  ),
  tpo_grid(
    p1 = "sclus1",
    p2 = "c1S1",
    frame = "L2",
    lonely = c("adjust", "average")
  ),
  tpo_grid(
    p1 = "sclus1",
    p2 = "rS3",
    frame = "L3",
    lonely = c("adjust", "average")
  )
)

test_that("domain cells match survey's whole-design total of y * domain", {
  skip_if_not_installed("survey")
  skip_if_not_installed("surveytidy")
  for (i in seq_len(nrow(tpo_subset_shapes))) {
    sh <- tpo_subset_shapes[i, , drop = FALSE]
    withr::local_options(survey.lonely.psu = sh$lonely)
    pair <- tpo_build(sh, tpo_frames)
    for (fun in c("means", "totals")) {
      expect_tpo_cell(
        tpo_sc_cells(pair$sc, fun, domain = TRUE),
        tpo_sv_cells(pair$sv, fun, domain = "dom"),
        paste(tpo_label(sh), fun, "domain")
      )
    }
  }
})

test_that("group cells match survey's whole-design total of y * group", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_subset_shapes))) {
    sh <- tpo_subset_shapes[i, , drop = FALSE]
    withr::local_options(survey.lonely.psu = sh$lonely)
    pair <- tpo_build(sh, tpo_frames)
    for (fun in c("means", "totals")) {
      expect_tpo_cell(
        tpo_sc_cells(pair$sc, fun, group = TRUE),
        tpo_sv_cells(pair$sv, fun, group = "g1"),
        paste(tpo_label(sh), fun, "group")
      )
    }
  }
})

test_that("full domain cells match svymean() and svytotal() on subset()", {
  skip_if_not_installed("survey")
  skip_if_not_installed("surveytidy")
  shapes <- tpo_grid(
    p1 = c("srs", "sclus1"),
    p2 = c("rS2", "c1S"),
    method = "full"
  )
  for (i in seq_len(nrow(shapes))) {
    sh <- shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    sv_dom <- subset(pair$sv, dom)
    for (fun in c("means", "totals")) {
      expect_tpo_cell(
        tpo_sc_cells(pair$sc, fun, domain = TRUE),
        tpo_sv_cells(sv_dom, fun),
        paste(tpo_label(sh), fun, "domain")
      )
    }
  }
})

# ---------------------------------------------------------------------------
# Other analysis functions
# ---------------------------------------------------------------------------

# Three shapes: approx with rows in phase 2, approx with SSUs in phase 2, and
# full with PSUs in phase 2.
tpo_fn_shapes <- rbind(
  tpo_shape("sclus1", fpc = "size", p2 = "rS2"),
  tpo_shape("srs", p2 = "c2S"),
  tpo_shape("sclus1", p2 = "c1S", method = "full")
)

# Estimate, SE and the two bounds of one survey statistic, in the shape of
# expect_tpo_cell().
tpo_stat_cells <- function(r, key = names(stats::coef(r))) {
  ci <- stats::confint(r)
  data.frame(
    key = key,
    est = as.numeric(stats::coef(r)),
    se = as.numeric(survey::SE(r)),
    ci_low = as.numeric(ci[, 1L]),
    ci_high = as.numeric(ci[, 2L])
  )
}

test_that("get_freqs() on two-phase designs matches svymean() of the factor", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_fn_shapes))) {
    sh <- tpo_fn_shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    res <- get_freqs(pair$sc, f, variance = c("se", "ci"), min_cell_n = 0L)
    sc_cells <- data.frame(
      key = paste0("f", res$f),
      est = as.numeric(res$pct),
      se = as.numeric(res$se),
      ci_low = as.numeric(res$ci_low),
      ci_high = as.numeric(res$ci_high)
    )
    expect_tpo_cell(
      sc_cells,
      tpo_stat_cells(survey::svymean(~f, pair$sv)),
      tpo_label(sh)
    )
  }
})

test_that("get_ratios() on two-phase designs matches svyratio()", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_fn_shapes))) {
    sh <- tpo_fn_shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    res <- get_ratios(pair$sc, y1, y4, variance = c("se", "ci"))
    sc_cells <- data.frame(
      key = "all",
      est = as.numeric(res$ratio),
      se = as.numeric(res$se),
      ci_low = as.numeric(res$ci_low),
      ci_high = as.numeric(res$ci_high)
    )
    expect_tpo_cell(
      sc_cells,
      tpo_stat_cells(survey::svyratio(~y1, ~y4, pair$sv), key = "all"),
      tpo_label(sh)
    )
  }
})

test_that("get_quantiles() on two-phase designs matches svyquantile()", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_fn_shapes))) {
    sh <- tpo_fn_shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    res <- get_quantiles(
      pair$sc,
      y1,
      probs = c(0.25, 0.5, 0.75),
      variance = c("se", "ci")
    )
    sc_cells <- data.frame(
      key = c("y1.0.25", "y1.0.5", "y1.0.75"),
      est = as.numeric(res$estimate),
      se = as.numeric(res$se),
      ci_low = as.numeric(res$ci_low),
      ci_high = as.numeric(res$ci_high)
    )
    r <- survey::svyquantile(
      ~y1,
      pair$sv,
      quantiles = c(0.25, 0.5, 0.75),
      ci = TRUE,
      se = TRUE
    )
    expect_tpo_cell(sc_cells, tpo_stat_cells(r), tpo_label(sh))
  }
})

test_that("get_variance() on two-phase designs matches svyvar()", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_fn_shapes))) {
    sh <- tpo_fn_shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    res <- get_variance(pair$sc, y1, variance = c("se", "ci"))
    sc_cells <- data.frame(
      key = "all",
      est = as.numeric(res$variance),
      se = as.numeric(res$se),
      ci_low = as.numeric(res$ci_low),
      ci_high = as.numeric(res$ci_high)
    )
    # svyvar() has no confint() method; its interval is est -+ z * SE
    r <- survey::svyvar(~y1, pair$sv)
    est <- as.numeric(stats::coef(r))
    se <- as.numeric(survey::SE(r))
    z <- stats::qnorm(0.975)
    sv_cells <- data.frame(
      key = "all",
      est = est,
      se = se,
      ci_low = est - z * se,
      ci_high = est + z * se
    )
    expect_tpo_cell(sc_cells, sv_cells, tpo_label(sh))
  }
})

test_that("survey_glm() on two-phase matches svyglm() coefficients and SEs", {
  skip_if_not_installed("survey")
  for (i in seq_len(nrow(tpo_fn_shapes))) {
    sh <- tpo_fn_shapes[i, , drop = FALSE]
    pair <- tpo_build(sh, tpo_frames)
    fit <- survey_glm(pair$sc, y1 ~ g1 + y2)
    ref <- survey::svyglm(y1 ~ g1 + y2, pair$sv)
    expect_equal(
      stats::coef(fit),
      stats::coef(ref),
      tolerance = 1e-10,
      label = paste(tpo_label(sh), "coefficients")
    )
    expect_equal(
      unname(sqrt(diag(stats::vcov(fit)))),
      unname(survey::SE(ref)),
      tolerance = 1e-8,
      label = paste(tpo_label(sh), "SE")
    )
  }
})
