#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# May work on an issue start? Read-only, and over REST (`gh api`) only, so it
# runs in a cloud session too.
#
#   bash scripts/process/issue-ready.sh 44     # check this issue
#   bash scripts/process/issue-ready.sh        # find the next one, and check it
#
# It prints one line per check and stops at the first that fails. It checks
# what can be read from the issue (the definition of ready in workflow.md):
# open, no `idea` label, a `type:` label, an open milestone, a `Docs:` and a
# `Needs:` line, every need closed or accepted; and that nobody has started it:
# no branch, no open pull request, nothing uncommitted here. Whether its
# criteria are checkable and whether it fits one pull request is for the reader.
# A `Visual:` line is shown where there is one; none is no reason to stop.
#
# An issue labelled `maintainer` changes no file: it is checked the same way, but
# nothing is built for it, so uncommitted changes here do not matter.
#
# Exit code: 0 it may start, 1 it may not, 2 it could not be checked, 3 it has
# everything it needs and is the maintainer's step.
#
# `Needs:` is read up to the end of its first sentence and without what is in
# parentheses: "Needs: #12, ADR-0003. Touches the same part as #9" needs two.
#
# The repository is that of the checkout, or GH_REPO=owner/name. For another
# repository than the checkout's, local branches and changes are not looked at.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=merged-branch.sh
source "$HERE/merged-branch.sh"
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
HERE_REPO="$(repo_from_remote)" || HERE_REPO=""
CHECKOUT=""
[ "$(lower "$HERE_REPO")" != "$(lower "$GH_REPO")" ] || CHECKOUT="$PWD"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# next_issue: sets NUMBER to the next issue of this repository (workflow.md,
# which issue next), and names the ones it passes over.
next_issue() {
  local repo title number elsewhere="" need ref
  local -a repos
  while IFS= read -r repo; do repos+=("$repo"); done < <(project_repos)
  current_milestone "${repos[@]}"
  title="$MILESTONE"
  [ -n "$title" ] || not_ready "there is no open milestone in ${repos[*]}: plan the next iteration, /ai-dev-process:plan-iteration"
  echo "Milestone:  $title"

  milestones_of "$GH_REPO"
  number="$(jq -r --arg t "$title" 'first(.[] | select(.state == "open" and .title == $t) | .number) // empty' "$MILESTONES_OF")"
  echo '[]' > "$WORK/open"
  if [ -n "$number" ]; then
    get "$WORK/all" "repos/$GH_REPO/issues?milestone=$number&state=open&per_page=100"
    first_first < "$WORK/all" > "$WORK/open"
  fi

  if [ "$(jq length "$WORK/open")" -eq 0 ]; then
    for repo in "${repos[@]}"; do
      [ "$repo" != "$GH_REPO" ] || continue
      open_issues "$title" "$repo" > "$WORK/err" || unknown "$(head -n 1 "$WORK/err")"
      [ "${OPEN_ISSUES:-0}" -eq 0 ] || elsewhere="$elsewhere, $repo ($OPEN_ISSUES)"
    done
    [ -z "$elsewhere" ] || not_ready "'$title' has no open issue left in $GH_REPO; still open in ${elsewhere#, }"
    [ "$MILESTONE_CLOSED" -gt 0 ] || not_ready "'$title' has no issue yet: /ai-dev-process:plan-iteration"
    not_ready "'$title' has no open issue left in any repository; its retro is due: /ai-dev-process:close-iteration"
  fi

  for number in $(jq -r '.[].number' "$WORK/open"); do
    if started "$GH_REPO" "$number" "$CHECKOUT"; then echo "passed   #$number: $WHY"; continue; fi
    jq --argjson n "$number" 'first(.[] | select(.number == $n))' "$WORK/open" > "$WORK/candidate"
    read_needs "$WORK/candidate"
    need=""
    for ref in $NEEDS; do need_met "$GH_REPO" "$ref" || { need="$WHY"; break; }; done
    if [ -n "$need" ]; then echo "passed   #$number: it needs $need"; continue; fi
    NUMBER="$number"
    return 0
  done
  not_ready "every open issue of '$title' in $GH_REPO is started or waits for another"
}

[ -n "$NUMBER" ] || next_issue

# --- the checks

ISSUE="$WORK/issue"
get "$ISSUE" "repos/$GH_REPO/issues/$NUMBER"
[ "$(jq 'has("pull_request")' "$ISSUE")" = "false" ] || not_ready "#$NUMBER is a pull request, not an issue"
[ "$(jq -r .state "$ISSUE")" = "open" ] || not_ready "#$NUMBER is closed: $(jq -r .title "$ISSUE")"
ok "issue: #$NUMBER $(jq -r .title "$ISSUE")"

complete "$ISSUE" || not_ready "$MISSING"
for ref in $NEEDS; do
  need_met "$GH_REPO" "$ref" || not_ready "needs: $WHY"
  ok "needs: $WHY"
done

! started "$GH_REPO" "$NUMBER" "$CHECKOUT" || not_ready "started: $WHY"
ok "started: no branch and no open pull request"

if maintainers_step "$ISSUE"; then
  echo
  echo "#$NUMBER is the maintainer's step: nothing is built for it."
  exit 3
fi

if [ -n "$CHECKOUT" ]; then
  changes="$(git status --porcelain)" || unknown "git status failed"
  [ -z "$changes" ] || not_ready "checkout: it has uncommitted changes, $(head -n 1 <<<"$changes" | cut -c4-) first"
  ok "checkout: nothing uncommitted"
fi

echo
echo "#$NUMBER may start, if its criteria are checkable and it fits one pull request."
