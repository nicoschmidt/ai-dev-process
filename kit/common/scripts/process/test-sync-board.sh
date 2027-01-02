#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise sync-board.sh with repositories in a temporary project folder and a stand-in
# for gh and the board. Writes nothing to GitHub.
#
#   bash scripts/process/test-sync-board.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export STAND_IN="$HERE/stand-in-gh.sh" BOARD_WAIT=0

# The stand-in: issues are kept by stand-in-gh.sh. The board is $GH_STATE/board, a list
# of {item, id of the issue, status, archived}; $GH_STATE/extra are items that are no
# issues of the project. $GH_STATE/<repository>.branches and .pulls are lists. RULE is
# what GitHub's own rule sets on an issue that was added, seen at the next look. With
# AUTO=1 an issue brings its sub-issues along, as GitHub's rule does. LAG is how many
# looks leave out an item that is new. A call whose arguments contain GH_FAIL fails.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
S="$GH_STATE"
[ -f "$S/board" ] || echo '[]' > "$S/board"
[ -f "$S/extra" ] || echo '[]' > "$S/extra"
[ "$1" = "api" ] || { echo "GraphQL is refused here: gh $*" >&2; exit 1; }
a="$*"
echo "$a" >> "$S/board-calls"
if [ -n "${GH_FAIL:-}" ] && [[ "$*" == *"$GH_FAIL"* ]]; then echo "gh: Server Error (HTTP 502)" >&2; exit 1; fi
change() { jq "$@" "$S/board" > "$S/board.new" && mv "$S/board.new" "$S/board"; }
base="users/ann/projectsV2/7"; [ "${OWNER_TYPE:-User}" = "User" ] || base="orgs/ann/projectsV2/7"
case "$*" in
  "api users/ann") echo "{\"login\": \"ann\", \"type\": \"${OWNER_TYPE:-User}\"}" ;;
  "api $base/fields?"*)
    jq -n --arg names "${STATUSES:-Backlog,Ready,In Progress,In review,Done}" '[{id: 1, name: "Title", data_type: "title"},
      {id: 9, name: "Status", data_type: "single_select", options: ($names | split(",") | map({id: "opt-\(.)", name: {raw: ., html: .}}))}]' ;;
  "api --paginate $base/items?"*"fields=9"*)
    change 'map(if .rule then .status = .rule | del(.rule) else . end)'
    cp "$S/board" "$S/board.seen"; change 'map(if (.hidden // 0) > 0 then .hidden -= 1 else . end)'
    jq --slurpfile board "$S/board.seen" --slurpfile extra "$S/extra" '. as $all | [$board[0][] | select((.hidden // 0) == 0) | . as $b | $all[] | select(.id == $b.id)
      | {id: $b.item, content_type: "Issue", archived_at: (if $b.archived then "2026-11-01T10:00:00Z" else null end),
         content: {id, number, title, state, repository_url: "https://api.github.com/repos/\(.repo)"},
         fields: [{id: 9, name: "Status", data_type: "single_select", value: (if $b.status then {name: {raw: $b.status}} else null end)}]}]
      + $extra[0]' "$S/issues.json" ;;
  "api $base/items -f type=Issue -F id="*)
    id="${a##*id=}"
    if jq -e --argjson id "$id" 'any(.[]; .id == $id)' "$S/board" > /dev/null; then
      echo "gh: Content already exists in this project (HTTP 422)" >&2; exit 1
    fi
    change --argjson id "$id" --arg rule "${RULE:-}" --arg auto "${AUTO:-}" --argjson lag "${LAG:-0}" --slurpfile issues "$S/issues.json" '
      map(.id) as $there | . + [($id, (select($auto != "") | $issues[0][] | select(.id == $id) | .children[]))
        | select(. as $i | $there | index($i) | not) | {item: (. + 5000), id: ., status: null, hidden: $lag}
        + (if $rule == "" then {} else {rule: $rule} end)]'
    echo "{\"id\": $((id + 5000))}" ;;
  "api -X PATCH $base/items/"*)
    item="${4##*/}"; body="$(cat)"
    change --argjson item "$item" --arg to "$(jq -r '.fields[0] | select(.id == 9) | .value | sub("^opt-"; "")' <<<"$body")" \
      'map(if .item == $item then .status = (if $to == "" then error("no status") else $to end) else . end)'
    if [ -n "${STUBBORN:-}" ]; then change --arg s "$STUBBORN" 'map(.rule = $s)'; fi
    echo '{}' ;;
  "api $base"*|*"projectsV2"*) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  *"/branches?"*|*"/pulls?"*)
    path="${a##* }"; rest="${path#repos/o/}"; what="${rest#*/}"
    cat "$S/${rest%%/*}.${what%%\?*}" 2>/dev/null || echo '[]' ;;
  *) GH_FAIL="" bash "$STAND_IN" "$@" ;;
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
have() { bash "$STAND_IN" stand-in add "$@"; }      # <owner/repo> <number> <title> <labels> <state> <parent>
setup() {              # setup <name>: o/home with its member o/code, both checked out
  PROJECT="$WORK/$1/My Project"
  export GH_STATE="$WORK/$1/github"
  mkdir -p "$GH_STATE"
  for repo in home code; do
    git init -q -b main "$PROJECT/$repo"
    git -C "$PROJECT/$repo" remote add origin "https://github.com/o/$repo.git"
    mkdir -p "$PROJECT/$repo/scripts/process"
    cp "$HERE"/{sync-board,gh-issues,issue-state}.sh "$PROJECT/$repo/scripts/process/"
    printf 'home_repo=o/home\nmember_repos=o/code\nboard_owner=ann\nboard_number=7\n' > "$PROJECT/$repo/.ai-dev-process.conf"
    git -C "$PROJECT/$repo" add -A; git -C "$PROJECT/$repo" commit -q -m init
  done
}
run() { ( cd / && bash "$PROJECT/${FROM:-home}/scripts/process/sync-board.sh" "$@" ) 2>&1; }
id_of() { jq --arg i "$1" '.[] | select("\(.repo)#\(.number)" == $i) | .id' "$GH_STATE/issues.json"; }
put() {                # put <owner/repo#n> <status> [archived]: it is on the board already
  [ -f "$GH_STATE/board" ] || echo '[]' > "$GH_STATE/board"
  jq --argjson id "$(id_of "$1")" --arg s "$2" --arg a "${3:-}" \
    '. + [{item: ($id + 5000), id: $id, status: (if $s == "" then null else $s end), archived: ($a != "")}]' \
    "$GH_STATE/board" > "$WORK/board.tmp" && mv "$WORK/board.tmp" "$GH_STATE/board"
}
board() {              # board [<owner/repo#n>]: its status there; without one, all of them
  jq -r --slurpfile issues "$GH_STATE/issues.json" --arg i "${1:-}" '.[] | . as $b | $issues[0][] | select(.id == $b.id)
    | "\(.repo)#\(.number)" as $r | if $i == "" then "\($r) \($b.status)" elif $r == $i then $b.status // "without one" else empty end' "$GH_STATE/board"
}
writes() { grep -cE 'items -f|PATCH' "$GH_STATE/board-calls"; }
branches() { jq -Rn '[inputs | {name: .}]' > "$GH_STATE/$1.branches"; }

