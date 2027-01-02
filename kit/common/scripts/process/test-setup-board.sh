#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise setup-board.sh with a repository in a temporary project folder and a stand-in
# for gh that keeps boards in a file. Writes nothing to GitHub.
#
#   bash scripts/process/test-setup-board.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# The stand-in: $GH_STATE/boards is a list as GitHub's GraphQL answers it. It goes by the
# name of the query. GH_FAIL is a name that fails.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
S="$GH_STATE"
[ -f "$S/boards" ] || echo '[]' > "$S/boards"
[ "$*" = "api graphql --input -" ] || { echo "unexpected gh call: $*" >&2; exit 2; }
asked="$(cat)"
name="$(jq -r '.query | capture("^(query|mutation) (?<n>[a-z]+)").n' <<<"$asked")"
echo "$name" >> "$S/calls"
if [ "$name" = "${GH_FAIL:-}" ]; then echo "gh: Your token has not been granted the required scopes" >&2; exit 1; fi
v="$(jq -c .variables <<<"$asked")"
change() { jq --argjson v "$v" "$1" "$S/boards" > "$S/new" && mv "$S/new" "$S/boards"; }
case "$name" in
  boards) jq '{data: {repositoryOwner: {id: "OWNER", projectsV2: {nodes: map({number, title, closed: (.closed // false)})}}}}' "$S/boards" ;;
  create)
    change '. + [{number: (length + 7), title: $v.title, id: "B\(length + 7)", url: "https://github.com/users/o/projects/\(length + 7)", public: false,
      field: {id: "F", options: [{id: "o1", name: "Todo", color: "GREEN", description: "x"}, {id: "o2", name: "In Progress", color: "YELLOW", description: "y"},
        {id: "o3", name: "Done", color: "PURPLE", description: "z"}]},
      views: {nodes: [{id: "V1", name: "View 1", number: 1, filter: "", groupByFields: {nodes: []}}]}, workflows: {nodes: [{name: "Item closed", enabled: true}]}}]'
    jq '{data: {createProjectV2: {projectV2: {number: last.number}}}}' "$S/boards" ;;
  board) jq --argjson v "$v" '{data: {repositoryOwner: {projectV2: (map(select(.number == $v.number)) | first)}}}' "$S/boards" ;;
  statuses)
    change 'map(if .field.id == $v.field then .field.options = [$v.options | to_entries[] | .value + {id: (.value.id // "new\(.key)")}] else . end)'; echo '{}' ;;
  view)
    change 'map(if .id == $v.board then .views.nodes += [{id: "V\(.views.nodes | length + 1)", name: $v.name, number: (.views.nodes | length + 1), filter: "", groupByFields: {nodes: []}}] else . end)'
    jq --argjson v "$v" '{data: {createProjectV2View: {projectV2View: {id: (.[] | select(.id == $v.board) | .views.nodes | last.id)}}}}' "$S/boards" ;;
  filter) change 'map(.views.nodes |= map(if .id == $v.view then .filter = $v.filter else . end))'; echo '{}' ;;
esac
STANDIN
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH"

check() {              # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then
    echo "  ok    $1"
  else
    echo "  FAIL  $1"
    echo "        expected: $2"
    echo "        actual:   $3"
    FAILURES=$((FAILURES + 1))
  fi
}
setup() {              # setup <name> [<lines of the conf>]
  REPO="$WORK/$1/app"
  export GH_STATE="$WORK/$1/github"
  mkdir -p "$GH_STATE" "$REPO/scripts/process"
  git init -q -b main "$REPO"
  git -C "$REPO" remote add origin https://github.com/o/app.git
  cp "$HERE"/{setup-board,gh-issues}.sh "$REPO/scripts/process/"
  echo 'echo "the issues are on it"; exit "${SYNC:-0}"' > "$REPO/scripts/process/sync-board.sh"
  printf 'home_repo=o/app\nmember_repos=o/data\n%s\n' "${2:-}" > "$REPO/.ai-dev-process.conf"
}
run() { ( cd / && bash "$REPO/scripts/process/setup-board.sh" "$@" ) 2>&1; }
statuses() { jq -r '.[0].field.options | map("\(.name):\(.id)") | join(" ")' "$GH_STATE/boards"; }
views() { jq -r '.[0].views.nodes[] | "\(.name)|\(.filter)"' "$GH_STATE/boards"; }
writes() { grep -cE '^(create|statuses|view|filter)$' "$GH_STATE/calls"; }
left() { sed -n '/^Left to do/,$p' <<<"$out" | grep -cE '^  [0-9]+\. '; }
BOARD=$'board_owner=o\nboard_number=7'

