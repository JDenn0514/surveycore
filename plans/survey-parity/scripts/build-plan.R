# Builds the phase 2 test plan from cells.csv and routes.md.
#
# Each measured cell goes to one of two groups:
#   direct:<id>  a planned test asserts this cell against `survey` (or, for a
#                cell with no survey equivalent, against surveycore's
#                documented value);
#   shared:<id>  a planned test of the shared code that this cell reaches
#                covers it (the route map in routes.md says which code is
#                shared).
# Cells that surveycore refuses by design (X) are left out of the plan:
# the existing error-class tests cover them.
#
# Writes plans/survey-parity/test-plan.csv (one row per planned test), adds
# the plan columns to plans/survey-parity/cells.csv (route, group, test, and
# whether a golden test can store the cell), and the markdown between the
# `plan:start` and `plan:end` markers of plans/survey-parity.md.
#
# Run from the package root, after build-summary.R:
#   Rscript plans/survey-parity/scripts/build-plan.R

root <- file.path("plans", "survey-parity")
cells <- utils::read.csv(file.path(root, "cells.csv"), stringsAsFactors = FALSE)
causes <- utils::read.csv(
  file.path(root, "causes.csv"),
  stringsAsFactors = FALSE
)
cells$lonely[is.na(cells$lonely)] <- ""

# ---------------------------------------------------------------------------
# Routes and representative designs
# ---------------------------------------------------------------------------

route_of <- function(d) {
  ifelse(
    startsWith(d, "CAL_"),
    "R2",
    ifelse(
      startsWith(d, "R_"),
      "R3",
      ifelse(
        startsWith(d, "TP_"),
        "R4",
        ifelse(d == "NP_wt", "R5", ifelse(startsWith(d, "NP_"), "R6", "R1"))
      )
    )
  )
}
ROUTE_NAME <- c(
  R1 = "Taylor",
  R2 = "Taylor, calibrated",
  R3 = "replicate",
  R4 = "two-phase",
  R5 = "nonprob, no replicate weights",
  R6 = "nonprob, replicate weights"
)
REP <- c(
  R1 = "T_sc",
  R2 = "CAL_lin",
  R3 = "R_JK1_mse",
  R4 = "TP_full",
  R5 = "NP_wt",
  R6 = "NP_JK1"
)
cells$route <- route_of(cells$design)
cells$is_rep <- cells$design == REP[cells$route]

# The subsets each function's own cell code handles (the domain mask inside
# its influence or replicate loop): one function-route test asserts them.
OWN_SUBSETS <- c("whole", "dom_col", "grp1")
# The subsets the shared helpers handle (.apply_domain(),
# .build_group_combos()): the get_means() and get_totals() route tests
# assert them once.
SHARED_SUBSETS <- c(
  "dom_filter",
  "grp2",
  "grp_dom",
  "dom_dropstrata",
  "dom_lonely"
)
# Subsets with their own code in each function.
EDGE_SUBSETS <- c("dom_empty", "dom_one", "grp_single")

# Families whose route tests are the shared-engine tests.
ENGINE_FAMILIES <- c("means", "totals")
# Model families: survey_glm() variance routes; get_diffs(), get_t_test(),
# get_pairwise() and get_anova() add df, n and contrast code per route.
MODEL_FAMILIES <- c("glm", "diffs", "ttest", "anova")

# Variants handled by shared code, and the test that covers them.
SHARED_VARIANTS <- list(
  conf90 = c(
    fams = "totals|freqs|ratios|variance|covariance",
    test = "OPT-means-conf90"
  ),
  labelled = c(fams = ".*", test = "EDGE-means-labelled"),
  na_group = c(
    fams = "totals|freqs|ratios|quantiles|variance|covariance|corr|effective_n",
    test = "EDGE-means-na_group"
  )
)

fun_key <- function(fam, fun) {
  ifelse(
    fam == "ttest" & fun == "get_pairwise",
    "pairwise",
    ifelse(fam == "anova" & fun == "anova.survey_glm_fit", "anova_fit", fam)
  )
}
cells$fkey <- fun_key(cells$family, cells$fun)

