#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# A stand-in for gh, to run a handover script before it is handed over (handover.md).
# It keeps issues, their labels and their parents with the order of the sub-issues in
# a file, and answers like GitHub what gh-issues.sh and the handover scripts ask.
# It reaches nobody. What it does not know it refuses, with exit code 2.
#
#   mkdir -p stand-in/bin && cp <repository>/scripts/process/stand-in-gh.sh stand-in/bin/gh
#   chmod +x stand-in/bin/gh
#   export GH_STATE="$PWD/stand-in" PATH="$PWD/stand-in/bin:$PATH"
#   gh stand-in add owner/app 12 "003 Export" iteration          # what is there already
#   gh stand-in add owner/app 44 "Export as CSV" type:feature open owner/app#12
#   bash create-export.sh
#   gh stand-in show                                             # what is there now
#
# A project from before 0.6.0 has milestones, and a repository can be private:
#
#   gh stand-in milestone owner/app 3 "003 Export" open "Its text" 44 45   # with its issues
#   gh stand-in private owner/data
#
# $GH_STATE/calls gets a line for each call. GH_FAIL="issue create" makes that call
# fail, and GH_FAIL_ON=<text> only where its arguments contain the text. To see a
# script stop in the middle, and go on when it is run again. GH_LAG=1 leaves the newest
# iteration out of the list by label, as GitHub does for some seconds after a create.

set -uo pipefail
S="${GH_STATE:?set GH_STATE to a directory}"
DB="$S/issues.json"
MS="$S/milestones.json"
[ -s "$DB" ] || echo '[]' > "$DB"
[ -s "$MS" ] || echo '[]' > "$MS"

refuse() { echo "stand-in refused: $*" >&2; exit 1; }
argval() {             # argval <flag> <args…>: the value after the flag
  local flag="$1"; shift
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "$flag" ]; then echo "$2"; return 0; fi
    shift
  done
}
change() {             # change <jq arguments…>: the file, rewritten
  jq "$@" "$DB" > "$DB.new" || { echo "stand-in: jq failed" >&2; exit 2; }
  mv "$DB.new" "$DB"
}
there() { jq -e --arg r "$1" --argjson n "$2" 'any(.[]; .repo == $r and .number == $n)' "$DB" > /dev/null; }

# add <owner/repo> <number, or ""> <title> <labels,…> <state> <body>: sets NEW. The id
# is another number than the one people see, as on GitHub.
add() {
  NEW="$2"
  [ -n "$NEW" ] || NEW="$(jq --arg r "$1" '[.[] | select(.repo == $r) | .number] | (max // 16) + 1' "$DB")"
  change --arg r "$1" --argjson n "$NEW" --arg t "$3" --arg l "$4" --arg s "$5" --arg b "$6" '
    . + [{id: ((map(.id) | max // 700000) + 1), repo: $r, number: $n, title: $t, body: $b, state: $s, state_reason: null,
          labels: ($l | split(",")), children: []}]'
}

ANSWER='
  def answer($all): . as $i
    | ($all | map(select(.children | index($i.id))) | first) as $parent
    | {id, number, title, body: (if .body == "" then null else .body end), state, state_reason,
       labels: (.labels | map({name: .})), created_at: "2026-11-01T10:00:00Z",
       html_url: "https://github.com/\(.repo)/issues/\(.number)",
       repository_url: "https://api.github.com/repos/\(.repo)",
       sub_issues_summary: {total: (.children | length),
         completed: ([.children[] as $c | $all[] | select(.id == $c and .state == "closed")] | length)}}
    + (if $parent then {parent_issue_url: "https://api.github.com/repos/\($parent.repo)/issues/\($parent.number)"} else {} end);'

if [ "${1:-}" = "stand-in" ]; then
  case "${2:-}" in
    add)
      add "$3" "$4" "$5" "${6:-}" "${7:-open}" ""
      [ -z "${8:-}" ] || change --arg r "${8%#*}" --argjson p "${8##*#}" '
        last.id as $id | map(if .repo == $r and .number == $p then .children += [$id] else . end)' ;;
    milestone)
      r="$3" n="$4"
      jq --arg r "$r" --argjson n "$n" --arg t "$5" --arg s "${6:-open}" --arg d "${7:-}" \
        '. + [{repo: $r, number: $n, title: $t, state: $s, description: $d}]' "$MS" > "$MS.new" && mv "$MS.new" "$MS"
      shift "$(( $# < 7 ? $# : 7 ))"
      for i in "$@"; do
        there "$r" "$i" || { echo "stand-in: there is no $r#$i to put into the milestone" >&2; exit 2; }
        change --arg r "$r" --argjson i "$i" --argjson n "$n" 'map(if .repo == $r and .number == $i then .milestone = $n else . end)'
      done ;;
    private) echo "$3" >> "$S/private" ;;
    show)
      jq -r '.[] | "milestone \(.repo) \(.title)\(if .state == "open" then "" else " closed" end)"' "$MS"
      jq -r '. as $all
        | def line: "\(.repo)#\(.number) \(.title) [\(.labels | join(", "))]" + (if .state == "open" then "" else " \(.state)" end);
        .[] | select(.id as $id | all($all[]; .children | index($id) | not))
        | line, (.children[] as $c | $all[] | select(.id == $c) | "  " + line)' "$DB" ;;
    *) echo "usage: gh stand-in add <owner/repo> <number> <title> [<labels>] [<state>] [<parent>] | milestone … | private <owner/repo> | show" >&2; exit 2 ;;
  esac
  exit 0
