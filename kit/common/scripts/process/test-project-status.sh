#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise project-status.sh with a stand-in for gh that refuses everything but
# `gh api`. Asks GitHub nothing.
#
#   bash scripts/process/test-project-status.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export FIXTURES="$WORK/github" CALLS="$WORK/calls"
mkdir -p "$WORK/bin"

# The stand-in: the answer to a path is the file of that name under $FIXTURES,
# <path>.2 its second page; ?milestone=3 is <path>/of-3, ?labels=process is
# <path>/process and ?state=open is <path>/open. A list without a file is empty;
# anything else without one does not exist. A call whose path contains $GH_FAIL
# fails.
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
echo "$*" >> "$CALLS"
[ "$1" = "api" ] || { echo "GraphQL is refused here: gh $*" >&2; exit 1; }
shift
all=""; if [ "$1" = "--paginate" ]; then all=1; shift; fi
[ "$#" -eq 1 ] || { echo "unexpected gh api arguments: $*" >&2; exit 2; }
if [ -n "${GH_FAIL:-}" ] && [[ "$1" == *"$GH_FAIL"* ]]; then echo "gh: Server Error (HTTP 502)" >&2; exit 1; fi
if [ -n "${GH_DETACHED:-}" ] && [[ "$1" == repos/$GH_DETACHED/* ]]; then
  echo "gh: ${GH_WORDS:-GitHub access to this repository is not enabled for this session.} (HTTP 403)" >&2; exit 1; fi
file="$FIXTURES/${1%%\?*}"
case "$1" in
  *milestone=*) file="$file/of-$(sed 's/.*milestone=\([0-9]*\).*/\1/' <<<"$1")" ;;
  *labels=process*) file="$file/process" ;;
  */issues\?state=open*) file="$file/open" ;;
esac
if [ -f "$file.json" ]; then
  cat "$file.json"
  if [ -n "$all" ] && [ -f "$file.2.json" ]; then cat "$file.2.json"; fi
  exit 0
fi
case "$file" in */milestones|*/branches|*/pulls|*/of-*|*/process|*/open) echo "[]"; exit 0 ;; esac
echo "gh: Not Found (HTTP 404)" >&2; exit 1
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
put() { mkdir -p "$(dirname "$FIXTURES/$1")"; cat > "$FIXTURES/$1.json"; }
drop() { rm "$FIXTURES/$1.json"; }
part() {               # part <heading>: the lines under it, without empty ones
  awk -v h="$1" '$0 == h { on = 1; next } /^##+ / { on = 0 } on && $0 != ""' <<<"$out"
}
run() { out="$(cd "$REPO" && bash scripts/process/project-status.sh "$@" 2> "$WORK/stderr")"; code=$?; }

# --- a project of two repositories: o/home is public, o/app has the work

make() {               # make <directory> <owner/repo>
  git init -q -b main "$WORK/project/$1"
  git -C "$WORK/project/$1" remote add origin "https://github.com/$2.git"
  mkdir -p "$WORK/project/$1/scripts/process"
  cp "$HERE/project-status.sh" "$HERE/gh-issues.sh" "$HERE/issue-state.sh" "$WORK/project/$1/scripts/process/"
  printf 'home_repo=o/home\nmember_repos=o/app\n' > "$WORK/project/$1/.ai-dev-process.conf"
  git -C "$WORK/project/$1" add -A; git -C "$WORK/project/$1" commit -q -m init
}
make home o/home
make app o/app
REPO="$WORK/project/home"

issue() {              # issue <number> <title> <labels> <needs> [milestone title] [more]
  jq -n --argjson n "$1" --arg t "$2" --arg l "$3" --arg needs "$4" --arg m "${5-003 Export}" --arg more "${6:-Docs: none}" '{number: $n, title: $t,
    state: "open", created_at: "2026-03-0\($n % 9 + 1)T10:00:00Z", labels: ($l | split(" ") | map({name: .})),
    body: "\($more)\nNeeds: \($needs)", milestone: (if $m == "" then null else {title: $m, state: "open"} end)}'
}
list() { jq -s . | put "$1"; }
cat <<'JSON' | put repos/o/home/milestones
[{"number": 1, "title": "002 Import", "state": "closed", "closed_issues": 4, "created_at": "2026-01-01T10:00:00Z", "description": "Old."},
 {"number": 2, "title": "003 Export", "state": "open", "open_issues": 1, "closed_issues": 1, "created_at": "2026-03-01T10:00:00Z", "description": "The report can be taken along.\r\n\r\n## Order\r\n\r\n1. o/app#13\r\n1. o/app#12"}]
