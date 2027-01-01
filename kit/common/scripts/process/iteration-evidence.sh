#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Gather the evidence for an iteration's retro, in every repository of the
# project (.ai-dev-process.conf), as one Markdown text:
#
#   bash scripts/process/iteration-evidence.sh "003 Export" > ../evidence-003.md
#
# First the iteration with its goal. Then per repository: its issues in the order of
# the work, and which were added after the start; what is still open; the `process`
# issues and the ideas created since the start; the pull requests merged since the
# start, each with its commits and their authors, its reviews, and the comments made
# since the start on its code, on it and on its issue.
#
# The start is the creation of the iteration's issue, or, where it was an `idea` first,
# the moment it was planned. Everything since then is shown, so run this when the
# iteration ends, not long afterwards.
#
# Read-only. Uses `gh api` alone: `gh issue list` and `gh pr list` go through
# GraphQL, which a cloud session is refused, and which gave up on the
# maintainer's machine at 100 pull requests with their reviews and commits.
#
# Prints nothing until everything is read: a call that fails leaves an empty
# result, not half of one that looks complete. The text can quote private
# repositories; it stays beside the repository and is never committed.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=issue-state.sh
source "$HERE/issue-state.sh"

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
  echo "usage: bash scripts/process/$(basename "$0") \"<title of the iteration>\"" >&2
  exit 1
fi
TITLE="$1"
issues_connect >&2 || exit 1

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# list <file> <path>: every page of a REST list, as one JSON array in the file
list() {
  get "$1" "$2"
  jq -e 'type == "array"' "$1" > /dev/null || unknown "gh api $2 answered something that is not a list"
}

# What every rendering below shares. Quoting keeps the headings inside an
# issue or a commit message from becoming headings of this text.
JQ='
  def quote($indent): gsub("\r"; "") | sub("\\s+$"; "")
    | if . == "" then "" else "\n" + (split("\n") | map($indent + "> " + .) | join("\n")) end;
  def who: .user.login // "unknown";
  def none: if length == 0 then "None." else .[] end;
'

# --- the iteration, and the start

project
iterations
jq --arg t "$TITLE" 'map(select(.title == $t)) | (map(select(.state == "open")) + .) | first // empty' \
  "$ITERATIONS" > "$WORK/iteration"
if [ ! -s "$WORK/iteration" ]; then
  echo "No iteration '$TITLE' in $HOME_REPO. Those there are:" >&2
  jq -r 'sort_by(.number) | .[] | "    \(.title)"' "$ITERATIONS" >&2
  exit 1
fi
NUMBER="$(jq -r .number "$WORK/iteration")"
list "$WORK/events" "repos/$HOME_REPO/issues/$NUMBER/events?per_page=100"
sub_issues "$NUMBER"
START="$(jq -r --slurpfile events "$WORK/events" '
  [.created_at, ($events[0][] | select(.event == "unlabeled" and .label.name == "idea") | .created_at)] | max' "$WORK/iteration")"

