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
# <path>.2 its second page, and ?milestone=3 is <path>/of-3. A list without a
# file is empty; anything else without one does not exist. A call whose path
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
m="$(sed -n 's/.*[?&]milestone=\([0-9]*\).*/\1/p' <<<"$1")"
[ -z "$m" ] || file="$file/of-$m"
if [ -f "$file.json" ]; then
  cat "$file.json"
  if [ -n "$all" ] && [ -f "$file.2.json" ]; then cat "$file.2.json"; fi
  exit 0
fi
case "$file" in */milestones|*/branches|*/pulls|*/of-*) echo "[]"; exit 0 ;; esac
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

REPO="$WORK/project/app"
git init -q -b main "$REPO"
git -C "$REPO" remote add origin https://github.com/o/app.git
mkdir -p "$REPO/scripts/process"
cp "$HERE/issue-ready.sh" "$HERE/gh-issues.sh" "$HERE/merged-branch.sh" "$HERE/issue-state.sh" "$REPO/scripts/process/"
printf 'home_repo=o/home\nmember_repos=o/app\n' > "$REPO/.ai-dev-process.conf"
git -C "$REPO" add -A; git -C "$REPO" commit -q -m init
run() { out="$(cd "$REPO" && bash scripts/process/issue-ready.sh "$@" 2>&1)"; code=$?; }

GOOD=$'## Acceptance criteria\n\n- [ ] A file is written.\n\nDocs: runtime.md\nNeeds: none.'
issue() {              # issue <number> <body> [labels] [milestone state, or none]
  jq -n --argjson n "$1" --arg body "$2" --arg labels "${3-type:feature}" --arg m "${4:-open}" '{number: $n,
    title: "Export \($n)", state: "open", body: $body, labels: ($labels | split(" ") | map({name: .})),
    milestone: (if $m == "none" then null else {number: 3, title: "003 Export", state: $m} end)}'
}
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
one "$GOOD" type:bug none; fails "no milestone" 'milestone: it is in none, so nobody has decided that it is ready'
one "$GOOD" type:bug closed; fails "a closed milestone" 'milestone: 003 Export is closed'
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
run 44; fails "a branch nobody pushed" 'started: branch feat/44-csv exists in this checkout'
git -C "$REPO" branch -q -D feat/44-csv
echo x > "$REPO/notes.txt"
run 44; fails "uncommitted work" 'checkout: it has uncommitted changes, notes.txt first'
issue 5 "$GOOD" | put repos/o/data/issues/5
export GH_REPO=o/data; run 5; unset GH_REPO
check "for another repository, this checkout does not matter" "0 no" "$code $(has 'checkout:')"
rm "$REPO/notes.txt"

echo "a step of the maintainer"
step() { one "$1" "type:chore maintainer" "${2:-open}"; }
STEP="#44 is the maintainer's step: nothing is built for it."
step "$GOOD"
check "complete: a result of its own, and says so last" "3 $STEP" "$code $(tail -n 1 <<<"$out")"
check "is not reported as ready to build" "no" "$(has 'may start')"
echo x > "$REPO/notes.txt"; run 44; rm "$REPO/notes.txt"
check "uncommitted work does not matter, no branch is made" "3 no" "$code $(has 'checkout:')"
step $'Docs: none\nNeeds: #9'; fails "an open need" 'needs: #9, which is open'
step $'Needs: none'; fails "no Docs line" "$NODOCS"
step "$GOOD" none; fails "no milestone" 'milestone: it is in none, so nobody has decided that it is ready'
one "$GOOD" "idea maintainer"; fails "still an idea" 'label: it is still an `idea`; it has to be refined first'
one "$GOOD" "maintainer"; fails "no type" 'type: it has no `type:` label'
one "$GOOD"

echo "a failing gh"
for step in issues/44 branches pulls; do
  export GH_FAIL="$step"; run 44; unset GH_FAIL
  check "$step: could not be checked, and says which call" "2 yes" "$code $(has "$step")"
done

