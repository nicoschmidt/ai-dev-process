#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise issue-ready.sh with a stand-in for gh that refuses everything but
# `gh api`. Asks GitHub nothing.
#
#   bash scripts/process/test-issue-ready.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export FIXTURES="$WORK/github" CALLS="$WORK/calls"
mkdir -p "$WORK/bin"

# The stand-in: the answer to a path is the file of that name under $FIXTURES,
# <path>.2 its second page, and ?labels=iteration is <path>/iterations. A list without
# a file is empty; anything else without one does not exist. A call whose path
# contains $GH_FAIL fails.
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
case "$1" in *labels=iteration*) file="$file/iterations" ;; esac
if [ -f "$file.json" ]; then
  cat "$file.json"
  if [ -n "$all" ] && [ -f "$file.2.json" ]; then cat "$file.2.json"; fi
  exit 0
fi
case "$file" in */iterations|*/sub_issues|*/branches|*/pulls) echo "[]"; exit 0 ;; esac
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
has() { grep -qF -- "$1" <<<"$out" && echo yes || echo no; }
put() { mkdir -p "$(dirname "$FIXTURES/$1")"; cat > "$FIXTURES/$1.json"; }

for name in home app; do
  REPO="$WORK/project/$name"
  git init -q -b main "$REPO"
  git -C "$REPO" remote add origin "https://github.com/o/$name.git"
  mkdir -p "$REPO/scripts/process"
  cp "$HERE/issue-ready.sh" "$HERE/gh-issues.sh" "$HERE/issue-state.sh" "$REPO/scripts/process/"
  printf 'home_repo=o/home\nmember_repos=o/app\n' > "$REPO/.ai-dev-process.conf"
  git -C "$REPO" add -A; git -C "$REPO" commit -q -m init
done
run() { out="$(cd "$REPO" && bash scripts/process/issue-ready.sh "$@" 2>&1)"; code=$?; }

GOOD=$'## Acceptance criteria\n\n- [ ] A file is written.\n\nDocs: runtime.md\nNeeds: none.'
issue() {              # issue <number> <body> [labels] [its parent, owner/repo/issues/n, or none]
  jq -n --argjson n "$1" --arg body "$2" --arg labels "${3-type:feature}" --arg p "${4:-o/home/issues/7}" '{number: $n,
    title: "Export \($n)", state: "open", body: $body, labels: ($labels | split(" ") | map({name: .})),
    parent_issue_url: (if $p == "none" then null else "https://api.github.com/repos/" + $p end)}'
}
iteration() {          # iteration <number> <title> [state] [labels]
  jq -n --argjson n "$1" --arg t "$2" --arg s "${3:-open}" --arg labels "${4:-iteration}" \
    '{number: $n, title: $t, state: $s, body: "The goal.", labels: ($labels | split(" ") | map({name: .}))}'
}
in_repo() { jq -c --arg r "$1" '. + {repository_url: "https://api.github.com/repos/\($r)"}'; }
work() { jq -s . | put "repos/o/home/issues/$1/sub_issues"; }      # work <iteration>: its issues, in this order
iterations() {         # the list of them, each with the count of the issues it has
  local i n
  while IFS= read -r i; do
    n="$(jq .number <<<"$i")"
    jq --argjson c "$(jq length "$FIXTURES/repos/o/home/issues/$n/sub_issues.json" 2>/dev/null || echo 0)" \
      '.sub_issues_summary = {total: $c}' <<<"$i"
  done < <(jq -c .) | jq -s . | put repos/o/home/issues/iterations
}
{ iteration 7 "003 Export"; iteration 5 "002 Import" closed; iteration 9 "010 Later" open "iteration idea"; } | iterations
one() { issue 44 "$@" | put repos/o/app/issues/44; run 44; }
with() { one "$(sed "s|^Needs:.*|$1|" <<<"$GOOD")"; }      # with <another Needs line>
closed() { jq -n --arg r "${3:-completed}" '{state: "closed", state_reason: $r, title: "x"}' | put "repos/$1/issues/$2"; }

echo "an issue that is ready"
one "$GOOD"
check "succeeds" "0" "$code"
check "one line per check" "8" "$(grep -c '^ok ' <<<"$out")"
check "names the repository and the issue" "yes yes" "$(has 'Repository: o/app') $(has 'issue: #44 Export 44')"
check "names what is left to judge" "yes" "$(has 'if its criteria are checkable')"
run '#44'; check "takes #44 as well" "0" "$code"
check "calls nothing but gh api" "0" "$(grep -vc '^api ' "$CALLS")"

