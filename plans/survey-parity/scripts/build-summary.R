# Builds the cell inventory from the family results.
#
# Reads plans/survey-parity/results/*.csv (one row per output per cell),
# plans/survey-parity/causes.csv (the root-cause rules) and
# plans/survey-parity/existing-oracle-tests.tsv (the existing test blocks).
# Writes:
#   plans/survey-parity/cells.csv  one row per cell, with status and cause
#   the tables section of plans/survey-parity.md, between the markers
#   <!-- tables:start --> and <!-- tables:end -->
#
# Run from the package root, after the family scripts:
#   Rscript plans/survey-parity/scripts/build-summary.R

root <- file.path("plans", "survey-parity")
files <- list.files(
  file.path(root, "results"),
  pattern = "\\.csv$",
  full.names = TRUE
)
res <- do.call(
  rbind,
  lapply(files, function(f) {
    x <- utils::read.csv(f, stringsAsFactors = FALSE)
    x[c(
      "family",
      "fun",
      "variant",
      "design",
      "subset",
      "edge",
      "lonely",
      "note",
      "output",
      "diff",
      "status",
      "detail",
      "warnings"
    )]
  })
)
res$lonely[is.na(res$lonely)] <- ""
res$detail[is.na(res$detail)] <- ""
res$warnings[is.na(res$warnings)] <- ""
res$note[is.na(res$note)] <- ""
causes <- utils::read.csv(
  file.path(root, "causes.csv"),
  stringsAsFactors = FALSE
)
tests <- utils::read.delim(
  file.path(root, "existing-oracle-tests.tsv"),
  stringsAsFactors = FALSE,
  quote = ""
)

full_match <- function(pat, x) grepl(paste0("^(", pat, ")$"), x)

# First matching cause rule for one result row, or NA.
row_cause <- function(r) {
  for (i in seq_len(nrow(causes))) {
    k <- causes[i, ]
    if (
      full_match(k$family, r$family) &&
        full_match(k$design, r$design) &&
        full_match(k$subset, r$subset) &&
        full_match(k$variant, r$variant) &&
        full_match(k$output, r$output) &&
        grepl(k$detail, r$detail) &&
        grepl(k$note, r$note)
    ) {
      return(k$id)
    }
  }
  NA_character_
}

err_class <- function(detail) {
  m <- regmatches(
    detail,
    regexpr("surveycore_(error|warning)_[a-z_0-9]+", detail)
  )
  if (length(m)) m else "error"
}

fun_of <- function(family, variant) {
  if (family == "methods") {
    base <- c(
      means = "get_means",
      totals = "get_totals",
      freqs = "get_freqs",
      totals_factor = "get_totals",
      ratios = "get_ratios"
    )[[variant]]
    return(paste0(base, ".vcov"))
  }
  NA_character_
}

OPTION_KEYS <- c(
  allvar = "deff|var",
  deff_replace = "deff",
  factor = "factor",
  popsize = "NULL|popsize|size",
  n_weighted = "n_weighted",
  median = "probs",
  tails = "probs",
  listwise = "listwise",
  deff = "deff",
  conf90 = "conf"
)

# Existing test rows that cover a cell.
cover <- function(cell) {
  fn <- if (!is.na(fun_of(cell$family, cell$variant))) {
    fun_of(cell$family, cell$variant)
  } else {
    cell$fun
  }
  t <- tests[tests[[5L]] == fn, , drop = FALSE]
  if (!nrow(t)) {
    return(t)
  }
  dsg <- sub("\\?$", "", sub("\\+REAL:.*$", "", t$design))
  t <- t[
    dsg == cell$design & t$subset == cell$subset & t$edge == cell$edge,
    ,
    drop = FALSE
  ]
  key <- OPTION_KEYS[cell$variant]
  if (!is.na(key) && nrow(t)) {
    t <- t[grepl(key, t$option), , drop = FALSE]
  }
  t
}

