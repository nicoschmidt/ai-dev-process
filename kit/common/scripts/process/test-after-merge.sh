#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise after-merge.sh with real git repositories in a temporary project
# folder and a stand-in for gh. Writes nothing to GitHub.
#
#   bash scripts/process/test-after-merge.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# A stand-in gh: the pull requests of the branch are $FIXTURE_PRS, as REST
# answers them; every call fails when GH_FAIL is set. The iterations are kept by
# stand-in-gh.sh in $GH_STATE.
export GH_REPO="o/app"
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
if [ -n "${GH_FAIL:-}" ]; then echo "stand-in refused: $*" >&2; exit 1; fi
case "$1 $2" in
  "api repos/o/app/pulls?state=all&head=o%3Afeat%2F44-export&per_page=100") echo "${FIXTURE_PRS:-[]}" ;;
  "api --paginate" | "api -X") bash "$STAND_IN" "$@" ;;
  *) echo "unexpected gh call: $*" >&2; exit 2 ;;
esac
STANDIN
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH"
export STAND_IN="$HERE/stand-in-gh.sh" GH_STATE="$WORK/github"
mkdir -p "$GH_STATE"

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

# setup: a project folder with a repository whose branch feat/44-export was
# pushed and then merged on origin by rebase (same change, new commit).
# Sets REPO, ORIGIN, HEAD_SHA. Leaves the repository on the branch.
setup() {
  local case_dir="$WORK/$1"
  mkdir -p "$case_dir/project"
  ORIGIN="$case_dir/origin.git"
  git init -q --bare -b main "$ORIGIN"
  REPO="$case_dir/project/app"
  git init -q -b main "$REPO"
  git -C "$REPO" remote add origin "$ORIGIN"
  mkdir -p "$REPO/scripts/process"
  cp "$HERE"/{after-merge,merged-branch,gh-issues,issue-state}.sh "$REPO/scripts/process/"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m init && git -C "$REPO" push -q origin main
  git -C "$REPO" switch -q -c feat/44-export
  echo "export" > "$REPO/export.txt"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m "feat: export"
  git -C "$REPO" push -q -u origin feat/44-export 2>/dev/null
  HEAD_SHA="$(git -C "$REPO" rev-parse HEAD)"
  # the rebase merge, done in a second clone
  git clone -q "$ORIGIN" "$case_dir/merger" 2>/dev/null
  git -C "$case_dir/merger" cherry-pick "$HEAD_SHA" >/dev/null
  git -C "$case_dir/merger" push -q origin main
  echo "body" > "$case_dir/project/pr-44-body.md"
}
pull() {               # pull <number> <state> <merged_at, as JSON>
  echo "{\"number\": $1, \"state\": \"$2\", \"merged_at\": $3, \"head\": {\"ref\": \"feat/44-export\", \"sha\": \"$HEAD_SHA\"}}"
}
merged() { echo "[$(pull 45 closed '"2026-11-14T20:00:00Z"')]"; }
run() { ( cd "$REPO" && bash scripts/process/after-merge.sh "$@" ) 2>&1; }
has_local() { git -C "$REPO" rev-parse -q --verify "refs/heads/$1" >/dev/null && echo yes || echo no; }
has_remote() { [ -n "$(git -C "$REPO" ls-remote --heads origin "refs/heads/$1")" ] && echo yes || echo no; }

echo "merged by rebase, nothing else on the branch"
setup a
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "succeeds" "0" "$code"
check "is on main" "main" "$(git -C "$REPO" branch --show-current)"
check "main has the merged change" "yes" "$([ -f "$REPO/export.txt" ] && echo yes || echo no)"
check "deletes the local branch" "no" "$(has_local feat/44-export)"
check "deletes the remote branch" "no" "$(has_remote feat/44-export)"
check "removes the pull request body" "no" "$([ -f "$WORK/a/project/pr-44-body.md" ] && echo yes || echo no)"
check "names the pull request" "1" "$(grep -c 'merged as #45' <<<"$out")"

echo "merged, but the local branch has a commit the pull request did not"
setup b
echo "later" > "$REPO/later.txt"
git -C "$REPO" add -A && git -C "$REPO" commit -q -m "feat: later"
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "succeeds" "0" "$code"
check "keeps the local branch" "yes" "$(has_local feat/44-export)"
check "says why" "1" "$(grep -c '^kept     feat/44-export (local)' <<<"$out")"
check "still deletes the remote branch, which is at the merged commit" "no" "$(has_remote feat/44-export)"

echo "merged, but the remote branch got a commit after the merge"
setup c
echo "late" > "$REPO/late.txt"
git -C "$REPO" add -A && git -C "$REPO" commit -q -m "feat: late" && git -C "$REPO" push -q origin feat/44-export 2>/dev/null
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "keeps the remote branch" "yes" "$(has_remote feat/44-export)"
check "keeps the local branch too" "yes" "$(has_local feat/44-export)"

echo "the remote branch was already deleted on merge"
setup d
git -C "$REPO" push -q origin --delete feat/44-export 2>/dev/null
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "succeeds" "0" "$code"
check "deletes the local branch" "no" "$(has_local feat/44-export)"
check "says the remote one is gone" "1" "$(grep -c '^gone     feat/44-export (remote)' <<<"$out")"

echo "not merged"
setup e
out="$(FIXTURE_PRS="[]" run feat/44-export)"; code=$?
check "succeeds" "0" "$code"
check "keeps the local branch" "yes" "$(has_local feat/44-export)"
check "keeps the remote branch" "yes" "$(has_remote feat/44-export)"
check "keeps the pull request body" "yes" "$([ -f "$WORK/e/project/pr-44-body.md" ] && echo yes || echo no)"
check "says why" "1" "$(grep -c 'no merged pull request' <<<"$out")"

