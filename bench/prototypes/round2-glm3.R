# Round-2 third pass: survey_glm() and get_anova() ideas. Sourced after
# round2-patches.R and round2-glm2.R. All plain R.
#
# check-on-fit-frame  survey_glm() builds a model frame twice: once in
#           .glm_check_predictor_levels() (drop.unused.levels = TRUE) and
#           once in glm(). pr_glm_checked() runs glm() first and counts the
#           levels on glm's own frame (the same rows). When a predictor has
#           fewer than 2 levels there, or when glm() fails, it calls the
#           package check, which raises surveycore_error_predictor_one_level
#           with the package message. Otherwise glm()'s error is raised
#           again. Order change: on a one-level predictor whose factor
#           still declares 2+ levels, glm.fit() runs before the abort, so a
#           glm.fit() warning (not muted) could come first.
# assign-one-row  term_assign is attr(model.matrix(fit), "assign"), which
#           builds the n x p matrix again. pr_term_assign() builds it from
#           one row of the fit's frame (factors keep their levels). A frame
#           with a character column keeps the package call.
# drop-columns  get_anova()'s reduced model from the full fit: the columns of
#           the full model matrix for the kept terms, the full model frame
#           without the dropped columns, and glm.fit() on them (one QR for
#           the gaussian family, as pr_glm_do()). The glm object is put
#           together as stats::glm() does, and survey_glm() runs with that
#           fit in place of its model frame and glm() call, so every other
#           step (checks, variance, degf, constructor) is the package's.
#           It runs only when: na.action is the default na.omit, the design
#           is Taylor or replicate, every term is a main effect named by a
#           frame column, and the dropped term removes no NA rows of its own
#           (no domain row is complete on the kept variables and incomplete
#           on the full set). Otherwise the package refit runs, and its LRT
#           aborts with surveycore_error_n_mismatch as today.
# light-last  the last reduced model (variance = FALSE) is read by the LRT
#           only for its fit, weights, family and deviance. It is built
#           straight from the drop-columns fit with survey_glm_fit(), with
#           the full model's weights and degf (same rows, so the same
#           values). It falls back to the drop-columns survey_glm() path
#           when the reduced degf would warn.
# dev-one-qr  the LRT deviances of the gaussian identity family: one QR of
#           the full weighted model matrix in term order gives the residual
#           sum of squares of every nested model (the first k columns), so
#           each later deviance is a tail sum. Used only when the QR has no
#           pivot and the reduced matrix is exactly the first k columns.

pr_levels_ok <- function(mf) {
  resp <- attr(attr(mf, "terms"), "response")
  cols <- if (resp > 0L) names(mf)[-resp] else names(mf)
  cols <- cols[!startsWith(cols, "(")]
  for (col in cols) {
    x <- mf[[col]]
    if (!(is.factor(x) || is.character(x))) next
    if (!is.null(attr(x, "contrasts"))) next
    n_levels <- if (is.factor(x)) {
      sum(tabulate(unclass(x), nlevels(x)) > 0L)
    } else {
      length(unique(x[!is.na(x)]))
    }
    if (n_levels < 2L) return(FALSE)
  }
  TRUE
}

pr_glm_checked <- function(glm_args, formula, fit_data, na_action, call) {
  fit <- tryCatch(pr_glm_inject(glm_args), error = function(e) {
    .glm_check_predictor_levels(formula, fit_data, na_action, call = call)
    stop(e)
  })
  if (is.null(fit$model) || !pr_levels_ok(fit$model)) {
    .glm_check_predictor_levels(formula, fit_data, na_action, call = call)
  }
  fit
}

pr_term_assign <- function(fit) {
  if (!is.null(fit[["x"]])) return(as.integer(attr(fit[["x"]], "assign")))
  mf <- fit$model
  if (is.null(mf) || nrow(mf) == 0L ||
    any(vapply(mf, is.character, logical(1L)))) {
    return(as.integer(attr(stats::model.matrix(fit), "assign")))
  }
  mm1 <- stats::model.matrix(fit$terms, mf[1L, , drop = FALSE],
    contrasts.arg = fit$contrasts)
  as.integer(attr(mm1, "assign"))
}

