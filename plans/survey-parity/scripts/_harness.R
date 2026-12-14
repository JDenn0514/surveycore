# Shared harness for the survey-parity inventory (plans/survey-parity.md).
#
# Every family script sources this file. It builds one frame, a paired
# surveycore and survey design for each design key, the subset specs, and a
# comparator that turns two standardised result frames into one status row per
# output.
#
# Run from the package root:
#   Rscript plans/survey-parity/scripts/<family>.R
#
# Oracle rules (.claude/rules/testing-surveycore.md): both sides are built from
# the same frame, the same weight and replicate columns, the same type and an
# explicit mse. Neither side gets `scale`. JKn gets one literal `rscales` on
# both sides. Fay gets one literal `rho` on both sides.

suppressMessages(pkgload::load_all(".", quiet = TRUE, export_all = FALSE))
source("tests/testthat/helper-test-data.R")
suppressMessages(library(survey))

PARITY_TOL <- c(
  est = 1e-10,
  se = 1e-8,
  var = 1e-8,
  ci = 1e-6,
  deff = 1e-8,
  df = 0,
  stat = 1e-8,
  p = 1e-8,
  n = 0,
  vcov = 1e-8,
  coef = 1e-10
)

# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------

# 400 rows, 40 PSUs in 4 strata, 3 SSUs per PSU, 40 random replicate columns.
# Extra columns for the subset and data edge cases are added here so every
# family reads the same rows.
parity_frame <- function(seed = 20261214L) {
  df <- make_survey_data(
    n = 400L,
    n_psu = 40L,
    n_ssu = 3L,
    n_strata = 4L,
    design = "replicate",
    type = "jk1",
    seed = seed
  )
  set.seed(seed + 1L)
  n <- nrow(df)
  df$f <- factor(
    sample(c("a", "b", "c"), n, TRUE, prob = c(0.5, 0.3, 0.2)),
    levels = c("a", "b", "c")
  )
  df$f_unused <- factor(as.character(df$f), levels = c("a", "b", "c", "d"))
  df$g1 <- df$group
  df$g2 <- sample(c("u", "v"), n, TRUE)
  df$g_single <- "only"
  df$yl <- df$y3 == 1L
  df$ych <- as.character(df$f)
  df$ylab <- make_labelled(
    as.numeric(df$y3),
    labels = c(No = 0, Yes = 1),
    label = "Binary"
  )
  # survey cannot read a haven_labelled column (vctrs_error_cast), so its
  # side gets this plain copy.
  df$ylab_num <- as.numeric(unclass(df$ylab))
  df$yl_num <- as.numeric(df$yl)
  df$yl_f <- factor(df$yl, levels = c(FALSE, TRUE))
  df$ylab_f <- factor(df$ylab_num, levels = c(0, 1), labels = c("No", "Yes"))
  df$fna <- df$f
  df$fna[seq(5L, n, by = 10L)] <- NA
  # fna with NA as an explicit level, for survey's side of na.rm = FALSE.
  df$fna_lvl <- factor(
    ifelse(is.na(df$fna), "NA", as.character(df$fna)),
    levels = c("a", "b", "c", "NA")
  )
  df$yna <- df$y1
  df$yna[sample.int(n, 40L)] <- NA
  df$yallna <- NA_real_
  df$gna <- df$g1
  df$gna[sample.int(n, 40L)] <- NA
  df$yconst <- 5
  df$one <- 1
  # A positive denominator for ratios (mean about 70).
  df$y4 <- df$y1 + 10 * df$y2 + 20
  df$wt0 <- df$wt
  df$wt0[sample.int(n, 12L)] <- 0
  df$fpc_srs <- 4000L
  df$fpc_clus <- 400L
  df$prob <- 1 / df$wt
  df$cal_x <- df$y2
  # Domains.
  df$dom <- df$y2 > -0.3
  df$dom_empty <- FALSE
  df$dom_one <- seq_len(n) == 7L
  # A domain with one PSU holding rows in stratum_1: drop every other
  # stratum_1 PSU.
  s1_psus <- unique(df$psu[df$strata == "stratum_1"])
  df$dom_lonely <- !(df$psu %in% s1_psus[-1L])
  df$dom_drop <- df$strata != "stratum_1"
  # Two-phase columns.
  df$subset <- stats::runif(n) < 0.45
  df$n2 <- as.numeric(table(df$g1)[df$g1])
  df
}

