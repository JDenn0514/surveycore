# Constructor refusal sweep (plans/survey-parity/constructor-refusals.md).
#
# For each input that survey checks at construction, this script builds the
# design in survey and in surveycore and records what each side does:
#
# - survey: refuse (an error), warn, or accept.
# - surveycore: refuse with a typed class (surveycore_error_*), refuse with
#   an untyped error, warn, or accept. When surveycore builds the design,
#   get_means() runs on it, to show whether the input fails later.
# - from_svydesign(): when survey builds the design, the conversion runs on
#   the survey object, to show whether the conversion keeps the input that
#   the direct constructor refuses.
#
# as_survey_nonprob() has no survey counterpart. Its rows compare against the
# matching as_survey() row.
#
# Run from the package root:
#   Rscript plans/survey-parity/scripts/sweep-refusals.R
#
# Output: plans/survey-parity/results/constructor-refusals.csv (not
# committed) and a markdown table on stdout.

suppressMessages(pkgload::load_all(".", quiet = TRUE, export_all = FALSE))
source("tests/testthat/helper-test-data.R")
suppressMessages(library(survey))

# ---------------------------------------------------------------------------
# Probe
# ---------------------------------------------------------------------------

# Runs a thunk, keeps its value, its error and every warning it raises.
.run <- function(thunk) {
  warns <- list()
  out <- withCallingHandlers(
    tryCatch(
      {
        # survey's as.fpc() prints the offending record before it stops.
        value <- NULL
        utils::capture.output(value <- thunk())
        list(value = value, error = NULL)
      },
      error = function(e) list(value = NULL, error = e)
    ),
    warning = function(w) {
      warns[[length(warns) + 1L]] <<- w
      invokeRestart("muffleWarning")
    },
    message = function(m) invokeRestart("muffleMessage")
  )
  out$warnings <- warns
  out
}

.sc_class <- function(cond) {
  cls <- grep("^surveycore_(error|warning)_", class(cond), value = TRUE)
  if (length(cls)) cls[[1L]] else NA_character_
}

.one_line <- function(x, n = 70L) {
  x <- gsub("[\r\n]+", " ", x)
  x <- gsub("✖|ℹ|✔|\033\\[[0-9;]*m", "", x)
  x <- gsub("\\s+", " ", trimws(x))
  if (nchar(x) > n) paste0(substr(x, 1L, n - 3L), "...") else x
}

# survey's outcome: refuse / warn / accept, and the first message.
.survey_outcome <- function(res) {
  if (!is.null(res$error)) {
    return(c("refuse", .one_line(conditionMessage(res$error))))
  }
  if (length(res$warnings)) {
    return(c("warn", .one_line(conditionMessage(res$warnings[[1L]]))))
  }
  c("accept", "")
}

# surveycore's outcome: typed / untyped / warn / accept, and the class or
# message.
.sc_outcome <- function(res) {
  if (!is.null(res$error)) {
    cls <- .sc_class(res$error)
    if (!is.na(cls)) {
      return(c("typed", cls))
    }
    # Name a class another package gave the error (tidyselect gives
    # vctrs_error_subscript_oob), so the reader sees it is not a bare error.
    other <- setdiff(
      class(res$error),
      c("simpleError", "rlang_error", "error", "condition")
    )
    msg <- .one_line(conditionMessage(res$error))
    if (length(other)) {
      msg <- paste0(other[[1L]], ": ", msg)
    }
    return(c("untyped", msg))
  }
  if (length(res$warnings)) {
    cls <- vapply(res$warnings, .sc_class, character(1))
    shown <- ifelse(
      is.na(cls),
      vapply(res$warnings, function(w) .one_line(conditionMessage(w)), ""),
      cls
    )
    return(c("warn", paste(unique(shown), collapse = "; ")))
  }
  c("accept", "")
}

# What get_means() does on a design surveycore built.
.analysis_outcome <- function(design) {
  if (is.null(design)) {
    return("")
  }
  res <- .run(function() get_means(design, y1, variance = "se"))
  if (!is.null(res$error)) {
    cls <- .sc_class(res$error)
    if (!is.na(cls)) {
      return(paste("error", cls))
    }
    return(paste("error:", .one_line(conditionMessage(res$error), 50L)))
  }
  se <- res$value$se
  if (any(!is.finite(se))) {
    return(paste("se", format(se[!is.finite(se)][[1L]])))
  }
  "ok"
}

.verdict <- function(sv, sc) {
  if (sv == "refuse") {
    return(switch(
      sc,
      typed = "agree",
      untyped = "GAP: untyped",
      "GAP: accepts"
    ))
  }
  if (sc == "typed") {
    return("surveycore stricter")
  }
  if (sc == "untyped") {
    return("surveycore stricter, untyped")
  }
  if (sv == "warn") {
    return(if (sc == "warn") "agree (warn)" else "survey warns only")
  }
  if (sc == "warn") "surveycore warns only" else "agree (accept)"
}

# ---------------------------------------------------------------------------
# Frames
# ---------------------------------------------------------------------------

