# Round-2 second pass: survey_glm(), get_diffs() and get_anova() ideas.
# Sourced after round2-patches.R (and round2-quantiles.R for the rank).
#
# one-QR    stats::glm() for the gaussian identity family runs two IRLS
#           steps that solve the same least-squares problem: with mustart
#           = y, step 1 fits z = y - offset, and step 2 fits the same z
#           again and stops. pr_glm_do() runs glm() with maxit = 1, mutes
#           only glm.fit()'s "did not converge" warning, then sets iter,
#           converged, control and call to what the two-step fit returns.
#           Other families, user start values and maxit < 2 keep glm().
# cov-qr    summary(fit)$cov.unscaled is chol2inv() of the R factor of the
#           fit's QR, named by the pivot. summary.glm() also builds the
#           deviance residuals (residuals.glm(), ifelse()); this skips them.
#           Same numbers bit for bit.
# row-ids   .reg_term_test() compares the row names of the two model frames
#           as character vectors (1e5 strings each). pr_row_ids() compares
#           the stored row names without converting them.
# degf-rank .degf() of a replicate design without the copy of the n x R
#           matrix: the rank route of pr_cell_ranks() (C column norms or
#           the replicate pattern), and inside get_anova() one value per
#           (rows) for the whole call (pr_memo).
#
# Makers return the package functions with the calls swapped in.

pr_glm_do <- function(glm_args) {
  fam <- glm_args$family
  ctl <- glm_args$control
  plain <- identical(fam$family, "gaussian") &&
    identical(fam$link, "identity") && ctl$maxit >= 2L &&
    is.null(glm_args$start) && is.null(glm_args$etastart) &&
    is.null(glm_args$mustart)
  if (!plain) return(do.call(stats::glm, glm_args))
  one <- glm_args
  one$control <- utils::modifyList(ctl, list(maxit = 1L))
  msg <- gettext("glm.fit: algorithm did not converge", domain = "R-stats")
  fit <- withCallingHandlers(
    do.call(stats::glm, one),
    warning = function(w) {
      if (identical(conditionMessage(w), msg)) invokeRestart("muffleWarning")
    }
  )
  if (!isTRUE(fit$converged)) {
    fit$iter <- 2L
    fit$converged <- TRUE
  }
  fit$control <- ctl
  fit$call$control <- ctl
  fit
}

pr_cov_unscaled <- function(fit) {
  Qr <- fit$qr
  p <- fit$rank
  if (is.null(Qr) || p == 0L) return(summary(fit)$cov.unscaled)
  p1 <- seq_len(p)
  coef_p <- fit$coefficients[Qr$pivot[p1]]
  cov <- chol2inv(Qr$qr[p1, p1, drop = FALSE])
  dimnames(cov) <- list(names(coef_p), names(coef_p))
  cov
}

pr_row_ids <- function(mf) {
  rn <- attr(mf, "row.names")
  if (is.integer(rn) && length(rn) == 2L && is.na(rn[[1L]])) {
    return(seq_len(abs(rn[[2L]])))
  }
  rn
}

pr_degf2 <- function(design, rows = .apply_domain(design)) {
  if (isTRUE(pr_memo$on)) {
    for (e in pr_memo$degf) {
      if (identical(e$design, design) && identical(e$rows, rows)) {
        return(e$val)
      }
    }
  }
  val <- if (S7::S7_inherits(design, survey_replicate)) {
    idx <- which(rows)
    r <- pr_cell_ranks(design, idx, rep(1L, length(idx)), 1L)
    max(1, r[[1L]] - 1)
  } else {
    pr_degf(design, rows)
  }
  if (isTRUE(pr_memo$on)) {
    pr_memo$degf <- c(pr_memo$degf, list(list(design = design, rows = rows,
      val = val)))
  }
  val
}

# Swap calls in a function body. `rules` is a list of functions(e) that
# return a replacement call or NULL.
pr_swap_body <- function(f, rules) {
  hits <- integer(length(rules))
  walk <- function(e) {
    if (!is.call(e)) return(e)
    for (k in seq_along(rules)) {
      r <- rules[[k]](e)
      if (!is.null(r)) {
        hits[[k]] <<- hits[[k]] + 1L
        return(r)
      }
    }
    for (i in seq_along(e)) {
      if (is.call(e[[i]])) e[[i]] <- walk(e[[i]])
    }
    e
  }
  body(f) <- walk(body(f))
  attr(f, "hits") <- hits
  f
}
rule_glm_do <- function(e) {
  if (identical(e[[1L]], as.name("do.call")) &&
    identical(e[[2L]], quote(stats::glm))) {
    return(as.call(list(as.name("pr_glm_do"), e[[3L]])))
  }
  NULL
}
rule_cov <- function(e) {
  if (identical(e[[1L]], as.name("$")) && is.call(e[[2L]]) &&
    identical(e[[2L]][[1L]], as.name("summary")) &&
    identical(e[[3L]], as.name("cov.unscaled"))) {
    return(as.call(list(as.name("pr_cov_unscaled"), e[[2L]][[2L]])))
  }
  NULL
}
rule_rownames <- function(e) {
  if (identical(e[[1L]], as.name("rownames")) && is.call(e[[2L]]) &&
    identical(e[[2L]][[1L]], quote(stats::model.frame))) {
    return(as.call(list(as.name("pr_row_ids"), e[[2L]])))
  }
  NULL
}
rule_fit_data <- function(e) {
  if (identical(paste(deparse(e), collapse = ""),
    "fit_data <- design@data[domain_mask, , drop = FALSE]")) {
    return(quote(fit_data <- pr_fit_data(design, domain_mask, formula)))
  }
  NULL
}

# survey_glm() with the fit-columns patch and, optionally, the one-QR fit.
pr_make_survey_glm2 <- function(one_qr = TRUE) {
  rules <- list(rule_fit_data)
  if (one_qr) rules <- c(rules, list(rule_glm_do))
  f <- pr_swap_body(orig$survey_glm, rules)
  stopifnot(all(attr(f, "hits") >= 1L))
  attr(f, "hits") <- NULL
  environment(f) <- sc_ns
  f
}
pr_make_cov <- function(fn) {
  f <- pr_swap_body(sc_ns[[fn]], list(rule_cov))
  stopifnot(attr(f, "hits") >= 1L)
  attr(f, "hits") <- NULL
  environment(f) <- sc_ns
  f
}
pr_make_reg_term_test <- function(cov = TRUE, rowids = TRUE) {
  rules <- list()
  if (cov) rules <- c(rules, list(rule_cov))
  if (rowids) rules <- c(rules, list(rule_rownames))
  f <- pr_swap_body(sc_ns$.reg_term_test, rules)
  stopifnot(all(attr(f, "hits") >= 1L))
  attr(f, "hits") <- NULL
  environment(f) <- sc_ns
  f
}
# get_anova()'s sequential loop with the memo of round2-patches.R plus the
# degf memo.
pr_anova_sequential2 <- function(model, method, test, null, tolerance,
  call) {
  pr_memo$on <- TRUE
  pr_memo$store <- list()
  pr_memo$degf <- list()
  on.exit({
    pr_memo$on <- FALSE
    pr_memo$store <- list()
    pr_memo$degf <- list()
  })
  orig$anova_sequential(model, method, test, null, tolerance, call)
}
for (fn in c("pr_glm_do", "pr_cov_unscaled", "pr_row_ids", "pr_degf2",
  "pr_anova_sequential2")) {
  environment(.GlobalEnv[[fn]]) <- sc_ns
}