# The fit that survey_glm() uses: the injected drop-columns fit when one is
# set, else pr_glm_do() (one QR for gaussian, else glm()).
pr_inject <- new.env()
pr_inject$fit <- NULL
pr_glm_inject <- function(glm_args) {
  if (!is.null(pr_inject$fit)) {
    f <- pr_inject$fit
    pr_inject$fit <- NULL
    return(f)
  }
  pr_glm_do(glm_args)
}

rule_check_frame <- function(e) {
  if (identical(e[[1L]], as.name(".glm_check_predictor_levels"))) {
    return(quote(invisible(NULL)))
  }
  if (identical(e[[1L]], as.name("do.call")) &&
    identical(e[[2L]], quote(stats::glm))) {
    return(quote(pr_glm_checked(glm_args, formula, fit_data, na.action,
      call = environment())))
  }
  NULL
}
rule_glm_inject <- function(e) {
  if (identical(e[[1L]], as.name("do.call")) &&
    identical(e[[2L]], quote(stats::glm))) {
    return(as.call(list(as.name("pr_glm_inject"), e[[3L]])))
  }
  NULL
}
rule_assign <- function(e) {
  if (identical(e[[1L]], as.name("as.integer")) && is.call(e[[2L]]) &&
    identical(e[[2L]][[1L]], as.name("attr")) &&
    identical(e[[2L]][[3L]], "assign")) {
    return(quote(pr_term_assign(fit)))
  }
  NULL
}

# survey_glm() with the fit columns, one QR, and the third-pass ideas.
pr_make_survey_glm3 <- function(check_frame = TRUE, assign = TRUE) {
  rules <- list(rule_fit_data)
  rules <- c(rules, list(if (check_frame) rule_check_frame else
    rule_glm_inject))
  if (assign) rules <- c(rules, list(rule_assign))
  f <- pr_swap_body(orig$survey_glm, rules)
  stopifnot(all(attr(f, "hits") >= 1L))
  attr(f, "hits") <- NULL
  environment(f) <- sc_ns
  f
}