echo "its visual reference"
visual() { one "$GOOD"$'\n'"$1"; shown="$(grep '^ok       visual: ' <<<"$out")"; }
visual 'Visual: docs/design/export.png'; check "is shown" "0 ok       visual: docs/design/export.png" "$code $shown"
visual 'Visual: none'; check "none is shown, and passes" "0 ok       visual: none" "$code $shown"
visual ''; check "no line passes" "0 " "$code $shown"
visual $'### Visual reference\n\nVisual: \n\n### Context'; check "an empty one passes" "0 " "$code $shown"

echo "an issue that is not"
fails() {              # fails <description> <text of the failed line>
  check "$1" "1 1" "$code $(grep -c '^failed ' <<<"$out")"
  check "  and names it, as the last line" "failed   $2" "$(tail -n 1 <<<"$out")"
}
one "$GOOD" "idea type:feature"; fails "an idea" 'label: it is still an `idea`; it has to be refined first'
one "$GOOD" "process"; fails "no type" 'type: it has no `type:` label'
one "$GOOD" ""; fails "no label at all" 'type: it has no `type:` label'
one "$GOOD" type:bug none; fails "no parent" 'iteration: it is in none, so nobody has decided that it is ready'
one "$GOOD" type:bug o/home/issues/5; fails "in a closed iteration" 'iteration: 002 Import is closed'
one "$GOOD" type:bug o/home/issues/9; fails "in one that is still an idea" 'iteration: 010 Later is still an `idea`, so it is not planned'
one "$GOOD" type:bug o/home/issues/40; fails "a parent that is no iteration" 'iteration: it belongs to o/home#40, which is no iteration'
one "$GOOD" type:bug o/app/issues/7; fails "a parent of the same number in another repository" 'iteration: it belongs to o/app#7, which is no iteration'
iteration 44 "004 Sharing" | put repos/o/app/issues/44; run 44; fails "an iteration itself" '#44 is an iteration: its sub-issues are built, not it'
NODOCS='documents: it has no `Docs:` line that says which ones it changes, or `none`'
one $'Needs: none'; fails "no Docs line" "$NODOCS"
one $'### Documents it changes\n\nDocs: \n\n### Context\n\nNeeds: none'; fails "the form's empty Docs line" "$NODOCS"
one $'```\nDocs: x.md\n```\n<!-- Docs: x.md -->\nNeeds: none'; fails "one in a code block or a comment" "$NODOCS"
one $'Docs: none'; fails "no Needs line" 'needs: it has no `Needs:` line that names issues and ADRs, or `none`'
with 'Needs: the other thing.'; fails "a need nobody can look up" 'needs: "the other thing." names no issue, no ADR, and not `none`'
issue 44 "$GOOD" | jq '.state = "closed"' | put repos/o/app/issues/44; run 44; fails "a closed one" '#44 is closed: Export 44'
issue 44 "$GOOD" | jq '.pull_request = {}' | put repos/o/app/issues/44; run 44; fails "a pull request" '#44 is a pull request, not an issue'

echo "what it needs"
closed o/app 12; closed o/app 13 not_planned; closed o/data 7
issue 9 "" | put repos/o/app/issues/9
with 'Needs: #12, o/data#7'
check "closed ones, one in another repository" "0 yes yes" "$code $(has 'needs: #12, which is closed') $(has 'needs: o/data#7, which is closed')"
with 'Needs: #13'; check "one closed as not planned is met, and says so" "0 yes" "$code $(has 'which is closed as not planned')"
with 'Needs: #12, #9.'; fails "an open one" 'needs: #9, which is open'
with 'Needs: #12. Touches the same part as #9'; check "a number after the first sentence is no need" "0" "$code"
with 'Needs: #12 (split off from #9. Later.), #13'; check "nor one in parentheses, and the rest is read" "0 yes" "$code $(has 'needs: #13')"
with 'Needs: none. #9 comes later.'; check "none is none" "0 yes" "$code $(has 'needs: none')"
one $'**Docs:** none\r\n- **Needs:** #12,\r\n  #9\r\n\r\nMore about #13'; fails "bold, in a list, over two lines, with Windows line ends" 'needs: #9, which is open'
one $'Needs: #12\nDocs: like in #9'; check "the next field ends it" "0" "$code"
with 'Needs: #404'; check "one that cannot be read: not an answer" "2 yes" "$code $(has 'unknown  gh api repos/o/app/issues/404 failed: gh: Not Found')"
adr() { jq -n --arg c "$(printf '# ADR\n\n- **Status:** %s\n- **Date:** 2026-01-01\n' "$2" | base64)" '{content: $c}' | put "repos/o/home/contents/docs/adr/$1"; }
echo '[{"name": "0000-template.md"}, {"name": "0002-form.md"}, {"name": "0003-store.md"}, {"name": "0004-old.md"}]' | put repos/o/home/contents/docs/adr
adr 0002-form.md accepted; adr 0003-store.md proposed; adr 0004-old.md "superseded by ADR-0002"
with 'Needs: ADR-0002'; check "an accepted ADR, from the home repository" "0 yes" "$code $(has 'needs: ADR-0002, which is accepted')"
with 'Needs: #12, ADR-0003'; fails "a proposed one" 'needs: ADR-0003, which is proposed'
with 'Needs: ADR-0004'; fails "a superseded one" 'needs: ADR-0004, which is superseded by ADR-0002'
with 'Needs: ADR-0099'; fails "a missing one" 'needs: ADR-0099, which is not in docs/adr/ of o/home'

