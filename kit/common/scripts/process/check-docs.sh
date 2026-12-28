#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Check the index of the project's documents, docs/README.md
# (.claude/rules/process/documentation.md). Read-only.
#
#   bash scripts/process/check-docs.sh             # runs in CI
#   bash scripts/process/check-docs.sh --changed   # before a handover
#
# Without an option it fails when a Markdown file under docs/ has no row in
# the index, when a row names a file that does not exist, when a line under
# a heading of docs/changelog.md does not have the format:
#
#   - 2026-12-28 · #44 · feature · The report can be exported as CSV.
#
# or when a feature spec (feature-specs.md) has another name than
#
#   docs/feature-specs/<iteration>-<issue>-<yyyy-mm-dd>-<short-name>.md
#
# or lacks a section of docs/feature-specs/TEMPLATE.md.
#
# --changed lists the documents whose paths this branch touched and that the
# branch did not change. That is a report, not a failure: not every change of
# the code alters what a document says. It knows only the paths in the index;
# a row that says in words when to read a document is for the reader to judge.
#
# A row is a line of a table whose first cell is the document, as a link or in
# backticks, relative to docs/. A folder, written with a slash at the end, has
# one row for everything in it. Paths are what stands in backticks in the last
# cell, relative to the top of the repository, as git globs: src/session/**

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
INDEX="docs/README.md"
# Beside this script in the kit and in a project, so both read the same one.
SPEC_TEMPLATE="$HERE/../../docs/feature-specs/TEMPLATE.md"

usage() { echo "usage: bash scripts/process/$(basename "$0") [--changed]" >&2; exit 1; }
fail() { echo "$1 failed${2:+: $2}" >&2; exit 1; }
[ "$#" -le 1 ] || usage
case "${1:-}" in ''|--changed) ;; *) usage ;; esac
[ -f "$INDEX" ] || { echo "No $INDEX: the documents of this repository have no index."; exit 1; }

# One line per row: the document, a tab, the last cell.
rows="$(awk -F'|' '
  { sub(/\r$/, "") }
  /^[ \t]*<!--/ { comment = 1 }          # an example row in a comment is none
  comment { if (/-->/) comment = 0; next }
  /^\|.*\|[ \t]*$/ {
    doc = $2; gsub(/^[ \t]+|[ \t]+$/, "", doc)
    if (doc ~ /^\[[^]]*\]\([^)]*\)$/) { sub(/^\[[^]]*\]\(/, "", doc); sub(/\)$/, "", doc) }
    else if (doc ~ /^`[^`]+`$/) gsub(/`/, "", doc)
    else next
    sub(/#.*$/, "", doc); sub(/^\.\//, "", doc)
    if (doc == "" || doc ~ /^https?:/) next
    print doc "\t" $(NF - 1)
  }' "$INDEX")" || fail "reading $INDEX"

# --- the report on this branch

if [ "${1:-}" = "--changed" ]; then
  base="$(git merge-base HEAD origin/main 2>/dev/null || git merge-base HEAD main 2>/dev/null)" \
    || fail "git merge-base" "found neither origin/main nor main to compare with"
  touched() {          # touched <pathspec>: the files changed since main, committed or not
    git -c core.quotePath=false diff --no-renames --name-only "$base" -- "$1" || return 1
    git -c core.quotePath=false ls-files --others --exclude-standard -- "$1"
  }
  behind=0
  while IFS=$'\t' read -r doc cell; do
    [ -n "$doc" ] || continue
    changed="$(touched "docs/$doc")" || fail "git diff" "for docs/$doc"
    [ -z "$changed" ] || continue
    files=""
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      found="$(touched ":(glob)$path")" || fail "git diff" "for '$path', in the row of $doc"
      [ -z "$found" ] || files="$files$found
"
    done < <(grep -o '`[^`]*`' <<<"$cell" | tr -d '`')
    [ -n "$files" ] || continue
    files="$(sed '/^$/d' <<<"$files" | sort -u)"
    more="$(( $(wc -l <<<"$files") - 1 ))"
    echo "unchanged  docs/$doc, but this branch touches $(head -n 1 <<<"$files")$([ "$more" -eq 0 ] || echo " and $more more")"
    behind=$((behind + 1))
  done <<<"$rows"
  if [ "$behind" -eq 0 ]; then
    echo "No document is behind by the paths in $INDEX."
  else
    echo
    echo "Update each of them, or say why it still holds."
  fi
  exit 0