# 120 rows, 24 PSUs in 4 strata, 24 JK1-style replicate columns.
base <- make_survey_data(
  n = 120L,
  n_psu = 24L,
  n_strata = 4L,
  design = "replicate",
  type = "jk1",
  seed = 7L
)
base$p <- 1 / base$wt
R <- 24L
REP_COLS <- paste0("repwt_", seq_len(R))
# PSU ids that repeat across strata: not nested without nest = TRUE.
base$psu_rep <- stats::ave(
  seq_len(nrow(base)),
  base$strata,
  FUN = function(i) match(base$psu[i], unique(base$psu[i]))
)

set_cell <- function(d, col, value, rows = 1L) {
  d[[col]][rows] <- value
  d
}

# Two-phase frame: phase 1 is the whole frame, phase 2 the subset rows.
tp <- make_survey_data(
  n = 200L,
  n_psu = 24L,
  n_strata = 4L,
  design = "twophase",
  seed = 7L
)
tp$p2 <- stats::ave(as.numeric(tp$subset), tp$strata, FUN = mean)
tp$n_stratum <- as.numeric(stats::ave(tp$y1, tp$strata, FUN = base::length))
R2 <- which(tp$subset)[[1L]]
R1 <- which(!tp$subset)[[1L]]

# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

# Taylor: ids = psu, strata = strata, and one of weights or probs.
sv_w <- function(d, ...) {
  svydesign(ids = ~psu, strata = ~strata, weights = ~wt, data = d, ...)
}
sc_w <- function(d, ...) {
  as_survey(d, ids = psu, strata = strata, weights = wt, ...)
}
sv_p <- function(d, ...) {
  svydesign(ids = ~psu, strata = ~strata, probs = ~p, data = d, ...)
}
sc_p <- function(d, ...) {
  as_survey(d, ids = psu, strata = strata, probs = p, ...)
}
sv_f <- function(d, ...) {
  svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    fpc = ~fpc,
    data = d,
    ...
  )
}
sc_f <- function(d, ...) {
  as_survey(d, ids = psu, strata = strata, weights = wt, fpc = fpc, ...)
}
np_w <- function(d, ...) as_survey_nonprob(d, weights = wt, ...)

# Replicate: JK1 by default. survey gets scale = (R-1)/R for JK1 only, so the
# valid design raises no "guessing" warning; the other types use survey's
# default.
sv_r <- function(d, type = "JK1", scale = NULL, ...) {
  if (is.null(scale) && identical(type, "JK1")) {
    scale <- (R - 1) / R
  }
  svrepdesign(
    data = d,
    weights = ~wt,
    repweights = "repwt_[0-9]+",
    type = type,
    scale = scale,
    combined.weights = TRUE,
    mse = TRUE,
    ...
  )
}
sc_r <- function(d, type = "JK1", ...) {
  as_survey_replicate(
    d,
    weights = wt,
    repweights = dplyr::starts_with("repwt_"),
    type = type,
    ...
  )
}

# Two-phase: phase 1 stratified cluster sample with fpc, phase 2 stratified
# on the same strata. The cases run once with TP_METHOD = "full" and once
# with "approx"; the builders read TP_METHOD when the case runs.
TP_METHOD <- "full"
tp_phase1 <- function(d) {
  as_survey(d, ids = psu, weights = wt, strata = strata, fpc = fpc)
}
sv_t <- function(
  d,
  strata2 = ~strata,
  probs2 = NULL,
  fpc2 = NULL,
  subset = ~subset,
  id2 = ~1,
  method = TP_METHOD
) {
  twophase(
    id = list(~psu, id2),
    strata = list(~strata, strata2),
    probs = list(~ I(1 / wt), probs2),
    fpc = list(~fpc, fpc2),
    data = d,
    subset = subset,
    method = method
  )
}
sc_t <- function(d, ..., method = TP_METHOD) {
  as_survey_twophase(
    tp_phase1(d),
    strata2 = strata,
    subset = subset,
    ...,
    method = method
  )
}

# ---------------------------------------------------------------------------
# Cases
# ---------------------------------------------------------------------------

# The case list and the surveycore results live in one environment, so the
# helpers below can add to them without <<-.
store <- new.env()
store$cases <- list()
add <- function(id, ctor, arg, input, sv, sc, known = "") {
  store$cases[[length(store$cases) + 1L]] <- list(
    id = id,
    ctor = ctor,
    arg = arg,
    input = input,
    sv = sv,
    sc = sc,
    known = known
  )
}