fi

# --- which call it is

# --jq is applied to whatever the same call answers without it.
if [ "$1" = "api" ]; then
  without=() filter="" given=""
  for a in "$@"; do
    if [ "$given" = next ]; then filter="$a"; given=1
    elif [ "$a" = "--jq" ]; then given=next
    else without+=("$a"); fi
  done
  if [ -n "$given" ]; then bash "$0" "${without[@]}" | jq -r "$filter"; exit; fi
fi

method=GET path="" input="" fields='{}' key="$1 ${2:-}"
if [ "$1" = "api" ]; then
  all="$*"
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --paginate) ;;
      -X) method="$2"; shift ;;
      --input) input="$(cat)"; shift ;;
      -f|-F)
        [ "$method" != "GET" ] || method=POST
        value="${2#*=}"
        if [ "$1" = "-F" ] && [[ "$value" == @* ]]; then value="$(cat "${value#@}")"; fi
        fields="$(jq -c --arg k "${2%%=*}" --arg v "$value" '. + {($k): $v}' <<<"$fields")"
        shift ;;
      *) path="$1" ;;
    esac
    shift
  done
  [ -z "$input" ] || fields="$input"
  repo="$(cut -d/ -f2,3 <<<"${path%%\?*}")"
  rest="${path%%\?*}"; rest="${rest#repos/"$repo"/}"
  n="$(cut -d/ -f2 <<<"$rest")"
  case "$method $rest" in
    "PATCH issues/"*"/sub_issues/priority") key="api order" ;;
    "POST issues/"*"/sub_issues") key="api add sub-issue" ;;
    "DELETE issues/"*"/sub_issue") key="api remove sub-issue" ;;
    "GET issues/"*"/sub_issues") key="api sub_issues" ;;
    "PATCH issues/"*) key="api edit issue" ;;
    "GET issues/"*) key="api issue" ;;
    "GET milestones") key="api milestones" ;;
    "PATCH milestones/"*) key="api edit milestone" ;;
    "GET $path") key="api repository" ;;
    "GET issues") key="api issues"; case "$path" in *labels=iteration*) key="api iterations" ;; esac ;;
    *) key="api $method $rest" ;;
  esac
  set -- "$all"
fi
echo "$key|${GH_REPO:-}|$*" >> "$S/calls"
if [ "$key" = "${GH_FAIL:-}" ] && [[ "$*" == *"${GH_FAIL_ON:-}"* ]]; then refuse "$*"; fi

id="$(jq -r '.sub_issue_id // empty' <<<"$fields")"
children() {           # the ids of the sub-issues of $repo#$n
  jq -c --arg r "$repo" --argjson n "$n" '.[] | select(.repo == $r and .number == $n) | .children' "$DB"
}
need() { there "$repo" "$n" || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }; }

