# R/glm-anova.R
#
# Design-based ANOVA for `survey_glm_fit` objects. Implements the Rao-Scott
# working-LRT and Wald-F/Chisq tests (cf. survey::anova.svyglm()) using the
# design-based variance already stored on `survey_glm_fit`. Saddlepoint CDFs
# are vendored in `R/variance-vendored-saddlepoint.R`.
#
# Public:
#   get_anova()                  -- user-facing analysis function
#   anova.survey_glm_fit()       -- S3 method, registered in zzz.R
#   print.survey_anova()         -- S3 print method
#
# Internal:
#   .reg_term_test()             -- one-term Rao-Scott / Wald test, with
#                                   .anova_test_labels(),
#                                   .anova_test_columns(),
#                                   .wald_term_stat(), .lrt_term_stat() and
#                                   .lrt_design_effects()
#   .check_same_fit_rows()       -- the n-invariance guard of both paths
#   .abort_lrt_needs_fit()       -- the fit-object guard of both paths
#   .anova_sequential()          -- sequential term drop
#   .anova_compare()             -- nested-model comparison
#   .refit_drop_terms()          -- reduced-model refit helper
#   .refit_from_full()           -- reduced model from the full fit's matrix
#   .refit_drop_route()          -- when .refit_from_full() applies, with
#                                   .refit_route_fit_ok(),
#                                   .refit_route_positions(),
#                                   .refit_route_rows() and
#                                   .refit_rows_come_back()
#   .glm_drop_fit()              -- the reduced glm object
#   .glm_family_object()         -- family object from @family
#   .glm_fit_weighted()          -- LRT deviance refit on survey weights
#   .lrt_one_qr_ok()             -- when that refit is one QR
#   .lrt_deviance()              -- LRT deviance of one fit
#   .anova_check_fits(), .anova_check_mode(), .anova_check_tolerance()
#                                -- the input checks of .get_anova_single()
#   .anova_result_table()        -- the survey_anova tibble
#   .anova_attach_row_labels()   -- per-row composed variable labels
#   .anova_design_type()         -- the design type .meta records
#   .anova_fit_summary()         -- one model's .meta summary
#   .anova_meta_args()           -- the .meta keys ANOVA_META_KEYS lists
#   .anova_design_label()        -- header design-type rendering
#   .anova_design_df_string()    -- header design-df rendering
#   .anova_compose_term_labels() -- variable-label composition for `term`

# -- .glm_fit_weighted() -------------------------------------------------------

