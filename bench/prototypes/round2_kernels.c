/* Round-2 C kernels: measurement aids for the gap between plain R and
 * compiled code. Not a proposed diff.
 *
 * Build:  R CMD SHLIB bench/prototypes/round2_kernels.c
 * Load:   dyn.load("bench/prototypes/round2_kernels.dll")
 *
 * rep_cell_sums(cols, g, G, y)
 *   cols: list of R double vectors (the replicate weight columns, read in
 *         place: no matrix copy).
 *   g:    integer cell id per row, 0 = skip the row.
 *   y:    double vector, or NULL.
 *   Returns a G x (2R) matrix: columns 1..R the sums of each replicate
 *   weight by cell, columns R+1..2R the sums of weight * y by cell (only
 *   when y is not NULL; else G x R). One pass over each column.
 *
 * all_finite_cols(cols)
 *   TRUE when every value of every column is finite. One pass, stops at the
 *   first non-finite value.
 *
 * group_sums(x, g, K)
 *   x: double matrix n x k; g: integer key 1..K per row (0 = skip).
 *   Returns the K x k matrix of sums by key: rowsum() with a known dense key,
 *   no hashing, every key present.
 */
#include <R.h>
#include <Rinternals.h>
#include <math.h>

SEXP rep_cell_sums(SEXP cols, SEXP g, SEXP G_, SEXP y) {
  R_xlen_t n = XLENGTH(g);
  int R = (int) XLENGTH(cols);
  int G = asInteger(G_);
  int has_y = !isNull(y);
  int ncol = has_y ? 2 * R : R;
  SEXP out = PROTECT(allocMatrix(REALSXP, G, ncol));
  double *o = REAL(out);
  for (R_xlen_t k = 0; k < (R_xlen_t) G * ncol; k++) o[k] = 0.0;
  const int *gi = INTEGER(g);
  const double *yy = has_y ? REAL(y) : NULL;
  for (int r = 0; r < R; r++) {
    const double *w = REAL(VECTOR_ELT(cols, r));
    double *on = o + (R_xlen_t) r * G;
    if (has_y) {
      double *oy = o + (R_xlen_t) (R + r) * G;
      for (R_xlen_t i = 0; i < n; i++) {
        int c = gi[i];
        if (c > 0) {
          on[c - 1] += w[i];
          oy[c - 1] += w[i] * yy[i];
        }
      }
    } else {
      for (R_xlen_t i = 0; i < n; i++) {
        int c = gi[i];
        if (c > 0) on[c - 1] += w[i];
      }
    }
  }
  UNPROTECT(1);
  return out;
}

SEXP all_finite_cols(SEXP cols) {
  int R = (int) XLENGTH(cols);
  for (int r = 0; r < R; r++) {
    SEXP cl = VECTOR_ELT(cols, r);
    if (TYPEOF(cl) != REALSXP) continue;
    const double *w = REAL(cl);
    R_xlen_t n = XLENGTH(cl);
    double s = 0.0;
    for (R_xlen_t i = 0; i < n; i++) s += w[i];
    if (!R_FINITE(s)) {
      for (R_xlen_t i = 0; i < n; i++) {
        if (!R_FINITE(w[i])) return ScalarLogical(0);
      }
    }
  }
  return ScalarLogical(1);
}

SEXP group_sums(SEXP x, SEXP g, SEXP K_) {
  R_xlen_t n = XLENGTH(g);
  int K = asInteger(K_);
  int k = isMatrix(x) ? ncols(x) : 1;
  SEXP out = PROTECT(allocMatrix(REALSXP, K, k));
  double *o = REAL(out);
  for (R_xlen_t j = 0; j < (R_xlen_t) K * k; j++) o[j] = 0.0;
  const int *gi = INTEGER(g);
  const double *xx = REAL(x);
  for (int j = 0; j < k; j++) {
    const double *xc = xx + (R_xlen_t) j * n;
    double *oc = o + (R_xlen_t) j * K;
    for (R_xlen_t i = 0; i < n; i++) {
      int c = gi[i];
      if (c > 0) oc[c - 1] += xc[i];
    }
  }
  UNPROTECT(1);
  return out;
}

/* cols_crossprod(cols, rows, M)
 *   cols: list of R double vectors (replicate weight columns, in place).
 *   rows: integer row numbers (1-based) into the columns, length m.
 *   M:    double matrix m x k.
 *   Returns the k x R matrix t(M) %*% W[rows, ], with attribute "neg" TRUE
 *   when some selected weight is negative. One pass over each column.
 */
