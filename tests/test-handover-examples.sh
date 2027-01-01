#!/usr/bin/env bash
# Run the scripts that plan-iteration, plan-issue, refine-backlog, close-iteration and
# handover give as examples, as they stand in the skills, with repositories in a
# temporary project folder and the stand-in of the kit (stand-in-gh.sh). An example is
# copied as it is, so it is tested like a script. Also: what plan-issue appends of the
# idea's own text does not mislead the check whether an issue is ready. Writes nothing
# to GitHub.
#
#   bash tests/test-handover-examples.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkdir -p "$WORK/bin"
cp "$SRC/kit/common/scripts/process/stand-in-gh.sh" "$WORK/bin/gh"; chmod +x "$WORK/bin/gh"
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

# example <skill> <n>: its n-th block that ends a handover, with the names filled in.
# A block that is only a part of a script gets the lines every script starts with.
example() {
  awk '{ line = $0; sub(/^ +/, "", line) }
       line == "```bash" { block = ""; on = 1; match($0, /^ */); cut = RLENGTH; next }
       line == "```" { if (on && block ~ /handover_done \.\./) { n++; if (n == want) printf "%s", block } on = 0; next }
       on { block = block substr($0, cut + 1) "\n" }' want="$2" "$SRC/plugins/ai-dev-process/skills/$1/SKILL.md" \
    | sed -e 's|<home repository>|app|; s|cd "$(dirname "$0")/<repository>"|cd "$(dirname "$0")/app"|' \
          -e 's|<owner>/<home>|o/app|g; s|<owner>/<member>|o/data|g' > "$WORK/block"
  if ! head -n 1 "$WORK/block" | grep -q '^#!'; then
    sed -n '1,/^issues_connect$/p' "$WORK/start" | cat - "$WORK/block"
  else
    cat "$WORK/block"
  fi
}

# setup <skill> <n>: the project o/app with its member o/data, one iteration under way,
# the script as example.sh, and every file it reads
setup() {
  PROJECT="$WORK/$1-$2-$((RANDOM))/My Project"
  export GH_STATE="$PROJECT/../github"
  mkdir -p "$PROJECT/app/scripts/process" "$GH_STATE"
  git init -q --bare -b main "$GH_STATE/app.git"
  git init -q -b main "$PROJECT/app"
  git -C "$PROJECT/app" remote add origin https://github.com/o/app.git
  git -C "$PROJECT/app" remote set-url --push origin "$GH_STATE/app.git"
  cp "$SRC/kit/common/scripts/process/gh-issues.sh" "$PROJECT/app/scripts/process/"
  printf 'home_repo=o/app\nmember_repos=o/data\n' > "$PROJECT/app/.ai-dev-process.conf"
  git -C "$PROJECT/app" add -A; git -C "$PROJECT/app" commit -q -m init
  example "$1" "$2" > "$PROJECT/example.sh"
  for file in $(sed 's/#.*//' "$PROJECT/example.sh" | grep -oE '\.\./[a-z0-9-]+\.md' | sort -u); do
    echo "Text of ${file#../}." > "$PROJECT/${file#../}"
  done
}
have() { gh stand-in add "$@"; }
files() { find "$PROJECT" -maxdepth 1 -type f | wc -l | tr -d ' '; }
run() { ( cd / && bash "$PROJECT/example.sh" ) 2>&1; }
show() { gh stand-in show; }
of() { show | awk -v t="$1" '/^[^ ]/ { on = index($0, " " t " [") } on && /^  /' | sed 's/^  //; s/ .*//' | tr '\n' ' ' | sed 's/ $//'; }   # of <iteration>: its issues in order
text() { jq -r --arg i "$1" '.[] | select("\(.repo)#\(.number)" == $i) | .body' "$GH_STATE/issues.json"; }
line() { show | sed 's/^ *//' | grep -F -- "$1 "; }        # line <owner/repo#n>

