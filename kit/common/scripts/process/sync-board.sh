#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Show on the project's board where every issue stands. The board is a view: this
# script calculates each status from the issues, branches and pull requests, and no
# rule and no script reads one.
#
#   bash scripts/process/sync-board.sh
#
# It adds the open issues of every repository in .ai-dev-process.conf that are missing,
# and corrects every status that is wrong, whoever caused it:
#
#   Backlog      an `idea`
#   Ready        any other open issue; an iteration that is planned
#   In progress  a branch for it exists; an iteration with an issue started or closed
#   In review    a pull request for it is open
#   Done         it is closed. Never set on an open issue: the board's own rule would
#                close it
#
# A branch can exist on another machine only. So an issue is not moved back from
# In progress because no branch is seen here; it is named. Issues of other repositories,
# pull requests, drafts and archived items on the board are left alone.
#
# GitHub's own rules write to the board as well, a moment later: an issue that was added
# becomes Backlog, and an iteration brings its sub-issues along. What is new also takes
# some seconds to show up in the list. So after it wrote something the script waits and
# looks again, until nothing is wrong. Run a second time, it changes nothing.
#
# It prints what it changed. Without a board in the conf (board_owner, board_number), or
# where the board cannot be reached, as in a chat, it says so in one line and succeeds.
# It needs a token with the scope `project`, and uses REST (`gh api`) only. When a call
# fails in between it exits with 2: what is set stays set, and the next run goes on.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"

[ "$#" -eq 0 ] || { echo "usage: bash scripts/process/$(basename "$0")" >&2; exit 2; }
OWNER="$(conf_get board_owner)"
NUMBER="$(conf_get board_number)"
if [ -z "$OWNER" ] || [ -z "$NUMBER" ]; then
  echo "board    none is named in .ai-dev-process.conf (board_owner, board_number)"
  exit 0
fi
issues_connect > /dev/null || { issues_connect; exit 2; }

WAIT="${BOARD_WAIT:-8}"                # seconds GitHub's own rules get before the next look; they took up to 6
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

project

# --- the board, and its statuses

# reach <file> <path>: one answer, or the line that says why there is no board here
reach() {
  gh api "$2" > "$1" 2> "$WORK/err" && return 0
  echo "board    $OWNER/$NUMBER cannot be reached from here and stays as it is: $(tail -n 1 "$WORK/err")." \
    "On the maintainer's machine it needs the scope \`project\` (gh auth refresh -s project)."
  exit 0
}
reach "$WORK/owner" "users/$OWNER"
if [ "$(jq -r '.type // empty' "$WORK/owner")" = "Organization" ]; then BOARD="orgs/$OWNER/projectsV2/$NUMBER"
else BOARD="users/$OWNER/projectsV2/$NUMBER"; fi
reach "$WORK/fields" "$BOARD/fields?per_page=100"

# As {"id": <field>, "options": {"ready": <id>, …}}. Names are compared in lower case:
# GitHub's own default says "In Progress".
jq 'map(select(.data_type == "single_select" and (.name | ascii_downcase) == "status")) | first // empty
  | {id, options: (.options | map({key: (.name.raw | ascii_downcase), value: .id}) | from_entries)}' \
  "$WORK/fields" > "$WORK/status" 2> /dev/null || unknown "gh api $BOARD/fields answered something unexpected"
[ -s "$WORK/status" ] || unknown "the board $OWNER/$NUMBER has no field Status, so nothing was changed on it"
missing="$(jq -r '(["Backlog", "Ready", "In progress", "In review", "Done"] | map(select(ascii_downcase as $s | $have[0].options | has($s) | not)))
  | join(", ")' --slurpfile have "$WORK/status" -n)"
[ -z "$missing" ] || unknown "the board $OWNER/$NUMBER has no status $missing, so nothing was changed on it. It has: $(jq -r '
  map(select((.name | ascii_downcase) == "status") | .options[].name.raw) | join(", ")' "$WORK/fields")"
