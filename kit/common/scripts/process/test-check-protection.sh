#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise check-protection.sh in temporary project folders with a stand-in
# for gh. Asks GitHub nothing.
#
#   bash scripts/process/test-check-protection.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO

# The stand-in: rules and rulesets of a repository are files under $FIXTURES,
# named <owner>_<repo>.rules and .rulesets. A file .error holds the message
# and status gh prints when it fails; without any file, GitHub knows no such
# repository.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
[ "$1" = "api" ] && [ "$#" -eq 2 ] || { echo "unexpected gh call: $*" >&2; exit 2; }
path="${2%%\?*}"; path="${path#repos/}"
repo="$(cut -d/ -f1,2 <<<"$path" | tr / _)"
case "$path" in
  */rules/branches/main) kind=rules ;;
  */rulesets) kind=rulesets ;;
  *) echo "unexpected gh call: $*" >&2; exit 2 ;;
esac
if [ -f "$FIXTURES/$repo.error" ]; then echo "gh: $(cat "$FIXTURES/$repo.error")" >&2; exit 1; fi
cat "$FIXTURES/$repo.$kind" 2>/dev/null || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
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

PR='{"type": "pull_request"}'
CI='{"type": "required_status_checks", "parameters": {"required_status_checks": [{"context": "CI passed"}]}}'
OTHER_CI='{"type": "required_status_checks", "parameters": {"required_status_checks": [{"context": "Lint"}]}}'
FORCE='{"type": "non_fast_forward"}'
NO_PLAN='Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)'

# setup <name>: a project folder with the home repository o/home and the
# member o/code, neither known to the stand-in yet.
setup() {
  local repo
  PROJECT="$WORK/$1/project"
  export FIXTURES="$WORK/$1/github"
  mkdir -p "$PROJECT" "$FIXTURES"
  for repo in home code; do
    git init -q -b main "$PROJECT/$repo"
    git -C "$PROJECT/$repo" remote add origin "https://github.com/o/$repo.git"
    mkdir -p "$PROJECT/$repo/scripts/process"
    cp "$HERE/check-protection.sh" "$HERE/gh-issues.sh" "$PROJECT/$repo/scripts/process/"
    printf 'home_repo=o/home\nmember_repos=o/code\n' > "$PROJECT/$repo/.ai-dev-process.conf"
    echo "# Working agreements" > "$PROJECT/$repo/CLAUDE.md"
  done
  echo "role home" > "$PROJECT/home/.ai-dev-process.lock"
  echo "role member" > "$PROJECT/code/.ai-dev-process.lock"
}
rules() { echo "[$2]" > "$FIXTURES/o_$1.rules"; echo "[${3:-}]" > "$FIXTURES/o_$1.rulesets"; }
run() { ( cd "$PROJECT/$1" && bash scripts/process/check-protection.sh ) 2>&1; }

echo "every repository has all rules"
setup a
rules home "$PR, $CI, $FORCE"
rules code "$PR, $CI, $FORCE"
out="$(run home)"; code=$?
check "succeeds" "0" "$code"
check "names the home repository" "yes" "$(has 'o/home: protected')"
check "names the member" "yes" "$(has 'o/code: protected')"

echo "one rule missing"
setup b
rules home "$PR, $CI, $FORCE"
rules code "$PR, $CI"
out="$(run home)"; code=$?
check "fails" "1" "$code"
check "names the missing force push rule" "yes" "$(has 'o/code: not protected; missing: block force pushes')"
check "still reports the other repository" "yes" "$(has 'o/home: protected')"
check "says where to set it" "yes" "$(has 'Settings → Rules → Rulesets')"
rules code "$CI, $FORCE"
out="$(run home)"
check "names the missing pull request rule" "yes" "$(has 'missing: require a pull request')"
rules code "$PR, $OTHER_CI, $FORCE"
out="$(run home)"
check "another required check is not CI passed" "yes" "$(has 'missing: require the check CI passed')"

