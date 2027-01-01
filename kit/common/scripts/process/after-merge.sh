#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Clean up after a pull request was merged, whatever the merge method:
#
#   bash scripts/process/after-merge.sh feat/44-export-csv
#
# Switches to main and fast-forwards it to origin/main. Deletes the branch,
# locally and on the remote, only where it is at the last commit of its merged
# pull request; otherwise keeps it and says why (merged-branch.sh). Removes
# the pull request body ../pr-<issue>-body.md from the project folder, if it
# is still there. Names what the pull request left open, and closes an iteration
# whose issues are all closed, and brings the board up to date, where there is one.
#
# clean-up.sh does the same for every branch of the whole project.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# They are read before the switch to main, which may change them.
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"
# shellcheck source=merged-branch.sh
source "$HERE/merged-branch.sh"

branch="${1:-}"
if [ "$#" -ne 1 ] || [ -z "$branch" ]; then
  echo "usage: bash scripts/process/$(basename "$0") <branch>"
  exit 1
fi
case "$branch" in
  main|master) echo "refusing to clean up '$branch'"; exit 1 ;;
esac
issues_connect || exit 1

update_main || exit 1
clean_branch "$GH_REPO" "$branch" || exit 1
[ -n "$MERGED_PR" ] || exit 0

# The pull request body in the project folder
issue="$(issue_of "$branch")"
if [ -n "$issue" ] && [ -f "../pr-$issue-body.md" ]; then
  rm "../pr-$issue-body.md"
  echo "removed  ../pr-$issue-body.md"
fi

report_left_open
close_iterations
show_on_board
