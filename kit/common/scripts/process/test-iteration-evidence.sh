#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Exercise iteration-evidence.sh with a stand-in for gh that refuses
# everything but `gh api`. Asks GitHub nothing.
#
#   bash scripts/process/test-iteration-evidence.sh

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0
unset GH_REPO
export FIXTURES="$WORK/github" CALLS="$WORK/calls"
mkdir -p "$WORK/bin" "$FIXTURES"

# The stand-in: a list is the files <path with _ for />.1, .2, … under
# $FIXTURES, one per page. Like gh, it prints the pages one after the other
# with --paginate and only the first without. A list without a file is empty.
# A call whose path contains $GH_FAIL fails.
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
key="${1%%\?*}"
case "$1" in *milestone=*) key="$key/of-milestone" ;; *labels=process*) key="$key/process" ;; *labels=idea*) key="$key/idea" ;; esac
key="$(tr / _ <<<"${key#repos/}")"
[ -f "$FIXTURES/$key.1" ] || { echo "[]"; exit 0; }
cat "$FIXTURES/$key.1"
n=2; while [ -n "$all" ] && [ -f "$FIXTURES/$key.$n" ]; do cat "$FIXTURES/$key.$n"; n=$((n + 1)); done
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
section() {            # section <repository>: its part of the evidence
  awk -v h="## $1" '$0 == h { on = 1; next } /^## / { on = 0 } on' <<<"$out"
}

REPO="$WORK/project/home"
git init -q -b main "$REPO"
git -C "$REPO" remote add origin https://github.com/o/home.git
mkdir -p "$REPO/scripts/process"
cp "$HERE/iteration-evidence.sh" "$HERE/gh-issues.sh" "$REPO/scripts/process/"
printf 'home_repo=o/home\nmember_repos=o/code\n' > "$REPO/.ai-dev-process.conf"
run() { ( cd "$REPO" && bash scripts/process/iteration-evidence.sh "$@" ) 2> "$WORK/stderr"; }

# --- o/home has the milestone, from 1 March; o/code does not
cat > "$FIXTURES/o_home_milestones.1" <<'JSON'
[{"number": 1, "title": "002 Import", "state": "closed", "created_at": "2026-02-01T10:00:00Z", "description": "Old."},
 {"number": 2, "title": "003 Export", "state": "open", "created_at": "2026-03-01T10:00:00Z", "description": "Users can take the report with them."}]
JSON
cat > "$FIXTURES/o_home_issues_of-milestone.1" <<'JSON'
[{"number": 12, "title": "Export as PDF", "state": "open", "labels": [{"name": "type:feature"}]},
 {"number": 10, "title": "Export as CSV", "state": "closed", "labels": [{"name": "type:feature"}]},
 {"number": 21, "title": "a pull request in the milestone", "state": "closed", "labels": [], "pull_request": {}}]
JSON
echo '[{"event": "labeled", "created_at": "2026-03-09T10:00:00Z"}, {"event": "milestoned", "created_at": "2026-03-01T10:09:00Z"}]' \
  > "$FIXTURES/o_home_issues_10_events.1"
echo '[{"event": "milestoned", "created_at": "2026-02-20T10:00:00Z"}, {"event": "milestoned", "created_at": "2026-03-04T10:00:00Z"}]' \
  > "$FIXTURES/o_home_issues_12_events.1"
cat > "$FIXTURES/o_home_issues_process.1" <<'JSON'
[{"number": 8, "title": "an older observation, edited since", "state": "open", "created_at": "2026-02-10T10:00:00Z", "body": ""},
 {"number": 14, "title": "Handover blocks are too long", "state": "open", "created_at": "2026-03-03T10:00:00Z", "body": "## Seen twice\r\nIn one evening."}]
JSON
cat > "$FIXTURES/o_home_issues_idea.1" <<'JSON'
[{"number": 17, "title": "Export to a printer", "state": "open", "created_at": "2026-03-04T10:00:00Z", "labels": [{"name": "idea"}], "body": "Long text."},
 {"number": 7, "title": "an older idea, edited since", "state": "open", "created_at": "2026-02-10T10:00:00Z", "labels": [{"name": "idea"}], "body": ""},
 {"number": 14, "title": "Handover blocks are too long", "state": "open", "created_at": "2026-03-03T10:00:00Z", "labels": [{"name": "process"}, {"name": "idea"}], "body": ""}]
JSON
# two pages of pull requests
cat > "$FIXTURES/o_home_pulls.1" <<'JSON'
[{"number": 22, "title": "closed without merge", "merged_at": null, "body": "", "user": {"login": "ann"}, "head": {"ref": "feat/12-pdf"}},
 {"number": 20, "title": "feat: export as CSV", "merged_at": "2026-03-02T10:00:00Z", "body": "Text.\n\nCloses #10", "user": {"login": "ann"}, "head": {"ref": "feat/10-csv"}}]
JSON
cat > "$FIXTURES/o_home_pulls.2" <<'JSON'
[{"number": 23, "title": "docs: on the second page", "merged_at": "2026-03-05T10:00:00Z", "body": null, "user": {"login": "ann"}, "head": {"ref": "docs/15-guide"}},
 {"number": 9, "title": "merged before the start", "merged_at": "2026-02-28T10:00:00Z", "body": "", "user": {"login": "ann"}, "head": {"ref": "feat/7-old"}}]
JSON
cat > "$FIXTURES/o_home_pulls_20_commits.1" <<'JSON'
[{"sha": "aaaaaaaaaa", "author": {"login": "bot"}, "commit": {"message": "feat: export as CSV\n\n# Not a heading", "author": {"name": "Bot", "email": "bot@example.com"}}},
 {"sha": "bbbbbbbbbb", "author": null, "commit": {"message": "fix: semicolons", "author": {"name": "Ann", "email": "ann@example.com"}}}]
JSON
echo '[{"user": {"login": "ann"}, "state": "CHANGES_REQUESTED", "submitted_at": "2026-03-02T08:00:00Z", "body": "Excel wants semicolons."}]' \
  > "$FIXTURES/o_home_pulls_20_reviews.1"
echo '[{"user": {"login": "ann"}, "path": "export.py", "line": 7, "created_at": "2026-03-02T08:00:00Z", "body": "Here.", "pull_request_url": "https://api.github.com/repos/o/home/pulls/20"}]' \
  > "$FIXTURES/o_home_pulls_comments.1"
cat > "$FIXTURES/o_home_issues_comments.1" <<'JSON'
[{"user": {"login": "ann"}, "created_at": "2026-03-02T09:00:00Z", "body": "Amended criterion.", "issue_url": "https://api.github.com/repos/o/home/issues/10"},
 {"user": {"login": "ann"}, "created_at": "2026-03-02T09:30:00Z", "body": "On the pull request.", "issue_url": "https://api.github.com/repos/o/home/issues/20"},
 {"user": {"login": "ann"}, "created_at": "2026-03-02T09:40:00Z", "body": "On something else.", "issue_url": "https://api.github.com/repos/o/home/issues/110"}]
JSON
echo '[{"number": 3, "title": "feat: in the member", "merged_at": "2026-03-03T10:00:00Z", "body": "", "user": {"login": "ann"}, "head": {"ref": "feat/2-x"}}]' \
  > "$FIXTURES/o_code_pulls.1"

echo "two repositories, one without the milestone"
out="$(run "003 Export")"; code=$?
check "succeeds" "0" "$code"
check "gives the start" "yes" "$(has 'Start: 2026-03-01T10:00:00Z')"
check "gives the goal" "yes" "$(has '> Users can take the report with them.')"
check "says where the milestone is missing" "1" "$(section o/code | grep -c '^No milestone "003 Export" in this repository')"
check "still shows that repository's pull requests" "1" "$(section o/code | grep -c '^#### #3 ')"
check "calls nothing but gh api" "0" "$(grep -vc '^api ' "$CALLS")"

echo "the issues"
check "an issue put in while planning is not marked" "1" "$(grep -c '^- #10 Export as CSV: closed \[type:feature\], in the milestone since 2026-03-01T10:09:00Z$' <<<"$out")"
check "an issue put in later is marked" "1" "$(grep -c '^- #12 .*since 2026-03-04T10:00:00Z, \*\*added after the start\*\*$' <<<"$out")"
check "lists what is still open" "1" "$(grep -c '^- #12 Export as PDF$' <<<"$out")"
check "a pull request is not an issue" "no" "$(has '#21')"
check "shows a process issue with its text, quoted" "yes" "$(has '  > ## Seen twice')"
check "leaves out a process issue from before the start" "no" "$(has '#8 ')"

echo "the ideas"
check "shows one captured since the start, by its title" "1" "$(grep -c '^- #17 Export to a printer: open$' <<<"$out")"
check "without its text" "no" "$(has 'Long text.')"
check "leaves out one from before the start" "no" "$(has '#7 ')"
check "does not repeat one about the process" "1" "$(grep -c '^- #14 ' <<<"$out")"
check "says so in a repository without any" "1" "$(section o/code | awk '/^### Ideas captured/ { on = 1; next } /^###/ { on = 0 } on' | grep -c '^None\.$')"

echo "the pull requests"
check "shows one from the first page" "yes" "$(has '#### #20 feat: export as CSV')"
check "shows one from the second page" "yes" "$(has '#### #23 docs: on the second page')"
check "leaves out one merged before the start" "no" "$(has 'merged before the start')"
check "leaves out one closed without merge" "no" "$(has 'closed without merge')"
check "names the issue it closes" "yes" "$(has 'merged 2026-03-02T10:00:00Z, for #10.')"
check "or the one in its branch" "yes" "$(has 'merged 2026-03-05T10:00:00Z, for #15.')"
check "shows the commits with their authors" "yes" "$(has '- aaaaaaa bot: feat: export as CSV')"
check "an author without an account by name" "yes" "$(has '- bbbbbbb Ann: fix: semicolons')"
check "no mail address" "no" "$(has '@example.com')"
check "quotes the message" "yes" "$(has '  > # Not a heading')"
check "shows the review" "yes" "$(has '- ann, changes_requested, 2026-03-02T08:00:00Z')"
check "shows the comment on the code" "yes" "$(has '- ann on export.py:7')"
check "shows the comment on the pull request" "yes" "$(has 'On the pull request.')"
check "shows the comment on its issue" "yes" "$(has 'Amended criterion.')"
check "but none of another issue" "no" "$(has 'On something else.')"
check "says where there was no review" "2" "$(grep -c '^No reviews and no comments.$' <<<"$out")"

echo "a call fails, early or late"
for step in repos/o/home/milestones "repos/o/home/issues?labels=idea" repos/o/home/issues/12/events repos/o/code/pulls/3/reviews; do
  out="$(GH_FAIL="$step" run "003 Export")"; code=$?
  check "$step: fails" "1" "$code"
  check "$step: is named" "1" "$(grep -F "gh api $step" "$WORK/stderr" | grep -c ' failed: gh: Server Error')"
  check "$step: prints no half result" "" "$out"
done
out="$(GH_DETACHED=o/code run "003 Export")"; code=$?
check "a repository not attached to the session: fails, with no half result" "1 -" "$code -$out"
check "  and says which one, and what to do" "o/code is not attached to this session, so GitHub refuses to read it. Attach every repository of the project: o/home o/code. A public one needs push access for that: with read access nothing is attached." "$(tail -n 1 "$WORK/stderr")"
echo '{"message": "odd"}' > "$FIXTURES/o_code_pulls_comments.1"
out="$(run "003 Export")"; code=$?
check "an answer that is no list: fails" "1" "$code"
check "an answer that is no list: prints no half result" "" "$out"
rm "$FIXTURES/o_code_pulls_comments.1"

echo "wrong arguments"
out="$(run)"; check "no title fails" "1" "$?"
out="$(run "004 Import")"; check "a milestone no repository has fails" "1" "$?"
check "and the ones there are listed" "1" "$(grep -c '^    003 Export$' "$WORK/stderr")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
