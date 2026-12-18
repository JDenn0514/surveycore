# R/glm.R
#
# Phase 2: Survey-weighted GLM
#
# Contents:
#   survey_glm_fit       — S7 class definition + validator
#   survey_glm()         — constructor (Steps 1–6)
#   .glm_score()         — per-observation score matrix (n × p)
#   .glm_sandwich_vcov() — bread · meat · bread sandwich assembler
#   .taylor_var_score_matrix()  — Taylor variance of p-dimensional score total
#   .glm_vcov_dispatch() — variance dispatch for all 4 design classes
#   .glm_degrees_of_freedom()   — design-based residual df (with clamping)
#   .glm_finish()        — the steps after the fit (Steps 4–6), shared with
#                          get_anova()'s reduced-model refits
#
# Spec: plans/spec-phase-2.md §II–IV, §VIII
# Error classes: plans/error-messages.md rows 65–87

# ===========================================================================
# Section 1: survey_glm_fit S7 class
# ===========================================================================

#' Survey-Weighted GLM Fit Object
#'
#' S7 class produced by [survey_glm()]. Holds all regression output from a
#' survey-weighted generalised linear model: design-based coefficient
#' estimates, variance-covariance matrix, fitted values, residuals, and
#' model metadata.
#'
#' @param coefficients Named numeric vector of length `p`.
#' @param vcov `p x p` design-based variance-covariance matrix.
#' @param fitted_values Numeric vector of length `n` (response scale).
#' @param residuals Working residuals from IRLS, length `n`.
#' @param weights Survey weights of the rows used in fitting, length `n`,
#'   on their own scale. [survey_glm()] passes them to [stats::glm()] divided
#'   by their mean, as `survey::svyglm()` does.
#' @param design The original [survey_base] survey design object.
#' @param degf Raw design degrees of freedom (positive scalar). For
#'   `survey_taylor` designs (including SRS, which is absorbed into Taylor):
#'   number of PSUs minus number of strata, counting only those holding a row
#'   used in the fit. For `survey_replicate` designs: the column rank of the
#'   replicate weights over the in-domain rows, minus one, as
#'   `survey::degf()` counts it. Rows with a missing value in the model still
#'   count, because `survey::svyglm()` takes `degf()` before it drops them.
#'   For `survey_twophase`: phase-2 clusters minus phase-2
#'   strata over the rows used in the fit, as `survey::degf()` counts it
#'   (each phase-2 row is a cluster when `ids2` is not set). For
#'   `survey_nonprob`, the count `survey::svyglm()` uses on the converted
#'   design: with replicate weights, the replicate count as for
#'   `survey_replicate`; without, the rows used in the fit with a nonzero
#'   weight, minus one. This is *not* the residual degrees of freedom used for
#'   t-statistics and confidence intervals; those are computed as
#'   `degf - (p - 1)` where `p` is the number of model coefficients.
#' @param family GLM family object (e.g. `gaussian()`, `binomial()`).
#' @param formula Model formula.
#' @param null_deviance Null model deviance, on the scale of the weights
#'   divided by their mean.
#' @param deviance Residual deviance, on the same scale.
#' @param df_null Classical null df (`fit$df.null` from `stats::glm()`).
#' @param df_residual Classical residual df (`fit$df.residual`, i.e. `n - p`).
#'   Used for the deviance display; **not** the design-based residual df.
#'   `df.residual()` on the fit returns the design-based residual df,
#'   `degf - (p - 1)`, the value `survey::svyglm()` stores, clamped at 1.
#' @param converged Logical; whether IRLS converged.
#' @param call The `survey_glm()` call (language object or `NULL`).
#' @param fit_ Internal raw `stats::glm()` result; `NULL` after serialisation.
#' @param term_assign Integer vector: `attr(model.matrix(fit_), "assign")`
#'   captured at fit time. Maps design-matrix columns to formula terms (0 =
#'   intercept; positive values index `attr(terms(formula), "term.labels")`).
#'   Required by `get_anova()`'s serialization-safe Wald path (spec §3.3.1):
#'   after `@fit_` is stripped via `saveRDS()`, the term-to-column map
#'   survives in this slot. Default `integer(0)`.
#'
#' @return A `survey_glm_fit` object.
#'
#' @examples
#' # survey_glm_fit objects are created by survey_glm(), not directly
#' d <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   weights = wtssps,
#'   strata = vstrat,
#'   nest = TRUE
#' )
#' fit <- survey_glm(d, age ~ sex)
#' fit@coefficients
#' @seealso [survey_glm()] to create a `survey_glm_fit`.
#' @family constructors
#' @export
survey_glm_fit <- S7::new_class(
  "survey_glm_fit",
  properties = list(
    coefficients = S7::new_property(S7::class_numeric),
    vcov = S7::new_property(S7::class_any),
    fitted_values = S7::new_property(S7::class_numeric),
    residuals = S7::new_property(S7::class_numeric),
    weights = S7::new_property(S7::class_numeric),
    design = S7::new_property(class = survey_base),
    degf = S7::new_property(S7::class_numeric),
    family = S7::new_property(S7::class_list),
    formula = S7::new_property(default = NULL),
    null_deviance = S7::new_property(S7::class_numeric),
    deviance = S7::new_property(S7::class_numeric),
    df_null = S7::new_property(S7::class_numeric),
    df_residual = S7::new_property(S7::class_numeric),
    converged = S7::new_property(S7::class_logical),
    call = S7::new_property(default = NULL),
    fit_ = S7::new_property(default = NULL),
    term_assign = S7::new_property(S7::class_integer, default = integer(0))
  ),
  validator = function(self) {
    p <- length(self@coefficients)
    if (p == 0L) {
      "coefficients must be non-empty"
    } else if (!identical(dim(self@vcov), c(p, p))) {
      paste0("vcov must be ", p, "x", p, " (same dimension as coefficients)")
    } else if (length(self@fitted_values) == 0L) {
      "fitted_values must be non-empty"
    } else if (length(self@residuals) != length(self@fitted_values)) {
      "residuals and fitted_values must have the same length"
    } else if (length(self@weights) != length(self@fitted_values)) {
      "weights and fitted_values must have the same length"
    } else if (length(self@degf) != 1L || self@degf <= 0) {
      "degf must be a single positive number"
    } else if (
      !is.null(self@formula) &&
        !inherits(self@formula, "formula")
    ) {
      "formula must be a formula object or NULL"
    } else {
      NULL
    }
  }
)


# ===========================================================================
# Section 2: Internal helpers
# ===========================================================================

# ── .glm_score() ──────────────────────────────────────────────────────────────
#
# Compute the per-observation score matrix for the Binder (1983) sandwich.
#
# The correct Binder score for obs i is:
#   u_i = survey_wt_i * x_i * (y_i - mu_i)
#
# This is computed as fit$weights * working_residual, because:
#   fit$weights  = survey_wt_i * IRLS_wt_i  (final IRLS weights from stats::glm)
#   working_resid = (y_i - mu_i) / IRLS_wt_i
#   product      = survey_wt_i * (y_i - mu_i)  ✓
#
# For Gaussian/identity, IRLS_wt = 1 so fit$weights = survey_wt; the score
# reduces to survey_wt * (y - mu). For binomial logit, IRLS_wt = mu*(1-mu)
# and working_resid = (y-mu)/(mu*(1-mu)), giving the same correct result.
# Using survey_wt alone (with working residuals) is wrong for non-Gaussian
# families because it introduces a spurious 1/IRLS_wt factor.
#
# @param fit    A stats::glm() result (fitted model with survey weights).
# @param design The survey_base design object.
# @param row_mask Integer or logical vector indexing the rows of design@data
#   that were used in fitting. NULL means all rows were used.
# @param domain_mask Logical vector length nrow(design@data). TRUE = in-domain.
# @param mm     The fit's model matrix, stats::model.matrix(fit), or NULL to
#   build it here.
# @return n × p matrix (full design row count); zero rows for out-of-domain
#   or NA-excluded observations.
#' @noRd
.glm_score <- function(
  fit,
  design,
  row_mask = NULL,
  domain_mask = NULL,
  mm = NULL
) {
  n_full <- nrow(design@data)
  p <- length(stats::coef(fit))

  # Build full-design score matrix, zero for excluded rows
  mm_full <- matrix(0.0, nrow = n_full, ncol = p)
  res_full <- numeric(n_full)
  wt_full <- numeric(n_full) # will hold fit$weights at fit rows

  # The domain rows are zeroed below, not dropped here.
  row_idx <- .glm_fit_rows(row_mask, domain_mask = NULL, n_full)

  mm_fit <- if (is.null(mm)) stats::model.matrix(fit) else mm # n_fit × p
  # fit$residuals, not residuals(fit): with na.exclude, residuals() pads the
  # dropped rows back in as NA (#536).
  res_fit <- fit$residuals # working residuals, n_fit
  # fit$weights = survey_wt * IRLS_wt_final (final IRLS working weights)
  wt_fit <- fit$weights # n_fit

  mm_full[row_idx, ] <- mm_fit
  res_full[row_idx] <- res_fit
  wt_full[row_idx] <- wt_fit

  # Apply domain mask: out-of-domain contributions are zero
  if (!is.null(domain_mask)) {
    zero_rows <- !domain_mask
    mm_full[zero_rows, ] <- 0.0
    res_full[zero_rows] <- 0.0
    wt_full[zero_rows] <- 0.0
  }

  # u_i = (survey_wt_i * IRLS_wt_i) * x_i * wr_i
  #      = survey_wt_i * (y_i - mu_i) * x_i   [correct Binder score]
  mm_full * (wt_full * res_full)
}


