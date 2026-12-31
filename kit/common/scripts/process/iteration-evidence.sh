#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Gather the evidence for an iteration's retro, in every repository of the
# project (.ai-dev-process.conf), as one Markdown text:
#
#   bash scripts/process/iteration-evidence.sh "003 Export" > ../evidence-003.md
#
# Per repository: the milestone with its goal; its issues, and which were
# added after the start; what is still open; the `process` issues and the ideas
# created since the start; the pull requests merged since the start, each with its
# commits and their authors, its reviews, and the comments made since the start
# on its code, on it and on its issue.
#
# The start is the creation of the milestone, of the earliest one where several
# repositories have it. Everything since then is shown, so run this when the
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

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
  echo "usage: bash scripts/process/$(basename "$0") \"<milestone title>\"" >&2
  exit 1
fi
TITLE="$1"
issues_connect >&2 || exit 1

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# get <file> <path>: every page of a REST list, as one JSON array in the file
get() {
  if ! gh api --paginate "$2" > "$WORK/pages" 2> "$WORK/err"; then
    not_attached "$2" "$WORK/err" >&2 || echo "gh api $2 failed: $(cat "$WORK/err")" >&2
    exit 1
  fi
  if ! jq -s 'if all(.[]; type == "array") then add // [] else error("not a list") end' \
      < "$WORK/pages" > "$1" 2> "$WORK/err"; then
    echo "gh api $2 answered something that is not a list: $(cat "$WORK/err")" >&2
    exit 1
  fi
}

# What every rendering below shares. Quoting keeps the headings inside an
# issue or a commit message from becoming headings of this text.
JQ='
  def quote($indent): gsub("\r"; "") | sub("\\s+$"; "")
    | if . == "" then "" else "\n" + (split("\n") | map($indent + "> " + .) | join("\n")) end;
  def who: .user.login // "unknown";
  def none: if length == 0 then "None." else .[] end;
'

# --- the milestone in each repository, and the start

repos=()
while IFS= read -r repo; do repos+=("$repo"); done < <(project_repos)

i=0
for repo in "${repos[@]}"; do
  mkdir "$WORK/$i"
  get "$WORK/$i/milestones" "repos/$repo/milestones?state=all&per_page=100"
  jq --arg t "$TITLE" 'map(select(.title == $t)) | first // empty' "$WORK/$i/milestones" > "$WORK/$i/milestone"
  i=$((i + 1))
done
START="$(cat "$WORK"/*/milestone | jq -rs 'map(.created_at) | min // empty')"
if [ -z "$START" ]; then
  echo "No milestone '$TITLE' in ${repos[*]}. The milestones there:" >&2
  cat "$WORK"/*/milestones | jq -rs 'add | map("    \(.title)") | unique | .[]' >&2
  exit 1
fi

# --- one repository

milestone_part() {     # milestone_part <repository> <directory>
  local repo="$1" dir="$2" number n
  if [ ! -s "$dir/milestone" ]; then
    echo "No milestone \"$TITLE\" in this repository."
    return 0
  fi
  jq -r "$JQ"' "Milestone \(.number), \(.state), created \(.created_at). Its goal:\n" + ((.description // "") | if . == "" then "\nNone given." else quote("") end)' "$dir/milestone"
  number="$(jq -r .number "$dir/milestone")"
  get "$dir/issues.all" "repos/$repo/issues?milestone=$number&state=all&per_page=100"
  jq 'map(select(.pull_request == null)) | sort_by(.number)' "$dir/issues.all" > "$dir/issues"

  echo
  echo "### Issues of the milestone"
  echo
  [ "$(jq length "$dir/issues")" -gt 0 ] || echo "None."
  for n in $(jq -r '.[].number' "$dir/issues"); do
    get "$dir/events" "repos/$repo/issues/$n/events?per_page=100"
    # The issue is in this milestone now, so its last `milestoned` is this one.
    # Planning takes a while: the milestone is created first and the issues are
    # put into it one by one, so only an hour later counts as added.
    jq -r --argjson n "$n" --arg start "$START" --slurpfile events "$dir/events" '
      ([$events[0][] | select(.event == "milestoned") | .created_at] | max) as $since
      | .[] | select(.number == $n)
      | "- #\(.number) \(.title): \(.state)"
        + (if .state_reason == "not_planned" then " as not planned" else "" end)
        + " [" + (.labels | map(.name) | join(", ")) + "]"
        + (if $since == null then "" else ", in the milestone since \($since)" end)
        + (if $since != null and ($since | fromdateiso8601) > ($start | fromdateiso8601) + 3600
           then ", **added after the start**" else "" end)' "$dir/issues"
  done

  echo
  echo "### Still open"
  echo
  jq -r "$JQ"'map(select(.state == "open") | "- #\(.number) \(.title)") | none' "$dir/issues"
}

process_part() {       # process_part <repository> <directory>
  get "$2/process" "repos/$1/issues?labels=process&state=all&since=$START&per_page=100"
  echo
  echo "### Process issues created since the start"
  echo
  # `since` is about the last update; the creation is compared here
  jq -r --arg start "$START" "$JQ"'
    map(select(.pull_request == null and .created_at >= $start)) | sort_by(.number)
    | map("- #\(.number) \(.title): \(.state)" + ((.body // "") | quote("  "))) | none' "$2/process"
}

ideas_part() {         # ideas_part <repository> <directory>
  get "$2/ideas" "repos/$1/issues?labels=idea&state=all&since=$START&per_page=100"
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
  get "$dir/pulls.all" "repos/$repo/pulls?state=closed&per_page=100"
  jq --arg start "$START" 'map(select(.merged_at != null and .merged_at >= $start)) | sort_by(.merged_at)' \
    "$dir/pulls.all" > "$dir/pulls"
  get "$dir/comments" "repos/$repo/issues/comments?since=$START&per_page=100"
  get "$dir/code-comments" "repos/$repo/pulls/comments?since=$START&per_page=100"

  echo
  echo "### Pull requests merged since the start"
  [ "$(jq length "$dir/pulls")" -gt 0 ] || { echo; echo "None."; }
  for n in $(jq -r '.[].number' "$dir/pulls"); do
    get "$dir/commits" "repos/$repo/pulls/$n/commits?per_page=100"
    get "$dir/reviews" "repos/$repo/pulls/$n/reviews?per_page=100"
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
  echo "Start: $START, the creation of its first milestone. \"Added after the"
  echo "start\" means put into the milestone more than an hour later."
  i=0
  for repo in "${repos[@]}"; do
    echo "reading  $repo" >&2
    echo
    echo "## $repo"
    echo
    milestone_part "$repo" "$WORK/$i"
    process_part "$repo" "$WORK/$i"
    ideas_part "$repo" "$WORK/$i"
    pulls_part "$repo" "$WORK/$i"
    i=$((i + 1))
  done
} > "$WORK/evidence"
cat "$WORK/evidence"