JSON
cat <<'JSON' | put repos/o/app/milestones
[{"number": 7, "title": "010 Later", "state": "open", "open_issues": 1, "closed_issues": 0, "created_at": "2026-02-01T10:00:00Z", "description": "Something later.\nMore."},
 {"number": 5, "title": "003 Export", "state": "open", "open_issues": 6, "closed_issues": 2, "created_at": "2026-03-02T10:00:00Z", "description": "Another text."}]
JSON
issue 4 "Decide the format" "type:spike" none | list repos/o/home/issues/open
{ issue 10 "Export as CSV" type:feature none
  issue 11 "Export as PDF" type:feature none
  issue 12 "Export all" type:feature "#10, #9"
  issue 13 "Choose columns" type:feature "#9"
  issue 14 "Send by mail" type:feature none "003 Export" "No documents."
  issue 15 "Print" "idea" none; } | list repos/o/app/issues/open
{ issue 16 "Dark mode" "idea" none ""
  issue 17 "Blocks too long" "idea process" none ""
  issue 18 "Sort the list" "type:feature" none ""
  issue 20 "Later on" "type:feature" none "010 Later"
  issue 30 "feat: CSV" "" none "" | jq '.pull_request = {}'; } | list repos/o/app/issues/open.2
echo '[{"number": 3, "title": "Read the old format", "state": "closed", "labels": []}]' | put repos/o/home/issues/of-2
echo '[{"number": 9, "title": "Totals", "state": "closed", "state_reason": "completed", "labels": []},
  {"number": 8, "title": "Totals twice", "state": "closed", "state_reason": "not_planned", "labels": []},
  {"number": 29, "title": "feat: totals", "state": "closed", "labels": [], "pull_request": {}}]' | put repos/o/app/issues/of-5
jq -n '{state: "closed"}' | put repos/o/app/issues/9
jq -n '{state: "open"}' | put repos/o/app/issues/10
{ issue 17 "Blocks too long" "idea process" none ""
  issue 2 "from before, edited since" "process" none "" | jq '.created_at = "2026-02-01T10:00:00Z"'; } | list repos/o/app/issues/process
AGO="$(jq -rn 'now - 3 * 86400 - 60 | todateiso8601')"
jq -n --arg d "$AGO" '[{number: 30, title: "feat: CSV", state: "open", created_at: $d, merged_at: null, body: "Closes #10", head: {ref: "feat/10-csv"}},
  {number: 29, title: "feat: totals", state: "closed", created_at: $d, merged_at: $d, body: "Closes #9", head: {ref: "feat/9-totals"}},
  {number: 28, title: "feat: no", state: "closed", created_at: $d, merged_at: null, body: "", head: {ref: "feat/7-no"}}]' | put repos/o/app/pulls
echo '[{"name": "main"}, {"name": "feat/10-csv"}, {"name": "feat/11-pdf"}, {"name": "feat/9-totals"}]' | put repos/o/app/branches
echo '[{"name": "feat/7-no"}]' | put repos/o/app/branches.2
git -C "$WORK/project/app" branch feat/9-totals
git -C "$WORK/project/app" branch chore/notes

