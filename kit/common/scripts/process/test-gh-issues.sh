#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise gh-issues.sh against a stand-in for gh (stand-in-gh.sh), which keeps
# the issues and their order in a file. Needs no credentials and writes nothing to
# GitHub.
#
#   bash scripts/process/test-gh-issues.sh
#
# Run this after changing gh-issues.sh. Twice a broken helper reached the
# maintainer because nothing could call the real gh; a stand-in can.

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
export GH_STATE="$WORK/github"
CALLS="$GH_STATE/calls"        # key|repository|arguments, one per gh call
FAILURES=0
mkdir -p "$WORK/bin"
cp "$HERE/stand-in-gh.sh" "$WORK/bin/gh"; chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH"
cd "$WORK"                     # in no repository, whose .ai-dev-process.conf would count

reset() {              # no issues, no calls, and nothing remembered by the helpers
  rm -rf "$GH_STATE"; mkdir -p "$GH_STATE"; : > "$CALLS"
  FOUND="" FOUND_TITLE="" FOUND_STATE=""
}
have() { gh stand-in add "$@"; }       # <owner/repo> <number> <title> <labels> <state> <parent>
show() { gh stand-in show; }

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
calls() { grep -c "^$1|" "$CALLS"; }
writes() { grep -cE '^(issue (create|edit|close)|api (order|add sub-issue|remove sub-issue|edit issue))[|]' "$CALLS"; }
put() { jq --arg i "$1" --rawfile b /dev/stdin 'map(if "\(.repo)#\(.number)" == $i then .body = $b else . end)' \
  "$GH_STATE/issues.json" > "$WORK/db" && mv "$WORK/db" "$GH_STATE/issues.json"; }
raw() { jq -j --arg i "$1" '.[] | select("\(.repo)#\(.number)" == $i) | .body' "$GH_STATE/issues.json"; }
body() { raw "$1"; echo .; }           # the dot keeps trailing newlines

export GH_REPO="example-owner/example-repo"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"

echo "owner/name from the git remote"
tmp="$(mktemp -d)"
git -C "$tmp" init -q
git -C "$tmp" remote add origin "git@github.com:an-owner/a-repo.git"
check "ssh remote" "an-owner/a-repo" "$(cd "$tmp" && repo_from_remote)"
git -C "$tmp" remote set-url origin "https://github.com/an-owner/a-repo.git"
check "https remote" "an-owner/a-repo" "$(cd "$tmp" && repo_from_remote)"
git -C "$tmp" remote set-url origin "https://github.com/an-owner/a-repo"
check "https remote without .git" "an-owner/a-repo" "$(cd "$tmp" && repo_from_remote)"
git -C "$tmp" remote remove origin
( cd "$tmp" && repo_from_remote ) >/dev/null 2>&1
check "no remote fails" "1" "$?"

echo "the project's repositories from .ai-dev-process.conf"
check "no conf: this repository" "example-owner/example-repo" "$(cd "$tmp" && project_repos)"
printf 'home_repo=o/home\nmember_repos=o/a  o/b \n' > "$tmp/.ai-dev-process.conf"
check "home first, then the members" "o/home o/a o/b" "$(cd "$tmp" && project_repos | tr '\n' ' ' | sed 's/ $//')"
printf 'home_repo=<owner>/<repository>\nmember_repos=\n' > "$tmp/.ai-dev-process.conf"
check "a placeholder counts as unset" "example-owner/example-repo" "$(cd "$tmp" && project_repos)"
rm -rf "$tmp"

I=example-owner/example-repo            # the only repository, so also the home
start() {              # an iteration with two issues and its retro, and one issue outside
  reset
  if [ ! -f "$WORK/start" ]; then
    have $I 12 "003 Export" iteration
    have $I 41 "Totals" type:feature open $I#12
    have $I 42 "Print" type:feature open $I#12
    have $I 43 "003 Export: retro" type:chore,retro open $I#12
    have $I 44 "Export as PDF" type:feature
    cp "$GH_STATE/issues.json" "$WORK/start"
  fi
  cp "$WORK/start" "$GH_STATE/issues.json"
}
order() {              # order [<iteration>]: the numbers of its issues, in their order
  jq -r --argjson n "${1:-12}" '. as $all | .[] | select(.number == $n and (.labels | index("iteration"))) | .children
    | map(. as $c | $all[] | select(.id == $c) | .number) | join(" ")' "$GH_STATE/issues.json"
}
stops() {              # stops <helper…>: as a handover calls it; sets out and code
  out="$({ "$@" <<< "A body" || exit 1; echo "CARRIED ON"; } 2>&1)"; code=$?
  check "the caller exits non-zero, and does not carry on" "1 0" "$code $(grep -c 'CARRIED ON' <<<"$out")"
}

