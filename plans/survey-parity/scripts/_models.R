# Shared code for the model families: glm.R, diffs.R, ttest.R, anova.R.
#
# It sources _harness.R and wraps it. It does not edit the harness. Two things
# are added:
#
# 1. A "long" result shape. A family function returns a data frame with the
#    columns output, key, value and err. One row is one number. This lets one
#    cell compare outputs of different shapes (a coefficient table, a vcov
#    matrix, a scalar AIC) in one pass. parity_compare() is wrapped so that a
#    long frame goes to models_compare_long() and a standard frame goes to the
#    harness comparator unchanged.
# 2. Plan helpers, rows for cells that do not apply, and root-cause labels for
#    the known causes K1 to K7 (written into the note column).

source("plans/survey-parity/scripts/_harness.R")

# The models frame: the parity frame plus a count outcome and a two-level
# grouping column with NA values.
models_frame <- function() {
  df <- parity_frame()
  df$ycount <- round(abs(df$y1) / 10)
  set.seed(77L)
  df$g2na <- df$g2
  df$g2na[sample.int(nrow(df), 30L)] <- NA
  df
}

MODELS_TOL <- c(
  est = 1e-10,
  coef = 1e-10,
  se = 1e-8,
  var = 1e-8,
  ci_low = 1e-6,
  ci_high = 1e-6,
  df = 0,
  ddf = 0,
  df_resid = 0,
  stat = 1e-8,
  p = 1e-8,
  n = 0,
  vcov = 1e-8,
  deff = 1e-8,
  pred_link = 1e-10,
  pred_resp = 1e-10,
  pred_link_se = 1e-8,
  pred_resp_se = 1e-8,
  pct_change = 1e-10,
  mean = 1e-10
)

# One long row set. `value` is coerced to numeric.
lng <- function(output, key, value) {
  value <- as.numeric(value)
  if (length(key) == 1L && length(value) > 1L) {
    key <- paste0(key, seq_along(value))
  }
  data.frame(
    output = output,
    key = as.character(key),
    value = value,
    err = NA_character_,
    stringsAsFactors = FALSE
  )
}

# Evaluates `expr` (which returns a long frame). An error becomes one row with
# the condition class and message in `err`, so one failing output does not
# remove the others from the cell.
lng_try <- function(output, expr) {
  tryCatch(
    expr,
    error = function(e) {
      data.frame(
        output = output,
        key = "all",
        value = NA_real_,
        err = paste(
          class(e)[1L],
          substr(
            gsub("\\s+", " ", conditionMessage(e)),
            1L,
            110L
          )
        ),
        stringsAsFactors = FALSE
      )
    }
  )
}

# A vcov matrix as long rows keyed "row|col".
lng_vcov <- function(V) {
  k <- outer(rownames(V), colnames(V), paste, sep = "|")
  lng("vcov", as.vector(k), as.vector(V))
}

.harness_compare <- parity_compare

models_compare_long <- function(sc, sv) {
  outs <- unique(c(sc$output, sv$output))
  rows <- lapply(outs, function(o) {
    a <- sc[sc$output == o, , drop = FALSE]
    b <- sv[sv$output == o, , drop = FALSE]
    mk <- function(diff, status, detail) {
      data.frame(output = o, diff = diff, status = status, detail = detail)
    }
    if (nrow(a) == 0L) {
      return(mk(NA_real_, "sv_only", "output has no surveycore counterpart"))
    }
    if (nrow(b) == 0L) {
      return(mk(NA_real_, "sc_only", "output has no survey counterpart"))
    }
    ea <- any(!is.na(a$err))
    eb <- any(!is.na(b$err))
    if (ea || eb) {
      st <- if (ea && eb) {
        "both_error"
      } else if (ea) {
        "sc_error"
      } else {
        "sv_error"
      }
      det <- paste0(
        if (ea) paste0("sc:", a$err[!is.na(a$err)][1L]),
        if (eb) paste0(" sv:", b$err[!is.na(b$err)][1L])
      )
      return(mk(NA_real_, st, det))
    }
    if (!setequal(a$key, b$key) || nrow(a) != nrow(b)) {
      return(mk(
        Inf,
        "differs",
        paste0(
          "rows sc=[",
          paste(a$key, collapse = ","),
          "] sv=[",
          paste(b$key, collapse = ","),
          "]"
        )
      ))
    }
    b <- b[match(a$key, b$key), , drop = FALSE]
    d <- parity_diff(a$value, b$value)
    tol <- if (o %in% names(MODELS_TOL)) MODELS_TOL[[o]] else 1e-8
    ok <- is.finite(d) && d <= max(tol, 1e-14)
    mk(
      d,
      if (ok) "agrees" else "differs",
      if (ok) {
        ""
      } else {
        substr(
          paste0(
            "sc=",
            paste(signif(a$value, 8), collapse = ","),
            " sv=",
            paste(signif(b$value, 8), collapse = ",")
          ),
          1L,
          400L
        )
      }
    )
  })
  do.call(rbind, rows)
}