iteration_part() {
  jq -r "$JQ"' "Issue #\(.number), \(.state), created \(.created_at). Its text, the goal first:\n"
    + ((.body // "") | if . == "" then "\nNone given." else quote("") end)' "$WORK/iteration"
  jq -r --arg repos "${REPOS[*]}" '($repos | split(" ")) as $known
    | map(select(.repo as $r | $known | index($r) | not) | "- \(.repo)#\(.number) \(.title): \(.state)")
    | if length == 0 then empty else "\nIn a repository that .ai-dev-process.conf does not name:\n\n" + join("\n") end' "$SUB_ISSUES"
}

# --- one repository

issues_part() {        # issues_part <repository> <directory>
  jq --arg r "$1" 'map(select(.repo == $r))' "$SUB_ISSUES" > "$2/issues"
  echo "### Issues of the iteration"
  echo
  # The issue is in this iteration now, so the last time it was added is this one.
  # Planning takes a while: the iteration is created first and the issues are
  # put into it one by one, so only an hour later counts as added.
  jq -r --arg r "$1" --arg start "$START" --slurpfile events "$WORK/events" "$JQ"'
    map(.number as $n
      | ([$events[0][] | select(.event == "sub_issue_added" and .sub_issue.number == $n
           and (.sub_issue.repository.full_name | ascii_downcase) == ($r | ascii_downcase)) | .created_at] | max) as $since
      | "- #\($n) \(.title): \(.state)"
        + (if .state_reason == "not_planned" then " as not planned" else "" end)
        + " [" + (.labels | map(.name) | join(", ")) + "]"
        + (if $since == null then "" else ", in the iteration since \($since)" end)
        + (if $since != null and ($since | fromdateiso8601) > ($start | fromdateiso8601) + 3600
           then ", **added after the start**" else "" end)) | none' "$2/issues"

  echo
  echo "### Still open"
  echo
  jq -r "$JQ"'map(select(.state == "open")
    | "- #\(.number) \(.title)" + (if any(.labels[]; .name == "retro") then " (the retro itself)" else "" end)) | none' "$2/issues"
}

process_part() {       # process_part <repository> <directory>
  list "$2/process" "repos/$1/issues?labels=process&state=all&since=$START&per_page=100"
  echo
  echo "### Process issues created since the start"
  echo
  # `since` is about the last update; the creation is compared here
  jq -r --arg start "$START" "$JQ"'
    map(select(.pull_request == null and .created_at >= $start)) | sort_by(.number)
    | map("- #\(.number) \(.title): \(.state)" + ((.body // "") | quote("  "))) | none' "$2/process"
}

ideas_part() {         # ideas_part <repository> <directory>
  list "$2/ideas" "repos/$1/issues?labels=idea&state=all&since=$START&per_page=100"
  echo
  echo "### Ideas captured since the start"
  echo
  # For looking ahead, so the title is enough. Those about the process are above.
  jq -r --arg start "$START" "$JQ"'
    map(select(.pull_request == null and .created_at >= $start
               and (.labels | all(.name != "process")))) | sort_by(.number)
    | map("- #\(.number) \(.title): \(.state)") | none' "$2/ideas"
}

pulls_part() {         # pulls_part <repository> <directory>
  local repo="$1" dir="$2" n
  list "$dir/pulls.all" "repos/$repo/pulls?state=closed&per_page=100"
  jq --arg start "$START" 'map(select(.merged_at != null and .merged_at >= $start)) | sort_by(.merged_at)' \
    "$dir/pulls.all" > "$dir/pulls"
  list "$dir/comments" "repos/$repo/issues/comments?since=$START&per_page=100"
  list "$dir/code-comments" "repos/$repo/pulls/comments?since=$START&per_page=100"

  echo
  echo "### Pull requests merged since the start"
  [ "$(jq length "$dir/pulls")" -gt 0 ] || { echo; echo "None."; }
  for n in $(jq -r '.[].number' "$dir/pulls"); do
    list "$dir/commits" "repos/$repo/pulls/$n/commits?per_page=100"
    list "$dir/reviews" "repos/$repo/pulls/$n/reviews?per_page=100"
    echo
    # Its issues are those it closes; without one, the number in the branch.
    jq -r --argjson n "$n" --slurpfile commits "$dir/commits" --slurpfile reviews "$dir/reviews" \
      --slurpfile comments "$dir/comments" --slurpfile code "$dir/code-comments" "$JQ"'
      def on($number): map(select(.issue_url | endswith("/issues/\($number)")));
      def group($name): if length == 0 then empty else "\n\($name):\n\n" + join("\n") end;
      def comment: "- \(who), \(.created_at)" + ((.body // "") | quote("  "));
      .[] | select(.number == $n)
      | ([(.body // "") | scan("\\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?):?\\s+#([0-9]+)"; "i") | .[0]] | unique) as $closes
      | (if ($closes | length) > 0 then $closes
         else [.head.ref | scan("^[a-z]+/([0-9]+)-") | .[0]] end) as $issues
      | "#### #\(.number) \(.title)\n\nBy \(who), merged \(.merged_at)"
        + (if ($issues | length) > 0 then ", for " + ($issues | map("#" + .) | join(", ")) else "" end) + ".",
        ($commits[0] | map(
            (.commit.message | split("\n")) as $lines
            | "- \(.sha[0:7]) \(.author.login // .commit.author.name): \($lines[0])"
              + ($lines[1:] | join("\n") | sub("^\\s+"; "") | quote("  "))) | group("Commits")),
        ([ ($reviews[0] | map("- \(who), \(.state | ascii_downcase), \(.submitted_at // "not submitted")"
              + ((.body // "") | quote("  "))) | group("Reviews")),
           ($code[0] | map(select(.pull_request_url | endswith("/pulls/\($n)"))
              | "- \(who) on \(.path)\(if .line then ":\(.line)" else "" end), \(.created_at)"
              + ((.body // "") | quote("  "))) | group("Review comments")),
           ($comments[0] | on($n) | map(comment) | group("Comments")),
           ($issues[] as $issue | $comments[0] | on($issue) | map(comment) | group("Comments on #\($issue)"))
         ] | if length == 0 then "\nNo reviews and no comments." else .[] end)' "$dir/pulls"
  done
}

# --- the text

{
  echo "# Evidence for the retro of $TITLE"
  echo
  echo "Start: $START, when the iteration was planned. \"Added after the"
  echo "start\" means put into it more than an hour later."
  echo
  echo "## The iteration"
  echo
  iteration_part
  i=0
  for repo in "${REPOS[@]}"; do
    echo "reading  $repo" >&2
    mkdir "$WORK/$i"
    echo
    echo "## $repo"
    echo
    issues_part "$repo" "$WORK/$i"
    process_part "$repo" "$WORK/$i"
    ideas_part "$repo" "$WORK/$i"
    pulls_part "$repo" "$WORK/$i"
    i=$((i + 1))
  done
} > "$WORK/evidence"
cat "$WORK/evidence"