# The reduced glm object from the full fit, or NULL when the drop-columns
# route does not apply.
pr_drop_fit <- function(model, drop_terms, new_formula) {
  fit <- model@fit_
  design <- model@design
  if (is.null(fit) || is.null(fit$model)) return(NULL)
  # The package refit uses na.omit unless the call holds another function.
  na_raw <- model@call$na.action
  if (is.function(na_raw) && !identical(na_raw, stats::na.omit)) {
    return(NULL)
  }
  na_attr <- attr(fit$model, "na.action")
  if (!is.null(na_attr) && !inherits(na_attr, "omit")) return(NULL)
  if (!(S7::S7_inherits(design, survey_taylor) ||
    S7::S7_inherits(design, survey_replicate))) {
    return(NULL)
  }
  if (!is.null(fit$offset)) return(NULL)
  mf <- fit$model
  mt <- attr(mf, "terms")
  tl <- attr(mt, "term.labels")
  if (any(attr(mt, "order") != 1L) || !all(tl %in% names(mf))) return(NULL)
  pos <- match(drop_terms, tl)
  if (anyNA(pos)) return(NULL)
  mt_red <- stats::drop.terms(mt, pos, keep.response = TRUE)
  tl_red <- attr(mt_red, "term.labels")
  if (!identical(tl_red, attr(stats::terms(new_formula), "term.labels"))) {
    return(NULL)
  }
  # The NA rule: no domain row complete on the kept variables but not on
  # the full set.
  data <- design@data
  dom <- which(.glm_fit_domain(design))
  resp <- all.vars(model@formula[[2L]])
  full_vars <- c(resp, tl)
  red_vars <- c(resp, tl_red)
  cc <- function(vars) {
    Reduce(`&`, lapply(vars, function(v) !is.na(data[[v]][dom])))
  }
  if (any(cc(red_vars) & !cc(full_vars))) return(NULL)
  X <- if (!is.null(fit[["x"]])) fit[["x"]] else stats::model.matrix(fit)
  asg <- attr(X, "assign")
  kept_pos <- setdiff(seq_along(tl), pos)
  keep_col <- asg %in% c(0L, kept_pos)
  X_red <- X[, keep_col, drop = FALSE]
  attr(X_red, "assign") <- match(asg[keep_col], c(0L, kept_pos)) - 1L
  ctr <- attr(X, "contrasts")
  ctr <- ctr[names(ctr) %in% tl_red]
  if (length(ctr) > 0L) attr(X_red, "contrasts") <- ctr
  mf_red <- mf[setdiff(names(mf), tl[pos])]
  attr(mf_red, "terms") <- mt_red
  attr(mf_red, "na.action") <- attr(mf, "na.action")
  fam <- fit$family
  ctl <- fit$control
  y <- fit$y
  w <- as.vector(stats::model.weights(mf))
  one <- identical(fam$family, "gaussian") &&
    identical(fam$link, "identity") && ctl$maxit >= 2L
  msg <- gettext("glm.fit: algorithm did not converge", domain = "R-stats")
  f2 <- withCallingHandlers(
    stats::glm.fit(x = X_red, y = y, weights = w, offset = NULL,
      family = fam, control = if (one) utils::modifyList(ctl,
        list(maxit = 1L)) else ctl,
      intercept = attr(mt_red, "intercept") > 0L),
    warning = function(cnd) {
      if (one && identical(conditionMessage(cnd), msg)) {
        invokeRestart("muffleWarning")
      }
    }
  )
  if (one && !isTRUE(f2$converged)) {
    f2$iter <- 2L
    f2$converged <- TRUE
  }
  f2$model <- mf_red
  f2$na.action <- attr(mf_red, "na.action")
  f2$x <- X_red
  cal <- fit$call
  cal$formula <- new_formula
  structure(c(f2, list(call = cal, formula = new_formula, terms = mt_red,
    data = fit$data, offset = NULL, control = ctl, method = "glm.fit",
    contrasts = attr(X_red, "contrasts"),
    xlevels = stats::.getXlevels(mt_red, mf_red))),
    class = c(f2$class, c("glm", "lm")))
}

pr_refit_hits <- new.env()
pr_refit_reset <- function() {
  pr_refit_hits$drop <- 0L
  pr_refit_hits$light <- 0L
  pr_refit_hits$fallback <- 0L
  pr_refit_hits$nested <- 0L
}
pr_refit_reset()