# --- as_survey() / svydesign() ---------------------------------------------
A <- "as_survey"
add("T00", A, "(valid)", "valid design", \() sv_w(base), \() sc_w(base))
add(
  "T01",
  A,
  "weights",
  "NA in one row",
  \() sv_w(set_cell(base, "wt", NA)),
  \() sc_w(set_cell(base, "wt", NA))
)
add(
  "T02",
  A,
  "weights",
  "negative in one row",
  \() sv_w(set_cell(base, "wt", -5)),
  \() sc_w(set_cell(base, "wt", -5))
)
add(
  "T03",
  A,
  "weights",
  "zero in one row",
  \() sv_w(set_cell(base, "wt", 0)),
  \() sc_w(set_cell(base, "wt", 0))
)
add(
  "T04",
  A,
  "weights",
  "zero in every row",
  \() sv_w(transform(base, wt = 0)),
  \() sc_w(transform(base, wt = 0))
)
add(
  "T05",
  A,
  "weights",
  "Inf in one row",
  \() sv_w(set_cell(base, "wt", Inf)),
  \() sc_w(set_cell(base, "wt", Inf))
)
add(
  "T06",
  A,
  "weights",
  "character column",
  \() sv_w(transform(base, wt = as.character(wt))),
  \() sc_w(transform(base, wt = as.character(wt)))
)
add(
  "T07",
  A,
  "weights",
  "factor column",
  \() sv_w(transform(base, wt = factor(round(wt)))),
  \() sc_w(transform(base, wt = factor(round(wt))))
)
add(
  "T08",
  A,
  "weights",
  "column not in data",
  \() svydesign(ids = ~psu, strata = ~strata, weights = ~nope, data = base),
  \() as_survey(base, ids = psu, strata = strata, weights = nope)
)
add("T09", A, "probs", "NA in one row", \() sv_p(set_cell(base, "p", NA)), \() {
  sc_p(set_cell(base, "p", NA))
})
add(
  "T10",
  A,
  "probs",
  "negative in one row",
  \() sv_p(set_cell(base, "p", -0.1)),
  \() sc_p(set_cell(base, "p", -0.1))
)
add(
  "T11",
  A,
  "probs",
  "zero in one row",
  \() sv_p(set_cell(base, "p", 0)),
  \() sc_p(set_cell(base, "p", 0))
)
add(
  "T12",
  A,
  "probs",
  "above 1 in one row",
  \() sv_p(set_cell(base, "p", 1.5)),
  \() sc_p(set_cell(base, "p", 1.5))
)
add(
  "T13",
  A,
  "probs",
  "Inf in one row",
  \() sv_p(set_cell(base, "p", Inf)),
  \() sc_p(set_cell(base, "p", Inf))
)
add(
  "T14",
  A,
  "probs",
  "character column",
  \() sv_p(transform(base, p = as.character(p))),
  \() sc_p(transform(base, p = as.character(p)))
)
add(
  "T15",
  A,
  "weights + probs",
  "both given, consistent",
  \() {
    svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      probs = ~p,
      data = base
    )
  },
  \() as_survey(base, ids = psu, strata = strata, weights = wt, probs = p)
)
add(
  "T16",
  A,
  "weights + probs",
  "both given, inconsistent",
  \() {
    svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      probs = ~y1,
      data = base
    )
  },
  \() as_survey(base, ids = psu, strata = strata, weights = wt, probs = y1)
)
add("T17", A, "ids", "NA in one row", \() sv_w(set_cell(base, "psu", NA)), \() {
  sc_w(set_cell(base, "psu", NA))
})
add(
  "T18",
  A,
  "ids",
  "one PSU in the whole design (no strata)",
  \() svydesign(ids = ~one, weights = ~wt, data = transform(base, one = 1)),
  \() as_survey(transform(base, one = 1), ids = one, weights = wt)
)
add(
  "T19",
  A,
  "ids",
  "not nested in strata, nest = FALSE",
  \() svydesign(ids = ~psu_rep, strata = ~strata, weights = ~wt, data = base),
  \() as_survey(base, ids = psu_rep, strata = strata, weights = wt)
)
add(
  "T20",
  A,
  "ids",
  "column not in data",
  \() svydesign(ids = ~nope, strata = ~strata, weights = ~wt, data = base),
  \() as_survey(base, ids = nope, strata = strata, weights = wt)
)
add(
  "T21",
  A,
  "strata",
  "NA in one row",
  \() sv_w(set_cell(base, "strata", NA)),
  \() sc_w(set_cell(base, "strata", NA)),
  known = "#514"
)
add(
  "T22",
  A,
  "strata",
  "column not in data",
  \() svydesign(ids = ~psu, strata = ~nope, weights = ~wt, data = base),
  \() as_survey(base, ids = psu, strata = nope, weights = wt)
)
add(
  "T23",
  A,
  "nest",
  "nest = TRUE with no strata",
  \() svydesign(ids = ~psu, weights = ~wt, nest = TRUE, data = base),
  \() as_survey(base, ids = psu, weights = wt, nest = TRUE)
)
add("T24", A, "fpc", "NA in one row", \() sv_f(set_cell(base, "fpc", NA)), \() {
  sc_f(set_cell(base, "fpc", NA))
})
# Every stratum holds 6 PSUs. A population of 2 is a size, not a fraction.
add(
  "T25",
  A,
  "fpc",
  "below the stratum's PSU count",
  \() sv_f(set_cell(base, "fpc", 2, base$strata == "stratum_1")),
  \() sc_f(set_cell(base, "fpc", 2, base$strata == "stratum_1"))
)
add(
  "T26",
  A,
  "fpc",
  "mixes sizes and fractions",
  \() sv_f(set_cell(base, "fpc", 0.5, base$strata == "stratum_1")),
  \() sc_f(set_cell(base, "fpc", 0.5, base$strata == "stratum_1"))
)
add(
  "T27",
  A,
  "fpc",
  "zero in one stratum",
  \() sv_f(set_cell(base, "fpc", 0, base$strata == "stratum_1")),
  \() sc_f(set_cell(base, "fpc", 0, base$strata == "stratum_1"))
)
add(
  "T28",
  A,
  "fpc",
  "negative in one stratum",
  \() sv_f(set_cell(base, "fpc", -100, base$strata == "stratum_1")),
  \() sc_f(set_cell(base, "fpc", -100, base$strata == "stratum_1"))
)
add(
  "T29",
  A,
  "fpc",
  "Inf in one stratum",
  \() sv_f(set_cell(base, "fpc", Inf, base$strata == "stratum_1")),
  \() sc_f(set_cell(base, "fpc", Inf, base$strata == "stratum_1"))
)
add(
  "T30",
  A,
  "fpc",
  "varies within a stratum",
  \() sv_f(set_cell(base, "fpc", 999)),
  \() sc_f(set_cell(base, "fpc", 999))
)
add(
  "T31",
  A,
  "fpc",
  "character column",
  \() sv_f(transform(base, fpc = as.character(fpc))),
  \() sc_f(transform(base, fpc = as.character(fpc)))
)
add(
  "T32",
  A,
  "fpc",
  "column not in data",
  \() {
    svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      fpc = ~nope,
      data = base
    )
  },
  \() as_survey(base, ids = psu, strata = strata, weights = wt, fpc = nope)
)
add(
  "T33",
  A,
  "fpc",
  "more fpc stages than ids stages",
  \() {
    svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      fpc = ~ fpc + fpc_b,
      data = transform(base, fpc_b = fpc)
    )
  },
  \() {
    as_survey(
      transform(base, fpc_b = fpc),
      ids = psu,
      strata = strata,
      weights = wt,
      fpc = c(fpc, fpc_b)
    )
  }
)
add("T34", A, "data", "0 rows", \() sv_w(base[0, ]), \() sc_w(base[0, ]))
add("T35", A, "data", "1 row", \() sv_w(base[1, ]), \() sc_w(base[1, ]))