# An iteration under way, one that is planned, one that is an idea; in two repositories
project() {
  setup "$1"
  have o/home 1 "001 Export" iteration
  have o/home 2 "002 Print" iteration
  have o/home 3 "003 Import" iteration,idea
  have o/home 10 "Export as CSV" type:feature open o/home#1
  have o/home 11 "Totals" type:feature open o/home#1
  have o/home 12 "001 Export: retro" type:chore,retro open o/home#1
  have o/home 13 "Margins" type:feature open o/home#2
  have o/home 14 "Dark mode" idea
  have o/home 15 "In none" type:bug
  have o/home 16 "Done long ago" type:bug closed
  have o/code 10 "Totals in the data" type:feature open o/home#1
  printf 'main\nfeat/10-totals\n' | branches code
  echo '[{"number": 30, "state": "open", "head": {"ref": "feat/10-csv"}, "body": "Closes #10"}]' > "$GH_STATE/home.pulls"
  printf 'main\nfeat/10-csv\n' | branches home
}

echo "a board with nothing on it"
project a
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "an idea" "Backlog" "$(board o/home#14)"
check "an issue that is worked out, in an iteration or in none" "Ready Ready Ready" "$(board o/home#11) $(board o/home#12) $(board o/home#15)"
check "one with a branch" "In Progress" "$(board o/code#10)"
check "one with an open pull request" "In review" "$(board o/home#10)"
check "an iteration that is an idea" "Backlog" "$(board o/home#3)"
check "an iteration that is planned" "Ready" "$(board o/home#2)"
check "an iteration with an issue that is started" "In Progress" "$(board o/home#1)"
check "a closed issue is not added" "" "$(board o/home#16)"
check "iterations come first, then the issues of every repository" "o/home#1 o/home#2 o/home#3 o/code#10" \
  "$(board | head -n 4 | sed 's/ .*//' | tr '\n' ' ' | sed 's/ $//')"
