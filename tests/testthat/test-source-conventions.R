# tests/testthat/test-source-conventions.R
#
# Machine checks for the prose rules in .claude/rules/code-style.md,
# .claude/rules/r-package-conventions.md and
# .claude/rules/testing-standards.md. Each block parses the source with
# parse() and utils::getParseData(), so text inside strings and comments
# cannot cause a false match. Every failure message names the offending
# file:line.
#
# The blocks read R/, tests/testthat/ and plans/error-messages.md from the
# source tree. An installed-package run (R CMD check) has no R/ directory,
# so there every block skips.
#
# Rules:
#   a. every cli_abort() / cli_warn() call has `class =`
#   b1. each literal class starts with surveycore_error_ (abort) or
#       surveycore_warning_ (warn)
#   b2. each literal class appears in plans/error-messages.md
#   c. no bare stop(), warning(), base::stop() or base::warning() in R/
#   d. no @importFrom tag and no globalVariables() call in R/
#   e. no string class test (inherits(), is()) on a surveycore S7 class
#   f. no describe() in tests/testthat/
#   g. no recorded condition in tests/testthat/_snaps/ names an internal
#      helper as its call
#   h1. each class in plans/error-messages.md is a string literal in R/
#   h2. each class in plans/error-messages.md is the `class =` of an
#       expect_error(), expect_warning() or expect_condition() call in
#       tests/testthat/

# ---------------------------------------------------------------------------
# Helpers (used in this file only)
# ---------------------------------------------------------------------------

# Package root, relative to the testthat working directory.
.src_root <- function() {
  testthat::test_path("..", "..")
}

# Skips the block when the source tree is absent (installed-package run).
.skip_without_sources <- function() {
  root <- .src_root()
  testthat::skip_if_not(
    file.exists(file.path(root, "DESCRIPTION")) &&
      length(list.files(file.path(root, "R"), pattern = "\\.R$")) > 0L,
    "R/ sources are not available (installed-package run)."
  )
}

# Parses every top-level .R file in `rel_dir` (relative to the package
# root). Returns a list with one element per file: `label` (the path used in
# failure messages) and `pd` (the getParseData() frame, with text).
#
# `pattern`, when given, keeps only the files whose text contains it. A call
# to `fn()` always has the text `fn` in its file, so a rule that looks for
# one function name can skip the parse of every other file. Parsing all of
# tests/testthat/ took 13 s; the text scan takes well under 1 s.
#
# The result for a whole directory is cached for the file run, because five
# blocks read R/.
.parse_source_dir <- local({
  cache <- list()
  function(rel_dir, pattern = NULL) {
    key <- paste0(rel_dir, "\r", if (is.null(pattern)) "" else pattern)
    if (!is.null(cache[[key]])) {
      return(cache[[key]])
    }
    dir <- file.path(.src_root(), rel_dir)
    files <- sort(list.files(dir, pattern = "\\.[Rr]$", full.names = TRUE))
    if (!is.null(pattern)) {
      has_text <- vapply(
        files,
        function(f) {
          any(grepl(pattern, readLines(f, encoding = "UTF-8", warn = FALSE)))
        },
        logical(1)
      )
      files <- files[has_text]
    }
    parsed <- lapply(files, function(f) {
      exprs <- parse(f, keep.source = TRUE, encoding = "UTF-8")
      list(
        label = paste0(rel_dir, "/", basename(f)),
        pd = utils::getParseData(exprs, includeText = TRUE)
      )
    })
    cache[[key]] <<- parsed
    parsed
  }
})

# Finds every call to a function in `fns`, written bare or as `pkg::fn`.
# Returns a data frame with one row per call: `where` (file:line), `fn`,
# `pkg` (NA when bare) and `call` (the parsed call as a language object).
.find_calls <- function(parsed, fns) {
  rows <- lapply(parsed, function(src) {
    pd <- src$pd
    hits <- pd[pd$token == "SYMBOL_FUNCTION_CALL" & pd$text %in% fns, ]
    lapply(seq_len(nrow(hits)), function(i) {
      fn_expr <- hits$parent[[i]]
      call_id <- pd$parent[pd$id == fn_expr]
      pkg <- pd$text[pd$parent == fn_expr & pd$token == "SYMBOL_PACKAGE"]
      list(
        where = paste0(src$label, ":", hits$line1[[i]]),
        fn = hits$text[[i]],
        pkg = if (length(pkg) == 0L) NA_character_ else pkg[[1L]],
        call = str2lang(utils::getParseText(pd, call_id))
      )
    })
  })
  rows <- unlist(rows, recursive = FALSE)
  data.frame(
    where = vapply(rows, `[[`, character(1), "where"),
    fn = vapply(rows, `[[`, character(1), "fn"),
    pkg = vapply(rows, `[[`, character(1), "pkg"),
    call = I(lapply(rows, `[[`, "call"))
  )
}