echo "the stand-in"
start
check "applies --jq to every answer" "41 42 43/open/12" \
  "$(gh api "repos/$I/issues/12/sub_issues" --jq '[.[].number | tostring] | join(" ")')/$(gh api "repos/$I/issues/41" --jq .state)/$(gh api --paginate "repos/$I/issues?labels=iteration" --jq '.[].number')"
gh api "repos/$I/issues/99" --jq .state > /dev/null 2>&1; check "fails where GitHub does" "1" "$?"
gh api "repos/$I/labels" > /dev/null 2>&1; check "refuses what it does not know" "2" "$?"

echo "a new issue into an iteration"
start
out="$(create_issue "type:feature" "003 Export" "Export as CSV" <<< "A body"; echo "number=$LAST_ISSUE_NUMBER")"; code=$?
check "succeeds" "0" "$code"
check "reports it" "1" "$(grep -c "^created  https://github.com/$I/issues/45" <<<"$out")"
check "sets the number" "number=45" "$(grep '^number=' <<<"$out")"
check "says which iteration" "1" "$(grep -cx "         $I#45 iteration = 003 Export" <<<"$out")"
check "creates it with its label" "1" "$(show | grep -cxF "  $I#45 Export as CSV [type:feature]")"
check "at the end, before the retro" "41 42 45 43" "$(order)"

echo "a new issue with two labels"
start
out="$(create_issue "type:chore,maintainer" "003 Export" "Try it with users" <<< "A body")"; code=$?
check "both reach gh, separated by a comma as gh expects" "0 1" "$code $(grep -c -- '--label type:chore,maintainer --title' "$CALLS")"

echo "a new issue without an iteration"
reset
out="$(create_issue "idea" "" "Just an idea" <<< "A body")"; code=$?
check "succeeds" "0" "$code"
check "asks for no iteration and writes only the issue" "0 1" "$(calls 'api iterations') $(writes)"

echo "an iteration that does not exist"
start
have $I 11 "002 Scene" iteration closed
stops create_issue "type:feature" "003 Typo" "Export as CSV"
check "creates nothing" "0" "$(writes)"
check "lists the open iterations" "003 Export" "$(grep -E '^    ' <<<"$out" | sed 's/^ *//')"
check "an issue that only has the title is none" "1" "$(have $I 50 "004 Print" idea; iteration_check "004 Print" > /dev/null; echo $?)"

echo "a closed iteration"
start
have $I 11 "002 Scene" iteration closed
for helper in "create_issue type:feature" "set_iteration"; do
  : > "$CALLS"
  # shellcheck disable=SC2086
  if [ "$helper" = set_iteration ]; then stops set_iteration 44 "002 Scene"; else stops $helper "002 Scene" "Export as CSV"; fi
  check "$helper: says it is closed" "1" "$(grep -c "is closed" <<<"$out")"
  check "$helper: writes nothing" "0" "$(writes)"
done

echo "an issue with the same title exists"
start
out="$(create_issue "type:feature" "003 Export" "Export as PDF" <<< "A body"; echo "number=$LAST_ISSUE_NUMBER")"; code=$?
check "succeeds" "0" "$code"
check "reuses its number" "number=44" "$(grep '^number=' <<<"$out")"
check "says so" "1" "$(grep -c '^exists .*/issues/44 .*reused' <<<"$out")"
check "creates nothing" "0" "$(calls 'issue create')"
check "puts it into the iteration" "41 42 44 43" "$(order)"

echo "the same title twice, as a handover script run twice"
start
for run in 1 2; do
  out="$(create_issue "type:bug" "003 Export" "Run me twice" <<< "A body" || exit 1)"; code=$?
  check "run $run succeeds" "0" "$code"
  [ "$run" = 1 ] && : > "$CALLS"
done
check "the second writes nothing" "0" "$(writes)"
check "one issue exists, in its place" "41 42 45 43" "$(order)"

echo "several issues with that title"
reset
have $I 30 Twin type:bug; have $I 21 Twin type:bug
out="$(create_issue "type:bug" "" "Twin" <<< "A body"; echo "number=$LAST_ISSUE_NUMBER")"
check "reuses the oldest" "number=21" "$(grep '^number=' <<<"$out")"