# Replaces the harness comparator in this session only. parity_cell() looks
# the name up in the global environment, so it reaches this wrapper.
parity_compare <- function(sc, sv, outputs = NULL) {
  if ("value" %in% names(sc) && "value" %in% names(sv)) {
    return(models_compare_long(sc, sv))
  }
  .harness_compare(sc, sv, outputs)
}

# A plan block: designs x subsets for one variant.
models_block <- function(designs, subsets, variant, lonely = NA_character_) {
  g <- expand.grid(
    design = designs,
    subset = subsets,
    variant = variant,
    stringsAsFactors = FALSE
  )
  g$lonely <- lonely
  g
}

# The lonely-PSU block for one variant.
models_lonely_block <- function(variant, subsets = c("whole", "dom_col")) {
  rbind(
    models_block(paste0("LONELY_", LONELY_OPTS), subsets, variant),
    data.frame(
      design = "T_sc",
      subset = "dom_lonely",
      variant = variant,
      lonely = LONELY_OPTS
    )
  )
}

DOMAIN_SUBSETS <- c(
  "whole",
  "dom_col",
  "dom_filter",
  "dom_one",
  "dom_lonely",
  "dom_dropstrata",
  "dom_empty"
)

# Rows for subsets that do not apply to a function.
models_na_rows <- function(family, fun, subsets, reason) {
  data.frame(
    family = family,
    fun = fun,
    variant = "default",
    design = "*",
    subset = subsets,
    edge = "none",
    lonely = NA_character_,
    note = "",
    output = "all",
    diff = NA_real_,
    status = "not_applicable",
    detail = reason,
    warnings = ""
  )
}

# Appends a known-cause label to the note column of rows that do not agree.
# `rules` is a list of list(cause =, when = function(rows) logical).
models_label <- function(rows, rules) {
  rows$note[is.na(rows$note)] <- ""
  rows$note <- sub("(; )?cause=.*$", "", rows$note)
  lab <- rep("", nrow(rows))
  bad <- rows$status != "agrees"
  for (r in rules) {
    hit <- bad & lab == "" & r$when(rows)
    hit[is.na(hit)] <- FALSE
    lab[hit] <- r$cause
  }
  rows$note <- ifelse(
    lab == "",
    rows$note,
    ifelse(
      rows$note == "",
      paste0("cause=", lab),
      paste0(rows$note, "; cause=", lab)
    )
  )
  rows
}

# The known causes shared by every model family. Family scripts add their
# own rules after these.
models_known_rules <- function() {
  list(
    list(
      cause = "survey refuses the 8-row two-phase design",
      when = function(x) {
        x$status == "design_error" & grepl("zero sampling fraction", x$detail)
      }
    ),
    list(cause = "K6 empty domain", when = function(x) {
      x$subset == "dom_empty"
    }),
    list(cause = "K3 fpc2 weights", when = function(x) {
      x$design == "T_multi_fpc2"
    }),
    list(cause = "K2 twophase strata2", when = function(x) {
      x$design %in%
        c("TP_approx", "TP_simple") &
        x$status == "differs" &
        !x$output %in%
          c("est", "n", "pred_link", "pred_resp", "df", "df_resid", "ddf")
    }),
    list(cause = "K4 NP_boot scale (no survey equivalent)", when = function(x) {
      x$design == "NP_boot" &
        x$status == "differs" &
        !x$output %in% c("est", "n", "df", "ddf", "df_resid")
    }),
    list(cause = "K7 #443 nonprob glm df, fix in progress", when = function(x) {
      startsWith(x$design, "NP_") &
        x$status == "differs" &
        x$output %in% c("df", "ddf", "df_resid", "p", "ci_low", "ci_high")
    })
  )
}

# With PARITY_RELABEL=1 in the environment a family script reads its existing
# result file and only re-applies the cause labels. `run` is a function that
# measures and returns the rows.
models_rows <- function(family, run) {
  if (nzchar(Sys.getenv("PARITY_RELABEL"))) {
    r <- utils::read.csv(
      file.path("plans", "survey-parity", "results", paste0(family, ".csv")),
      stringsAsFactors = FALSE
    )
    r$warnings[is.na(r$warnings)] <- ""
    r$detail[is.na(r$detail)] <- ""
    return(r)
  }
  run()
}

models_write <- function(rows, family) {
  path <- parity_write(rows, family)
  cat(family, ":", nrow(rows), "rows\n")
  print(table(rows$status))
  invisible(path)
}
