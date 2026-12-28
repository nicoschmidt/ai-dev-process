#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# May work on an issue start? Read-only, and over REST (`gh api`) only, so it
# runs in a cloud session too.
#
#   bash scripts/process/issue-ready.sh 44     # check this issue
#   bash scripts/process/issue-ready.sh        # find the next one, and check it
#
# It prints one line per check and stops at the first that fails. It checks
# what can be read from the issue (the definition of ready in workflow.md):
# open, no `idea` label, a `type:` label, an open milestone, a `Docs:` and a
# `Needs:` line, every need closed or accepted; and that nobody has started it:
# no branch, no open pull request, nothing uncommitted here. Whether its
# criteria are checkable and whether it fits one pull request is for the reader.
#
# Exit code: 0 it may start, 1 it may not, 2 it could not be checked.
#
# `Needs:` is read up to the end of its first sentence and without what is in
# parentheses: "Needs: #12, ADR-0003. Touches the same part as #9" needs two.
#
# The repository is that of the checkout, or GH_REPO=owner/name. For another
# repository than the checkout's, local branches and changes are not looked at.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$(git -C "$HERE" rev-parse --show-toplevel)"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
# shellcheck source=merged-branch.sh
source "$HERE/merged-branch.sh"

NUMBER="${1:-}"
NUMBER="${NUMBER#\#}"
if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && ! [[ "$NUMBER" =~ ^[1-9][0-9]*$ ]]; }; then
  echo "usage: bash scripts/process/$(basename "$0") [<issue number>]" >&2
  exit 2
fi

ok() { echo "ok       $1"; }
not_ready() { echo "failed   $1"; exit 1; }
unknown() { echo "unknown  $1"; exit 2; }

issues_connect || exit 2
lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
HERE_REPO="$(repo_from_remote)" || HERE_REPO=""
LOCAL=""
[ "$(lower "$HERE_REPO")" != "$(lower "$GH_REPO")" ] || LOCAL=1

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# get <file> <path>: one answer of GitHub, all pages of a list as one list.
# Never called in a command substitution, where `exit` would end only that.
get() {
  gh api --paginate "$2" > "$WORK/pages" 2> "$WORK/err" \
    || unknown "gh api $2 failed: $(tail -n 1 "$WORK/err")"
  jq -se 'if length == 0 then error("empty") elif all(.[]; type == "array") then add
    elif length == 1 and (.[0] | type) == "object" then .[0] else error("unexpected") end' \
    < "$WORK/pages" > "$1" 2> "$WORK/err" || unknown "gh api $2 answered something unexpected"
}