SEXP cols_crossprod(SEXP cols, SEXP rows, SEXP M) {
  int R = (int) XLENGTH(cols);
  R_xlen_t m = XLENGTH(rows);
  int k = ncols(M);
  const int *ri = INTEGER(rows);
  const double *mm = REAL(M);
  SEXP out = PROTECT(allocMatrix(REALSXP, k, R));
  double *o = REAL(out);
  int neg = 0;
  for (int r = 0; r < R; r++) {
    const double *w = REAL(VECTOR_ELT(cols, r));
    double *oc = o + (R_xlen_t) r * k;
    for (int j = 0; j < k; j++) oc[j] = 0.0;
    for (R_xlen_t t = 0; t < m; t++) {
      double wt = w[ri[t] - 1];
      if (wt < 0) neg = 1;
      for (int j = 0; j < k; j++) oc[j] += wt * mm[t + (R_xlen_t) j * m];
    }
  }
  setAttrib(out, install("neg"), ScalarLogical(neg));
  UNPROTECT(1);
  return out;
}

/* rep_cell_sumsq(cols, g, G)
 *   cols: list of R double vectors of length n (columns read in place);
 *   g: integer cell 1..G per row (0 = skip).
 *   Returns the G x R matrix of sums of squares by cell, accumulated in long
 *   double as colSums() does.
 */
SEXP rep_cell_sumsq(SEXP cols, SEXP g, SEXP G_) {
  R_xlen_t n = XLENGTH(g);
  int R = (int) XLENGTH(cols);
  int G = asInteger(G_);
  SEXP out = PROTECT(allocMatrix(REALSXP, G, R));
  double *o = REAL(out);
  const int *gi = INTEGER(g);
  long double *acc = (long double *) R_alloc(G, sizeof(long double));
  for (int r = 0; r < R; r++) {
    const double *w = REAL(VECTOR_ELT(cols, r));
    for (int c = 0; c < G; c++) acc[c] = 0.0L;
    for (R_xlen_t i = 0; i < n; i++) {
      int c = gi[i];
      if (c > 0) {
        double sq = w[i] * w[i]; /* the double product, as rep_mat * rep_mat */
        acc[c - 1] += sq;
      }
    }
    for (int c = 0; c < G; c++) o[(R_xlen_t) r * G + c] = (double) acc[c];
  }
  UNPROTECT(1);
  return out;
}

/* pattern_check(cols, w, pid, Fm, tol)
 *   TRUE when |W[i, r] - w[i] * Fm[pid[i], r]| <= tol * |W[i, r]| for every
 *   row i and replicate r: the replicate weights are the base weight times a
 *   multiplier per pattern. One pass over the columns in place.
 */
SEXP pattern_check(SEXP cols, SEXP w_, SEXP pid_, SEXP Fm_, SEXP tol_) {
  R_xlen_t n = XLENGTH(w_);
  int R = (int) XLENGTH(cols);
  int Q = nrows(Fm_);
  double tol = asReal(tol_);
  const double *w = REAL(w_);
  const int *pid = INTEGER(pid_);
  const double *Fm = REAL(Fm_);
  for (int r = 0; r < R; r++) {
    const double *x = REAL(VECTOR_ELT(cols, r));
    const double *f = Fm + (R_xlen_t) r * Q;
    for (R_xlen_t i = 0; i < n; i++) {
      double fit = w[i] * f[pid[i] - 1];
      if (!(fabs(x[i] - fit) <= tol * fabs(x[i]))) return ScalarLogical(0);
    }
  }
  return ScalarLogical(1);
}

/* rep_cell_sums_chk(cols, g, G, y)
 *   rep_cell_sums() that also checks every value of every column (all rows,
 *   not only the rows of a cell) for NA, NaN and Inf in the same pass. The
 *   result carries the attribute "nonfinite" = TRUE when one is found.
 */
SEXP rep_cell_sums_chk(SEXP cols, SEXP g, SEXP G_, SEXP y) {
  R_xlen_t n = XLENGTH(g);
  int R = (int) XLENGTH(cols);
  int G = asInteger(G_);
  int has_y = !isNull(y);
  int ncol = has_y ? 2 * R : R;
  int bad = 0;
  SEXP out = PROTECT(allocMatrix(REALSXP, G, ncol));
  double *o = REAL(out);
  for (R_xlen_t k = 0; k < (R_xlen_t) G * ncol; k++) o[k] = 0.0;
  const int *gi = INTEGER(g);
  const double *yy = has_y ? REAL(y) : NULL;
  for (int r = 0; r < R; r++) {
    const double *w = REAL(VECTOR_ELT(cols, r));
    double *on = o + (R_xlen_t) r * G;
    double *oy = has_y ? o + (R_xlen_t) (R + r) * G : NULL;
    for (R_xlen_t i = 0; i < n; i++) {
      if (!R_FINITE(w[i])) bad = 1;
      int c = gi[i];
      if (c > 0) {
        on[c - 1] += w[i];
        if (has_y) oy[c - 1] += w[i] * yy[i];
      }
    }
  }
  if (bad) setAttrib(out, install("nonfinite"), ScalarLogical(1));
  UNPROTECT(1);
  return out;
}

