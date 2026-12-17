#!/usr/bin/env bash
# Counts the condition assertions in tests/testthat/ at two commits, and
# fails when the second count is lower than the first. A speed or clean-up
# change must not drop an input check's test to save time.
#
# Usage:
#   bash .claude/scripts/count-assertions.sh <base> [<head>]
#
# <base> and <head> are commits; <head> defaults to HEAD. The script reads
# both from git, so uncommitted edits do not count. Example:
#   bash .claude/scripts/count-assertions.sh HEAD~1 HEAD
#
# An assertion is a line under tests/testthat/ that holds expect_error(,
# expect_warning( or expect_condition(, or expect_snapshot( with
# error = TRUE on the same line. The count is of lines, read as text, so a
# comment that names one of these calls counts too. That is the same at
# both commits, so only a changed line moves the count.
#
# Output: both counts. When the head count is lower, the files whose count
# dropped, and exit status 1. Under GitHub Actions the failure is an
# ::error annotation.
#
# The lint workflow (.github/workflows/lint.yaml) runs this script on every
# pull request and lets a drop pass only with the label removes-assertions.

set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "usage: count-assertions.sh <base> [<head>]" >&2
  exit 2
fi
base=$1
head=${2:-HEAD}

pattern='expect_(error|warning|condition)\(|expect_snapshot\(.*error *= *TRUE'

# One line per file: "<path><TAB><count>". git grep prints
# "<commit>:<path>:<count>"; a test file path holds no colon.
count_at() {
  git rev-parse --verify --quiet "$1^{commit}" > /dev/null || {
    echo "count-assertions: '$1' is not a commit" >&2
    exit 2
  }
  { git grep -c -E "$pattern" "$1" -- tests/testthat/ || true; } |
    awk -F: '{ print $(NF - 1) "\t" $NF }' |
    sort
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
count_at "$base" > "$tmp/base"
count_at "$head" > "$tmp/head"

total() { awk -F'\t' '{ s += $2 } END { print s + 0 }' "$1"; }
n_base=$(total "$tmp/base")
n_head=$(total "$tmp/head")

echo "Condition assertions in tests/testthat/:"
echo "  base $base ($(git rev-parse --short "$base")): $n_base"
echo "  head $head ($(git rev-parse --short "$head")): $n_head"

if [ "$n_head" -ge "$n_base" ]; then
  exit 0
fi

echo "The head count is $((n_base - n_head)) lower than the base count."
echo "Files whose count dropped (base -> head):"
awk -F'\t' '
  NR == FNR { b[$1] = $2; next }
  { h[$1] = $2 }
  END {
    for (f in b) {
      if (h[f] + 0 < b[f]) printf "  %s: %d -> %d\n", f, b[f], h[f] + 0
    }
  }
' "$tmp/base" "$tmp/head" | sort

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  echo "::error::The PR lowers the condition assertion count in tests/testthat/ from $n_base to $n_head. Restore the assertions, or, when the drop is deliberate, add the label removes-assertions and re-run this job."
fi
exit 1
