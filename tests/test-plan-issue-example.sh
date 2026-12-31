#!/usr/bin/env bash
# Run the script that plan-issue gives as its example, as it stands in the
# skill, with a repository in a temporary project folder and a stand-in for gh.
# An example is copied as it is, so it is tested like a script. Also: what the
# skill appends of the idea's own text does not mislead the check whether an
# issue is ready. Writes nothing to GitHub.
#
#   bash tests/test-plan-issue-example.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$SRC/plugins/ai-dev-process/skills/plan-issue/SKILL.md"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO

# The stand-in: the created issues are the lines number|title|label|milestone of
# $GH_STATE/issues; each change of issue 44 is a line of $GH_STATE/edits.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
S="$GH_STATE"
argval() { local k="$1"; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { echo "$2"; return; }; shift; done; }
if [ "$1 $2" = "${GH_FAIL:-}" ]; then echo "stand-in refused: $*" >&2; exit 1; fi
case "$1 $2" in
  "api repos/o/app/milestones?"*) echo "[{\"title\": \"003 Export\", \"state\": \"${MILESTONE:-open}\"}]" ;;
  "issue list") jq -Rn '[inputs | split("|") | {number: (.[0] | tonumber), title: .[1], url: "https://github.com/o/app/issues/\(.[0])"}]' "$S/issues" ;;
  "issue edit")
    body="$(argval --body-file "$@")"
    echo "$3|$(argval --title "$@")|${body:+$(cat "$body")}|-$(argval --remove-label "$@")|+$(argval --add-label "$@")|$(argval --milestone "$@")" >> "$S/edits" ;;
  "issue create")
    n=$((50 + $(wc -l < "$S/issues")))
    echo "$n|$(argval --title "$@")|$(argval --label "$@")|$(argval --milestone "$@")" >> "$S/issues"
    echo "https://github.com/o/app/issues/$n" ;;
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

setup() {              # setup <name>: a project folder with the script and its bodies
  PROJECT="$WORK/$1/My Project"
  export GH_STATE="$WORK/$1/github"
  mkdir -p "$PROJECT/app/scripts/process" "$GH_STATE"
  : > "$GH_STATE/issues"; : > "$GH_STATE/edits"
  git init -q -b main "$PROJECT/app"
  git -C "$PROJECT/app" remote add origin https://github.com/o/app.git
  cp "$SRC/kit/common/scripts/process/gh-issues.sh" "$PROJECT/app/scripts/process/"
  sed 's|<repository>|app|' "$WORK/example.sh" > "$PROJECT/plan-issue-44.sh"
  echo "The export." > "$PROJECT/issue-44-body.md"
  echo "The columns." > "$PROJECT/issue-export-columns-body.md"
  echo "Two users." > "$PROJECT/issue-try-export-body.md"
}
files() { find "$PROJECT" -maxdepth 1 -type f | wc -l | tr -d ' '; }
run() { ( cd / && bash "$PROJECT/plan-issue-44.sh" ) 2>&1; }

echo "the example in the skill"
awk '/^```bash$/ { block = ""; on = 1; next }
     /^```$/ { if (on && block ~ /handover_done/) printf "%s", block; on = 0; next }
     on { block = block $0 "\n" }' "$SKILL" > "$WORK/example.sh"
check "is found, once" "1" "$(grep -c '^#!/usr/bin/env bash' "$WORK/example.sh")"
bash -n "$WORK/example.sh"; check "parses" "0" "$?"

echo "it runs"
setup good
out="$(run)"; code=$?
check "succeeds" "0" "$code"
[ "$code" -eq 0 ] || echo "$out"
check "the idea gets its title, text and type, then its milestone" \
  "44|Export the report as CSV|The export.|-idea|+type:feature| 44|||-|+|003 Export " "$(tr '\n' ' ' < "$GH_STATE/edits")"
check "the second part is created, with type and milestone" \
  "50|Choose the columns of the export|type:feature|003 Export" "$(head -n 1 "$GH_STATE/issues")"
check "the step that changes no file gets both labels" \
  "51|Try the export with two users|type:chore,maintainer|003 Export" "$(sed 1d "$GH_STATE/issues")"
check "removes the script and its files" "0" "$(files)"

echo "it fails in the middle, and is run again"
setup again
out="$(GH_FAIL="issue create" run)"; code=$?
check "fails" "1" "$code"
check "leaves the script and its files" "4" "$(files)"
run >/dev/null
echo "The export." > "$PROJECT/issue-44-body.md"; echo "The columns." > "$PROJECT/issue-export-columns-body.md"
echo "Two users." > "$PROJECT/issue-try-export-body.md"
sed 's|<repository>|app|' "$WORK/example.sh" > "$PROJECT/plan-issue-44.sh"
run >/dev/null
check "each new issue exists once" "2" "$(wc -l < "$GH_STATE/issues" | tr -d ' ')"
check "removes the script and its files" "0" "$(files)"

echo "the milestone is closed"
setup closed
out="$(MILESTONE=closed run)"; code=$?
check "fails" "1" "$code"
check "before anything was changed" "0" "$(cat "$GH_STATE/edits" "$GH_STATE/issues" | wc -l | tr -d ' ')"
check "leaves the script and its files" "4" "$(files)"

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
