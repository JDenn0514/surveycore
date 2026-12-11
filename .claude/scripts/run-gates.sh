#!/usr/bin/env bash
# Run all surveycore validation gates in order, log full output per gate,
# and print one compact summary. Built for the leader: ONE foreground
# call, one summary read, zero polling turns. A dead R CMD check (no
# Status: line in its log) is a gate 5 FAIL.
#
# Usage:
#   bash .claude/scripts/run-gates.sh <log-dir> [--skip-pkgdown] [--baseline]
#
#   --skip-pkgdown  Skip gate 6. Allowed ONLY under the skip conditions in
#                   r-package-profile.md (never when NAMESPACE changes).
#   --baseline      Run only gate 2 (tests and coverage with the 95%
#                   floor). For the orchestrator's Before-column capture
#                   on a clean tree.
#
# Gates: 1 document(), 2 tests + covr in one run, 4 R CMD build,
# 5 R CMD check (no tests), 6 check_pkgdown().
# Gate 3 (run_examples()) is removed: R CMD check runs the examples.
# Gate 7 (covr) is removed: gate 2 is now the covr run.
#
# Exit code 0 = all gates PASS. The summary names the log file of any FAIL.
# Gate definitions live in r-package-profile.md §Validation commands.

set -u
LOGDIR="${1:?usage: run-gates.sh <log-dir> [--skip-pkgdown] [--baseline]}"
shift || true
SKIP_PKGDOWN=0
BASELINE=0
for a in "$@"; do
  case "$a" in
    --skip-pkgdown) SKIP_PKGDOWN=1 ;;
    --baseline)     BASELINE=1 ;;
  esac
done
mkdir -p "$LOGDIR"

# One gate run per checkout. Two runs in the same tree delete each other's
# tarball and knit the vignettes over each other; pandoc then fails with
# error 322 (agent eval pilot, 2026-12-09). A Bash tool call that passes its
# time limit goes on running in the background, so a second call can start
# while the first still runs. The lock lives in the git dir, so it stays out
# of the package and each worktree has its own. A lock whose process is gone
# is stale and is taken over.
LOCK="$(git rev-parse --absolute-git-dir 2>/dev/null || echo .git)/run-gates.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  holder="$(cat "$LOCK/pid" 2>/dev/null)"
  if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
    echo "run-gates: another gate run (pid $holder) is in progress in this checkout." >&2
    echo "Wait for it to finish and read its summary. Do not start a second run." >&2
    exit 2
  fi
  rm -rf "$LOCK"
  mkdir "$LOCK" || { echo "run-gates: cannot take the lock $LOCK" >&2; exit 2; }
fi
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT

SUMMARY=""
OVERALL=0
# The expected test warning count: one integer, read by gate 2.
WARNING_BASELINE_FILE="$(dirname "$0")/warning-baseline"

row() { SUMMARY="${SUMMARY}${1}\n"; }

fail_gate() { # name logfile note
  row "| $1 | FAIL | $3 — read $2 |"
  OVERALL=1
}

pass_gate() { # name note
  row "| $1 | PASS | $2 |"
}

# --- Gate 2: tests and coverage in one covr run -------------------------
# covr-report.R runs the whole test suite once under covr. One run gives
# the test counts, the package total and the per-file detail. With covr
# 4.0.0 the full covr run took 574 s and devtools::test() took 557 s on the
# same tree, so a separate test gate cost a second run for no new answer.
#
# NOT_CRAN=true: eleven test files carry a file-level skip_on_cran();
# without the variable they skip and coverage reads low.
#
# The gate fails when a test fails, when covr did not run, when the
# package total is below 95%, or when the warning count differs from the
# integer in .claude/scripts/warning-baseline. A PR that adds a warning must
# assert it with expect_warning(class = ), so the count stays the same; a
# PR that removes a pre-existing warning updates the file. It runs on every
# PR, also when no R/ file changed.
#
# The changed-file list feeds the per-file report only. The gates run
# before the leader commits, so the list takes committed, uncommitted and
# untracked R/ files, measured from the merge base with develop. A deleted
# file has nothing to cover and drops out. The base is the newer of the
# merge bases with develop and origin/develop, so a stale local develop does
# not count develop's own commits as changes.
changed_r_files() {
  local base b2
  base=$(git merge-base develop HEAD 2>/dev/null)
  b2=$(git merge-base origin/develop HEAD 2>/dev/null)
  if [ -z "$base" ]; then
    base=${b2:-develop}
  elif [ -n "$b2" ] && git merge-base --is-ancestor "$base" "$b2"; then
    base=$b2
  fi
  {
    git diff --name-only "$base" -- 'R/*.R'
    git ls-files --others --exclude-standard -- 'R/*.R'
  } 2>/dev/null | sort -u | while read -r f; do
    [ -f "$f" ] && printf '%s,' "$f"
  done
}