# ── .glm_fit_rows() ───────────────────────────────────────────────────────────
#
# The rows of design@data that the fit used: every row when row_mask is NULL,
# else row_mask, kept only where domain_mask is TRUE when a domain_mask is
# given.
#
# @param row_mask    Integer index of the rows used in fitting, or NULL.
# @param domain_mask Logical, full length, or NULL.
# @param n           nrow(design@data).
# @return Integer vector of row indices.
#' @noRd
.glm_fit_rows <- function(row_mask, domain_mask, n) {
  rows <- if (is.null(row_mask)) seq_len(n) else row_mask
  if (!is.null(domain_mask)) {
    rows <- rows[domain_mask[rows]]
  }
  rows
}


# ── .get_glm_weights() ────────────────────────────────────────────────────────
#
# Return the full n_full-length weight vector for GLM fitting and score
# computation.
#
# For survey_twophase: calibrated weight = w_ph1 / pi2|1. Non-phase-2 rows
#   are set to 0 (not NA) so that mm_full * w_full computations in
#   .glm_score() produce 0 rather than NA for excluded rows.
# For all other design types: the standard weight column from design@data.
#
# @param design A survey design object.
# @return Numeric vector of length nrow(design@data).
#' @noRd
.get_glm_weights <- function(design) {
  if (S7::S7_inherits(design, survey_twophase)) {
    data <- design@data
    subset <- data[[design@variables$subset]]
    w_ph1 <- data[[design@variables$phase1$weights]]
    pi2 <- .compute_phase2_probs(design, subset)
    cal_wt <- w_ph1 / pi2
    cal_wt[!subset] <- 0 # non-phase-2 rows contribute zero to scores
    cal_wt
  } else {
    design@data[[design@variables$weights]]
  }
}


# ── .glm_weight_scale() ───────────────────────────────────────────────────────
#
# The divisor survey_glm() applies to the weights it passes to stats::glm()
# (#456): the one survey::svyglm() applies on the matching survey design,
# mean(1 / prob) over the rows of that design.
#   - Every design: the mean weight over the in-domain rows, rows with an NA
#     in the model included. A subset() of a survey design removes the rows
#     outside the domain, and svyglm() divides before it drops the NA rows.
#   - A calibrated survey_taylor design: the in-domain weight total over all
#     rows. A subset() of a calibrated survey design keeps the rows outside
#     the domain at weight 0, so svyglm()'s mean counts them.
#   - A two-phase design with method "full": the in-domain weight total over
#     the phase-2 rows. as_svydesign() makes it a twophase2 object, and its
#     subset() keeps the phase-2 rows outside the domain at weight 0.
# For a two-phase design the weights are the phase-2 weights of
# .get_glm_weights(); with method "approx" or "simple" the rows are the
# in-domain phase-2 rows, because a subset() of a twophase object drops rows.
#
# @param design     Survey design object.
# @param wt_all     Numeric, full length: .get_glm_weights(design).
# @param domain_idx Integer: the in-domain rows passed to stats::glm().
# @return Numeric(1), positive.
#' @noRd
.glm_weight_scale <- function(design, wt_all, domain_idx) {
  w_dom <- wt_all[domain_idx]
  is_calibrated <- S7::S7_inherits(design, survey_taylor) &&
    length(design@calibration) > 0L
  is_twophase_full <- S7::S7_inherits(design, survey_twophase) &&
    identical(design@variables$method %||% "full", "full")
  if (is_calibrated) {
    sum(w_dom) / length(wt_all)
  } else if (is_twophase_full) {
    sum(w_dom) / sum(design@data[[design@variables$subset]])
  } else {
    mean(w_dom)
  }
}


# ── .glm_sandwich_vcov() ──────────────────────────────────────────────────────
#
# Assemble the sandwich variance-covariance matrix:
#   Var(β̂) = bread · meat · bread
#
# bread = summary(fit)$cov.unscaled = (X'W~X)^(-1) from the IRLS information
# matrix — correct for ALL GLM families (uses working weights, not just
# survey weights). For Gaussian/identity, reduces to (X'WX)^(-1).
#
# @param meat_vcov p x p meat matrix = Var_design(sum u_i).
# @param bread     p x p matrix from .glm_bread(fit).
# @return p x p variance-covariance matrix.
.glm_sandwich_vcov <- function(meat_vcov, bread) {
  bread %*% meat_vcov %*% bread
}


# ── .glm_bread() ──────────────────────────────────────────────────────────────
#
# summary(fit)$cov.unscaled without the rest of summary.glm(): chol2inv() of
# the R factor of the fit's QR, named by the pivoted coefficients. These are
# the lines summary.glm() runs for it, so the matrix is identical.
# summary.glm() also computes the dispersion from the deviance residuals,
# which costs as much as the fit itself on a large design and which the
# sandwich does not read. A fit of rank 0 keeps summary(). So does a fit
# with a prior weight of 0 (a survey_nonprob design accepts one): there
# summary.glm() warns that the dispersion leaves those rows out, and the
# warning stays as it is.
#
# @param fit A stats::glm() result.
# @return The rank x rank unscaled covariance matrix.
#' @noRd
.glm_bread <- function(fit) {
  qr_fit <- fit$qr
  rank <- fit$rank
  if (is.null(qr_fit) || rank == 0L || any(fit$prior.weights == 0)) {
    return(summary(fit)$cov.unscaled)
  }
  p1 <- seq_len(rank)
  bread <- chol2inv(qr_fit$qr[p1, p1, drop = FALSE])
  coef_names <- names(fit$coefficients)[qr_fit$pivot[p1]]
  dimnames(bread) <- list(coef_names, coef_names)
  bread
}


# ── .taylor_var_score_matrix() ────────────────────────────────────────────────
#
# Compute the design-based variance of the p-dimensional score total vector
# for a Taylor series design, using the Phase 0 variance machinery.
#
# Passes the n × p score matrix to .svy_recvar() treating each column as a
# survey-weighted total. Returns the p × p variance (meat) matrix.
#
# @param score_matrix n × p score matrix from .glm_score() (pre-weighted).
# @param design       A survey_taylor object.
# @return p × p meat matrix.
#' @noRd
.taylor_var_score_matrix <- function(
  score_matrix,
  design,
  call = rlang::caller_env()
) {
  mats <- .build_cluster_matrices(design@data, design@variables)
  lonely.psu <- getOption("survey.lonely.psu", "remove")

  .svy_recvar(
    score_matrix,
    mats$clusters_mat,
    mats$strata_mat,
    mats$fpcs,
    lonely.psu = lonely.psu,
    call = call
  )
}


# ── .twophase_var_score_matrix() ──────────────────────────────────────────────
#
# Compute the p × p meat matrix for a twophase design by calling
# .twophasevar() for each pair of score columns using the polarization
# identity: Cov(A,B) = (Var(A+B) - Var(A) - Var(B)) / 2.
#
# @param score_matrix n × p matrix from .glm_score().
# @param design       A survey_twophase object.
# @param dropped      Logical full-length: rows dropped as NA, which leave
#                     the design as in survey's na.rm = TRUE (issue #485).
# @return p × p meat matrix.
#' @noRd
.twophase_var_score_matrix <- function(
  score_matrix,
  design,
  dropped = NULL,
  call = rlang::caller_env()
) {
  lonely_psu <- getOption("survey.lonely.psu", "remove")
  p <- ncol(score_matrix)
  meat <- matrix(0.0, p, p)

  # Diagonal: Var(col j)
  for (j in seq_len(p)) {
    meat[j, j] <- .twophasevar(
      score_matrix[, j],
      design,
      lonely_psu,
      dropped,
      call = call
    )
  }

  # Off-diagonal: use polarization identity
  if (p > 1L) {
    for (j in seq_len(p - 1L)) {
      for (k in (j + 1L):p) {
        sum_jk <- score_matrix[, j] + score_matrix[, k]
        cov_jk <- (.twophasevar(
          sum_jk,
          design,
          lonely_psu,
          dropped,
          call = call
        ) -
          meat[j, j] -
          meat[k, k]) /
          2
        meat[j, k] <- cov_jk
        meat[k, j] <- cov_jk
      }
    }
  }
  meat
}


# ── .glm_vcov_dispatch() ──────────────────────────────────────────────────────
#
# Dispatch to the correct variance estimation path based on design class.
# Returns the p × p design-based variance-covariance matrix for coefficients.
#
# @param fit         stats::glm() result.
# @param design      Survey design object.
# @param row_mask    Integer index of rows used in fitting (from na.action).
# @param domain_mask Logical full-length domain indicator.
# @param dropped     Logical full-length: in-domain rows that na.action
#                    dropped. Used by the two-phase route only (issue #485).
# @param mm          The fit's model matrix, stats::model.matrix(fit), or
#                    NULL to build it where it is needed.
# @return p × p matrix.
#' @noRd
.glm_vcov_dispatch <- function(
  fit,
  design,
  row_mask,
  domain_mask,
  dropped = NULL,
  mm = NULL,
  call = rlang::caller_env()
) {
  # Every route builds the bread first, the replicate routes too, so a
  # warning .glm_bread() raises comes before any other warning here.
  bread <- .glm_bread(fit)

  if (S7::S7_inherits(design, survey_taylor)) {
    score_mat <- .glm_score(fit, design, row_mask, domain_mask, mm)
    # A calibrated, post-stratified or raked design projects the scores on
    # the calibration variables first, as the descriptive path does and as
    # survey::svyglm() does through svyrecvar() (#453).
    score_mat <- .maybe_apply_calibration(score_mat, design, call = call)
    meat <- .taylor_var_score_matrix(score_mat, design, call = call)
    .glm_sandwich_vcov(meat, bread)
  } else if (S7::S7_inherits(design, survey_twophase)) {
    score_mat <- .glm_score(fit, design, row_mask, domain_mask, mm)
    meat <- .twophase_var_score_matrix(score_mat, design, dropped, call = call)
    .glm_sandwich_vcov(meat, bread)
  } else if (S7::S7_inherits(design, survey_replicate)) {
    .glm_replicate_vcov(fit, design, row_mask, domain_mask, mm)
  } else if (S7::S7_inherits(design, survey_nonprob)) {
    if (.nonprob_has_repweights(design)) {
      .glm_replicate_vcov(fit, design, row_mask, domain_mask, mm)
    } else {
      .warn_nonprob_srs_fallback()
      .glm_calibrated_vcov(fit, design, row_mask, domain_mask, mm)
    }
  } else {
    cli::cli_abort(
      c(
        "x" = "Unsupported design class {.cls {class(design)[[1L]]}} in GLM.",
        "i" = paste0(
          "Use {.fn as_survey}, {.fn as_survey_replicate}, ",
          "or {.fn as_survey_twophase}."
        )
      ),
      call = call,
      class = "surveycore_error_unsupported_class"
    )
  }
}


