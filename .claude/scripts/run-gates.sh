#!/usr/bin/env bash
# Run the local surveycore gates, log full output per gate, and print one
# compact summary. Built for the leader: ONE foreground call, one summary
# read, zero polling turns.
#
# Usage:
#   bash .claude/scripts/run-gates.sh <log-dir> [--tests] [--check] [--skip-pkgdown]
#
#   --tests         Also run gate 2, the full test suite (about 100 s with
#                   TESTTHAT_CPUS=8; see .claude/rules/testing-surveycore.md).
#                   Use it once per change, on the tree you will push.
#   --check         Run gates 4 and 5 even when the scope rule below says
#                   to skip them.
#   --skip-pkgdown  Skip gate 6. Allowed ONLY under the skip conditions in
#                   r-package-profile.md (never when NAMESPACE changes).
#
# Gates: 0 air, lintr and the changelog entry (the checks of lint.yaml),
# 1 document() drift, 2 devtools::test() (only with --tests),
# 4 R CMD build and 5 R CMD check --no-tests (only when the change can
# break what only R CMD check sees), 6 check_pkgdown().
#
# CI runs the rest on every PR: R CMD check with tests on four operating
# systems (R-CMD-check.yaml), and covr with the 95% floor, the warning
# count against .claude/scripts/warning-baseline, the document drift check
# and the uncovered lines of changed R/ files (test-coverage.yaml). The
# local gates used to repeat those runs; each run took 14 to 17 minutes in
# the nonprob-warn-once ship (2026-12-07).
#
# Exit code 0 = all gates PASS. The summary names the log file of any FAIL.
# Gate definitions live in r-package-profile.md §Validation commands.

set -u
LOGDIR="${1:?usage: run-gates.sh <log-dir> [--tests] [--check] [--skip-pkgdown]}"
shift || true
RUN_TESTS=0
FORCE_CHECK=0
SKIP_PKGDOWN=0
for a in "$@"; do
  case "$a" in
    --tests)        RUN_TESTS=1 ;;
    --check)        FORCE_CHECK=1 ;;
    --skip-pkgdown) SKIP_PKGDOWN=1 ;;
    *) echo "run-gates: unknown option $a" >&2; exit 2 ;;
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

