#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Clean up the whole project: every repository of .ai-dev-process.conf that is
# checked out in the project folder, and the files handed over there.
#
#   bash scripts/process/clean-up.sh             # from any repository, or
#   bash <repository>/scripts/process/clean-up.sh  # from the project folder
#   bash scripts/process/clean-up.sh --content   # also the files it listed
#
# In each repository: switches to main, brings it up to date, and deletes
# every other local branch, and its remote one, only where it is at the last
# commit of its merged pull request (merged-branch.sh). What stays is named
# with the reason. A repository with uncommitted changes is named and left
# alone. What a merged pull request left open is named. Then an iteration whose
# issues are all closed is closed, which is the case after its retro. At the end the
# board is brought up to date, where .ai-dev-process.conf names one.
#
# In the project folder: only files with the names handovers use. One that
# carries the number of an issue or pull request is removed when that is
# closed. The file does not say which repository it belongs to, so the number
# has to be closed in every repository that has it. The others are listed with
# their age, and removed only with --content, once somebody has read the list.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel)"
PROJECT="$(dirname "$ROOT")"
cd "$ROOT"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"
# shellcheck source=merged-branch.sh
source "$HERE/merged-branch.sh"

CONTENT=""
case "$#:${1:-}" in
  0:) ;;
  1:--content) CONTENT=1 ;;
  *) echo "usage: bash scripts/process/$(basename "$0") [--content]"; exit 1 ;;
esac
issues_connect >/dev/null || { issues_connect; exit 1; }

repos=()
while IFS= read -r repo; do repos+=("$repo"); done < <(project_repos)
skipped=0

# --- the branches

for repo in "${repos[@]}"; do
  dir="$PROJECT/${repo##*/}"
  if [ "$repo" = "$GH_REPO" ]; then dir="$ROOT"; fi
  echo "== $repo"
  if [ ! -e "$dir/.git" ]; then
    echo "absent   not checked out in the project folder"
    continue
  fi
  cd "$dir"
  # Untracked files survive a switch, so they do not count.
  dirty="$(git status --porcelain --untracked-files=no)" || exit 1
  if [ -n "$dirty" ]; then
    echo "left     on $(git branch --show-current), with uncommitted changes:"
    sed 's/^/           /' <<<"$dirty"
    continue
  fi
  if ! update_main; then
    echo "left     as it was; see the message above"
    skipped=$((skipped + 1))
    continue
  fi
  for branch in $(git for-each-ref --format='%(refname:short)' refs/heads/); do
    case "$branch" in main|master) continue ;; esac
    clean_branch "$repo" "$branch" || exit 1
    [ -n "$MERGED_PR" ] || continue
    report_left_open
  done
  echo "on main  $(git log -1 --format='%h %s')"
done

cd "$ROOT"
close_iterations

# --- the files handed over beside the repositories

# is_closed <number>: in every repository of the project that has it
is_closed() {
  local repo state found=1 err
  err="$(mktemp)"
  for repo in "${repos[@]}"; do
    if state="$(gh api "repos/$repo/issues/$1" --jq .state 2>"$err")"; then
      [ "$state" = "closed" ] || { rm -f "$err"; return 1; }
      found=0
    elif ! grep -qE 'HTTP (404|410)' "$err"; then
      echo "gh api issue failed: could not read #$1 in $repo: $(cat "$err")" >&2
      rm -f "$err"
      exit 1
    fi
  done
  rm -f "$err"
  return "$found"
}

age() {                # age <file>: in days
  local then
  then="$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1")"
  echo "$(( ($(date +%s) - then) / 86400 ))"
}

echo "== the project folder"
cd "$PROJECT"
left=0
for file in issue-*-body.md pr-*-body.md comment-*.md evidence-*.md create-*.sh refine-*.sh plan-*.sh; do
  [ -f "$file" ] || continue
  # Dates and iteration numbers stand in the other names, so only these count.
  number="$(sed -nE 's/^(issue|pr|comment)-([1-9][0-9]*)(-.*)?\.md$/\2/p' <<<"$file")"
  if [ -n "$number" ] && is_closed "$number"; then
    rm "$file"
    echo "removed  $file: #$number is closed"
  elif [ -n "$CONTENT" ]; then
    rm "$file"
    echo "removed  $file"
  else
    echo "left     $file, $(age "$file") days old"
    left=$((left + 1))
  fi
done
if [ "$left" -gt 0 ]; then
  echo "To remove what is left, once you have read the list: run this again with --content."
fi
cd "$ROOT"
show_on_board
[ "$skipped" -eq 0 ]
