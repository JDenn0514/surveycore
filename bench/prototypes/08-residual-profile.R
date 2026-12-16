# Profiles what is left after the plain-R patch in 07-patched-end-to-end.R.
#   bash .claude/scripts/r-job-lock.sh \
#     Rscript bench/prototypes/08-residual-profile.R
src <- readLines("bench/prototypes/07-patched-end-to-end.R")
eval(parse(text = src[seq_len(grep("^# --- Cases", src) - 1L)]))
patch(TRUE)
d_nh <- sc_taylor_nh()
d_big <- sc_taylor_big(make_big(1e6))
prof <- function(label, expr, reps) {
  out <- file.path(tempdir(), "r.prof")
  Rprof(out, interval = 0.002)
  for (i in seq_len(reps)) {
    eval(expr)
  }
  Rprof(NULL)
  sp <- summaryRprof(out)$by.total
  drop <- c("\"eval\"", "\"FUN\"", "\"lapply\"", "\"vapply\"", "\"do.call\"")
  sp <- sp[!rownames(sp) %in% drop, 1:2]
  txt <- c(paste("case:", label), utils::capture.output(print(head(sp, 25))))
  writeLines(
    txt,
    file.path("bench/results", paste0("profile-patched-", label, ".txt"))
  )
  cat(txt, sep = "\n")
}
prof(
  "means_by_nhanes",
  quote(get_means(d_nh, bpxsy1, group = c(race_f, gender_f))),
  40
)
prof("means_1e6", quote(get_means(d_big, y1)), 4)