cells <- split(
  res,
  interaction(
    res$family,
    res$variant,
    res$design,
    res$subset,
    res$lonely,
    drop = TRUE
  )
)
out <- lapply(cells, function(x) {
  x$cause <- vapply(
    seq_len(nrow(x)),
    function(i) {
      if (x$status[i] %in% c("differs", "sv_error", "both_error")) {
        row_cause(x[i, ])
      } else {
        NA_character_
      }
    },
    ""
  )
  st <- x$status
  cause <- unique(stats::na.omit(x$cause))
  np <- startsWith(x$design[1], "NP_")
  status <- if (any(st %in% c("design_error", "sc_error"))) {
    paste0("X:", err_class(paste(x$detail, collapse = " ")))
  } else if (
    any(st == "both_error") &&
      grepl("sc:surveycore_error", paste(x$detail, collapse = " "))
  ) {
    paste0("X:", err_class(paste(x$detail, collapse = " ")))
  } else if (any(st %in% c("differs", "both_error", "sv_error"))) {
    sev <- causes$status[match(cause, causes$id)]
    if (any(st %in% c("differs")) && any(is.na(x$cause[st == "differs"]))) {
      "D:UNCLASSIFIED"
    } else if (length(cause) && any(sev == "D")) {
      paste0("D:", paste(cause[sev == "D"], collapse = "+"))
    } else if (length(cause) && any(sev == "N")) {
      paste0("N:", paste(cause[sev == "N"], collapse = "+"))
    } else if (any(st == "sv_error") || any(st == "both_error")) {
      "N:SVERR"
    } else {
      paste0("DD:", paste(cause, collapse = "+"))
    }
  } else {
    "A"
  }
  if (np && startsWith(status, "A")) {
    status <- "N:NEAREST_AGREES"
  }
  if (np && startsWith(status, "DD")) {
    status <- sub("^DD", "N", status)
  }
  cv <- cover(x[1, ])
  orc <- cv[cv$kind %in% c("oracle", "partial"), , drop = FALSE]
  gld <- cv[cv$kind == "golden", , drop = FALSE]
  if (status == "A" && nrow(orc)) {
    full <- any(
      grepl("est", orc$outputs) &
        grepl("se", orc$outputs) &
        grepl("ci", orc$outputs) &
        orc$kind == "oracle"
    )
    status <- if (full) "C" else "Cp"
  }
  agree_out <- paste(
    x$output[x$status %in% c("agrees", "by_design")],
    collapse = ","
  )
  diff_out <- paste(unique(x$output[x$status == "differs"]), collapse = ",")
  maxd <- suppressWarnings(max(x$diff[
    x$status == "differs" &
      is.finite(x$diff)
  ]))
  data.frame(
    family = x$family[1],
    fun = x$fun[1],
    variant = x$variant[1],
    edge = x$edge[1],
    design = x$design[1],
    subset = x$subset[1],
    lonely = x$lonely[1],
    status = status,
    outputs_agree = agree_out,
    outputs_differ = diff_out,
    max_rel_diff = if (is.finite(maxd)) signif(maxd, 3) else NA,
    tests = paste(unique(paste0(orc$file, ":", orc$line)), collapse = " "),
    golden = paste(unique(paste0(gld$file, ":", gld$line)), collapse = " "),
    note = paste(
      unique(c(
        x$note[1],
        x$detail[
          x$status %in%
            c("by_design", "sv_error", "both_error", "sc_error", "design_error")
        ]
      )),
      collapse = " | "
    )
  )
})
cells <- do.call(rbind, out)
rownames(cells) <- NULL
cells$note <- substr(gsub("[\r\n]+", " ", cells$note), 1, 300)
utils::write.csv(cells, file.path(root, "cells.csv"), row.names = FALSE)

# ---------------------------------------------------------------------------
# Markdown
# ---------------------------------------------------------------------------

top <- function(s) sub(":.*$", "", s)
STATUS_NAME <- c(
  C = "covered",
  Cp = "partly covered",
  A = "agrees, no test",
  D = "differs",
  DD = "differs by design",
  N = "no survey equivalent",
  X = "not applicable"
)

md <- character()
add <- function(...) assign("md", c(md, ...), envir = globalenv())

