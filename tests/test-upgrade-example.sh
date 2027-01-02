#!/usr/bin/env bash
# Run the upgrade script that adopt-process gives as its example, as it stands
# in the skill, with real repositories in a temporary project folder and a
# stand-in for gh. An example is copied as it is, so it is tested like a
# script. Writes nothing to GitHub.
#
#   bash tests/test-upgrade-example.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$SRC/plugins/ai-dev-process/skills/adopt-process/SKILL.md"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# The issues are kept by the stand-in of the kit (stand-in-gh.sh). Labels and pull
# requests are files here: o_code.labels and o_code.pr under $GH_STATE. GH_STOP is a
# call and its repository, such as "pr create o/code", that fails.
mkdir -p "$WORK/bin"
export STAND_IN="$SRC/kit/common/scripts/process/stand-in-gh.sh"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
S="$GH_STATE"
argval() { local k="$1"; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { echo "$2"; return; }; shift; done; }
f="$S/$(tr / _ <<<"${GH_REPO:-none}")"
case "$1" in api|issue) exec bash "$STAND_IN" "$@" ;; esac
echo "$1 $2|${GH_REPO:-}|$*" >> "$S/calls"
if [ -n "${GH_STOP:-}" ] && [ "$1 $2 ${GH_REPO:-}" = "$GH_STOP" ]; then echo "stand-in refused: $*" >&2; exit 1; fi
case "$1 $2" in
  "label list") if [ -f "$f.labels" ]; then cat "$f.labels"; else echo idea; fi ;;
  "label create") [ -f "$f.labels" ] || echo idea > "$f.labels"; echo "$3" >> "$f.labels" ;;
  "pr list") if [ -f "$f.pr" ]; then echo 40; fi ;;
  "pr create") { argval --head "$@"; cat; } > "$f.pr" ;;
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
calls() { grep -c "^$1|" "$GH_STATE/calls"; }
text() { jq -r --arg i "$1" '.[] | select("\(.repo)#\(.number)" == $i) | .body' "$GH_STATE/issues.json"; }
links() { text "$1" | sed -n '/^<!-- linked issues -->$/,$p' | grep '^- ' | tr '\n' ' '; }
have() { bash "$STAND_IN" stand-in add "$@"; }
# The iteration in the first repository, as planned: one issue and the retro. And in
# each repository an issue before the number the next one gets.


# setup <name> <first issue number>:<repo> ...: the project folder, with every
# repository on the provisional branch, and the script from the skill
setup() {
  local pair repo names=""
  PROJECT="$WORK/$1/My Project"
  export GH_STATE="$WORK/$1/github"
  mkdir -p "$PROJECT" "$GH_STATE"
  : > "$GH_STATE/calls"
  shift
  for pair in "$@"; do
    repo="${pair#*:}"; names="$names $repo"
    have "o/$repo" "$((${pair%%:*} - 1))" "An earlier one" type:feature closed
    # A push goes to a bare repository, while the remote reads as GitHub's
    git init -q --bare -b main "$GH_STATE/$repo.git"
    git init -q -b main "$PROJECT/$repo"
    git -C "$PROJECT/$repo" remote add origin "https://github.com/o/$repo.git"
    git -C "$PROJECT/$repo" remote set-url --push origin "$GH_STATE/$repo.git"
    git -C "$PROJECT/$repo" commit -q --allow-empty -m init
    git -C "$PROJECT/$repo" switch -q -c "chore/ai-dev-process-$VERSION"
    mkdir -p "$PROJECT/$repo/scripts/process"
    cp "$SRC/kit/common/scripts/process/gh-issues.sh" "$SRC/kit/common/scripts/process/setup-labels.sh" "$PROJECT/$repo/scripts/process/"
    git -C "$PROJECT/$repo" add -A; git -C "$PROJECT/$repo" commit -q -m "chore: upgrade"
  done
  home="o/${names%% *}"; [ "$home" != o/ ] || home="o/$(cut -d' ' -f2 <<<"$names")"
  have "$home" 2 "004 Session journal" iteration
  have "$home" 3 "Write the journal" type:feature open "$home#2"
  have "$home" 4 "004 Session journal: retro" type:chore,retro open "$home#2"
  for repo in $names; do
    printf 'home_repo=%s\nmember_repos=%s\n' "$home" "$(for r in $names; do [ "o/$r" = "$home" ] || printf 'o/%s ' "$r"; done)" > "$PROJECT/$repo/.ai-dev-process.conf"
  done
  sed "s/^REPOS=.*/REPOS=\"${names# }\"/" "$WORK/example.sh" > "$PROJECT/upgrade.sh"
  echo "Upgrade." > "$PROJECT/issue-upgrade-$VERSION-body.md"
  echo "Closes #ISSUE_NUMBER" > "$PROJECT/pr-upgrade-$VERSION-body.md"
}
files() { find "$PROJECT" -maxdepth 1 -type f | wc -l | tr -d ' '; }
run() { ( cd / && bash "$PROJECT/upgrade.sh" ) 2>&1; }