echo "not merged, with a pull request"
setup e2
out="$(FIXTURE_PRS="[$(pull 45 open null)]" run feat/44-export)"
check "open: is kept, and says so" "1" "$(grep -c '^kept     feat/44-export: pull request #45 is open$' <<<"$out")"
check "open: keeps the pull request body" "yes" "$([ -f "$WORK/e2/project/pr-44-body.md" ] && echo yes || echo no)"
out="$(FIXTURE_PRS="[$(pull 45 closed null)]" run feat/44-export)"
check "closed: is kept, and says so" "1" "$(grep -c '^kept     feat/44-export: pull request #45 was closed without merge$' <<<"$out")"
git -C "$REPO" switch -q feat/44-export
git -C "$REPO" commit -q --allow-empty -m "feat: not pushed"
out="$(FIXTURE_PRS="[$(pull 45 open null)]" run feat/44-export)"
check "names commits that are not pushed" "1" "$(grep -c 'is open; commits not pushed: 1$' <<<"$out")"

echo "merged, but checked out in another worktree"
setup e3
git -C "$REPO" switch -q main
git -C "$REPO" worktree add -q "$WORK/e3/elsewhere" feat/44-export 2>/dev/null
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "succeeds" "0" "$code"
check "keeps the local branch" "yes" "$(has_local feat/44-export)"
check "says where it is checked out" "1" "$(grep -c '^kept .*checked out in .*/elsewhere$' <<<"$out")"

# The cases are in test-clean-up.sh, which uses the same function.
echo "the iteration of the merged issue"
have() { bash "$STAND_IN" stand-in add "$@"; }
iteration() {          # iteration <state of its issue>: cleans up after the retro's branch
  setup "iteration-$1"
  rm -f "$GH_STATE"/*
  have o/app 12 "003 Export" iteration
  have o/app 43 "Export" type:feature "$1" o/app#12
  have o/app 44 "003 Export: retro" type:chore,retro closed o/app#12
  out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
}
iteration closed
check "all issues closed: closes it" "0 closed   the iteration '003 Export' (#12): all its issues are closed" \
  "$code $(grep '^closed ' <<<"$out")"
iteration open
check "an issue is open: does not" "0 0" "$code $(grep -c '^closed ' <<<"$out")"
rm -f "$GH_STATE"/*

echo "the board"
setup board
printf 'board_owner=o\nboard_number=7\n' > "$REPO/.ai-dev-process.conf"
echo 'echo "board ran"; exit 2' > "$REPO/scripts/process/sync-board.sh"
out="$(FIXTURE_PRS="$(merged)" run feat/44-export)"; code=$?
check "named in the conf: is brought up to date last, and stops nothing" "0 board ran" "$code $(tail -n 1 <<<"$out")"

echo "what the pull request left open"
# body <case> <text>: merged with this text; sets out, and left to the report
body() {
  setup "$1"
  out="$(FIXTURE_PRS="$(merged | jq --arg b "$2" '.[0] += {body: $b, html_url: "https://github.com/o/app/pull/45"}')" run feat/44-export)"; code=$?
  left="$(sed -n '/^open     /,/^[a-z]/p' <<<"$out" | grep '^           ' | sed 's/^ *//')"
  check "$1: the branch is cleaned up" "0 no" "$code $(has_local feat/44-export)"
}
body nothing-open $'Closes #44\n\n- [x] Tests pass\n- n/a: An ADR exists\n- [link](x)\n\nIt was [ ] and filled in by the maintainer.'
check "says nothing, also about an n/a line" "0" "$(grep -c 'left open' <<<"$out")"
body open-box $'- [x] Tests pass\n- [ ] `docs/x.md` is updated\r\n  * [ ] nested'
check "names each box with its text" $'[ ] `docs/x.md` is updated\n[ ] nested' "$left"
check "gives the link" "1" "$(grep -c '^         https://github.com/o/app/pull/45$' <<<"$out")"
body placeholder $'**One fight, what went wrong:** _to be filled in by the maintainer_\n\nThe wording is `_to be filled in by the maintainer_`.'
check "names the line it stands in, and no text about it" "**One fight, what went wrong:** _to be filled in by the maintainer_" "$left"
body both $'- [ ] Played once\n- Result: _To be filled in by the maintainer_'
check "names both" $'[ ] Played once\nResult: _To be filled in by the maintainer_' "$left"
body comment-or-code $'<!-- one line - [ ] a -->\n<!--\n- [ ] b\n-->\n```\n- [ ] c\n<!--\n```\n~~~md\n- [ ] d\n```\n- [ ] e\n~~~\n- [ ] f <!-- why -->'
check "names nothing in a comment or a code block" "[ ] f" "$left"
setup no-body
out="$(FIXTURE_PRS="$(merged | jq '.[0].body = null')" run feat/44-export)"; code=$?
check "without a text: cleans up and says nothing" "0 no 0" "$code $(has_local feat/44-export) $(grep -c 'left open' <<<"$out")"

echo "gh fails"
setup f
out="$(GH_FAIL=1 run feat/44-export)"; code=$?
check "fails" "1" "$code"
check "names the step" "1" "$(grep -c '^gh api pulls failed' <<<"$out")"
check "keeps the local branch" "yes" "$(has_local feat/44-export)"

echo "without a branch, or with main"
out="$(run)"; check "no argument fails" "1" "$?"
out="$(run main)"; check "main is refused" "1" "$?"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