# --- as_survey_nonprob(): compared with the matching as_survey() row -------
N <- "as_survey_nonprob"
add("N00", N, "(valid)", "valid design", "T00", \() np_w(base))
add("N01", N, "weights", "NA in one row", "T01", \() {
  np_w(set_cell(base, "wt", NA))
})
add("N02", N, "weights", "negative in one row", "T02", \() {
  np_w(set_cell(base, "wt", -5))
})
add("N03", N, "weights", "zero in one row", "T03", \() {
  np_w(set_cell(base, "wt", 0))
})
add("N04", N, "weights", "zero in every row", "T04", \() {
  np_w(transform(base, wt = 0))
})
add("N05", N, "weights", "Inf in one row", "T05", \() {
  np_w(set_cell(base, "wt", Inf))
})
add("N06", N, "weights", "character column", "T06", \() {
  np_w(transform(base, wt = as.character(wt)))
})
add("N07", N, "weights", "factor column", "T07", \() {
  np_w(transform(base, wt = factor(round(wt))))
})
add("N08", N, "weights", "column not in data", "T08", \() {
  as_survey_nonprob(base, weights = nope)
})
add("N34", N, "data", "0 rows", "T34", \() np_w(base[0, ]))
add("N35", N, "data", "1 row", "T35", \() np_w(base[1, ]))