fi

# --- the check of the index

wrong=0
while IFS=$'\t' read -r doc _; do
  [ -n "$doc" ] || continue
  case "$doc" in */) [ -d "docs/$doc" ] && continue ;; *) [ -f "docs/$doc" ] && continue ;; esac
  echo "nowhere  $INDEX has a row for $doc, which does not exist"
  wrong=$((wrong + 1))
done <<<"$rows"

has_row() {            # has_row <file, relative to docs/>
  local doc
  while IFS=$'\t' read -r doc _; do
    case "$doc" in
      '') ;;
      */) case "$1" in "$doc"*) return 0 ;; esac ;;
      *) [ "$doc" = "$1" ] && return 0 ;;
    esac
  done <<<"$rows"
  return 1
}
files="$(git -c core.quotePath=false ls-files --cached --others --exclude-standard -- docs)" || fail "git ls-files"
count=0
while IFS= read -r file; do
  case "$file" in "$INDEX"|'') continue ;; *.md) ;; *) continue ;; esac
  [ -f "$file" ] || continue           # deleted, not committed yet
  count=$((count + 1))
  has_row "${file#docs/}" && continue
  echo "missing  $file has no row in $INDEX"
  wrong=$((wrong + 1))
done <<<"$files"

# --- the lines of the changelog

if [ -f docs/changelog.md ]; then
  lines="$(awk '
    { sub(/\r$/, ""); sub(/[ \t]+$/, "") }
    /^[ \t]*<!--/ { comment = 1 }
    comment { if (/-->/) comment = 0; next }
    /^## / { heading = 1; next }
    heading && $0 != "" { print NR ": " $0 }' docs/changelog.md)" || fail "reading docs/changelog.md"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    grep -qE '^[0-9]+: - [0-9]{4}-[0-9]{2}-[0-9]{2} · #[0-9]+ · (feature|bug|chore|spike) · [^ ]' <<<"$line" && continue
    echo "format   docs/changelog.md:$line"
    wrong=$((wrong + 1))
  done <<<"$lines"
fi

# --- the feature specs

sections() {           # sections <file>: its headings, not those in code or comments
  awk '
    { sub(/\r$/, ""); sub(/[ \t]+$/, ""); text = $0; sub(/^[ \t]+/, "", text) }
    fence != "" { if (index(text, fence) == 1 && text ~ /^(`+|~+)$/) fence = ""; next }
    text ~ /^<!--/ { comment = 1 }
    comment { if (/-->/) comment = 0; next }
    text ~ /^(```|~~~)/ { match(text, /^(`+|~+)/); fence = substr(text, 1, RLENGTH); next }
    /^## / { print }' "$1"
}
required=""
while IFS= read -r file; do
  case "$file" in docs/feature-specs/TEMPLATE.md) continue ;; docs/feature-specs/*.md) ;; *) continue ;; esac
  [ -f "$file" ] || continue
  if [ -z "$required" ]; then
    required="$(sections "$SPEC_TEMPLATE")" || fail "reading docs/feature-specs/TEMPLATE.md"
    [ -n "$required" ] || fail "reading docs/feature-specs/TEMPLATE.md" "it has no sections"
  fi
  LC_ALL=C grep -qE '^[0-9][0-9a-z.]*-[0-9]+-[0-9]{4}-[0-9]{2}-[0-9]{2}(-[a-z0-9]+)+\.md$' <<<"${file#docs/feature-specs/}" || {
    echo "name     $file is not <iteration>-<issue>-<yyyy-mm-dd>-<short-name>.md"
    wrong=$((wrong + 1))
  }
  found="$(sections "$file")" || fail "reading $file"
  while IFS= read -r section; do
    grep -qxF -- "$section" <<<"$found" && continue
    echo "section  $file has no \"$section\""
    wrong=$((wrong + 1))
  done <<<"$required"
done <<<"$files"

[ "$wrong" -eq 0 ] || exit 1
echo "$INDEX: all $count documents have a row"