echo "already started"
echo '[{"name": "main"}, {"name": "feat/4-x"}, {"name": "feat/144-x"}]' | put repos/o/app/branches
one "$GOOD"; check "branches of other issues do not count" "0" "$code"
echo '[{"name": "fix/44-csv"}]' | put repos/o/app/branches.2
run 44; fails "a branch on the second page" 'started: branch fix/44-csv exists on the remote'
rm "$FIXTURES/repos/o/app/branches.2.json"
echo '[{"number": 50, "head": {"ref": "feat/4-x"}, "body": "Closes #4, closes #440"}]' | put repos/o/app/pulls
run 44; check "pull requests of other issues do not count" "0" "$code"
echo '[{"number": 51, "head": {"ref": "patch"}, "body": "Text.\r\n\r\nCloses #44\r\n"}]' | put repos/o/app/pulls
run 44; fails "a pull request that closes it" 'started: pull request #51 is open for it'
rm "$FIXTURES/repos/o/app/pulls.json"
git -C "$REPO" branch feat/44-csv
run 44; fails "a branch nobody pushed" 'started: branch feat/44-csv exists on this machine'
git -C "$REPO" branch -q -D feat/44-csv
echo x > "$REPO/notes.txt"
run 44; fails "uncommitted work" 'checkout: it has uncommitted changes, notes.txt first'
issue 5 "$GOOD" | put repos/o/data/issues/5
export GH_REPO=o/data; run 5; unset GH_REPO
check "for another repository, this checkout does not matter" "0 no" "$code $(has 'checkout:')"
rm "$REPO/notes.txt"

echo "a step of the maintainer"
step() { one "$1" "type:chore maintainer" "${2:-o/home/issues/7}"; }
STEP="#44 is the maintainer's step: nothing is built for it."
step "$GOOD"
check "complete: a result of its own, and says so last" "3 $STEP" "$code $(tail -n 1 <<<"$out")"
check "is not reported as ready to build" "no" "$(has 'may start')"
echo x > "$REPO/notes.txt"; run 44; rm "$REPO/notes.txt"
check "uncommitted work does not matter, no branch is made" "3 no" "$code $(has 'checkout:')"
step $'Docs: none\nNeeds: #9'; fails "an open need" 'needs: #9, which is open'
step $'Needs: none'; fails "no Docs line" "$NODOCS"
step "$GOOD" none; fails "no iteration" 'iteration: it is in none, so nobody has decided that it is ready'
one "$GOOD" "idea maintainer"; fails "still an idea" 'label: it is still an `idea`; it has to be refined first'
one "$GOOD" "maintainer"; fails "no type" 'type: it has no `type:` label'
one "$GOOD"

echo "a failing gh"
for step in issues/44 labels=iteration branches pulls; do
  export GH_FAIL="$step"; run 44; unset GH_FAIL
  check "$step: could not be checked, and says which call" "2 yes" "$code $(has "$step")"
done

echo "a repository that is not attached to the session, as in a chat"
ATTACH="is not attached to this session, so GitHub refuses to read it. Attach every repository of the project: o/home o/app. A public one needs push access for that: with read access nothing is attached."
export GH_DETACHED=o/app; run 44; unset GH_DETACHED
check "says which one, and what to do" "2 unknown  o/app $ATTACH" "$code $(tail -n 1 <<<"$out")"
one "$GOOD" type:bug none; export GH_DETACHED=o/home; run 44; unset GH_DETACHED
check "the home repository: an issue without a parent is not called unplanned" "2 unknown  o/home $ATTACH" "$code $(tail -n 1 <<<"$out")"
one "$GOOD"
export GH_DETACHED=o/home; run; unset GH_DETACHED
check "the home repository, while looking for the next issue" "2 unknown  o/home $ATTACH" "$code $(tail -n 1 <<<"$out")"
export GH_DETACHED=o/app GH_WORDS="API rate limit exceeded"; run 44; unset GH_DETACHED GH_WORDS
check "another refusal keeps its own words" "2 yes" "$code $(has 'issues/44 failed: gh: API rate limit exceeded (HTTP 403)')"

