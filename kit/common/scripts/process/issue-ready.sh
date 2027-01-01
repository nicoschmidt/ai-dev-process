#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# May work on an issue start? Read-only, and over REST (`gh api`) only, so it
# runs in a cloud session too.
#
#   bash scripts/process/issue-ready.sh 44     # check this issue
#   bash scripts/process/issue-ready.sh        # find the project's next one, and check it
#
# It prints one line per check and stops at the first that fails. It checks
# what can be read from the issue (the definition of ready in workflow.md):
# open, no `idea` label, a `type:` label, a sub-issue of an open iteration, a `Docs:`
# and a `Needs:` line, every need closed or accepted; and that nobody has started it:
# no branch, no open pull request, nothing uncommitted here. Whether its
# criteria are checkable and whether it fits one pull request is for the reader.
# A `Visual:` line is shown where there is one; none is no reason to stop.
#
# An issue labelled `maintainer` changes no file: it is checked the same way, but
# nothing is built for it, so uncommitted changes here do not matter.
#
# An iteration is never built itself, its sub-issues are. Its retro, labelled `retro`,
# may start when every other one is closed.
#
# Exit code: 0 it may start, 1 it may not, 2 it could not be checked, 3 it has
# everything it needs and is the maintainer's step, 4 the next issue is in another
# repository of the project, and the last line is the command to go on with, 5 it has
# everything it needs and is the retro.
#
# `Needs:` is read up to the end of its first sentence and without what is in
# parentheses: "Needs: #12, ADR-0003. Touches the same part as #9" needs two.
#
# The repository is that of the checkout, or GH_REPO=owner/name. For another
# repository than the checkout's, uncommitted changes are not looked at.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"

NUMBER="${1:-}"
NUMBER="${NUMBER#\#}"
if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && ! [[ "$NUMBER" =~ ^[1-9][0-9]*$ ]]; }; then
  echo "usage: bash scripts/process/$(basename "$0") [<issue number>]" >&2
  exit 2
fi

not_ready() { echo "failed   $1"; exit 1; }

issues_connect || exit 2
project
HERE_REPO="$(repo_from_remote)" || HERE_REPO=""

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# next_issue: sets NUMBER to the next issue of the project (workflow.md, which
# issue next), and names the ones it passes over. When that one is built in another
# repository than this one, it says where to go on, and ends.
next_issue() {
  local i number repo ref need dir work open="" found=""
  current_iteration
  [ -n "$ITERATION_NUMBER" ] || not_ready "there is no open iteration in $HOME_REPO: plan the next one, /ai-dev-process:plan-iteration"
  echo "Iteration:  $ITERATION ($(ref "$HOME_REPO" "$ITERATION_NUMBER"))"
  sub_issues "$ITERATION_NUMBER"

  # The retro is looked at last, wherever it stands in the list.
  work="$(jq 'map(select(all(.labels[]; .name != "retro"))) | length' "$SUB_ISSUES")"
  [ "$work" -gt 0 ] || not_ready "'$ITERATION' has no issue yet: /ai-dev-process:plan-iteration"
  for i in $(jq -r 'to_entries[] | select(.value.state == "open" and all(.value.labels[]; .name != "retro")) | .key' "$SUB_ISSUES"); do
    open=1
    candidate "$i"
    if started "$repo" "$number"; then echo "passed   $(ref "$repo" "$number"): $WHY"; continue; fi
    read_needs "$WORK/candidate"
    need=""
    for ref in $NEEDS; do need_met "$repo" "$ref" || { need="$WHY"; break; }; done
    if [ -n "$need" ]; then echo "passed   $(ref "$repo" "$number"): it needs $need"; continue; fi
    found=1
    break
  done
  if [ -z "$found" ]; then
    [ -z "$open" ] || not_ready "every open issue of '$ITERATION' is started or waits for another"
    i="$(jq -r 'first(to_entries[] | select(.value.state == "open" and any(.value.labels[]; .name == "retro")) | .key) // empty' "$SUB_ISSUES")"
    if [ -z "$i" ]; then
      ! jq -e 'any(.[]; any(.labels[]; .name == "retro"))' "$SUB_ISSUES" > /dev/null \
        || not_ready "every issue of '$ITERATION' is closed, its retro too, but the iteration is open: it has to be closed"
      not_ready "'$ITERATION' has no open issue left, and no retro among its issues: /ai-dev-process:close-iteration"
    fi
    candidate "$i"
  fi

  NUMBER="$number"
  [ "$(lower "$repo")" != "$(lower "$GH_REPO")" ] || return 0
  if maintainers_step "$WORK/candidate"; then    # needs no checkout, so it is checked from here
    export GH_REPO="$repo"
    echo "Repository: $GH_REPO"
    return 0
  fi
  dir="$(checkout_of "$repo")"
  echo "next     $(ref "$repo" "$number") $(jq -r .title "$WORK/candidate")"
  echo
  if [ -n "$dir" ]; then
    echo "It is in another repository. Go on there: cd ../${dir##*/} && bash scripts/process/issue-ready.sh $number"
  else
    echo "It is in another repository, which is not checked out. In the project folder: gh repo clone $repo"
  fi
  exit 4
}