echo "no rules at all"
setup c
rules home "$PR, $CI, $FORCE"
rules code ""
out="$(run home)"; code=$?
check "fails" "1" "$code"
check "says so" "yes" "$(has 'o/code: not protected; no rules apply to main')"
check "speaks of no disabled ruleset" "no" "$(has 'disabled')"

echo "a ruleset that is disabled"
rules code "" '{"name": "main", "target": "branch", "enforcement": "disabled"}'
out="$(run home)"; code=$?
check "fails" "1" "$code"
check "says it is disabled" "yes" "$(has 'the ruleset "main" is disabled')"

echo "not possible on this plan"
setup d
rules home "$PR, $CI, $FORCE"
echo "$NO_PLAN" > "$FIXTURES/o_code.error"
out="$(run home)"; code=$?
check "fails while no deviation is recorded" "1" "$code"
check "says so" "yes" "$(has 'o/code: not possible on this plan (403)')"
check "prints the deviation" "yes" "$(has '- **`main` of `o/code` is not protected on GitHub.**')"
check "names the hook" "yes" "$(has 'core.hooksPath')"
check "does not send to the settings, which cannot help" "no" "$(has 'Settings → Rules')"

echo "the printed deviation, recorded in the home repository"
sed -n '/^- \*\*/,$p' <<<"$out" >> "$PROJECT/home/CLAUDE.md"
out="$(run home)"; code=$?
check "succeeds" "0" "$code"
check "says it is recorded" "yes" "$(has 'recorded as a deviation')"
check "does not print the text again" "no" "$(has '- **`main`')"
out="$(run code)"; code=$?
check "read from a member too" "0" "$code"
sed -i.bak 's/ is not protected/\
  is not protected/' "$PROJECT/home/CLAUDE.md"
out="$(run home)"; check "recognised when the sentence is wrapped" "0" "$?"
echo "$NO_PLAN" > "$FIXTURES/o_home.error"
out="$(run home)"; code=$?
check "a deviation counts only for the repository it names" "1" "$code"
check "prints the text for the other one only" "1" "$(grep -c '^- \*\*' <<<"$out")"

echo "a member without the home repository beside it"
rm -rf "$PROJECT/home"
out="$(run code)"; code=$?
check "fails" "1" "$code"
check "says that no deviation can be read" "yes" "$(has 'no ../home/CLAUDE.md here')"

echo "a missing ruleset recorded as a deviation"
setup e
rules home "$PR, $CI, $FORCE"
rules code ""
echo '- **`main` of `o/code` is not protected on GitHub.** It is an archive.' >> "$PROJECT/home/CLAUDE.md"
out="$(run home)"; code=$?
check "succeeds" "0" "$code"
check "still says that it is not protected" "yes" "$(has 'o/code: not protected; no rules apply to main; recorded')"

echo "gh fails for another reason"
setup f
rules home "$PR, $CI, $FORCE"
out="$(run home)"; code=$?
check "a repository GitHub does not show: fails" "1" "$code"
check "names the step and the repository" "yes" "$(has 'gh api rules failed for o/code: gh: Not Found')"
echo "API rate limit exceeded (HTTP 403)" > "$FIXTURES/o_code.error"
out="$(run home)"; code=$?
check "a 403 that is not the plan: fails" "1" "$code"
check "is not taken for the plan" "no" "$(has 'not possible on this plan')"
rm "$FIXTURES/o_code.error"
echo '{"message": "odd"}' > "$FIXTURES/o_code.rules"
out="$(run home)"; code=$?
check "an answer that is no list: fails" "1" "$code"
check "names the step" "yes" "$(has 'reading the rules failed for o/code')"

echo "without a conf"
setup g
rm "$PROJECT/home/.ai-dev-process.conf"
rules home "$PR, $CI, $FORCE"
out="$(run home)"; code=$?
check "checks the repository it runs in" "0" "$code"
check "and no other" "no" "$(has 'o/code')"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