# The value of argument `name` in `call`, or position `pos` among the
# unnamed arguments when `name` is absent. NULL when neither is present.
.call_arg <- function(call, name, pos = NULL) {
  args <- as.list(call)[-1L]
  arg_names <- names(args)
  if (is.null(arg_names)) {
    arg_names <- rep("", length(args))
  }
  if (name %in% arg_names) {
    return(args[[which(arg_names == name)[[1L]]]])
  }
  unnamed <- args[arg_names == ""]
  if (!is.null(pos) && length(unnamed) >= pos) {
    return(unnamed[[pos]])
  }
  NULL
}

# The string literals in an argument value: a single string, or c() of
# strings. NULL when the value is built at run time (glue, paste0(), a
# variable).
.literal_strings <- function(value) {
  if (is.character(value)) {
    return(value)
  }
  if (is.call(value) && identical(value[[1L]], as.name("c"))) {
    parts <- as.list(value)[-1L]
    if (length(parts) > 0L && all(vapply(parts, is.character, logical(1)))) {
      return(unlist(parts))
    }
  }
  NULL
}

# paste0() that returns character(0) when any input is empty, so a rule
# with no violations builds no message line.
.violation <- function(...) {
  paste0(..., recycle0 = TRUE)
}

# Fails with one line per violation, or passes when there are none.
.expect_no_violations <- function(violations, what) {
  testthat::expect(
    length(violations) == 0L,
    paste0(
      length(violations),
      " ",
      what,
      ":\n",
      paste0("  ", violations, collapse = "\n")
    )
  )
}

# The cli_abort() / cli_warn() calls in R/. Computed once per file run.
.cli_calls <- local({
  cache <- NULL
  function() {
    if (is.null(cache)) {
      cache <<- .find_calls(
        .parse_source_dir("R"),
        c("cli_abort", "cli_warn")
      )
    }
    cache
  }
})

# Literal classes per cli call: a data frame with `where`, `fn` and `class`,
# one row per class string. A call whose class is built at run time gives
# no row; the attribute "n_dynamic" counts those calls. On 2026-12-07 rule b
# skipped 6 of 433 calls: R/survey-collection.R:137 and :180
# (`error_class`), R/update-design.R:19 (paste0()), and R/utils.R:569, :581
# and :589 (`class_none`, `class_multi`). Rule a still checks all 433.
.cli_literal_classes <- function() {
  calls <- .cli_calls()
  out <- list()
  n_dynamic <- 0L
  for (i in seq_len(nrow(calls))) {
    value <- .call_arg(calls$call[[i]], "class")
    if (is.null(value)) {
      next
    }
    classes <- .literal_strings(value)
    if (is.null(classes)) {
      n_dynamic <- n_dynamic + 1L
      next
    }
    out[[length(out) + 1L]] <- data.frame(
      where = calls$where[[i]],
      fn = calls$fn[[i]],
      class = classes
    )
  }
  result <- do.call(rbind, out)
  attr(result, "n_dynamic") <- n_dynamic
  result
}

# The condition classes named in plans/error-messages.md, or NULL when the
# file is absent.
.registered_classes <- function() {
  registry_path <- file.path(.src_root(), "plans", "error-messages.md")
  if (!file.exists(registry_path)) {
    return(NULL)
  }
  registry_text <- readLines(registry_path, encoding = "UTF-8", warn = FALSE)
  unique(unlist(regmatches(
    registry_text,
    gregexpr("surveycore_(error|warning)_[A-Za-z0-9_]+", registry_text)
  )))
}

# Every string constant in a parsed expression, at any depth.
.strings_in <- function(value) {
  if (is.character(value)) {
    return(value)
  }
  if (is.call(value)) {
    return(unlist(lapply(as.list(value), .strings_in)))
  }
  NULL
}

# ---------------------------------------------------------------------------
# a. class = on every cli_abort() / cli_warn()
# ---------------------------------------------------------------------------

test_that("every cli_abort() and cli_warn() call in R/ has a class argument", {
  .skip_without_sources()
  calls <- .cli_calls()
  expect_gt(nrow(calls), 0L)

  has_class <- vapply(
    calls$call,
    function(cl) !is.null(.call_arg(cl, "class")),
    logical(1)
  )
  .expect_no_violations(
    .violation(calls$where[!has_class], " ", calls$fn[!has_class], "()"),
    "cli_abort()/cli_warn() call(s) lack `class =`"
  )
})

# ---------------------------------------------------------------------------
# b. class names follow the prefix rule and are registered
# ---------------------------------------------------------------------------