# --- as_survey_replicate() / svrepdesign() ---------------------------------
P <- "as_survey_replicate"
add("R00", P, "(valid)", "valid JK1 design", \() sv_r(base), \() sc_r(base))
add(
  "R01",
  P,
  "weights",
  "NA in one row",
  \() sv_r(set_cell(base, "wt", NA)),
  \() sc_r(set_cell(base, "wt", NA))
)
add(
  "R02",
  P,
  "weights",
  "negative in one row",
  \() sv_r(set_cell(base, "wt", -5)),
  \() sc_r(set_cell(base, "wt", -5))
)
add(
  "R03",
  P,
  "weights",
  "zero in one row",
  \() sv_r(set_cell(base, "wt", 0)),
  \() sc_r(set_cell(base, "wt", 0))
)
add(
  "R04",
  P,
  "weights",
  "Inf in one row",
  \() sv_r(set_cell(base, "wt", Inf)),
  \() sc_r(set_cell(base, "wt", Inf))
)
add(
  "R05",
  P,
  "weights",
  "character column",
  \() sv_r(transform(base, wt = as.character(wt))),
  \() sc_r(transform(base, wt = as.character(wt)))
)
add(
  "R06",
  P,
  "repweights",
  "NA in one cell",
  \() sv_r(set_cell(base, "repwt_1", NA)),
  \() sc_r(set_cell(base, "repwt_1", NA))
)
add(
  "R07",
  P,
  "repweights",
  "Inf in one cell",
  \() sv_r(set_cell(base, "repwt_1", Inf)),
  \() sc_r(set_cell(base, "repwt_1", Inf))
)
add(
  "R08",
  P,
  "repweights",
  "negative in one cell",
  \() sv_r(set_cell(base, "repwt_1", -5)),
  \() sc_r(set_cell(base, "repwt_1", -5))
)
add(
  "R09",
  P,
  "repweights",
  "character column",
  \() sv_r(transform(base, repwt_1 = as.character(repwt_1))),
  \() sc_r(transform(base, repwt_1 = as.character(repwt_1)))
)
add(
  "R10",
  P,
  "repweights",
  "selects no column",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = "nomatch_",
      type = "JK1",
      scale = 1,
      mse = TRUE
    )
  },
  \() {
    as_survey_replicate(
      base,
      weights = wt,
      repweights = dplyr::starts_with("nomatch_"),
      type = "JK1"
    )
  }
)
add(
  "R11",
  P,
  "repweights",
  "one column",
  # A data frame, not the regex "repwt_1$": the regex path drops the
  # one-column matrix to a vector and stops with an unrelated error.
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = base["repwt_1"],
      type = "JK1",
      scale = 1,
      mse = TRUE
    )
  },
  \() {
    as_survey_replicate(base, weights = wt, repweights = repwt_1, type = "JK1")
  }
)
add("R12", P, "type", "not a known type", \() sv_r(base, type = "foo"), \() {
  sc_r(base, type = "foo")
})
add("R13", P, "rho", "Fay with no rho", \() sv_r(base, type = "Fay"), \() {
  sc_r(base, type = "Fay")
})
add(
  "R14",
  P,
  "rho",
  "Fay with rho = 1",
  \() sv_r(base, type = "Fay", rho = 1),
  \() sc_r(base, type = "Fay", rho = 1)
)
add(
  "R15",
  P,
  "rho",
  "Fay with rho = -0.1",
  \() sv_r(base, type = "Fay", rho = -0.1),
  \() sc_r(base, type = "Fay", rho = -0.1)
)
add(
  "R16",
  P,
  "rho",
  "Fay with rho = 1.5",
  \() sv_r(base, type = "Fay", rho = 1.5),
  \() sc_r(base, type = "Fay", rho = 1.5)
)
add(
  "R17",
  P,
  "rho",
  "Fay with rho = NA",
  \() sv_r(base, type = "Fay", rho = NA_real_),
  \() sc_r(base, type = "Fay", rho = NA_real_)
)
add(
  "R18",
  P,
  "rho",
  "Fay with rho = \"0.5\"",
  \() sv_r(base, type = "Fay", rho = "0.5"),
  \() sc_r(base, type = "Fay", rho = "0.5")
)
add("R19", P, "rho", "rho with type JK1", \() sv_r(base, rho = 0.5), \() {
  sc_r(base, rho = 0.5)
})
add("R20", P, "scale", "negative", \() sv_r(base, scale = -1), \() {
  sc_r(base, scale = -1)
})
add("R21", P, "scale", "zero", \() sv_r(base, scale = 0), \() {
  sc_r(base, scale = 0)
})
add("R22", P, "scale", "NA", \() sv_r(base, scale = NA_real_), \() {
  sc_r(base, scale = NA_real_)
})
add("R23", P, "scale", "Inf", \() sv_r(base, scale = Inf), \() {
  sc_r(base, scale = Inf)
})
add("R24", P, "scale", "character", \() sv_r(base, scale = "1"), \() {
  sc_r(base, scale = "1")
})
add("R25", P, "scale", "length 2", \() sv_r(base, scale = c(1, 2)), \() {
  sc_r(base, scale = c(1, 2))
})
add(
  "R26",
  P,
  "rscales",
  "wrong length",
  \() sv_r(base, rscales = rep(1, 3)),
  \() sc_r(base, rscales = rep(1, 3))
)
add(
  "R27",
  P,
  "rscales",
  "NA in one entry",
  \() sv_r(base, rscales = c(NA, rep(1, R - 1))),
  \() sc_r(base, rscales = c(NA, rep(1, R - 1)))
)
add(
  "R28",
  P,
  "rscales",
  "negative entry",
  \() sv_r(base, rscales = c(-1, rep(1, R - 1))),
  \() sc_r(base, rscales = c(-1, rep(1, R - 1)))
)
add(
  "R29",
  P,
  "rscales",
  "character",
  \() sv_r(base, rscales = rep("1", R)),
  \() sc_r(base, rscales = rep("1", R))
)
add(
  "R30",
  P,
  "rscales",
  "JKn with no rscales",
  \() sv_r(base, type = "JKn"),
  \() sc_r(base, type = "JKn")
)
add(
  "R31",
  P,
  "mse",
  "NA",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = "repwt_[0-9]+",
      type = "JK1",
      scale = (R - 1) / R,
      mse = NA
    )
  },
  \() sc_r(base, mse = NA)
)
add(
  "R32",
  P,
  "mse",
  "\"yes\"",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = "repwt_[0-9]+",
      type = "JK1",
      scale = (R - 1) / R,
      mse = "yes"
    )
  },
  \() sc_r(base, mse = "yes")
)
add(
  "R33",
  P,
  "mse",
  "ACS with mse = FALSE",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = "repwt_[0-9]+",
      type = "ACS",
      mse = FALSE
    )
  },
  \() sc_r(base, type = "ACS", mse = FALSE)
)
add("R34", P, "fpc", "fpc with no fpctype", \() sv_r(base, fpc = 0.1), \() {
  sc_r(base, fpc = 0.1)
})
add(
  "R35",
  P,
  "fpc",
  "fpc with type BRR",
  \() sv_r(base, type = "BRR", fpc = 0.1, fpctype = "fraction"),
  \() sc_r(base, type = "BRR", fpc = 0.1, fpctype = "fraction")
)
add(
  "R36",
  P,
  "fpc",
  "fpc with type bootstrap",
  \() sv_r(base, type = "bootstrap", fpc = 0.1, fpctype = "fraction"),
  \() sc_r(base, type = "bootstrap", fpc = 0.1, fpctype = "fraction")
)
add(
  "R37",
  P,
  "fpc",
  "wrong length",
  \() sv_r(base, fpc = c(0.1, 0.2, 0.3), fpctype = "fraction"),
  \() sc_r(base, fpc = c(0.1, 0.2, 0.3), fpctype = "fraction")
)
# survey does not recycle a scalar fpc, so its side gets one value per
# replicate; surveycore recycles the scalar.
add(
  "R38",
  P,
  "fpc",
  "fraction above 1",
  \() sv_r(base, fpc = rep(1.5, R), fpctype = "fraction"),
  \() sc_r(base, fpc = 1.5, fpctype = "fraction")
)
add(
  "R39",
  P,
  "fpc",
  "NA",
  \() sv_r(base, fpc = rep(NA_real_, R), fpctype = "fraction"),
  \() sc_r(base, fpc = NA_real_, fpctype = "fraction")
)
add(
  "R40",
  P,
  "fpctype",
  "not a known fpctype",
  \() sv_r(base, fpc = 0.1, fpctype = "foo"),
  \() sc_r(base, fpc = 0.1, fpctype = "foo")
)
add("R41", P, "data", "0 rows", \() sv_r(base[0, ]), \() sc_r(base[0, ]))
add("R42", P, "data", "1 row", \() sv_r(base[1, ]), \() sc_r(base[1, ]))
add(
  "R43",
  P,
  "weights",
  "column not in data",
  \() {
    svrepdesign(
      data = base,
      weights = ~nope,
      repweights = "repwt_[0-9]+",
      type = "JK1",
      scale = (R - 1) / R,
      mse = TRUE
    )
  },
  \() {
    as_survey_replicate(
      base,
      weights = nope,
      repweights = dplyr::starts_with("repwt_"),
      type = "JK1"
    )
  }
)