# ── .glm_replicate_vcov() ─────────────────────────────────────────────────────
#
# Replicate-weight variance for GLM:
#   1. For each replicate r: refit GLM with repweights_r → β̂_r
#   2. Deviation: d_r = β̂_r − β̂
#   3. Var(β̂) = Σ_r c_r * d_r %*% t(d_r)
#
# If a replicate refit fails to converge, warn and use d_r = 0 (zero
# deviation), per spec §8.3.
#
# @param fit         Full-sample stats::glm() result.
# @param design      A survey_replicate object.
# @param row_mask    Rows used in full-sample fit.
# @param domain_mask Domain membership (for in-domain-only refitting).
# @param mm          The fit's model matrix, or NULL to build it here.
# @return p × p matrix.
#' @noRd
.glm_replicate_vcov <- function(
  fit,
  design,
  row_mask,
  domain_mask,
  mm = NULL
) {
  vars <- design@variables
  data <- design@data
  rep_mat <- as.matrix(data[, vars$repweights, drop = FALSE])
  n_rep <- ncol(rep_mat)
  coef_0 <- stats::coef(fit)
  p <- length(coef_0)

  scale <- vars$scale
  rscales <- if (!is.null(vars$rscales)) vars$rscales else rep(1.0, n_rep)
  mse <- isTRUE(vars$mse)

  # Fitting rows: row_mask within the domain (already applied for the main
  # fit; the replicates refit on the same rows).
  fit_rows <- .glm_fit_rows(row_mask, domain_mask, nrow(data))

  # The model matrix, response and offset of the full-sample fit, built
  # once. Their rows are design@data[fit_rows, ], the rows the full fit
  # kept. The response comes from the model frame, not fit$y, so a
  # two-column binomial response reaches glm.fit() as stats::glm() passes
  # it.
  mf <- stats::model.frame(fit)
  x_mat <- if (is.null(mm)) stats::model.matrix(fit) else mm
  y_vec <- stats::model.response(mf, "any")
  if (length(dim(y_vec)) == 1L) {
    y_vec <- drop(y_vec)
  }
  offset <- stats::model.offset(mf)
  fam <- stats::family(fit)
  has_intercept <- attr(stats::terms(fit), "intercept") > 0L

  # A gaussian identity-link fit solves each replicate as one weighted
  # least-squares fit, the solution glm.fit() reaches in its first IRLS
  # step; .glm_rep_wls_ok() names the control settings that keep a fit on
  # glm.fit(). The rank tolerance is control$tol where glm.control() has
  # one, else the value glm.fit() uses.
  ctl <- fit$control
  use_wls <- .glm_rep_wls_ok(fam, ctl)
  wls_tol <- if (is.null(ctl$tol)) min(1e-7, ctl$epsilon / 1000) else ctl$tol

  rep_coefs <- matrix(NA_real_, nrow = n_rep, ncol = p)
  # The gaussian identity-link replicates are solved together from one
  # cross product. The loop below refits the replicates that solve left.
  to_refit <- seq_len(n_rep)
  if (use_wls) {
    rep_coefs <- .glm_wls_refit_all(
      x_mat,
      y_vec,
      rep_mat[fit_rows, , drop = FALSE],
      offset = offset,
      r_full = .glm_qr_r(fit, p),
      tol = wls_tol
    )
    to_refit <- which(rowSums(is.na(rep_coefs)) > 0L)
  }

  for (r in to_refit) {
    # Each refit gets its replicate weights divided by their sum, starts at
    # the full-sample coefficients and uses the full fit's control, as
    # survey::svyglm() refits a replicate design (#456). glm.fit() on the
    # matrix built above gives the coefficients stats::glm() gives, without
    # a new model frame per replicate.
    wr <- rep_mat[fit_rows, r]
    rep_coefs[r, ] <- if (use_wls) {
      .glm_wls_refit(x_mat, y_vec, wr / sum(wr), offset, wls_tol) %||% coef_0
    } else {
      .glm_refit_one(
        x_mat,
        y_vec,
        weights = wr / sum(wr),
        offset = offset,
        fit = fit,
        family = fam,
        intercept = has_intercept,
        r = r,
        n_rep = n_rep
      )
    }
  }

  .glm_rep_sigma(rep_coefs, coef_0, rscales, scale, mse)
}

# Do the replicates of .glm_replicate_vcov() take the one-QR solve? A
# gaussian identity-link fit does, unless a control setting keeps it on
# glm.fit(): maxit = 1 stops glm.fit() before its convergence check passes,
# and wtol > 0 (glm.control() in R > 4.6) makes glm.fit() treat weights at
# or below wtol * sum(w) as 0, which the solve does not do.
.glm_rep_wls_ok <- function(fam, ctl) {
  identical(fam$family, "gaussian") &&
    identical(fam$link, "identity") &&
    ctl$maxit >= 2L &&
    (is.null(ctl$wtol) || ctl$wtol == 0)
}

# One replicate refit of .glm_replicate_vcov() with stats::glm.fit(): it
# starts at the full-sample coefficients and uses the full fit's control.
# A refit that fails or does not converge gives the full-sample coefficients
# (a zero deviation); one that does not converge warns first.
#
# @param x, y      The full-sample model matrix and response.
# @param weights   This replicate's weights, divided by their sum.
# @param offset    Offset vector, or NULL.
# @param fit       The full-sample stats::glm() result.
# @param family    The family object.
# @param intercept TRUE when the model has an intercept.
# @param r, n_rep  The replicate number and the replicate count, for the
#   warning.
# @return Coefficient vector.
#' @noRd
.glm_refit_one <- function(
  x,
  y,
  weights,
  offset,
  fit,
  family,
  intercept,
  r,
  n_rep
) {
  coef_0 <- stats::coef(fit)
  fit_r <- tryCatch(
    suppressWarnings(
      stats::glm.fit(
        x = x,
        y = y,
        weights = weights,
        start = coef_0,
        offset = offset,
        family = family,
        control = fit$control,
        intercept = intercept
      )
    ),
    error = function(e) NULL
  )

  if (is.null(fit_r) || !fit_r$converged) {
    if (!is.null(fit_r) && !fit_r$converged) {
      cli::cli_warn(
        c(
          "!" = "Replicate {r} of {n_rep} did not converge.",
          "i" = "Using zero deviation for this replicate."
        ),
        class = "surveycore_warning_glm_convergence"
      )
    }
    coef_0 # zero deviation
  } else {
    stats::coef(fit_r)
  }
}

# The replicate variance of .glm_replicate_vcov():
#   scale * sum_r rscales_r * d_r d_r', d_r = rep_coefs[r, ] - center.
# The center is the full-sample coefficients when mse is TRUE, else the mean
# of the complete replicate rows with a positive rscale.
#
# @param rep_coefs R x p matrix of replicate coefficients.
# @param coef_0    Full-sample coefficients.
# @param rscales, scale, mse  The design's replicate settings.
# @return p x p matrix.
#' @noRd
.glm_rep_sigma <- function(rep_coefs, coef_0, rscales, scale, mse) {
  p <- length(coef_0)
  sigma <- matrix(0.0, p, p)
  center <- if (mse) coef_0 else NULL
  if (!mse) {
    ok <- !apply(rep_coefs, 1L, anyNA)
    center <- colMeans(rep_coefs[ok & rscales > 0, , drop = FALSE])
  }

  for (r in seq_len(nrow(rep_coefs))) {
    d_r <- rep_coefs[r, ] - center
    sigma <- sigma + rscales[r] * outer(d_r, d_r)
  }
  sigma * scale
}


# ── .glm_wls_refit() ──────────────────────────────────────────────────────────
#
# One replicate refit of a gaussian identity-link GLM as one weighted
# least-squares solve. stats::glm.fit() reaches the same solution in its
# first IRLS iteration: for this family the working response is y - offset
# and the working weights are the prior weights. This helper runs that
# iteration once, with glm.fit()'s QR routine (.lm.fit(), the C routine
# Cdqrls) and rank tolerance, on the rows with a positive weight. A row
# with a negative weight is left out, as glm.fit() leaves it out.
#
# It returns NULL where stats::glm.fit() raises an error: a weight that is
# not finite, such as the NaN of a replicate with weight 0 on every row,
# divided by its sum. An aliased column gets NA, as glm.fit() gives it.
#
# @param x      Model matrix of the full-sample fit.
# @param y      Numeric response.
# @param w      Prior weights for this replicate.
# @param offset Offset vector, or NULL.
# @param tol    Rank tolerance, min(1e-7, control$epsilon / 1000).
# @return Named coefficient vector, or NULL.
#' @noRd
.glm_wls_refit <- function(x, y, w, offset, tol) {
  if (!all(is.finite(w))) {
    return(NULL)
  }
  good <- w > 0
  z <- if (is.null(offset)) y else y - offset
  sw <- sqrt(w[good])
  qr_fit <- stats::.lm.fit(
    x[good, , drop = FALSE] * sw,
    z[good] * sw,
    tol = tol
  )
  coef <- qr_fit$coefficients
  p <- ncol(x)
  if (qr_fit$rank < p) {
    coef[seq.int(qr_fit$rank + 1L, p)] <- NA_real_
  }
  coef[qr_fit$pivot] <- coef
  names(coef) <- colnames(x)
  coef
}