run 0; check "0 is no issue number" "2" "$code"
run 44 45; check "nor are two" "2" "$code"

echo "the next issue"
echo '[]' | put repos/o/home/issues/iterations
run; fails "no iteration" 'there is no open iteration in o/home: plan the next one, /ai-dev-process:plan-iteration'
iteration 9 "002 Later" open "iteration idea" | iterations
run; fails "only one that is still an idea" 'there is no open iteration in o/home: plan the next one, /ai-dev-process:plan-iteration'

RETRO="type:chore retro"
NONE=$'Docs: none\nNeeds: none'
two() { { iteration 8 "010 Later"; iteration 7 "003 Export"; iteration 5 "002 Import" closed; iteration 9 "001 Maybe" open "iteration idea"; } | iterations; }
echo '[{"number": 51, "head": {"ref": "feat/40-x"}, "body": ""}]' | put repos/o/app/pulls
issue 1 "$GOOD" | in_repo o/app | work 8
{ issue 50 "$NONE" "$RETRO" | in_repo o/home          # out of its place, and still the last
  issue 39 "$GOOD" | jq '.state = "closed"' | in_repo o/app
  issue 40 "$GOOD" | in_repo o/app
  issue 42 $'Docs: none\nNeeds: #9' | in_repo o/app
  issue 43 $'Docs: none\nNeeds: ADR-0003' | in_repo o/app
  issue 48 "$GOOD" | in_repo o/app
  issue 44 "$GOOD" | in_repo o/app; } | work 7
two
issue 48 "$GOOD" | put repos/o/app/issues/48
run
check "is the first in the iteration's order that can start, not the lowest number" "0 yes" "$code $(has 'issue: #48 ')"
check "names the iteration: of two open ones the lower, and not the idea" "yes" "$(has 'Iteration:  003 Export (o/home#7)')"
passed="$(grep '^passed' <<<"$out")"
check "names the ones it passes over, with the reason, in the same order" "passed   o/app#40: pull request #51 is open for it
passed   o/app#42: it needs #9, which is open
passed   o/app#43: it needs ADR-0003, which is proposed" "$passed"

echo "the next issue is in another repository"
git -C "$REPO" branch fix/48-x; run; here="$(grep '^passed' <<<"$out")"; REPO="$WORK/project/home"; run
check "a branch nobody pushed counts from both" "$here" "$(grep '^passed' <<<"$out")"
git -C "$WORK/project/app" branch -q -D fix/48-x
run
check "says where to go on, with a code of its own" "4 It is in another repository. Go on there: cd ../app && bash scripts/process/issue-ready.sh 48" "$code $(tail -n 1 <<<"$out")"
check "names it, and passes over the same ones" "yes $passed" "$(has 'next     o/app#48 Export 48') $(grep '^passed' <<<"$out")"
out="$(cd "$REPO" && eval "$(tail -n 1 <<<"$out" | sed 's/.*Go on there: //')" 2>&1)"; code=$?
check "the command it gives checks the issue there" "0 yes yes" "$code $(has 'Repository: o/app') $(has '#48 may start')"
mv "$WORK/project/app" "$WORK/elsewhere"; run
check "not checked out: gives the command that clones it" "4 It is in another repository, which is not checked out. In the project folder: gh repo clone o/app" "$code $(tail -n 1 <<<"$out")"
issue 48 "$GOOD" "type:chore maintainer" | tee "$WORK/48" | put repos/o/app/issues/48
in_repo o/app < "$WORK/48" | work 7; two; run
check "a step of the maintainer there needs no checkout" "3 #48 is the maintainer's step: nothing is built for it." "$code $(tail -n 1 <<<"$out")"
mv "$WORK/elsewhere" "$WORK/project/app"; REPO="$WORK/project/app"

{ issue 48 $'Docs: none\nNeeds: #9' "type:chore maintainer"; issue 44 "$GOOD" "type:chore maintainer"; issue 45 "$GOOD"; } | in_repo o/app | work 7; two
issue 44 "$GOOD" "type:chore maintainer" | put repos/o/app/issues/44
run
check "a step of the maintainer is the next one, before one that could be built" "3 $STEP" "$code $(tail -n 1 <<<"$out")"
check "  one that waits is passed over like any other" "yes" "$(has 'passed   o/app#48: it needs #9, which is open')"
issue 44 "$GOOD" | put repos/o/app/issues/44
issue 41 $'Docs: none' | put repos/o/app/issues/41; issue 41 $'Docs: none' | in_repo o/app | work 7; two
run; fails "one that is not ready is not passed over" 'needs: it has no `Needs:` line that names issues and ADRs, or `none`'

