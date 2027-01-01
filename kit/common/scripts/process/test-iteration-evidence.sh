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
case "$1" in *labels=iteration*) key="$key/iteration" ;; *labels=process*) key="$key/process" ;; *labels=idea*) key="$key/idea" ;; esac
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
cp "$HERE"/{iteration-evidence,gh-issues,issue-state}.sh "$REPO/scripts/process/"
printf 'home_repo=o/home\nmember_repos=o/code\n' > "$REPO/.ai-dev-process.conf"
run() { ( cd "$REPO" && bash scripts/process/iteration-evidence.sh "$@" ) 2> "$WORK/stderr"; }

# --- an iteration from 1 March with issues of both repositories, in an order that
# is not that of the numbers
cat > "$FIXTURES/o_home_issues_iteration.1" <<'JSON'
[{"number": 2, "title": "003 Export", "state": "open", "created_at": "2026-02-10T10:00:00Z", "labels": [{"name": "iteration"}],
  "body": "Users can take the report with them.", "sub_issues_summary": {"total": 5}},
 {"number": 1, "title": "002 Import", "state": "closed", "created_at": "2026-02-01T10:00:00Z", "labels": [{"name": "iteration"}],
  "body": "Old.", "sub_issues_summary": {"total": 1}}]
JSON
cat > "$FIXTURES/o_home_issues_2_sub_issues.1" <<'JSON'
[{"number": 12, "title": "Export as PDF", "state": "open", "labels": [{"name": "type:feature"}], "repository_url": "https://api.github.com/repos/o/home"},
 {"number": 10, "title": "Export as CSV", "state": "closed", "labels": [{"name": "type:feature"}], "repository_url": "https://api.github.com/repos/o/home"},
 {"number": 12, "title": "Totals in the data", "state": "closed", "state_reason": "not_planned", "labels": [{"name": "type:feature"}], "repository_url": "https://api.github.com/repos/O/code"}]
JSON
cat > "$FIXTURES/o_home_issues_2_sub_issues.2" <<'JSON'
[{"number": 5, "title": "From elsewhere", "state": "closed", "labels": [], "repository_url": "https://api.github.com/repos/other/repo"},
 {"number": 13, "title": "003 Export: retro", "state": "open", "labels": [{"name": "type:chore"}, {"name": "retro"}], "repository_url": "https://api.github.com/repos/o/home"}]
JSON
# It was an idea until 1 March. #12 left and came back; o/code#12 came with the plan.
cat > "$FIXTURES/o_home_issues_2_events.1" <<'JSON'
[{"event": "labeled", "created_at": "2026-02-10T10:00:00Z", "label": {"name": "idea"}},
 {"event": "sub_issue_added", "created_at": "2026-02-20T10:00:00Z", "sub_issue": {"number": 12, "repository": {"full_name": "o/home"}}},
 {"event": "unlabeled", "created_at": "2026-03-01T10:00:00Z", "label": {"name": "idea"}},
 {"event": "sub_issue_added", "created_at": "2026-03-01T10:09:00Z", "sub_issue": {"number": 10, "repository": {"full_name": "o/home"}}},
 {"event": "sub_issue_added", "created_at": "2026-03-01T10:10:00Z", "sub_issue": {"number": 12, "repository": {"full_name": "O/code"}}}]
JSON
cat > "$FIXTURES/o_home_issues_2_events.2" <<'JSON'
[{"event": "sub_issue_removed", "created_at": "2026-03-03T10:00:00Z", "sub_issue": {"number": 12, "repository": {"full_name": "o/home"}}},
 {"event": "sub_issue_added", "created_at": "2026-03-04T10:00:00Z", "sub_issue": {"number": 12, "repository": {"full_name": "o/home"}}},
 {"event": "unlabeled", "created_at": "2026-03-05T10:00:00Z", "label": {"name": "process"}}]
JSON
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

