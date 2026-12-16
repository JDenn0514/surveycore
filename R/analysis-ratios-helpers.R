# R/analysis-ratios-helpers.R
#
# Internal helpers for get_ratios().
#
# Functions:
#   .replicate_ratio_cell() — per-replicate ratio variance
#   .delta_ratio_cell()     — delta-method ratio variance (all other classes)

# ── .replicate_ratio_cell() ───────────────────────────────────────────────────
#
# Compute ratio SE for replicate-weight designs by computing the ratio
# directly for each replicate weight set and using .svy_rep_var().
# Matches survey::svyratio() output exactly for BRR, JK, and bootstrap designs.
#
# @param design     A survey_replicate object.
# @param y_vec      Numeric vector (full length): numerator values.
# @param x_vec      Numeric vector (full length): denominator values.
# @param domain     Numeric 0/1 vector (full length): in-domain indicator.
# @param ratio_est  Numeric scalar: full-sample ratio estimate.
# @param total_x    Numeric scalar: full-sample denominator weighted total.
# @param rep_mat    The replicate weight matrix (ctx$rep_mat).
# @return Named list: se, se_srs, n_weighted, joint (see .joint_vcov()).
#' @noRd
.replicate_ratio_cell <- function(
  design,
  y_vec,
  x_vec,
  domain,
  ratio_est,
  total_x,
  rep_mat,
  call = rlang::caller_env()
) {
  data <- design@data
  vars <- design@variables
  w <- data[[vars$weights]]

  n_d <- as.integer(sum(domain))
  N_d <- sum(w * domain)

  # Defensive: get_ratios() never calls this for an empty or zero-weight
  # domain. An empty domain gives an NA denominator total, which get_ratios()
  # skips before the SE dispatch; a zero-weight domain gives a zero total,
  # which raises surveycore_error_ratio_zero_denominator first.
  # nocov start
  if (n_d == 0L || N_d <= 0) {
    return(list(
      se = NA_real_,
      se_srs = NA_real_,
      n_weighted = 0,
      joint = .joint_na()
    ))
  }
  # nocov end

  y_safe <- ifelse(domain > 0, y_vec, 0)
  x_safe <- ifelse(domain > 0, x_vec, 0)

  # Per-replicate ratios: ratio_r = total_y_r / total_x_r
  rep_T_y <- as.numeric((y_safe * domain) %*% rep_mat)
  rep_T_x <- as.numeric((x_safe * domain) %*% rep_mat)
  rep_ratio <- ifelse(abs(rep_T_x) > 0, rep_T_y / rep_T_x, NA_real_)

  n_rep <- ncol(rep_mat)
  v <- .svy_rep_var(
    rep_ratio,
    scale = vars$scale,
    rscales = if (!is.null(vars$rscales)) vars$rscales else rep(1L, n_rep),
    mse = isTRUE(vars$mse),
    coef = ratio_est,
    call = call
  )

  se <- sqrt(max(0, v))

  # SRS-equivalent SE for deff: the SRS SE of the total of the linearized
  # variable z = y - ratio * x, over |total_x|, as survey::svyratio(deff =
  # "replace") computes it. survey counts every row of a replicate design in
  # n. The deff numerator here is the ratio's own replicate variance (se
  # above). survey's svyratio.svyrep.design() uses the replicate variance of
  # the total of z instead, so the two deff values differ by the ratio's
  # non-linearity across replicates: 1.3% on the BRR test frame (#448).
  z_dom <- (y_safe - ratio_est * x_safe)[domain > 0]
  srs_var <- .srs_mean_var(z_dom, w[domain > 0], n = n_d)

  list(
    se = se,
    se_srs = N_d * sqrt(srs_var) / abs(total_x),
    n_weighted = N_d,
    joint = .joint_rep(rep_ratio, ratio_est)
  )
}


# ── .delta_ratio_cell() ───────────────────────────────────────────────────────
#
# Compute ratio SE via the delta method (linearization) for Taylor,
# SRS, calibrated, and twophase designs. Injects the linearized variable
# z_i = y_i - ratio * x_i into design@data and delegates SE computation
# to .total_cell(), then divides by |total_x|. With compute_se = FALSE (the
# Taylor route) the z total skips its own variance call, and get_ratios()
# takes the SE from the returned influence column after the cell loop.
#
# @param design     A survey design object (not survey_replicate).
# @param y_vec      Numeric vector (full length): numerator values.
# @param x_vec      Numeric vector (full length): denominator values.
# @param domain     Numeric 0/1 vector (full length): in-domain indicator.
# @param ratio_est  Numeric scalar: full-sample ratio estimate.
# @param total_x    Numeric scalar: full-sample denominator weighted total.
# @param tmp_col    Character(1): temp column name for the linearized variable.
# @param mats       Taylor route: ctx$mats. Other routes: NULL (.total_cell()
#                   passes it to the Taylor cell only).
# @param compute_se TRUE runs the z total's own variance call (nonprob SRS
#                   and two-phase routes). FALSE skips it (Taylor route).
# @return Named list: se, se_srs, n_weighted, joint (see .joint_vcov()), and
#   infl. The ratio's linearization is z / total_x, so the joint element of
#   z's total is divided by total_x (signed: the SE takes abs(), a
#   covariance needs the sign).
#   - compute_se = TRUE: se is the cell's SE, joint$value is the scaled
#     column, and infl is NULL.
#   - compute_se = FALSE: se is NA_real_, infl is the unscaled z influence
#     column after projection, and joint$value is NULL. get_ratios() fills
#     joint$value with infl / total_x in its SE step.
#' @noRd
.delta_ratio_cell <- function(
  design,
  y_vec,
  x_vec,
  domain,
  ratio_est,
  total_x,
  tmp_col,
  mats,
  compute_se,
  call = rlang::caller_env()
) {
  y_safe <- ifelse(domain > 0, y_vec, 0)
  x_safe <- ifelse(domain > 0, x_vec, 0)

  # Linearized variable: z_i = y_i - ratio * x_i  (0 outside domain)
  z_lin <- domain * (y_safe - ratio_est * x_safe)

  # On a two-phase design a row with an NA in y or x leaves the design, as in
  # survey's na.rm = TRUE; .twophase_total_cell() reads the NA (issue #485)
  if (S7::S7_inherits(design, survey_twophase)) {
    z_lin[is.na(y_vec) | is.na(x_vec)] <- NA
  }

  design@data[[tmp_col]] <- z_lin
  cell_z <- .total_cell(
    design,
    tmp_col,
    domain,
    mats = mats,
    compute_se = compute_se,
    call = call
  )

  se <- cell_z$se / abs(total_x)
  se_srs <- cell_z$se_srs / abs(total_x)

  joint <- cell_z$joint
  infl <- NULL
  if (!is.null(joint)) {
    if (compute_se) {
      joint$value <- joint$value / total_x
    } else {
      # Keep one column per cell: the unscaled one, until the SE step
      infl <- joint$value
      joint["value"] <- list(NULL)
    }
    joint$est <- joint$est / total_x
  }

  list(
    se = se,
    se_srs = se_srs,
    n_weighted = cell_z$n_weighted,
    joint = joint,
    infl = infl
  )
}