# The LRT deviance refit: stats::glm.fit() on non-integer survey weights. The
# LRT reads only $deviance of the result.
#
# A binomial family warns "non-integer #successes" on every such fit;
# survey_glm() suppresses that warning for the same reason (R/glm.R), so the
# LRT deviance refits muffle it too. Every other warning passes through. The
# message is compared in the session's language, as stats translates it.
#
# A gaussian identity-link fit is one weighted least-squares problem, which
# glm.fit() solves in its first IRLS step and confirms in its second. Its
# deviance is the residual sum of squares of one QR (.lm.fit(), the routine
# glm.fit() calls, with the rank tolerance glm.fit() uses for the default
# control). It agrees with glm.fit() to rounding. A weight that is negative
# or not finite, or a response or column that is not finite, keeps
# glm.fit(), which handles those as it does today.
.glm_fit_weighted <- function(x, y, weights, family) {
  if (.lrt_one_qr_ok(x, y, weights, family)) {
    sw <- sqrt(weights)
    qr_fit <- stats::.lm.fit(
      x * sw,
      as.numeric(y) * sw,
      tol = min(1e-07, stats::glm.control()$epsilon / 1000)
    )
    return(list(deviance = sum(qr_fit$residuals^2)))
  }
  noninteger <- gettext(
    "non-integer #successes in a binomial glm!",
    domain = "R-stats"
  )
  withCallingHandlers(
    stats::glm.fit(x = x, y = y, weights = weights, family = family),
    warning = function(w) {
      if (identical(conditionMessage(w), noninteger)) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

# Does .glm_fit_weighted() take the one-QR route? A gaussian identity-link
# fit with at least one column, and every weight, column and response value
# finite, with no negative weight. all() sees a FALSE from is.finite()
# before the NA of `weights >= 0`, so an NA weight gives FALSE.
.lrt_one_qr_ok <- function(x, y, weights, family) {
  identical(c(family$family, family$link), c("gaussian", "identity")) &&
    ncol(x) > 0L &&
    all(is.finite(weights), weights >= 0, is.finite(x), is.finite(y))
}

# -- .refit_drop_terms() -------------------------------------------------------

# Drop `drop_terms` from `model@formula` and call `survey_glm()` on the
# original design. See spec sec. V.3. `call` is the user's get_anova() call:
# an error from the refit names it, not survey_glm() (#412).
#
# variance = FALSE skips the design-based variance: the fit's @vcov is NA.
# Use it only for a fit whose @vcov nothing reads. The LRT reads the
# reduced fit's rows, weights, family, deviance and inner glm, never its
# @vcov; .anova_sequential() reads @vcov only from a fit that becomes the
# next `current`.
#
# The reduced model comes from the full fit's matrix when
# .refit_from_full() covers the call; otherwise survey_glm() refits it.
.refit_drop_terms <- function(model, drop_terms, call, variance = TRUE) {
  drop_rhs <- paste(drop_terms, collapse = " - ")
  new_formula <- stats::update.formula(
    model@formula,
    stats::as.formula(paste(". ~ . -", drop_rhs))
  )
  family_obj <- .glm_family_object(model@family)

  reduced <- .with_error_call(
    .refit_from_full(model, drop_terms, new_formula, family_obj, variance),
    call = call
  )
  if (!is.null(reduced)) {
    return(reduced)
  }

  if (!variance) {
    old_skip <- .surveycore_session$glm_skip_variance
    .surveycore_session$glm_skip_variance <- TRUE
    on.exit(.surveycore_session$glm_skip_variance <- old_skip, add = TRUE)
  }

  # `model@call$na.action` is captured via match.call(); defaults are absent.
  # Fall back to stats::na.omit (the survey_glm default). If the user passed a
  # function, reuse it; otherwise rely on the default.
  na_action_raw <- model@call$na.action
  na_action <- if (is.function(na_action_raw)) {
    na_action_raw
  } else {
    stats::na.omit
  }

  # The refit uses the full fit's own design object, so both fits share one
  # domain column.
  .with_error_call(
    survey_glm(
      design = model@design,
      formula = new_formula,
      family = family_obj,
      na.action = na_action,
      quiet = TRUE
    ),
    call = call
  )
}


# -- .glm_family_object() ------------------------------------------------------

# The family object of a fit's @family, which survey_glm() stores with
# as.list() of the family.
.glm_family_object <- function(family) {
  if (inherits(family, "family")) {
    family
  } else {
    do.call(stats::family, list(family$family, link = family$link))
  }
}


# -- .refit_from_full() --------------------------------------------------------

# The reduced model of .refit_drop_terms() from the full fit, with no new
# model frame and no glm() call: .glm_drop_fit() fits the kept columns of
# the full model matrix, and .glm_finish() (R/glm.R) runs the steps of
# survey_glm() after the fit. The fit gets the same matrix, response,
# weights and control that survey_glm() would give glm(), so the
# coefficients, variance, warnings and errors are the ones survey_glm()
# gives. NULL when .refit_drop_route() does not cover the call; the caller
# then refits with survey_glm().
#
# survey_glm() checks the design before its fit, so this route runs the same
# check. The design df is the full model's: both fits use the same rows, so
# .degf() would return the same value. The insufficient-df check still runs
# on it. The stored call is the one survey_glm() records when
# .refit_drop_terms() calls it.
.refit_from_full <- function(model, drop_terms, new_formula, family, variance) {
  route <- .refit_drop_route(model, drop_terms, new_formula)
  if (is.null(route)) {
    return(NULL)
  }
  design <- model@design
  .check_unsupported_class(design, "survey_glm")
  fit <- .glm_drop_fit(model@fit_, route$positions, new_formula, family)
  .glm_finish(
    fit,
    design,
    new_formula,
    family = family,
    wt_fit = route$wt_fit,
    domain_mask = route$domain_mask,
    quiet = TRUE,
    fit_call = quote(
      survey_glm(
        design = model@design,
        formula = new_formula,
        family = family_obj,
        na.action = na_action,
        quiet = TRUE
      )
    ),
    variance = variance,
    degf = model@degf
  )
}


# -- .refit_drop_route() -------------------------------------------------------

# Does .refit_from_full() cover this refit? It does when the refit of
# .refit_drop_terms() would build the same frame as the full fit, less the
# dropped columns, and raise no warning before its fit:
#   - the design is survey_taylor or survey_replicate, with no groups (a
#     grouped design warns on every refit);
#   - the refit resolves na.action to na.omit (it does unless the full call
#     names another function), and the full fit dropped its NA rows with
#     na.omit or dropped none;
#   - the response is a bare column name that is not a design variable (a
#     design-variable response warns on every refit);
#   - every term is a main effect named by a data column with no dim and no
#     contrasts attribute (model.frame() warns when it drops the contrasts
#     of a factor with unused levels), and the fit has no offset;
#   - the domain rows and weights are the ones the full fit used, and every
#     weight is positive;
#   - no row that the full fit dropped for NA is complete on the variables
#     of the reduced model. Otherwise the refit gains rows, and the LRT
#     aborts with surveycore_error_n_mismatch through survey_glm().
#
# @return NULL, or a list: positions (the dropped terms in the full fit's
#   term labels), domain_mask (.glm_fit_domain()) and wt_fit (the raw
#   weights of the domain rows).
.refit_drop_route <- function(model, drop_terms, new_formula) {
  if (!.refit_route_fit_ok(model)) {
    return(NULL)
  }
  positions <- .refit_route_positions(model, drop_terms, new_formula)
  if (is.null(positions)) {
    return(NULL)
  }
  .refit_route_rows(model, positions)
}

# The fit, the design and na.action allow the route.
.refit_route_fit_ok <- function(model) {
  fit <- model@fit_
  design <- model@design
  na_raw <- model@call$na.action
  na_rows <- attr(fit$model, "na.action")
  all(
    !is.null(fit$model),
    is.null(fit$offset),
    length(design@groups) == 0L,
    S7::S7_inherits(design, survey_taylor) ||
      S7::S7_inherits(design, survey_replicate),
    !is.function(na_raw) || identical(na_raw, stats::na.omit),
    is.null(na_rows) || inherits(na_rows, "omit")
  )
}

# The positions of the dropped terms in the full fit's term labels, or NULL
# when the response or a term is not a plain column.
.refit_route_positions <- function(model, drop_terms, new_formula) {
  mt <- attr(model@fit_$model, "terms")
  labels <- attr(mt, "term.labels")
  data <- model@design@data
  vars <- model@design@variables
  lhs <- model@formula[[2L]]
  resp <- if (is.name(lhs)) as.character(lhs) else NA_character_
  cols <- c(resp, labels)
  positions <- match(drop_terms, labels)
  plain <- all(
    !is.na(resp),
    !resp %in% c(vars$ids, vars$weights, vars$strata, vars$fpc),
    attr(mt, "order") == 1L,
    cols %in% names(data),
    !is.na(positions)
  ) &&
    all(vapply(cols, function(v) .glm_plain_column(data[[v]]), TRUE))
  if (!plain) {
    return(NULL)
  }
  kept <- labels[-positions]
  if (!identical(kept, attr(stats::terms(new_formula), "term.labels"))) {
    return(NULL)
  }
  positions
}

# The domain rows, weights and NA rows of the full fit allow the route.
# @return NULL, or the list .refit_drop_route() returns.
.refit_route_rows <- function(model, positions) {
  design <- model@design
  mf <- model@fit_$model
  na_rows <- attr(mf, "na.action")
  domain_mask <- .glm_fit_domain(design)
  domain_idx <- which(domain_mask)
  wt_fit <- .get_glm_weights(design)[domain_idx]
  wt_used <- if (is.null(na_rows)) wt_fit else wt_fit[-na_rows]
  same_rows <- length(domain_idx) == nrow(mf) + length(na_rows) &&
    isTRUE(all(wt_fit > 0)) &&
    identical(as.numeric(wt_used), model@weights)
  labels <- attr(attr(mf, "terms"), "term.labels")
  kept_vars <- c(as.character(model@formula[[2L]]), labels[-positions])
  if (
    !same_rows ||
      .refit_rows_come_back(design@data, kept_vars, domain_idx[na_rows])
  ) {
    return(NULL)
  }
  list(positions = positions, domain_mask = domain_mask, wt_fit = wt_fit)
}

# Is any of `rows` complete on `vars`? Such a row is in the reduced model's
# frame and not in the full model's.
.refit_rows_come_back <- function(data, vars, rows) {
  complete <- rep(TRUE, length(rows))
  for (v in vars) {
    complete <- complete & !is.na(data[[v]][rows])
  }
  any(complete)
}

# A data column model.frame() reads as it is: no dim and no contrasts.
.glm_plain_column <- function(x) {
  is.null(dim(x)) && is.null(attr(x, "contrasts"))
}


# -- .glm_drop_fit() -----------------------------------------------------------

# The reduced glm object, put together as stats::glm() puts one together:
# the full model matrix without the columns of the dropped terms, the full
# model frame without their columns, and stats::glm.fit() on them with the
# default control and the response and weights glm() reads off the frame.
# A gaussian identity-link fit runs one IRLS iteration, as .glm_run()
# (R/glm.R) runs it, and gets back iter = 2 and converged = TRUE. The refit
# of .refit_drop_terms() is quiet, so every warning of the fit is
# suppressed, as survey_glm(quiet = TRUE) suppresses it.
#
# The fit keeps its model matrix in $x, so stats::model.matrix() on it, and
# the next reduced model, read the matrix and do not build it again.
#
# @param fit         The full model's stats::glm() result.
# @param positions   The dropped terms in the fit's term labels.
# @param new_formula The reduced model's formula.
# @param family      The family object.
# @return A glm object.
.glm_drop_fit <- function(fit, positions, new_formula, family) {
  mf <- fit$model
  mt <- attr(mf, "terms")
  labels <- attr(mt, "term.labels")
  kept_pos <- setdiff(seq_along(labels), positions)
  mt_red <- stats::drop.terms(mt, positions, keep.response = TRUE)

  x <- stats::model.matrix(fit)
  col_assign <- attr(x, "assign")
  keep <- col_assign %in% c(0L, kept_pos)
  x_red <- x[, keep, drop = FALSE]
  attr(x_red, "assign") <- match(col_assign[keep], c(0L, kept_pos)) - 1L
  contrasts <- attr(x, "contrasts")
  contrasts <- contrasts[names(contrasts) %in% labels[kept_pos]]
  if (length(contrasts) > 0L) {
    attr(x_red, "contrasts") <- contrasts
  }

  mf_red <- mf[setdiff(names(mf), labels[positions])]
  attr(mf_red, "terms") <- mt_red
  attr(mf_red, "na.action") <- attr(mf, "na.action")

  # The response and weights as stats::glm() reads them off the frame.
  y <- stats::model.response(mf, "any")
  if (length(dim(y)) == 1L) {
    nm <- rownames(y)
    dim(y) <- NULL
    if (!is.null(nm)) {
      names(y) <- nm
    }
  }
  ctl <- stats::glm.control()
  one_qr <- .glm_one_qr_ok(list(family = family, control = ctl))
  ctl_fit <- ctl
  if (one_qr) {
    ctl_fit$maxit <- 1L
  }
  red <- suppressWarnings(
    stats::glm.fit(
      x = x_red,
      y = y,
      weights = as.vector(stats::model.weights(mf)),
      offset = NULL,
      family = family,
      control = ctl_fit,
      intercept = attr(mt_red, "intercept") > 0L
    )
  )
  if (one_qr && !isTRUE(red$converged)) {
    red$iter <- 2L
    red$converged <- TRUE
  }

  red$model <- mf_red
  red$na.action <- attr(mf_red, "na.action")
  red$x <- x_red
  fit_call <- fit$call
  fit_call$formula <- new_formula
  fit_call$control <- ctl
  structure(
    c(
      red,
      list(
        call = fit_call,
        formula = new_formula,
        terms = mt_red,
        data = fit$data,
        offset = NULL,
        control = ctl,
        method = "glm.fit",
        contrasts = attr(x_red, "contrasts"),
        xlevels = stats::.getXlevels(mt_red, mf_red)
      )
    ),
    class = c(red$class, c("glm", "lm"))
  )
}


# -- .lrt_weight_divisor() -----------------------------------------------------

# The number the working LRT divides the weights by (#462): the mean weight
# of the domain rows of the design, on every design class. With no domain,
# every row is a domain row. A domain row with an NA in a model variable
# still counts, because survey::svyglm() rescales before glm() drops the
# row. The weights need no filter: the survey_base validator refuses a
# non-positive or infinite weight on every write, survey_glm() refuses an NA
# weight, and survey_glm() refuses a domain with no rows, so a fitted model
# always has at least one domain row with a finite, positive weight.
#
# A two-phase design has no single weight column, so the rule is explicit
# here: its domain rows are the phase-2 rows in the domain, and their
# weight is the one survey_glm() fits with, from .get_glm_weights().
#
# The p-value does not depend on this number: the statistic and the
# eigenvalues both scale by 1 / divisor. The statistic and `deff` do.
.lrt_weight_divisor <- function(design) {
  in_domain <- .apply_domain(design)
  if (S7::S7_inherits(design, survey_twophase)) {
    in_domain <- in_domain & design@data[[design@variables$subset]]
  }
  mean(.get_glm_weights(design)[in_domain])
}


# -- .lrt_deviance() -----------------------------------------------------------

# The deviance of `fit_obj` (a survey_glm_fit) on the working-LRT scale: the
# inner glm refitted with the raw weights divided by w_mean. When that refit
# fails, the fit's own deviance put on the same scale: fit_scale converts the
# weights the inner glm used back to raw weights.
.lrt_deviance <- function(fit_obj, w_mean, fit_scale) {
  tryCatch(
    {
      y <- stats::model.response(stats::model.frame(fit_obj@fit_))
      x <- stats::model.matrix(fit_obj@fit_)
      f <- .glm_fit_weighted(
        x = x,
        y = y,
        weights = fit_obj@weights / w_mean,
        family = .glm_family_object(fit_obj@family)
      )
      f$deviance
    },
    error = function(e) fit_obj@deviance * fit_scale / w_mean
  )
}


# Moore-Penrose pseudoinverse via SVD. Pure base-R substitute for MASS::ginv()
# so we can avoid taking a MASS dependency for a single singular-V0 code path.
.ginv_svd <- function(X, tol = sqrt(.Machine$double.eps)) {
  s <- svd(X)
  pos <- s$d > max(tol * s$d[1L], 0)
  if (!any(pos)) {
    return(matrix(0, nrow = ncol(X), ncol = nrow(X)))
  }
  s$v[, pos, drop = FALSE] %*%
    (t(s$u[, pos, drop = FALSE]) / s$d[pos])
}


# -- .reg_term_test() ----------------------------------------------------------

# Analog of survey::regTermTest() for one term (or a set of terms supplied as
# a formula RHS, for comparison mode). Returns a named list with the fields
# described in sec. V.1 step 7. See spec sec. V.1 for full pseudocode.
#
# dev_full is the LRT's rescaled deviance of `model`, or NULL to compute it.
# .anova_sequential() passes the reduced deviance of the step before, which
# is the deviance of the same fit on the same weights. The LRT result also
# holds `dev_reduced`, the rescaled deviance of `reduced`, for that use.
.reg_term_test <- function(
  model,
  test_terms,
  method,
  test,
  null = NULL,
  ddf = NULL,
  reduced = NULL,
  tolerance = sqrt(.Machine$double.eps),
  call,
  dev_full = NULL
) {
  these_labels <- .anova_test_labels(test_terms)
  idx <- .anova_test_columns(model, these_labels, call)
  q <- length(idx)

  term_label_for_msg <- paste(these_labels, collapse = " + ")

  # Null length check
  if (!is.null(null) && length(null) != q) {
    cli::cli_abort(
      c(
        "x" = "{.arg null} has length {length(null)} but {q} coefficient{?s} are tested for term {.field {term_label_for_msg}}.",
        "v" = "Supply one value per tested coefficient, or {.code null = NULL}."
      ),
      call = call,
      class = "surveycore_error_null_length_mismatch"
    )
  }

  # ddf handling
  if (is.null(ddf)) {
    p_total <- length(model@coefficients)
    ddf <- model@degf - (p_total - 1L)
  }

  beta <- model@coefficients[idx]
  V <- model@vcov[idx, idx, drop = FALSE]
  if (!is.null(null)) {
    beta <- beta - null
  }

  ddf_reported <- if (identical(test, "Chisq")) NA_real_ else ddf

  if (identical(method, "Wald")) {
    res <- .wald_term_stat(beta, V, q, test, ddf)
  } else {
    # LRT: both callers pass the reduced fit. .anova_sequential() refits it
    # once; .anova_compare() passes the smaller model.

    # n-invariance check: row identifiers must match between full and reduced.
    .check_same_fit_rows(
      model,
      reduced,
      hint = paste0(
        "LRT requires the two fits to cover the same rows -- usually this ",
        "means a dropped term was the only source of NAs in some rows."
      ),
      call = call
    )
    stopifnot(length(model@weights) == length(reduced@weights))
    res <- .lrt_term_stat(
      model,
      reduced,
      V,
      idx,
      test = test,
      ddf = ddf,
      tolerance = tolerance,
      dev_full = dev_full,
      term_label_for_msg = term_label_for_msg
    )
  }

  list(
    term = term_label_for_msg,
    statistic = res$statistic,
    df = as.numeric(q),
    ddf = ddf_reported,
    deff = res$deff %||% NA_real_,
    p_value = res$p_value,
    raw_chisq = res$raw_chisq,
    lambda = res$lambda,
    ddf_used = ddf,
    test_terms = these_labels,
    dev_reduced = res$dev_reduced
  )
}

# The term labels a test names: `test_terms` itself when it is character,
# else the labels of the formula right-hand side it holds (comparison mode).
.anova_test_labels <- function(test_terms) {
  if (is.character(test_terms)) {
    return(test_terms)
  }
  tt_form <- stats::as.formula(
    paste0("~ ", paste(deparse(test_terms), collapse = " "))
  )
  attr(stats::terms(tt_form), "term.labels")
}

# The coefficient columns of `model` that belong to the terms in `labels`.
# Interaction operands are sorted before the match, so `a:b` and `b:a` name
# the same term. The intercept column has assign == 0; the k-th term's
# columns have assign == k. Refuses a label that is not a model term.
.anova_test_columns <- function(model, labels, call) {
  canon <- function(lbls) {
    vapply(
      strsplit(lbls, ":", fixed = TRUE),
      function(parts) paste(sort(trimws(parts)), collapse = ":"),
      character(1L)
    )
  }
  these_labels <- labels
  term_labels <- attr(stats::terms(model@formula), "term.labels")
  term_positions <- match(canon(these_labels), canon(term_labels))
  if (any(is.na(term_positions))) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Term(s) {.field {paste(these_labels[is.na(term_positions)], ",
          "collapse = ', ')}} not found in model formula."
        )
      ),
      call = call,
      class = "surveycore_error_term_not_in_model"
    )
  }
  which(model@term_assign %in% term_positions)
}

# The Wald statistic beta' V^{-1} beta and its p-value, on F(q, ddf) or
# chi-square(q). A v_design that solve() refuses gives NA.
#
# @return list(raw_chisq, statistic, p_value).
.wald_term_stat <- function(beta, v_design, q, test, ddf) {
  chisq <- tryCatch(
    as.numeric(t(beta) %*% solve(v_design, beta)),
    error = function(e) NA_real_
  )
  if (identical(test, "F")) {
    statistic_val <- chisq / q
    p_value <- stats::pf(
      statistic_val,
      df1 = q,
      df2 = ddf,
      lower.tail = FALSE
    )
  } else {
    statistic_val <- chisq
    p_value <- stats::pchisq(chisq, df = q, lower.tail = FALSE)
  }
  list(raw_chisq = chisq, statistic = statistic_val, p_value = p_value)
}

# The Rao-Scott working LRT of `reduced` against `model`: the deviance
# difference on rescaled weights, the design effects (eigenvalues of
# V0^{-1} V) and the saddlepoint p-value.
#
# @param v_design The design-based covariance of the tested coefficients.
# @param idx The tested coefficient columns.
# @return list(raw_chisq, statistic, p_value, lambda, deff, dev_reduced).
.lrt_term_stat <- function(
  model,
  reduced,
  v_design,
  idx,
  test,
  ddf,
  tolerance,
  dev_full,
  term_label_for_msg
) {
  q <- length(idx)

  # Rao-Scott working-LRT: the chi-square is built on rescaled weights,
  # as survey::svyglm(rescale = TRUE) does. Recompute both deviances on
  # that scale via stats::glm.fit(). The divisor is the mean weight of the
  # domain rows (#462); see .lrt_weight_divisor(). survey_glm() fits on
  # its own scale (#456), so fit_scale below converts the inner fit back
  # to raw weights.
  w_mean <- .lrt_weight_divisor(model@design)

  w_full <- model@weights
  w_red <- reduced@weights
  # Raw weights over the weights the inner glm was fitted with.
  fit_scale <- sum(w_full) / sum(model@fit_$prior.weights)

  dev_full_scaled <- dev_full %||%
    .lrt_deviance(model, w_mean = w_mean, fit_scale = fit_scale)
  dev_red_scaled <- .lrt_deviance(
    reduced,
    w_mean = w_mean,
    fit_scale = fit_scale
  )
  # survey::regTermTest rescale factor: mean(model$prior.weights) /
  # mean(model0$prior.weights). Since both w_full and w_red are divided
  # by the same w_mean (the domain-row scale), the rescale factor is
  # mean(w_full) / mean(w_red).
  w_mean_full <- mean(w_full / w_mean)
  w_mean_red <- mean(w_red / w_mean)
  rescale_factor <- if (w_mean_red > 0) w_mean_full / w_mean_red else 1
  chisq <- dev_red_scaled * rescale_factor - dev_full_scaled
  neg_tol <- sqrt(.Machine$double.eps) * abs(dev_full_scaled)
  if (chisq < -neg_tol) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "Deviance difference is negative for term ",
          "{.field {term_label_for_msg}} ({.val {signif(chisq, 3)}}); ",
          "the reduced fit may not have converged."
        ),
        "i" = "Treating as 0 to keep the LRT well-defined.",
        "v" = paste0(
          "Inspect reduced-model convergence via {.fn summary} on a ",
          "manual refit."
        )
      ),
      class = "surveycore_warning_negative_deviance_diff"
    )
  }
  chisq <- max(chisq, 0)

  # V0 block (q x q) from naive model-based covariance. cov.unscaled is on
  # the scale of the weights the inner glm used; divide by fit_scale for
  # the raw-weight scale, then multiply by w_mean to put it on the same
  # rescaled weights as the deviances above, which matches
  # survey::regTermTest()'s V0.
  # .glm_bread() (R/glm.R) is summary(fit)$cov.unscaled from the fit's QR.
  cov_unsc <- .glm_bread(model@fit_) / fit_scale * w_mean
  v0 <- cov_unsc[idx, idx, drop = FALSE]
  lambda <- .lrt_design_effects(v0, v_design, q, tolerance, term_label_for_msg)
  mean_lambda <- mean(lambda)

  # Reference distribution
  p_value <- if (identical(test, "Chisq")) {
    .pchisqsum_sad(
      chisq,
      df = rep(1L, q),
      a = lambda,
      lower.tail = FALSE
    )
  } else {
    .pFsum_sad(
      chisq / mean_lambda,
      df = rep(1L, q),
      a = lambda,
      ddf = ddf,
      mean.deff = mean_lambda,
      lower.tail = FALSE
    )
  }

  # Statistic is the raw deviance difference (spec sec. 3.7.2)
  list(
    raw_chisq = chisq,
    statistic = chisq,
    p_value = p_value,
    lambda = lambda,
    deff = mean_lambda,
    dev_reduced = dev_red_scaled
  )
}

