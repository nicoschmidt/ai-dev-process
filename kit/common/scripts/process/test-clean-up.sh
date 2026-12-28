#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise clean-up.sh with real git repositories in a temporary project
# folder and a stand-in for gh. Writes nothing to GitHub.
#
#   bash scripts/process/test-clean-up.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# The stand-in: the pull requests of o/app are $GH_STATE/app.pulls, one JSON
# object per line; the state of its issue 44 is the file $GH_STATE/app.44.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
[ "$1" = "api" ] || { echo "unexpected gh call: $*" >&2; exit 2; }
if [ -n "${GH_FAIL:-}" ] && [[ "$2" == *"$GH_FAIL"* ]]; then echo "gh: Server Error (HTTP 502)" >&2; exit 1; fi
rest="${2#repos/o/}"; repo="${rest%%/*}"
case "$2" in
  repos/o/*/pulls\?*) touch "$GH_STATE/$repo.pulls"; jq -s . "$GH_STATE/$repo.pulls" ;;
  repos/o/*/milestones\?*) echo "$repo" >> "$GH_STATE/milestone-calls"; cat "$GH_STATE/$repo.milestones" 2>/dev/null || echo '[]' ;;
  repos/o/*/issues/*) cat "$GH_STATE/$repo.${2##*/}" 2>/dev/null || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; } ;;
  *) echo "unexpected gh call: $*" >&2; exit 2 ;;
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

# repository <name>: with its origin, main pushed
repository() {
  git init -q --bare -b main "$GH_STATE/$1.git"
  git init -q -b main "$PROJECT/$1"
  git -C "$PROJECT/$1" remote add origin "$GH_STATE/$1.git"
  mkdir -p "$PROJECT/$1/scripts/process"
  cp "$HERE"/{clean-up,merged-branch,gh-issues}.sh "$PROJECT/$1/scripts/process/"
  printf 'home_repo=o/app\nmember_repos=o/data o/elsewhere\n' > "$PROJECT/$1/.ai-dev-process.conf"
  git -C "$PROJECT/$1" add -A; git -C "$PROJECT/$1" commit -q -m init
  git -C "$PROJECT/$1" push -q -u origin main 2>/dev/null
}
# branch <repository> <name> <state> <merged_at, as JSON>: pushed, with a pull
# request, or without one when the state is none
branch() {
  local dir="$PROJECT/$1" number
  git -C "$dir" switch -q -c "$2" main
  git -C "$dir" commit -q --allow-empty -m "$2"
  git -C "$dir" push -q -u origin "$2" 2>/dev/null
  number="$(( $(cat "$GH_STATE/$1.pulls" 2>/dev/null | wc -l) + 60 ))"
  [ "$3" = none ] || echo "{\"number\": $number, \"state\": \"$3\", \"merged_at\": $4, \"head\": {\"ref\": \"$2\", \"sha\": \"$(git -C "$dir" rev-parse HEAD)\"}}" >> "$GH_STATE/$1.pulls"
}
setup() {
  export GH_STATE="$WORK/$1/github"
  PROJECT="$WORK/$1/My Project"
  mkdir -p "$GH_STATE" "$PROJECT"
  repository app
  repository data
  export GH_REPO="o/app"               # the remotes here are not GitHub's
}
run() { ( cd "${FROM:-$PROJECT}" && bash "$PROJECT/app/scripts/process/clean-up.sh" "$@" ) 2>&1; }
branches() { git -C "$PROJECT/$1" for-each-ref --format='%(refname:short)' refs/heads/ | tr '\n' ' ' | sed 's/ $//'; }
remotes() { git -C "$GH_STATE/$1.git" for-each-ref --format='%(refname:short)' refs/heads/ | tr '\n' ' ' | sed 's/ $//'; }
has() { grep -qF -- "$1" <<<"$out" && echo yes || echo no; }
MERGED='"2026-11-14T20:00:00Z"'

echo "two repositories with branches in every state"
setup a
branch app feat/1-merged closed "$MERGED"
branch app feat/2-extra closed "$MERGED"
git -C "$PROJECT/app" commit -q --allow-empty -m "one more"
branch app feat/3-open open null
branch app feat/4-none none null
branch data fix/5-merged closed "$MERGED"
# main moved on, from another clone
git clone -q "$GH_STATE/data.git" "$WORK/a/other" 2>/dev/null
git -C "$WORK/a/other" commit -q --allow-empty -m "merged work"; git -C "$WORK/a/other" push -q origin main 2>/dev/null
out="$(run)"; code=$?
check "succeeds" "0" "$code"
check "deletes the merged branch only" "feat/2-extra feat/3-open feat/4-none main" "$(branches app)"
check "on the remote also feat/2, which is there as it was merged" "feat/3-open feat/4-none main" "$(remotes app)"
check "says why one with an extra commit stays" "yes" "$(has 'kept     feat/2-extra (local): it is at')"
check "says why one with an open pull request stays" "yes" "$(has 'kept     feat/3-open: pull request #62 is open')"
check "says why one without a pull request stays" "yes" "$(has 'kept     feat/4-none: GitHub has no merged pull request for it')"
check "cleans the second repository too" "main" "$(branches data)"
check "leaves both on main" "main main" "$(git -C "$PROJECT/app" branch --show-current) $(git -C "$PROJECT/data" branch --show-current)"
check "brings main up to date" "merged work" "$(git -C "$PROJECT/data" log -1 --format=%s)"
check "names a repository that is not checked out" "yes" "$(has 'absent   not checked out')"
FROM="$PROJECT/app/scripts" out="$(run)"; check "runs from inside a repository, and again" "0" "$?"