FIELD="$(jq -r .id "$WORK/status")"

# --- what the issues say

read_one() {           # read_one "<what> <owner/repo, or the number of an iteration>"
  case "${1%% *}" in
    open) get "$WORK/open.$(key "${1#* }")" "repos/${1#* }/issues?state=open&per_page=100" ;;
    branches) branches_of "${1#* }" ;;
    pulls) pulls_of "${1#* }" ;;
  esac
}
wanted=()
for repo in "${REPOS[@]}"; do wanted+=("open $repo" "branches $repo" "pulls $repo"); done
together read_one "${wanted[@]}"

# wants <owner/repo> <number> <status>: a line of $WORK/wants
wants() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$WORK/wants"; }
: > "$WORK/wants"
: > "$WORK/started"                    # owner/repo#n, for the iterations below
for repo in "${REPOS[@]}"; do
  while read -r number kind; do
    case "$kind" in
      iteration) ;;
      idea) wants "$repo" "$number" "Backlog" ;;
      *)
        # The same functions as issue-ready.sh, so that both always say the same.
        if pull_for "$repo" "$number"; then status="In review"
        elif started "$repo" "$number"; then status="In progress"
        else status="Ready"; fi
        [ "$status" = "Ready" ] || echo "$repo#$number" >> "$WORK/started"
        wants "$repo" "$number" "$status"
        ;;
    esac
  done < <(jq -r --arg r "$repo" --arg home "$HOME_REPO" 'map(select(.pull_request == null)) | sort_by(.number) | .[]
    | [.labels[].name] as $l | "\(.number) \(if ($l | index("idea")) then "idea"
        elif $r == $home and ($l | index("iteration")) then "iteration" else "issue" end)"' "$WORK/open.$(key "$repo")")
done

# The iterations. One whose issues cannot be read keeps its status; the others go on.
failed=""
jq 'map(select(.pull_request == null and any(.labels[]; .name == "iteration")))' \
  "$WORK/open.$(key "$HOME_REPO")" > "$WORK/iterations"
for number in $(jq -r '.[] | select(all(.labels[]; .name != "idea")) | .number' "$WORK/iterations"); do
  if ! ( sub_issues "$number" ); then failed=1; continue; fi
  sub_issues "$number"
  if jq -e --rawfile started "$WORK/started" '($started | split("\n")) as $s
      | any(.[]; .state == "closed" or ("\(.repo)#\(.number)" as $i | $s | index($i)))' "$SUB_ISSUES" > /dev/null; then
    wants "$HOME_REPO" "$number" "In progress"
  else
    wants "$HOME_REPO" "$number" "Ready"
  fi
done

# As a list with what is needed of each issue. Iterations come first: GitHub puts their
# sub-issues on the board by itself.
for repo in "${REPOS[@]}"; do
  jq --arg r "$repo" --arg ref "$(ref "$repo" "")" --rawfile wants "$WORK/wants" '
    ($wants | split("\n") | map(select(. != "") | split("\t") | select(.[0] == $r) | {key: .[1], value: .[2]}) | from_entries) as $w
    | map(select(.pull_request == null and $w["\(.number)"]) | {id, number, title, ref: "\($ref)\(.number)", want: $w["\(.number)"],
        iteration: any(.labels[]; .name == "iteration")})' "$WORK/open.$(key "$repo")"
done | jq -s 'add | sort_by((.iteration | not), .ref, .number)' > "$WORK/wanted"

# --- the board, corrected until it is right