# Handovers call the helpers as `create_issue … || exit 1`. Under `||` bash
# suspends `set -e` inside the function, so each gh call must be checked by
# the helper itself. Each case runs the documented form and asserts that the
# caller stops, and that the message names the step that failed.
echo "gh failing, called as a handover calls the helpers"
for step in "api iterations" "issue list" "issue create" "api issue" "api sub_issues" "api add sub-issue" "api order"; do
  start
  echo "$step fails:"
  GH_FAIL="$step" stops create_issue "type:bug" "003 Export" "A title"
  check "the message names it" "1" "$(grep -c "^gh $step failed" <<<"$out")"
  out="$(create_issue "type:bug" "003 Export" "A title" <<< "A body")"
  check "run again, it exists once and in its place" "41 42 45 43" "$(order)"
done
echo "an answer that is no list:"
start
out="$(gh() { echo '{"message": "odd"}'; }; iteration_check "003 Export" 2>&1)"; code=$?
check "fails, and says so" "1 1" "$code $(grep -c 'not a list' <<<"$out")"

echo "gh answers issue create without an issue url"
reset
FIXTURE_ISSUE_URL="" stops create_issue "type:bug" "" "A title"
check "nothing is reported as created" "0" "$(grep -c '^created' <<<"$out")"

echo "set_iteration"
start
out="$(set_iteration 44 "003 Export")"; code=$?
check "succeeds" "0" "$code"
check "at the end, before the retro" "41 42 44 43" "$(order)"
: > "$CALLS"
out="$(set_iteration 44 "003 Export")"; code=$?
check "again: succeeds, and writes nothing" "0 0" "$code $(writes)"
have $I 13 "004 Print" iteration
have $I 46 "Margins" type:feature open $I#13
out="$(set_iteration 42 "004 Print")"; code=$?
check "out of another one: succeeds" "0" "$code"
check "out of another one: it is in one only, and at the end without a retro" "41 44 43, 46 42" "$(order), $(order 13)"
check "out of another one: says from where" "1" "$(grep -c "moved from $I#12" <<<"$out")"
: > "$CALLS"
out="$(set_iteration 42 "")"; code=$?
check "into none: succeeds" "0 46" "$code $(order 13)"
: > "$CALLS"
out="$(set_iteration 42 "")"; code=$?
check "into none again: writes nothing" "0 0" "$code $(writes)"
have $I 47 "another retro" type:chore,retro
for args in "44" " " "x 003" "app#4 003"; do
  : > "$CALLS"
  echo "set_iteration $args:"
  # shellcheck disable=SC2086
  stops set_iteration $args
  check "calls nothing" "" "$(cat "$CALLS")"
done
echo "a second retro:"
stops set_iteration 47 "003 Export"
check "is not put there" "41 44 43 0" "$(order) $(writes)"
echo "an iteration into an iteration:"
stops set_iteration 13 "003 Export"
check "is not put there" "41 44 43 0" "$(order) $(writes)"
echo "taking one out fails:"
GH_FAIL="api remove sub-issue" stops set_iteration 41 ""
check "the message names it" "1" "$(grep -c '^gh api remove sub-issue failed' <<<"$out")"

echo "a project of two repositories, started in the member"
tmp="$(mktemp -d)"
git -C "$tmp" init -q
printf 'home_repo=o/home\nmember_repos=o/code\n' > "$tmp/.ai-dev-process.conf"
cd "$tmp" || exit 1
reset
have o/code 12 "003 Export" type:feature             # the same number and title, and no iteration
out="$(GH_REPO=o/code ensure_iteration "003 Export" "Users can take the report into a spreadsheet.")"; code=$?
check "succeeds" "0" "$code"
check "the iteration and its retro are in the home repository" \
  "o/home#17 003 Export [iteration]/  o/home#18 003 Export: retro [type:chore, retro]" \
  "$(show | grep home | tr '\n' '/' | sed 's/.$//')"
check "its text is the goal" "Users can take the report into a spreadsheet.." "$(body 'o/home#17')"
GH_REPO=o/code create_issue "type:feature" "003 Export" "Totals in the data" <<< "A body" > /dev/null
GH_REPO=o/home create_issue "type:feature" "003 Export" "Export as CSV" <<< "A body" > /dev/null
check "issues of both repositories, before the retro" "o/code#13 o/home#19 o/home#18" \
  "$(show | sed -n 's/^  \([^ ]*\) .*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
