#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Bring the project's board on GitHub into shape, so that sync-board.sh can show there
# where every issue stands. A project needs no board; this is for the maintainer who
# wants one. It can be run at any time, and again.
#
#   bash scripts/process/setup-board.sh --create "<title>"   # a new one, private
#   bash scripts/process/setup-board.sh                      # the one in .ai-dev-process.conf
#
# It adds the statuses that are missing (Backlog, Ready, In progress, In review, Done),
# creates the views `By iteration` and `Iterations`, and runs sync-board.sh. Statuses,
# views and cards that are there stay. With --create a board of that title is reused, and
# the two lines for .ai-dev-process.conf are printed, which every repository gets.
#
# At the end it lists what only GitHub's web page can do, as far as it is still to do.
#
# For the maintainer's machine: it needs a token with the scope `project`, and GraphQL,
# because nothing else creates views. A chat or a cloud session has neither.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"

die() { echo "board: $*" >&2; exit 1; }
USAGE="usage: bash scripts/process/setup-board.sh [--create \"<title>\"]"
CREATE=""
case "$#:${1:-}" in
  0:) ;;
  2:--create) CREATE="$2"; [ -n "$CREATE" ] || die "$USAGE" ;;
  *) die "$USAGE" ;;
esac
issues_connect > /dev/null || { issues_connect; exit 1; }
OWNER="$(conf_get board_owner)"
NUMBER="$(conf_get board_number)"
REPOS="$(project_repos)"
if [ -n "$CREATE" ]; then OWNER="${OWNER:-$(sed -n '1s|/.*||p' <<<"$REPOS")}"
elif [ -z "$OWNER" ] || [ -z "$NUMBER" ]; then
  die "no board is named in .ai-dev-process.conf (board_owner, board_number). To make one: --create \"<title>\""
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ask <what, for the message> <query> <variables, as JSON>: the answer is $WORK/answer
ask() {
  jq -n --arg q "$2" --argjson v "$3" '{query: $q, variables: $v}' \
    | gh api graphql --input - > "$WORK/answer" 2> "$WORK/err" \
    || die "$1 failed: $(tail -n 1 "$WORK/err"). It needs the scope \`project\` (gh auth refresh -s project). Run this again afterwards."
}

# --- which board

if [ -n "$CREATE" ]; then
  ask "looking for the boards of $OWNER" 'query boards($owner: String!) { repositoryOwner(login: $owner) { id
    ... on ProjectV2Owner { projectsV2(first: 100) { nodes { number title closed } } } } }' "$(jq -n --arg o "$OWNER" '{owner: $o}')"
  NUMBER="$(jq -r --arg t "$CREATE" '[.data.repositoryOwner.projectsV2.nodes[]? | select(.title == $t and (.closed | not)) | .number] | first // empty' "$WORK/answer")"
  if [ -n "$NUMBER" ]; then echo "exists   the board '$CREATE' ($OWNER/$NUMBER)"
  else
    id="$(jq -r '.data.repositoryOwner.id // empty' "$WORK/answer")"
    [ -n "$id" ] || die "GitHub knows no '$OWNER'."
    ask "creating the board" 'mutation create($owner: ID!, $title: String!) { createProjectV2(input: {ownerId: $owner, title: $title}) { projectV2 { number } } }' \
      "$(jq -n --arg o "$id" --arg t "$CREATE" '{owner: $o, title: $t}')"
    NUMBER="$(jq -r .data.createProjectV2.projectV2.number "$WORK/answer")"
    echo "created  the board '$CREATE' ($OWNER/$NUMBER)"
  fi
fi

read_board() {
  ask "reading the board $OWNER/$NUMBER" 'query board($owner: String!, $number: Int!) { repositoryOwner(login: $owner) { ... on ProjectV2Owner {
    projectV2(number: $number) { id url public
      field(name: "Status") { ... on ProjectV2SingleSelectField { id options { id name color description } } }
      views(first: 50) { nodes { id name number filter groupByFields(first: 5) { nodes { ... on ProjectV2FieldCommon { name } } } } }
      workflows(first: 50) { nodes { name enabled } } } } } }' \
    "$(jq -n --arg o "$OWNER" --argjson n "$NUMBER" '{owner: $o, number: $n}')"
  jq -e '.data.repositoryOwner.projectV2' "$WORK/answer" > "$WORK/board" || die "there is no board $OWNER/$NUMBER, or the token may not see it."
}
read_board

# --- the statuses. An option keeps its id, so no card loses its value. Names are compared in
# lower case: GitHub's own default says "In Progress". Of that default, Todo becomes Backlog.