counts <- table(factor(top(cells$status), levels = names(STATUS_NAME)))
add(
  "### Status counts, all families",
  "",
  "| Status | Code | Cells |",
  "|---|---|---|"
)
for (s in names(STATUS_NAME)) {
  add(sprintf("| %s | `%s` | %d |", STATUS_NAME[[s]], s, counts[[s]]))
}
add(sprintf("| **total** | | %d |", nrow(cells)), "")

fam_tab <- table(
  cells$fun,
  factor(top(cells$status), levels = names(STATUS_NAME))
)
add(
  "### Status counts per function",
  "",
  paste0("| Function | ", paste(names(STATUS_NAME), collapse = " | "), " |"),
  paste0("|---|", paste(rep("---", length(STATUS_NAME)), collapse = "|"), "|")
)
for (f in rownames(fam_tab)) {
  add(paste0("| `", f, "` | ", paste(fam_tab[f, ], collapse = " | "), " |"))
}
add("")

short <- function(s) {
  s <- sub("^X:surveycore_error_", "X:", s)
  s <- sub("^X:surveycore_warning_", "X:", s)
  s
}

subsets <- c(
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

for (fam in unique(cells$family)) {
  cf <- cells[cells$family == fam, ]
  for (fn in unique(cf$fun)) {
    cfn <- cf[cf$fun == fn, ]
    add(paste0("### `", fn, "` (", fam, ")"), "")
    # Default-variant grid.
    dflt <- cfn[cfn$lonely == "" & !startsWith(cfn$design, "LONELY_"), ]
    for (v in unique(dflt$variant)) {
      g <- dflt[dflt$variant == v, ]
      subs <- intersect(subsets, unique(g$subset))
      if (length(unique(g$design)) < 4L) {
        next
      }
      add(
        paste0("Variant `", v, "` (edge `", g$edge[1], "`)."),
        "",
        paste0("| Design | ", paste(subs, collapse = " | "), " |"),
        paste0("|---|", paste(rep("---", length(subs)), collapse = "|"), "|")
      )
      for (d in unique(g$design)) {
        row <- vapply(
          subs,
          function(s) {
            z <- g$status[g$design == d & g$subset == s]
            if (length(z)) short(z[1]) else ""
          },
          ""
        )
        add(paste0("| ", d, " | ", paste(row, collapse = " | "), " |"))
      }
      add("")
    }
    # Small variants (edge and option rows on a few designs).
    small <- dflt[
      !dflt$variant %in%
        unique(dflt$variant[
          ave(seq_len(nrow(dflt)), dflt$variant, FUN = function(i) {
            length(unique(dflt$design[i]))
          }) >=
            4L
        ]),
    ]
    if (nrow(small)) {
      add(
        "Edge and option variants.",
        "",
        "| Variant | Edge | Design | Subset | Status |",
        "|---|---|---|---|---|"
      )
      for (i in seq_len(nrow(small))) {
        add(sprintf(
          "| %s | %s | %s | %s | %s |",
          small$variant[i],
          small$edge[i],
          small$design[i],
          small$subset[i],
          short(small$status[i])
        ))
      }
      add("")
    }
    lon <- cfn[cfn$lonely != "", ]
    if (nrow(lon)) {
      add(
        "Lonely PSU (`options(survey.lonely.psu)` set on both sides).",
        "",
        "| Option | Design | Subset | Status |",
        "|---|---|---|---|"
      )
      for (i in seq_len(nrow(lon))) {
        add(sprintf(
          "| %s | %s | %s | %s |",
          lon$lonely[i],
          lon$design[i],
          lon$subset[i],
          short(lon$status[i])
        ))
      }
      add("")
    }
  }
}

doc <- file.path("plans", "survey-parity.md")
if (file.exists(doc)) {
  txt <- readLines(doc, warn = FALSE)
  a <- grep("<!-- tables:start -->", txt, fixed = TRUE)
  b <- grep("<!-- tables:end -->", txt, fixed = TRUE)
  if (length(a) == 1L && length(b) == 1L && b > a) {
    txt <- c(txt[seq_len(a)], md, txt[b:length(txt)])
    writeLines(txt, doc)
  }
}
writeLines(md, file.path(root, "tables.md"))
cat(nrow(cells), "cells\n")
print(counts)
cat("unclassified:", sum(cells$status == "D:UNCLASSIFIED"), "\n")