# ── .glm_qr_r() ───────────────────────────────────────────────────────────────
#
# The p x p R factor of the full-sample fit's QR, or NULL when the fit has
# no QR, a rank below p or a pivot: .glm_wls_refit_all() then solves nothing.
#
# @param fit A stats::glm() result.
# @param p   Number of coefficients.
# @return Upper-triangular p x p matrix, or NULL.
#' @noRd
.glm_qr_r <- function(fit, p) {
  qr_fit <- fit$qr
  if (is.null(qr_fit) || fit$rank < p || !identical(qr_fit$pivot, seq_len(p))) {
    return(NULL)
  }
  r_full <- qr_fit$qr[seq_len(p), seq_len(p), drop = FALSE]
  r_full[lower.tri(r_full)] <- 0
  r_full
}


# ── .glm_wls_refit_all() ──────────────────────────────────────────────────────
#
# Every gaussian identity-link replicate refit from one cross product.
# Replicate r solves the normal equations (X' W_r X) b = X' W_r z, z = y -
# offset. The sums for all replicates come from one crossprod() of the
# n x R replicate weights with the column products, so the loop over
# replicates handles p x p matrices only.
#
# Normal equations square the condition number, where the QR of
# .glm_wls_refit() does not. So X is first multiplied by the inverse of the
# R factor of the full-sample fit's QR: X' W X is then near the identity
# for weights near the full-sample weights, and each replicate's chol()
# works on a matrix with a small condition number. The coefficients agree
# with .glm_wls_refit() to rounding.
#
# A row of NA leaves replicate r to .glm_wls_refit(), which handles it as
# today. That happens when:
#   - a weight is negative (.glm_wls_refit() drops those rows) or not finite,
#     or the weights sum to 0 or less;
#   - chol() fails;
#   - a column has weighted norm 0, or a pivot of the replicate's R factor
#     is less than 1000 * tol times the column's weighted norm. .lm.fit()
#     (LINPACK dqrdc2) treats a column as aliased below tol times that norm,
#     so every replicate near its rank test goes to the QR and gets the QR's
#     answer. The pivot of the replicate's R factor for X is the pivot of
#     chol() times the pivot of the full-sample R factor.
#
# @param x      Model matrix of the full-sample fit.
# @param y      Numeric response.
# @param w      n x R replicate weights on the rows of x.
# @param offset Offset vector, or NULL.
# @param r_full .glm_qr_r() of the full-sample fit, or NULL.
# @param tol    Rank tolerance of .glm_wls_refit().
# @return R x p matrix of coefficients; NA rows for the replicates left to
#   .glm_wls_refit().
#' @noRd
.glm_wls_refit_all <- function(x, y, w, offset, r_full, tol) {
  n_rep <- ncol(w)
  p <- ncol(x)
  out <- matrix(NA_real_, n_rep, p)
  if (is.null(r_full) || p == 0L) {
    return(out)
  }
  r_inv <- backsolve(r_full, diag(p))
  if (!all(is.finite(r_inv))) {
    return(out)
  }
  # as.numeric() drops the dim of a 1-d array response.
  z <- as.numeric(if (is.null(offset)) y else y - offset)
  xt <- x %*% r_inv
  pairs <- which(upper.tri(diag(p), diag = TRUE), arr.ind = TRUE)
  n_pair <- nrow(pairs)
  sums <- crossprod(
    w,
    cbind(xt[, pairs[, 1L]] * xt[, pairs[, 2L]], xt * z, x^2)
  )
  total <- colSums(w)
  usable <- is.finite(total) & total > 0 & colSums(w < 0) == 0
  pair_idx <- seq_len(n_pair)
  rhs_idx <- n_pair + seq_len(p)
  norm_idx <- n_pair + p + seq_len(p)
  r_diag <- abs(diag(r_full))
  for (r in which(usable)) {
    a <- matrix(0, p, p)
    a[pairs] <- sums[r, pair_idx]
    a[pairs[, 2:1, drop = FALSE]] <- sums[r, pair_idx]
    ch <- tryCatch(chol(a), error = function(e) NULL)
    if (is.null(ch)) {
      next
    }
    col_norm <- sqrt(sums[r, norm_idx])
    if (
      any(col_norm == 0) ||
        any(abs(diag(ch)) * r_diag < 1000 * tol * col_norm)
    ) {
      next
    }
    b <- backsolve(ch, backsolve(ch, sums[r, rhs_idx], transpose = TRUE))
    out[r, ] <- drop(r_inv %*% b)
  }
  out
}


# ── .glm_calibrated_vcov() ────────────────────────────────────────────────────
#
# SRS score-based sandwich for survey_nonprob designs:
#   meat = (1 - f) * n/(n-1) * sum_i (u_i - ubar)(u_i - ubar)'
#
# where u_i = w_i * x_i * e_i (pre-weighted scores from .glm_score()), n is
# nrow(design@data), and u_i = 0 on rows outside the fit (issue #437).
#
# Uses the full p × p covariance matrix — off-diagonal terms are
# required when bread is non-diagonal (multiple predictors).
#
# survey_nonprob has no FPC, so f = 0 (infinite population).
#
# @param fit         Full-sample stats::glm() result.
# @param design      A survey_nonprob object.
# @param row_mask    Rows used in fitting.
# @param domain_mask Domain indicator.
# @param mm          The fit's model matrix, or NULL.
# @return p × p matrix.
#' @noRd
.glm_calibrated_vcov <- function(
  fit,
  design,
  row_mask,
  domain_mask,
  mm = NULL
) {
  bread <- .glm_bread(fit)
  score_mat <- .glm_score(fit, design, row_mask, domain_mask, mm)

  n_full <- nrow(design@data)

  # Use only rows that contributed to the fit for variance estimation
  fit_rows <- .glm_fit_rows(row_mask, domain_mask, n_full)

  # survey_nonprob has no FPC → f = 0 (infinite population assumption)
  f <- 0

  # p × p covariance of score columns (includes off-diagonals).
  # score_used rows = u_i = w_i * x_i * e_i (pre-weighted scores).
  # SRS sandwich: Var(Σ u_i) = (1-f) * n/(n-1) * Σ (u_i - ubar)(u_i - ubar)'.
  # n is the FULL sample size, not the count of fitted rows (issue #437).
  # Rows outside the domain or dropped for NA have score 0 and are still
  # terms of the sum, so ubar is taken over all n rows. This is what
  # survey::svyglm() computes on a subset design.
  score_used <- score_mat[fit_rows, , drop = FALSE]
  ubar <- colSums(score_used) / n_full
  meat <- (1 - f) *
    (n_full / (n_full - 1L)) *
    (crossprod(score_used) - n_full * tcrossprod(ubar))

  .glm_sandwich_vcov(meat, bread)
}


# ── .glm_check_predictor_levels() ─────────────────────────────────────────────
#
# Refuse a factor or character predictor with fewer than 2 levels among the
# rows the fit uses (#461). stats::model.matrix() sets contrasts on every
# factor and character column of the model frame except the response, and
# contrasts() raises an untyped base error on a column with one level. The
# model frame is built as stats::glm() builds it: the same na.action, with
# unused factor levels dropped. A column that already carries a contrasts
# attribute is skipped, because model.matrix() does not set one on it. A
# logical column is skipped too: contrasts() gives it the levels FALSE and
# TRUE, so a one-value logical reaches the singular-matrix check instead.
#
# @param formula   Model formula.
# @param data      The in-domain rows passed to stats::glm().
# @param na_action The na.action passed to stats::glm().
# @param call      The call the error names: survey_glm()'s.
# @return invisible(TRUE); raises surveycore_error_predictor_one_level.
#' @noRd
.glm_check_predictor_levels <- function(
  formula,
  data,
  na_action,
  call = rlang::caller_env()
) {
  mf <- stats::model.frame(
    formula,
    data = data,
    na.action = na_action,
    drop.unused.levels = TRUE
  )
  resp <- attr(attr(mf, "terms"), "response")
  cols <- if (resp > 0L) names(mf)[-resp] else names(mf)
  for (col in cols) {
    x <- mf[[col]]
    if (!(is.factor(x) || is.character(x))) {
      next
    }
    if (!is.null(attr(x, "contrasts"))) {
      next
    }
    n_levels <- if (is.factor(x)) {
      nlevels(x)
    } else {
      length(unique(x[!is.na(x)]))
    }
    if (n_levels < 2L) {
      cli::cli_abort(
        c(
          "x" = paste0(
            "Predictor {.field {col}} has {n_levels} level{?s} in the ",
            "rows used in the fit."
          ),
          "i" = "A factor predictor needs at least 2 levels.",
          "v" = paste0(
            "Remove {.field {col}} from the model, or use a domain where ",
            "it has at least 2 levels."
          )
        ),
        class = "surveycore_error_predictor_one_level",
        call = call
      )
    }
  }
  invisible(TRUE)
}


# ── .glm_frame_levels_ok() ────────────────────────────────────────────────────
#
# The test of .glm_check_predictor_levels() read off the model frame that
# stats::glm() built, so the frame is not built a second time. FALSE means
# "run the full check": a factor or character predictor, with no contrasts
# attribute, that has fewer than 2 levels present. glm()'s frame holds the
# rows na.action kept and, like the full check's frame, drops unused factor
# levels. Only the formula's variables are read, not the "(weights)" column
# glm() adds.
#
# @param mf The model frame of the fit, fit$model.
# @return TRUE or FALSE.
#' @noRd
.glm_frame_levels_ok <- function(mf) {
  if (is.null(mf)) {
    return(FALSE)
  }
  tt <- attr(mf, "terms")
  resp <- attr(tt, "response")
  for (j in setdiff(seq_len(length(attr(tt, "variables")) - 1L), resp)) {
    x <- mf[[j]]
    if (!(is.factor(x) || is.character(x)) || !is.null(attr(x, "contrasts"))) {
      next
    }
    n_levels <- if (is.factor(x)) {
      sum(tabulate(unclass(x), nlevels(x)) > 0L)
    } else {
      length(unique(x[!is.na(x)]))
    }
    if (n_levels < 2L) {
      return(FALSE)
    }
  }
  TRUE
}


