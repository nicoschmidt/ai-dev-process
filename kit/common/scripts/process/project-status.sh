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

repos=()
while IFS= read -r repo; do repos+=("$repo"); done < <(project_repos)
HOME_REPO="${repos[0]}"

# ref <owner/repo> <number>: how an issue is named; short in a project of one
ref() { if [ "${#repos[@]}" -eq 1 ]; then echo "#$2"; else echo "$1#$2"; fi; }

# checkout_of <owner/repo>: its directory in the project folder, or nothing
checkout_of() {
  local dir
  dir="$(dirname "$ROOT")/${1##*/}"
  if [ "$(lower "$1")" = "$(lower "$GH_REPO")" ]; then dir="$ROOT"; fi
  [ -e "$dir/.git" ] || return 0
  [ "$(cd "$dir" && lower "$(repo_from_remote)")" = "$(lower "$1")" ] || return 0
  echo "$dir"
}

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

read_one() {           # read_one "<what> <owner/repo>"
  local repo="${1#* }" k
  k="$(key "$repo")"
  case "${1%% *}" in
    milestones) milestones_of "$repo" ;;
    branches) branches_of "$repo" ;;
    pulls) get "$WORK/pulls.$k" "repos/$repo/pulls?state=all&per_page=100" ;;
    open) get "$WORK/open.$k" "repos/$repo/issues?state=open&per_page=100" ;;
    roadmap)           # it may be missing, which is no failure
      if gh api "repos/$repo/contents/docs/roadmap.md" > "$WORK/roadmap" 2> "$WORK/roadmap.err"; then return 0; fi
      grep -q 'HTTP 404' "$WORK/roadmap.err" \
        || refused "repos/$repo/contents/docs/roadmap.md" "$WORK/roadmap.err"
      rm "$WORK/roadmap" ;;
  esac
}
wanted=("roadmap $HOME_REPO")
for repo in "${repos[@]}"; do
  wanted+=("milestones $repo" "branches $repo" "pulls $repo" "open $repo")
done
together read_one "${wanted[@]}"
current_milestone "${repos[@]}"

START=""
if [ -n "$MILESTONE" ]; then
  START="$(for repo in "${repos[@]}"; do milestones_of "$repo"; cat "$MILESTONES_OF"; done \
    | jq -rs --arg t "$MILESTONE" 'add | map(select(.title == $t) | .created_at // empty) | min // empty')"
fi
read_more() {          # what depends on the current milestone
  local k number
  k="$(key "$1")"
  milestones_of "$1"
  number="$(jq -r --arg t "$MILESTONE" 'first(.[] | select(.state == "open" and .title == $t) | .number) // empty' "$MILESTONES_OF")"
  echo '[]' > "$WORK/done.$k"
  echo '[]' > "$WORK/process.$k"
  [ -z "$number" ] || get "$WORK/done.$k" "repos/$1/issues?milestone=$number&state=closed&per_page=100"
  [ -z "$START" ] || get "$WORK/process.$k" "repos/$1/issues?labels=process&state=all&since=$START&per_page=100"
}
together read_more "${repos[@]}"

# --- the open issues of the current iteration, by what holds them up

mkdir "$WORK/group"
: > "$WORK/closed"
open=0
for repo in "${repos[@]}"; do
  dir="$(checkout_of "$repo")"
  jq --arg t "$MILESTONE" 'map(select(.milestone.title == $t))' "$WORK/open.$(key "$repo")" | first_first > "$WORK/mine"
  for number in $(jq -r '.[].number' "$WORK/mine"); do
    open=$((open + 1))
    jq --argjson n "$number" 'first(.[] | select(.number == $n))' "$WORK/mine" > "$WORK/issue"
    line="- $(ref "$repo" "$number") $(jq -r .title "$WORK/issue")"
    ! maintainers_step "$WORK/issue" || line="$line (maintainer's step)"
    if pull_for "$repo" "$number"; then
      echo "$line — pull request $(ref "$repo" "$PULL")" >> "$WORK/group/1"
    elif started "$repo" "$number" "$dir"; then
      echo "$line — $WHY" >> "$WORK/group/2"
    elif ! complete "$WORK/issue" > /dev/null; then
      echo "$line — ${MISSING#*: }" >> "$WORK/group/5"
    else
      waits=""
      for need in $NEEDS; do need_met "$repo" "$need" || { waits="$WHY"; break; }; done
      if [ -n "$waits" ]; then echo "$line — needs $waits" >> "$WORK/group/4"; else echo "$line" >> "$WORK/group/3"; fi
    fi
  done
done

# --- the summary

or_none() { if [ -s "$1" ]; then cat "$1"; else echo "None."; fi; }
plural() { if [ "$1" -eq 1 ]; then echo "$1 $2"; else echo "$1 $2s"; fi; }