have o/code 20 "Later" type:feature
GH_REPO=o/home set_iteration o/code#20 "003 Export" > /dev/null
GH_REPO=o/home order_issue 19 before o/code#13 > /dev/null
GH_REPO=o/code order_issue 20 after o/home#19 > /dev/null
check "named with their repository, and put in order from either" "o/home#19 o/code#20 o/code#13 o/home#18" \
  "$(show | sed -n 's/^  \([^ ]*\) .*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
cd "$WORK" || exit 1
rm -rf "$tmp"

echo "ensure_iteration"
reset
LAST_ISSUE_NUMBER=7
ensure_iteration "003 Export" "The goal." > "$WORK/out"; code=$?
check "succeeds" "0" "$code"
check "leaves the number of the caller's last issue" "7" "$LAST_ISSUE_NUMBER"
: > "$CALLS"
create_issue "type:feature" "003 Export" "Export as CSV" <<< "A body" > /dev/null
check "one just created is not looked up in a list that can lag behind" "0 19 18" "$(calls 'api iterations') $(order 17)"
raw "$I#18" > "$WORK/retro"
check "the retro says what it needs and changes, and has criteria" "1 1 3" \
  "$(grep -c '^Needs: none' "$WORK/retro") $(grep -c '^Docs: .' "$WORK/retro") $(grep -c '^- ' "$WORK/retro")"
FOUND="" FOUND_TITLE=""
: > "$CALLS"
out="$(ensure_iteration "003 Export" "Another goal.")"; code=$?
check "again: succeeds, and writes nothing" "0 0" "$code $(writes)"
check "again: says both exist" "2" "$(grep -c '^exists' <<<"$out")"
reset
have $I 12 "003 Export" iteration,idea
have $I 41 "Totals" type:feature open $I#12
out="$(ensure_iteration "003 Export" "The goal.")"; code=$?
check "one that is still an idea: is planned now" "0 1" "$code $(show | grep -cxF "$I#12 003 Export [iteration]")"
check "one without a retro: gets it, at the end" "41 42" "$(order)"
for state in open closed; do
  reset
  have $I 12 "003 Export" iteration,idea $state
  out="$(export GH_LAG=1; ensure_iteration "003 Export" "The goal." 2>&1)"
  check "one just created ($state), not in the list by label yet: is not created again" "1" "$(show | grep -c '003 Export \[')"
done
check "and a closed one is seen as closed" "1" "$(grep -c 'is closed' <<<"$out")"
start
out="$(export GH_LAG=1; set_iteration 44 "003 Export")"; code=$?
check "an issue is put into one that was just created" "0 41 42 44 43" "$code $(order)"
echo "the second look fails:"
start
GH_LAG=1 GH_FAIL="issue list" stops ensure_iteration "003 Export" "D"
check "creates nothing" "0" "$(writes)"
reset
have $I 12 "003 Export" iteration closed
stops ensure_iteration "003 Export" "D"
check "a closed one: says so, and writes nothing" "1 0" "$(grep -c 'is closed' <<<"$out") $(writes)"
stops ensure_iteration "003 Export"
check "without a goal: writes nothing" "0" "$(writes)"
for step in "issue create" "issue edit" "api sub_issues" "api add sub-issue"; do
  reset
  [ "$step" != "issue edit" ] || have $I 17 "003 Export" iteration,idea
  echo "$step fails:"
  GH_FAIL="$step" stops ensure_iteration "003 Export" "D"
  check "the message names it" "1" "$(grep -c "^gh $step failed" <<<"$out")"
  ensure_iteration "003 Export" "D" > /dev/null
  check "run again, both are there once" "$I#17 003 Export [iteration]/  $I#18 003 Export: retro [type:chore, retro]/" "$(show | tr '\n' '/')"
done