check "says what it added" "1 10" "$(grep -cx 'added    o/home#14 Dark mode: Backlog' <<<"$out") $(grep -c '^added ' <<<"$out")"
check "over REST alone" "0" "$(grep -vc '^api ' "$GH_STATE/board-calls")"
: > "$GH_STATE/board-calls"
out="$(run)"; code=$?
check "again: changes nothing, and says nothing" "0 0 " "$code $(writes) $out"
before="$(board)"
out="$(FROM=code run)"; code=$?
check "from a member: the same" "0 0 $before" "$code $(writes) $(board)"

echo "a status that is wrong"
project b
put o/home#14 Ready; put o/home#11 Done; put o/home#10 "In progress"; put o/home#15 ""; put o/home#16 Ready; put o/home#13 "In review"
put o/home#2 Backlog; put o/home#1 Ready
out="$(run)"; code=$?
check "succeeds" "0" "$code"
check "each is corrected, also one that somebody set to Done" "Backlog Ready In review Ready Ready" \
  "$(board o/home#14) $(board o/home#11) $(board o/home#10) $(board o/home#15) $(board o/home#2)"
check "a closed one becomes Done" "Done" "$(board o/home#16)"
check "after a pull request that was closed without a merge, with no branch: Ready again" "Ready" "$(board o/home#13)"
check "says what it was" "1 1" "$(grep -cx 'set      o/home#14 Dark mode: Backlog, was Ready' <<<"$out") $(grep -cx 'set      o/home#15 In none: Ready, was without one' <<<"$out")"
echo '[]' > "$GH_STATE/home.pulls"
out="$(run)"
check "a pull request closed without a merge, and the branch is there: In progress" "In Progress" "$(board o/home#10)"

echo "a branch on this machine only"
project c
git -C "$PROJECT/home" branch feat/11-totals
run > /dev/null
check "counts" "In Progress" "$(board o/home#11)"
git -C "$PROJECT/home" branch -D feat/11-totals > /dev/null 2>&1
out="$(run)"; code=$?
check "not seen any more, as from another machine: stays, and is named once" "0 In Progress 1" \
  "$code $(board o/home#11) $(grep -cx 'stays    o/home#11 Totals: In Progress on the board, and nothing started is seen here' <<<"$out")"

echo "an iteration with a closed issue and nothing started"
setup d
have o/home 1 "001 Export" iteration
have o/home 10 "Export as CSV" type:feature closed o/home#1
have o/home 11 "Totals" type:feature open o/home#1
run > /dev/null
check "is in progress" "In Progress" "$(board o/home#1)"

echo "GitHub's own rule writes a moment later"
project e
out="$(RULE=Backlog run)"; code=$?
check "what is Ready does not end in Backlog" "0 Ready Ready In review" "$code $(board o/home#11) $(board o/home#2) $(board o/home#10)"
check "and is named once, not for each correction" "10 0" "$(grep -c '^added ' <<<"$out") $(grep -c '^set ' <<<"$out")"
for lag in 0 1 2; do
  project "auto$lag"
  out="$(AUTO=1 RULE=Backlog LAG=$lag run)"; code=$?
  check "it adds the sub-issues of an iteration meanwhile, seen $lag looks later: no failure, and all are right" \
    "0 In Progress Ready Ready In review In Progress" "$code $(board o/home#1) $(board o/home#11) $(board o/home#12) $(board o/home#10) $(board o/code#10)"
  check "seen $lag looks later: each is named once, as added" "10 0" "$(grep -c '^added ' <<<"$out") $(grep -c '^set ' <<<"$out")"