# Rows for the very-small-n edge: two rows from each of two PSUs in each of
# stratum_1 and stratum_2 (8 rows, 4 PSUs, 2 strata). Every frame column is
# kept, so every design key still builds.
parity_small_rows <- function(df) {
  pick <- integer()
  for (s in c("stratum_1", "stratum_2")) {
    ps <- unique(df$psu[df$strata == s])[1:2]
    for (p in ps) {
      pick <- c(pick, which(df$psu == p)[1:2])
    }
  }
  pick
}

# A frame where stratum_4 holds a single PSU (a lonely PSU at design level).
parity_lonely_frame <- function(df = parity_frame()) {
  last <- unique(df$psu[df$strata == "stratum_4"])[1L]
  df$strata[df$psu == last] <- "stratum_5"
  df
}

# ---------------------------------------------------------------------------
# Designs
# ---------------------------------------------------------------------------

REP_TYPES <- c(
  BRR = "BRR",
  Fay = "Fay",
  JK1 = "JK1",
  JK2 = "JK2",
  JKn = "JKn",
  boot = "bootstrap",
  ACS = "ACS",
  SDR = "successive-difference",
  other = "other"
)

parity_design_keys <- function() {
  c(
    "T_wt",
    "T_srs",
    "T_srs_fpc",
    "T_strat",
    "T_strat_fpc",
    "T_clus",
    "T_clus_fpc",
    "T_sc",
    "T_sc_fpc",
    "T_multi",
    "T_multi_fpc1",
    "T_multi_fpc2",
    "T_probs",
    "CAL_lin",
    "CAL_post",
    "CAL_rake",
    as.vector(outer(
      paste0("R_", names(REP_TYPES)),
      c("_mse", "_nomse"),
      paste0
    )),
    "TP_full",
    "TP_approx",
    "TP_simple",
    "NP_wt",
    "NP_boot",
    "NP_JK1",
    "NP_JKn"
  )
}

LONELY_OPTS <- c("remove", "adjust", "average", "certainty", "fail")

.repcols <- function(df) grep("^repwt_", names(df), value = TRUE)

.cal_pair <- function(df, kind) {
  sv0 <- svydesign(
    ids = ~psu,
    strata = ~strata,
    weights = ~wt,
    data = df,
    nest = TRUE
  )
  if (kind == "lin") {
    fml <- ~cal_x
    pop <- c(
      "(Intercept)" = sum(df$wt) * 1.05,
      cal_x = sum(df$wt * df$cal_x) * 1.08
    )
    sv <- calibrate(sv0, fml, pop)
  } else if (kind == "post") {
    fml <- ~g1
    tot <- tapply(df$wt, df$g1, sum) * c(1.1, 0.95, 1.02)
    pop <- c("(Intercept)" = sum(tot), g1B = tot[["B"]], g1C = tot[["C"]])
    sv <- calibrate(sv0, fml, pop)
  } else {
    fml <- ~ g1 + g2
    t1 <- tapply(df$wt, df$g1, sum) * c(1.1, 0.95, 1.02)
    t2 <- tapply(df$wt, df$g2, sum)
    t2 <- t2 / sum(t2) * sum(t1) * c(1.03, 0.97) / mean(c(1.03, 0.97))
    pop <- c(
      "(Intercept)" = sum(t1),
      g1B = t1[["B"]],
      g1C = t1[["C"]],
      g2v = t2[["v"]] * sum(t1) / sum(t2)
    )
    sv <- calibrate(sv0, fml, pop, calfun = "raking")
  }
  df$cal_wt <- weights(sv)
  cd <- as_caldata(df$wt, df$cal_wt / df$wt, stats::model.matrix(fml, df))
  sc <- as_survey(
    df,
    ids = psu,
    strata = strata,
    weights = cal_wt,
    nest = TRUE,
    calibration = list(cd)
  )
  list(sc = sc, sv = sv)
}