test_that("each literal condition class in R/ has the prefix for its level", {
  .skip_without_sources()
  classes <- .cli_literal_classes()
  expect_gt(nrow(classes), 0L)

  prefix <- ifelse(
    classes$fn == "cli_abort",
    "surveycore_error_",
    "surveycore_warning_"
  )
  ok <- startsWith(classes$class, prefix)
  .expect_no_violations(
    .violation(
      classes$where[!ok],
      " ",
      classes$fn[!ok],
      "() class \"",
      classes$class[!ok],
      "\" does not start with ",
      prefix[!ok]
    ),
    "condition class(es) with the wrong prefix"
  )
})

test_that("each literal condition class in R/ is in plans/error-messages.md", {
  .skip_without_sources()
  registry_path <- file.path(.src_root(), "plans", "error-messages.md")
  skip_if_not(file.exists(registry_path), "plans/error-messages.md absent.")

  registry_text <- readLines(registry_path, encoding = "UTF-8", warn = FALSE)
  registered <- unique(unlist(regmatches(
    registry_text,
    gregexpr("surveycore_(error|warning)_[A-Za-z0-9_]+", registry_text)
  )))
  expect_gt(length(registered), 0L)

  classes <- .cli_literal_classes()
  ours <- grepl("^surveycore_", classes$class)
  missing <- ours & !classes$class %in% registered
  .expect_no_violations(
    .violation(classes$where[missing], " \"", classes$class[missing], "\""),
    "condition class(es) not listed in plans/error-messages.md"
  )
})

# ---------------------------------------------------------------------------
# c. no bare base-R conditions
# ---------------------------------------------------------------------------

test_that("R/ raises no condition with bare stop() or warning()", {
  .skip_without_sources()
  # Excluded: R/variance-vendored-saddlepoint.R is a port of
  # survey/R/pchisqsum.R (see its ATTRIBUTION header and VENDORED.md); it
  # keeps upstream's style so it stays diffable against the source.
  excluded_files <- "R/variance-vendored-saddlepoint.R"

  calls <- .find_calls(.parse_source_dir("R"), c("stop", "warning"))
  base_r <- is.na(calls$pkg) | calls$pkg == "base"
  file_of <- sub(":[0-9]+$", "", calls$where)
  bad <- base_r & !file_of %in% excluded_files
  .expect_no_violations(
    .violation(
      calls$where[bad],
      " ",
      ifelse(is.na(calls$pkg[bad]), "", .violation(calls$pkg[bad], "::")),
      calls$fn[bad],
      "()"
    ),
    "base-R condition call(s); use cli::cli_abort()/cli_warn() with class ="
  )
})

# ---------------------------------------------------------------------------
# d. no @importFrom, no globalVariables()
# ---------------------------------------------------------------------------

test_that("R/ has no @importFrom tag and no globalVariables() call", {
  .skip_without_sources()
  parsed <- .parse_source_dir("R")

  import_tags <- unlist(lapply(parsed, function(src) {
    pd <- src$pd
    hit <- pd$token == "COMMENT" & grepl("^#'\\s*@importFrom\\b", pd$text)
    .violation(src$label, ":", pd$line1[hit], " @importFrom")
  }))
  gv <- .find_calls(parsed, "globalVariables")

  .expect_no_violations(
    c(import_tags, .violation(gv$where, " globalVariables()")),
    "@importFrom tag(s) or globalVariables() call(s)"
  )
})

# ---------------------------------------------------------------------------
# e. class tests on S7 classes use the class object
# ---------------------------------------------------------------------------

test_that("R/ tests no surveycore S7 class by its name as a string", {
  .skip_without_sources()
  parsed <- .parse_source_dir("R")

  # The S7 class names, read from the first argument of each new_class()
  defs <- .find_calls(parsed, "new_class")
  s7_names <- unlist(lapply(defs$call, function(cl) {
    .literal_strings(.call_arg(cl, "name", pos = 1L))
  }))
  expect_true("survey_taylor" %in% s7_names)

  # inherits(x, what) and methods::is(object, class2)
  tests <- .find_calls(parsed, c("inherits", "is"))
  bad <- vapply(
    seq_len(nrow(tests)),
    function(i) {
      arg <- if (tests$fn[[i]] == "inherits") "what" else "class2"
      what <- .literal_strings(.call_arg(tests$call[[i]], arg, pos = 2L))
      any(sub("^surveycore::", "", what) %in% s7_names)
    },
    logical(1)
  )
  .expect_no_violations(
    .violation(tests$where[bad], " ", tests$fn[bad], "() with a string class"),
    "string class test(s) on S7 classes; use S7::S7_inherits(x, class_obj)"
  )
})

# ---------------------------------------------------------------------------
# f. flat test files
# ---------------------------------------------------------------------------

