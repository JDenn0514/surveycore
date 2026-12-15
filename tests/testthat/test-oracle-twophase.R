# Two-phase oracle tests against survey::twophase(): a few fast cells.
#
# The full set of shapes is in test-oracle-twophase-shapes.R, which skips on
# CRAN. plans/survey-parity/twophase-sweep.md lists every shape, the cells
# that differ from survey and why; a shape with a known surveycore defect
# has no test until the defect is fixed. Fixtures: helper-oracle-twophase.R.

# ---------------------------------------------------------------------------
# Designs, built once per file
# ---------------------------------------------------------------------------

tpo_fast_frames <- list(base = tpo_frame("base"), L2 = tpo_frame("L2"))

# ---------------------------------------------------------------------------
# Whole sample
# ---------------------------------------------------------------------------

test_that("approx two-phase on a stratified cluster phase 1 with fpc and nested strata2 matches survey", {
  skip_if_not_installed("survey")
  sh <- tpo_shape("sclus1", fpc = "size", p2 = "rS2")
  pair <- tpo_build(sh, tpo_fast_frames)
  test_invariants(pair$ph1)
  test_invariants(pair$sc)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun),
      tpo_sv_cells(pair$sv, fun),
      fun
    )
  }
})

test_that("approx two-phase with phase 2 clusters inside phase 1 rows (ids2 = ssu) matches survey", {
  skip_if_not_installed("survey")
  sh <- tpo_shape("srs", p2 = "c2S")
  pair <- tpo_build(sh, tpo_fast_frames)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun),
      tpo_sv_cells(pair$sv, fun),
      fun
    )
  }
})

test_that("full two-phase with phase 2 PSUs (ids2 = psu) matches survey::twophase2()", {
  skip_if_not_installed("survey")
  sh <- tpo_shape("sclus1", p2 = "c1S", method = "full")
  pair <- tpo_build(sh, tpo_fast_frames)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun),
      tpo_sv_cells(pair$sv, fun),
      fun
    )
  }
})

test_that("approx two-phase with one phase 2 PSU in a phase 1 stratum matches survey under lonely.psu = 'adjust'", {
  skip_if_not_installed("survey")
  withr::local_options(survey.lonely.psu = "adjust")
  sh <- tpo_shape(
    "sclus1",
    p2 = "c1S1",
    frame = "L2",
    lonely = "adjust"
  )
  pair <- tpo_build(sh, tpo_fast_frames)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun),
      tpo_sv_cells(pair$sv, fun),
      fun
    )
  }
})

# ---------------------------------------------------------------------------
# Domain and group
# ---------------------------------------------------------------------------

test_that("approx two-phase group cells match survey's whole-design total of y times the group indicator", {
  skip_if_not_installed("survey")
  sh <- tpo_shape("sclus1", fpc = "size", p2 = "rS2")
  pair <- tpo_build(sh, tpo_fast_frames)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun, group = TRUE),
      tpo_sv_cells(pair$sv, fun, group = "g1"),
      fun
    )
  }
})

test_that("approx two-phase domain cells match survey's whole-design total of y times the domain indicator", {
  skip_if_not_installed("survey")
  skip_if_not_installed("surveytidy")
  # srs with rows in phase 2: survey's subset() gives another SE for the
  # domain total, so the whole-design form is the reference
  sh <- tpo_shape("srs", p2 = "rS2")
  pair <- tpo_build(sh, tpo_fast_frames)
  for (fun in c("means", "totals")) {
    expect_tpo_cell(
      tpo_sc_cells(pair$sc, fun, domain = TRUE),
      tpo_sv_cells(pair$sv, fun, domain = "dom"),
      fun
    )
  }
})