# The eigenvalues of v0^{-1} v_design, real parts: v0 is the naive covariance
# V0 and v_design the design-based one. A near-singular v0 warns and uses the
# pseudoinverse; an eigen() or solve() error gives rep(1, q).
.lrt_design_effects <- function(
  v0,
  v_design,
  q,
  tolerance,
  term_label_for_msg
) {
  use_ginv <- FALSE
  rc <- tryCatch(rcond(v0), error = function(e) 0)
  if (!is.finite(rc) || rc < tolerance) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "Naive covariance V\u2080 is near-singular for term ",
          "{.field {term_label_for_msg}}; using pseudoinverse."
        ),
        "i" = paste0(
          "Reciprocal condition number: {.val {signif(rc, 3)}} ",
          "(threshold: {.val {signif(tolerance, 3)}})."
        ),
        "v" = "Inspect the model for collinearity in the tested coefficients."
      ),
      class = "surveycore_warning_singular_v0"
    )
    use_ginv <- TRUE
  }

  lambda <- tryCatch(
    {
      if (use_ginv) {
        eigen(.ginv_svd(v0) %*% v_design, only.values = TRUE)$values
      } else {
        eigen(solve(v0) %*% v_design, only.values = TRUE)$values
      }
    },
    error = function(e) {
      # Fall through to chi^2(q) reference; saddlepoint helpers will return NaN
      # but callers expect finite lambda, so use a unit vector.
      rep(1, q)
    }
  )
  Re(lambda)
}

