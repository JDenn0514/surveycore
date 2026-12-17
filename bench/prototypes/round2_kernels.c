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