# candidate <place in the list>: puts that issue into $WORK/candidate, and sets
# repo and number of next_issue
candidate() {
  jq --argjson i "$1" '.[$i]' "$SUB_ISSUES" > "$WORK/candidate"
  repo="$(jq -r .repo "$WORK/candidate")"
  number="$(jq -r .number "$WORK/candidate")"
}

[ -n "$NUMBER" ] || next_issue

# --- the checks

ISSUE="$WORK/issue"
get "$ISSUE" "repos/$GH_REPO/issues/$NUMBER"
[ "$(jq 'has("pull_request")' "$ISSUE")" = "false" ] || not_ready "#$NUMBER is a pull request, not an issue"
! is_iteration "$ISSUE" || not_ready "#$NUMBER is an iteration: its sub-issues are built, not it"
[ "$(jq -r .state "$ISSUE")" = "open" ] || not_ready "#$NUMBER is closed: $(jq -r .title "$ISSUE")"
ok "issue: #$NUMBER $(jq -r .title "$ISSUE")"

complete "$ISSUE" || not_ready "$MISSING"
for ref in $NEEDS; do
  need_met "$GH_REPO" "$ref" || not_ready "needs: $WHY"
  ok "needs: $WHY"
done

if is_retro "$ISSUE"; then
  sub_issues "$ITS_NUMBER"
  others="$(jq -r --arg r "$(lower "$GH_REPO")" --argjson n "$NUMBER" \
    '.[] | select(.state == "open" and ((.repo | ascii_downcase) != $r or .number != $n)) | "\(.repo) \(.number)"' "$SUB_ISSUES")"
  if [ -n "$others" ]; then
    first="$(head -n 1 <<<"$others")"
    not_ready "retro: it comes last, and of '$ITS_ITERATION' are still open: $(wc -l <<<"$others" | tr -d ' '), $(ref "${first% *}" "${first#* }") first"
  fi
  ok "retro: every other issue of '$ITS_ITERATION' is closed"
fi

! started "$GH_REPO" "$NUMBER" || not_ready "started: $WHY"
ok "started: no branch and no open pull request"

if maintainers_step "$ISSUE"; then
  echo
  echo "#$NUMBER is the maintainer's step: nothing is built for it."
  exit 3
fi

if [ "$(lower "$HERE_REPO")" = "$(lower "$GH_REPO")" ]; then
  changes="$(git status --porcelain)" || unknown "git status failed"
  [ -z "$changes" ] || not_ready "checkout: it has uncommitted changes, $(head -n 1 <<<"$changes" | cut -c4-) first"
  ok "checkout: nothing uncommitted"
fi

if is_retro "$ISSUE"; then
  echo
  echo "#$NUMBER is the retro of '$ITS_ITERATION', and it is due: /ai-dev-process:close-iteration"
  exit 5
fi

echo
echo "#$NUMBER may start, if its criteria are checkable and it fits one pull request."