# ── .glm_fit_data() ───────────────────────────────────────────────────────────
#
# The data passed to stats::glm(): the in-domain rows of the columns the
# formula names, not of every column. survey_glm() has already refused a
# formula variable that is not a data column, `.` included. Every row in
# the domain skips the row subset.
#
# @param design      Survey design object.
# @param domain_mask Logical, full length.
# @param formula     Model formula.
# @return A data frame.
#' @noRd
.glm_fit_data <- function(design, domain_mask, formula) {
  data <- design@data
  cols <- intersect(names(data), all.vars(formula))
  if (all(domain_mask)) {
    data[cols]
  } else {
    data[domain_mask, cols, drop = FALSE]
  }
}


# ── .glm_run() ────────────────────────────────────────────────────────────────
#
# stats::glm() on glm_args. A gaussian identity-link fit runs one IRLS
# iteration (maxit = 1): its working response is y - offset and its working
# weights are the prior weights, so the first weighted QR is the solution
# and the second iteration only confirms it. The fit gets back what the
# 2-iteration fit holds: control, call$control, iter = 2 and converged =
# TRUE. A fit that converges in its first iteration keeps iter = 1, as
# today. Only the two "did not converge" warnings of the 1-iteration call
# are muffled: the fit's, and the null-deviance refit's. When the call ends
# in an error, they are raised again before the error.
#
# The second iteration's deviance agrees with the first to rounding, so it
# converges for any epsilon of 1e-8 or more. Other control values, trace
# output, and a start, etastart or mustart keep the full glm() call.
#
# @param glm_args The arguments for stats::glm(); control is a glm.control()
#   list.
# @return A stats::glm() result.
#' @noRd
.glm_run <- function(glm_args) {
  if (!.glm_one_qr_ok(glm_args)) {
    return(do.call(stats::glm, glm_args))
  }
  ctl <- glm_args$control
  glm_args$control$maxit <- 1L
  # With an offset and an intercept, glm() fits the null model again for the
  # null deviance, also with maxit = 1; its one QR is exact as well.
  no_conv <- c(
    gettext("glm.fit: algorithm did not converge", domain = "R-stats"),
    gettext(
      paste0(
        "fitting to calculate the null deviance did not converge -- ",
        "increase 'maxit'?"
      ),
      domain = "R-stats"
    )
  )
  muted <- list()
  fit <- withCallingHandlers(
    do.call(stats::glm, glm_args),
    warning = function(w) {
      if (conditionMessage(w) %in% no_conv) {
        muted[[length(muted) + 1L]] <<- w
        invokeRestart("muffleWarning")
      }
    },
    # A fit that ends in an error had no complete first iteration (no row
    # has a positive weight). Its "did not converge" warnings are real, so
    # they are raised again before the error, as the full glm() raises them.
    error = function(e) {
      for (w in muted) {
        rlang::cnd_signal(w)
      }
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

# Does .glm_run() take the one-QR route for glm_args?
.glm_one_qr_ok <- function(glm_args) {
  fam <- glm_args$family
  ctl <- glm_args$control
  no_start <- is.null(glm_args$start) &&
    is.null(glm_args$etastart) &&
    is.null(glm_args$mustart)
  default_like <- ctl$maxit >= 2L &&
    ctl$epsilon >= 1e-8 &&
    !isTRUE(ctl$trace)
  identical(fam$family, "gaussian") &&
    identical(fam$link, "identity") &&
    default_like &&
    no_start
}


# ── .glm_fit_checked() ────────────────────────────────────────────────────────
#
# Fit the GLM, then check the predictor levels on the fit's own frame
# (.glm_frame_levels_ok()). The warnings the fit raises are held until the
# check is done. The full .glm_check_predictor_levels() runs on its own
# frame, as it ran before the fit until this check moved here, when:
#   - the fit fails;
#   - the frame fails the quick test;
#   - glm() raised a warning while it built its model frame, such as
#     "contrasts dropped from factor ... due to missing levels" or a
#     "NaNs produced" from log() of a negative value. The handler sees it
#     before any suppression. The full check builds the same frame, so it
#     raises those warnings again, as it did before the fit, and it sees a
#     factor whose contrasts attribute glm()'s frame dropped.
# So:
#   - a predictor with one level aborts with surveycore_error_predictor_one
#     _level, and no warning of the fit comes before the abort;
#   - otherwise the held warnings are raised again in order
#     (rlang::cnd_signal() of the same condition objects), then the fit's
#     error, if any, goes on. The error is never caught: the check runs in
#     a calling handler while it is signalled.
#
# @param glm_args  Arguments for stats::glm().
# @param suppress  TRUE to suppress every warning of the fit (binomial
#   families, quiet = TRUE). The check's warnings are not suppressed.
# @param formula, fit_data, na_action, call  For the full check.
# @return A stats::glm() result.
#' @noRd
.glm_fit_checked <- function(
  glm_args,
  suppress,
  formula,
  fit_data,
  na_action,
  call = rlang::caller_env()
) {
  held <- list()
  frame_warned <- FALSE
  run <- function() {
    withCallingHandlers(
      .glm_run(glm_args),
      warning = function(w) {
        if (.glm_in_model_frame()) {
          frame_warned <<- TRUE
        }
      }
    )
  }
  release <- function(check) {
    if (check) {
      .glm_check_predictor_levels(formula, fit_data, na_action, call = call)
    }
    for (w in held) {
      rlang::cnd_signal(w)
    }
  }
  fit <- withCallingHandlers(
    if (suppress) suppressWarnings(run()) else run(),
    warning = function(w) {
      held[[length(held) + 1L]] <<- w
      invokeRestart("muffleWarning")
    },
    # The fit's error is not caught: the check runs while it is signalled,
    # and when the check passes the same error goes on unchanged.
    error = function(e) release(check = TRUE)
  )
  release(check = frame_warned || !.glm_frame_levels_ok(fit$model))
  fit
}

# Is stats::model.frame.default() one of the calls on the stack?
.glm_in_model_frame <- function() {
  for (i in seq_len(sys.nframe())) {
    if (identical(sys.function(i), stats::model.frame.default)) {
      return(TRUE)
    }
  }
  FALSE
}


# ── .glm_degrees_of_freedom() ─────────────────────────────────────────────────
#
# Compute design-based degf and warn if clamping is needed.
#
# @param design     Survey design object.
# @param n_coef     Total coefficients p (including intercept).
# @param rows       Logical, full length: the rows the df counts. For a
#                   Taylor or two-phase design these are the rows used in the
#                   fit, as survey::svyglm() takes degf() of the subset,
#                   complete-case design (#326). For a replicate design they
#                   are the in-domain rows before the NA drop (#399).
# @param degf_raw   .degf(design, rows), or NULL to compute it here.
#                   get_anova() passes the full model's value for a reduced
#                   model fitted on the same rows; the check below still runs.
# @return Numeric(1): max(1, .degf(design, rows)); the residual df
#   .degf(design, rows) - (p - 1) is clamped in .glm_confint().
#' @noRd
.glm_degrees_of_freedom <- function(design, n_coef, rows, degf_raw = NULL) {
  if (is.null(degf_raw)) {
    degf_raw <- .degf(design, rows = rows)
  }
  df_resid <- degf_raw - (n_coef - 1L)
  if (df_resid <= 0) {
    cli::cli_warn(
      c(
        "!" = paste0(
          "Design degrees of freedom (",
          degf_raw,
          ") minus model ",
          "parameters (",
          n_coef - 1L,
          ") is \u2264 0. ",
          "Clamping {.code df_residual = 1}."
        ),
        "i" = "CI bounds and p-values are conservative."
      ),
      class = "surveycore_warning_insufficient_df"
    )
  }
  degf_raw # store the raw degf; clamping happens in .glm_confint()
}


# ── .glm_finish() ─────────────────────────────────────────────────────────────
#
# The steps of survey_glm() after the fit: the convergence warning, the
# singular and separation checks, the design-based variance, the degrees of
# freedom and the survey_glm_fit object. get_anova() runs them on a reduced
# model that it fits from the full model's matrix (.refit_from_full() in
# R/glm-anova.R), so both routes run one copy of these steps.
#
# @param fit         A stats::glm() result, or a glm object put together as
#   stats::glm() puts one together.
# @param design      Survey design object.
# @param formula     Model formula.
# @param family      The family object the fit used.
# @param wt_fit      Numeric: the raw weights of the rows in domain_mask.
# @param domain_mask Logical, full length: .glm_fit_domain(design).
# @param quiet       TRUE muffles the convergence warnings.
# @param fit_call    The call stored in @call.
# @param variance    FALSE stores an NA variance, for a fit whose variance
#   nothing reads (get_anova()'s last reduced model).
# @param degf        The design df, or NULL to compute it. get_anova()
#   passes the full model's value for a reduced model on the same rows.
# @param call        The call that errors name: survey_glm()'s.
# @return A survey_glm_fit object.
#' @noRd
.glm_finish <- function(
  fit,
  design,
  formula,
  family,
  wt_fit,
  domain_mask,
  quiet,
  fit_call,
  variance = TRUE,
  degf = NULL,
  call = rlang::caller_env()
) {
  domain_idx <- which(domain_mask)
  is_binomial <- identical(family$family, "binomial") ||
    identical(family$family, "quasibinomial")

  # Convergence warning (suppressed when quiet = TRUE; status still in
  # @converged)
  if (!fit$converged && !quiet) {
    cli::cli_warn(
      c(
        "!" = "{.fn survey_glm} did not converge.",
        "i" = "Increase {.arg control$maxit} or simplify the model."
      ),
      class = "surveycore_warning_glm_convergence"
    )
  }

  # Singular / aliased model matrix
  if (any(is.na(stats::coef(fit)))) {
    cli::cli_abort(
      c(
        "x" = "Model matrix is singular.",
        "i" = "Check for perfect collinearity or empty factor levels."
      ),
      call = call,
      class = "surveycore_error_singular_model_matrix"
    )
  }

  # Perfect separation (binomial)
  if (is_binomial) {
    fv <- fit$fitted.values # unpadded for na.exclude (#536)
    if (any(fv <= .Machine$double.eps | fv >= 1 - .Machine$double.eps)) {
      cli::cli_warn(
        c(
          "!" = paste0(
            "Fitted probabilities are numerically 0 or 1. ",
            "Perfect or quasi-complete separation may have occurred."
          )
        ),
        class = "surveycore_warning_perfect_separation"
      )
    }
  }

  # ── Compute design-based variance ─────────────────────────────────────────
  # Determine which rows of design@data were used in the fit (after na.action)
  # stats::glm() drops rows with NA via na.action; use the na.action attribute
  # on the model frame to find which rows were kept.
  mf <- stats::model.frame(fit)
  na_idx <- attr(mf, "na.action") # indices of dropped rows (in fit_data)

  # Translate to indices in full design@data
  if (!is.null(na_idx)) {
    used_in_fit <- domain_idx[-na_idx]
  } else {
    used_in_fit <- domain_idx
  }

  # Build full-length domain indicator for score zeroing
  domain_for_score <- logical(nrow(design@data))
  domain_for_score[used_in_fit] <- TRUE

  # Rows with an NA in a model variable, which leave a two-phase design as in
  # survey's na.rm = TRUE (issue #485): in the domain, the rows na.action
  # dropped; outside it, the rows with an incomplete model frame. The cells
  # of get_means() and the other analysis functions drop the same rows.
  dropped <- logical(nrow(design@data))
  if (S7::S7_inherits(design, survey_twophase)) {
    mf_all <- stats::model.frame(
      stats::formula(fit),
      data = design@data,
      na.action = stats::na.pass
    )
    dropped <- !stats::complete.cases(mf_all) & !domain_mask
    if (!is.null(na_idx)) {
      dropped[domain_idx[na_idx]] <- TRUE
    }
  }

  # The model matrix is built once: the variance step and term_assign both
  # read it.
  mm <- stats::model.matrix(fit)

  coef_names <- names(stats::coef(fit))
  vcov_mat <- if (!variance) {
    matrix(NA_real_, length(coef_names), length(coef_names))
  } else if (quiet) {
    withCallingHandlers(
      .glm_vcov_dispatch(
        fit,
        design,
        row_mask = used_in_fit,
        domain_mask = domain_for_score,
        dropped = dropped,
        mm = mm,
        call = call
      ),
      surveycore_warning_glm_convergence = function(w) {
        invokeRestart("muffleWarning")
      }
    )
  } else {
    .glm_vcov_dispatch(
      fit,
      design,
      row_mask = used_in_fit,
      domain_mask = domain_for_score,
      dropped = dropped,
      mm = mm,
      call = call
    )
  }

  # Name the vcov matrix
  dimnames(vcov_mat) <- list(coef_names, coef_names)

  # ── Check degf and assemble survey_glm_fit ────────────────────────────────
  # survey::svyglm() takes degf() of a replicate design before it drops the
  # rows with NA (svyglm.svyrep.design), and of a Taylor or two-phase design
  # after it drops them (svyglm.survey.design). Match each (#399). A
  # survey_nonprob design follows the survey class it converts to (#443).
  is_nonprob_rep <- S7::S7_inherits(design, survey_nonprob) &&
    .nonprob_has_repweights(design)
  degf_rows <- if (
    S7::S7_inherits(design, survey_replicate) || is_nonprob_rep
  ) {
    domain_mask
  } else {
    domain_for_score
  }
  degf_val <- .glm_degrees_of_freedom(
    design,
    n_coef = length(coef_names),
    rows = degf_rows,
    degf_raw = degf
  )

  # The fitted values and working residuals are stored for the rows the fit
  # used. fitted() and residuals() pad them for na.exclude (#536).
  glm_fit <- survey_glm_fit(
    coefficients = stats::coef(fit),
    vcov = vcov_mat,
    fitted_values = as.numeric(fit$fitted.values),
    residuals = as.numeric(fit$residuals),
    weights = if (!is.null(na_idx)) {
      as.numeric(wt_fit[-na_idx])
    } else {
      as.numeric(wt_fit)
    },
    design = design,
    degf = degf_val,
    family = as.list(family),
    formula = formula,
    null_deviance = fit$null.deviance,
    deviance = fit$deviance,
    df_null = as.numeric(fit$df.null),
    df_residual = as.numeric(fit$df.residual),
    converged = isTRUE(fit$converged),
    fit_ = fit,
    term_assign = as.integer(attr(mm, "assign"))
  )
  # `call` is set after construction: S7 1.0.0 drops it when passed to the
  # constructor (RConsortium/S7#798). See .set_call() in R/utils.R.
  .set_call(glm_fit, fit_call)
}


# ── survey_glm() input checks ─────────────────────────────────────────────────
#
# The checks survey_glm() runs before its fit, in the order it runs them.
# `call` is survey_glm()'s own frame: errors name survey_glm(), as they do
# when cli_abort() is called from survey_glm() itself.

# Warn that a grouped design's @groups is ignored.
#' @noRd
.glm_warn_groups <- function(design) {
  if (length(design@groups) > 0L) {
    cli::cli_warn(
      c(
        "!" = "{.fn survey_glm} does not support grouped designs.",
        "i" = paste0(
          "The {.field @groups} property is ignored. ",
          "Use {.fn surveytidy::group_by} after fitting to group results."
        )
      ),
      class = "surveycore_warning_groups_ignored_in_glm"
    )
  }
  invisible(TRUE)
}

# The model formula: `formula`, or the one built from `response` and
# `predictors`. Refuses both forms at once, no formula, a formula that is
# not a formula object, and a cbind() response.
#
# @return A formula.
#' @noRd
.glm_resolve_formula <- function(formula, response, predictors, call) {
  has_formula <- !is.null(formula)
  has_response <- !is.null(response)
  has_predictors <- !is.null(predictors)

  if (has_formula && (has_response || has_predictors)) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg formula} and {.arg response}/{.arg predictors} ",
          "are mutually exclusive."
        ),
        "i" = paste0(
          "Specify the model using either {.arg formula} or ",
          "{.arg response}/{.arg predictors}, not both."
        )
      ),
      call = call,
      class = "surveycore_error_formula_conflict"
    )
  }

  if (!has_formula && !has_response && !has_predictors) {
    cli::cli_abort(
      c("x" = "{.arg formula} is required."),
      call = call,
      class = "surveycore_error_formula_missing"
    )
  }

  if (!has_formula && !has_response && has_predictors) {
    cli::cli_abort(
      c(
        "x" = "{.arg formula} is required.",
        "i" = "{.arg response} is required when using {.arg predictors}."
      ),
      call = call,
      class = "surveycore_error_formula_missing"
    )
  }

  # Build formula from programmatic interface
  if (!has_formula && has_response) {
    formula <- stats::reformulate(
      termlabels = if (!is.null(predictors)) predictors else "1",
      response = response
    )
    # Reset environment: reformulate() inherits the calling frame, which
    # would embed its local variables in the stored object. Use baseenv() so
    # the stored formula is portable and CRAN-policy compliant (no reliance
    # on .GlobalEnv).
    environment(formula) <- baseenv()
  }

  # Validate formula type
  if (!inherits(formula, "formula")) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.arg formula} must be a formula object, ",
          "not {.cls {class(formula)[1]}}."
        )
      ),
      call = call,
      class = "surveycore_error_formula_invalid"
    )
  }

  # Check for cbind() LHS (multinomial — unsupported)
  lhs <- formula[[2L]]
  if (is.call(lhs) && identical(lhs[[1L]], quote(cbind))) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "{.code cbind()} on the left-hand side of {.arg formula} ",
          "is not supported."
        ),
        "i" = paste0(
          "Multinomial logistic regression is deferred to a later phase. ",
          "Use a single binary or continuous response variable."
        )
      ),
      call = call,
      class = "surveycore_error_cbind_response_unsupported"
    )
  }

  formula
}