# Abort with surveycore_error_n_mismatch when `full` and `reduced` were fit
# on different rows. `hint` is the "i" bullet: each caller keeps its own.
.check_same_fit_rows <- function(full, reduced, hint, call) {
  full_rows <- rownames(stats::model.frame(full@fit_))
  red_rows <- rownames(stats::model.frame(reduced@fit_))
  if (!identical(full_rows, red_rows)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Full model was fit on {length(full_rows)} row(s); ",
          "reduced fit has {length(red_rows)}."
        ),
        "i" = hint,
        "v" = paste0(
          "Filter the design to rows complete on all predictors, ",
          "then re-fit both models."
        )
      ),
      call = call,
      class = "surveycore_error_n_mismatch"
    )
  }
  invisible(TRUE)
}

# Abort with surveycore_error_lrt_requires_fit_object: a fit read back from
# disk has no @fit_. `hint` and `fix` are the "i" and "v" bullets, which
# differ between the sequential and the comparison path.
.abort_lrt_needs_fit <- function(hint, fix, call) {
  cli::cli_abort(
    c(
      "x" = paste0(
        "Variance / n-invariance checks require the underlying GLM fit ",
        "object(s), which are not persisted after serialization."
      ),
      "i" = hint,
      "v" = fix
    ),
    call = call,
    class = "surveycore_error_lrt_requires_fit_object"
  )
}