# .refit_drop_terms() with the drop-columns route (and, optionally, the
# light last model). Falls back to the package refit.
pr_make_refit <- function(light = FALSE) {
  sg <- pr_make_survey_glm3(check_frame = TRUE, assign = TRUE)
  function(model, drop_terms, call, variance = TRUE) {
    drop_rhs <- paste(drop_terms, collapse = " - ")
    new_formula <- stats::update.formula(model@formula,
      stats::as.formula(paste(". ~ . -", drop_rhs)))
    fit2 <- pr_drop_fit(model, drop_terms, new_formula)
    if (is.null(fit2) || anyNA(stats::coef(fit2))) {
      pr_refit_hits$fallback <- pr_refit_hits$fallback + 1L
      return(orig$refit_drop_terms(model, drop_terms, call = call,
        variance = variance))
    }
    p <- length(stats::coef(fit2))
    if (light && !variance && model@degf - (p - 1L) > 0) {
      pr_refit_hits$light <- pr_refit_hits$light + 1L
      cn <- names(stats::coef(fit2))
      return(survey_glm_fit(
        coefficients = stats::coef(fit2),
        vcov = matrix(NA_real_, p, p, dimnames = list(cn, cn)),
        fitted_values = as.numeric(fit2$fitted.values),
        residuals = as.numeric(fit2$residuals),
        weights = model@weights,
        design = model@design,
        degf = model@degf,
        family = as.list(fit2$family),
        formula = new_formula,
        null_deviance = fit2$null.deviance,
        deviance = fit2$deviance,
        df_null = as.numeric(fit2$df.null),
        df_residual = as.numeric(fit2$df.residual),
        converged = isTRUE(fit2$converged),
        fit_ = fit2,
        term_assign = as.integer(attr(fit2[["x"]], "assign"))
      ))
    }
    if (!variance) {
      old_skip <- .surveycore_session$glm_skip_variance
      .surveycore_session$glm_skip_variance <- TRUE
      on.exit(.surveycore_session$glm_skip_variance <- old_skip, add = TRUE)
    }
    family_obj <- if (inherits(model@family, "family")) model@family else
      do.call(stats::family, list(model@family$family,
        link = model@family$link))
    pr_refit_hits$drop <- pr_refit_hits$drop + 1L
    pr_inject$fit <- fit2
    on.exit(pr_inject$fit <- NULL, add = TRUE)
    .with_error_call(
      sg(design = model@design, formula = new_formula, family = family_obj,
        na.action = stats::na.omit, quiet = TRUE),
      call = call
    )
  }
}

# The gaussian LRT deviances from one QR of the full model in term order
# (inside one get_anova() call: pr_memo$on).
pr_glm_fit_weighted3 <- function(x, y, weights, family) {
  if (isTRUE(pr_memo$on) && identical(family$family, "gaussian") &&
    identical(family$link, "identity") && all(is.finite(weights)) &&
    all(weights >= 0) && all(is.finite(x)) && all(is.finite(y))) {
    q <- pr_memo$nested
    k <- ncol(x)
    if (!is.null(q) && k <= q$p && identical(c(y), q$y) &&
      identical(c(weights), q$w) &&
      identical(c(x), c(q$X[, seq_len(k)]))) {
      pr_refit_hits$nested <- pr_refit_hits$nested + 1L
      return(list(deviance = q$tail[[k + 1L]]))
    }
    if (is.null(q) || k > q$p) {
      sw <- sqrt(weights)
      qx <- qr(x * sw, tol = min(1e-07, stats::glm.control()$epsilon / 1000))
      if (qx$rank == k && identical(qx$pivot, seq_len(k))) {
        eff <- qr.qty(qx, y * sw)
        e2 <- eff^2
        # tail[j] = sum of e2[j:n]; the model with the first m columns
        # has RSS tail[m + 1].
        tail <- rev(cumsum(rev(e2)))
        tail <- c(tail, 0)
        pr_memo$nested <- list(p = k, y = c(y), w = c(weights),
          X = unname(x), tail = tail[seq_len(k + 1L)])
        attr(pr_memo$nested$X, "dimnames") <- NULL
        return(list(deviance = tail[[k + 1L]]))
      }
    }
  }
  pr_glm_fit_weighted(x, y, weights, family)
}
pr_anova_sequential3 <- function(model, method, test, null, tolerance,
  call) {
  pr_memo$nested <- NULL
  on.exit(pr_memo$nested <- NULL)
  pr_anova_sequential2(model, method, test, null, tolerance, call)
}

for (fn in c("pr_levels_ok", "pr_glm_checked", "pr_term_assign",
  "pr_glm_inject", "pr_drop_fit", "pr_glm_fit_weighted3",
  "pr_anova_sequential3")) {
  environment(.GlobalEnv[[fn]]) <- sc_ns
}
environment(pr_make_refit) <- sc_ns
orig$refit_drop_terms <- sc_ns$.refit_drop_terms
