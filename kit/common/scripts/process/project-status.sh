#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Where does the project stand? Reads every repository of .ai-dev-process.conf
# and prints one summary in Markdown. Read-only, and over REST (`gh api`) only,
# so it runs in a cloud session too.
#
#   bash scripts/process/project-status.sh
#
# The current iteration with each open issue and what holds it up, what comes
# after it, pull requests and branches, the inbox, and signals such as a retro
# that is due. Local branches are read in the repositories checked out in the
# project folder. What to do next is not said here; the skill project-status
# does.
#
# When a call fails, it names the call, prints nothing else and exits with 2:
# half a status looks like a whole one. The summary can quote private
# repositories, so it is not for a public place.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel)"
cd "$ROOT"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"

[ "$#" -eq 0 ] || { echo "usage: bash scripts/process/$(basename "$0")" >&2; exit 2; }
issues_connect >&2 || exit 2

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

project

# together <function> <argument>…: runs it for every argument at the same time
# and stops when one of them failed, which has said why. What several say alike,
# such as that a repository is not attached, is printed once.
together() {
  local run="$1" arg pid failed=""
  local -a pids
  shift
  : > "$WORK/messages"
  for arg in "$@"; do ( "$run" "$arg" 2>> "$WORK/messages" ) & pids+=("$!"); done
  for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
  awk '!seen[$0]++' "$WORK/messages" >&2
  [ -z "$failed" ] || exit 2
}

# --- what GitHub knows. The names are those issue-state.sh looks for.

read_one() {           # read_one "<what> <owner/repo, or the number of an iteration>"
  local what="${1%% *}" repo="${1#* }" k
  k="$(key "$repo")"
  case "$what" in
    iterations) iterations ;;
    sub-issues) sub_issues "$repo" ;;
    branches) branches_of "$repo" ;;
    pulls) get "$WORK/pulls.$k" "repos/$repo/pulls?state=all&per_page=100" ;;
    open) get "$WORK/open.$k" "repos/$repo/issues?state=open&per_page=100" ;;
    process) get "$WORK/process.$k" "repos/$repo/issues?labels=process&state=all&since=$START&per_page=100" ;;
    roadmap)           # it may be missing, which is no failure
      if gh api "repos/$repo/contents/docs/roadmap.md" > "$WORK/roadmap" 2> "$WORK/roadmap.err"; then return 0; fi
      grep -q 'HTTP 404' "$WORK/roadmap.err" \
        || refused "repos/$repo/contents/docs/roadmap.md" "$WORK/roadmap.err"
      rm "$WORK/roadmap" ;;
  esac
}
wanted=("iterations $HOME_REPO" "roadmap $HOME_REPO")
for repo in "${REPOS[@]}"; do wanted+=("branches $repo" "pulls $repo" "open $repo"); done
together read_one "${wanted[@]}"

# What depends on the iterations: the issues of every open one, and what was noted
# about the process since the current one was created.
current_iteration
START=""
wanted=()
for number in $(jq -r '.[] | select(.state == "open" and .pull_request == null) | .number' "$ITERATIONS"); do wanted+=("sub-issues $number"); done
if [ -n "$ITERATION" ]; then
  jq --argjson n "$ITERATION_NUMBER" 'first(.[] | select(.number == $n))' "$ITERATIONS" > "$WORK/iteration"
  START="$(jq -r '.created_at // empty' "$WORK/iteration")"
  for repo in "${REPOS[@]}"; do wanted+=("process $repo"); done
fi
[ "${#wanted[@]}" -eq 0 ] || together read_one "${wanted[@]}"

# --- the issues of the current iteration, in its order, by what holds them up

mkdir "$WORK/group"
: > "$WORK/closed"
echo '[]' > "$WORK/work"
if [ -n "$ITERATION" ]; then sub_issues "$ITERATION_NUMBER"; cp "$SUB_ISSUES" "$WORK/work"; fi
count() { jq "map(select($1)) | length" "$WORK/work"; }      # count <condition in jq>
RETRO='any(.labels[]; .name == "retro")'
open="$(count '.state == "open"')"
open_work="$(count ".state == \"open\" and ($RETRO | not)")"     # without the retro