# --- as_survey_twophase() / twophase(method = "full") -----------------------
W <- "as_survey_twophase"
add("W00", W, "(valid)", "valid design", \() sv_t(tp), \() sc_t(tp))
add(
  "W01",
  W,
  "subset",
  "NA on one row",
  \() sv_t(set_cell(tp, "subset", NA, R1)),
  \() sc_t(set_cell(tp, "subset", NA, R1))
)
add(
  "W02",
  W,
  "subset",
  "numeric 0/1 column",
  \() sv_t(transform(tp, subset = as.numeric(subset))),
  \() sc_t(transform(tp, subset = as.numeric(subset)))
)
add(
  "W03",
  W,
  "subset",
  "TRUE on every row",
  \() sv_t(transform(tp, subset = TRUE)),
  \() sc_t(transform(tp, subset = TRUE))
)
add(
  "W04",
  W,
  "subset",
  "FALSE on every row",
  \() sv_t(transform(tp, subset = FALSE)),
  \() sc_t(transform(tp, subset = FALSE))
)
add(
  "W05",
  W,
  "strata2",
  "NA on a phase 2 row",
  \() sv_t(set_cell(tp, "strata", NA, R2), strata2 = ~strata),
  \() sc_t(set_cell(tp, "strata", NA, R2)),
  known = "#486"
)
add(
  "W06",
  W,
  "strata2",
  "a stratum with no phase 2 row",
  \() sv_t(transform(tp, s2 = ifelse(subset, strata, "zz")), strata2 = ~s2),
  \() {
    as_survey_twophase(
      tp_phase1(transform(tp, s2 = ifelse(subset, strata, "zz"))),
      strata2 = s2,
      subset = subset,
      method = TP_METHOD
    )
  }
)
add(
  "W07",
  W,
  "probs2",
  "NA on a phase 2 row",
  \() sv_t(set_cell(tp, "p2", NA, R2), probs2 = ~p2),
  \() sc_t(set_cell(tp, "p2", NA, R2), probs2 = p2)
)
add(
  "W08",
  W,
  "probs2",
  "zero on a phase 2 row",
  \() sv_t(set_cell(tp, "p2", 0, R2), probs2 = ~p2),
  \() sc_t(set_cell(tp, "p2", 0, R2), probs2 = p2)
)
add(
  "W09",
  W,
  "probs2",
  "negative on a phase 2 row",
  \() sv_t(set_cell(tp, "p2", -0.2, R2), probs2 = ~p2),
  \() sc_t(set_cell(tp, "p2", -0.2, R2), probs2 = p2)
)
add(
  "W10",
  W,
  "probs2",
  "above 1 on a phase 2 row",
  \() sv_t(set_cell(tp, "p2", 1.5, R2), probs2 = ~p2),
  \() sc_t(set_cell(tp, "p2", 1.5, R2), probs2 = p2)
)
add(
  "W11",
  W,
  "probs2",
  "Inf on a phase 2 row",
  \() sv_t(set_cell(tp, "p2", Inf, R2), probs2 = ~p2),
  \() sc_t(set_cell(tp, "p2", Inf, R2), probs2 = p2)
)
add(
  "W12",
  W,
  "probs2",
  "character column",
  \() sv_t(transform(tp, p2 = as.character(p2)), probs2 = ~p2),
  \() sc_t(transform(tp, p2 = as.character(p2)), probs2 = p2)
)
add(
  "W13",
  W,
  "fpc2",
  "NA on a phase 2 row",
  \() sv_t(set_cell(tp, "n_stratum", NA, R2), fpc2 = ~n_stratum),
  \() sc_t(set_cell(tp, "n_stratum", NA, R2), fpc2 = n_stratum),
  known = "#486"
)
add(
  "W14",
  W,
  "fpc2",
  "mixes sizes and fractions",
  \() {
    sv_t(
      set_cell(tp, "n_stratum", 0.5, tp$strata == "stratum_1"),
      fpc2 = ~n_stratum
    )
  },
  \() {
    sc_t(
      set_cell(tp, "n_stratum", 0.5, tp$strata == "stratum_1"),
      fpc2 = n_stratum
    )
  },
  known = "#486"
)
add(
  "W15",
  W,
  "fpc2",
  "below the phase 2 count in a stratum",
  \() {
    sv_t(
      set_cell(tp, "n_stratum", 2, tp$strata == "stratum_1"),
      fpc2 = ~n_stratum
    )
  },
  \() {
    sc_t(
      set_cell(tp, "n_stratum", 2, tp$strata == "stratum_1"),
      fpc2 = n_stratum
    )
  }
)
add(
  "W16",
  W,
  "fpc2",
  "negative in one stratum",
  \() {
    sv_t(
      set_cell(tp, "n_stratum", -10, tp$strata == "stratum_1"),
      fpc2 = ~n_stratum
    )
  },
  \() {
    sc_t(
      set_cell(tp, "n_stratum", -10, tp$strata == "stratum_1"),
      fpc2 = n_stratum
    )
  }
)
add(
  "W17",
  W,
  "fpc2",
  "zero in one stratum",
  \() {
    sv_t(
      set_cell(tp, "n_stratum", 0, tp$strata == "stratum_1"),
      fpc2 = ~n_stratum
    )
  },
  \() {
    sc_t(
      set_cell(tp, "n_stratum", 0, tp$strata == "stratum_1"),
      fpc2 = n_stratum
    )
  }
)
add(
  "W18",
  W,
  "fpc2",
  "character column",
  \() {
    sv_t(transform(tp, n_stratum = as.character(n_stratum)), fpc2 = ~n_stratum)
  },
  \() sc_t(transform(tp, n_stratum = as.character(n_stratum)), fpc2 = n_stratum)
)
tp_na_psu2 <- set_cell(transform(tp, psu2 = psu), "psu2", NA, R2)
add(
  "W19",
  W,
  "ids2",
  "NA on a phase 2 row",
  \() sv_t(tp_na_psu2, id2 = ~psu2),
  \() {
    as_survey_twophase(
      tp_phase1(tp_na_psu2),
      ids2 = psu2,
      strata2 = strata,
      subset = subset,
      method = TP_METHOD
    )
  }
)
add(
  "W20",
  W,
  "method",
  "not a known method",
  \() sv_t(tp, method = "foo"),
  \() sc_t(tp, method = "foo")
)
add(
  "W21",
  W,
  "strata2",
  "NA on a phase-1-only row",
  \() sv_t(transform(tp, s2 = strata) |> set_cell("s2", NA, R1), strata2 = ~s2),
  \() {
    as_survey_twophase(
      tp_phase1(transform(tp, s2 = strata) |> set_cell("s2", NA, R1)),
      strata2 = s2,
      subset = subset,
      method = TP_METHOD
    )
  },
  known = "#515"
)
add(
  "W22",
  W,
  "subset",
  "column not in data",
  \() sv_t(tp, subset = ~nope),
  \() {
    as_survey_twophase(
      tp_phase1(tp),
      strata2 = strata,
      subset = nope,
      method = TP_METHOD
    )
  }
)
add(
  "W23",
  W,
  "strata2",
  "column not in data",
  \() sv_t(tp, strata2 = ~nope),
  \() {
    as_survey_twophase(
      tp_phase1(tp),
      strata2 = nope,
      subset = subset,
      method = TP_METHOD
    )
  }
)

