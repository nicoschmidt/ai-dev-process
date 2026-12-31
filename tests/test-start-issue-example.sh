#!/usr/bin/env bash
# Run the block that start-issue gives for closing a step of the maintainer, as
# it stands in the skill, with a stand-in for gh. It must not close an issue whose
# result nobody has written down. Writes nothing to GitHub.
#
#   bash tests/test-start-issue-example.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$SRC/plugins/ai-dev-process/skills/start-issue/SKILL.md"
WORK="$(mktemp -d)"
FAILURES=0

mkdir -p "$WORK/bin" "$WORK/project"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
if [ -n "${GH_FAIL:-}" ]; then echo "stand-in refused: $*" >&2; exit 1; fi
printf '%s\n' "$*" >> "$CALLS"
STANDIN
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH" CALLS="$WORK/calls"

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
RESULT="$WORK/project/issue-44-result.md"
run() { : > "$CALLS"; out="$(cd "$WORK/project" && bash "$WORK/block.sh" 2>&1)"; }
there() { [ -f "$RESULT" ] && echo yes || echo no; }

echo "the block in the skill"
awk '/^ *```bash$/ { block = ""; on = 1; next }
     /^ *```$/ { if (on && block ~ /gh issue close/) printf "%s", block; on = 0; next }
     on { block = block $0 "\n" }' "$SKILL" | sed 's|<owner>/<repo>|o/app|' > "$WORK/block.sh"
check "is found, once" "1" "$(grep -c 'gh issue close 44 --repo o/app' "$WORK/block.sh")"
bash -n "$WORK/block.sh"; check "parses" "0" "$?"

echo "closing a step of the maintainer"
run; check "without a result: refused" "0 yes" "$(wc -l < "$CALLS" | tr -d ' ') $(grep -q 'stays open' <<<"$out" && echo yes)"
printf 'Two users tried it: both found the button\nThe file opens: _to be filled in by the maintainer_\n' > "$RESULT"
run; check "with a line still open: refused, and shows it" "0 1 yes" "$(wc -l < "$CALLS" | tr -d ' ') $(grep -c '^2:The file opens' <<<"$out") $(there)"
printf 'Two users tried it: both found the button\nThe file opens: yes, in "Numbers" & $HOME\n' > "$RESULT"
GH_FAIL=1 run; check "gh fails: the result is kept" "yes" "$(there)"
run
check "filled in: closes it, with the result as it was written" 'issue close 44 --repo o/app --comment Two users tried it: both found the button
The file opens: yes, in "Numbers" & $HOME' "$(cat "$CALLS")"
check "and removes the file" "no" "$(there)"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