echo "a repository that is not attached to the session, as in a chat"
ATTACH="is not attached to this session, so GitHub refuses to read it. Attach every repository of the project: o/home o/app. A public one needs push access for that: with read access nothing is attached."
export GH_DETACHED=o/app; run 44; unset GH_DETACHED
check "says which one, and what to do" "2 unknown  o/app $ATTACH" "$code $(tail -n 1 <<<"$out")"
export GH_DETACHED=o/home; run; unset GH_DETACHED
check "the home repository, while looking for the next issue" "2 unknown  o/home $ATTACH" "$code $(tail -n 1 <<<"$out")"
export GH_DETACHED=o/app GH_WORDS="API rate limit exceeded"; run 44; unset GH_DETACHED GH_WORDS
check "another refusal keeps its own words" "2 yes" "$code $(has 'issues/44 failed: gh: API rate limit exceeded (HTTP 403)')"

run 0; check "0 is no issue number" "2" "$code"
run 44 45; check "nor are two" "2" "$code"

echo "the next issue"
run; fails "no milestone" 'there is no open milestone in o/home o/app: plan the next iteration, /ai-dev-process:plan-iteration'
echo '[{"number": 8, "title": "010 Later", "state": "open", "open_issues": 1}, {"number": 3, "title": "003 Export", "state": "open", "open_issues": 5}]' | put repos/o/app/milestones
echo '[{"number": 2, "title": "003 Export", "state": "open", "open_issues": 0}]' | put repos/o/home/milestones
echo '[{"number": 51, "head": {"ref": "feat/40-x"}, "body": ""}]' | put repos/o/app/pulls
{ issue 48 "$GOOD"; issue 44 "$GOOD"; issue 40 "$GOOD"; issue 42 $'Docs: none\nNeeds: #9'; issue 43 $'Docs: none\nNeeds: ADR-0003'
  issue 39 "$GOOD" | jq '.pull_request = {}'; } | jq -s . | put repos/o/app/issues/of-3
run
check "is the lowest number that can start" "0 yes" "$code $(has 'issue: #44 ')"
check "names the milestone" "yes" "$(has 'Milestone:  003 Export')"
check "names the ones it passes over, with the reason" "3" "$(grep -cxE 'passed   (#40: pull request #51 is open for it|#42: it needs #9, which is open|#43: it needs ADR-0003, which is proposed)' <<<"$out")"
{ issue 48 "$GOOD"; issue 44 "$GOOD" "type:chore maintainer"; issue 42 $'Docs: none\nNeeds: #9' "type:chore maintainer"; } | jq -s . | put repos/o/app/issues/of-3
issue 44 "$GOOD" "type:chore maintainer" | put repos/o/app/issues/44
run
check "a step of the maintainer is the next one, before one that could be built" "3 $STEP" "$code $(tail -n 1 <<<"$out")"
check "  one that waits is passed over like any other" "yes" "$(has 'passed   #42: it needs #9, which is open')"
issue 44 "$GOOD" | put repos/o/app/issues/44
issue 41 $'Docs: none' | jq -s . | put repos/o/app/issues/of-3; issue 41 $'Docs: none' | put repos/o/app/issues/41
run; fails "one that is not ready is not passed over" 'needs: it has no `Needs:` line that names issues and ADRs, or `none`'
issue 42 $'Docs: none\nNeeds: #9' | jq -s . | put repos/o/app/issues/of-3
run; fails "all of them wait" "every open issue of '003 Export' in o/app is started or waits for another"
echo '[]' | put repos/o/app/issues/of-3
run; fails "a milestone without any issue" "'003 Export' has no issue yet: /ai-dev-process:plan-iteration"
echo '[{"number": 2, "title": "003 Export", "state": "open", "open_issues": 0, "closed_issues": 4}]' | put repos/o/home/milestones
run; fails "none is left anywhere" "'003 Export' has no open issue left in any repository; its retro is due: /ai-dev-process:close-iteration"
echo '[{"number": 2, "title": "002b Import", "state": "open", "open_issues": 1}]' | put repos/o/home/milestones
issue 3 "$GOOD" | jq -s . | put repos/o/home/issues/of-2
run; fails "the current iteration goes on in another repository" "'002b Import' has no open issue left in o/app; still open in o/home (1)"
echo '[{"number": 1, "title": "0.10.0", "state": "open", "open_issues": 1}, {"number": 2, "title": "0.9.0", "state": "open", "open_issues": 1}]' | put repos/o/app/milestones
echo '[]' | put repos/o/home/milestones
issue 44 "$GOOD" | jq -s . | put repos/o/app/issues/of-2
run; check "versions are compared as numbers" "0 yes" "$code $(has 'Milestone:  0.9.0')"
export GH_FAIL=o/home/milestones; run; unset GH_FAIL
check "a repository that cannot be read: could not be checked" "2" "$code"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