# --- Rows added after the first pass ----------------------------------------
add(
  "T36",
  A,
  "na_weights",
  "not a known choice",
  \() sv_w(base, na_weights = "foo"),
  \() sc_w(base, na_weights = "foo")
)
add("N36", N, "na_weights", "not a known choice", "T36", \() {
  np_w(base, na_weights = "foo")
})
add(
  "R44",
  P,
  "na_weights",
  "not a known choice",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = "repwt_[0-9]+",
      type = "JK1",
      scale = (R - 1) / R,
      mse = TRUE,
      na_weights = "foo"
    )
  },
  \() sc_r(base, na_weights = "foo")
)
add(
  "R45",
  P,
  "repweights",
  "a named column not in data",
  \() {
    svrepdesign(
      data = base,
      weights = ~wt,
      repweights = ~ repwt_1 + nope,
      type = "JK1",
      scale = (R - 1) / R,
      mse = TRUE
    )
  },
  \() {
    as_survey_replicate(
      base,
      weights = wt,
      repweights = c(repwt_1, nope),
      type = "JK1"
    )
  }
)

# Issues filed from the first sweep (2026-12-15). Rows marked in add() with
# `known =` were open before the sweep. N08 and N36 share the as_survey()
# fix, so they carry its issue.
FILED <- c(
  T17 = "#516",
  W19 = "#516",
  T18 = "#517",
  T19 = "#518",
  T15 = "#519",
  W06 = "#520",
  W15 = "#521",
  W16 = "#521",
  W17 = "#521",
  T14 = "#522",
  T31 = "#522",
  W18 = "#522",
  T08 = "#523",
  T20 = "#523",
  T22 = "#523",
  T32 = "#523",
  R43 = "#523",
  R45 = "#523",
  W22 = "#523",
  W23 = "#523",
  N08 = "#523",
  R12 = "#524",
  W20 = "#524",
  T36 = "#524",
  R44 = "#524",
  N36 = "#524"
)
cases <- store$cases
for (i in seq_along(cases)) {
  id <- cases[[i]]$id
  if (id %in% names(FILED)) {
    cases[[i]]$known <- FILED[[id]]
  }
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

store$sc_cache <- list()
run_case <- function(cs) {
  sc_res <- .run(cs$sc)
  store$sc_cache[[cs$id]] <- sc_res
  sc_out <- .sc_outcome(sc_res)
  if (is.character(cs$sv)) {
    # A nonprob row: the reference is the as_survey() row's surveycore side.
    ref <- .sc_outcome(store$sc_cache[[cs$sv]])
    sv_out <- c(paste("as_survey():", ref[[1L]]), ref[[2L]])
    verdict <- if (identical(ref, sc_out)) {
      "agree"
    } else if (ref[[1L]] == "typed" && sc_out[[1L]] != "typed") {
      "GAP: nonprob differs"
    } else {
      "differs"
    }
    conv <- ""
  } else {
    sv_res <- .run(cs$sv)
    sv_out <- .survey_outcome(sv_res)
    verdict <- .verdict(sv_out[[1L]], sc_out[[1L]])
    conv <- if (!is.null(sv_res$value)) {
      paste(.sc_outcome(.run(\() from_svydesign(sv_res$value))), collapse = " ")
    } else {
      ""
    }
  }
  data.frame(
    id = cs$id,
    constructor = cs$ctor,
    argument = cs$arg,
    input = cs$input,
    survey = sv_out[[1L]],
    survey_says = sv_out[[2L]],
    surveycore = sc_out[[1L]],
    surveycore_says = sc_out[[2L]],
    analysis = .analysis_outcome(sc_res$value),
    from_svydesign = trimws(conv),
    verdict = verdict,
    known = cs$known
  )
}

group_order <- c("T", "N", "R", "W")
cases <- cases[order(
  match(substr(vapply(cases, `[[`, "", "id"), 1L, 1L), group_order),
  vapply(cases, `[[`, "", "id")
)]
TP_METHOD <- "full"
results <- do.call(rbind, lapply(cases, run_case))

# The two-phase rows again under method = "approx" (survey's twophase()
# object, not twophase2). W20 passes its own method and is not repeated.
TP_METHOD <- "approx"
approx_cases <- Filter(
  function(cs) cs$ctor == W && cs$id != "W20",
  cases
)
approx <- do.call(
  rbind,
  lapply(approx_cases, function(cs) {
    cs$id <- paste0(cs$id, "a")
    run_case(cs)
  })
)
full_verdict <- results$verdict[match(sub("a$", "", approx$id), results$id)]
approx_differs <- approx[approx$verdict != full_verdict, ]
results <- rbind(results, approx_differs)

dir.create("plans/survey-parity/results", showWarnings = FALSE)
utils::write.csv(
  results,
  "plans/survey-parity/results/constructor-refusals.csv",
  row.names = FALSE
)

cat("Survey version:", as.character(utils::packageVersion("survey")), "\n")
counted <- !grepl("00a?$", results$id) & !grepl("a$", results$id)
cat(
  "Inputs checked (valid rows and approx repeats excluded):",
  sum(counted),
  "\n\n"
)
print(table(results$verdict[counted]))
cat(
  "\nTwo-phase rows rerun with method = \"approx\":",
  nrow(approx),
  "- verdict differs from \"full\" on",
  nrow(approx_differs),
  "(listed with an 'a' suffix)\n\n"
)
md <- function(x) gsub("\\|", "\\\\|", x)
cat(
  "| id | argument | input | survey | surveycore | get_means() |",
  "from_svydesign() | verdict | issue |\n"
)
cat("|---|---|---|---|---|---|---|---|---|\n")
for (i in seq_len(nrow(results))) {
  r <- results[i, ]
  sv <- if (nzchar(r$survey_says)) {
    paste0(r$survey, ": ", r$survey_says)
  } else {
    r$survey
  }
  sc <- if (nzchar(r$surveycore_says)) {
    paste0(r$surveycore, ": `", r$surveycore_says, "`")
  } else {
    r$surveycore
  }
  cat(
    "|",
    r$id,
    "|",
    md(r$argument),
    "|",
    md(r$input),
    "|",
    md(sv),
    "|",
    md(sc),
    "|",
    md(r$analysis),
    "|",
    md(r$from_svydesign),
    "|",
    r$verdict,
    "|",
    r$known,
    "|\n"
  )
}