# Returns list(sc = <surveycore design>, sv = <survey design>, note = chr).
# `wcol` swaps the weight column (the zero-weight edge uses "wt0").
parity_design <- function(key, df = parity_frame(), wcol = "wt") {
  df$w_ <- df[[wcol]]
  rc <- .repcols(df)
  R <- length(rc)
  rep_fml <- paste0("^repwt_")
  note <- ""
  if (startsWith(key, "R_")) {
    parts <- strsplit(sub("^R_", "", key), "_")[[1L]]
    type <- REP_TYPES[[parts[1L]]]
    mse <- parts[2L] == "mse"
    args_sc <- list(
      data = df,
      weights = quote(w_),
      repweights = quote(tidyselect::starts_with("repwt_")),
      type = type,
      mse = mse
    )
    args_sv <- list(
      data = df,
      weights = ~w_,
      repweights = rep_fml,
      type = type,
      mse = mse,
      combined.weights = TRUE
    )
    if (type == "Fay") {
      args_sc$rho <- 0.5
      args_sv$rho <- 0.5
    }
    if (type == "JKn") {
      rs <- rep((R - 1) / R, R)
      args_sc$rscales <- rs
      args_sv$rscales <- rs
    }
    sc <- do.call(as_survey_replicate, args_sc)
    sv <- do.call(svrepdesign, args_sv)
    return(list(sc = sc, sv = sv, note = note))
  }
  if (startsWith(key, "CAL_")) {
    return(c(.cal_pair(df, sub("CAL_", "", key)), note = note))
  }
  if (startsWith(key, "TP_")) {
    method <- sub("TP_", "", key)
    ph1 <- as_survey(df, ids = psu, strata = strata, weights = w_, nest = TRUE)
    sc <- as_survey_twophase(
      ph1,
      strata2 = g1,
      fpc2 = n2,
      subset = subset,
      method = method
    )
    # survey refuses `weights` with method = "full", so phase 1 goes in as
    # probs = 1 / weight on every method.
    df$p_ <- 1 / df$w_
    sv <- twophase(
      id = list(~psu, ~1),
      strata = list(~strata, ~g1),
      probs = list(~p_, NULL),
      fpc = list(NULL, ~n2),
      subset = ~subset,
      data = df,
      method = method
    )
    return(list(sc = sc, sv = sv, note = note))
  }
  if (startsWith(key, "NP_")) {
    sv_srs <- svydesign(ids = ~1, weights = ~w_, data = df)
    if (key == "NP_wt") {
      sc <- as_survey_nonprob(df, weights = w_)
      return(list(
        sc = sc,
        sv = sv_srs,
        note = "nearest reference: svydesign(ids = ~1)"
      ))
    }
    type <- c(NP_boot = "bootstrap", NP_JK1 = "JK1", NP_JKn = "JKn")[[key]]
    args_sc <- list(
      data = df,
      weights = quote(w_),
      repweights = quote(tidyselect::starts_with("repwt_")),
      type = type,
      mse = TRUE
    )
    args_sv <- list(
      data = df,
      weights = ~w_,
      repweights = rep_fml,
      type = type,
      mse = TRUE,
      combined.weights = TRUE
    )
    if (type == "JKn") {
      rs <- rep((R - 1) / R, R)
      args_sc$rscales <- rs
      args_sv$rscales <- rs
    }
    sc <- do.call(as_survey_nonprob, args_sc)
    sv <- do.call(svrepdesign, args_sv)
    return(list(
      sc = sc,
      sv = sv,
      note = paste0("nearest reference: svrepdesign(type = '", type, "')")
    ))
  }
  # Taylor.
  sc_sv <- switch(
    key,
    T_wt = list(
      as_survey(df, weights = w_),
      svydesign(ids = ~1, weights = ~w_, data = df)
    ),
    T_srs = list(
      as_survey(df),
      svydesign(ids = ~1, data = df, probs = ~ rep(1, nrow(df)))
    ),
    T_srs_fpc = list(
      as_survey(df, fpc = fpc_srs),
      svydesign(ids = ~1, fpc = ~fpc_srs, data = df)
    ),
    T_strat = list(
      as_survey(df, strata = strata, weights = w_),
      svydesign(ids = ~1, strata = ~strata, weights = ~w_, data = df)
    ),
    T_strat_fpc = list(
      as_survey(df, strata = strata, weights = w_, fpc = fpc),
      svydesign(
        ids = ~1,
        strata = ~strata,
        weights = ~w_,
        fpc = ~fpc,
        data = df
      )
    ),
    T_clus = list(
      as_survey(df, ids = psu, weights = w_),
      svydesign(ids = ~psu, weights = ~w_, data = df)
    ),
    T_clus_fpc = list(
      as_survey(df, ids = psu, weights = w_, fpc = fpc_clus),
      svydesign(ids = ~psu, weights = ~w_, fpc = ~fpc_clus, data = df)
    ),
    T_sc = list(
      as_survey(df, ids = psu, strata = strata, weights = w_, nest = TRUE),
      svydesign(
        ids = ~psu,
        strata = ~strata,
        weights = ~w_,
        data = df,
        nest = TRUE
      )
    ),
    T_sc_fpc = list(
      as_survey(
        df,
        ids = psu,
        strata = strata,
        weights = w_,
        fpc = fpc,
        nest = TRUE
      ),
      svydesign(
        ids = ~psu,
        strata = ~strata,
        weights = ~w_,
        fpc = ~fpc,
        data = df,
        nest = TRUE
      )
    ),
    T_multi = list(
      as_survey(
        df,
        ids = c(psu, ssu),
        strata = strata,
        weights = w_,
        nest = TRUE
      ),
      svydesign(
        ids = ~ psu + ssu,
        strata = ~strata,
        weights = ~w_,
        data = df,
        nest = TRUE
      )
    ),
    T_multi_fpc1 = list(
      as_survey(
        df,
        ids = c(psu, ssu),
        strata = strata,
        weights = w_,
        fpc = fpc,
        nest = TRUE
      ),
      svydesign(
        ids = ~ psu + ssu,
        strata = ~strata,
        weights = ~w_,
        fpc = ~fpc,
        data = df,
        nest = TRUE
      )
    ),
    T_multi_fpc2 = list(
      as_survey(
        df,
        ids = c(psu, ssu),
        strata = strata,
        fpc = c(fpc, fpc2),
        nest = TRUE
      ),
      svydesign(
        ids = ~ psu + ssu,
        strata = ~strata,
        fpc = ~ fpc + fpc2,
        data = df,
        nest = TRUE
      )
    ),
    T_probs = list(
      as_survey(df, ids = psu, strata = strata, probs = prob, nest = TRUE),
      svydesign(
        ids = ~psu,
        strata = ~strata,
        probs = ~prob,
        data = df,
        nest = TRUE
      )
    ),
    stop("unknown design key: ", key)
  )
  list(sc = sc_sv[[1L]], sv = sc_sv[[2L]], note = note)
}