echo "order_issue"
# moves <order afterwards> <calls that write> <arguments…>, from 41 42 44 45 and the retro 43
moves() {
  local want="$1" n="$2"; shift 2
  start; set_iteration 44 "003 Export" > /dev/null; have $I 45 "Margins" type:feature; set_iteration 45 "003 Export" > /dev/null
  : > "$CALLS"
  out="$(order_issue "$@")"; code=$?
  check "$*" "0 $want ($n)" "$code $(order) ($(writes))"
  order_issue "$@" > /dev/null; code=$?
  check "$* again: writes nothing" "0 $want ($n)" "$code $(order) ($(writes))"
}
moves "41 44 42 45 43" 1 44 before 42
moves "41 44 45 42 43" 1 42 after 45
moves "42 41 44 45 43" 1 41 after 42
moves "42 44 41 45 43" 1 41 before 45
moves "45 41 42 44 43" 1 45 first
moves "42 44 45 41 43" 1 41 last
moves "41 42 44 45 43" 0 41 first
moves "41 42 44 45 43" 0 45 last
moves "41 42 44 45 43" 0 44 before 45
moves "41 42 44 45 43" 0 45 before 43
moves "41 42 44 45 43" 0 43 last
moves "41 44 42 45 43" 1 "#44" before "$I#42"
start
gh api -X PATCH "repos/$I/issues/12/sub_issues/priority" -F sub_issue_id=700004 -F before_id=700002 > /dev/null
check "a retro that was moved by hand" "43 41 42" "$(order)"
order_issue 43 last > /dev/null
check "is put back" "41 42 43" "$(order)"
start
gh api -X DELETE "repos/$I/issues/12/sub_issue" -F sub_issue_id=700004 > /dev/null
order_issue 41 last > /dev/null
check "last, without a retro" "42 41" "$(order)"
start
have $I 13 "004 Print" iteration; have $I 46 "Margins" type:feature open $I#13
have $I 11 "002 Scene" iteration closed; have $I 47 "Old" type:feature open $I#11
have $I 48 "An epic" type:feature; have $I 49 "Its part" type:feature open $I#48
refused() {            # refused <what the message says> <arguments…>
  local say="$1"; shift
  : > "$CALLS"
  echo "order_issue $*:"
  stops order_issue "$@"
  check "says why, and writes nothing" "1 0" "$(grep -c -- "$say" <<<"$out") $(writes)"
}
refused "nothing comes after the retro" 41 after 43
refused "the retro is the last one" 43 first
refused "the retro is the last one" 43 before 41
refused "not in the same iteration" 41 before 46
refused "not in the same iteration" 41 after 44
refused "before or after itself" 41 before 41
refused "in no iteration" 44 first
refused "which is closed" 47 first
refused "which is no iteration" 49 first
refused "needs an issue and its place" 41 before
refused "needs an issue and its place" 41 up
refused "needs an issue and its place" 41 first 42
refused "is no issue" 41 before code#3
refused "gh api issue failed" 41 before 99
for step in "api issue" "api sub_issues" "api order"; do
  echo "$step fails:"
  GH_FAIL="$step" stops order_issue 42 first
  check "the message names it, and the order is as it was" "1 41 42 43" "$(grep -c "^gh $step failed" <<<"$out") $(order)"
done