echo "the example in the skill"
awk '/^   ```bash$/ { block = ""; on = 1; next }
     /^   ```$/ { if (on && block ~ /link_issues/) printf "%s", block; on = 0; next }
     on { sub(/^   /, ""); block = block $0 "\n" }' "$SKILL" > "$WORK/example.sh"
check "is found, once" "1" "$(grep -c '^#!/usr/bin/env bash' "$WORK/example.sh")"
bash -n "$WORK/example.sh"; check "parses" "0" "$?"
VERSION="$(sed -n 's/^VERSION=//p' "$WORK/example.sh")"

echo "three repositories"
setup three 17:home 5:code 30:data
out="$(GH_STOP="pr create o/code" run)"; code=$?
check "a failure in the middle: fails" "1" "$code"
check "a failure in the middle: leaves the script and its files" "3" "$(files)"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "the home issue names the two others" "- o/code#5 - o/data#30 " "$(links o/home#17)"
check "the first member's names the two others" "- o/home#17 - o/data#30 " "$(links o/code#5)"
check "the second member's names the two others" "- o/home#17 - o/code#5 " "$(links o/data#30)"
check "every issue is linked before the first pull request" "yes" \
  "$([ "$(grep -n '^api edit issue' "$GH_STATE/calls" | tail -1 | cut -d: -f1)" -lt "$(grep -n '^pr create' "$GH_STATE/calls" | head -1 | cut -d: -f1)" ] && echo yes || echo no)"
for pair in 17:home 5:code 30:data; do
  repo="${pair#*:}"; n="${pair%%:*}"; branch="chore/$n-ai-dev-process-$VERSION"
  check "$repo: the branch carries its own issue's number" "$branch" "$(git -C "$PROJECT/$repo" branch --show-current)"
  check "$repo: it is pushed" "1" "$(git -C "$GH_STATE/$repo.git" branch --list "$branch" | wc -l | tr -d ' ')"
  check "$repo: its pull request closes that issue" "$branch Closes #$n " "$(tr '\n' ' ' < "$GH_STATE/o_$repo.pr" 2>/dev/null)"
done
check "every repository has the new label, once" "1 1 1" \
  "$(for r in home code data; do grep -cx maintainer "$GH_STATE/o_$r.labels"; done | tr '\n' ' ' | sed 's/ $//')"
check "a label that was there is left alone" "0" "$(grep -cE '^label (create|edit)[|][^|]*[|]label (create|edit) idea ' "$GH_STATE/calls")"
check "the second run created no second issue" "3" "$(calls 'issue create')"
check "the second run wrote no links" "3" "$(calls 'api edit issue')"
check "they come first in the iteration, in the order of the repositories, and the retro last" "o/home#17 o/code#5 o/data#30 o/home#3 o/home#4" \
  "$(bash "$STAND_IN" stand-in show | sed -n 's/^  \([^ ]*\) .*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
check "the second run opened only the missing pull requests" "1 2 1" \
  "$(for r in home code data; do grep -c "^pr create|o/$r|" "$GH_STATE/calls"; done | tr '\n' ' ' | sed 's/ $//')"
check "removes the script and its files" "0" "$(files)"

echo "documents to sort in one of two repositories"
setup sorting 17:home 5:code
echo "Sort these." > "$PROJECT/issue-documents-code-body.md"
out="$(GH_STOP="pr create o/code" run)"
check "not before the pull requests exist" "2 4" "$(calls 'issue create') $(files)"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "one issue there, in no iteration" "o/code#6 docs: sort the documents [type:chore]" "$(bash "$STAND_IN" stand-in show | grep '^o/code#[^4]')"
check "with the drafted body" "Sort these." "$(text 'o/code#6')"
check "and none in the other" "0" "$(bash "$STAND_IN" stand-in show | grep -c '^o/home.*sort the documents')"
check "removes the script and its files" "0" "$(files)"

echo "from before 0.6.0, with milestones"
setup milestones 17:home 5:code
# The plan as it was: milestones, and no iteration issue
jq 'map(select(.number != 2 and .number != 4)) | map(.children = [])' "$GH_STATE/issues.json" > "$GH_STATE/new" && mv "$GH_STATE/new" "$GH_STATE/issues.json"
have o/code 2 "Show the journal" type:feature
bash "$STAND_IN" stand-in milestone o/home 1 "004 Session journal" open $'A journal is kept.\n\n- o/code#2\n- #3' 3
bash "$STAND_IN" stand-in milestone o/code 1 "004 Session journal" open "" 2
cp "$SRC/milestones-to-iterations.sh" "$PROJECT/"
out="$(GH_STOP="pr create o/code" run)"
check "a failure behind it: leaves everything in place" "4" "$(files)"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "one iteration, the upgrade first, then the order of before, the retro last" \
  "004 Session journal: upgrade upgrade o/code#2 o/home#3 retro" \
  "$(bash "$STAND_IN" stand-in show | sed -n 's/^o\/home#[0-9]* \(004 Session journal\) .*/\1:/p; s/^  .* chore: upgrade .*/upgrade/p; s/^  .*: retro .*/retro/p; s/^  \(o[^ ]*\) [SW].*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
check "both milestones are closed" "2" "$(bash "$STAND_IN" stand-in show | grep -c '^milestone .* closed$')"
check "removes the scripts and their files" "0" "$(files)"

echo "one repository"
setup one 8:app
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "links nothing" "Upgrade." "$(text 'o/app#8')"
check "its pull request closes its issue" "chore/8-ai-dev-process-$VERSION Closes #8 " "$(tr '\n' ' ' < "$GH_STATE/o_app.pr" 2>/dev/null)"
check "removes the script and its files" "0" "$(files)"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