for i in $(jq -r 'keys[]' "$WORK/work"); do
  jq --argjson i "$i" '.[$i]' "$WORK/work" > "$WORK/issue"
  repo="$(jq -r .repo "$WORK/issue")"
  number="$(jq -r .number "$WORK/issue")"
  line="- $(ref "$repo" "$number") $(jq -r .title "$WORK/issue")"
  if [ "$(jq -r .state "$WORK/issue")" != "open" ]; then
    echo "$line$(jq -r 'if .state_reason == "not_planned" then " (not planned)" else "" end' "$WORK/issue")" >> "$WORK/closed"
    continue
  fi
  ! maintainers_step "$WORK/issue" || line="$line (maintainer's step)"
  ! is_retro "$WORK/issue" || line="$line (retro)"
  if pull_for "$repo" "$number"; then
    echo "$line — pull request $(ref "$repo" "$PULL")" >> "$WORK/group/1"
  elif started "$repo" "$number"; then
    echo "$line — $WHY" >> "$WORK/group/2"
  elif ! complete "$WORK/issue" "$ITERATION" > /dev/null; then
    echo "$line — ${MISSING#*: }" >> "$WORK/group/5"
  else
    waits=""
    for need in $NEEDS; do need_met "$repo" "$need" || { waits="$WHY"; break; }; done
    if [ -z "$waits" ] && [ "$open_work" -gt 0 ] && is_retro "$WORK/issue"; then waits="every other issue to be closed"; fi
    if [ -n "$waits" ]; then echo "$line — needs $waits" >> "$WORK/group/4"; else echo "$line" >> "$WORK/group/3"; fi
  fi
done

# --- the summary

or_none() { if [ -s "$1" ]; then cat "$1"; else echo "None."; fi; }
plural() { if [ "$1" -eq 1 ]; then echo "$1 $2"; else echo "$1 $2s"; fi; }

# The goal of an iteration: the first paragraph of its body
GOAL='def goal: (.body // "") | gsub("\r"; "") | gsub("<!--.*?-->"; ""; "m") | split("\n")
  | map(if test("^\\s*(#+\\s.*)?$") then "" else . end) | join("\n") | sub("^\n+"; "") | split("\n\n")[0] // "" | sub("\n+$"; "")
  | if . == "" then "No goal given." else . end;'

iteration() {
  local group
  echo "## Current iteration: ${ITERATION:-none}"
  echo
  if [ -z "$ITERATION" ]; then echo "There is no open iteration."; return 0; fi
  jq -r "$GOAL"'goal | split("\n") | map("> " + .) | join("\n")' "$WORK/iteration"
  echo
  echo "$(plural "$(wc -l < "$WORK/closed" | tr -d ' ')" issue) closed, $open open."
  for group in "1 In review" "2 Started, no pull request" "3 Can start" "4 Waits for another" "5 Not ready"; do
    [ -s "$WORK/group/${group%% *}" ] || continue
    echo
    echo "### ${group#* }"
    echo
    cat "$WORK/group/${group%% *}"
  done
  [ -s "$WORK/closed" ] || return 0
  echo
  echo "### Closed"
  echo
  cat "$WORK/closed"
}