# The response and predictor variables of `formula`. Refuses a response or
# predictor that is not a data column; warns when the response is a design
# variable.
#
# @return list(resp_vars, pred_vars).
#' @noRd
.glm_check_model_vars <- function(design, formula, call) {
  resp_vars <- all.vars(formula[[2L]])
  missing_resp <- setdiff(resp_vars, names(design@data))
  if (length(missing_resp) > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Response variable {.field {missing_resp[1L]}} not found ",
          "in survey data."
        )
      ),
      call = call,
      class = "surveycore_error_response_not_found"
    )
  }

  .glm_warn_design_var_response(design, resp_vars)

  pred_vars <- setdiff(all.vars(formula[[3L]]), resp_vars)
  missing_preds <- setdiff(pred_vars, names(design@data))
  if (length(missing_preds) > 0L) {
    cli::cli_abort(
      c(
        "x" = paste0(
          "Predictor {.field {missing_preds[1L]}} not found ",
          "in survey data."
        ),
        "i" = paste0(
          "Available columns: ",
          "{.field {head(names(design@data), 10L)}}."
        )
      ),
      call = call,
      class = "surveycore_error_predictor_not_found"
    )
  }

  list(resp_vars = resp_vars, pred_vars = pred_vars)
}

# Warn once for each response variable that is a design variable.
#' @noRd
.glm_warn_design_var_response <- function(design, resp_vars) {
  design_vars <- c(
    design@variables$ids,
    design@variables$weights,
    design@variables$strata,
    design@variables$fpc
  )
  design_vars <- design_vars[!is.null(design_vars)]
  for (rv in resp_vars) {
    if (rv %in% design_vars) {
      role <- if (rv == design@variables$weights) {
        "weight"
      } else if (rv %in% design@variables$ids) {
        "id"
      } else if (rv == design@variables$strata) {
        "stratum"
      } else {
        "fpc"
      }
      cli::cli_warn(
        c(
          "!" = paste0(
            "Response variable {.field {rv}} is a design variable ",
            "({.field {role}}). Results may be misleading."
          )
        ),
        class = "surveycore_warning_response_is_design_var"
      )
    }
  }
  invisible(TRUE)
}