echo "three merged branches of one milestone, in two repositories"
setup m
branch app feat/1-merged closed "$MERGED"
branch app feat/2-merged closed "$MERGED"
branch data fix/5-merged closed "$MERGED"
jq -c '. + {body: "- [ ] Played once"}' "$GH_STATE/data.pulls" > "$GH_STATE/tmp" && mv "$GH_STATE/tmp" "$GH_STATE/data.pulls"
for issue in app.1 app.2 data.5; do echo '{"state": "closed", "milestone": {"title": "003 Export"}}' > "$GH_STATE/$issue"; done
for repo in app data; do echo '[{"number": 3, "title": "003 Export", "state": "open", "open_issues": 0}]' > "$GH_STATE/$repo.milestones"; done
out="$(run)"; code=$?
check "succeeds" "0" "$code"
check "names what a pull request left open" "1" "$(grep -c '^           \[ \] Played once$' <<<"$out")"
check "gives one report" "1" "$(grep -c "milestone '003 Export'" <<<"$out")"
check "the retro is due" "yes" "$(has "finished milestone '003 Export'")"
check "asks for the milestones once per repository" "app data elsewhere" "$(tr '\n' ' ' < "$GH_STATE/milestone-calls" | sed 's/ $//')"

echo "uncommitted changes"
setup b
branch app feat/1-merged closed "$MERGED"
echo "# in progress" >> "$PROJECT/app/.ai-dev-process.conf"
branch data feat/1-merged closed "$MERGED"
echo note > "$PROJECT/data/untracked.txt"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
check "names the file" "yes" "$(has 'M .ai-dev-process.conf')"
check "leaves the repository on its branch, with it" "feat/1-merged" "$(git -C "$PROJECT/app" branch --show-current)"
check "and its remote branch" "feat/1-merged main" "$(remotes app)"
check "keeps the change" "1" "$(grep -c 'in progress' "$PROJECT/app/.ai-dev-process.conf")"
check "an untracked file does not count, and stays" "main yes" "$(branches data) $([ -f "$PROJECT/data/untracked.txt" ] && echo yes)"

echo "main cannot be fast-forwarded"
setup c
git -C "$PROJECT/app" commit -q --allow-empty -m "on main by accident"
git clone -q "$GH_STATE/app.git" "$WORK/c/other" 2>/dev/null
git -C "$WORK/c/other" commit -q --allow-empty -m "merged work"; git -C "$WORK/c/other" push -q origin main 2>/dev/null
branch data feat/1-merged closed "$MERGED"
out="$(run)"; code=$?
check "fails at the end" "1" "$code"
check "names the step" "yes" "$(has 'git merge --ff-only failed')"
check "keeps the commit" "on main by accident" "$(git -C "$PROJECT/app" log -1 --format=%s)"
check "still cleans the other repository" "main" "$(branches data)"

echo "the files in the project folder"
setup d
echo closed > "$GH_STATE/app.44"; echo open > "$GH_STATE/app.45"
echo closed > "$GH_STATE/app.46"; echo open > "$GH_STATE/data.46"
echo closed > "$GH_STATE/app.2026"; echo closed > "$GH_STATE/app.3"
cd "$PROJECT"
touch pr-44-body.md issue-44-body.md comment-44-review.md pr-45-body.md pr-46-body.md pr-99-body.md
touch issue-export-body.md create-export.sh refine-2026-12-28.sh plan-003.sh evidence-003.md
touch todo.md pr-44-notes.txt notes-44-body.md
mkdir plan-old.sh
touch -t 202601010000 create-export.sh
cd /
out="$(run)"; code=$?
check "succeeds" "0" "$code"
check "removes what carries a closed number" "3" "$(grep -c '^removed  .*-44-.*: #44 is closed$' <<<"$out")"
check "keeps that of an open one" "yes" "$(has 'left     pr-45-body.md')"
check "keeps one that is closed here and open there" "yes" "$(has 'left     pr-46-body.md')"
check "keeps one whose number nobody has" "yes" "$(has 'left     pr-99-body.md')"
check "a date or an iteration is no issue number" "yes yes" "$(has 'left     refine-2026-12-28.sh') $(has 'left     plan-003.sh')"
check "gives the age" "1" "$(grep -cE '^left     create-export.sh, [0-9]{2,} days old$' <<<"$out")"
check "says how to remove the rest" "yes" "$(has '--content')"
check "does not name a file it does not know" "no" "$(has 'todo.md')"
out="$(run --content)"; code=$?
check "--content: succeeds" "0" "$code"
check "--content: removes the listed ones and nothing else" "app data notes-44-body.md plan-old.sh pr-44-notes.txt todo.md" \
  "$(ls "$PROJECT" | tr '\n' ' ' | sed 's/ $//')"

echo "gh fails"
setup e
branch app feat/1-merged closed "$MERGED"
touch "$PROJECT/pr-44-body.md"
out="$(GH_FAIL=/pulls run)"; code=$?
check "at the pull requests: fails" "1" "$code"
check "at the pull requests: names the step" "yes" "$(has 'gh api pulls failed')"
check "at the pull requests: keeps the branch" "feat/1-merged main" "$(branches app)"
out="$(GH_FAIL=/issues/ run --content)"; code=$?
check "at an issue: fails" "1" "$code"
check "at an issue: names the step" "yes" "$(has 'gh api issue failed: could not read #44 in o/app')"
check "at an issue: keeps the file, even with --content" "yes" "$([ -f "$PROJECT/pr-44-body.md" ] && echo yes)"

out="$(run --all)"; check "an unknown option fails" "1" "$?"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
