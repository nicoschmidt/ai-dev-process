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
# <path>.2 its second page; ?labels=iteration is <path>/iterations, ?labels=process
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
  *labels=iteration*) file="$file/iterations" ;;
  *labels=process*) file="$file/process" ;;
  */issues\?state=open*) file="$file/open" ;;
esac
if [ -f "$file.json" ]; then
  cat "$file.json"
  if [ -n "$all" ] && [ -f "$file.2.json" ]; then cat "$file.2.json"; fi
  exit 0
fi
case "$file" in */iterations|*/sub_issues|*/branches|*/pulls|*/process|*/open) echo "[]"; exit 0 ;; esac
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

issue() {              # issue <number> <title> <labels> <needs> [more]
  jq -n --argjson n "$1" --arg t "$2" --arg l "$3" --arg needs "$4" --arg more "${5:-Docs: none}" '{number: $n, title: $t,
    state: "open", created_at: "2026-03-0\($n % 9 + 1)T10:00:00Z", labels: ($l | split(" ") | map({name: .})),
    body: "\($more)\nNeeds: \($needs)"}'
}
closed() { jq -n --argjson n "$1" --arg t "$2" --arg r "${3:-completed}" '{number: $n, title: $t, state: "closed", state_reason: $r, labels: []}'; }
iteration() {          # iteration <number> <title> <state> <labels> <created> <body>
  jq -n --argjson n "$1" --arg t "$2" --arg s "$3" --arg l "$4" --arg c "$5" --arg b "$6" \
    '{number: $n, title: $t, state: $s, created_at: $c, body: $b, labels: ($l | split(" ") | map({name: .}))}'
}
in_repo() { jq -c --arg r "$1" '. + {repository_url: "https://api.github.com/repos/\($r)"}'; }
work() { jq -s . | put "repos/o/home/issues/$1/sub_issues"; }      # work <iteration>: its issues, in this order
iterations() {         # the list of them, each with the counts of the issues it has
  local i n
  while IFS= read -r i; do
    n="$(jq .number <<<"$i")"
    jq --argjson c "$(jq '{total: length, completed: map(select(.state == "closed")) | length}' "$FIXTURES/repos/o/home/issues/$n/sub_issues.json" 2>/dev/null || echo '{"total": 0, "completed": 0}')" \
      '.sub_issues_summary = $c' <<<"$i"
  done < <(jq -c .) | jq -s . | put repos/o/home/issues/iterations
}
list() { jq -s . | put "$1"; }
RETRO="type:chore retro"
i1() { iteration 61 "002 Import" closed iteration 2026-01-01T10:00:00Z "Old."; }
i2() { iteration 62 "003 Export" open iteration 2026-03-01T10:00:00Z $'<!-- a hint -->\r\n## Goal\r\n\r\nThe report can be\r\ntaken along, e.g. by mail.\r\n\r\nA remark.'; }
i3() { iteration 63 "010 Later" open iteration 2026-02-01T10:00:00Z $'Something later.\n\nMore.'; }
i4() { iteration 64 "001 Maybe" open "iteration idea" 2026-02-01T10:00:00Z ""; }
{ issue 4 "Decide the format" "type:spike" none; issue 5 "Export: retro" "$RETRO" none; i2; i3; i4; } | list repos/o/home/issues/open
{ issue 10 "Export as CSV" type:feature none
  issue 11 "Export as PDF" type:feature none
  issue 12 "Export all" type:feature "#10, #9"
  issue 13 "Choose columns" type:feature "#9"
  issue 14 "Send by mail" type:feature none "No documents."
  issue 15 "Print" "idea" none; } | list repos/o/app/issues/open
{ issue 16 "Dark mode" "idea" none
  issue 17 "Blocks too long" "idea process" none
  issue 18 "Sort the list" "type:feature" none
  issue 20 "Later on" "type:feature" none
  issue 30 "feat: CSV" "" none | jq '.pull_request = {}'; } | list repos/o/app/issues/open.2