test_that("tests/testthat/ has no describe() block", {
  .skip_without_sources()
  # This file names describe(), so the text scan always keeps at least it.
  parsed <- .parse_source_dir("tests/testthat", pattern = "describe")
  expect_gt(length(parsed), 0L)

  calls <- .find_calls(parsed, "describe")
  .expect_no_violations(
    .violation(calls$where, " describe()"),
    "describe() call(s); use flat test_that() blocks"
  )
})

# ---------------------------------------------------------------------------
# g. recorded conditions name the function the user called
# ---------------------------------------------------------------------------

# An error a user sees must name the exported function they called, not an
# internal helper (#501). A helper takes `call = rlang::caller_env()` and
# passes it to cli_abort(). The snapshots are the record of what a user
# sees, so a call line such as "Error in `.validate_weights()`:" or
# "Error in `surveycore:::.helper()`:" fails here. This block reads text,
# not R code, so it does not use parse().
test_that("no snapshot names an internal helper as the call", {
  .skip_without_sources()
  snaps <- list.files(
    file.path(.src_root(), "tests", "testthat", "_snaps"),
    pattern = "\\.md$",
    recursive = TRUE,
    full.names = TRUE
  )
  expect_gt(length(snaps), 0L)

  pattern <- "(?i)\\b(error|warning|message) in `(surveycore:::)?\\."
  bad <- unlist(lapply(snaps, function(f) {
    lines <- readLines(f, warn = FALSE, encoding = "UTF-8")
    hit <- grep(pattern, lines, perl = TRUE)
    rel <- sub("^.*_snaps[/\\\\]", "_snaps/", f)
    .violation(rel, ":", hit, " ", trimws(lines[hit]))
  }))
  .expect_no_violations(
    bad,
    paste0(
      "snapshot call line(s) that name an internal helper; give the helper ",
      "`call = rlang::caller_env()` and pass it to cli_abort()"
    )
  )
})

# ---------------------------------------------------------------------------
# h. every listed class is raised and tested
# ---------------------------------------------------------------------------

# Rule b2 runs from R/ to the list. These two blocks run the other way, so a
# change that deletes a check, or the test that asserts it, fails here until
# the list row goes too. Neither block has an allowlist: a class that is
# never raised loses its row, and a class that is raised gets a test.

test_that("each class in plans/error-messages.md is a string literal in R/", {
  .skip_without_sources()
  registered <- .registered_classes()
  skip_if(is.null(registered), "plans/error-messages.md absent.")
  expect_gt(length(registered), 0L)

  # A string literal, not only a cli_abort() class: a helper can take the
  # class as an argument (`class_none = "..."`) and raise it. A class name
  # has no escape, so dropping the quotes is enough.
  in_r <- unlist(lapply(.parse_source_dir("R"), function(src) {
    s <- src$pd$text[src$pd$token == "STR_CONST"]
    substr(s, 2L, nchar(s) - 1L)
  }))
  .expect_no_violations(
    .violation("\"", setdiff(registered, in_r), "\""),
    paste0(
      "class(es) in plans/error-messages.md that no string in R/ names; ",
      "remove the row"
    )
  )
})

test_that("each class in plans/error-messages.md has a class = assertion", {
  .skip_without_sources()
  registered <- .registered_classes()
  skip_if(is.null(registered), "plans/error-messages.md absent.")
  expect_gt(length(registered), 0L)

  # Walks the parsed expressions, not getParseData(): the parse data of all
  # of tests/testthat/ took 30 s on 2026-12-17, the walk 2 s.
  fns <- c("expect_error", "expect_warning", "expect_condition")
  asserted <- character()
  walk <- function(e) {
    if (!is.call(e)) {
      return(invisible())
    }
    fn <- e[[1L]]
    if (is.call(fn) && identical(fn[[1L]], as.name("::"))) {
      fn <- fn[[3L]]
    }
    if (is.name(fn) && as.character(fn) %in% fns) {
      asserted <<- c(asserted, .strings_in(.call_arg(e, "class")))
    }
    for (part in as.list(e)) {
      if (!missing(part)) {
        walk(part)
      }
    }
  }
  files <- list.files(
    file.path(.src_root(), "tests", "testthat"),
    pattern = "\\.[Rr]$",
    full.names = TRUE
  )
  for (f in files) {
    for (e in parse(f, keep.source = FALSE, encoding = "UTF-8")) {
      walk(e)
    }
  }
  expect_gt(length(asserted), 0L)
  .expect_no_violations(
    .violation("\"", setdiff(registered, asserted), "\""),
    paste0(
      "class(es) in plans/error-messages.md with no ",
      "expect_error()/expect_warning()/expect_condition() `class =` ",
      "in tests/testthat/"
    )
  )
})