# ---------------------------------------------------------------------------
# Assign each cell
# ---------------------------------------------------------------------------

engine_id <- function(d, lonely) {
  if (nzchar(lonely)) {
    return(paste0("SE-LONELY-", lonely))
  }
  if (startsWith(d, "R_")) {
    return(paste0("SE-", sub("_(mse|nomse)$", "", d)))
  }
  paste0("SE-", d)
}

assign_cell <- function(c) {
  st <- c$status
  if (startsWith(st, "X:")) {
    return("excluded")
  }
  default <- c$variant %in%
    c("default", "means", "totals", "freqs", "ratios", "totals_factor") ||
    c$family == "methods"
  # Engine tests: get_means() and get_totals() on every design.
  if (c$family %in% ENGINE_FAMILIES && default && c$subset == "whole") {
    return(paste0("direct:", engine_id(c$design, c$lonely)))
  }
  if (nzchar(c$lonely)) {
    return(paste0("shared:", engine_id(c$design, c$lonely)))
  }
  if (c$subset %in% EDGE_SUBSETS) {
    if (!c$is_rep && c$design != "TP_approx") {
      return(paste0("shared:", engine_id(c$design, "")))
    }
    return(paste0("direct:EDGE-", c$fkey, "-", c$subset))
  }
  if (!default) {
    # Options and edges: asserted on the representative designs (and on
    # TP_approx, where the edge runs measured two-phase); on other designs
    # the engine test covers them.
    if (!c$is_rep && c$design != "TP_approx") {
      return(paste0("shared:", engine_id(c$design, "")))
    }
    for (v in names(SHARED_VARIANTS)) {
      sv <- SHARED_VARIANTS[[v]]
      if (c$variant == v && grepl(paste0("^(", sv[["fams"]], ")$"), c$family)) {
        return(paste0("shared:", sv[["test"]]))
      }
    }
    kind <- if (c$edge %in% c("none", "conf90")) "OPT" else "EDGE"
    if (c$family == "methods") {
      kind <- "METH"
    }
    return(paste0("direct:", kind, "-", c$fkey, "-", c$variant))
  }
  if (c$family == "methods") {
    # One test per result type, over the six representative designs.
    if (c$is_rep) {
      return(paste0("direct:METH-", c$variant))
    }
    return(paste0("shared:", engine_id(c$design, "")))
  }
  if (c$subset %in% SHARED_SUBSETS) {
    if (c$family %in% ENGINE_FAMILIES && c$is_rep) {
      return(paste0("direct:FN-", c$fkey, "-", c$route))
    }
    return(paste0("shared:FN-means-", c$route))
  }
  # Own subsets on the representative design: the function-route test.
  if (c$is_rep) {
    if (c$fkey == "pairwise" && c$route != "R1") {
      return(paste0("shared:FN-ttest-", c$route))
    }
    if (c$fkey == "effective_n" && !c$route %in% c("R1", "R4")) {
      return("shared:FN-effective_n-R1")
    }
    return(paste0("direct:FN-", c$fkey, "-", c$route))
  }
  # Own subsets on other designs: the engine test covers the variance; the
  # function's own code is the same lines as on the representative design.
  # survey_glm() has its own copy of the replicate mse rule.
  if (c$family %in% MODEL_FAMILIES && c$design == "R_JK1_nomse") {
    return(paste0("direct:FN-", c$fkey, "-R3-nomse"))
  }
  if (c$family %in% ENGINE_FAMILIES) {
    return(paste0("shared:", engine_id(c$design, "")))
  }
  paste0("shared:", engine_id(c$design, ""))
}
cells$plan <- vapply(
  seq_len(nrow(cells)),
  function(i) {
    assign_cell(cells[i, ])
  },
  ""
)
cells$group <- sub(":.*$", "", cells$plan)
cells$test <- sub("^[a-z]+:", "", cells$plan)