# A branch cut from main tests old code: a worktree session opens on main,
# and a branch cut there lacks every develop commit since the last release
# (2026-12-15). When the branch's merge-base with develop is the point where
# main and develop meet, and develop has moved past it, the branch came from
# main. hotfix/ branches come from main on purpose.
BRANCH="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
case "$BRANCH" in
  hotfix/*|main|develop) ;;
  *)
    git fetch -q origin develop main 2>/dev/null
    mb_head="$(git merge-base HEAD origin/develop 2>/dev/null)"
    mb_main="$(git merge-base origin/main origin/develop 2>/dev/null)"
    dev_tip="$(git rev-parse origin/develop 2>/dev/null)"
    if [ -n "$mb_head" ] && [ "$mb_head" = "$mb_main" ] && [ "$mb_head" != "$dev_tip" ]; then
      echo "run-gates: branch $BRANCH was cut from main, not develop." >&2
      echo "Rebase it: git rebase --onto origin/develop $mb_head $BRANCH" >&2
      exit 2
    fi
    ;;
esac

# One heavy R job per machine, across sessions and worktrees: this run
# waits while another session's gates or fast loop run.
# shellcheck source=r-job-lock.sh
source "$(dirname "$0")/r-job-lock.sh"
trap 'rm -rf "$LOCK"; r_job_lock_release' EXIT
r_job_lock_take "run-gates $BRANCH"

SUMMARY=""
OVERALL=0

row() { SUMMARY="${SUMMARY}${1}\n"; }

fail_gate() { # name logfile note
  row "| $1 | FAIL | $3 — read $2 |"
  OVERALL=1
}

pass_gate() { # name note
  row "| $1 | PASS | $2 |"
}

# The files this change touches: committed, uncommitted and untracked,
# measured from the merge base with develop. The base is the newer of the
# merge bases with develop and origin/develop, so a stale local develop does
# not count develop's own commits as changes.
merge_base() {
  local base b2
  base=$(git merge-base develop HEAD 2>/dev/null)
  b2=$(git merge-base origin/develop HEAD 2>/dev/null)
  if [ -z "$base" ]; then
    base=${b2:-develop}
  elif [ -n "$b2" ] && git merge-base --is-ancestor "$base" "$b2"; then
    base=$b2
  fi
  echo "$base"
}
BASE=$(merge_base)

changed_files() {
  {
    git diff --name-only "$BASE"
    git ls-files --others --exclude-standard
  } 2>/dev/null | sort -u
}

# --- Gate 0: style and changelog (the checks of lint.yaml) ---------------
# air and lintr run on the changed .R files, as the lint CI job does: air on
# each whole file, lintr on the changed lines only, through the same script
# (.claude/scripts/lint-changed.R). The changelog check applies on a branch
# that merges into develop. These checks failed 7 of 18 CI runs in
# 2026-12-02 to 2026-12-13, all after the rules left the agent text (#404).
# Gate 0 takes about 10 s. Change lint.yaml and this gate together.
log="$LOGDIR/gate-0-lint.log"
: > "$log"
R_CHANGED=$(changed_files | grep -E '\.[Rr]$' | while read -r f; do
  [ -f "$f" ] && printf '%s\n' "$f"
done)
if [ -z "$R_CHANGED" ]; then
  pass_gate "air format --check" "no R file changed"
elif ! command -v air >/dev/null 2>&1; then
  row "| air format --check | SKIPPED | air is not installed; CI runs it |"
else
  echo "--- air format --check ---" >> "$log"
  if printf '%s\n' "$R_CHANGED" | xargs -d '\n' air format --check >> "$log" 2>&1; then
    pass_gate "air format --check" "changed R files are formatted"
  else
    fail_gate "air format --check" "$log" "run air format on the files the log names"
  fi
fi
if [ -n "$R_CHANGED" ]; then
  echo "--- lintr on changed lines ---" >> "$log"
  if printf '%s\n' "$R_CHANGED" \
    | xargs -d '\n' Rscript .claude/scripts/lint-changed.R "$BASE" >> "$log" 2>&1; then
    pass_gate "lintr on changed lines" "no lints"
  else
    fail_gate "lintr on changed lines" "$log" "$(tail -1 "$log")"
  fi
fi
branch=$(git branch --show-current)
case "$branch" in
  feature/*|fix/*|docs/*|test/*|chore/*|refactor/*)
    echo "--- changelog ---" >> "$log"
    added=""
    for f in $(changed_files | grep -E '^changelog/(feat|fix|docs|test|chore|refactor)-[^/]+\.md$'); do
      git cat-file -e "$BASE:$f" 2>/dev/null || added="$added $f"
    done
    news=$(changed_files | grep -x 'NEWS.md')
    if [ -z "$added" ]; then
      echo "No new changelog/{type}-{slug}.md file." >> "$log"
      fail_gate "changelog entry" "$log" "add changelog/{type}-{slug}.md"
    elif [ -n "$news" ]; then
      echo "NEWS.md changed; /merge-main writes it." >> "$log"
      fail_gate "changelog entry" "$log" "revert the NEWS.md change"
    else
      pass_gate "changelog entry" "$added"
    fi
    ;;
  *) row "| changelog entry | SKIPPED | branch $branch does not merge into develop |" ;;
esac

# --- Gate 1: document() + drift check ------------------------------------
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

# Read the change set after document(), so a regenerated .Rd counts.
CHANGED=$(changed_files)

# --- Gate 2: full test suite (only with --tests) -------------------------
# devtools::test() sets NOT_CRAN=true, so the files with a file-level
# skip_on_cran() run too. The suite takes about 100 s with 8 parallel
# workers (542 s serially on develop, 2026-12-12). CI runs it
# again under covr, which also checks the warning count; this gate gives
# the leader a pass or fail before the push, on the tree after the merge
# of develop. That is where the one real catch of the old gates came from
# (PR #401, a test that failed only after the merge).
#
# A warning that no expect_warning() catches fails the gate: the suite
# raises none since #374. stop_on_warning = TRUE makes testthat end the run
# with "Tests generated warnings."; the gate reads the WARN count from the
# summary line, which testthat prints first, and the log's "Warnings"
# section names each block.
if [ "$RUN_TESTS" = "1" ]; then
  log="$LOGDIR/gate-2-test.log"
  Rscript -e 'devtools::test(stop_on_failure = FALSE, stop_on_warning = TRUE)' > "$log" 2>&1
  summary=$(grep -aoE '\[ FAIL [0-9]+ \| WARN [0-9]+ \| SKIP [0-9]+ \| PASS [0-9]+ \]' "$log" | tail -1)
  nfail=$(printf '%s' "$summary" | sed -E 's/^\[ FAIL ([0-9]+).*/\1/')
  nwarn=$(printf '%s' "$summary" | sed -E 's/^.*\| WARN ([0-9]+) .*/\1/')
  if [ -z "$summary" ]; then
    fail_gate "devtools::test()" "$log" "no test result line found — the run died"
  elif [ "$nfail" != "0" ]; then
    fail_gate "devtools::test()" "$log" "$summary"
  elif [ "$nwarn" != "0" ]; then
    fail_gate "devtools::test()" "$log" "$summary — assert each warning with expect_warning()"
  else
    pass_gate "devtools::test()" "$summary"
  fi
