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

# The stand-in: the issues of o/code are the lines of o_code.issue
# (number|title|milestone) under $GH_STATE; the text of the first is o_code.body,
# that of a later one o_code.body.<number>. Each repository counts from a number of its own.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
S="$GH_STATE"
argval() { local k="$1"; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { echo "$2"; return; }; shift; done; }
echo "$1 $2|${GH_REPO:-}|$*" >> "$S/calls"
f="$S/$(tr / _ <<<"${GH_REPO:-none}")"
if [ -n "${GH_FAIL:-}" ] && [ "$1 $2 ${GH_REPO:-}" = "$GH_FAIL" ]; then echo "stand-in refused: $*" >&2; exit 1; fi
if [ "$1" = "api" ]; then
  for path in "$@"; do case "$path" in repos/*) break ;; esac; done
  rest="${path#repos/}"; f="$S/$(cut -d/ -f1,2 <<<"$rest" | tr / _)"
  case "$*" in
    *"/milestones?"*) echo '[{"title": "004 Session journal", "state": "open"}]' ;;
    "api -X PATCH repos/"*/issues/*) jq -j .body > "$f.body"; echo "${rest%%/issues*}" >> "$S/linked"; echo '{}' ;;
    "api repos/"*/issues/*) jq -Rs '{body: .}' "$f.body" ;;
    *) echo "unexpected gh call: $*" >&2; exit 2 ;;
  esac
  exit
fi
case "$1 $2" in
  "issue list")
    if [ -f "$f.issue" ]; then
      jq -Rn --arg r "$GH_REPO" '[inputs | split("|") | {number: (.[0] | tonumber), title: .[1], url: "https://github.com/\($r)/issues/\(.[0])"}]' "$f.issue"
    else echo '[]'; fi ;;
  "issue create")
    n="$(cat "$f.next")"
    if [ -f "$f.issue" ]; then body="$f.body.$n"; else body="$f.body"; fi
    echo "$n|$(argval --title "$@")|$(argval --milestone "$@")" >> "$f.issue"; argval --body "$@" > "$body"
    echo "$((n + 1))" > "$f.next"
    echo "https://github.com/$GH_REPO/issues/$n" ;;
  "issue edit") ;;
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
links() { sed -n '/^<!-- linked issues -->$/,$p' "$GH_STATE/$1.body" | grep '^- ' | tr '\n' ' '; }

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
    echo "${pair%%:*}" > "$GH_STATE/o_$repo.next"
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
out="$(GH_FAIL="pr create o/code" run)"; code=$?
check "a failure in the middle: fails" "1" "$code"
check "a failure in the middle: leaves the script and its files" "3" "$(files)"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "the home issue names the two others" "- o/code#5 - o/data#30 " "$(links o_home)"
check "the first member's names the two others" "- o/home#17 - o/data#30 " "$(links o_code)"
check "the second member's names the two others" "- o/home#17 - o/code#5 " "$(links o_data)"
check "every issue is linked before the first pull request" "yes" \
  "$([ "$(grep -n 'api -X PATCH' "$GH_STATE/calls" | tail -1 | cut -d: -f1)" -lt "$(grep -n '^pr create' "$GH_STATE/calls" | head -1 | cut -d: -f1)" ] && echo yes || echo no)"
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
check "the second run wrote no links" "3" "$(wc -l < "$GH_STATE/linked" | tr -d ' ')"
check "the second run opened only the missing pull requests" "1 2 1" \
  "$(for r in home code data; do grep -c "^pr create|o/$r|" "$GH_STATE/calls"; done | tr '\n' ' ' | sed 's/ $//')"
check "removes the script and its files" "0" "$(files)"

echo "documents to sort in one of two repositories"
setup sorting 17:home 5:code
echo "Sort these." > "$PROJECT/issue-documents-code-body.md"
out="$(GH_FAIL="pr create o/code" run)"
check "not before the pull requests exist" "2 4" "$(calls 'issue create') $(files)"
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "one issue there, in no milestone" "5|chore: upgrade ai-dev-process to $VERSION|004 Session journal 6|docs: sort the documents| " "$(tr '\n' ' ' < "$GH_STATE/o_code.issue")"
check "with the drafted body" "Sort these." "$(cat "$GH_STATE/o_code.body.6")"
check "and none in the other" "1" "$(wc -l < "$GH_STATE/o_home.issue" | tr -d ' ')"
check "removes the script and its files" "0" "$(files)"

echo "one repository"
setup one 8:app
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "links nothing" "Upgrade." "$(cat "$GH_STATE/o_app.body")"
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
