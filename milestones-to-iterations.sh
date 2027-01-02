#!/usr/bin/env bash
# Turn the milestones of a project into iteration issues. For an upgrade from a release
# before 0.6.0, where an iteration was a milestone of the same title in each repository.
#
#   bash milestones-to-iterations.sh [--show] [--over "<title>"]… <home directory> ["<title>" …]
#
# Run it in the project folder, when the home repository's checkout has the new release
# (docs/adopting.md, an upgrade). Without titles it takes every milestone that is open in
# some repository of the project. --show says what would become of each, and writes
# nothing.
#
# For each title, in the home repository:
#
#   1. the iteration issue, with the text of the milestone's description
#   2. the issues of all repositories as its sub-issues, closed ones too: first in the
#      order of the lists in the description, then the others by number
#   3. the retro as the last one, where there is none
#   4. the milestones of this title are closed, with a link to the iteration
#
# A milestone without an issue becomes an iteration that is still an `idea`. One that is
# over, which only the maintainer can say, is given with --over and only closed. A
# milestone that is closed already stays as it is, and nothing is deleted.
#
# The order is what list lines begin with: "1. #44, after #41" is #44. Such a line stays
# in the text as a remark; one that is nothing but the number goes, because the
# sub-issues are the list now.
#
# What only a private member has does not reach a public home repository: such a
# milestone is named and left open.
#
# Everything is read before anything is written. Milestones are closed last, so a run that
# failed halfway is simply run again; run twice, it changes nothing.

set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd -P)"
die() { echo "milestones: $*" >&2; exit 1; }
USAGE="usage: bash milestones-to-iterations.sh [--show] [--over \"<title>\"]… <home directory> [\"<title>\" …]"

SHOW=""
OVER="[]"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --show) SHOW=1; shift ;;
    --over) [ "$#" -ge 2 ] || die "$USAGE"; OVER="$(jq -c --arg t "$2" '. + [$t]' <<<"$OVER")"; shift 2 ;;
    -*) die "unknown option '$1'. $USAGE" ;;
    *) break ;;
  esac
done
[ "$#" -ge 1 ] || die "$USAGE"
[ -e "$1/.git" ] || die "no repository in '$1'. Run this in the project folder."
cd "$1"
shift
TITLES="$(jq -cn '$ARGS.positional' --args -- "$@")"

HELPERS="$SRC/kit/common/scripts/process"
[ -f "$HELPERS/gh-issues.sh" ] || HELPERS="$PWD/scripts/process"
grep -q '^ensure_iteration()' "$HELPERS/gh-issues.sh" 2>/dev/null \
  || die "the checkout has no release that knows iteration issues (0.6.0 or later). Install it on the upgrade's branch first."
# shellcheck source=kit/common/scripts/process/gh-issues.sh
source "$HELPERS/gh-issues.sh"
GH_REPO=""
issues_connect || exit 1
REPOS=()
while IFS= read -r repo; do REPOS+=("$repo"); done < <(project_repos)
HOME_REPO="${REPOS[0]}"
[ "$GH_REPO" = "$HOME_REPO" ] || die "$GH_REPO is a member; give the directory of the home repository, $HOME_REPO."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
one() { if [ "${#REPOS[@]}" -eq 1 ]; then echo "#${1##*#}"; else echo "$1"; fi; }      # how an issue is named here

# --- what there is

# list <file> <path>: every page of a list as one
list() {
  gh api --paginate "$2" > "$WORK/pages" || die "gh api $2 failed; nothing was changed."
  jq -se 'if length > 0 and all(.[]; type == "array") then add else error("no list") end' "$WORK/pages" > "$1" 2>/dev/null \
    || die "gh api $2 answered something that is not a list; nothing was changed."
}
: > "$WORK/milestones"
for repo in "${REPOS[@]}"; do
  gh api "repos/$repo" > "$WORK/repo" || die "gh api repos/$repo failed; nothing was changed."
  list "$WORK/list" "repos/$repo/milestones?state=all&per_page=100"
  jq -c --arg r "$repo" --slurpfile repo "$WORK/repo" \
    '.[] | {repo: $r, private: $repo[0].private, number, title, state, text: ((.description // "") | gsub("\r"; ""))}' \
    "$WORK/list" >> "$WORK/milestones"
done