case "$key" in
  "issue list")
    jq --arg r "$GH_REPO" 'map(select(.repo == $r) | {number, title, url: "https://github.com/\($r)/issues/\(.number)",
      state: (.state | ascii_upcase), labels: (.labels | map({name: .}))})' "$DB" ;;
  "issue create")
    if [ -n "${FIXTURE_ISSUE_URL+set}" ]; then echo "$FIXTURE_ISSUE_URL"; exit 0; fi
    body="$(argval --body "$@")"; file="$(argval --body-file "$@")"
    [ -z "$file" ] || body="$(cat "$file")" || exit 1
    repo="$(argval --repo "$@")"; repo="${repo:-$GH_REPO}"
    add "$repo" "" "$(argval --title "$@")" "$(argval --label "$@")" open "$body"
    echo "https://github.com/$repo/issues/$NEW" ;;
  "issue edit"|"issue close")
    repo="$(argval --repo "$@")"; repo="${repo:-$GH_REPO}"; n="$3"
    need
    file="$(argval --body-file "$@")"; body="$(argval --body "$@")"
    [ -z "$file" ] || body="$(cat "$file")" || exit 1
    change --arg r "$repo" --argjson n "$n" --arg t "$(argval --title "$@")" --arg b "$body" \
      --arg add "$(argval --add-label "$@")" --arg remove "$(argval --remove-label "$@")" \
      --arg close "$([ "$2" = close ] && echo 1)" --arg reason "$(argval --reason "$@")" '
      map(if .repo == $r and .number == $n then
        (if $t != "" then .title = $t else . end) | (if $b != "" then .body = $b else . end)
        | .labels = (.labels + ($add | split(",")) - ($remove | split(",")) | unique)
        | (if $close != "" then .state = "closed"
             | .state_reason = (if $reason == "not planned" then "not_planned" else "completed" end) else . end)
        else . end)' ;;
  "api issue")
    need
    jq --arg r "$repo" --argjson n "$n" "$ANSWER"'. as $all | .[] | select(.repo == $r and .number == $n) | answer($all)' "$DB" ;;
  "api issues"|"api iterations")
    label="$(sed -n 's/.*[?&]labels=\([^&]*\).*/\1/p' <<<"$path")"
    state="$(sed -n 's/.*[?&]state=\([^&]*\).*/\1/p' <<<"$path")"
    of="$(sed -n 's/.*[?&]milestone=\([0-9]*\).*/\1/p' <<<"$path")"
    jq --arg r "$repo" --arg l "$label" --arg s "${state:-open}" --argjson m "${of:-null}" \
      --argjson lag "$([ "$key" = "api iterations" ] && echo "${GH_LAG:-0}" || echo 0)" "$ANSWER"'. as $all | map(select(.repo == $r
      and ($l == "" or (.labels | index($l))) and ($m == null or .milestone == $m) and ($s == "all" or .state == $s)) | answer($all)) | reverse | .[$lag:]' "$DB" ;;
  "api milestones")
    state="$(sed -n 's/.*[?&]state=\([^&]*\).*/\1/p' <<<"$path")"
    jq --arg r "$repo" --arg s "${state:-open}" 'map(select(.repo == $r and ($s == "all" or .state == $s)) | del(.repo))' "$MS" ;;
  "api edit milestone")
    jq -e --arg r "$repo" --argjson n "$n" 'any(.[]; .repo == $r and .number == $n)' "$MS" > /dev/null || refuse "$* (HTTP 404)"
    jq --arg r "$repo" --argjson n "$n" --argjson f "$fields" '
      map(if .repo == $r and .number == $n then . + ($f | {state, title, description} | with_entries(select(.value != null))) else . end)' \
      "$MS" > "$MS.new" && mv "$MS.new" "$MS"
    echo '{}' ;;
  "api repository")
    jq -n --arg r "$repo" --argjson p "$(grep -qxF -- "$repo" "$S/private" 2>/dev/null && echo true || echo false)" '{full_name: $r, private: $p}' ;;
  "api sub_issues")
    need
    jq --argjson c "$(children)" "$ANSWER"'. as $all | [$c[] as $id | $all[] | select(.id == $id) | answer($all)]' "$DB" ;;
  "api edit issue")
    need
    change --arg r "$repo" --argjson n "$n" --argjson f "$fields" '
      map(if .repo == $r and .number == $n then . + ($f | {body, title, state, state_reason} | with_entries(select(.value != null))) else . end)'
    echo '{}' ;;
  "api add sub-issue")
    need
    jq -e --argjson id "$id" 'any(.[]; .id == $id)' "$DB" > /dev/null || refuse "no issue has the id $id (HTTP 404)"
    if jq -e --argjson id "$id" 'any(.[].children[]; . == $id)' "$DB" > /dev/null \
      && [ "$(jq -r .replace_parent <<<"$fields")" != "true" ]; then refuse "the issue has a parent already (HTTP 422)"; fi
    change --arg r "$repo" --argjson n "$n" --argjson id "$id" '
      map(.children -= [$id]) | map(if .repo == $r and .number == $n then .children += [$id] else . end)'
    echo '{}' ;;
  "api remove sub-issue")
    need
    jq -e --argjson id "$id" 'index($id)' <<<"$(children)" > /dev/null || refuse "$id is no sub-issue of $repo#$n (HTTP 404)"
    change --arg r "$repo" --argjson n "$n" --argjson id "$id" '
      map(if .repo == $r and .number == $n then .children -= [$id] else . end)'
    echo '{}' ;;
  "api order")
    need
    to="$(jq -r '.before_id // .after_id // empty' <<<"$fields")"
    jq -e --argjson id "$id" --argjson to "${to:-null}" '$id != $to and index($id) != null and index($to) != null' \
      <<<"$(children)" > /dev/null || refuse "both have to be sub-issues of $repo#$n (HTTP 422)"
    change --arg r "$repo" --argjson n "$n" --argjson id "$id" --argjson to "$to" \
      --argjson after "$(jq 'if .after_id then 1 else 0 end' <<<"$fields")" '
      map(if .repo == $r and .number == $n then
        (.children - [$id]) as $c | ($c | index($to) + $after) as $i | .children = $c[:$i] + [$id] + $c[$i:] else . end)'
    echo '{}' ;;
  "issue comment"|"issue transfer")
    repo="$(argval --repo "$@")"; repo="${repo:-$GH_REPO}"; n="$3"
    need ;;
  "pr create")
    echo "$(argval --head "$@")|$(argval --title "$@")|$(cat "$(argval --body-file "$@")")" >> "$S/pulls"
    echo "https://github.com/$GH_REPO/pull/99" ;;
  *) echo "the stand-in does not know this call: gh $*" >&2; exit 2 ;;
esac