# Refuse an NA weight among the fitting rows and warn on a non-positive one.
#
# @param wt_fit The raw weights of the domain rows.
#' @noRd
.glm_check_fit_weights <- function(design, wt_fit, call) {
  wt_var <- if (S7::S7_inherits(design, survey_twophase)) {
    NULL # calibrated weight, no single column name
  } else {
    design@variables$weights
  }

  # Check for NA weights. Only the calibrated weights of a two-phase design
  # can reach this point with an NA: the constructors refuse or drop an NA
  # main weight, and .check_unsupported_class() refuses one written later.
  n_na_wt <- sum(is.na(wt_fit))
  if (n_na_wt > 0L) {
    cli::cli_abort(
      c(
        "x" = "Calibrated weights contain {n_na_wt} NA value(s).",
        "i" = paste0(
          "Survey weights must be fully observed. Remove rows with missing ",
          "weights or impute before calling {.fn survey_glm}."
        )
      ),
      call = call,
      class = "surveycore_error_na_weights"
    )
  }

  # Warn for non-positive weights. The survey_nonprob validator accepts a
  # zero weight, which surveywts's adjust_nonresponse() writes into @data
  # after construction, so a nonprob design reaches this branch.
  n_nonpos <- sum(wt_fit <= 0, na.rm = TRUE)
  if (n_nonpos > 0L) {
    msg_nonpos_x <- if (S7::S7_inherits(design, survey_twophase)) {
      "Calibrated weights contain {n_nonpos} non-positive value(s)."
    } else {
      paste0(
        "Weight column {.field {wt_var}} contains ",
        "{n_nonpos} non-positive value(s)."
      )
    }
    cli::cli_warn(
      c(
        "!" = msg_nonpos_x,
        "i" = paste0(
          "Zero-weight rows are excluded from fitting by {.fn stats::glm}. ",
          "Negative weights are statistically invalid."
        )
      ),
      class = "surveycore_warning_nonpositive_weights"
    )
  }
  invisible(TRUE)
}

# With na.action = na.fail, refuse NA values in the model variables with a
# typed error that lists each column and its NA count.
#
# @param fit_data   The data passed to stats::glm().
# @param model_vars The response and predictor variables.
#' @noRd
.glm_check_na_fail <- function(fit_data, model_vars, call) {
  na_info <- vapply(
    model_vars,
    function(v) {
      col <- fit_data[[v]]
      n_miss <- sum(is.na(col))
      if (n_miss > 0L) paste0(v, " (", n_miss, " NA)") else NA_character_
    },
    character(1L)
  )
  na_info <- na_info[!is.na(na_info)]
  if (length(na_info) > 0L) {
    n_na_cols <- length(na_info)
    cli::cli_abort(
      c(
        "x" = paste0(
          "{n_na_cols} column{?s} in the model {?has/have} NA values ",
          "with {.arg na.action = na.fail}: {.field {na_info}}."
        ),
        "v" = paste0(
          "Set {.arg na.action = na.omit} to drop rows with NA, ",
          "or remove them manually before calling {.fn survey_glm}."
        )
      ),
      call = call,
      class = "surveycore_error_na_in_data"
    )
  }
  invisible(TRUE)
}


# ===========================================================================
# Section 3: survey_glm() constructor
# ===========================================================================

