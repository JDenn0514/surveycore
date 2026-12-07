# the SRS-fallback warning text has three bullets

    Code
      r <- get_means(d_np, y1, group = grp, min_cell_n = 0L)
    Condition
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.

# the SRS-fallback warning comes before the small-cell warning

    Code
      r <- get_means(d_np, y1, group = grp, min_cell_n = 10000L)
    Condition
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.
      Warning:
      ! 3 cells have fewer than 10000 unweighted observations. Estimates in these cells may be unreliable for public reporting (AAPOR guidance).

# the inference warning comes before the SRS-fallback warning on a fit

    Code
      r <- get_anova(fit)
    Condition
      Warning:
      ! Variance for nonprob designs is model-based; inference assumes the fitted model is correctly specified.
      i ANOVA p-values do not account for selection bias.
      v Treat results as model-based inference; for design-based ANOVA use a probability-sample design.
      Warning:
      ! <survey_nonprob> object has no bootstrap replicate weights. Standard errors use an SRS approximation that underestimates calibration uncertainty.
      i Run `surveywts::create_bootstrap_weights()` on this design for correct SEs.
      i This warning is displayed once per session.