gate_test_covr() {
  local name="tests + covr"
  local log="$LOGDIR/gate-2-test-covr.log"
  local changed
  changed=$(changed_r_files)
  NOT_CRAN=true CHANGED_R_FILES="$changed" \
    Rscript .claude/scripts/covr-report.R > "$log" 2>&1
  local summary nfail nwarn baseline pct nunc
  summary=$(grep -E '^\[ FAIL [0-9]+' "$log" | tail -1)
  nfail=$(grep -oE '^TEST_FAILURES=[0-9]+' "$log" | tail -1 | cut -d= -f2)
  nwarn=$(grep -oE 'TEST_WARNINGS=[0-9]+' "$log" | tail -1 | cut -d= -f2)
  baseline=$(tr -d '[:space:]' < "$WARNING_BASELINE_FILE" 2>/dev/null)
  pct=$(grep -oE '^COVERAGE_PCT=[0-9.]+' "$log" | tail -1 | cut -d= -f2)
  nunc=$(grep -oE '^UNCOVERED_COUNT=[0-9]+' "$log" | tail -1 | cut -d= -f2)
  local detail="${summary}; coverage ${pct}%"
  if [ -n "$nunc" ]; then
    detail="${detail}; changed R/ files: $(grep -c '^CHANGED_FILE_PCT' "$log"), uncovered lines in them: ${nunc}"
  fi
  if [ -z "$pct" ]; then
    fail_gate "$name" "$log" "covr did not run"
  elif [ -z "$nfail" ]; then
    fail_gate "$name" "$log" "no test result line found"
  elif [ "$nfail" != "0" ]; then
    fail_gate "$name" "$log" "$summary"
  elif ! awk "BEGIN{exit !($pct >= 95)}"; then
    fail_gate "$name" "$log" "coverage ${pct}% is below the 95% floor; ${summary}"
  elif ! printf '%s' "$baseline" | grep -qE '^[0-9]+$'; then
    fail_gate "$name" "$WARNING_BASELINE_FILE" "warning baseline file is missing or not one integer"
  elif [ -z "$nwarn" ]; then
    fail_gate "$name" "$log" "no TEST_WARNINGS count found"
  elif [ "$nwarn" != "$baseline" ]; then
    fail_gate "$name" "$log" "${nwarn} test warnings, baseline is ${baseline} (.claude/scripts/warning-baseline); ${summary}"
  else
    pass_gate "$name" "${detail}; warnings ${nwarn} = baseline"
  fi
}

if [ "$BASELINE" = "1" ]; then
  gate_test_covr