# -- .anova_sequential() -------------------------------------------------------

# Right-to-left drop each term in `model`. See spec sec. 3.4 / sec. V.2.
.anova_sequential <- function(model, method, test, null, tolerance, call) {
  tt <- attr(stats::terms(model@formula), "term.labels")
  nt <- length(tt)
  if (nt < 1L) {
    cli::cli_abort(
      c(
        "x" = "Model is intercept-only; there are no terms to test.",
        "i" = "Sequential ANOVA requires at least one non-intercept term in the formula.",
        "v" = "Fit a model with at least one predictor, e.g. {.code y ~ x}."
      ),
      call = call,
      class = "surveycore_error_no_terms_to_test"
    )
  }

  is_lrt <- identical(method, "LRT")
  current <- model
  rows_rev <- vector("list", nt)
  # The LRT's rescaled deviance of `current`: the reduced deviance of the
  # step before, because that reduced model is `current` now.
  dev_current <- NULL
  for (i in seq.int(nt, 1L)) {
    this_term <- tt[[i]]
    # Each reduced model is fitted once. The LRT tests `current` against
    # it, and for i > 1 it becomes the next `current`, whose @vcov the next
    # test reads. The last reduced model (i == 1) only feeds the LRT, which
    # reads no @vcov from it, so its refit skips the variance.
    reduced <- if (is_lrt) {
      .refit_drop_terms(current, this_term, call = call, variance = i > 1L)
    }
    row <- .reg_term_test(
      current,
      this_term,
      method = method,
      test = test,
      null = null,
      reduced = reduced,
      tolerance = tolerance,
      call = call,
      dev_full = dev_current
    )
    dev_current <- row$dev_reduced
    row$dev_reduced <- NULL
    # restore the "pretty" label (single term, not multi-term composition)
    row$term <- this_term
    rows_rev[[nt - i + 1L]] <- row

    if (i > 1L) {
      # The Wald test reads @coefficients and @vcov (indexed via
      # @term_assign), so the chain refits with the variance.
      current <- if (is_lrt) {
        reduced
      } else {
        .refit_drop_terms(current, this_term, call = call)
      }
    }
  }
  # Output in formula order (leftmost first).
  rev(rows_rev)
}


# -- .anova_compare() ----------------------------------------------------------