jq -e '.field.id' "$WORK/board" > /dev/null || die "the board $OWNER/$NUMBER has no field Status."
jq '.field.options as $have
  | ($have | map(.name | ascii_downcase)) as $names
  | (if $names == ["todo", "in progress", "done"] then $have | .[0].name = "Backlog" | .[0].description = "" else $have end) as $have
  | [["Backlog", "GRAY"], ["Ready", "BLUE"], ["In progress", "YELLOW"], ["In review", "PURPLE"], ["Done", "GREEN"]] as $five
  | ($five | map(.[0] as $n | .[1] as $c | first($have[] | select((.name | ascii_downcase) == ($n | ascii_downcase)))
      // {name: $n, color: $c, description: ""})) as $first
  | {missing: [$five[][0] | select(ascii_downcase as $n | $names | index($n) | not)],
     options: ($first + ($have | map(select(.name as $n | all($first[]; .name != $n)))))}' "$WORK/board" > "$WORK/statuses"
if jq -e '.missing | length > 0' "$WORK/statuses" > /dev/null; then
  ask "adding the statuses" 'mutation statuses($field: ID!, $options: [ProjectV2SingleSelectFieldOptionInput!]) {
    updateProjectV2Field(input: {fieldId: $field, singleSelectOptions: $options}) { projectV2Field { ... on ProjectV2SingleSelectField { id } } } }' \
    "$(jq --slurpfile b "$WORK/board" '{field: $b[0].field.id, options}' "$WORK/statuses")"
  echo "added    the statuses $(jq -r '.missing | join(", ")' "$WORK/statuses")"
else
  echo "exists   the five statuses"
fi

# --- the views. One without a filter was left by a run that failed between the two calls.

view() {               # view <name> <filter>
  local id
  id="$(jq -r --arg n "$1" 'first(.views.nodes[] | select(.name == $n)) | .id' "$WORK/board")"
  if [ -n "$id" ] && jq -e --arg id "$id" 'any(.views.nodes[]; .id == $id and (.filter // "") != "")' "$WORK/board" > /dev/null; then
    echo "exists   the view '$1'"
    return 0
  fi
  if [ -z "$id" ]; then
    ask "creating the view '$1'" 'mutation view($board: ID!, $name: String!) { createProjectV2View(input: {projectId: $board, name: $name, layout: TABLE_LAYOUT}) { projectV2View { id } } }' \
      "$(jq --arg n "$1" '{board: .id, name: $n}' "$WORK/board")"
    id="$(jq -r .data.createProjectV2View.projectV2View.id "$WORK/answer")"
  fi
  ask "setting the filter of the view '$1'" 'mutation filter($view: ID!, $filter: String!) { updateProjectV2View(input: {viewId: $view, filter: $filter}) { projectV2View { id } } }' \
    "$(jq -n --arg v "$id" --arg f "$2" '{view: $v, filter: $f}')"
  echo "created  the view '$1' ($2)"
}
view "By iteration" "is:open -label:iteration"
view "Iterations" "is:open label:iteration"

# --- what is on it

named=""
if [ "$(conf_get board_owner)" = "$OWNER" ] && [ "$(conf_get board_number)" = "$NUMBER" ]; then
  named=1
  bash "$HERE/sync-board.sh" || die "sync-board.sh did not finish; run this again."
fi

# --- what is left

read_board
echo
if [ -z "$named" ]; then
  echo "Into .ai-dev-process.conf, in every repository of the project:"
  echo "  board_owner=$OWNER"
  echo "  board_number=$NUMBER"
  echo "Then run this again without --create, which puts the issues on it."
  echo
fi
jq -r --argjson repos "$(jq -Rn '[inputs]' <<<"$REPOS")" '
  (.url | sub("/$"; "")) as $url
  | (first(.views.nodes[] | select(.name == "By iteration"))) as $view
  | [ (if any($view.groupByFields.nodes[]?; .name == "Parent issue") then empty else
        "Group the view: \($url)/views/\($view.number), the arrow beside `By iteration` > Group by > Parent issue, then Save." end),
      (if any(.workflows.nodes[]; .name == "Pull request linked to issue" and .enabled) then
        "The rule `Pull request linked to issue` is on, and GitHub does not say what it sets. It should be `In review`: \($url)/workflows" else empty end),
      ([.workflows.nodes[] | select((.name | startswith("Auto-add to project")) and .enabled)] | length) as $auto
      | (if $auto >= ($repos | length) then empty else
        "So that an idea noted on the phone arrives by itself: a rule `Auto-add to project` for each repository, as many as your plan allows (\($repos | join(", "))): \($url)/workflows" end),
      (if .public then "The board is public. Its settings can make it private: \($url)/settings" else empty end) ]
  | if length == 0 then "Nothing is left to do by hand. The board: \($url)"
    else "Left to do by hand:", (to_entries[] | "  \(.key + 1). \(.value)") end' "$WORK/board"