echo "the retro"
retro() { issue 50 "$NONE" "$RETRO" | in_repo o/home; }
issue 50 "$NONE" "$RETRO" | put repos/o/home/issues/50
done_one() { issue 39 "$GOOD" | jq '.state = "closed"' | in_repo o/app; }
REPO="$WORK/project/home"
{ done_one; issue 40 "$GOOD" | in_repo o/app; issue 42 $'Docs: none\nNeeds: #9' | in_repo o/app; retro; } | work 7; two
run; fails "is not next while another is started or waits" "every open issue of '003 Export' is started or waits for another"
run 50; fails "nor may it start by its number" "retro: it comes last, and of '003 Export' are still open: 2, o/app#40 first"
{ done_one; retro; } | work 7; two
run
check "every other one is closed: it is next, with a code of its own" "5 #50 is the retro of '003 Export', and it is due: /ai-dev-process:close-iteration" "$code $(tail -n 1 <<<"$out")"
check "  and is checked like any other" "yes yes" "$(has 'iteration: 003 Export') $(has 'checkout: nothing uncommitted')"
REPO="$WORK/project/app"; run
check "from a member: in the home repository" "4 yes" "$code $(has 'Go on there: cd ../home && bash scripts/process/issue-ready.sh 50')"
done_one | work 7; two
run; fails "none among its issues" "'003 Export' has no open issue left, and no retro among its issues: /ai-dev-process:close-iteration"
{ done_one; retro | jq '.state = "closed"'; } | work 7; two
run; fails "it is closed, and the iteration is not" "every issue of '003 Export' is closed, its retro too, but the iteration is open: it has to be closed"
retro | work 7; two
run; fails "nothing but the retro: not planned yet" "'003 Export' has no issue yet: /ai-dev-process:plan-iteration"

echo "a list that is not complete"
{ issue 44 "$GOOD" | in_repo o/app; retro; } | work 7; two
jq 'map(if .number == 7 then .sub_issues_summary.total = 3 else . end)' "$FIXTURES/repos/o/home/issues/iterations.json" > "$WORK/short"; put repos/o/home/issues/iterations < "$WORK/short"
SHORT="unknown  GitHub counts 3 issues in the iteration o/home#7 and lists 2, so this session may not read all of them. It needs every repository of the project: o/home o/app"
run; check "is no answer, and names the repositories" "2 $SHORT" "$code $(tail -n 1 <<<"$out")"
GH_REPO=o/home run 50; check "nor for the retro" "2 $SHORT" "$code $(tail -n 1 <<<"$out")"
run 44; check "another issue by its number does not need the list" "0" "$code"
two
issue 46 "$GOOD" | in_repo o/app | jq -s . | put repos/o/home/issues/7/sub_issues.2; issue 46 "$GOOD" | put repos/o/app/issues/46
issue 44 $'Docs: none\nNeeds: #9' | in_repo o/app | work 7; put repos/o/home/issues/iterations < <(jq 'map(if .number == 7 then .sub_issues_summary.total = 2 else . end)' "$WORK/short")
run; check "its second page is read" "0 yes" "$code $(has 'issue: #46 ')"
rm "$FIXTURES/repos/o/home/issues/7/sub_issues.2.json"

issue 44 "$GOOD" | in_repo o/app | work 7
{ iteration 8 "0.10.0"; iteration 7 "0.9.0"; } | iterations
run; check "versions are compared as numbers" "0 yes" "$code $(has 'Iteration:  0.9.0')"
for step in labels=iteration 7/sub_issues; do
  export GH_FAIL="$step"; run; unset GH_FAIL
  check "$step cannot be read: could not be checked" "2 yes" "$code $(has "$step")"
done

echo "a project of one repository"
REPO="$WORK/project/home"; git -C "$REPO" rm -q .ai-dev-process.conf; git -C "$REPO" commit -q -m one
issue 44 "$GOOD" | tee "$WORK/44" | put repos/o/home/issues/44
{ in_repo o/home < "$WORK/44"; retro; } | work 7; iteration 7 "003 Export" | iterations
run; check "names issues by their number alone" "0 yes" "$code $(has 'Iteration:  003 Export (#7)')"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
