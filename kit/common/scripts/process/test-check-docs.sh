#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise check-docs.sh with real git repositories in a temporary directory.
#
#   bash scripts/process/test-check-docs.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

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

# setup <name>: a repository with a complete index, on a branch from main
setup() {
  REPO="$WORK/$1"
  git init -q -b main "$REPO"
  mkdir -p "$REPO/scripts/process" "$REPO/docs/adr" "$REPO/docs/domain" "$REPO/src/session/deep" "$REPO/src/store"
  cp "$HERE/check-docs.sh" "$REPO/scripts/process/"
  for f in architecture runtime data domain/rules adr/README adr/0001-first; do echo "# $f" > "$REPO/docs/$f.md"; done
  echo x > "$REPO/docs/picture.svg"
  for f in session/turn session/deep/cancel store/save other; do echo 1 > "$REPO/src/$f.py"; done
  cat > "$REPO/docs/README.md" <<'INDEX'
# Documents

| Term | Meaning |
| --- | --- |
| Turn | one step, see `src/session/**` |

| Document | Answers | Read and update it when you touch |
| --- | --- | --- |
| [architecture.md](architecture.md) | the parts | a component boundary |
| [How it runs](runtime.md) | what happens when it runs | `src/session/**` |
| `data.md` | what is stored | `src/store/`, `schemas/**` |
| [domain/rules.md](domain/rules.md) | the domain | the rules |
| [adr/](adr/) | why a choice was made | a decision |
| [Vision](https://example.com/vision.md) | in the home repository | the purpose |

<!-- one line -->
<!-- For example:
| [example.md](example.md) | a row in a comment | `src/**` |
-->
INDEX
  git -C "$REPO" add -A; git -C "$REPO" commit -q -m init
  git -C "$REPO" switch -q -c feat/1-x
}
run() { ( cd "$REPO" && bash scripts/process/check-docs.sh "$@" ) 2>&1; }

echo "a complete index"
setup a
out="$(run)"; code=$?
check "passes" "0" "$code"
check "counts the documents, not the picture" "docs/README.md: all 6 documents have a row" "$out"

echo "a document missing from the index"
echo "# new" > "$REPO/docs/events.md"
out="$(run)"; code=$?
check "fails, before it is even committed" "1" "$code"
check "names it" "missing  docs/events.md has no row in docs/README.md" "$out"
rm "$REPO/docs/events.md"
echo "# new" > "$REPO/docs/domain/events.md"
out="$(run)"
check "names one in a folder without a row of its own" "missing  docs/domain/events.md has no row in docs/README.md" "$out"
rm "$REPO/docs/domain/events.md"
echo "# new" > "$REPO/docs/adr/0002-second.md"
out="$(run)"; check "a file in a folder that has a row needs none" "0" "$?"

echo "a row without a file"
rm "$REPO/docs/data.md"
out="$(run)"; code=$?
check "fails" "1" "$code"
check "names it" "nowhere  docs/README.md has a row for data.md, which does not exist" "$out"
rm -r "$REPO/docs/adr"
out="$(run)"
check "names a folder too" "yes" "$(has 'a row for adr/, which does not exist')"

echo "the changelog"
setup c
log() { printf '%b' "$1" > "$REPO/docs/changelog.md"; out="$(run)"; code=$?; }
sed 's/^| `data.md`/| `changelog.md` | what changed | every feature |\
&/' "$REPO/docs/README.md" > "$REPO/tmp" && mv "$REPO/tmp" "$REPO/docs/README.md"
GOOD='- 2026-12-28 · #44 · feature · The report can be exported as CSV.\n- 2026-12-27 · #41 · bug · No empty rows.\n'
log "# Changelog\n\nWhat changed.\n\n<!-- For example:\n\n## 002\n- a line\n-->\n\n## 003 Export\n\n$GOOD\n## 002 Import\n\n- 2026-11-02 · #9 · chore · Starts faster.\n"
check "lines in the format pass" "0" "$code"
log "# Changelog\n\nNothing yet.\n"
check "one without a heading passes" "0" "$code"
log "# Changelog\n\n## 003 Export\n\n$GOOD- CSV export\n"
check "a line without the format fails" "1" "$code"
check "and is named with its number" "format   docs/changelog.md:7: - CSV export" "$out"
bad=0
for line in '- 28.12.2026 · #44 · feature · A.' '- 2026-12-28 · 44 · feature · A.' '- 2026-12-28 · #44 · improvement · A.' \
  '- 2026-12-28 · #44 · feature ·' '- 2026-12-28 - #44 - feature - A.' '  wrapped onto a second line' '### Added'; do
  log "# Changelog\n\n## 003 Export\n\n$GOOD$line\n"
  [ "$code" -eq 1 ] && bad=$((bad + 1))
done
check "a wrong date, issue, type, separator, no sentence, a second line and a subheading fail" "7" "$bad"

echo "the feature specs"
setup d
specs="$REPO/docs/feature-specs"
TEMPLATE="$HERE/../../docs/feature-specs/TEMPLATE.md"
mkdir "$specs"
cp "$TEMPLATE" "$specs/"
sed 's/^| `data.md`/| [feature-specs\/](feature-specs\/) | what was planned | a feature or bug |\
&/' "$REPO/docs/README.md" > "$REPO/tmp" && mv "$REPO/tmp" "$REPO/docs/README.md"
out="$(run)"; check "the template alone passes" "0" "$?"
GOOD=003-44-2026-12-28-export-csv.md
spec() {               # spec <name> [sed script]: a spec made from the template, and the check
  rm -rf "${specs:?}"
  mkdir -p "$(dirname "$specs/$1")"
  cp "$TEMPLATE" "$specs/"
  sed -e "${2:-}" "$TEMPLATE" > "$specs/$1"
  out="$(run)"; code=$?
}
spec "$GOOD"
check "one with every section passes" "0" "$code"
passed=0
for name in 002b-7-2026-12-28-x.md 0.5.0-47-2026-12-28-start-issue.md 003-44-2026-12-28-csv-2.md; do
  spec "$name"; [ "$code" -eq 0 ] && passed=$((passed + 1))
done
check "an iteration with a letter, a version and a number in the name pass" "3" "$passed"
bad=0
for name in 44-2026-12-28-export-csv.md 003-2026-12-28-export-csv.md 003-44-export-csv.md 003-44-2026-12-28.md \
  003-44-28.12.2026-export.md 003-44-2026-12-28-Export.md 003-44-2026-12-28-export_csv.md 003/44-2026-12-28-export.md export-csv.md; do
  spec "$name"; [ "$code" -eq 1 ] && bad=$((bad + 1))
done
check "no iteration, issue, date or name, another date, capitals, an underscore and a subfolder fail" "9" "$bad"
spec export-csv.md
check "the name is named" "name     docs/feature-specs/export-csv.md is not <iteration>-<issue>-<yyyy-mm-dd>-<short-name>.md" "$out"
missed=0
for section in Requirements Constraints 'Task groups' Validation Documentation 'Changes after approval'; do
  spec "$GOOD" "/^## $section\$/d"
  [ "$code" -eq 1 ] && [ "$out" = "section  docs/feature-specs/$GOOD has no \"## $section\"" ] && missed=$((missed + 1))
done
check "each missing section fails and is named" "6" "$missed"
spec "$GOOD" 's/^## Validation$/### Validation/'
check "a heading of another level is not the section" "1" "$code"
spec "$GOOD"
{ sed '/^## Validation$/d' "$specs/TEMPLATE.md"; printf '%s\n' '````md' '```' '## Validation' '```' '````'; } > "$specs/$GOOD"
out="$(run)"; check "nor is one inside a code block" "1" "$?"
{ printf '%s\n' '~~~' '```' '~~~' '```bash' 'echo' '```'; cat "$specs/TEMPLATE.md"; } > "$specs/$GOOD"
out="$(run)"; check "code blocks before the sections do not hide them" "0" "$?"
sed 's/$/\r/' "$specs/TEMPLATE.md" > "$specs/$GOOD"
out="$(run)"; check "Windows line ends pass" "0" "$?"
rm "$specs/TEMPLATE.md"
out="$(run)"; code=$?
check "specs without the template: fails" "1" "$code"
check "and says so" "yes" "$(has 'reading docs/feature-specs/TEMPLATE.md failed')"

echo "--changed"
setup b
out="$(run --changed)"; code=$?
check "nothing touched: succeeds" "0" "$code"
check "nothing touched: says so" "No document is behind by the paths in docs/README.md." "$out"
echo 2 > "$REPO/src/session/deep/cancel.py"
git -C "$REPO" commit -q -am "feat: cancel"
echo 2 > "$REPO/src/session/new.py"
echo 2 > "$REPO/src/other.py"
out="$(run --changed)"; code=$?
check "an affected document: still succeeds" "0" "$code"
check "is listed, with a file and how many more" "1" "$(grep -c '^unchanged  docs/runtime.md, but this branch touches src/session/deep/cancel.py and 1 more$' <<<"$out")"
check "an unaffected document is not" "no" "$(has 'data.md')"
check "nor one whose row holds words only" "no" "$(has 'architecture.md')"
echo "The turn can be cancelled." >> "$REPO/docs/runtime.md"
out="$(run --changed)"
check "changed with the code, it is not listed" "no" "$(has 'runtime.md')"
git -C "$REPO" rm -q src/store/save.py
out="$(run --changed)"
check "a deleted file and a folder path count too" "1" "$(grep -c '^unchanged  docs/data.md, but this branch touches src/store/save.py$' <<<"$out")"
git -C "$REPO" branch -m main trunk
out="$(run --changed)"; code=$?
check "without a main to compare with: fails" "1" "$code"
check "and names the step" "yes" "$(has 'git merge-base failed')"

echo "no index, wrong arguments"
out="$(run --all)"; check "an unknown option fails" "1" "$?"
rm "$REPO/docs/README.md"
out="$(run)"; code=$?
check "no index: fails" "1" "$code"
check "no index: says so" "yes" "$(has 'No docs/README.md')"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
