#!/usr/bin/env bash
# Exercise milestones-to-iterations.sh with repositories in a temporary project folder
# and the stand-in of the kit (stand-in-gh.sh). Writes nothing to GitHub.
#
#   bash tests/test-milestones-to-iterations.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkdir -p "$WORK/bin"
export STAND_IN="$SRC/kit/common/scripts/process/stand-in-gh.sh"
# Labels, branches and pull requests are not what this is about.
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
case "$*" in
  "label list"*) printf 'idea\niteration\nretro\n' ;;
  "label create"*) ;;
  *"/branches?"*|*"/pulls?"*) echo '[]' ;;
  *"/contents/"*) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  *) exec bash "$STAND_IN" "$@" ;;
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
setup() {              # setup <name> [<members>]: o/app, with its members
  PROJECT="$WORK/$1/My Project"
  export GH_STATE="$WORK/$1/github"
  mkdir -p "$GH_STATE"
  for repo in app ${2:-}; do
    git init -q -b main "$PROJECT/$repo"
    git -C "$PROJECT/$repo" remote add origin "https://github.com/o/$repo.git"
    mkdir -p "$PROJECT/$repo/scripts/process"
    cp "$SRC"/kit/common/scripts/process/*.sh "$PROJECT/$repo/scripts/process/"
    printf 'home_repo=o/app\nmember_repos=%s\n' "$(for m in ${2:-}; do printf 'o/%s ' "$m"; done)" > "$PROJECT/$repo/.ai-dev-process.conf"
    git -C "$PROJECT/$repo" add -A; git -C "$PROJECT/$repo" commit -q -m init
  done
}
have() { gh stand-in add "$@"; }                 # <owner/repo> <number> <title> <labels> <state> <parent>
milestone() { gh stand-in milestone "$@"; }      # <owner/repo> <number> <title> <state> <text> <issue>…
run() { ( cd "$PROJECT" && bash "$SRC/milestones-to-iterations.sh" "$@" ) 2>&1; }
show() { gh stand-in show; }
of() { show | awk -v t="$1" '/^[^ ]/ { on = index($0, " " t " [") } on && /^  /' | sed 's/^  //; s/ .*//' | tr '\n' ' ' | sed 's/ $//'; }   # of <iteration>: its issues in order
body() { jq -r --arg t "$1" '.[] | select(.title == $t) | .body' "$GH_STATE/issues.json"; }
labels() { jq -r --arg t "$1" '.[] | select(.title == $t) | .labels | join(",")' "$GH_STATE/issues.json"; }
about() { jq -r --arg r "$1" --arg t "$2" '.[] | select(.repo == $r and .title == $t) | .state + "|" + .description' "$GH_STATE/milestones.json"; }
writes() { grep -cE '^(issue (create|edit)|api (order|add|remove|edit))' "$GH_STATE/calls"; }
status() { ( cd "$PROJECT/app" && bash scripts/process/project-status.sh ) 2>/dev/null \
  | awk '/^##+ / { on = /^## Current/ || (on && !/^## / && !/^### Closed/) } on' | sed -nE 's/^- ([^ ]*#[0-9]+) .*/\1/p' | tr '\n' ' ' | sed 's/ $//'; }      # the open issues of the current iteration

echo "one repository, without an order"
setup a
have o/app 41 "Sort" type:feature; have o/app 44 "Export" type:feature closed; have o/app 42 "Totals" type:feature; have o/app 50 "In none" type:bug
milestone o/app 3 "003 Export" open "Users can take the report into a spreadsheet." 41 42 44
before="$(show)"
out="$(run --show app)"; code=$?
check "--show: succeeds, and writes nothing" "0 0 $before" "$code $(writes) $(show)"
check "--show: says what becomes of it" "003 Export: a new iteration, 3 issues, 2 of them open/  1. #41 Sort/  2. #42 Totals/  3. #44 Export (closed)/  4. a new issue, the retro/  its text:/  | Users can take the report into a spreadsheet." \
  "$(sed -n '/^003/,/^$/p' <<<"$out" | tr '\n' '/' | sed 's,//*$,,')"
out="$(run app)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "the issues by number, closed ones too, and the retro last" "o/app#41 o/app#42 o/app#44 o/app#52" "$(of "003 Export")"
check "the label, and not an idea" "iteration" "$(labels "003 Export")"
check "its text is the description" "Users can take the report into a spreadsheet." "$(body "003 Export")"
check "the milestone is closed, with a link" \
  $'closed|Users can take the report into a spreadsheet.\n\nNow the iteration https://github.com/o/app/issues/51' "$(about o/app "003 Export")"
check "what is in no milestone is in no iteration" "1" "$(show | grep -c '^o/app#50 ')"
check "project-status: the same open issues, and the retro" "#52 #41 #42" "$(status)"
before="$(show)"; : > "$GH_STATE/calls"
out="$(run app)"; code=$?
check "again: nothing to do, and nothing is written" "0 0 $before" "$code $(writes) $(show)"

echo "several repositories, with an order"
setup b "data web"
for n in 20 21 22 23 24 25; do have o/app $n "App $n" type:feature; done
for n in 5 6 7; do have o/data $n "Data $n" type:feature; done
have o/web 9 "Web 9" type:feature
have o/app 30 "Next" type:feature
TEXT=$'The group plays a quest.\r\n\r\n## Order\r\n\r\n1. #22\r\n1. o/data#6, merged after #20\r\n1. [ ] #24 App 24\r\n1. #20\n1. https://github.com/o/web/issues/9 and O/Data#5, at any time\n1. #22, a second time\n   with a line more\n1. #99\n1. Play it. Then the retro\n\nWhat is left moves on.\n\n- a list\n- without #23 in front'
milestone o/app 7 "002b A quest" open "$TEXT" 20 21 22 23 24
milestone o/app 8 "002a Before" closed "Long ago." 25
milestone o/app 9 "002c Later" open "Later." 30
milestone o/data 1 "002b A quest" open "The data of it." 5 6 7
milestone o/web 4 "002b A quest" closed "" 9
out="$(run --show app "002b A quest")"
check "--show: one that is in no such milestone" "1" "$(grep -c '^  note: o/app#99 is named in the order, but is in no milestone' <<<"$out")"
check "--show: another text in a member" "1" "$(grep -c '^  note: o/data has a text of its own' <<<"$out")"
out="$(run app "002b A quest")"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "first what a list line begins with, each once, then the rest by number" \
  "o/app#22 o/data#6 o/app#24 o/app#20 o/web#9 o/data#5 o/app#21 o/app#23 o/data#7 o/app#32" "$(of "002b A quest")"
check "the text keeps the remarks, and not the list" \
  $'The group plays a quest.\n\n## Order\n\n- o/data#6, merged after #20\n- https://github.com/o/web/issues/9 and O/Data#5, at any time\n- #22, a second time\n   with a line more\n- Play it. Then the retro\n\nWhat is left moves on.\n\n- a list\n- without #23 in front' \
  "$(body "002b A quest")" 
check "the milestones are closed in both, and one closed before is left alone" "closed closed closed|" \
  "$(about o/app "002b A quest" | head -n 1 | cut -d'|' -f1) $(about o/data "002b A quest" | head -n 1 | cut -d'|' -f1) $(about o/web "002b A quest")"
check "a title that was not asked for stays" "open|Later. 0" "$(about o/app "002c Later") $(show | grep -c '002c Later \[')"
out="$(run app)"; code=$?
check "without titles: the rest" "0 o/app#30 o/app#34" "$code $(of "002c Later")"
check "a closed milestone is never touched" "closed|Long ago." "$(about o/app "002a Before")"
check "and becomes no iteration" "0" "$(show | grep -c '002a Before \[')"
check "project-status: the current one, the same open issues, and the retro" \
  "o/app#32 o/app#22 o/data#6 o/app#24 o/app#20 o/web#9 o/data#5 o/app#21 o/app#23 o/data#7" "$(status)"

echo "an order that is nothing but numbers"
setup c
have o/app 1 One type:feature; have o/app 2 Two type:feature
milestone o/app 1 "001 A" open $'A goal.\n\n## Order\n\n- #2\n- #1\n\n## Remarks\n\nOne.' 1 2
run app > /dev/null
check "goes with its heading" $'A goal.\n\n## Remarks\n\nOne.' "$(body "001 A")"
check "and is the order" "o/app#2 o/app#1 o/app#4" "$(of "001 A")"

echo "other parents"
setup d
have o/app 1 "An epic" type:feature; have o/app 2 "Of the epic" type:feature open o/app#1
have o/app 3 "000 Other" iteration; have o/app 4 "Moved on" type:feature open o/app#3
have o/app 5 "001 A" iteration; have o/app 6 "There" type:feature open o/app#5
milestone o/app 1 "001 A" open "A goal." 2 4 6
out="$(run --show app)"
check "--show names them" "2" "$(grep -c '^  note: #[24] is a sub-issue of #[13] now' <<<"$out")"
out="$(run app)"; code=$?
check "out of an epic, not out of another iteration" "0 o/app#6 o/app#2 o/app#7/o/app#4" "$code $(of "001 A")/$(of "000 Other")"
check "says both" "1 1" "$(grep -c 'o/app#2 iteration = 001 A, moved from o/app#1' <<<"$out") $(grep -c '^left     #4 in the iteration #3' <<<"$out")"
check "an iteration that is there is used, and keeps its text" "1 " "$(show | grep -c ' 001 A \[') $(body "001 A")"

echo "the retro"
setup e
have o/app 1 One type:feature closed; have o/app 2 "docs: retro of 001 A" type:chore; have o/app 3 Three type:feature
milestone o/app 1 "001 A" open "A goal." 1 2 3
run app > /dev/null
check "one from before is used, and stays last" "o/app#1 o/app#3 o/app#2 retro,type:chore" \
  "$(of "001 A") $(jq -r '.[] | select(.number == 2) | .labels | sort | join(",")' "$GH_STATE/issues.json")"

echo "no open issue"
setup f
have o/app 1 One type:feature closed; have o/app 2 Two type:feature closed
milestone o/app 1 "001 A" open "A goal." 1
milestone o/app 2 "002 B" open "B goal." 2
milestone o/app 3 "003 C" open $'C goal.\n\nIn words.'
milestone o/app 4 "004 D" open ""
out="$(run --show app)"
check "--show asks whether it is over" "2" "$(grep -c '^  note: every issue is closed' <<<"$out")"
out="$(run --over "001 A" app)"; code=$?
check "--over: closed, and no iteration is made" "0 closed|A goal. 0" "$code $(about o/app "001 A") $(show | grep -c ' 001 A \[')"
check "otherwise its retro is due" "o/app#2 o/app#4" "$(of "002 B")"
check "without any issue: still an idea, with its text and no retro" $'iteration,idea C goal.\n\nIn words. ' "$(labels "003 C") $(body "003 C") $(of "003 C")"
check "without a goal: says so" "The goal is still to be written: the milestone had none." "$(body "004 D")"
setup f2
have o/app 1 One type:feature
milestone o/app 1 "001 A" open "A goal." 1
out="$(run --over "001 A" app)"; code=$?
check "--over with an open issue: refused, nothing changed" "1 0 1" "$code $(writes) $(grep -c "^'001 A' is not over: o/app#1" <<<"$out")"

echo "private and public"
setup g "secret"
gh stand-in private o/secret
have o/app 1 One type:feature; have o/secret 2 Two type:feature; have o/secret 3 Three type:feature
milestone o/app 1 "001 A" open "" 1
milestone o/secret 1 "001 A" open "What nobody may read." 2
milestone o/secret 2 "002 Hidden" open "Hidden goal." 3
out="$(run app)"; code=$?
check "only in a private member: left open, and no word of it gets out" "0 open|Hidden goal. 0" \
  "$code $(about o/secret "002 Hidden") $(grep -cE 'Hidden|nobody' "$GH_STATE/issues.json")"
check "the other one goes on, with the private issue in it" "o/app#1 o/secret#2 o/app#3" "$(of "001 A")"
have o/app "" "002 Hidden" iteration
run app > /dev/null
check "once the maintainer made the iteration: its issues go in" "o/secret#3 closed" "$(of "002 Hidden" | sed 's/ .*//') $(about o/secret "002 Hidden" | head -n 1 | cut -d'|' -f1)"
setup h "secret"
gh stand-in private o/secret; gh stand-in private o/app
have o/secret 3 Three type:feature; have o/secret 4 Four type:feature
milestone o/secret 2 "002 B" open $'B goal.\n\n- #4, see #3' 3 4
run app > /dev/null
check "a private home repository: its text is taken, with numbers that lead there" $'B goal.\n\n- o/secret#4, see o/secret#3' "$(body "002 B")"
check "and its order" "o/secret#4 o/secret#3 o/app#18" "$(of "002 B")"

echo "a call fails, and it is run again"
project_of_four() {
  setup "$1" data
  for n in 1 2 3; do have o/app $n "App $n" type:feature; done; have o/data 1 "Data 1" type:feature
  milestone o/app 1 "001 A" open $'A goal.\n\n- #3\n- o/data#1' 1 2 3
  milestone o/data 1 "001 A" open "" 1
}
project_of_four want; run app > /dev/null; WANT="$(show)"
# Each in a project of its own, all at the same time; what they say comes in order.
stopped() {            # stopped <directory> <call>[|<text in its arguments>]
  local stop="$2" on=""
  project_of_four "$1"
  [ "${stop#*|}" = "$stop" ] || on="${stop#*|}"
  out="$(GH_FAIL="${stop%|*}" GH_FAIL_ON="$on" run app)"; code=$?
  check "$stop: stops, and names the call" "1 1" "$code $(grep -cE '^(milestones: )?gh .* failed' <<<"$out")"
  check "$stop: the milestone in the member is not closed before its issues are in" "open" "$(about o/data "001 A" | cut -d'|' -f1)"
  out="$(run app)"; code=$?
  check "$stop: run again, all is as it should be" "0 $WANT" "$code $(show)"
}
i=0
for stop in "api milestones" "api issues" "issue create" "api add sub-issue" "api add sub-issue|=700002" "api order" "api edit milestone" "api edit milestone|o/data" "api sub_issues" "api repository"; do
  i=$((i + 1))
  stopped "x$i" "$stop" > "$WORK/stopped.$(printf '%02d' "$i")" 2>&1 &
done
wait
cat "$WORK"/stopped.*
FAILURES=$((FAILURES + $(cat "$WORK"/stopped.* | grep -c '^  FAIL')))

echo "an iteration that is closed already"
setup k
have o/app 1 One type:feature closed; have o/app 2 "001 A" iteration closed
milestone o/app 1 "001 A" open "A goal." 1
run app > /dev/null
check "its milestone is closed as well" $'closed|A goal.\n\nNow the iteration https://github.com/o/app/issues/2' "$(about o/app "001 A")"
setup k2
have o/app 1 One type:feature; have o/app 2 "001 A" iteration closed
milestone o/app 1 "001 A" open "A goal." 1
out="$(run app)"; code=$?
check "with an open issue: refused, nothing changed" "1 0" "$code $(writes)"

echo "wrong arguments, wrong place"
setup l data
milestone o/app 1 "001 A" open "A goal."
out="$(run app "001 B")"; code=$?
check "an unknown title: fails, and lists the open ones" "1 1" "$code $(grep -cx '    001 A' <<<"$out")"
milestone o/app 2 "001 Over" open "Long ago."
run --over "001 Over" app > /dev/null; : > "$GH_STATE/calls"
out="$(run --over "001 Over" app)"; code=$?
check "one that is closed already, in a script that runs again: says so, and succeeds" "0 1 0" "$code $(grep -c "^exists .*'001 Over'.* closed already" <<<"$out") $(writes)"
milestone o/app 3 "002 C" open "C goal."
out="$(run app "001 Over" "002 C")"; code=$?
check "beside one that is open: goes on with that, and makes no iteration of the closed one" "0 closed 0" \
  "$code $(about o/app "002 C" | sed 's/|.*//;q') $(show | grep -c '^o/app#.*001 Over')"
out="$(run data)"; check "a member: refused" "1 1" "$? $(grep -c 'is a member' <<<"$out")"
out="$(run nowhere)"; check "no repository: refused" "1" "$?"
out="$(run)"; check "no argument: refused" "1" "$?"
cp "$SRC/milestones-to-iterations.sh" "$PROJECT/"
out="$(cd "$PROJECT" && bash milestones-to-iterations.sh app 2>&1)"; code=$?
check "copied beside the repository: uses its helpers" "0 1" "$code $(show | grep -c ' 001 A \[iteration, idea\]')"
rm "$PROJECT/app/scripts/process/gh-issues.sh"
out="$(cd "$PROJECT" && bash milestones-to-iterations.sh app 2>&1)"; code=$?
check "with an older release there: says to install first" "1 1" "$code $(grep -c 'Install it on the upgrade' <<<"$out")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