echo "two repositories"
run
check "succeeds" "0" "$code"
check "calls nothing but gh api" "0" "$(grep -vc '^api ' "$CALLS")"
check "names the current iteration" "1" "$(grep -cx '## Current iteration: 003 Export' <<<"$out")"
check "shows the home repository's description whole, with its order" "1 1" "$(grep -cx '> The report can be taken along.' <<<"$out") $(grep -cx '> 1. o/app#13' <<<"$out")"
check "counts issues, not pull requests" "1" "$(grep -cx '3 issues closed, 7 open.' <<<"$out")"
check "in review" "- o/app#10 Export as CSV — pull request o/app#30" "$(part '### In review')"
check "started" "- o/app#11 Export as PDF — branch feat/11-pdf exists on the remote" "$(part '### Started, no pull request')"
check "can start, in both repositories" "- o/home#4 Decide the format
- o/app#13 Choose columns" "$(part '### Can start')"
check "waits" "- o/app#12 Export all — needs #10, which is open" "$(part '### Waits for another')"
check "not ready, with what is missing" "- o/app#14 Send by mail — it has no \`Docs:\` line that says which ones it changes, or \`none\`
- o/app#15 Print — it is still an \`idea\`; it has to be refined first" "$(part '### Not ready')"
check "closed, and how" "- o/home#3 Read the old format
- o/app#8 Totals twice (not planned)
- o/app#9 Totals" "$(part '### Closed')"
check "a later milestone, and no roadmap" "- Milestone 010 Later: Something later. (1 open)
o/home has no docs/roadmap.md." "$(part '## After it')"
check "the open pull request and its age" "- o/app#30 feat: CSV, open since 3 days" "$(part '### Open pull requests')"
check "branches without one" "- o/app chore/notes: no pull request, local
- o/app feat/11-pdf: no pull request, on the remote
- o/app feat/7-no: its pull request #28 was closed without merge, on the remote" "$(part '### Branches without an open pull request')"
check "merged branches" "- o/app feat/9-totals: merged as #29, still there local and on the remote" "$(part '### Merged branches not cleaned up')"
check "the ideas, the newest first" "- o/app#17 Blocks too long
- o/app#16 Dark mode
- o/app#15 Print" "$(part '### Ideas: 3')"
check "what was noted about the process since the start" "- o/app#17 Blocks too long: open" "$(part '### About the process, since the iteration started')"
check "refined, in no milestone" "- o/app#18 Sort the list" "$(part '### Refined, in no milestone')"
check "signals" "- 3 of 10 issues are closed. Is the goal met already? Then the iteration ends, and the rest moves on.
- 2 issues of '003 Export' not ready yet.
- 1 merged branch is not cleaned up." "$(part '## Signals')"
REPO="$WORK/project/app"; both="$out"; run
check "the same from the member repository" "$both" "$out"

echo "steps of the maintainer"
cp -R "$FIXTURES/repos/o/app" "$WORK/app.before"
{ issue 10 "Try it with users" "type:chore maintainer" none
  issue 12 "Set the ruleset" "type:chore maintainer" "#10"
  issue 13 "Choose columns" type:feature none
  issue 14 "Edit the issues" "type:chore maintainer" none "003 Export" "No documents."; } | list repos/o/app/issues/open
echo '[]' | put repos/o/app/pulls; echo '[]' | put repos/o/app/branches
run
check "marked among those that can start" "- o/app#10 Try it with users (maintainer's step)
- o/app#13 Choose columns" "$(part '### Can start' | grep app)"
check "among those that wait" "- o/app#12 Set the ruleset (maintainer's step) — needs #10, which is open" "$(part '### Waits for another')"
check "and among those not ready" "1" "$(part '### Not ready' | grep -c "^- o/app#14 Edit the issues (maintainer's step) — it has no")"
rm -r "$FIXTURES/repos/o/app"; mv "$WORK/app.before" "$FIXTURES/repos/o/app"

echo "with a roadmap"
roadmap() { jq -n --arg c "$(base64)" '{content: $c}' | put repos/o/home/contents/docs/roadmap.md; }
roadmap <<'MD'
# Roadmap

<!--
## Iteration 001 — In a comment
-->

## Iteration 003 — Export

**Goal:** The report can be taken along.

---

**MVP reached here:** the report replaces
the old one

---

## Iteration 004 — Sharing — with others

**Goal:** Two people can work
on one report.

**Why now:** They ask.

## Iteration 005 - Archive

## Iteration 006 — <short goal>

**Goal:** <one sentence>