# The order of the work, against the numbers and across the repositories
the_work() {
  closed 9 "Totals" | in_repo o/app
  issue 15 "Print" "idea" none | in_repo o/app
  issue 14 "Send by mail" type:feature none "No documents." | in_repo o/app
  issue 13 "Choose columns" type:feature "#9" | in_repo O/App          # as GitHub spells it
  issue 4 "Decide the format" "type:spike" none | in_repo o/home
  closed 3 "Read the old format" | in_repo o/home
  issue 12 "Export all" type:feature "#10, #9" | in_repo o/app
  issue 11 "Export as PDF" type:feature none | in_repo o/app
  issue 10 "Export as CSV" type:feature none | in_repo o/app
  closed 8 "Totals twice" not_planned | in_repo o/app
}
{ the_work; issue 5 "Export: retro" "$RETRO" none | in_repo o/home; } | work 62
{ issue 20 "Later on" "type:feature" none; closed 19 "Done early"; } | in_repo o/app | work 63
{ i3; i2; i1; i4; } | iterations
jq -n '{state: "closed"}' | put repos/o/app/issues/9
jq -n '{state: "open"}' | put repos/o/app/issues/10
{ issue 17 "Blocks too long" "idea process" none
  issue 2 "from before, edited since" "process" none | jq '.created_at = "2026-02-01T10:00:00Z"'; } | list repos/o/app/issues/process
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
check "shows its goal, the first paragraph, without comments and headings, and the counts" "> The report can be
> taken along, e.g. by mail.
3 issues closed, 8 open." "$(part '## Current iteration: 003 Export')"
check "in review" "- o/app#10 Export as CSV — pull request o/app#30" "$(part '### In review')"
check "started" "- o/app#11 Export as PDF — branch feat/11-pdf exists on the remote" "$(part '### Started, no pull request')"
check "can start, in both repositories, in the order of the work" "- o/app#13 Choose columns
- o/home#4 Decide the format" "$(part '### Can start')"
check "waits, and the retro for all others" "- o/app#12 Export all — needs #10, which is open
- o/home#5 Export: retro (retro) — needs every other issue to be closed" "$(part '### Waits for another')"
check "not ready, with what is missing" "- o/app#15 Print — it is still an \`idea\`; it has to be refined first
- o/app#14 Send by mail — it has no \`Docs:\` line that says which ones it changes, or \`none\`" "$(part '### Not ready')"
check "closed, and how" "- o/app#9 Totals
- o/home#3 Read the old format
- o/app#8 Totals twice (not planned)" "$(part '### Closed')"
check "later iterations, one of them an idea, and no roadmap" "- Iteration 001 Maybe, still an idea: No goal given. (0 open)
- Iteration 010 Later: Something later. (1 open)
o/home has no docs/roadmap.md." "$(part '## After it')"
check "the open pull request and its age" "- o/app#30 feat: CSV, open since 3 days" "$(part '### Open pull requests')"
check "branches without one" "- o/app chore/notes: no pull request, local
- o/app feat/11-pdf: no pull request, on the remote
- o/app feat/7-no: its pull request #28 was closed without merge, on the remote" "$(part '### Branches without an open pull request')"
check "merged branches" "- o/app feat/9-totals: merged as #29, still there local and on the remote" "$(part '### Merged branches not cleaned up')"
check "the ideas, the newest first, without iterations" "- o/app#17 Blocks too long
- o/app#16 Dark mode
- o/app#15 Print" "$(part '### Ideas: 3')"
check "what was noted about the process since the start" "- o/app#17 Blocks too long: open" "$(part '### About the process, since the iteration started')"
check "refined, in no iteration" "- o/app#18 Sort the list" "$(part '### Refined, in no iteration')"
check "signals" "- 3 of 11 issues are closed. Is the goal met already? Then the iteration ends, and the rest moves on.
- 2 issues of '003 Export' not ready yet.
- 1 merged branch is not cleaned up." "$(part '## Signals')"
REPO="$WORK/project/app"; both="$out"; run
check "the same from the member repository" "$both" "$out"

echo "steps of the maintainer"
cp -R "$FIXTURES/repos/o" "$WORK/before"
{ issue 10 "Try it with users" "type:chore maintainer" none
  issue 12 "Set the ruleset" "type:chore maintainer" "#10"
  issue 13 "Choose columns" type:feature none
  issue 14 "Edit the issues" "type:chore maintainer" none "No documents."; } | in_repo o/app | work 62
{ i2; i3; } | iterations
echo '[]' | put repos/o/app/pulls; echo '[]' | put repos/o/app/branches
run
check "marked among those that can start" "- o/app#10 Try it with users (maintainer's step)
- o/app#13 Choose columns" "$(part '### Can start' | grep app)"
check "among those that wait" "- o/app#12 Set the ruleset (maintainer's step) — needs #10, which is open" "$(part '### Waits for another')"
check "and among those not ready" "1" "$(part '### Not ready' | grep -c "^- o/app#14 Edit the issues (maintainer's step) — it has no")"
check "an iteration without a retro says so" "1" "$(part '## Signals' | grep -cxF -- "- '003 Export' has no retro among its issues.")"
rm -r "$FIXTURES/repos/o"; mv "$WORK/before" "$FIXTURES/repos/o"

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
check "the sections without an iteration, with their goal, and the MVP" "- Iteration 001 Maybe, still an idea: No goal given. (0 open)
- Iteration 010 Later: Something later. (1 open)
- MVP reached here: the report replaces the old one
- Roadmap, no iteration yet: 004 Sharing — with others: Two people can work on one report.
- Roadmap, no iteration yet: 005 Archive" "$(part '## After it')"