after_it() {
  echo "## After it"
  echo
  jq -r --arg n "$ITERATION_NUMBER" "$BY_TITLE$GOAL"'map(select(.state == "open" and .pull_request == null and (.number | tostring) != $n))
    | sort_by(.title | by_title) | .[] | (.sub_issues_summary | (.total // 0) - (.completed // 0)) as $open
    | "- Iteration \(.title)\(if any(.labels[]; .name == "idea") then ", still an idea" else "" end): \(goal | gsub("\n"; " ")) (\($open) open)"' \
    "$ITERATIONS" > "$WORK/after"
  if [ -f "$WORK/roadmap" ]; then
    # Sections up to "# Done" whose iteration does not exist, and the MVP mark.
    jq -r --slurpfile iterations "$ITERATIONS" '
      ($iterations[0] | map(.title)) as $titles
      | def text: gsub("\\*\\*"; "") | sub("^\\s+"; "") | sub("\\s+$"; "");
      .content | gsub("\\s"; "") | @base64d | gsub("\r"; "") | gsub("<!--.*?-->"; ""; "m") | split("\n")
      | reduce .[] as $l ({out: [], stop: false};
          if .stop then .
          elif ($l | test("^# +Done\\b")) then .stop = true
          elif ($l | test("^## +Iteration +[0-9]")) then
            ($l | capture("^## +Iteration +(?<n>[0-9][0-9A-Za-z.]*)[ \t:—–-]*(?<t>.*?)[ \t]*$")) as $s
            | .out += [{title: ($s.n + (if $s.t == "" then "" else " " + $s.t end)), goal: ""}] | .in = false
          elif ($l | test("^\\*\\*MVP reached here:")) then .out += [{mvp: ($l | text)}] | .in = true
          elif ($l | test("^\\*\\*Goal:")) and (.out | length) > 0 and (.out[-1] | has("title")) then
            .out[-1].goal = ($l | text | sub("^Goal:\\s*"; "")) | .in = true
          elif ($l | test("^\\s*$")) or ($l | test("^(---|\\*\\*|#)")) then .in = false
          elif .in and (.out[-1] | has("mvp")) then .out[-1].mvp += " " + ($l | text)
          elif .in then .out[-1].goal += " " + ($l | text)
          else . end)
      | .out | map(select(has("mvp") or (.title as $t | $titles | index($t) | not)))
      | map(select((.mvp // .title) | test("<") | not))      # a placeholder of the template
      | .[] | if has("mvp") then "- \(.mvp)" else "- Roadmap, no iteration yet: \(.title)\(if .goal == "" then "" else ": " + .goal end)" end' \
      "$WORK/roadmap" >> "$WORK/after" || unknown "docs/roadmap.md of $HOME_REPO could not be read"
  fi
  or_none "$WORK/after"
  [ -f "$WORK/roadmap" ] || { echo; echo "$HOME_REPO has no docs/roadmap.md."; }
}

pulls_and_branches() {
  local dir branch where state
  : > "$WORK/pr"; : > "$WORK/loose"; : > "$WORK/merged"; : > "$WORK/absent"
  for repo in "${REPOS[@]}"; do
    pulls_of "$repo"; branches_of "$repo"
    jq -r --arg r "$(ref "$repo" '')" 'map(select(.state == "open")) | sort_by(.number) | .[]
      | (((now - (.created_at | fromdateiso8601)) / 86400) | floor) as $days
      | "- \($r)\(.number) \(.title), \(if .draft then "a draft, " else "" end)open since \(if $days == 0 then "today" elif $days == 1 then "1 day" else "\($days) days" end)"' "$PULLS_OF" >> "$WORK/pr"
    dir="$(checkout_of "$repo")"
    : > "$WORK/local"
    if [ -n "$dir" ]; then git -C "$dir" for-each-ref --format='%(refname:short)' refs/heads > "$WORK/local"
    else echo "$repo" >> "$WORK/absent"; fi
    jq -r '.[].name' "$BRANCHES_OF" > "$WORK/remote"
    while IFS= read -r branch; do
      case "$branch" in main|master|'') continue ;; esac
      where="on the remote"
      if grep -qxF -- "$branch" "$WORK/local"; then
        if grep -qxF -- "$branch" "$WORK/remote"; then where="local and on the remote"; else where="local"; fi
      fi
      state="$(jq -r --arg b "$branch" 'map(select(.head.ref == $b)) | sort_by(.number)
        | if any(.state == "open") then "open" elif any(.merged_at != null) then "merged as #\(map(select(.merged_at != null)) | last | .number)"
          elif length > 0 then "its pull request #\(last | .number) was closed without merge" else "no pull request" end' "$PULLS_OF")"
      case "$state" in
        open) ;;
        merged*) echo "- $repo $branch: $state, still there $where" >> "$WORK/merged" ;;
        *) echo "- $repo $branch: $state, $where" >> "$WORK/loose" ;;
      esac
    done < <(sort -u "$WORK/local" "$WORK/remote")
  done
  echo "## Pull requests and branches"
  echo
  echo "### Open pull requests"
  echo
  or_none "$WORK/pr"
  echo
  echo "### Branches without an open pull request"
  echo
  or_none "$WORK/loose"
  echo
  echo "### Merged branches not cleaned up"
  echo
  or_none "$WORK/merged"
  [ -s "$WORK/absent" ] || return 0
  echo
  echo "Not checked out in the project folder, so local branches are not known: $(tr '\n' ' ' < "$WORK/absent" | sed 's/ $//')."
}

inbox() {
  for repo in "${REPOS[@]}"; do
    jq -c --arg repo "$repo" --arg r "$(ref "$repo" '')" '.[] | select(.pull_request == null) | . + {repo: $repo, ref: "\($r)\(.number)"}' "$WORK/open.$(key "$repo")"
  done > "$WORK/all-open"
  : > "$WORK/all-process"
  if [ -n "$ITERATION" ]; then
    for repo in "${REPOS[@]}"; do
      jq -c --arg r "$(ref "$repo" '')" '.[] | select(.pull_request == null) | . + {ref: "\($r)\(.number)"}' "$WORK/process.$(key "$repo")"
    done > "$WORK/all-process"
  fi
  echo "## Inbox"
  echo
  jq -rs 'map(select(any(.labels[]; .name == "idea") and all(.labels[]; .name != "iteration"))) | sort_by(.created_at) | reverse
    | "### Ideas: \(length)\(if length > 10 then ", the newest ten" else "" end)\n",
      (if length == 0 then "None." else .[:10][] | "- \(.ref) \(.title)" end)' "$WORK/all-open"
  echo
  echo "### About the process, since the iteration started"
  echo
  jq -rs --arg start "$START" 'map(select(.created_at >= $start)) | sort_by(.created_at)
    | if length == 0 then "None." else .[] | "- \(.ref) \(.title): \(.state)" end' "$WORK/all-process"
  echo
  echo "### Refined, in no iteration"
  echo
  : > "$WORK/planned"
  for number in $(jq -r '.[] | select(.state == "open" and .pull_request == null) | .number' "$ITERATIONS"); do
    sub_issues "$number"
    jq -c '.[] | "\(.repo)#\(.number)"' "$SUB_ISSUES" >> "$WORK/planned"
  done
  jq -rs --slurpfile planned "$WORK/planned" 'map(select(("\(.repo)#\(.number)" | IN($planned[]) | not) and all(.labels[]; .name != "iteration") and any(.labels[]; .name | startswith("type:")) and all(.labels[]; .name != "idea")))
    | if length == 0 then "None." else .[] | "- \(.ref) \(.title)" end' "$WORK/all-open"
}

signals() {
  local closed merged retro
  : > "$WORK/signals"
  closed="$(wc -l < "$WORK/closed" | tr -d ' ')"
  merged="$(wc -l < "$WORK/merged" | tr -d ' ')"
  retro="$(jq -r "map(select($RETRO)) | if length == 0 then \"none\" elif any(.state == \"open\") then \"open\" else \"closed\" end" "$WORK/work")"
  {
    if [ -z "$ITERATION" ]; then echo "- No iteration is open: the next one is not planned."
    elif [ "$(count "$RETRO | not")" -eq 0 ]; then echo "- '$ITERATION' has no issue yet: it is not planned to the end."
    elif [ "$open_work" -eq 0 ]; then
      case "$retro" in
        open) echo "- Only the retro of '$ITERATION' is left: it is due." ;;
        closed) echo "- Every issue of '$ITERATION' is closed, its retro too, but the iteration is open." ;;
        none) echo "- '$ITERATION' has no open issue left, and no retro among its issues: the retro is due." ;;
      esac
    else
      [ "$closed" -eq 0 ] || echo "- $closed of $((closed + open)) issues are closed. Is the goal met already? Then the iteration ends, and the rest moves on."
      [ -s "$WORK/group/3" ] || echo "- No open issue of '$ITERATION' can start."
      [ "$retro" != "none" ] || echo "- '$ITERATION' has no retro among its issues."
    fi
    [ ! -s "$WORK/group/5" ] || echo "- $(plural "$(wc -l < "$WORK/group/5" | tr -d ' ')" issue) of '$ITERATION' not ready yet."
    [ "$merged" -eq 0 ] || echo "- $(if [ "$merged" -eq 1 ]; then echo "1 merged branch is"; else echo "$merged merged branches are"; fi) not cleaned up."
  } >> "$WORK/signals"
  echo "## Signals"
  echo
  or_none "$WORK/signals"
}

{
  echo "# Status of $(sed 's/ /, /g' <<<"${REPOS[*]}")"
  echo
  iteration
  echo
  after_it
  echo
  pulls_and_branches
  echo
  inbox
  echo
  signals
} > "$WORK/summary"
cat "$WORK/summary"
