# Oracle fixtures for issue #437: the n/(n-1) factor of a survey_nonprob
# domain comes from the full sample, as in survey on a subset() design.

# A 100-row frame with a two-level factor `cat` (y1 split at its median), a
# three-level factor `g3`, and a grouping column `grp` with groups of 5, 40
# and 55 rows.
make_nonprob_domain_frame <- function(seed = 706L) {
  df <- make_survey_data(n = 100L, n_psu = 10L, n_strata = 2L, seed = seed)
  df$cat <- factor(ifelse(df$y1 > stats::median(df$y1), "hi", "lo"))
  df$g3 <- factor(rep(c("a", "b", "c"), length.out = 100L))
  df$grp <- rep(c("s", "m", "l"), times = c(5L, 40L, 55L))
  df
}

# The oracle pair for a domain of the first k rows: a survey_nonprob design
# with the domain column set, and survey's subset() of the same frame. A
# design rebuilt from the k rows alone would reproduce the defect.
make_nonprob_domain_pair <- function(df, k) {
  df$dom <- seq_len(nrow(df)) <= k
  sc <- as_survey_nonprob(df, weights = wt)
  sc@data[[surveycore::SURVEYCORE_DOMAIN_COL]] <- df$dom
  sv <- survey::svydesign(ids = ~1, weights = ~wt, data = df)
  list(sc = sc, sv = subset(sv, dom))
}
