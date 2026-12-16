# Shared setup for the speed-profile benchmarks (plans/speed-profile.md).
#
# Run every script through the job lock, from the repository root:
#   bash .claude/scripts/r-job-lock.sh Rscript bench/<script>.R
#
# The scripts load surveycore from SURVEYCORE_BENCH_LIB when it is set (an
# installed, byte-compiled copy of the branch), otherwise from the library.
# Install the branch with:
#   R CMD INSTALL --no-docs --library=<dir> .

bench_lib <- Sys.getenv("SURVEYCORE_BENCH_LIB")
if (nzchar(bench_lib)) {
  .libPaths(c(bench_lib, .libPaths()))
}
suppressPackageStartupMessages({
  library(surveycore)
  library(survey)
})
options(survey.lonely.psu = "adjust")
cat(
  "surveycore",
  format(packageVersion("surveycore")),
  "from",
  dirname(find.package("surveycore")),
  "\n"
)
cat("survey", format(packageVersion("survey")), "\n")

# --- Real data -------------------------------------------------------------

gss <- as.data.frame(gss_2024)
gss$sex_f <- factor(gss$sex)
gss$race_f <- factor(gss$race)
gss$partyid_f <- factor(gss$partyid)

nh <- as.data.frame(nhanes_2017)
nh$gender_f <- factor(nh$riagendr)
nh$race_f <- factor(nh$ridreth3)
nh$educ_f <- factor(nh$dmdeduc2)

# --- Synthetic data ----------------------------------------------------------

# n rows in n_strata strata, psu_per_stratum PSUs in each stratum, n_rep
# bootstrap-style replicate weights when n_rep > 0.
make_big <- function(
  n,
  n_strata = 300L,
  psu_per_stratum = 10L,
  n_rep = 0L,
  seed = 1L
) {
  set.seed(seed)
  strata <- sample.int(n_strata, n, replace = TRUE)
  psu <- strata * 100L + sample.int(psu_per_stratum, n, replace = TRUE)
  wt <- rlnorm(n, 3, 0.5)
  df <- data.frame(
    strata = strata,
    psu = psu,
    wt = wt,
    y1 = rnorm(n, 50, 10),
    y2 = rnorm(n, 20, 5),
    y3 = rpois(n, 4),
    g1 = factor(sample(letters[1:4], n, replace = TRUE)),
    g2 = factor(sample(LETTERS[1:6], n, replace = TRUE)),
    cat5 = factor(sample(1:5, n, replace = TRUE))
  )
  df$y1[sample.int(n, n %/% 50)] <- NA
  if (n_rep > 0L) {
    # Multiplier draws by PSU, so replicates keep the cluster structure.
    upsu <- unique(psu)
    idx <- match(psu, upsu)
    for (r in seq_len(n_rep)) {
      mult <- rexp(length(upsu))
      df[[paste0("rep_", r)]] <- wt * mult[idx]
    }
  }
  df
}

# --- Design builders ---------------------------------------------------------

sc_taylor_gss <- function() {
  as_survey(gss, ids = vpsu, weights = wtssps, strata = vstrat, nest = TRUE)
}
sv_taylor_gss <- function() {
  svydesign(
    ids = ~vpsu,
    weights = ~wtssps,
    strata = ~vstrat,
    nest = TRUE,
    data = gss
  )
}
sc_taylor_nh <- function() {
  as_survey(
    nh,
    ids = sdmvpsu,
    weights = wtint2yr,
    strata = sdmvstra,
    nest = TRUE
  )
}
sv_taylor_nh <- function() {
  svydesign(
    ids = ~sdmvpsu,
    weights = ~wtint2yr,
    strata = ~sdmvstra,
    nest = TRUE,
    data = nh
  )
}

# Adds n_rep bootstrap replicate weights built by survey, so both packages read
# the same columns.
add_repweights <- function(sv_design, data, n_rep = 80L, seed = 2L) {
  set.seed(seed)
  rd <- as.svrepdesign(sv_design, type = "bootstrap", replicates = n_rep)
  rw <- weights(rd, "analysis")
  colnames(rw) <- paste0("rep_", seq_len(n_rep))
  cbind(data, rw)
}

sc_rep <- function(data, wt) {
  as_survey_replicate(
    data,
    weights = {{ wt }},
    repweights = starts_with("rep_"),
    type = "bootstrap",
    mse = TRUE
  )
}
sv_rep <- function(data, wt) {
  svrepdesign(
    data = data,
    weights = as.formula(paste0("~", wt)),
    repweights = "rep_",
    type = "bootstrap",
    combined.weights = TRUE,
    mse = TRUE
  )
}

sc_taylor_big <- function(df) {
  as_survey(df, ids = psu, weights = wt, strata = strata, nest = TRUE)
}
sv_taylor_big <- function(df) {
  svydesign(ids = ~psu, weights = ~wt, strata = ~strata, nest = TRUE, data = df)
}

# --- Timing helpers ----------------------------------------------------------

# One bench::mark() call of exactly `n_iter` runs; returns a one-row data
# frame. Every case runs the same number of times, so a slow case has as many
# runs behind its median as a fast one.
time_it <- function(label, expr, rows, n_iter = 25L) {
  expr <- substitute(expr)
  env <- parent.frame()
  gc(verbose = FALSE)
  b <- bench::mark(
    eval(expr, env),
    iterations = n_iter,
    check = FALSE,
    filter_gc = FALSE,
    memory = TRUE
  )
  data.frame(
    label = label,
    rows = rows,
    median_ms = as.numeric(b$median) * 1000,
    mem_mb = as.numeric(b$mem_alloc) / 2^20,
    n_itr = b$n_itr,
    stringsAsFactors = FALSE
  )
}

pair <- function(fn, label, rows, sc_expr, sv_expr, ...) {
  sc <- eval(
    substitute(time_it(paste(label, "[surveycore]"), sc_expr, rows, ...)),
    parent.frame()
  )
  sv <- eval(
    substitute(time_it(paste(label, "[survey]"), sv_expr, rows, ...)),
    parent.frame()
  )
  out <- data.frame(
    fn = fn,
    case = label,
    rows = rows,
    sc_ms = sc$median_ms,
    sv_ms = sv$median_ms,
    ratio = sc$median_ms / sv$median_ms,
    sc_mb = sc$mem_mb,
    sv_mb = sv$mem_mb
  )
  print(out, digits = 3, row.names = FALSE)
  flush.console()
  out
}

write_results <- function(res, file) {
  dir.create("bench/results", showWarnings = FALSE)
  utils::write.csv(res, file.path("bench/results", file), row.names = FALSE)
}