/* pattern_prod_sums(X, y, w, key, Q)
 *   X: double n x p; y, w: double n; key: integer 1..Q per row (0 = skip).
 *   Returns the Q x (p(p+1)/2 + p) matrix of sums by key of
 *   w * (x_a * x_b) for a <= b (the column order of
 *   which(upper.tri(diag(p), diag = TRUE), arr.ind = TRUE)), then
 *   w * (x_a * y). The product columns are never built.
 */
SEXP pattern_prod_sums(SEXP X_, SEXP y_, SEXP w_, SEXP key_, SEXP Q_) {
  int n = nrows(X_), p = ncols(X_), Q = asInteger(Q_);
  int m = p * (p + 1) / 2 + p;
  const double *X = REAL(X_), *y = REAL(y_), *w = REAL(w_);
  const int *key = INTEGER(key_);
  SEXP out = PROTECT(allocMatrix(REALSXP, Q, m));
  double *o = REAL(out);
  for (R_xlen_t k = 0; k < (R_xlen_t) Q * m; k++) o[k] = 0.0;
  for (int i = 0; i < n; i++) {
    int q = key[i];
    if (q <= 0) continue;
    double wi = w[i];
    int j = 0;
    for (int b = 0; b < p; b++) {
      double xb = X[i + (R_xlen_t) b * n];
      for (int a = 0; a <= b; a++) {
        double xa = X[i + (R_xlen_t) a * n];
        o[(q - 1) + (R_xlen_t) j * Q] += wi * (xa * xb);
        j++;
      }
    }
    for (int a = 0; a < p; a++) {
      o[(q - 1) + (R_xlen_t) j * Q] += wi * (X[i + (R_xlen_t) a * n] * y[i]);
      j++;
    }
  }
  UNPROTECT(1);
  return out;
}

/* psu_cell_sums(x, rows, cell, psu, P, G)
 *   The P x G totals of x (length m, one value per selected row) keyed by
 *   (cell[t], psu[rows[t]]): the key is formed in the loop, so no key vector
 *   is built in R. rows: 1-based row numbers into psu (length n).
 */
SEXP psu_cell_sums(SEXP x_, SEXP rows_, SEXP cell_, SEXP psu_, SEXP P_,
                   SEXP G_) {
  R_xlen_t m = XLENGTH(x_);
  int P = asInteger(P_), G = asInteger(G_);
  const double *x = REAL(x_);
  const int *rows = INTEGER(rows_), *cell = INTEGER(cell_),
            *psu = INTEGER(psu_);
  SEXP out = PROTECT(allocMatrix(REALSXP, P, G));
  double *o = REAL(out);
  for (R_xlen_t k = 0; k < (R_xlen_t) P * G; k++) o[k] = 0.0;
  for (R_xlen_t t = 0; t < m; t++) {
    o[(R_xlen_t) (cell[t] - 1) * P + (psu[rows[t] - 1] - 1)] += x[t];
  }
  UNPROTECT(1);
  return out;
}

/* srs_var_cells(y, w, g, G, nonzero)
 *   The SRS variance of the weighted mean per cell, as pr_srs_var(): pass 1
 *   sums w and w*y by cell; pass 2 sums w*(y - ybar)^2 by cell. No n-length
 *   temporaries. nonzero = TRUE counts only rows with w != 0 in n.
 *   Returns NA for cells with n < 2.
 */
SEXP srs_var_cells(SEXP y_, SEXP w_, SEXP g_, SEXP G_, SEXP nonzero_) {
  R_xlen_t n = XLENGTH(y_);
  int G = asInteger(G_), nonzero = asLogical(nonzero_);
  const double *y = REAL(y_), *w = REAL(w_);
  const int *g = INTEGER(g_);
  double *W = (double *) R_alloc(G, sizeof(double));
  double *WY = (double *) R_alloc(G, sizeof(double));
  double *S = (double *) R_alloc(G, sizeof(double));
  int *cnt = (int *) R_alloc(G, sizeof(int));
  for (int c = 0; c < G; c++) { W[c] = 0; WY[c] = 0; S[c] = 0; cnt[c] = 0; }
  for (R_xlen_t i = 0; i < n; i++) {
    int c = g[i] - 1;
    W[c] += w[i];
    WY[c] += w[i] * y[i];
    if (!nonzero || w[i] != 0) cnt[c]++;
  }
  for (R_xlen_t i = 0; i < n; i++) {
    int c = g[i] - 1;
    double ybar = WY[c] / W[c];
    double d = y[i] - ybar;
    S[c] += w[i] * (d * d);
  }
  SEXP out = PROTECT(allocVector(REALSXP, G));
  double *o = REAL(out);
  for (int c = 0; c < G; c++) {
    double nc = (double) cnt[c];
    o[c] = cnt[c] < 2 ? NA_REAL : nc / (nc - 1) * S[c] / W[c] / nc;
  }
  UNPROTECT(1);
  return out;
}