# Nested-comparison path. See spec sec. 3.5 / sec. V.4.
.anova_compare <- function(
  model,
  model2,
  method,
  test,
  null,
  tolerance,
  call
) {
  t1 <- attr(stats::terms(model@formula), "term.labels")
  t2 <- attr(stats::terms(model2@formula), "term.labels")

  # Response invariance (A-3) -- check first so callers with divergent LHS
  # get a targeted error even if term sets match.
  lhs1 <- model@formula[[2L]]
  lhs2 <- model2@formula[[2L]]
  if (!identical(lhs1, lhs2)) {
    cli::cli_abort(
      c(
        "x" = "Models have different response variables.",
        "i" = "{.field {deparse(lhs1)}} vs. {.field {deparse(lhs2)}}."
      ),
      call = call,
      class = "surveycore_error_response_mismatch"
    )
  }

  # Identical term sets -> A-16.
  if (setequal(t1, t2)) {
    cli::cli_abort(
      c(
        "x" = "Both models have identical term sets; there are no terms to test.",
        "i" = "Comparison mode requires one model's terms to be a strict superset of the other's.",
        "v" = "Use {.code get_anova(model)} for sequential term tests, or fit one of the models with additional terms."
      ),
      call = call,
      class = "surveycore_error_identical_term_sets"
    )
  }

  # Symbolic nesting
  if (all(t1 %in% t2)) {
    bigger <- model2
    reduced <- model
    bigger_terms <- t2
    reduced_terms <- t1
  } else if (all(t2 %in% t1)) {
    bigger <- model
    reduced <- model2
    bigger_terms <- t1
    reduced_terms <- t2
  } else {
    cli::cli_abort(
      c(
        "x" = "Models are not symbolically nested.",
        "i" = "Neither model's term set is a subset of the other.",
        "v" = "Refit one model so its terms are a superset of the other's."
      ),
      call = call,
      class = "surveycore_error_models_not_nested"
    )
  }

  # Design invariance (A-5)
  if (
    !identical(model@design@data, model2@design@data) ||
      !identical(model@design@variables, model2@design@variables)
  ) {
    cli::cli_abort(
      c(
        "x" = "Models were fit on designs with different {.field @data} or {.field @variables} slots.",
        "i" = "Comparison mode requires both fits to reference semantically-identical designs (same rows, same design variables).",
        "v" = "Confirm the two designs wrap the same data frame and use the same {.code ids} / {.code weights} / {.code strata} / {.code fpc} columns; typically this means fitting both models against one stored design object."
      ),
      call = call,
      class = "surveycore_error_design_mismatch"
    )
  }

  # fit_ guard for n-invariance comparison (A-11 applies in comparison mode
  # regardless of method; see spec sec. 3.3.1 / sec. 3.5 step 5).
  if (is.null(model@fit_) || is.null(model2@fit_)) {
    .abort_lrt_needs_fit(
      hint = paste0(
        "Sequential LRT needs {.field model@fit_}. Comparison mode (both ",
        "LRT and Wald) needs {.field model@fit_} and {.field model2@fit_} ",
        "for the row-identity check."
      ),
      fix = paste0(
        "Re-fit the model(s) in the current R session. Sequential Wald is ",
        "unaffected and remains serialization-safe."
      ),
      call = call
    )
  }

  # n-invariance (A-12)
  .check_same_fit_rows(
    bigger,
    reduced,
    hint = "Comparison requires the two fits to cover the same rows.",
    call = call
  )

  # Design df invariance (spec sec. 3.5 step 7)
  stopifnot(isTRUE(all.equal(bigger@degf, reduced@degf)))
  p_bigger <- length(bigger@coefficients)
  ddf <- bigger@degf - (p_bigger - 1L)

  added_terms <- setdiff(bigger_terms, reduced_terms)
  test_formula <- stats::reformulate(added_terms)[[2L]]

  row <- .reg_term_test(
    bigger,
    test_formula,
    method = method,
    test = test,
    null = null,
    ddf = ddf,
    reduced = reduced,
    tolerance = tolerance,
    call = call
  )
  # Compose comparison-mode term label: "added | base"
  base_str <- paste(reduced_terms, collapse = " + ")
  added_str <- paste(added_terms, collapse = " + ")
  row$term <- paste(added_str, "|", base_str)
  row$added_terms <- added_terms
  row$model2_fit <- reduced
  row$bigger_fit <- bigger
  list(row)
}


# -- Term-label composition for `label_vars` -----------------------------------

# Compose per-row label strings from stored variable labels. Returns a
# character vector of the same length as `terms`, or NULL if label_vars is
# FALSE or none of the terms have labels.
.anova_compose_term_labels <- function(design, terms, label_vars) {
  if (!isTRUE(label_vars)) {
    return(NULL)
  }
  vl <- design@metadata@variable_labels
  composed <- vapply(
    terms,
    function(tm) {
      if (grepl("|", tm, fixed = TRUE)) {
        return(NA_character_)
      }
      parts <- strsplit(tm, ":", fixed = TRUE)[[1L]]
      labs <- vl[parts]
      if (any(vapply(labs, is.null, logical(1L)))) {
        return(NA_character_)
      }
      paste(unlist(labs), collapse = " \u00d7 ")
    },
    character(1L)
  )
  composed
}


# -- Design label / df rendering helpers --------------------------------------

.anova_design_label <- function(design_type, replicate_type) {
  switch(
    design_type,
    taylor = "Taylor series",
    replicate = if (!is.na(replicate_type)) {
      sprintf("Replicate weights (%s)", replicate_type)
    } else {
      "Replicate weights"
    },
    twophase = "Two-phase",
    nonprob = "Non-probability",
    srs = "Simple random sample",
    design_type
  )
}

.anova_design_df_string <- function(x) {
  m <- attr(x, ".meta")
  if (nrow(x) == 0L) {
    return("NA")
  }
  ddf <- x$ddf[[1L]]
  if (is.na(ddf)) {
    # Fall back to the underlying design df from .meta$terms
    tm <- m$terms[[1L]]
    ddf <- tm$ddf_used
  }
  if (is.null(ddf) || length(ddf) == 0L || is.na(ddf)) {
    return("NA")
  }
  if (isTRUE(all.equal(ddf, round(ddf)))) {
    format(as.integer(round(ddf)), big.mark = ",")
  } else {
    format(round(ddf, 2), big.mark = ",", nsmall = 2L)
  }
}


# -- .get_anova_single() -------------------------------------------------------

# Internal single-fit / two-fit kernel. The exported `get_anova()` lives in
# `R/glm-anova-dispatch.R` and routes here after resolving the polymorphic
# `object` argument. Callers inject `call` so surface errors/metadata report
# the user-visible `get_anova()` call, not the internal helper.
.get_anova_single <- function(
  model,
  model2 = NULL,
  method = c("LRT", "Wald"),
  test = c("F", "Chisq"),
  null = NULL,
  tolerance = sqrt(.Machine$double.eps),
  decimals = NULL,
  label_vars = TRUE,
  name_style = "surveycore",
  call = NULL
) {
  cl <- call %||% match.call()

  # 1-2. Validate `model` and `model2`
  .anova_check_fits(model, model2, cl)

  # 3. Validate `method` / `test`
  method <- match.arg(method)
  test <- match.arg(test)

  # 4-6a. The checks that depend on the mode and the method
  .anova_check_mode(model, model2, method, null, cl)

  # 7. Validate decimals / name_style
  .validate_decimals_namestyle(decimals, name_style)

  # 7a. Validate tolerance
  .anova_check_tolerance(tolerance, cl)

  # 8. Mode dispatch
  rows <- if (is.null(model2)) {
    .anova_sequential(
      model,
      method = method,
      test = test,
      null = null,
      tolerance = tolerance,
      call = cl
    )
  } else {
    .anova_compare(
      model,
      model2,
      method = method,
      test = test,
      null = null,
      tolerance = tolerance,
      call = cl
    )
  }

  result <- .anova_result_table(rows, method, test, decimals, name_style)
  result_class <- class(result)

  # label_vars composition -- attach per-row labels to individual term cells
  if (isTRUE(label_vars)) {
    result <- .anova_attach_row_labels(result, model@design, rows)
  }

  # Assemble .meta
  meta_args <- .anova_meta_args(model, model2, rows, method, test, cl)
  full_meta <- c(
    list(
      design_type = .anova_design_type(model@design),
      n_respondents = as.integer(nrow(model@design@data))
    ),
    meta_args
  )
  stopifnot(all(ANOVA_META_KEYS %in% names(meta_args)))

  attr(result, ".meta") <- full_meta
  class(result) <- result_class

  result
}