# Golden: a stored value is safe to store when it is already checked
# against survey (or the nearest reference). D cells wait for their fix.
GOLDEN_OK <- function(st) {
  st %in%
    c("A", "C", "Cp") |
    startsWith(st, "N:NEAREST_AGREES") |
    startsWith(st, "DD:")
}
cells$golden_ok <- GOLDEN_OK(cells$status)
cells$golden_wait <- startsWith(cells$status, "D:")
# A differing cell whose estimate, SE and CI agree: a golden test can store
# those outputs now and the rest after the fix.
CORE <- c("est", "se", "var", "ci_low", "ci_high", "coef", "vcov", "stat", "p")
cells$golden_core <- cells$golden_wait &
  vapply(
    strsplit(
      ifelse(is.na(cells$outputs_differ), "", cells$outputs_differ),
      ","
    ),
    function(o) !any(o %in% CORE),
    TRUE
  )

# ---------------------------------------------------------------------------
# One row per planned test
# ---------------------------------------------------------------------------

issue_of <- function(st) {
  ids <- unlist(strsplit(sub("^[A-Z]+:", "", st), "\\+"))
  iss <- causes$issue[match(ids, causes$id)]
  iss <- iss[!is.na(iss) & nzchar(iss)]
  iss[startsWith(st, "D:")[rep(1, length(iss))]]
}

planned <- cells[cells$group %in% c("direct", "shared"), ]
tests <- split(planned, planned$test)
plan <- do.call(
  rbind,
  lapply(names(tests), function(id) {
    x <- tests[[id]]
    d <- x[x$group == "direct", ]
    s <- x[x$group == "shared", ]
    blockers <- unique(unlist(lapply(
      d$status[startsWith(d$status, "D:")],
      issue_of
    )))
    kind <- sub("-.*$", "", id)
    data.frame(
      id = id,
      kind = kind,
      funs = paste(unique(d$fun), collapse = " "),
      designs = paste(unique(d$design), collapse = " "),
      subsets = paste(unique(d$subset), collapse = " "),
      variants = paste(unique(d$variant), collapse = " "),
      direct_cells = nrow(d),
      shared_cells = nrow(s),
      direct_agree = sum(
        d$status %in% c("A", "C", "Cp") | startsWith(d$status, "N:NEAREST")
      ),
      direct_differ = sum(startsWith(d$status, "D:")),
      direct_noref = sum(
        startsWith(d$status, "N:") &
          !startsWith(d$status, "N:NEAREST")
      ),
      covered_now = sum(d$status == "C"),
      blocked_by = paste(sort(blockers), collapse = " "),
      stringsAsFactors = FALSE
    )
  })
)
# Tests with no direct cell exist only through shared coverage (for example
# SE-LONELY-fail, which the engine refuses): keep the ones with direct cells.
plan <- plan[plan$direct_cells > 0, ]
KIND_ORDER <- c(SE = 1, FN = 2, OPT = 3, EDGE = 4, METH = 5)
plan <- plan[order(KIND_ORDER[plan$kind], plan$id), ]
utils::write.csv(plan, file.path(root, "test-plan.csv"), row.names = FALSE)

# Fast-loop golden subset: one cell per function per route, for the golden
# tests that run in .claude/scripts/test-fast.R. Prefer the representative
# design, the whole sample, the default variant, and a ready cell; else a
# cell whose core outputs agree.
fast_rank <- with(
  cells,
  (!is_rep) *
    8 +
    (subset != "whole") * 4 +
    (!(variant %in% c("default", "means"))) * 2 +
    (!golden_ok) * 1 +
    (!golden_ok & !golden_core) * 16 +
    nzchar(lonely) * 32
)
cells$golden_fast <- FALSE
cand <- which(cells$group != "excluded" & (cells$golden_ok | cells$golden_core))
for (key in unique(paste(cells$fun[cand], cells$route[cand]))) {
  idx <- cand[paste(cells$fun[cand], cells$route[cand]) == key]
  cells$golden_fast[idx[which.min(fast_rank[idx])]] <- TRUE
}