#' Fit a Survey-Weighted Generalised Linear Model
#'
#' Fits a GLM to survey data, producing design-based coefficient estimates
#' and variance-covariance matrix via the Binder (1983) sandwich estimator.
#' All four concrete surveycore design classes are supported
#' (`survey_taylor`, `survey_replicate`, `survey_twophase`, `survey_nonprob`).
#' `survey_collection` inputs are rejected; call `survey_glm()` on each
#' element individually.
#'
#' @param design A survey design object created by [as_survey()],
#'   [as_survey_replicate()], [as_survey_twophase()], or
#'   [as_survey_nonprob()].
#' @param formula A model formula in standard R notation
#'   (e.g. `y ~ x1 + x2`). Mutually exclusive with `response`/`predictors`.
#'   If `NULL` and `response` is also `NULL`, errors with
#'   `surveycore_error_formula_missing`.
#' @param response Character string naming the outcome variable.
#'   Programmatic alternative to `formula`. Mutually exclusive with
#'   `formula`. Use with `predictors` to build a model formula via
#'   `reformulate(predictors, response)`. Suitable for `lapply()` iteration.
#' @param predictors Character vector of predictor variable names. Used with
#'   `response` to build the model formula. If `response` is supplied and
#'   `predictors` is `NULL`, an intercept-only model is fitted.
#' @param family A GLM family object specifying the error distribution and
#'   link function. Default `gaussian()`. Any family accepted by
#'   [stats::glm()] is supported. For `binomial()` and `quasibinomial()`
#'   families, the "non-integer #successes" warning is suppressed because
#'   survey weights are non-integer by design.
#' @param na.action How to handle `NA` values in the model frame.
#'   Default `na.omit` (silently drops rows with any `NA` in model
#'   variables). `na.fail` errors with `surveycore_error_na_in_data` listing
#'   the offending columns and NA counts. `na.exclude` fits as `na.omit`
#'   does, and [residuals()][stats::residuals], [fitted()][stats::fitted]
#'   and [predict()][stats::predict] with no new data then return `NA` at
#'   the dropped rows, as they do for a `stats::glm()` fit. Note: `na.action`
#'   applies only to model frame variables; survey weights are validated
#'   separately.
#' @param start Starting values for the coefficient vector.
#' @param etastart Starting values for the linear predictor.
#' @param mustart Starting values for the mean.
#' @param control A list of GLM control parameters passed to
#'   [stats::glm.control()].
#' @param quiet Logical. If `TRUE`, suppresses convergence warnings emitted by
#'   `survey_glm()` and its internal replicate-weight refitting loop.
#'   Convergence status is always stored in `fit@converged` regardless of this
#'   setting, so non-convergence can still be detected programmatically.
#'   Default `FALSE`.
#'
#' @return A [survey_glm_fit] S7 object.
#'
#' @details
#' **Variance estimation:** Uses the Binder (1983) sandwich estimator, which
#' decomposes into per-observation score vectors passed to the Phase 0
#' variance machinery. The bread `(X'WX)^(-1)` accounts for IRLS working
#' weights and is correct for all GLM families including binomial and
#' Poisson.
#'
#' **`binomial()` family:** Wraps the `stats::glm()` call in
#' `suppressWarnings()` to suppress the "non-integer #successes" warning
#' that fires for every survey-weighted binomial model.
#'
#' **Weights:** `stats::glm()` gets the survey weights divided by their mean
#' over the fitted domain, as in `survey::svyglm()`. The coefficients and
#' their variance do not depend on the scale of the weights. The deviance,
#' the null deviance, the dispersion in [summary()][base::summary] and
#' [logLik()][stats::logLik] are on that scale and match `survey::svyglm()`.
#' The fit is not maximum likelihood, so `logLik()` returns
#' `-deviance / 2` with a warning.
#'
#' **Residuals:** [residuals()][stats::residuals] on the fit takes the types
#' and the default of `residuals()` on a `survey::svyglm()` fit. The default
#' `type` is `"deviance"`. In surveycore 1.2.1 and earlier it was
#' `"response"`, so `residuals(fit)` with no `type` now returns other values.
#' The Pearson residual is `(y - mu) / sqrt(V(mu))` and does not use the
#' weights; in 1.2.1 and earlier it was multiplied by the square root of the
#' normalised weight. The deviance residual uses the normalised weights, as
#' in `survey`.
#' With `NA` rows in the model, `survey`'s Pearson residual is larger or
#' smaller by one constant factor, the square root of the ratio of the mean
#' weight after and before it drops those rows. surveycore does not copy that
#' factor. surveycore returns one value per row used in the fit, for every
#' type. On a domain of a calibrated design or of a `method = "full"`
#' two-phase design, `survey` also returns the zero-weight rows outside the
#' domain (a `NaN` Pearson residual), and on a calibrated design the rows
#' dropped for `NA` (a Pearson residual of 0).
#'
#' **Model comparison:** [AIC()][stats::AIC] returns the design-based AIC of
#' Lumley and Scott (2015), as `survey::svyglm()` does: a named vector of
#' `eff.p` (the effective number of parameters), `AIC` and `deltabar` (the
#' mean design effect), or one row per model when several are passed.
#' `null_has_intercept = FALSE` counts the intercept in `eff.p`.
#' [BIC()][stats::BIC] raises an error, because the design-based BIC
#' compares each model with a maximal model that contains it.
#'
#' **Domain estimation:** Use `surveytidy::filter()` before calling
#' `survey_glm()`. The GLM is fit on in-domain rows only; variance
#' estimation uses the full design for correct design-based SEs. The design
#' degrees of freedom count only the PSUs and strata holding a row used in
#' the fit (in the domain and not dropped by `na.action`), matching
#' `survey::svyglm()` on a `subset()` design. On a replicate design they are
#' the column rank of the replicate weights over the domain rows, minus one.
#' Rows that `na.action` drops still count there, because `survey::svyglm()`
#' takes `survey::degf()` before it drops them.
#'
#' **Calibrated designs:** on a [survey_taylor] design built with
#' `calibration =` (a calibrated, post-stratified or raked design), the
#' variance projects the score vectors on the calibration variables before
#' the design variance, as `survey::svyglm()` does on a
#' `survey::calibrate()` design. A replicate design carries the calibration
#' in its replicate weights instead.
#'
#' **Non-probability designs:** on a [survey_nonprob] design the fit uses the
#' degrees of freedom `survey::svyglm()` uses on the matching `survey` design,
#' so confidence intervals and p-values come from a t or F distribution. With
#' no replicate weights the match is `svydesign(ids = ~1, weights = ~wt)`, and
#' the design df is the rows used in the fit minus one. With replicate weights
#' it is `svrepdesign()`, and the design df is counted as on a replicate
#' design. The other analysis functions, such as [get_means()], keep the
#' normal approximation on such a design, as `survey::svymean()` does.
#'
#' **Multinomial response:** `cbind()` on the LHS of `formula` is not
#' supported. Multinomial logistic regression is deferred to a later phase.
#'
#' **Formula to model matrix:** `survey_glm()` passes the formula to
#' `stats::model.matrix()` via `stats::glm()`. Factor and character predictors
#' are dummy-coded using `model.matrix()` default contrasts (treatment coding:
#' first level as reference). Numeric predictors enter as-is. Interaction
#' terms (`:`, `*`) and inline transformations (`log()`, `I()`) are supported
#' as in any standard R formula. The resulting model matrix is `n x p` where
#' `p` is the number of coefficients including the intercept.
#'
#' **Predictor variable types:** Predictors may be numeric, integer, logical,
#' factor, or character. Character predictors are coerced to factor by
#' `stats::model.matrix()`. Ordered factors use polynomial contrasts by
#' default. All other R types (list columns, complex, raw) will produce an
#' error from `stats::model.matrix()`.
#'
#' **Input assumptions:** surveycore assumes (1) each row of `design@data`
#' represents one sampled unit; (2) survey weights are positive and finite
#' for all rows (validated at construction time); (3) the model formula
#' variables are columns of `design@data`; (4) the design is correctly
#' specified before calling `survey_glm()`. No centering, scaling, or
#' other pre-processing is applied to predictor variables beyond what the
#' formula specifies.
#'
#' **Data transformations:** No automatic transformation is applied to
#' predictor or response variables. Factor encoding is handled by
#' `stats::model.matrix()` using the active contrasts. Link function
#' transformations (e.g. `log` link in `poisson()`) are applied by the
#' family object, not by surveycore. To apply custom transformations, use
#' `I()` or `log()` etc. inside the formula.
#'
#' **Row and column names:** The coefficient vector returned in
#' `fit@coefficients` carries the names produced by `stats::model.matrix()`
#' (e.g. `"(Intercept)"`, `"sexFemale"`, `"age"`). `fit@vcov` carries the
#' same names on rows and columns. `model.frame.survey_glm_fit()` returns the
#' model frame with row names matching the rows used in fitting (i.e. the
#' row names of `design@data` after applying `na.action`). Rows excluded by
#' `na.action = na.omit` do not appear in the model frame.
#'
#' **Missing values:** `na.action` controls handling of `NA` in model frame
#' variables (predictors and response). `na.omit` (default) silently drops
#' rows with any `NA`; the variance estimator uses the full design for
#' correct sandwich SEs. `na.fail` stops with an informative error listing
#' all variables containing `NA` and the row count for each. Survey weights
#' are validated separately at construction time and must not contain `NA`.
#'
#' **Performance:** Runtime scales as O(*n* · *p*²) for the score matrix
#' computation and O(*p*³) for the bread matrix (solve). For Taylor designs,
#' variance estimation adds O(*n* · *H* · *p*²) where *H* is the number of
#' strata. For replicate designs it adds O(*R* · *n* · *p*) where *R* is the
#' number of replicates. The dominant cost for large *n* is typically the
#' `stats::glm()` IRLS fit (O(*n* · *p*² · *I*) per IRLS iteration).
#'
#' @examples
#' d <- as_survey(
#'   gss_2024,
#'   ids = vpsu,
#'   weights = wtssps,
#'   strata = vstrat,
#'   nest = TRUE
#' )
#'
#' # Linear model: respondent age predicted by education and sex
#' fit <- survey_glm(d, age ~ educ + sex)
#' fit@coefficients
#' fit@vcov
#'
#' # Programmatic interface — suitable for lapply()
#' results <- lapply(c("age", "educ"), function(v) {
#'   survey_glm(d, response = v, predictors = "sex")
#' })
#' @references
#' Binder, D.A. (1983) On the variances of asymptotically normal estimators
#' from complex surveys. \emph{International Statistical Review}
#' \bold{51}(3), 279--292.
#'
#' Binder, D.A. (1991) Use of estimating functions for interval estimation
#' from complex surveys. \emph{Proceedings of the American Statistical
#' Association, Section on Survey Research Methods}, 34--42.
#'
#' Lumley, T. and Scott, A. (2014) Tests in surveys with complex sampling.
#' \emph{Journal of the Royal Statistical Society: Series B}
#' \bold{76}(2), 431--452.
#'
#' Lumley, T. and Scott, A. (2015) AIC and BIC for modeling with complex
#' survey data. \emph{Journal of Survey Statistics and Methodology}
#' \bold{3}(1), 1--18.
#'
#' @family constructors
#' @export
survey_glm <- function(
  design,
  formula = NULL,
  response = NULL,
  predictors = NULL,
  family = stats::gaussian(),
  na.action = stats::na.omit,
  start = NULL,
  etastart = NULL,
  mustart = NULL,
  control = list(),
  quiet = FALSE
) {
  if (S7::S7_inherits(design, survey_collection)) {
    fn_name <- "survey_glm"
    cli::cli_abort(
      c(
        "x" = "{.fn {fn_name}} does not yet support {.cls survey_collection} inputs.",
        "i" = paste0(
          "Run {.fn {fn_name}} on each survey individually, or see ",
          "{.topic survey_collection} for the current dispatch coverage."
        )
      ),
      class = "surveycore_error_collection_not_supported_by_fn"
    )
  }
  # Errors below name survey_glm()'s own frame, as cli_abort() does when it
  # is called from survey_glm() itself.
  err_call <- rlang::current_env()

  # ── Step 1: Validate inputs ────────────────────────────────────────────────
  .check_unsupported_class(design, "survey_glm")
  .glm_warn_groups(design)
  formula <- .glm_resolve_formula(formula, response, predictors, err_call)
  model_vars <- .glm_check_model_vars(design, formula, err_call)

  # ── Step 2: Apply domain ───────────────────────────────────────────────────
  domain_mask <- .glm_fit_domain(design)

  fit_data <- .glm_fit_data(design, domain_mask, formula)

  if (nrow(fit_data) == 0L) {
    cli::cli_abort(
      c(
        "x" = "Active domain contains no in-domain rows.",
        "i" = paste0(
          "Apply a less restrictive {.fn surveytidy::filter} before ",
          "calling {.fn survey_glm}."
        )
      ),
      class = "surveycore_error_empty_domain"
    )
  }

  # Row indices (in full design@data) that are in-domain
  domain_idx <- which(domain_mask)

  # ── Step 3: Check weights, apply na.action ─────────────────────────────────
  wt_all <- .get_glm_weights(design)
  wt_fit <- wt_all[domain_idx]
  .glm_check_fit_weights(design, wt_fit, err_call)

  # Check for na.action = na.fail: pre-detect NAs and throw typed error.
  # match.fun() runs here, so a name in `na.action` is looked up from
  # survey_glm()'s caller.
  na_action_fn <- match.fun(na.action)
  if (identical(na_action_fn, stats::na.fail)) {
    .glm_check_na_fail(
      fit_data,
      unique(c(model_vars$resp_vars, model_vars$pred_vars)),
      err_call
    )
  }

  # ── Step 4: Fit weighted GLM ───────────────────────────────────────────────
  fam <- family
  is_binomial <- identical(fam$family, "binomial") ||
    identical(fam$family, "quasibinomial")

  # Use do.call so wt_fit is passed as an already-evaluated numeric vector.
  # stats::glm() uses model.frame.default which evaluates the weights argument
  # in environment(formula), not in survey_glm()'s local frame. do.call()
  # embeds the vector value directly, bypassing the symbol-lookup failure.
  # stats::glm() gets the weights divided by their mean, as survey::svyglm()
  # passes them (#456). The coefficients and the sandwich variance do not
  # depend on the scale of the weights, but the IRLS stop rule, the deviance,
  # the Pearson residuals and the likelihood do: with raw weights in the
  # hundreds a binomial fit can diverge where svyglm() converges.
  wt_scale <- .glm_weight_scale(design, wt_all, domain_idx)
  glm_args <- list(
    formula = formula,
    family = fam,
    data = fit_data,
    weights = wt_fit / wt_scale,
    na.action = na.action,
    start = start,
    etastart = etastart,
    mustart = mustart,
    control = do.call(stats::glm.control, control)
  )

  # suppress: binomial → suppress non-integer #successes;
  # quiet  → also suppress glm.fit convergence warnings from stats.
  # A factor predictor with one level among the rows the fit uses makes
  # model.matrix() raise an untyped base error (#461); .glm_fit_checked()
  # refuses it with a typed error before any warning of the fit.
  fit <- .glm_fit_checked(
    glm_args,
    suppress = is_binomial || quiet,
    formula = formula,
    fit_data = fit_data,
    na_action = na.action
  )

  # get_anova() sets glm_skip_variance for a refit whose variance nothing
  # reads (.refit_drop_terms() in R/glm-anova.R).
  fit_call <- match.call()
  .glm_finish(
    fit,
    design,
    formula,
    family = fam,
    wt_fit = wt_fit,
    domain_mask = domain_mask,
    quiet = quiet,
    fit_call = fit_call,
    variance = !isTRUE(.surveycore_session$glm_skip_variance),
    call = err_call
  )
}
