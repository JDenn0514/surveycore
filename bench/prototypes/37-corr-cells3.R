# Round-2 third pass: the third idea for the group cells of get_corr():
# cells from the factor codes, no hash (pr_build_group_cells_codes() in
# round2-corr.R). Identity of the output against .build_group_cells(), the
# step alone, and whole calls on the per-pair route and the engine route.
#   bash .claude/scripts/r-job-lock.sh Rscript bench/prototypes/37-corr-cells3.R
# Writes bench/results/round2-corr-cells3.csv.
source("bench/setup.R")
source("bench/prototypes/round2-setup.R")
source("bench/prototypes/round2-engine.R")
source("bench/prototypes/round2-quantiles.R")
source("bench/prototypes/round2-patches.R")
source("bench/prototypes/round2-pattern.R")
source("bench/prototypes/round2-glm2.R")
source("bench/prototypes/round2-corr.R")

# Identity: the same list as the package, for 1 and 2 group columns, with
# and without NA group values.
dm <- sc_ns$.apply_domain(d_tay)
df_na <- d_tay@data
df_na$g1[seq(1L, nrow(df_na), by = 97L)] <- NA
for (gv in list("g1", c("g1", "g2"))) {
  for (df in list(d_tay@data, df_na)) {
    a <- sc_ns$.build_group_cells(df, gv, dm, TRUE)
    b <- pr_build_group_cells_codes(df, gv, dm, TRUE)
    stopifnot(identical(a, b))
    a <- sc_ns$.build_group_cells(df, gv, dm, FALSE)
    b <- pr_build_group_cells_codes(df, gv, dm, FALSE)
    stopifnot(identical(a, b))
  }
}
cat("group cells: identical to the package in 8 cases\n")

steps <- mark25(
  cells_package_g4 = sc_ns$.build_group_cells(d_tay@data, "g1", dm, TRUE),
  cells_vectors_g4 = pr_build_group_cells(d_tay@data, "g1", dm, TRUE),
  cells_codes_g4 = pr_build_group_cells_codes(d_tay@data, "g1", dm, TRUE),
  cells_package_g24 = sc_ns$.build_group_cells(d_tay@data, c("g1", "g2"), dm,
    TRUE),
  cells_vectors_g24 = pr_build_group_cells(d_tay@data, c("g1", "g2"), dm,
    TRUE),
  cells_codes_g24 = pr_build_group_cells_codes(d_tay@data, c("g1", "g2"),
    dm, TRUE)
)
steps$case <- "group_cells_step"
steps$idea <- steps$label
steps$max_rel_diff <- 0
print(steps[, 1:3], digits = 4, row.names = FALSE)

cases <- list(
  corr_tay_g4 = quote(get_corr(d_tay, c(y1, y2, y3), group = g1)),
  corr_rep_g4 = quote(get_corr(d_rep, c(y1, y2, y3), group = g1))
)
ref <- lapply(cases, eval)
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
base <- list(
  .degf = pr_degf,
  .vcov_pair_taylor = pr_vcov_pair_taylor,
  .vcov_pair_replicate = pr_vcov_pair_replicate
)
res <- steps
for (nm in names(cases)) {
  b <- mark25(package = eval(cases[[nm]]))
  b$case <- nm
  b$idea <- "package"
  b$max_rel_diff <- 0
  print(b, digits = 4, row.names = FALSE)
  res <- rbind(res, b)
}
routes <- list(
  "plain:per-pair+vectors" = list(get_corr = pr_make_get_corr(TRUE, FALSE)),
  "plain:per-pair+codes" = list(get_corr = pr_make_get_corr("codes", FALSE))
)
for (rt in names(routes)) {
  undo <- patch_ns(c(base, routes[[rt]]))
  for (nm in names(cases)) res <- rbind(res, time_case(nm, rt))
  undo()
}
# The engine route with C sums (Taylor) and the pattern (replicate).
pat <- pr_build_pattern(d_rep)
c_routes <- list(
  "c:engine+vectors" = list(get_corr = pr_make_get_corr(TRUE, TRUE)),
  "c:engine+codes" = list(get_corr = pr_make_get_corr("codes", TRUE))
)
for (rt in names(c_routes)) {
  undo <- patch_ns(c(base, list(.validate_repweights_finite =
    fast_validate_repweights_finite), c_routes[[rt]]))
  options(round2.psu_method = "c", round2.no_fallback = TRUE)
  res <- rbind(res, time_case("corr_tay_g4", paste0("taylor-", rt)))
  options(round2.pattern = pat, round2.rep_method = "pattern",
    round2.rank_method = "pattern")
  res <- rbind(res, time_case("corr_rep_g4", paste0("pattern-", rt)))
  options(round2.pattern = NULL, round2.rep_method = NULL,
    round2.rank_method = NULL, round2.psu_method = NULL,
    round2.no_fallback = NULL)
  undo()
}
save_results(res, "round2-corr-cells3.csv")