# Lonely-PSU designs: T_sc on the lonely frame. The option is set by the
# caller around each estimate, on both sides.
parity_lonely_design <- function(df = parity_lonely_frame()) {
  list(
    sc = as_survey(df, ids = psu, strata = strata, weights = wt, nest = TRUE),
    sv = svydesign(
      ids = ~psu,
      strata = ~strata,
      weights = ~wt,
      data = df,
      nest = TRUE
    ),
    note = "stratum_5 holds one PSU"
  )
}

# Builds a design pair, returning list(error = <class>) when either side
# refuses.
parity_try_design <- function(key, ...) {
  tryCatch(
    suppressWarnings(parity_design(key, ...)),
    error = function(e) list(error = paste(class(e)[1L], conditionMessage(e)))
  )
}

# ---------------------------------------------------------------------------
# Subsets
# ---------------------------------------------------------------------------

SUBSET_KEYS <- c(
  "whole",
  "dom_col",
  "dom_filter",
  "grp1",
  "grp2",
  "grp_dom",
  "dom_empty",
  "dom_one",
  "dom_lonely",
  "dom_dropstrata",
  "grp_single"
)

# A subset spec: domain column (or NULL), whether to use surveytidy::filter,
# and the group variables.
parity_subset_spec <- function(key) {
  switch(
    key,
    whole = list(dom = NULL, filter = FALSE, group = character()),
    dom_col = list(dom = "dom", filter = FALSE, group = character()),
    dom_filter = list(dom = "dom", filter = TRUE, group = character()),
    grp1 = list(dom = NULL, filter = FALSE, group = "g1"),
    grp2 = list(dom = NULL, filter = FALSE, group = c("g1", "g2")),
    grp_dom = list(dom = "dom", filter = FALSE, group = "g1"),
    dom_empty = list(dom = "dom_empty", filter = FALSE, group = character()),
    dom_one = list(dom = "dom_one", filter = FALSE, group = character()),
    dom_lonely = list(dom = "dom_lonely", filter = FALSE, group = character()),
    dom_dropstrata = list(
      dom = "dom_drop",
      filter = FALSE,
      group = character()
    ),
    grp_single = list(dom = NULL, filter = FALSE, group = "g_single"),
    stop("unknown subset key: ", key)
  )
}