# The titles, in the order of their numbers: 002, 002b, 003, and 0.9.0 before 0.10.0
jq -s --argjson given "$TITLES" --argjson over "$OVER" '
  def by_title: [scan("[0-9]+|[^0-9]+") | (tonumber? // .)];
  (map(select(.state == "open") | .title) | unique) as $open
  | ($given + $over | unique) as $named
  | ($named - $open) as $gone
  | {unknown: ($gone - map(.title)), closed: ($gone - ($gone - map(.title))), open: $open,
     take: ((if ($given | length) > 0 then $named - $gone else $open end) | sort_by(by_title))}' \
  "$WORK/milestones" > "$WORK/titles"
if jq -e '.unknown | length > 0' "$WORK/titles" > /dev/null; then
  echo "No milestone has this title:"; jq -r '.unknown[] | "    \(.)"' "$WORK/titles"
  echo "The open ones:"; jq -r '.open[] | "    \(.)"' "$WORK/titles"
  exit 1
fi
# One that is named may be closed since an earlier run: a script with its title can be run again.
jq -r '.closed[] | "exists   the milestone \u0027\(.)\u0027 is closed already"' "$WORK/titles"
if jq -e '.take | length == 0' "$WORK/titles" > /dev/null; then echo "No milestone is left to change."; exit 0; fi

# --- what becomes of each title: $WORK/plan.<n>

# An issue at the start of a list line, as #44, owner/repo#44 or its address; several
# with "," "and" "+" or "&" between them.
PLAN='
def ref: "(?:https://github\\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/issues/[0-9]+|(?:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#[0-9]+)";
def full: sub("^https://github\\.com/"; "") | sub("/issues/"; "#") | if startswith("#") then $from + . else . end;
def lower: ascii_downcase;
def head: "^\\s*(?:[-*+]|[0-9]+[.)])\\s+(?:\\[[ xX]\\]\\s+)?";
($work | map({key: (.ref | lower), value: .}) | from_entries) as $in
# Lines as blocks: a list with its continued lines, or one line of text
| ($text | split("\n") | reduce .[] as $l ([];
    if $l | test(head) then
      if length > 0 and last.list then last.items += [[$l]] else . + [{list: true, items: [[$l]]}] end
    elif length > 0 and last.list and ($l | test("^\\s+\\S")) then last.items[-1] += [$l]
    else . + [{list: false, line: $l}] end)
  # Empty lines between the items of a list do not end it.
  | reduce .[] as $b ([];
      if $b.list and length > 1 and (last | .list | not) and last.line == "" and .[-2].list
      then .[:-1] | last.items += $b.items else . + [$b] end)
  | map(if .list then .items |= map(
      (.[0] | sub(head; "")) as $l
      | (first($l | match("^" + ref + "(?:(?:\\s*[,+&]\\s*|\\s+and\\s+)" + ref + ")*(?![0-9])")) // null) as $m
      | ([$m // empty | .string | scan(ref) | full]) as $refs
      | (if $m then $l[$m.length:] else $l end | gsub("^[\\s,;:.–—-]+|\\s+$"; "")) as $rest
      | {refs: $refs, more: .[1:], line: $l,
         bare: (($refs | length) > 0 and (length == 1) and ($rest == ""
           or any($refs[]; ($in[lower].title // "" | lower) == ($rest | lower))))}) else . end)
  | map(if .list then .order = any(.items[]; .refs | length > 0) else . end)) as $blocks
| [$blocks[] | select(.list) | .items[].refs[]] as $named
| (reduce $named[] as $r ([]; if any(.[]; lower == ($r | lower)) then . else . + [$r] end)) as $order
| ($order | map(lower)) as $first
| {title: $title, from: $from,
   work: ([$first[] | $in[.] // empty] + ($work | map(select((.ref | lower) as $r | $first | index($r) | not)))),
   strange: [$order[] | select($in[lower] == null)],
   # The order without what is nothing but a number. A heading over nothing goes as well.
   text: ([$blocks[] | if .list | not then .line
       elif .order | not then (.items[] | .line as $l | (["- " + $l] + .more)[])
       else (.items[] | select(.bare | not) | (["- " + .line] + .more)[]) end]
     | join("\n") | . + "\n"
     | gsub("(?<h>(^|\n)#+ [^\n]*)\n\\s*(?=\n#+ |$)"; "")
     | if $from == $home then . else gsub("(?<![A-Za-z0-9_/#-])#(?<n>[0-9]+)"; "\($from)#\(.n)") end
     | gsub("\n{3,}"; "\n\n") | gsub("^\\s+|\\s+$"; "")),
   has_order: any($blocks[]; .list and .order)}'

count="$(jq '.take | length' "$WORK/titles")"
problems=0
for ((i = 0; i < count; i++)); do
  title="$(jq -r --argjson i "$i" '.take[$i]' "$WORK/titles")"
  jq -s --arg t "$title" 'map(select(.title == $t))' "$WORK/milestones" > "$WORK/these"

  : > "$WORK/work"
  for of in $(jq -r '.[] | "\(.repo)|\(.number)"' "$WORK/these"); do
    list "$WORK/list" "repos/${of%|*}/issues?milestone=${of##*|}&state=all&per_page=100"
    jq -c --arg r "${of%|*}" --arg home "$HOME_REPO" --arg t "$title" 'map(select(.pull_request == null)) | sort_by(.number) | .[]
      | {ref: "\($r)#\(.number)", id, title, state, iteration: any(.labels[]; .name == "iteration"),
         parent: (.parent_issue_url // "" | sub(".*/repos/"; "") | sub("/issues/"; "#")),
         retro: ($r == $home and (any(.labels[]; .name == "retro") or .title == "docs: retro of \($t)")),
         labelled: any(.labels[]; .name == "retro")}' "$WORK/list" >> "$WORK/work"
  done

  # Whose words: the home repository, or a member when it may be read by the same people
  from="$(jq -r --arg home "$HOME_REPO" --argjson open "$(jq -s --arg h "$HOME_REPO" 'any(.[]; .repo == $h and (.private | not))' "$WORK/milestones")" '
    (map(select(.repo == $home)) + map(select((.private and $open) | not)) | first | .repo) // empty' "$WORK/these")"
  text="$(jq -r --arg f "$from" 'first(.[] | select(.repo == $f) | .text) // empty' "$WORK/these")"
  jq -n --arg title "$title" --arg from "$from" --arg home "$HOME_REPO" --arg text "$text" \
    --slurpfile work "$WORK/work" '$work as $work | '"$PLAN" > "$WORK/plan" || die "jq failed for '$title'; nothing was changed."

  find_iteration "$title" || exit 1
  jq --arg found "$FOUND" --arg state "$FOUND_STATE" --argjson over "$OVER" --slurpfile these "$WORK/these" '
    . + {found: $found, milestones: $these[0], open: ([.work[] | select(.state == "open")] | length)}
    | .title as $t
    | .kind = (if $over | index($t) then "over" elif $state == "closed" and .open == 0 then "over"
        elif $state == "closed" then "closed" elif .from == "" and $found == "" then "private"
        elif (.work | length) == 0 then "idea" else "iteration" end)
    | .retro = (first(.work[] | select(.retro)) // null)' "$WORK/plan" > "$WORK/plan.$i"

  case "$(jq -r .kind "$WORK/plan.$i")" in
    closed)
      echo "The iteration '$title' ($FOUND) is closed, but its milestone has open issues: reopen it on GitHub, or move them to another milestone."
      problems=1 ;;
    over)
      if [ "$(jq .open "$WORK/plan.$i")" -gt 0 ]; then
        echo "'$title' is not over: $(jq -r '[.work[] | select(.state == "open") | .ref] | join(", ")' "$WORK/plan.$i") is open. Move it to another milestone first."
        problems=1
      fi ;;
  esac
done
[ "$problems" -eq 0 ] || die "nothing was changed."

# --- say it

if [ -n "$SHOW" ]; then
  for ((i = 0; i < count; i++)); do
    jq -r --argjson single "$([ "${#REPOS[@]}" -eq 1 ] && echo true || echo false)" '
      def name: if $single then sub(".*#"; "#") else . end;
      (if .found == "" then "a new iteration" else "the iteration \(.found | name)" end) as $it
      | (if .kind == "over" then "\(.title): over, so its milestones are only closed"
         elif .kind == "private" then "\(.title): only in a private repository, and the home repository is public. Left open; see below"
         elif .kind == "idea" and .found == "" then "\(.title): \($it), still an `idea`, because it has no issue"
         elif .kind == "idea" then "\(.title): \($it), which stays as it is"
         else "\(.title): \($it), \(.work | length) issues, \(.open) of them open" end),
        (if .kind == "iteration" then
           (.work | map(select(.retro | not)) + map(select(.retro)) | to_entries[]
             | "  \(.key + 1). \(.value.ref | name) \(.value.title)"
               + (if .value.state == "closed" then " (closed)" else "" end) + (if .value.retro then ", the retro" else "" end)),
           (if .retro then empty else "  \(.work | length + 1). a new issue, the retro" end)
         else empty end),
        (if (.kind == "iteration" or .kind == "idea") and .found == "" then "  its text:", (.text | split("\n")[] | "  | \(.)") else empty end),
        (if .kind == "iteration" and .open == 0 then "  note: every issue is closed. If it is over, its retro is written: --over \"\(.title)\"" else empty end),
        (if .text == "" and .kind != "over" and .kind != "private" and .found == "" then "  note: the milestone says nothing about its goal" else empty end),
        (.strange[] | "  note: \(name) is named in the order, but is in no milestone of this title"),
        (.from as $f | .text as $x | .milestones[] | select(.repo != $f and .text != "" and $f != "") | "  note: \(.repo) has a text of its own, which stays in its milestone"),
        (.found as $f | .work[] | select(.parent != "" and .parent != $f) | "  note: \(.ref | name) is a sub-issue of \(.parent | name) now"), ""' "$WORK/plan.$i"
  done
  echo "Nothing was changed."
  exit 0
fi

# --- do it

# named <title> <text>: the iteration issue alone, in FOUND, as ensure_iteration leaves it
named() {
  if [ -n "$FOUND" ]; then echo "exists   the iteration '$1' ($FOUND)"; return 0; fi
  new_issue "$HOME_REPO" "${3:-iteration}" "$1" "$2" || return 1
  FOUND="$HOME_REPO#$LAST_ISSUE_NUMBER" FOUND_TITLE="$1" FOUND_STATE="open" FOUND_ISSUE='{"labels": []}'
}

# attach: every issue of $PLANNED that is not in the iteration FOUND yet
attach() {
  local line ref id parent there=0
  work_of "$FOUND" || return 1
  # Behind the retro is one that an earlier run left there; set_iteration puts it right.
  jq -r 'map(.retro) as $r | (if any($r[]; .) then .[:($r | index(true))] else . end) | .[].id' <<<"$WORK_LIST" > "$WORK/in"
  while IFS=$'\t' read -r ref id <&3; do
    if grep -qxF "$id" "$WORK/in"; then there=$((there + 1)); continue; fi
    read_issue "$ref" || return 1
    parent="$(parent_of_issue)"
    if has_label iteration; then echo "left     $ref is an iteration itself"; continue; fi
    if [ -n "$parent" ] && [ "$parent" != "$FOUND" ]; then
      read_issue "$parent" || return 1
      if has_label iteration; then echo "left     $(one "$ref") in the iteration $(one "$parent"), where somebody put it"; continue; fi
    fi
    set_iteration "$ref" "$TITLE" || return 1
  done 3< <(jq -r '.work[] | select(.retro | not) | [.ref, .id] | @tsv' "$PLANNED")
  [ "$there" -eq 0 ] || echo "exists   $there issues in '$TITLE'"
}

# close_milestones: those of $PLANNED that are open, with a link to the iteration FOUND
close_milestones() {
  local of link=""
  [ -z "$FOUND" ] || link="Now the iteration https://github.com/${FOUND%#*}/issues/${FOUND##*#}"
  for of in $(jq -r '.milestones[] | select(.state == "open") | "\(.repo)|\(.number)"' "$PLANNED"); do
    jq --arg r "${of%|*}" --argjson n "${of##*|}" --arg link "$link" '.milestones[] | select(.repo == $r and .number == $n)
      | {state: "closed"} + (if $link == "" or (.text | contains($link)) then {}
          else {description: (.text + (if .text == "" then "" else "\n\n" end) + $link)} end)' "$PLANNED" \
      | gh api -X PATCH "repos/${of%|*}/milestones/${of##*|}" --input - > /dev/null \
      || { echo "gh api edit milestone failed: '$TITLE' is still open in ${of%|*}."; return 1; }
    echo "closed   the milestone '$TITLE' in ${of%|*}"
  done
}

bash "$HELPERS/setup-labels.sh" > "$WORK/said" || { cat "$WORK/said"; die "setup-labels.sh failed for $HOME_REPO."; }
grep -v '^exists ' "$WORK/said" || true
left=0
for ((i = 0; i < count; i++)); do
  PLANNED="$WORK/plan.$i"
  TITLE="$(jq -r .title "$PLANNED")"
  kind="$(jq -r .kind "$PLANNED")"
  text="$(jq -r .text "$PLANNED")"
  [ -n "$text" ] || text="The goal is still to be written: the milestone had none."
  echo; echo "== $TITLE"
  find_iteration "$TITLE" || exit 1
  case "$kind" in
    private)
      echo "left     it is only in a private repository, and $HOME_REPO is public. Create the iteration with a title and a goal"
      echo "         that may be public (ensure_iteration). With the same title, run this again; otherwise set_iteration its issues."
      left=1
      continue ;;
    over) ;;
    idea) named "$TITLE" "$text" "iteration,idea" || exit 1 ;;
    iteration)
      if jq -e .retro "$PLANNED" > /dev/null; then
        retro="$(jq -r .retro.ref "$PLANNED")"
        if jq -e '.retro.labelled | not' "$PLANNED" > /dev/null; then
          gh issue edit "${retro##*#}" --add-label retro > /dev/null || { echo "gh issue edit failed: $retro has no label \`retro\`."; exit 1; }
        fi
        named "$TITLE" "$text" || exit 1
        set_iteration "$retro" "$TITLE" || exit 1
      else
        ensure_iteration "$TITLE" "$text" || exit 1
      fi
      attach || exit 1 ;;
  esac
  close_milestones || exit 1
done
echo
if [ "$left" -eq 0 ]; then echo "Every milestone that was asked for is closed."; else echo "A milestone was left open, see above."; fi