echo "a new board"
setup a
out="$(run --create "My board")"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "has the five statuses; GitHub's own keep their ids" "Backlog:o1 Ready:new1 In Progress:o2 In review:new3 Done:o3" "$(statuses)"
check "has the two views" $'View 1|\nBy iteration|is:open -label:iteration\nIterations|is:open label:iteration' "$(views)"
check "says what goes into the conf" "1 1" "$(grep -cx '  board_owner=o' <<<"$out") $(grep -cx '  board_number=7' <<<"$out")"
check "does not fill it before that" "0" "$(grep -c 'the issues are on it' <<<"$out")"
check "says what is left: the grouping, with its address, and the ideas from the phone" "2 1 1" \
  "$(left) $(grep -c 'projects/7/views/2, .*Parent issue' <<<"$out") $(grep -c 'Auto-add to project.*o/app, o/data' <<<"$out")"
: > "$GH_STATE/calls"
out="$(run --create "My board")"; code=$?
check "again: no second one, nothing is written, the same number" "0 1 0 1" \
  "$code $(jq length "$GH_STATE/boards") $(writes) $(grep -cx '  board_number=7' <<<"$out")"
echo "$BOARD" >> "$REPO/.ai-dev-process.conf"
out="$(run)"; code=$?
check "named in the conf: fills it, and no longer says what goes there" "0 1 0" "$code $(grep -c 'the issues are on it' <<<"$out") $(grep -c 'Into .ai-dev' <<<"$out")"
out="$(SYNC=2 run)"; check "filling it fails: so does this" "1" "$?"

echo "a board that is there"
setup b "$BOARD"
echo '[{"number": 7, "title": "Old", "id": "B7", "url": "https://github.com/users/o/projects/7", "public": true,
  "field": {"id": "F", "options": [{"id": "a", "name": "Todo", "color": "GREEN", "description": ""}, {"id": "b", "name": "backlog", "color": "RED", "description": "mine"},
    {"id": "c", "name": "Blocked", "color": "RED", "description": ""}, {"id": "d", "name": "Done", "color": "GRAY", "description": ""}]},
  "views": {"nodes": [{"id": "V1", "name": "By iteration", "number": 4, "filter": "is:open", "groupByFields": {"nodes": [{"name": "Parent issue"}]}}]},
  "workflows": {"nodes": [{"name": "Auto-add to project", "enabled": true}, {"name": "Auto-add to project 2", "enabled": true}, {"name": "Pull request linked to issue", "enabled": true}]}}]' > "$GH_STATE/boards"
out="$(run)"; code=$?
check "gets what is missing, and keeps its own statuses" "0 backlog:b Ready:new1 In progress:new2 In review:new3 Done:d Todo:a Blocked:c" "$code $(statuses)"
check "keeps color and text of them" "RED mine" "$(jq -r '.[0].field.options[0] | "\(.color) \(.description)"' "$GH_STATE/boards")"
check "a view of that name stays as it is" $'By iteration|is:open\nIterations|is:open label:iteration' "$(views)"
check "says only what is left: the rule, and that it is public" "2 1 1" "$(left) $(grep -c 'Pull request linked to issue' <<<"$out") $(grep -c 'is public' <<<"$out")"
: > "$GH_STATE/calls"
run > /dev/null; check "again: nothing is written" "0" "$(writes)"
jq '.[0].public = false | .[0].workflows.nodes |= map(select(.name != "Pull request linked to issue"))' "$GH_STATE/boards" > "$GH_STATE/x" && mv "$GH_STATE/x" "$GH_STATE/boards"
out="$(run)"; check "all is done: says so" "1" "$(grep -c '^Nothing is left to do by hand' <<<"$out")"

echo "a call fails"
setup want; run --create T > /dev/null; WANT="$(cat "$GH_STATE/boards")"
for call in boards create board statuses view filter; do
  setup "x-$call"
  out="$(GH_FAIL="$call" run --create T)"; code=$?
  check "$call: stops, and says what it needs" "1 1" "$code $(grep -c '^board: .* failed: .*scope `project`' <<<"$out")"
  out="$(run --create T)"; code=$?
  check "$call: run again, all is as it should be" "0 $WANT" "$code $(cat "$GH_STATE/boards")"
done

echo "no board, or the wrong arguments"
setup c
out="$(run)"; check "none named: says how to make one" "1 1" "$? $(grep -c -- '--create' <<<"$out")"
setup d "$BOARD"
out="$(run)"; check "one that is not there: says so" "1 1" "$? $(grep -c 'there is no board o/7' <<<"$out")"
for args in "--create" "My" "--create a b"; do
  # shellcheck disable=SC2086
  out="$(run $args)"; check "'$args' is refused" "1 1" "$? $(grep -c 'usage:' <<<"$out")"
done

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