iteration() {
  local group
  echo "## Current iteration: ${MILESTONE:-none}"
  echo
  if [ -z "$MILESTONE" ]; then echo "There is no open milestone."; return 0; fi
  # The home repository comes first, so its description wins.
  for repo in "${repos[@]}"; do milestones_of "$repo"; cat "$MILESTONES_OF"; done \
    | jq -rs --arg t "$MILESTONE" 'add | map(select(.title == $t and .state == "open") | .description // "" | select(. != "")) | first // "No goal given."
      | gsub("\r"; "") | sub("\\s+$"; "") | split("\n") | map("> " + .) | join("\n")'
  for repo in "${repos[@]}"; do
    jq -r --arg r "$repo" --argjson single "$([ "${#repos[@]}" -eq 1 ] && echo true || echo false)" \
      'map(select(.pull_request == null)) | sort_by(.number) | .[]
      | "- \(if $single then "" else $r end)#\(.number) \(.title)\(if .state_reason == "not_planned" then " (not planned)" else "" end)"' \
      "$WORK/done.$(key "$repo")" >> "$WORK/closed"
  done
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
  for repo in "${repos[@]}"; do milestones_of "$repo"; cat "$MILESTONES_OF"; done | jq -s add > "$WORK/all-milestones"
  jq -r --arg t "$MILESTONE" "$BY_TITLE"'map(select(.state == "open" and .title != $t)) | group_by(.title) | sort_by(.[0].title | by_title) | .[]
    | "- Milestone \(.[0].title): \(map(.description // "" | select(. != "")) | first // "no goal given" | gsub("\r"; "") | split("\n")[0]) (\(map(.open_issues // 0) | add) open)"' \
    "$WORK/all-milestones" > "$WORK/after"
  if [ -f "$WORK/roadmap" ]; then
    # Sections up to "# Done" whose milestone does not exist, and the MVP mark.
    jq -r --slurpfile milestones "$WORK/all-milestones" '
      ($milestones[0] | map(.title)) as $titles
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
      | .[] | if has("mvp") then "- \(.mvp)" else "- Roadmap, no milestone yet: \(.title)\(if .goal == "" then "" else ": " + .goal end)" end' \
      "$WORK/roadmap" >> "$WORK/after" || unknown "docs/roadmap.md of $HOME_REPO could not be read"
  fi
  or_none "$WORK/after"
  [ -f "$WORK/roadmap" ] || { echo; echo "$HOME_REPO has no docs/roadmap.md."; }
}

pulls_and_branches() {
  local dir branch where state
  : > "$WORK/pr"; : > "$WORK/loose"; : > "$WORK/merged"; : > "$WORK/absent"
  for repo in "${repos[@]}"; do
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
  for repo in "${repos[@]}"; do
    jq -c --arg r "$(ref "$repo" '')" '.[] | select(.pull_request == null) | . + {ref: "\($r)\(.number)"}' "$WORK/open.$(key "$repo")"
  done > "$WORK/all-open"
  for repo in "${repos[@]}"; do
    jq -c --arg r "$(ref "$repo" '')" '.[] | select(.pull_request == null) | . + {ref: "\($r)\(.number)"}' "$WORK/process.$(key "$repo")"
  done > "$WORK/all-process"
  echo "## Inbox"
  echo
  jq -rs 'map(select(any(.labels[]; .name == "idea"))) | sort_by(.created_at) | reverse
    | "### Ideas: \(length)\(if length > 10 then ", the newest ten" else "" end)\n",
      (if length == 0 then "None." else .[:10][] | "- \(.ref) \(.title)" end)' "$WORK/all-open"
  echo
  echo "### About the process, since the iteration started"
  echo
  jq -rs --arg start "$START" 'map(select(.created_at >= $start)) | sort_by(.created_at)
    | if length == 0 then "None." else .[] | "- \(.ref) \(.title): \(.state)" end' "$WORK/all-process"
  echo
  echo "### Refined, in no milestone"
  echo
  jq -rs 'map(select(.milestone == null and any(.labels[]; .name | startswith("type:")) and all(.labels[]; .name != "idea")))
    | if length == 0 then "None." else .[] | "- \(.ref) \(.title)" end' "$WORK/all-open"
}

signals() {
  local closed merged
  : > "$WORK/signals"
  closed="$(wc -l < "$WORK/closed" | tr -d ' ')"
  merged="$(wc -l < "$WORK/merged" | tr -d ' ')"
  {
    if [ -z "$MILESTONE" ]; then echo "- No milestone is open: the next iteration is not planned."
    elif [ "$open" -eq 0 ] && [ "$closed" -eq 0 ]; then echo "- '$MILESTONE' has no issue yet: it is not planned to the end."
    elif [ "$open" -eq 0 ]; then echo "- '$MILESTONE' has no open issue left: its retro is due."
    else
      [ "$closed" -eq 0 ] || echo "- $closed of $((closed + open)) issues are closed. Is the goal met already? Then the iteration ends, and the rest moves on."
      [ -s "$WORK/group/3" ] || echo "- No open issue of '$MILESTONE' can start."
    fi
    [ ! -s "$WORK/group/5" ] || echo "- $(plural "$(wc -l < "$WORK/group/5" | tr -d ' ')" issue) of '$MILESTONE' not ready yet."
    [ "$merged" -eq 0 ] || echo "- $(if [ "$merged" -eq 1 ]; then echo "1 merged branch is"; else echo "$merged merged branches are"; fi) not cleaned up."
  } >> "$WORK/signals"
  echo "## Signals"
  echo
  or_none "$WORK/signals"
}

{
  echo "# Status of $(sed 's/ /, /g' <<<"${repos[*]}")"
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