# Steps 1 and 2 of .get_anova_single(): `model`, and `model2` when given,
# are survey_glm_fit objects.
.anova_check_fits <- function(model, model2, call) {
  # 1. Validate `model`
  if (!S7::S7_inherits(model, survey_glm_fit)) {
    cli::cli_abort(
      c(
        "x" = "{.arg model} must be a {.cls survey_glm_fit} object, not {.cls {class(model)[1]}}."
      ),
      class = "surveycore_error_not_glm_fit",
      call = call
    )
  }

  # 2. Validate `model2` (if supplied)
  if (!is.null(model2) && !S7::S7_inherits(model2, survey_glm_fit)) {
    cli::cli_abort(
      c(
        "x" = "{.arg model2} must be a {.cls survey_glm_fit} object, not {.cls {class(model2)[1]}}."
      ),
      class = "surveycore_error_not_glm_fit",
      call = call
    )
  }
  invisible(TRUE)
}

# Steps 4 to 6a of .get_anova_single(), in that order: `null` against the
# method, the sequential LRT's fit object, the sequential residual df, and
# the nonprob notice.
.anova_check_mode <- function(model, model2, method, null, cl) {
  # 4. Validate `null` in LRT mode
  if (!is.null(null) && identical(method, "LRT")) {
    cli::cli_abort(
      c(
        "x" = "{.arg null} is only valid with {.code method = \"Wald\"}.",
        "v" = "Set {.code method = \"Wald\"} to test a non-zero null hypothesis."
      ),
      class = "surveycore_error_null_with_lrt",
      call = cl
    )
  }
  if (!is.null(null) && !is.numeric(null)) {
    cli::cli_abort(
      c(
        "x" = "{.arg null} must be numeric or {.code NULL}.",
        "i" = "Got {.cls {class(null)[1]}}."
      ),
      class = "surveycore_error_null_length_mismatch",
      call = cl
    )
  }

  # 5. LRT serialization guard (sequential) -- comparison path guarded in .anova_compare()
  if (
    is.null(model2) &&
      identical(method, "LRT") &&
      is.null(model@fit_)
  ) {
    .abort_lrt_needs_fit(
      hint = "Sequential LRT needs {.field model@fit_}.",
      fix = paste0(
        "Re-fit the model in the current R session. Sequential Wald is ",
        "unaffected and remains serialization-safe."
      ),
      call = cl
    )
  }

  # 6. Insufficient-df guard (sequential path only -- comparison uses bigger@degf)
  if (is.null(model2)) {
    p <- length(model@coefficients)
    ddf_raw <- model@degf - (p - 1L)
    if (ddf_raw < 1) {
      cli::cli_abort(
        c(
          "x" = "Design has {.val {round(ddf_raw, 2)}} residual degree{?s} of freedom for a model with {p} coefficient{?s}; at least 1 is required.",
          "i" = "The reference distribution cannot be calibrated at this ddf and the p-value is not well-defined for either {.val F} or {.val Chisq} tests.",
          "v" = "Fit a simpler model (fewer coefficients) or use a design with more primary sampling units."
        ),
        class = "surveycore_error_insufficient_df_for_anova",
        call = cl
      )
    }
  }

  # 6a. Nonprob inference notice
  if (S7::S7_inherits(model@design, survey_nonprob)) {
    cli::cli_warn(
      c(
        "!" = "Variance for nonprob designs is model-based; inference assumes the fitted model is correctly specified.",
        "i" = "ANOVA p-values do not account for selection bias.",
        "v" = "Treat results as model-based inference; for design-based ANOVA use a probability-sample design."
      ),
      class = "surveycore_warning_nonprob_inference"
    )
  }

  invisible(TRUE)
}

# Step 7a of .get_anova_single(): `tolerance` is one finite number, 0 or
# more.
.anova_check_tolerance <- function(tolerance, call) {
  if (
    !is.numeric(tolerance) ||
      length(tolerance) != 1L ||
      !is.finite(tolerance) ||
      tolerance < 0
  ) {
    cli::cli_abort(
      c(
        "x" = "{.arg tolerance} must be a single finite non-negative numeric value.",
        "i" = "Got {.cls {class(tolerance)[1]}} of length {length(tolerance)}: {.val {tolerance}}.",
        "v" = "Use the default {.code sqrt(.Machine$double.eps)}, or supply any {.val 0}-or-positive numeric scalar."
      ),
      class = "surveycore_error_invalid_tolerance",
      call = call
    )
  }
  invisible(TRUE)
}

# The survey_anova tibble of .get_anova_single() from its test rows: the
# columns, rounded to `decimals`, renamed for `name_style`, with column
# labels and the survey_anova class. .meta is attached by the caller.
.anova_result_table <- function(rows, method, test, decimals, name_style) {
  # Stack rows into columns
  term_vec <- vapply(rows, function(r) r$term, character(1L))
  statistic_vec <- vapply(
    rows,
    function(r) as.numeric(r$statistic),
    numeric(1L)
  )
  df_vec <- vapply(rows, function(r) as.numeric(r$df), numeric(1L))
  ddf_vec <- vapply(
    rows,
    function(r) as.numeric(r$ddf %||% NA_real_),
    numeric(1L)
  )
  deff_vec <- vapply(
    rows,
    function(r) as.numeric(r$deff %||% NA_real_),
    numeric(1L)
  )
  p_vec <- vapply(rows, function(r) as.numeric(r$p_value), numeric(1L))
  stars_vec <- .stars_pval(p_vec)

  result <- tibble::tibble(
    term = term_vec,
    statistic = statistic_vec,
    df = df_vec,
    ddf = ddf_vec,
    deff = deff_vec,
    p_value = p_vec,
    stars = stars_vec
  )

  # Apply decimals (manual loop -- .apply_decimals would need class set first,
  # but we apply it here before class/meta attachment)
  if (!is.null(decimals)) {
    for (j in seq_along(result)) {
      if (is.double(result[[j]])) {
        result[[j]] <- round(result[[j]], decimals)
      }
    }
  }

  # Apply class
  result_class <- c(
    "survey_anova",
    "survey_result",
    "tbl_df",
    "tbl",
    "data.frame"
  )
  class(result) <- result_class

  # Column-level labels
  stat_label <- switch(
    paste(method, test),
    "Wald F" = "Wald-F",
    "Wald Chisq" = "Wald-\u03c7\u00b2",
    "LRT F" = "LRT-F",
    "LRT Chisq" = "LRT-\u03c7\u00b2",
    "Statistic"
  )
  col_labels <- list(
    term = "Term",
    statistic = stat_label,
    df = "df",
    ddf = "Denom df",
    deff = "DEff",
    p_value = "P-Value",
    stars = ""
  )

  # Apply name_style (renames p_value, ddf)
  if (identical(name_style, "broom")) {
    nm <- names(result)
    nm[nm == "p_value"] <- "p.value"
    nm[nm == "ddf"] <- "df_residual"
    names(result) <- nm
    # Preserve labels across rename
    col_labels$p.value <- col_labels$p_value
    col_labels$df_residual <- col_labels$ddf
  }

  for (nm in names(result)) {
    lbl <- col_labels[[nm]]
    if (!is.null(lbl)) {
      attr(result[[nm]], "label") <- lbl
    }
  }
  class(result) <- result_class
  result
}