echo "an iteration across two repositories"
out="$(run "003 Export")"; code=$?
check "succeeds" "0" "$code"
check "gives the start" "yes" "$(has 'Start: 2026-03-01T10:00:00Z')"
check "gives the goal" "yes" "$(has '> Users can take the report with them.')"
check "gives its number and state" "yes" "$(has 'Issue #2, open, created 2026-02-10T10:00:00Z.')"
check "names an issue of a repository outside the project" "1" "$(section "The iteration" | grep -c '^- other/repo#5 From elsewhere: closed$')"
check "shows the member's issue there, and nowhere else" "- #12 Totals in the data: closed as not planned [type:feature], in the iteration since 2026-03-01T10:10:00Z" \
  "$(section o/code | grep '^- #12 ')"
check "shows the member's pull requests" "1" "$(section o/code | grep -c '^#### #3 ')"
check "calls nothing but gh api" "0" "$(grep -vc '^api ' "$CALLS")"

echo "the issues"
check "an issue put in while planning is not marked" "1" "$(grep -c '^- #10 Export as CSV: closed \[type:feature\], in the iteration since 2026-03-01T10:09:00Z$' <<<"$out")"
check "an issue put in later is marked" "1" "$(grep -c '^- #12 .*since 2026-03-04T10:00:00Z, \*\*added after the start\*\*$' <<<"$out")"
check "lists what is still open" "1" "$(grep -c '^- #12 Export as PDF$' <<<"$out")"
check "and the retro as what it is" "1" "$(grep -c '^- #13 003 Export: retro (the retro itself)$' <<<"$out")"
check "in the order of the work" "12 10 13" \
  "$(section o/home | awk '/^### Issues of the iteration/ { on = 1; next } /^###/ { on = 0 } on' | sed -n 's/^- #\([0-9]*\) .*/\1/p' | tr '\n' ' ' | sed 's/ $//')"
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
for step in "repos/o/home/issues?labels=iteration" "repos/o/home/issues?labels=idea" repos/o/home/issues/2/sub_issues repos/o/home/issues/2/events repos/o/code/pulls/3/reviews; do
  out="$(GH_FAIL="$step" run "003 Export")"; code=$?
  check "$step: fails" "2" "$code"
  check "$step: is named" "1" "$(grep -F "gh api $step" "$WORK/stderr" | grep -c ' failed: gh: Server Error')"
  check "$step: prints no half result" "" "$out"
done
out="$(GH_DETACHED=o/code run "003 Export")"; code=$?
check "a repository not attached to the session: fails, with no half result" "2 -" "$code -$out"
check "  and says which one, and what to do" "unknown  o/code is not attached to this session, so GitHub refuses to read it. Attach every repository of the project: o/home o/code. A public one needs push access for that: with read access nothing is attached." "$(tail -n 1 "$WORK/stderr")"
echo '{"message": "odd"}' > "$FIXTURES/o_code_pulls_comments.1"
out="$(run "003 Export")"; code=$?
check "an answer that is no list: fails" "2" "$code"
check "an answer that is no list: prints no half result" "" "$out"
rm "$FIXTURES/o_code_pulls_comments.1"
cp "$FIXTURES/o_home_issues_2_sub_issues.2" "$WORK/page"
jq '.[1:]' "$WORK/page" > "$FIXTURES/o_home_issues_2_sub_issues.2"
out="$(run "003 Export")"; code=$?
check "a list that is not complete: fails, with no half result" "2 -" "$code -$out"
check "a list that is not complete: says so" "1" "$(grep -c '^unknown  GitHub counts 5 issues in the iteration o/home#2 and lists 4' "$WORK/stderr")"
cp "$WORK/page" "$FIXTURES/o_home_issues_2_sub_issues.2"

echo "wrong arguments"
out="$(run)"; check "no title fails" "1" "$?"
out="$(run "004 Import")"; check "an iteration there is not fails" "1" "$?"
check "and the ones there are listed" "1" "$(grep -c '^    003 Export$' "$WORK/stderr")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
