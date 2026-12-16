# Replicate-design hotspots: get_quantiles() and survey_glm().
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/05-replicate-prototype.R
#
# 1. Profiles get_quantiles() on a 1e5 x 80 replicate design.
# 2. Times the S7 validator cost of one property write on that design.
# 3. Times three ways to refit a gaussian GLM on 80 replicate weights:
#    stats::glm() per replicate (the package), stats::glm.fit() on a model
#    matrix built once, and one weighted least-squares solve per replicate.
source("bench/setup.R")
sc <- asNamespace("surveycore")

df <- make_big(1e5, n_rep = 80L)
d <- sc_rep(df, wt)

# --- 1. Profile -------------------------------------------------------------
out <- file.path(tempdir(), "q.prof")
Rprof(out, interval = 0.002)
for (i in 1:3) {
  get_quantiles(d, y2)
}
Rprof(NULL)
sp <- summaryRprof(out)$by.total
sp <- sp[!rownames(sp) %in% c("\"eval\"", "\"FUN\"", "\"lapply\""), ]
txt <- utils::capture.output(print(utils::head(sp[, 1:3], 30)))
writeLines(txt, "bench/results/profile-quantiles_rep.txt")
cat(txt, sep = "\n")

# --- 2. Validator cost of one @data write -----------------------------------
z <- as.numeric(df$y2 < 20)
b_write <- bench::mark(
  s7_write = {
    d2 <- d
    d2@data[["..tmp.."]] <- z
  },
  plain_list = {
    dat <- d@data
    dat[["..tmp.."]] <- z
  },
  check = FALSE,
  min_iterations = 5L,
  max_iterations = 30L
)
print(b_write[, c("expression", "median", "mem_alloc")])
b_rank <- bench::mark(
  degf = sc$.degf(d),
  as_matrix = as.matrix(df[, paste0("rep_", 1:80)]),
  check = FALSE,
  min_iterations = 3L,
  max_iterations = 10L
)
print(b_rank[, c("expression", "median", "mem_alloc")])

# --- 3. Replicate GLM refits ------------------------------------------------
fml <- y2 ~ y3 + g1 + g2
fit0 <- stats::glm(fml, data = df, weights = wt / mean(wt))
rep_mat <- as.matrix(df[, paste0("rep_", 1:80)])

refit_glm <- function() {
  t(vapply(
    seq_len(ncol(rep_mat)),
    function(r) {
      wr <- rep_mat[, r]
      # do.call() as in .glm_replicate_vcov(), so weights arrive as a value.
      stats::coef(suppressWarnings(do.call(
        stats::glm,
        list(
          formula = fml,
          data = df,
          weights = wr / sum(wr),
          start = stats::coef(fit0)
        )
      )))
    },
    numeric(length(stats::coef(fit0)))
  ))
}
x_mat <- stats::model.matrix(fit0)
yv <- df$y2
refit_glm_fit <- function() {
  t(vapply(
    seq_len(ncol(rep_mat)),
    function(r) {
      wr <- rep_mat[, r]
      stats::glm.fit(
        x_mat,
        yv,
        weights = wr / sum(wr),
        start = stats::coef(fit0),
        family = stats::gaussian()
      )$coefficients
    },
    numeric(ncol(x_mat))
  ))
}
# Gaussian identity link only: the IRLS converges in one step, so each
# replicate is one weighted least-squares solve.
refit_wls <- function() {
  t(vapply(
    seq_len(ncol(rep_mat)),
    function(r) {
      wr <- rep_mat[, r]
      xw <- x_mat * wr
      drop(solve(crossprod(xw, x_mat), crossprod(xw, yv)))
    },
    numeric(ncol(x_mat))
  ))
}
a <- refit_glm()
cat("max |glm.fit - glm|:", max(abs(refit_glm_fit() - a)), "\n")
cat("max |wls - glm|:", max(abs(refit_wls() - a)), "\n")
b_glm <- bench::mark(
  glm_per_rep = refit_glm(),
  glm_fit_per_rep = refit_glm_fit(),
  wls_per_rep = refit_wls(),
  check = FALSE,
  min_iterations = 2L,
  max_iterations = 5L
)
print(b_glm[, c("expression", "median", "mem_alloc")])

res <- rbind(
  data.frame(
    step = as.character(b_write$expression),
    median_ms = as.numeric(b_write$median) * 1000
  ),
  data.frame(
    step = as.character(b_rank$expression),
    median_ms = as.numeric(b_rank$median) * 1000
  ),
  data.frame(
    step = as.character(b_glm$expression),
    median_ms = as.numeric(b_glm$median) * 1000
  )
)
res$rows <- nrow(df)
write_results(res, "prototype-replicate.csv")
cat("Done.\n")