# todo: compares and prints a line for each thing to do, with tabs between
#   add|set|stays  <issue id>  <item, or ->  <status>  <status now, or ->  <ref and title>
todo() {
  get "$WORK/items" "$BOARD/items?fields=$FIELD&per_page=100"
  jq -r --slurpfile wanted "$WORK/wanted" --arg repos "${REPOS[*]}" --arg one "${#REPOS[@]}" '
    ($repos | split(" ") | map(ascii_downcase)) as $known
    | (map(select(.content_type == "Issue") | {item: .id, id: .content.id, state: .content.state, number: .content.number, title: .content.title,
        archived: (.archived_at != null), repo: (.content.repository_url | sub(".*/repos/"; "")),
        now: ([.fields[]? | select(.name | ascii_downcase == "status") | .value.name.raw?] | first)})) as $items
    | ($items | map({key: "\(.id)", value: .}) | from_entries) as $on
    | ($wanted[0][] | . as $w | $on["\(.id)"] as $i
        | if $i == null then ["add", .id, "-", .want, "-", "\(.ref) \(.title)"]
          elif $i.archived or $i.state == "closed" or (($i.now // "") | ascii_downcase) == (.want | ascii_downcase) then empty
          elif (($i.now // "") | ascii_downcase) == "in progress" and .want == "Ready" then ["stays", .id, $i.item, .want, $i.now, "\(.ref) \(.title)"]
          else ["set", .id, $i.item, .want, $i.now // "-", "\(.ref) \(.title)"] end),
      # Closed is what the board says and the list of open issues does not deny.
      ($items[] | select(.state == "closed" and (.archived | not) and ((.now // "") | ascii_downcase) != "done"
          and (.repo | ascii_downcase | IN($known[])) and (.id as $id | all($wanted[0][]; .id != $id)))
        | ["set", .id, .item, "Done", .now // "-", "\(if $one == "1" then "" else .repo end)#\(.number) \(.title)"])
    | map(tostring | gsub("[\t\n\r]"; " ")) | join("\t")' "$WORK/items" > "$WORK/todo" \
    || unknown "gh api $BOARD/items answered something unexpected"
}
set_status() {         # set_status <item> <status>
  jq --arg s "$2" '{fields: [{id, value: .options[$s | ascii_downcase]}]}' "$WORK/status" \
    | gh api -X PATCH "$BOARD/items/$1" --input - > /dev/null 2> "$WORK/err" \
    || unknown "gh api $BOARD/items/$1 failed, so $3 is not $2 on the board: $(tail -n 1 "$WORK/err")"
}
: > "$WORK/said"
say() { grep -qxF -- "$1" "$WORK/said" || { echo "$1" | tee -a "$WORK/said"; }; }    # what comes again is said once

settled=""
for round in 1 2 3 4 5 6; do
  [ "$round" -eq 1 ] || sleep "$WAIT"
  todo
  wrote=""
  while IFS=$'\t' read -r what id item status now name <&3; do
    case "$what" in
      stays) say "stays    $name: $now on the board, and nothing started is seen here"; continue ;;
      add)
        if gh api "$BOARD/items" -f type=Issue -F id="$id" > "$WORK/added" 2> "$WORK/err"; then
          item="$(jq -r '.id // empty' "$WORK/added")"
        elif grep -qi "already exists" "$WORK/err"; then
          item=""                      # a rule of GitHub's was faster; the next look finds it
        else
          unknown "gh api $BOARD/items failed, so $name is not on the board: $(tail -n 1 "$WORK/err")"
        fi
        say "added    $name: $status"
        [ -z "$item" ] || set_status "$item" "$status" "$name"
        ;;
      set)
        set_status "$item" "$status" "$name"
        # What a rule of GitHub's wrote over it meanwhile is corrected without a word.
        grep -qF -- "$name: $status" "$WORK/said" || say "set      $name: $status, was $([ "$now" = "-" ] && echo "without one" || echo "$now")"
        ;;
    esac
    wrote=1
  done 3< "$WORK/todo"
  if [ -z "$wrote" ]; then settled=1; break; fi
done
[ -n "$settled" ] || unknown "the board $OWNER/$NUMBER was changed again after each correction; look at its workflows, and run this again"
[ -z "$failed" ] || exit 2