# Applies the domain of a subset spec to both sides.
parity_apply_domain <- function(pair, spec) {
  if (is.null(spec$dom)) {
    return(pair)
  }
  mask <- pair$sc@data[[spec$dom]]
  if (isTRUE(spec$filter)) {
    if (!requireNamespace("surveytidy", quietly = TRUE)) {
      stop("surveytidy not installed")
    }
    pair$sc <- surveytidy::filter(pair$sc, .data[[spec$dom]])
  } else {
    d <- pair$sc@data
    d[[SURVEYCORE_DOMAIN_COL]] <- mask
    pair$sc@data <- d
  }
  # subset() by the design's own column, the way a survey user writes it.
  # A local vector misbehaves on twophase2, whose subset() evaluates in a
  # different frame.
  pair$sv <- do.call(subset, list(pair$sv, as.name(spec$dom)))
  pair
}

# ---------------------------------------------------------------------------
# Comparison
# ---------------------------------------------------------------------------

# testthat-style relative difference (all.equal's mean relative difference),
# NA-aware: NA in the same places is a match, NA in one place only is Inf.
parity_diff <- function(a, b) {
  a <- as.numeric(a)
  b <- as.numeric(b)
  if (length(a) != length(b)) {
    return(Inf)
  }
  if (length(a) == 0L) {
    return(0)
  }
  na_a <- is.na(a)
  na_b <- is.na(b)
  if (any(na_a != na_b)) {
    return(Inf)
  }
  a <- a[!na_a]
  b <- b[!na_b]
  if (length(a) == 0L) {
    return(0)
  }
  inf <- is.infinite(a) | is.infinite(b)
  if (any(inf)) {
    if (!identical(a[inf], b[inf])) {
      return(Inf)
    }
    a <- a[!inf]
    b <- b[!inf]
    if (length(a) == 0L) return(0)
  }
  scale <- mean(abs(b))
  d <- mean(abs(a - b))
  if (is.finite(scale) && scale > 1e-8) d / scale else d
}

# Compares two standardised frames (columns: key, and any of est, se, var,
# ci_low, ci_high, deff, df, stat, p, n) row-aligned on `key`. Returns one row
# per output with the difference and a status.
parity_compare <- function(sc, sv, outputs = NULL) {
  outs <- intersect(
    c(
      "est",
      "se",
      "var",
      "ci_low",
      "ci_high",
      "deff",
      "df",
      "stat",
      "p",
      "n",
      "vcov",
      "coef"
    ),
    intersect(names(sc), names(sv))
  )
  if (!is.null(outputs)) {
    outs <- intersect(outs, outputs)
  }
  # survey returns a zero row for a level with no rows; surveycore drops it
  # (documented on get_totals() and get_freqs()). Compare the shared rows and
  # report the dropped ones as their own row.
  extra <- setdiff(sv$key, sc$key)
  dropped <- NULL
  if (
    length(extra) &&
      all(sc$key %in% sv$key) &&
      "est" %in% names(sv) &&
      all(sv$est[sv$key %in% extra] == 0, na.rm = TRUE)
  ) {
    dropped <- data.frame(
      output = "rows",
      diff = 0,
      status = "by_design",
      detail = paste0(
        "survey zero rows not in surveycore: ",
        paste(extra, collapse = ",")
      )
    )
    sv <- sv[!sv$key %in% extra, , drop = FALSE]
  }
  keys_match <- setequal(sc$key, sv$key) && nrow(sc) == nrow(sv)
  if (!keys_match) {
    return(data.frame(
      output = "rows",
      diff = Inf,
      status = "differs",
      detail = paste0(
        "rows sc=[",
        paste(sc$key, collapse = ","),
        "] sv=[",
        paste(sv$key, collapse = ","),
        "]"
      )
    ))
  }
  sv <- sv[match(sc$key, sv$key), , drop = FALSE]
  rows <- lapply(outs, function(o) {
    tol_key <- if (o %in% c("ci_low", "ci_high")) "ci" else o
    d <- parity_diff(sc[[o]], sv[[o]])
    tol <- PARITY_TOL[[tol_key]]
    ok <- is.finite(d) && d <= max(tol, 1e-14)
    data.frame(
      output = o,
      diff = d,
      status = if (ok) "agrees" else "differs",
      detail = if (ok) {
        ""
      } else {
        paste0(
          "sc=",
          paste(signif(sc[[o]], 8), collapse = ","),
          " sv=",
          paste(signif(sv[[o]], 8), collapse = ",")
        )
      }
    )
  })
  do.call(rbind, c(rows, list(dropped)))
}