else
  # --- Gate 1: document() + drift check --------------------------------
  # Hash NAMESPACE and man/ before and after document(), then compare the two
  # snapshots. The gate asks "did document() write anything", not "does man/
  # differ from HEAD". Those two agree only on a committed tree, and every
  # pipeline run measures the gates before the leader commits, so a builder
  # who regenerates an .Rd correctly leaves it uncommitted and the old
  # `git diff -- NAMESPACE man/` test failed every correct roxygen change
  # (issue #233). Hashing the file list, not only the contents, also catches
  # an added or a deleted .Rd.
  log="$LOGDIR/gate-1-document.log"
  # sort by path (field 2), so a rewritten file shows as one adjacent pair
  # in the diff below rather than two entries a hash-order apart.
  snapshot_docs() { find NAMESPACE man -type f -exec md5sum {} + 2>/dev/null | sort -k 2; }
  before=$(snapshot_docs)
  Rscript -e 'devtools::document()' > "$log" 2>&1
  after=$(snapshot_docs)
  if [ "$before" = "$after" ]; then
    pass_gate "devtools::document()" "document() wrote nothing"
  else
    {
      echo
      echo "--- files document() added, removed or rewrote ---"
      diff <(echo "$before") <(echo "$after")
    } >> "$log" 2>&1
    fail_gate "devtools::document()" "$log" "document() rewrote NAMESPACE/man (builder forgot document())"
  fi

  gate_test_covr

  # --- Gate 3: removed -------------------------------------------------
  # Gate 3 ran devtools::run_examples(). R CMD check (gate 5) runs every
  # example too, so the gate was a second run of the same code. Gates 4, 5
  # and 6 keep their numbers and log names.

  # --- Gate 4: R CMD build ----------------------------------------------
  log="$LOGDIR/gate-4-build.log"
  rm -f ./*.tar.gz
  if R CMD build . > "$log" 2>&1 && ls ./*.tar.gz >/dev/null 2>&1; then
    TARBALL=$(ls -t ./*.tar.gz | head -1)
    pass_gate "R CMD build" "$TARBALL"
  else
    TARBALL=""
    fail_gate "R CMD build" "$log" "no tarball produced"
  fi

  # --- Gate 5: R CMD check --as-cran ------------------------------------
  log="$LOGDIR/gate-5-check.log"
  if [ -n "$TARBALL" ]; then
    # --no-manual mirrors CI (.github/workflows/R-CMD-check.yaml passes
    # c("--as-cran", "--no-manual")). Without it the PDF-manual step needs a
    # LaTeX toolchain; where none is installed it raises 1 ERROR + 1 WARNING
    # and leaves surveycore-manual.tex behind as a third NOTE — none of which
    # CI ever sees, and none of which a builder can fix.
    # --no-tests: gate 2 already ran the full test suite, and CI runs the
    # check with tests on four operating systems. Inside the check the
    # suite took 534 of 810 seconds on PR 6. The check still runs the
    # examples, which replaces the old gate 3.
    R CMD check --as-cran --no-manual --no-tests "$TARBALL" > "$log" 2>&1
    CHECKDIR=$(ls -dt ./*.Rcheck 2>/dev/null | head -1)
    [ -n "$CHECKDIR" ] && cp "$CHECKDIR/00check.log" "$LOGDIR/gate-5-00check.log" 2>/dev/null
    status_line=$(grep -E '^Status:' "$log" | tail -1)
    # No Status: line means the check died before it finished (for example
    # to the host's memory watchdog), so the gate cannot pass.
    if [ -z "$status_line" ]; then
      fail_gate "R CMD check --as-cran" "$log" "no Status: line — the check did not finish"
    elif printf '%s' "$status_line" | grep -qE 'ERROR|WARNING'; then
      fail_gate "R CMD check --as-cran" "$LOGDIR/gate-5-00check.log" "$status_line"
    else
      pass_gate "R CMD check --as-cran" "$status_line (NOTEs need review per pre-approved list)"
    fi
    [ -n "$CHECKDIR" ] && rm -rf "$CHECKDIR"
    rm -f "$TARBALL"
  else
    fail_gate "R CMD check --as-cran" "$LOGDIR/gate-4-build.log" "skipped — build failed"
  fi

  # --- Gate 6: pkgdown ----------------------------------------------------
  if [ "$SKIP_PKGDOWN" = "1" ]; then
    row "| pkgdown | SKIPPED | scope (log skip reason in decisions.md) |"
  else
    log="$LOGDIR/gate-6-pkgdown.log"
    # check_pkgdown() checks _pkgdown.yml without building the site: every
    # exported topic must be in the reference index. That is the failure
    # that once broke the pkgdown CI job. It takes seconds; build_site()
    # took 6 minutes on PR 6. CI still builds the full site.
    if Rscript -e 'pkgdown::check_pkgdown()' > "$log" 2>&1; then
      pass_gate "pkgdown::check_pkgdown()" "_pkgdown.yml is complete"
    else
      fail_gate "pkgdown::check_pkgdown()" "$log" "_pkgdown.yml check error"
    fi
  fi
fi

echo ""
echo "## Gate summary"
echo "| Gate | Result | Notes |"
echo "|---|---|---|"
printf "%b" "$SUMMARY"
echo ""
echo "Tree: $(git rev-parse 'HEAD^{tree}')"
echo "Logs: $LOGDIR"
[ "$OVERALL" = "0" ] && echo "ALL GATES PASS" || echo "GATE FAILURE(S) — read only the named log(s)"
exit $OVERALL