# The plan columns go back into cells.csv (build-summary.R rewrites the
# file without them, so run this script after it).
keep <- setdiff(names(cells), c("is_rep", "fkey", "plan"))
utils::write.csv(cells[keep], file.path(root, "cells.csv"), row.names = FALSE)

# ---------------------------------------------------------------------------
# Markdown
# ---------------------------------------------------------------------------

n_plan <- nrow(plan)
n_cells <- nrow(cells)
n_excl <- sum(cells$group == "excluded")
n_direct <- sum(cells$group == "direct")
n_shared <- sum(cells$group == "shared")
dc <- cells[cells$group == "direct", ]
n_noref <- sum(
  startsWith(dc$status, "N:") &
    !startsWith(dc$status, "N:NEAREST")
)
n_differ <- sum(startsWith(dc$status, "D:"))
n_shared_d <- sum(cells$group == "shared" & startsWith(cells$status, "D:"))
by_kind <- table(factor(plan$kind, levels = names(KIND_ORDER)))
n_blocked <- sum(nzchar(plan$blocked_by))

KIND_NAME <- c(
  SE = "shared engine (get_means and get_totals, one design each)",
  FN = "function route (own cell code: whole, domain, one group)",
  OPT = "function option",
  EDGE = "subset or data edge with own code",
  METH = "result methods (coef, vcov, confint)"
)

md <- c(
  "### Counts",
  "",
  sprintf(
    paste0(
      "- Planned tests: **%d**. %d of them are blocked by an ",
      "open issue: write them after the fix."
    ),
    n_plan,
    n_blocked
  ),
  sprintf(
    paste0(
      "- Measured cells: %d. %d are refusals by design (X) and stay with",
      " the existing error-class tests."
    ),
    n_cells,
    n_excl
  ),
  sprintf("- The planned tests assert %d cells directly.", n_direct),
  sprintf(
    paste0(
      "- The shared tests cover %d more cells: the cell reaches ",
      "the same engine or helper lines as a planned test, and the function ",
      "has no own code for that design or subset. %d of them differ from ",
      "survey today. Most are model cells where one output differs (the ",
      "df of get_diffs(), #458; the AIC() or predict() SE of survey_glm()). ",
      "They count as covered once the issue is fixed."
    ),
    n_shared,
    n_shared_d
  ),
  sprintf(
    paste0(
      "- %d of the direct cells have no survey reference (an ",
      "empty domain, an all-NA outcome, a NaN in survey). Their tests assert ",
      "surveycore's documented value, not an oracle."
    ),
    n_noref
  ),
  sprintf(
    paste0(
      "- %d direct cells differ from survey today. A test that ",
      "holds one is blocked until its issue is fixed; the other outputs of ",
      "the cell can be asserted now."
    ),
    n_differ
  ),
  "",
  "| Kind | Tests | Meaning |",
  "|---|---|---|",
  sprintf(
    "| `%s` | %d | %s |",
    names(by_kind),
    as.integer(by_kind),
    KIND_NAME[names(by_kind)]
  ),
  "",
  "### Needs a test",
  "",
  paste0(
    "One row per planned test. `Direct` cells are the ones the test ",
    "asserts; `shared` cells are the ones it covers through shared code. ",
    "`Agree`, `differ` and `no ref` split the direct cells by status. ",
    "`plans/survey-parity/test-plan.csv` has the same rows, and ",
    "the `test` column of `plans/survey-parity/cells.csv` names the test for ",
    "each cell."
  ),
  "",
  paste0(
    "| Test | Functions | Designs | Subsets | Variants | Direct | Shared",
    " | Agree | Differ | No ref | Blocked by |"
  ),
  "|---|---|---|---|---|---|---|---|---|---|---|"
)
short <- function(s, n = 60) {
  ifelse(nchar(s) > n, paste0(substr(s, 1, n - 3), "..."), s)
}
md <- c(
  md,
  sprintf(
    "| `%s` | %s | %s | %s | %s | %d | %d | %d | %d | %d | %s |",
    plan$id,
    short(plan$funs, 40),
    short(plan$designs),
    short(plan$subsets),
    short(plan$variants),
    plan$direct_cells,
    plan$shared_cells,
    plan$direct_agree,
    plan$direct_differ,
    plan$direct_noref,
    plan$blocked_by
  )
)

