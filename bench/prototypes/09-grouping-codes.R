# Times five ways to turn 1e6 numeric strata and PSU ids into dense integer
# codes, the step that dominates the Taylor variance after the plain-R fix.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/09-grouping-codes.R
source("bench/setup.R")
df <- make_big(1e6)
s <- as.numeric(df$strata)
p <- as.numeric(df$psu %% 100L) # PSU id that repeats across strata
b <- bench::mark(
  factor_interaction = as.integer(interaction(s, p, drop = TRUE)),
  match_unique = {
    cs <- match(s, unique(s))
    cp <- match(p, unique(p))
    k <- cs * (max(cp) + 1) + cp
    match(k, unique(k))
  },
  vctrs_group_id = vctrs::vec_group_id(data.frame(s = s, p = p)),
  collapse_GRP = collapse::GRP(list(s, p), sort = FALSE)$group.id,
  data_table_rleid = data.table::frank(
    data.table::data.table(s, p),
    s,
    p,
    ties.method = "dense"
  ),
  check = FALSE,
  min_iterations = 5L,
  max_iterations = 20L
)
out <- data.frame(
  method = as.character(b$expression),
  median_ms = as.numeric(b$median) * 1000,
  mem_mb = as.numeric(b$mem_alloc) / 2^20,
  rows = nrow(df)
)
print(out, digits = 3, row.names = FALSE)
write_results(out, "prototype-grouping-codes.csv")