# Done

## Iteration 002 — Never reached
MD
run
check "the sections without a milestone, with their goal, and the MVP" "- Milestone 010 Later: Something later. (1 open)
- MVP reached here: the report replaces the old one
- Roadmap, no milestone yet: 004 Sharing — with others: Two people can work on one report.
- Roadmap, no milestone yet: 005 Archive" "$(part '## After it')"

echo "a repository that is not checked out"
mv "$WORK/project/app" "$WORK/elsewhere"; REPO="$WORK/project/home"
run
check "succeeds, and says what is not known" "0 1" "$code $(grep -cx 'Not checked out in the project folder, so local branches are not known: o/app.' <<<"$out")"
check "still sees the remote" "- o/app feat/9-totals: merged as #29, still there on the remote" "$(part '### Merged branches not cleaned up' | head -n 1)"
mv "$WORK/elsewhere" "$WORK/project/app"

echo "a failing gh"
bad=0
for step in o/home/milestones o/app/branches o/app/pulls issues?state=open milestone=5 labels=process o/app/issues/9 docs/roadmap.md; do
  export GH_FAIL="$step"; run; unset GH_FAIL
  if [ "$code" -eq 2 ] && [ -z "$out" ] && grep -q "^unknown  gh api .*$step.* failed: gh: Server Error" "$WORK/stderr"; then bad=$((bad + 1))
  else echo "        $step: exit $code, $(cat "$WORK/stderr")"; fi
done
check "every call: stops, names it and prints no half status" "8" "$bad"

echo "repositories that are not attached to the session, as in a chat"
ATTACH="is not attached to this session, so GitHub refuses to read it. Attach every repository of the project: o/home o/app. A public one needs push access for that: with read access nothing is attached."
export GH_DETACHED=o/app; run; unset GH_DETACHED
check "one: named once, with what to do" "2 - unknown  o/app $ATTACH" "$code -$out $(grep '^unknown' "$WORK/stderr")"
export GH_DETACHED="*"; run; unset GH_DETACHED
check "both: each named once" "2 unknown  o/app $ATTACH
unknown  o/home $ATTACH" "$code $(grep '^unknown' "$WORK/stderr" | sort)"
export GH_DETACHED=o/app GH_WORDS="Resource not accessible"; run; unset GH_DETACHED GH_WORDS
check "another refusal keeps its own words" "2 0 yes" "$code $(grep -c attached "$WORK/stderr") $(grep -q 'failed: gh: Resource not accessible (HTTP 403)' "$WORK/stderr" && echo yes)"

run --all; check "an argument: refused" "2" "$code"

echo "an iteration at its end, or not begun"
echo '[]' | put repos/o/home/issues/open; echo '[]' | put repos/o/app/issues/open; drop repos/o/app/issues/open.2
echo '[]' | put repos/o/app/branches; drop repos/o/app/branches.2; git -C "$WORK/project/app" branch -q -D feat/9-totals
run
check "nothing open: the retro is due" "- '003 Export' has no open issue left: its retro is due." "$(part '## Signals')"
echo '[]' | put repos/o/home/issues/of-2; echo '[]' | put repos/o/app/issues/of-5
run
check "no issue at all: not planned to the end" "- '003 Export' has no issue yet: it is not planned to the end." "$(part '## Signals')"
drop repos/o/home/milestones; drop repos/o/app/milestones
run
check "no milestone" "0 - No milestone is open: the next iteration is not planned." "$code $(part '## Signals')"

echo "a project of one repository"
rm "$REPO/.ai-dev-process.conf"
echo '[{"number": 1, "title": "0.9.0", "state": "open", "open_issues": 1, "closed_issues": 0, "created_at": "2026-03-01T10:00:00Z", "description": ""}]' | put repos/o/home/milestones
issue 4 "Decide the format" "type:spike" none "0.9.0" | list repos/o/home/issues/open
run
check "names issues by their number alone" "0 - #4 Decide the format" "$code $(part '### Can start')"
check "a milestone without a goal says so" "1" "$(grep -cx '> No goal given.' <<<"$out")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