# Golden combinations per function.
gf <- split(
  cells[cells$group != "excluded", ],
  cells$fun[cells$group != "excluded"]
)
md <- c(
  md,
  "",
  "### Golden combinations",
  "",
  paste0(
    "Per function: the cells a golden-value test should store. `Ready` ",
    "cells agree with survey or the nearest reference, or differ by a ",
    "recorded design choice, so the stored value is already checked. ",
    "`Wait` cells differ from survey: store them after the fix. `Other` ",
    "cells have no survey equivalent; store them to catch movement, with ",
    "the reason in the test."
  ),
  "",
  paste0(
    "`Core` counts the `Wait` cells whose estimate, SE, CI, statistic ",
    "and p already agree: only `df`, `n`, `deff` or a `survey_glm()` method ",
    "output differs. Store their core outputs now."
  ),
  "",
  paste0(
    "| Function | Ready | Wait | Core | Other | Routes (ready or core) |",
    " Subsets | Variants |"
  ),
  "|---|---|---|---|---|---|---|---|"
)
for (f in names(gf)) {
  x <- gf[[f]]
  md <- c(
    md,
    sprintf(
      "| `%s` | %d | %d | %d | %d | %s | %s | %s |",
      f,
      sum(x$golden_ok),
      sum(x$golden_wait),
      sum(x$golden_core),
      sum(!x$golden_ok & !x$golden_wait),
      paste(sort(unique(x$route[x$golden_ok | x$golden_core])), collapse = " "),
      short(
        paste(unique(x$subset[x$golden_ok | x$golden_core]), collapse = " "),
        70
      ),
      short(
        paste(unique(x$variant[x$golden_ok | x$golden_core]), collapse = " "),
        70
      )
    )
  )
}

# The fast-loop golden cells, one per function and route.
fc <- cells[cells$golden_fast, ]
md <- c(
  md,
  "",
  "### Fast-loop golden cells",
  "",
  paste0(
    "One golden cell per function per route (`golden_fast` in ",
    "`cells.csv`): these golden tests run in `.claude/scripts/test-fast.R`. ",
    "Each entry is `design / subset / variant`; `(core)` marks a cell ",
    "where only the estimate, SE and CI can be stored before the fix. A ",
    "dash means no cell on that route can be stored yet."
  ),
  "",
  "| Function | R1 | R2 | R3 | R4 | R5 | R6 |",
  "|---|---|---|---|---|---|---|"
)
for (f in sort(unique(cells$fun[cells$group != "excluded"]))) {
  ent <- vapply(
    names(ROUTE_NAME),
    function(r) {
      x <- fc[fc$fun == f & fc$route == r, ]
      if (!nrow(x)) {
        return("-")
      }
      paste0(
        x$design[1],
        " / ",
        x$subset[1],
        " / ",
        x$variant[1],
        if (!x$golden_ok[1]) " (core)" else ""
      )
    },
    ""
  )
  md <- c(md, paste0("| `", f, "` | ", paste(ent, collapse = " | "), " |"))
}

doc <- file.path("plans", "survey-parity.md")
lines <- readLines(doc)
a <- grep("<!-- plan:start -->", lines, fixed = TRUE)
b <- grep("<!-- plan:end -->", lines, fixed = TRUE)
if (length(a) == 1L && length(b) == 1L) {
  lines <- c(lines[seq_len(a)], md, lines[b:length(lines)])
  writeLines(lines, doc)
}
cat(
  n_plan,
  "tests;",
  n_direct,
  "direct,",
  n_shared,
  "shared,",
  n_noref,
  "no reference,",
  n_differ,
  "differ,",
  n_excl,
  "excluded\n"
)
print(by_kind)