# Runs one cell: f_sc(pair) and f_sv(pair) each return a standardised frame
# or raise. Errors become rows with status "sc_error"/"sv_error" and the
# condition class.
parity_cell <- function(pair, f_sc, f_sv, outputs = NULL) {
  w_sc <- character()
  w_sv <- character()
  r_sc <- tryCatch(
    withCallingHandlers(
      f_sc(pair),
      warning = function(w) {
        w_sc <<- c(w_sc, class(w)[1L])
        invokeRestart("muffleWarning")
      }
    ),
    error = function(e) {
      structure(
        list(cls = class(e)[1L], msg = conditionMessage(e)),
        class = "parity_err"
      )
    }
  )
  r_sv <- tryCatch(
    withCallingHandlers(
      f_sv(pair),
      warning = function(w) {
        w_sv <<- c(w_sv, substr(conditionMessage(w), 1L, 60L))
        invokeRestart("muffleWarning")
      }
    ),
    error = function(e) {
      structure(
        list(cls = class(e)[1L], msg = conditionMessage(e)),
        class = "parity_err"
      )
    }
  )
  warn <- paste(
    c(
      if (length(w_sc)) paste0("sc_warn:", paste(unique(w_sc), collapse = "|")),
      if (length(w_sv)) paste0("sv_warn:", paste(unique(w_sv), collapse = "|"))
    ),
    collapse = " "
  )
  if (inherits(r_sc, "parity_err") || inherits(r_sv, "parity_err")) {
    st <- if (inherits(r_sc, "parity_err") && inherits(r_sv, "parity_err")) {
      "both_error"
    } else if (inherits(r_sc, "parity_err")) {
      "sc_error"
    } else {
      "sv_error"
    }
    det <- paste0(
      if (inherits(r_sc, "parity_err")) {
        paste0(
          "sc:",
          r_sc$cls,
          " ",
          substr(gsub("\\s+", " ", r_sc$msg), 1L, 120L)
        )
      },
      if (inherits(r_sv, "parity_err")) {
        paste0(
          " sv:",
          r_sv$cls,
          " ",
          substr(gsub("\\s+", " ", r_sv$msg), 1L, 120L)
        )
      }
    )
    return(data.frame(
      output = "all",
      diff = NA_real_,
      status = st,
      detail = det,
      warnings = warn
    ))
  }
  out <- parity_compare(r_sc, r_sv, outputs)
  out$warnings <- warn
  out
}

# Builds a key column from the group columns of a surveycore result.
parity_sc_key <- function(res, cols) {
  if (length(cols) == 0L) {
    return(rep("all", nrow(res)))
  }
  do.call(
    paste,
    c(lapply(cols, function(cc) as.character(res[[cc]])), sep = "|")
  )
}

# Writes the result rows of a family to plans/survey-parity/results/.
parity_write <- function(rows, family) {
  path <- file.path("plans", "survey-parity", "results", paste0(family, ".csv"))
  utils::write.csv(rows, path, row.names = FALSE)
  invisible(path)
}

# ---------------------------------------------------------------------------
# survey-side estimate in the standard shape
# ---------------------------------------------------------------------------

# Calls svyfun on the whole design or through svyby() over spec$group, and
# returns key/est/se/ci_low/ci_high(/deff). Keys are survey's coefficient
# names: "y1" whole, "A" or "A.u" grouped, "A:fa" grouped factor.
parity_sv_std <- function(
  sv,
  spec,
  formula,
  svyfun,
  level = 0.95,
  deff = FALSE,
  ...
) {
  if (length(spec$group) == 0L) {
    r <- svyfun(formula, sv, deff = deff, ...)
  } else {
    r <- svyby(
      formula,
      stats::reformulate(spec$group),
      sv,
      svyfun,
      deff = deff,
      ...,
      keep.var = TRUE,
      covmat = FALSE
    )
  }
  est <- stats::coef(r)
  ci <- stats::confint(r, level = level)
  keys <- names(est)
  if (length(spec$group) == 0L && length(est) == 1L) {
    keys <- "all"
  }
  out <- data.frame(
    key = keys,
    est = as.numeric(est),
    se = as.numeric(as.matrix(SE(r))),
    ci_low = as.numeric(ci[, 1L]),
    ci_high = as.numeric(ci[, 2L])
  )
  if (!isFALSE(deff)) {
    out$deff <- as.numeric(as.matrix(survey::deff(r)))
  }
  out
}

