// Prototype: one-stage stratified cluster variance (the Taylor kernel).
// Not package code. Used by bench/prototypes/04-recvar-prototype.R.
//
// Inputs are dense integer codes made in R:
//   psu  1..P, unique across strata (nested)
//   strat_of_psu  1..H, the stratum of each PSU
//   scale_psu  f * n_h / (n_h - 1), or f for a one-PSU stratum
//   lonely_adjust  true: a one-PSU stratum is centred on the grand mean
// Returns the p x p variance matrix crossprod(centred PSU totals * sqrt(scale)).
#include <Rcpp.h>
using namespace Rcpp;

// [[Rcpp::export]]
NumericMatrix recvar_onestage_cpp(NumericMatrix x, IntegerVector psu,
                                  IntegerVector strat_of_psu,
                                  NumericVector scale_psu,
                                  bool lonely_adjust) {
  const int n = x.nrow(), p = x.ncol();
  const int P = strat_of_psu.size();
  int H = 0;
  for (int k = 0; k < P; ++k) if (strat_of_psu[k] > H) H = strat_of_psu[k];

  // PSU totals, P x p, column-major.
  std::vector<double> tot((size_t)P * p, 0.0);
  for (int j = 0; j < p; ++j) {
    const double* xj = &x(0, j);
    double* tj = &tot[(size_t)j * P];
    for (int i = 0; i < n; ++i) tj[psu[i] - 1] += xj[i];
  }

  // Stratum means of PSU totals, and the grand mean for lonely = adjust.
  std::vector<int> nh(H, 0);
  for (int k = 0; k < P; ++k) nh[strat_of_psu[k] - 1]++;
  std::vector<double> mh((size_t)H * p, 0.0), grand(p, 0.0);
  for (int j = 0; j < p; ++j) {
    for (int k = 0; k < P; ++k) {
      double t = tot[(size_t)j * P + k];
      mh[(size_t)j * H + strat_of_psu[k] - 1] += t;
      grand[j] += t;
    }
    for (int h = 0; h < H; ++h) mh[(size_t)j * H + h] /= nh[h];
    grand[j] /= P;
  }

  // Centre, weight by sqrt(scale), and accumulate the crossproduct.
  std::vector<double> z((size_t)P * p);
  for (int j = 0; j < p; ++j) {
    for (int k = 0; k < P; ++k) {
      int h = strat_of_psu[k] - 1;
      double c = (nh[h] == 1 && lonely_adjust) ? grand[j]
                                               : mh[(size_t)j * H + h];
      z[(size_t)j * P + k] = (tot[(size_t)j * P + k] - c) *
        std::sqrt(scale_psu[k]);
    }
  }
  NumericMatrix v(p, p);
  for (int a = 0; a < p; ++a) {
    for (int b = a; b < p; ++b) {
      double s = 0.0;
      const double* za = &z[(size_t)a * P];
      const double* zb = &z[(size_t)b * P];
      for (int k = 0; k < P; ++k) s += za[k] * zb[k];
      v(a, b) = s;
      v(b, a) = s;
    }
  }
  return v;
}