echo "a repository that is not checked out"
mv "$WORK/project/app" "$WORK/elsewhere"; REPO="$WORK/project/home"
run
check "succeeds, and says what is not known" "0 1" "$code $(grep -cx 'Not checked out in the project folder, so local branches are not known: o/app.' <<<"$out")"
check "still sees the remote" "- o/app feat/9-totals: merged as #29, still there on the remote" "$(part '### Merged branches not cleaned up' | head -n 1)"
mv "$WORK/elsewhere" "$WORK/project/app"

echo "a failing gh"
bad=0
for step in labels=iteration o/app/branches o/app/pulls issues?state=open 62/sub_issues 63/sub_issues labels=process o/app/issues/9 docs/roadmap.md; do
  export GH_FAIL="$step"; run; unset GH_FAIL
  if [ "$code" -eq 2 ] && [ -z "$out" ] && grep -q "^unknown  gh api .*$step.* failed: gh: Server Error" "$WORK/stderr"; then bad=$((bad + 1))
  else echo "        $step: exit $code, $(cat "$WORK/stderr")"; fi
done
check "every call: stops, names it and prints no half status" "9" "$bad"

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

echo "a list that is not complete"
cp "$FIXTURES/repos/o/home/issues/iterations.json" "$WORK/complete"
jq 'map(if .number == 63 then .sub_issues_summary.total = 3 else . end)' "$WORK/complete" | put repos/o/home/issues/iterations
run
check "also of a later iteration: stops, and names the repositories" "2 - unknown  GitHub counts 3 issues in the iteration o/home#63 and lists 2, so this session may not read all of them. It needs every repository of the project: o/home o/app" "$code -$out $(grep '^unknown' "$WORK/stderr")"
put repos/o/home/issues/iterations < "$WORK/complete"

echo "an iteration at its end, or not begun"
echo '[]' | put repos/o/app/branches; drop repos/o/app/branches.2; git -C "$WORK/project/app" branch -q -D feat/9-totals
ends() { { closed 9 "Totals" | in_repo o/app; cat; } | work 62; i2 | iterations; run; }
ends < <(issue 5 "Export: retro" "$RETRO" none | in_repo o/home)
check "only the retro is left: it is due, and can start" "- Only the retro of '003 Export' is left: it is due. - o/home#5 Export: retro (retro)" "$(part '## Signals') $(part '### Can start')"
ends < /dev/null
check "nothing is open, and there is no retro" "- '003 Export' has no open issue left, and no retro among its issues: the retro is due." "$(part '## Signals')"
ends < <(closed 5 "Export: retro" | jq '.labels = [{name: "retro"}]' | in_repo o/home)
check "the retro is closed too" "- Every issue of '003 Export' is closed, its retro too, but the iteration is open." "$(part '## Signals')"
issue 5 "Export: retro" "$RETRO" none | in_repo o/home | work 62; i2 | iterations; run
check "nothing but the retro: not planned to the end" "- '003 Export' has no issue yet: it is not planned to the end." "$(part '## Signals')"
drop repos/o/home/issues/62/sub_issues; i2 | iterations; run
check "no issue at all: the same" "- '003 Export' has no issue yet: it is not planned to the end." "$(part '## Signals')"
drop repos/o/home/issues/iterations
run
check "no iteration" "0 - No iteration is open: the next one is not planned." "$code $(part '## Signals')"

echo "a project of one repository"
rm "$REPO/.ai-dev-process.conf"
issue 4 "Decide the format" "type:spike" none | in_repo o/home | work 65
iteration 65 "0.9.0" open iteration 2026-03-01T10:00:00Z "" | iterations
run
check "names issues by their number alone" "0 - #4 Decide the format" "$code $(part '### Can start')"
check "an iteration without a goal says so" "1" "$(grep -cx '> No goal given.' <<<"$out")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