# Count of rows with a non-NA value of `y` in the domain and each group,
# keyed like parity_sv_std(). For twophase, rows outside phase 2 do not count.
parity_sv_n <- function(df, spec, y, keys_from = NULL, phase2 = NULL) {
  m <- rep(TRUE, nrow(df))
  if (!is.null(spec$dom)) {
    m <- m & df[[spec$dom]]
  }
  if (!is.null(phase2)) {
    m <- m & phase2
  }
  if (!is.null(y)) {
    m <- m & !is.na(df[[y]])
  }
  if (length(spec$group) == 0L) {
    return(sum(m))
  }
  key <- do.call(paste, c(lapply(spec$group, function(g) df[[g]]), sep = "."))
  tab <- tapply(m, key, sum)
  tab
}

# The survey design's own variables (phase 2 rows on a two-phase design).
parity_sv_vars <- function(sv) {
  if (inherits(sv, c("twophase", "twophase2"))) {
    sv$phase2$variables
  } else {
    sv$variables
  }
}

# One survey design per group cell, each a subset() of `sv`, keyed like
# svyby() ("A", "A.u"). Rows with an NA group value belong to no cell. Use it
# where svyby()'s result is not the per-domain answer, e.g. confint() on
# svyby(svyquantile), which is a Wald interval and not Woodruff's.
parity_sv_cells <- function(sv, spec) {
  vars <- parity_sv_vars(sv)
  if (length(spec$group) == 0L) {
    return(list(all = sv))
  }
  key <- do.call(paste, c(lapply(spec$group, function(g) vars[[g]]), sep = "."))
  ok <- stats::complete.cases(vars[, spec$group, drop = FALSE])
  levs <- unique(key[ok])
  levs <- levs[order(levs)]
  first <- !duplicated(key) & ok
  # subset() by an expression over the design's own columns: a local mask
  # vector misbehaves on twophase2 (see parity_apply_domain()).
  stats::setNames(
    lapply(levs, function(l) {
      row <- vars[which(first & key == l)[1L], spec$group, drop = FALSE]
      cond <- paste(
        vapply(
          spec$group,
          function(g) {
            paste0(
              "!is.na(",
              g,
              ") & ",
              g,
              " == ",
              deparse(as.character(row[[g]]))
            )
          },
          ""
        ),
        collapse = " & "
      )
      do.call(subset, list(sv, str2lang(cond)))
    }),
    levs
  )
}

# Group arguments for a surveycore call: NULL or c(g1, g2) as symbols.
parity_group_arg <- function(spec) {
  if (length(spec$group) == 0L) {
    return(NULL)
  }
  rlang::expr(c(!!!rlang::syms(spec$group)))
}

# The surveycore-side key in survey's format.
parity_key <- function(
  res,
  spec,
  whole_key = "all",
  level_col = NULL,
  level_prefix = NULL
) {
  g <- if (length(spec$group)) {
    do.call(
      paste,
      c(
        lapply(spec$group, function(cc) {
          as.character(res[[cc]])
        }),
        sep = "."
      )
    )
  } else {
    NULL
  }
  lv <- if (!is.null(level_col)) {
    paste0(level_prefix, as.character(res[[level_col]]))
  } else {
    NULL
  }
  if (is.null(g) && is.null(lv)) {
    return(rep(whole_key, nrow(res)))
  }
  if (is.null(g)) {
    return(lv)
  }
  if (is.null(lv)) {
    return(g)
  }
  paste0(g, ":", lv)
}

# ---------------------------------------------------------------------------
# Family runner
# ---------------------------------------------------------------------------