# Attach the composed variable labels of each test row to the `term` column,
# as its "labels_by_row" attribute: a list with one entry per row, NULL
# where a term has no composed label. Nothing is attached when no term has
# one.
.anova_attach_row_labels <- function(result, design, rows) {
  term_vec <- vapply(rows, function(r) r$term, character(1L))
  composed <- .anova_compose_term_labels(
    design,
    term_vec,
    label_vars = TRUE
  )
  if (!is.null(composed)) {
    # Store composed labels in a parallel attribute; cell-level attr() on
    # scalar character elements requires wrapping -- we attach as a list on
    # the `term` column.
    non_na <- which(!is.na(composed))
    if (length(non_na) > 0L) {
      # Attach parallel "labels_by_row" attribute for programmatic access.
      labels_by_row <- vector("list", length(term_vec))
      for (i in non_na) {
        labels_by_row[[i]] <- composed[[i]]
      }
      attr(result$term, "labels_by_row") <- labels_by_row
      # Column-level label is "Term"; per-cell labels live on `labels_by_row`.
    }
  }
  result
}

# The design type .meta records: "srs" for a survey_taylor design with no
# ids and no strata, else the design class.
.anova_design_type <- function(design) {
  if (S7::S7_inherits(design, survey_taylor)) {
    # SRS is represented as survey_taylor with no ids/strata
    if (is.null(design@variables$ids) && is.null(design@variables$strata)) {
      "srs"
    } else {
      "taylor"
    }
  } else if (S7::S7_inherits(design, survey_replicate)) {
    "replicate"
  } else if (S7::S7_inherits(design, survey_twophase)) {
    "twophase"
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    "nonprob"
  } else {
    "unknown"
  }
}

# The fit summary .meta records for each model: formula, family and link
# names, the number of rows fitted and the coefficient names. survey_glm()
# stores @family with as.list(), so a missing name becomes NA.
.anova_fit_summary <- function(fit) {
  list(
    formula = fit@formula,
    family = fit@family$family %||% NA_character_,
    link = fit@family$link %||% NA_character_,
    n_obs = as.integer(length(fit@fitted_values)),
    coefficients = names(fit@coefficients)
  )
}

# The .meta keys of .get_anova_single() that ANOVA_META_KEYS lists: the call,
# the fit summaries, the method and test, the per-row test detail and the
# replicate type.
.anova_meta_args <- function(model, model2, rows, method, test, call) {
  replicate_type <- if (
    identical(.anova_design_type(model@design), "replicate")
  ) {
    rt <- model@design@variables$type
    if (is.null(rt) || length(rt) == 0L) NA_character_ else as.character(rt)
  } else {
    NA_character_
  }

  terms_meta <- lapply(rows, function(r) {
    sub <- list(
      raw_chisq = r$raw_chisq,
      lambda = r$lambda,
      ddf_used = r$ddf_used,
      test_terms = r$test_terms
    )
    if (!is.null(r$added_terms)) {
      sub$added_terms <- r$added_terms
    }
    sub
  })

  meta_args <- list(
    call = call,
    model = .anova_fit_summary(model),
    method = method,
    test = test,
    terms = terms_meta,
    replicate_type = replicate_type
  )
  if (!is.null(model2)) {
    meta_args$model2 <- .anova_fit_summary(model2)
  }
  meta_args
}


# -- anova.survey_glm_fit() ----------------------------------------------------

#' ANOVA Method for Survey GLM Fits
#'
#' S3 method that dispatches to [get_anova()]. Pass one or two
#' [survey_glm_fit] objects; the single-model or pairwise path is chosen
#' automatically.
#'
#' @param object A [survey_glm_fit] object.
#' @param ... An optional second [survey_glm_fit] for pairwise comparison;
#'   anything else errors.
#' @param method Character(1). `"LRT"` (default) or `"Wald"`.
#' @param test Character(1). `"F"` (default) or `"Chisq"`.
#' @param null Numeric or `NULL`. Hypothesized coefficient value (Wald only).
#' @return A `survey_anova` tibble; see [get_anova()] for column details.
#' @method anova survey_glm_fit
#' @export
anova.survey_glm_fit <- function(
  object,
  ...,
  method = "LRT",
  test = "F",
  null = NULL
) {
  others <- list(...)
  if (length(others) == 0L) {
    get_anova(
      object,
      method = method,
      test = test,
      null = null
    )
  } else if (
    length(others) == 1L &&
      S7::S7_inherits(others[[1L]], survey_glm_fit)
  ) {
    get_anova(
      list(object, others[[1L]]),
      method = method,
      test = test,
      null = null
    )
  } else {
    cli::cli_abort(
      c(
        "x" = "anova() on {.cls survey_glm_fit} accepts at most one additional {.cls survey_glm_fit} model.",
        "i" = "Got {length(others)} extra argument(s)."
      ),
      class = "surveycore_error_anova_bad_dots"
    )
  }
}


# -- print.survey_anova() -----------------------------------------------------

#' Print Method for survey_anova Objects
#'
#' @param x A `survey_anova` tibble produced by [get_anova()].
#' @param ... Additional arguments (currently unused).
#' @return `x`, invisibly.
#' @method print survey_anova
#' @export
print.survey_anova <- function(x, ...) {
  m <- attr(x, ".meta")

  method_label <- switch(
    m$method,
    LRT = "Rao-Scott LRT",
    Wald = "Design-based Wald",
    m$method
  )
  test_label <- switch(
    m$test,
    F = "F reference",
    Chisq = "Chi-sq reference",
    m$test
  )
  cat(sprintf(
    "# A survey_anova result (%s, %s)\n",
    method_label,
    test_label
  ))
  cat(sprintf("# Model: %s\n", deparse1(m$model$formula)))

  design_label <- .anova_design_label(m$design_type, m$replicate_type)
  n_fmt <- format(m$n_respondents, big.mark = ",")
  ddf_str <- .anova_design_df_string(x)
  cat(sprintf(
    "# Design: %s | N: %s | Design df: %s\n",
    design_label,
    n_fmt,
    ddf_str
  ))

  if (identical(m$method, "Wald")) {
    keep <- setdiff(names(x), "deff")
    x_print <- x[, keep, drop = FALSE]
    attr(x_print, ".meta") <- attr(x, ".meta")
    class(x_print) <- class(x)
    x <- x_print
  }

  # Explicit dispatch to tbl_df -- NOT NextMethod(); see sec. 3.9 pseudocode.
  class(x) <- setdiff(class(x), c("survey_anova", "survey_result"))
  print(x, ...)
  invisible(x)
}