done
project f
out="$(STUBBORN=Done run)"; code=$?
check "a rule that writes again each time: gives up, and says so" "2 1" "$code $(grep -c '^unknown  the board ann/7 was changed again' <<<"$out")"

echo "what is not the project's"
project g
echo '[{"id": 1, "content_type": "PullRequest", "content": {"id": 91, "number": 30, "title": "P", "state": "closed", "repository_url": "https://api.github.com/repos/o/home"}, "fields": []},
  {"id": 2, "content_type": "DraftIssue", "content": {"title": "D"}, "fields": []},
  {"id": 3, "content_type": "Issue", "content": {"id": 93, "number": 5, "title": "Elsewhere", "state": "closed", "repository_url": "https://api.github.com/repos/other/repo"}, "fields": []}]' > "$GH_STATE/extra"
put o/home#11 Backlog archived
out="$(run)"; code=$?
check "is left alone: a pull request, a draft, another repository" "0 0" "$code $(grep -cE 'PATCH .*items/[123] ' "$GH_STATE/board-calls")"
check "and so is an archived item" "Backlog" "$(board o/home#11)"

echo "the board of an organization, and a small i or a large one"
project h
out="$(OWNER_TYPE=Organization STATUSES="Backlog,Ready,In progress,In review,Done" run)"; code=$?
check "is found" "0 In progress" "$code $(board o/code#10)"

echo "no board, or none that can be used"
project i
sed -i.bak '/^board_/d' "$PROJECT/home/.ai-dev-process.conf"
out="$(run)"; code=$?
check "none is configured: one line, and nothing is asked" "0 board    none is named in .ai-dev-process.conf (board_owner, board_number) no" \
  "$code $out $([ -f "$GH_STATE/board-calls" ] && echo yes || echo no)"
for call in "api users/ann" "/fields"; do
  project "j${call//[^a-z]/}"
  out="$(GH_FAIL="$call" run)"; code=$?
  check "it cannot be reached ($call): one line, and it goes on" "0 1 1" "$code $(wc -l <<<"$out" | tr -d ' ') $(grep -c '^board    ann/7 cannot be reached from here.*HTTP 502' <<<"$out")"
done
project k
out="$(STATUSES="Todo,In Progress,Done" run)"; code=$?
check "it lacks a status: fails, and names it with those it has" \
  "2 unknown  the board ann/7 has no status Backlog, Ready, In review, so nothing was changed on it. It has: Todo, In Progress, Done" "$code $out"
check "it lacks a status: changes nothing" "0" "$(writes)"

echo "a call fails"
for call in "repos/o/code/issues?" "repos/o/home/branches" "repos/o/code/pulls" "--paginate users/ann/projectsV2/7/items"; do
  project "l${call//[^a-z]/}"
  out="$(GH_FAIL="$call" run)"; code=$?
  check "$call: fails, names it, and changes nothing" "2 1 0" "$code $(grep -c '^unknown  gh api .* failed' <<<"$out") $(writes)"
done
project m
out="$(GH_FAIL="id=$(id_of o/home#12)" run)"; code=$?
check "in the middle: fails, and says for which issue" "2 1" "$code $(grep -c '^unknown  gh api .*o/home#12 001 Export: retro is not on the board' <<<"$out")"
check "in the middle: what came before is there" "Ready" "$(board o/home#11)"
out="$(run)"; code=$?
check "in the middle: the next run goes on" "0 Ready Ready" "$code $(board o/home#12) $(board o/home#15)"
project n
put o/home#14 Ready
out="$(GH_FAIL="PATCH" run)"; code=$?
check "a status: fails, and says which" "2 1" "$code $(grep -c '^unknown  gh api .*o/home#1 001 Export is not In progress on the board' <<<"$out")"
project o
out="$(GH_FAIL="issues/1/sub_issues" run)"; code=$?
check "the issues of an iteration: everything else is right, and it exits with 2" "2 1  Ready In review" \
  "$code $(grep -c '^unknown  gh api .*sub_issues' <<<"$out") $(board o/home#1) $(board o/home#2) $(board o/home#10)"

out="$(run now)"; check "an argument is refused" "2" "$?"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