# line_of <label> <issue file>: what stands behind "<label>:" at the start of a
# line, with the lines that continue it. Not in a code block or a comment.
line_of() {
  jq -r '.body // ""' "$2" | awk -v label="$1:" '
    { sub(/\r$/, ""); text = $0; sub(/^[ \t]+/, "", text); sub(/[ \t]+$/, "", text) }
    done { next }                            # read on, so that jq can finish
    fence != "" { if (index(text, fence) == 1 && text ~ /^(`+|~+)$/) fence = ""; next }
    text ~ /^(```|~~~)/ { if (on) done = 1; match(text, /^(`+|~+)/); fence = substr(text, 1, RLENGTH); next }
    text ~ /^<!--/ { comment = 1 }
    comment { if (/-->/) comment = 0; next }
    on && (text == "" || text ~ /^#+ / || text ~ /^[*_]*[A-Z][A-Za-z]*:/) { done = 1; next }
    on { print text; next }
    { sub(/^[-*+][ \t]+/, "", text); sub(/^[*_]+/, "", text) }
    index(text, label) == 1 {
      on = 1; text = substr(text, length(label) + 1); sub(/^[*_]+/, "", text); sub(/^[ \t]+/, "", text); print text
    }' | tr '\n' ' ' | sed 's/^ *//; s/ *$//'
}

# read_needs <issue file>: sets NEEDS to the issues and ADRs it names, NEEDS_TEXT
# to the sentence, and NEEDS_GIVEN to nothing when it says neither them nor none.
read_needs() {
  NEEDS_TEXT="$(line_of Needs "$1" | sed -E 's/\([^)]*\)//g; s/\.( .*)?$/./')"
  NEEDS=""
  NEEDS_GIVEN=1
  if grep -qiE '^none([^a-z]|$)' <<<"$NEEDS_TEXT"; then return 0; fi
  NEEDS="$(grep -oE '([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#[0-9]+|ADR-[0-9]+' <<<"$NEEDS_TEXT" | tr '\n' ' ')" || NEEDS=""
  [ -n "$NEEDS" ] || NEEDS_GIVEN=""
}

# need_met <reference>: succeeds when the issue is closed or the ADR accepted.
# WHY says what it is in either case.
WHY=""
need_met() {
  local ref="$1" repo number state home name status
  case "$ref" in
    ADR-*)
      home="$(conf_get home_repo)"
      home="${home:-$GH_REPO}"
      [ -f "$WORK/adrs" ] || get "$WORK/adrs" "repos/$home/contents/docs/adr"
      name="$(jq -r --arg n "${ref#ADR-}-" 'first(.[] | .name | select(startswith($n))) // empty' "$WORK/adrs")"
      if [ -z "$name" ]; then WHY="$ref, which is not in docs/adr/ of $home"; return 1; fi
      get "$WORK/adr" "repos/$home/contents/docs/adr/$name"
      status="$(jq -r '.content // "" | gsub("\\s"; "") | @base64d' "$WORK/adr" \
        | sed -n 's/^[-* ]*Status:[* ]*//p' | head -n 1 | sed 's/[[:space:]]*$//')" || status=""
      WHY="$ref, which is ${status:-without a status}"
      [ "$(lower "$status")" = "accepted" ]
      ;;
    *)
      repo="${ref%#*}"
      number="${ref##*#}"
      get "$WORK/need" "repos/${repo:-$GH_REPO}/issues/$number"
      state="$(jq -r '.state + (if .state_reason == "not_planned" then " as not planned" else "" end)' "$WORK/need")"
      WHY="$ref, which is $state"
      case "$state" in closed*) return 0 ;; *) return 1 ;; esac
      ;;
  esac
}

# started <number>: succeeds when somebody works on the issue. WHY says how.
started() {
  local n="$1" found
  [ -f "$WORK/branches" ] || get "$WORK/branches" "repos/$GH_REPO/branches?per_page=100"
  [ -f "$WORK/pulls" ] || get "$WORK/pulls" "repos/$GH_REPO/pulls?state=open&per_page=100"
  found="$(jq -r --arg n "$n" 'first(.[] | .name | select(test("/" + $n + "(-|$)"))) // empty' "$WORK/branches")"
  if [ -n "$found" ]; then WHY="branch $found exists on the remote"; return 0; fi
  if [ -n "$LOCAL" ]; then
    found="$(git for-each-ref --format='%(refname:short)' refs/heads | { grep -E "/$n(-|\$)" || true; } | head -n 1)"
    if [ -n "$found" ]; then WHY="branch $found exists in this checkout"; return 0; fi
  fi
  found="$(jq -r --arg n "$n" 'first(.[] | select((.head.ref | test("/" + $n + "(-|$)"))
    or ((.body // "") | test("\\b(close[sd]?|fix(e[sd])?|resolve[sd]?):?\\s+#" + $n + "\\b"; "i"))) | .number) // empty' "$WORK/pulls")"
  if [ -n "$found" ]; then WHY="pull request #$found is open for it"; return 0; fi
  return 1
}

# first_first: the order in which the issues of a milestone are taken, and the
# only place that says so. Reads and writes a list of issues.
first_first() { jq 'map(select(.pull_request == null)) | sort_by(.number)'; }

# next_issue: sets NUMBER to the next issue of this repository (workflow.md,
# which issue next), and names the ones it passes over.
next_issue() {
  local repo title number elsewhere="" need ref
  local -a repos
  while IFS= read -r repo; do repos+=("$repo"); done < <(project_repos)
  : > "$WORK/titles"
  for repo in "${repos[@]}"; do
    get "$WORK/milestones" "repos/$repo/milestones?state=open&per_page=100"
    jq -c '.[].title' "$WORK/milestones" >> "$WORK/titles"
  done
  # by the numbers in the title: 002, 002b, 003, and 0.9.0 before 0.10.0
  title="$(jq -rs 'unique | sort_by([scan("[0-9]+|[^0-9]+") | (tonumber? // .)]) | first // empty' "$WORK/titles")"
  [ -n "$title" ] || not_ready "there is no open milestone in ${repos[*]}: plan the next iteration, /ai-dev-process:plan-iteration"
  echo "Milestone:  $title"

  get "$WORK/milestones" "repos/$GH_REPO/milestones?state=open&per_page=100"
  number="$(jq -r --arg t "$title" 'first(.[] | select(.title == $t) | .number) // empty' "$WORK/milestones")"
  echo '[]' > "$WORK/open"
  if [ -n "$number" ]; then
    get "$WORK/all" "repos/$GH_REPO/issues?milestone=$number&state=open&per_page=100"
    first_first < "$WORK/all" > "$WORK/open"
  fi

  if [ "$(jq length "$WORK/open")" -eq 0 ]; then
    for repo in "${repos[@]}"; do
      [ "$repo" != "$GH_REPO" ] || continue
      open_issues "$title" "$repo" > "$WORK/err" || unknown "$(head -n 1 "$WORK/err")"
      [ "${OPEN_ISSUES:-0}" -eq 0 ] || elsewhere="$elsewhere, $repo ($OPEN_ISSUES)"
    done
    [ -z "$elsewhere" ] || not_ready "'$title' has no open issue left in $GH_REPO; still open in ${elsewhere#, }"
    not_ready "'$title' has no open issue left in any repository; its retro is due: /ai-dev-process:close-iteration"
  fi

  for number in $(jq -r '.[].number' "$WORK/open"); do
    if started "$number"; then echo "passed   #$number: $WHY"; continue; fi
    jq --argjson n "$number" 'first(.[] | select(.number == $n))' "$WORK/open" > "$WORK/candidate"
    read_needs "$WORK/candidate"
    need=""
    for ref in $NEEDS; do need_met "$ref" || { need="$WHY"; break; }; done
    if [ -n "$need" ]; then echo "passed   #$number: it needs $need"; continue; fi
    NUMBER="$number"
    return 0
  done
  not_ready "every open issue of '$title' in $GH_REPO is started or waits for another"
}

[ -n "$NUMBER" ] || next_issue

# --- the checks

ISSUE="$WORK/issue"
get "$ISSUE" "repos/$GH_REPO/issues/$NUMBER"
[ "$(jq 'has("pull_request")' "$ISSUE")" = "false" ] || not_ready "#$NUMBER is a pull request, not an issue"
[ "$(jq -r .state "$ISSUE")" = "open" ] || not_ready "#$NUMBER is closed: $(jq -r .title "$ISSUE")"
ok "issue: #$NUMBER $(jq -r .title "$ISSUE")"

labels="$(jq -r '.labels[].name' "$ISSUE")"
! grep -qx idea <<<"$labels" || not_ready "label: it is still an \`idea\`; it has to be refined first"
ok "label: no \`idea\`"
type="$(grep '^type:' <<<"$labels" | tr '\n' ' ')" || not_ready "type: it has no \`type:\` label"
ok "type: ${type% }"

milestone="$(jq -r '.milestone.title // empty' "$ISSUE")"
[ -n "$milestone" ] || not_ready "milestone: it is in none, so nobody has decided that it is ready"
[ "$(jq -r .milestone.state "$ISSUE")" = "open" ] || not_ready "milestone: $milestone is closed"
ok "milestone: $milestone"

docs="$(line_of Docs "$ISSUE")"
[ -n "$docs" ] || not_ready "documents: it has no \`Docs:\` line that says which ones it changes, or \`none\`"
ok "documents: $docs"

read_needs "$ISSUE"
[ -n "$NEEDS_TEXT" ] || not_ready "needs: it has no \`Needs:\` line that names issues and ADRs, or \`none\`"
[ -n "$NEEDS_GIVEN" ] || not_ready "needs: \"$NEEDS_TEXT\" names no issue, no ADR, and not \`none\`"
[ -n "$NEEDS" ] || ok "needs: none"
for ref in $NEEDS; do
  need_met "$ref" || not_ready "needs: $WHY"
  ok "needs: $WHY"
done

! started "$NUMBER" || not_ready "started: $WHY"
ok "started: no branch and no open pull request"

if [ -n "$LOCAL" ]; then
  changes="$(git status --porcelain)" || unknown "git status failed"
  [ -z "$changes" ] || not_ready "checkout: it has uncommitted changes, $(head -n 1 <<<"$changes" | cut -c4-) first"
  ok "checkout: nothing uncommitted"
fi

echo
echo "#$NUMBER may start, if its criteria are checkable and it fits one pull request."