echo "link_issues"
MARK='<!-- linked issues -->'
three() {              # three issues in three repositories
  reset
  have o/home 4 One; have o/code 7 Two; have o/data.set 12 Three
  printf 'Own text.\n\n- a list' | put 'o/home#4'
  printf '### Goal\r\n\r\nSaid "so" & \\n $HOME `x`' | put 'o/data.set#12'
}
link3() { link_issues o/home#4 o/code#7 o/data.set#12; }
three
out="$(link3)"; code=$?
check "succeeds" "0" "$code"
check "the first names the two others, below its own text" \
  "$(printf 'Own text.\n\n- a list\n\n%s\n## In the other repositories\n\n- o/code#7\n- o/data.set#12.' "$MARK")" "$(body 'o/home#4')"
check "an empty body gets the section alone" \
  "$(printf '%s\n## In the other repositories\n\n- o/home#4\n- o/data.set#12.' "$MARK")" "$(body 'o/code#7')"
check "other text is kept word for word" \
  "$(printf '### Goal\r\n\r\nSaid "so" & \\n $HOME `x`\n\n%s\n## In the other repositories\n\n- o/home#4\n- o/code#7.' "$MARK")" "$(body 'o/data.set#12')"
cp "$GH_STATE/issues.json" "$WORK/before"
: > "$CALLS"
out="$(link3)"; code=$?
check "run again: succeeds" "0" "$code"
check "run again: writes nothing" "0" "$(calls 'api edit issue')"
check "run again: the bodies are unchanged" "" "$(diff "$WORK/before" "$GH_STATE/issues.json")"
{ raw 'o/home#4'; printf '\n\n- o/later#9 matters too\n'; } > "$WORK/longer"; put 'o/home#4' < "$WORK/longer"
out="$(link_issues o/home#4 o/new#5 2>/dev/null)"
check "an issue that cannot be read: nothing is written" "0" "$(calls 'api edit issue')"
have o/new 5 New; printf 'New.\n' | put 'o/new#5'
out="$(link_issues o/home#4 o/new#5)"; code=$?
check "a changed set: succeeds" "0" "$code"
check "a changed set: replaces the section, and keeps what stands below it" \
  "$(printf 'Own text.\n\n- a list\n\n%s\n## In the other repositories\n\n- o/new#5\n\n- o/later#9 matters too\n.' "$MARK")" "$(body 'o/home#4')"
three
printf 'Edited in the browser.\r\n\r\n%s\r\n## In the other repositories\r\n\r\n- o/old#1\r\n- o/old#2\r\n' "$MARK" | put 'o/home#4'
out="$(link3)"
check "a section with CRLF line ends is replaced too" "1" "$(body 'o/home#4' | grep -c 'linked issues')"
check "and holds no old number" "0" "$(body 'o/home#4' | grep -c 'o/old')"
for args in "" "o/home#4" "o/home#4 o/home#4" "o/home#4 #7" "o/home#4 code#7" "o/home#4 o/code#x" "o/home#4 https://github.com/o/code/issues/7"; do
  three
  # shellcheck disable=SC2086
  out="$({ link_issues $args || exit 1; echo "CARRIED ON"; } 2>&1)"; code=$?
  check "'$args' is refused" "1" "$code"
  check "'$args' calls nothing" "" "$(cat "$CALLS")"
done
for step in "api issue" "api edit issue"; do
  three
  out="$(export GH_FAIL="$step" GH_FAIL_ON=o/code/issues/7
         { link3 || exit 1; echo "CARRIED ON"; } 2>&1)"; code=$?
  check "$step fails: the caller exits non-zero" "1" "$code"
  check "$step fails: the message names the issue" "1" "$(grep -c "^gh $step failed: .*o/code#7" <<<"$out")"
done
out="$(link3)"
check "run again after a failed write: every issue is linked" "3" "$(jq --arg m "$MARK" 'map(select(.body | contains($m))) | length' "$GH_STATE/issues.json")"

echo "handover_done"
handover() {           # handover <helper that comes before it> [<conf>]: a script beside a repository, run from elsewhere
  rm -rf "$WORK/project"; mkdir -p "$WORK/project"
  git init -q "$WORK/project/app"
  echo "body" > "$WORK/project/issue-x-body.md"
  echo "other" > "$WORK/project/issue-y-body.md"
  printf '%s\n' "${2:-}" > "$WORK/project/app/.ai-dev-process.conf"
  mkdir -p "$WORK/project/app/scripts/process"
  echo 'echo "board ran, files left: $(ls .. | grep -c x)"; exit 2' > "$WORK/project/app/scripts/process/sync-board.sh"
  cat > "$WORK/project/create-x.sh" <<SCRIPT
set -euo pipefail
cd "\$(dirname "\$0")/app"
source "$HERE/gh-issues.sh"
$1 < ../issue-x-body.md || exit 1
handover_done ../issue-x-body.md
SCRIPT
  ( cd "$WORK" && bash project/create-x.sh ) 2>&1
}
out="$(handover true)"; code=$?
check "succeeds" "0" "$code"
check "removes the body and the script, and nothing else" "app issue-y-body.md" "$(ls "$WORK/project" | tr '\n' ' ' | sed 's/ $//')"
out="$(handover false)"; code=$?
check "a script that fails before it: fails" "1" "$code"
check "a script that fails before it: leaves every file" "app create-x.sh issue-x-body.md issue-y-body.md" "$(ls "$WORK/project" | tr '\n' ' ' | sed 's/ $//')"
BOARD=$'board_owner=o\nboard_number=7'
out="$(handover true "$BOARD")"; code=$?
check "with a board: brings it up to date last, and a failure there stops nothing" "0 board ran, files left: 0" "$code $(tail -n 1 <<<"$out")"
out="$(handover false "$BOARD")"
check "with a board, a script that fails before it: does not" "0" "$(grep -c 'board ran' <<<"$out")"
for conf in "" $'board_owner=\nboard_number=' "board_owner=o" $'board_owner=<owner>\nboard_number=7'; do
  out="$(handover true "$conf")"; code=$?
  check "without one (${conf//$'\n'/, }): says nothing about it" "0 0" "$code $(grep -c 'board' <<<"$out")"
done

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