# A plan row: design key, subset key, variant name. The family supplies
# f_sc(pair, spec, v) and f_sv(pair, spec, v), where v is the variant list
# (it carries at least $name and $edge). Lonely rows set
# options(survey.lonely.psu) around both calls.
parity_run <- function(
  family,
  fun,
  plan,
  variants,
  f_sc,
  f_sv,
  df = parity_frame()
) {
  cache <- new.env()
  get_pair <- function(design, wcol, small) {
    id <- paste(design, wcol, small)
    if (is.null(cache[[id]])) {
      dfx <- if (small) df[parity_small_rows(df), , drop = FALSE] else df
      cache[[id]] <- if (startsWith(design, "LONELY_")) {
        tryCatch(
          parity_lonely_design(parity_lonely_frame(dfx)),
          error = function(e) list(error = conditionMessage(e))
        )
      } else {
        parity_try_design(design, df = dfx, wcol = wcol)
      }
    }
    cache[[id]]
  }
  out <- vector("list", nrow(plan))
  for (i in seq_len(nrow(plan))) {
    v <- variants[[plan$variant[i]]]
    design <- plan$design[i]
    pair <- get_pair(
      design,
      if (is.null(v$wcol)) "wt" else v$wcol,
      isTRUE(v$small)
    )
    spec <- parity_subset_spec(plan$subset[i])
    if (!is.null(v$group_var) && length(spec$group)) {
      spec$group[spec$group == "g1"] <- v$group_var
    }
    lonely <- if (startsWith(design, "LONELY_")) {
      sub("LONELY_", "", design)
    } else if (!is.null(plan$lonely) && !is.na(plan$lonely[i])) {
      plan$lonely[i]
    } else {
      NA_character_
    }
    old <- options(
      survey.lonely.psu = if (is.na(lonely)) "remove" else lonely
    )
    res <- if (!is.null(pair$error)) {
      data.frame(
        output = "all",
        diff = NA_real_,
        status = "design_error",
        detail = pair$error,
        warnings = ""
      )
    } else {
      p2 <- tryCatch(parity_apply_domain(pair, spec), error = function(e) e)
      if (inherits(p2, "error")) {
        data.frame(
          output = "all",
          diff = NA_real_,
          status = "domain_error",
          detail = conditionMessage(p2),
          warnings = ""
        )
      } else {
        parity_cell(
          p2,
          function(p) f_sc(p, spec, v),
          function(p) f_sv(p, spec, v)
        )
      }
    }
    options(old)
    out[[i]] <- cbind(
      data.frame(
        family = family,
        fun = fun,
        variant = v$name,
        design = design,
        subset = plan$subset[i],
        edge = v$edge,
        lonely = lonely,
        note = if (is.null(pair$note)) "" else pair$note
      ),
      res
    )
  }
  do.call(rbind, out)
}

# Standard plan: every design x every subset for the default variant, the
# edge variants on EDGE_DESIGNS x (whole, grp1), the option variants on
# OPTION_DESIGNS x (whole, grp1, dom_col), and the lonely block.
EDGE_DESIGNS <- c("T_sc", "R_JK1_mse", "TP_approx", "NP_wt", "CAL_lin")
OPTION_DESIGNS <- c(
  "T_sc",
  "T_wt",
  "R_BRR_mse",
  "R_JK1_nomse",
  "TP_approx",
  "NP_wt",
  "NP_boot",
  "CAL_lin"
)

parity_plan <- function(variants) {
  grid <- expand.grid(
    design = parity_design_keys(),
    subset = SUBSET_KEYS,
    variant = "default",
    stringsAsFactors = FALSE
  )
  vnames <- names(variants)
  edges <- vnames[vapply(variants, function(v) v$kind == "edge", NA)]
  opts <- vnames[vapply(variants, function(v) v$kind == "option", NA)]
  e <- expand.grid(
    design = EDGE_DESIGNS,
    subset = c("whole", "grp1"),
    variant = edges,
    stringsAsFactors = FALSE
  )
  o <- expand.grid(
    design = OPTION_DESIGNS,
    subset = c("whole", "grp1", "dom_col"),
    variant = opts,
    stringsAsFactors = FALSE
  )
  l <- expand.grid(
    design = paste0("LONELY_", LONELY_OPTS),
    subset = c("whole", "grp1", "dom_col"),
    variant = "default",
    stringsAsFactors = FALSE
  )
  # A lonely PSU inside a domain, on the ordinary T_sc design.
  ld <- data.frame(
    design = "T_sc",
    subset = "dom_lonely",
    variant = "default",
    lonely = LONELY_OPTS
  )
  plan <- rbind(grid, e, o, l)
  plan$lonely <- NA_character_
  rbind(plan, ld)
}

parity_env <- function() {
  c(
    commit = system("git rev-parse --short HEAD", intern = TRUE),
    R = paste(R.version$major, R.version$minor, sep = "."),
    survey = as.character(utils::packageVersion("survey")),
    surveycore = as.character(utils::packageVersion("surveycore")),
    surveytidy = if (requireNamespace("surveytidy", quietly = TRUE)) {
      as.character(utils::packageVersion("surveytidy"))
    } else {
      "not installed"
    }
  )
}