# twice <description>: runs the script, and again with its files put back
twice() {
  cp -R "$PROJECT" "$WORK/copy"
  bash -n "$PROJECT/example.sh"; check "parses" "0" "$?"
  check "has no placeholder left" "" "$(grep -oE '<[a-z][^<>]*>' "$PROJECT/example.sh" | head -n 1)"
  out="$(run)"; code=$?
  check "succeeds" "0" "$code"
  [ "$code" -eq 0 ] || echo "$out"
  check "removes the script and its files" "0" "$(files)"
  show > "$WORK/first"
  cp "$WORK/copy"/*.md "$WORK/copy/example.sh" "$PROJECT/" 2>/dev/null
  run > /dev/null
  check "run again: the issues are the same" "" "$(show | diff "$WORK/first" -)"
  rm -rf "$WORK/copy"
}
# fails <step>: the script stops there, and leaves everything in place
fails() {
  before="$(files)"
  out="$(GH_FAIL="$1" run)"; code=$?
  check "$1 fails: stops, and leaves the script and its files" "1 $before" "$code $(files)"
}
export_003() {         # the iteration most examples are about, with two issues and its retro
  have o/app 12 "003 Export" iteration
  have o/app 41 "Sort the list" type:feature open o/app#12
  have o/app 30 "Totals" type:feature open o/app#12
  have o/app 43 "003 Export: retro" type:chore,retro open o/app#12
}
example plan-iteration 1 > "$WORK/start"

echo "plan-iteration: an iteration with its issues"
setup plan-iteration 1
have o/app 41 "Sort the list" type:feature
have o/app 44 "A last one" idea
fails "api order"
twice
check "the iteration, in the order of the work" "o/app#41 o/app#47 o/app#46" "$(of "003 Export")"
check "the retro is the last" "o/app#46 003 Export: retro [type:chore, retro]" "$(line o/app#46)"
check "its text is the goal" "Users can take the report into a spreadsheet." "$(text o/app#45)"

echo "plan-iteration: work that spans repositories"
setup plan-iteration 2
export_003
twice
check "both before the retro" "o/app#41 o/app#30 o/app#44 o/data#17 o/app#43" "$(of "003 Export")"
check "and linked to each other" "- o/data#17 - o/app#44" "$(text o/app#44 | tail -n 1) $(text o/data#17 | tail -n 1)"

echo "plan-issue"
setup plan-issue 1
export_003
have o/app 44 "export??" idea
fails "issue create"
twice
check "the idea gets its title, text and type" "o/app#44 Export the report as CSV [type:feature]/Text of issue-44-body.md." \
  "$(line o/app#44)/$(text o/app#44)"
check "the second part is created with its type" "o/app#45 Choose the columns of the export [type:feature]" "$(line o/app#45)"
check "the step that changes no file gets both labels" "o/app#46 Try the export with two users [type:chore, maintainer]" "$(line o/app#46)"
check "the idea stands where the script says, the others at the end" \
  "o/app#44 o/app#41 o/app#30 o/app#45 o/app#46 o/app#43" "$(of "003 Export")"
setup plan-issue 1
have o/app 12 "003 Export" iteration closed
have o/app 44 "export??" idea
show > "$WORK/first"
out="$(run)"; code=$?
check "a closed iteration: fails, before anything was changed" "1 " "$code $(show | diff "$WORK/first" -)"

echo "refine-backlog"
setup refine-backlog 1
export_003
have o/app 40 "Old" idea; have o/app 42 "Totals row" idea; have o/app 44 "export??" idea; have o/app 45 "Process" idea,process
sed -i.bak 's/issue close 41 /issue close 40 /; s/transfer 43 /transfer 45 /' "$PROJECT/example.sh"; rm "$PROJECT/example.sh.bak"
fails "issue edit"
twice
check "closes what is not wanted" "2" "$(show | grep -c ' \[idea\] closed$')"
check "puts the refined one in its place" "o/app#41 o/app#30 o/app#44 o/app#43" "$(of "003 Export")"

echo "close-iteration"
setup close-iteration 1
have o/app 45 "003 Export: retro" type:chore,retro
have o/app 12 "003 Export" iteration
have o/app 44 "Export" type:feature closed o/app#12
have o/app 47 "Print" type:feature open o/app#12
have o/app 48 "Fax" type:feature open o/app#12
have o/data 15 "Archive" type:feature open o/app#12
gh api -X POST repos/o/app/issues/12/sub_issues -F sub_issue_id=700001 > /dev/null
have o/app 60 "004 Session journal" iteration
have o/app 61 "Journal" type:feature open o/app#60
have o/app 62 "004 Session journal: retro" type:chore,retro open o/app#60
git -C "$PROJECT/app" switch -q -c docs/45-retro-003
fails "api remove sub-issue"
fails "issue create"
twice
check "nothing but the retro is open in it" "o/app#45" "$(show | sed -n '/ 003 Export \[/,/^[^ ]/p' | grep '^  ' | grep -v ' closed$' | sed 's/^  //; s/ .*//')"
check "what moved on stands first there, the follow-up before the retro" "o/app#47 o/app#61 o/app#63 o/app#62" "$(of "004 Session journal")"
check "what goes into none is open" "o/data#15 Archive [type:feature]" "$(show | grep '^o/data#15 ')"
check "the changed goal is written" "Text of issue-60-body.md." "$(text o/app#60)"
check "the branch is pushed, with a pull request" "1 docs/45-retro-003" \
  "$(git -C "$GH_STATE/app.git" branch --list docs/45-retro-003 | wc -l | tr -d ' ') $(head -n 1 "$GH_STATE/pulls" | cut -d'|' -f1)"

echo "handover: a new issue"
setup handover 1
export_003
fails "api add sub-issue"
twice
check "at the end, before the retro" "o/app#41 o/app#30 o/app#44 o/app#43" "$(of "003 Export")"
check "gives its number" "1" "$(grep -cx 'issue: #44' <<<"$out")"

echo "the idea's own text at the end"
sed -n '/^line_of() {/,/^}/p' "$SRC/kit/common/scripts/process/issue-state.sh" > "$WORK/line_of.sh"
source "$WORK/line_of.sh"
{ printf 'Text.\n\nDocs: runtime.md\n'
  printf '\n<details><summary>Original idea</summary>\n\n'
  printf 'Needs: #9.\n\nDocs: old.md\n' | sed 's/^/> /'
  printf '\n</details>\n'; } | jq -Rs '{body: .}' > "$WORK/issue.json"
check "its Docs: line is not the one that counts" "runtime.md" "$(line_of Docs "$WORK/issue.json")"
check "its Needs: line does not stand in for a missing one" "" "$(line_of Needs "$WORK/issue.json")"

echo "the feature form"
sed -n 's/^      value: "\(Visual: .*\)"$/\1/p' "$SRC/kit/common/.github/ISSUE_TEMPLATE/feature.yml" \
  | jq -Rs '{body: ("### Visual reference\n\n" + .)}' > "$WORK/form.json"
check "is filled in with no visual reference" "none" "$(line_of Visual "$WORK/form.json")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