else
  row "| devtools::test() | SKIPPED | no --tests (run it once, on the tree you push) |"
fi

# --- Gates 4 and 5: R CMD build and R CMD check --no-tests ---------------
# Scope rule: R CMD check finds what the tests cannot (examples, Rd, vignettes,
# DESCRIPTION and NAMESPACE problems) when the change touches one of the
# paths below. roxygen edits in R/ show up as man/ or NAMESPACE changes
# after gate 1. For any other change CI's check is the only check.
check_scope=$(printf '%s\n' "$CHANGED" | grep -E '^(man/|NAMESPACE$|DESCRIPTION$|vignettes/|inst/|_pkgdown\.yml$)' | head -5)
if [ "$FORCE_CHECK" = "1" ] || [ -n "$check_scope" ]; then
  log="$LOGDIR/gate-4-build.log"
  rm -f ./*.tar.gz
  if R CMD build . > "$log" 2>&1 && ls ./*.tar.gz >/dev/null 2>&1; then
    TARBALL=$(ls -t ./*.tar.gz | head -1)
    pass_gate "R CMD build" "$TARBALL"
  else
    TARBALL=""
    fail_gate "R CMD build" "$log" "no tarball produced"
  fi

  log="$LOGDIR/gate-5-check.log"
  if [ -n "$TARBALL" ]; then
    # --no-manual mirrors CI (.github/workflows/R-CMD-check.yaml passes
    # c("--as-cran", "--no-manual")). Without it the PDF-manual step needs a
    # LaTeX toolchain; where none is installed it raises 1 ERROR + 1 WARNING
    # and leaves surveycore-manual.tex behind as a third NOTE — none of which
    # CI ever sees, and none of which a builder can fix.
    # --no-tests: CI runs the check with tests on four operating systems,
    # and gate 2 runs the suite when asked. The check still runs the
    # examples.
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
else
  row "| R CMD check --as-cran | SKIPPED | no man/, NAMESPACE, DESCRIPTION, vignettes/, inst/ or _pkgdown.yml change; CI runs the check |"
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
