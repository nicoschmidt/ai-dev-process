#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Shared helpers for handing over issues with their labels, their iteration and
# their place in it already set, and for creating an iteration. Sourced by the
# one-off create-*.sh scripts that live in the project folder. Not run on its own.
#
#   source scripts/process/gh-issues.sh
#   issues_connect
#   ensure_iteration "003 Export" "Users can take the report into a spreadsheet." || exit 1
#   create_issue "type:feature" "003 Export" "Export the report as CSV" < ../issue-export-body.md || exit 1
#   set_iteration 44 "003 Export" || exit 1        # also out of another one; "" is none
#   order_issue 44 before 41 || exit 1             # or: after owner/data#15, first, last
#   link_issues owner/app#44 owner/data#12 || exit 1
#   handover_done ../issue-export-body.md
#
# Needs gh and jq. Only where .ai-dev-process.conf names a board, handover_done brings
# it up to date, which needs the scope `project` (sync-board.sh).
# The repository comes from the git remote of the checkout the script runs in,
# or from GH_REPO=owner/name for one run. The project's repositories come from
# .ai-dev-process.conf at the top of that checkout (home_repo, member_repos).
#
# Every failure is propagated explicitly, every gh call included. Handovers
# call these helpers as `create_issue … || exit 1`, and under `||`, `&&`, `if`
# and `!` bash suspends `set -e` for everything the function runs: a check left
# to `set -e` is no check, and a failed gh call was once followed by a success
# message. Each message names the gh step that failed.

GH_REPO="${GH_REPO:-}"
LAST_ISSUE_URL=""
LAST_ISSUE_NUMBER=""

# conf_get <key>: the value from .ai-dev-process.conf at the top of the current
# checkout. Empty when the file or the key is missing, or the value is still a
# <placeholder>. The file is read, never sourced: it is data, not code.
conf_get() {
  local root file value
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  file="$root/.ai-dev-process.conf"
  [ -f "$file" ] || return 0
  value="$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$file" | tail -n 1)"
  value="${value%"${value##*[![:space:]]}"}"
  case "$value" in *'<'*) value="" ;; esac
  printf '%s' "$value"
}

# owner/name from the git remote of the current checkout.
repo_from_remote() {
  local url
  url="$(git remote get-url origin 2>/dev/null)" || return 1
  url="${url%.git}"
  url="${url#git@github.com:}"
  url="${url#ssh://git@github.com/}"
  url="${url#https://github.com/}"
  case "$url" in
    */*) echo "$url" ;;
    *) return 1 ;;
  esac
}

issues_connect() {
  command -v gh >/dev/null || { echo "gh is not installed."; return 1; }
  command -v jq >/dev/null || { echo "jq is not installed: brew install jq"; return 1; }
  command -v git >/dev/null || { echo "git is not installed."; return 1; }
  if [ -z "$GH_REPO" ]; then
    GH_REPO="$(repo_from_remote)" || {
      echo "Could not read owner/name from the git remote of $(pwd)."
      echo "Run this from the repository, or set GH_REPO=owner/name."
      return 1
    }
  fi
  export GH_REPO
  echo "Repository: $GH_REPO"
}

# project_repos: the home repository and the members from .ai-dev-process.conf,
# one per line. Just GH_REPO when the conf names no home repository.
project_repos() {
  local home members r
  home="$(conf_get home_repo)"
  members="$(conf_get member_repos)"
  if [ -z "$home" ]; then
    echo "$GH_REPO"
    return 0
  fi
  echo "$home"
  for r in $members; do echo "$r"; done
}

# not_attached <path given to gh api> <file with its error>: succeeds when GitHub
# refused because the repository is not attached to the session, as in a new chat
# (environments.md), and prints what to do. It goes by the words and not by the
# code 403, which GitHub answers for other reasons too. It names every repository,
# because attaching one at a time only leads to the next refusal, and it names the
# access, because a public repository asked for with read access is not attached.
not_attached() {
  grep -q 'not enabled for this session' "$2" || return 1
  echo "$(cut -d/ -f2,3 <<<"$1") is not attached to this session, so GitHub refuses to read it." \
    "Attach every repository of the project: $(project_repos | tr '\n' ' ' | sed 's/ $//')." \
    "A public one needs push access for that: with read access nothing is attached."
}

# new_issue <owner/repo> <label,…> <title> <body>: sets LAST_ISSUE_URL and
# LAST_ISSUE_NUMBER to the issue it created.
new_issue() {
  local url
  LAST_ISSUE_URL=""
  LAST_ISSUE_NUMBER=""
  url="$(GH_REPO="$1" gh issue create --label "$2" --title "$3" --body "$4")" \
    || { echo "gh issue create failed: '$3' was not created in $1. Are its labels there (setup-labels.sh)?"; return 1; }
  if ! [[ "${url##*/}" =~ ^[0-9]+$ ]]; then
    echo "gh issue create answered '$url', which names no issue; check whether '$3' exists."
    return 1
  fi
  LAST_ISSUE_URL="$url"
  LAST_ISSUE_NUMBER="${url##*/}"
  echo "created  $url"
}

# create_issue <label> <iteration title, or ""> <title>, body on stdin.
# Several labels are separated by commas: "type:chore,maintainer" is a step that
# changes no file (workflow.md). It goes to the end of the iteration, before the
# retro; order_issue moves it from there.
#
# An issue with exactly this title, open or closed, is reused instead of
# created again, and put into the iteration. A handover script that failed
# halfway can then simply be run again; run twice, it once created every
# issue twice. The lookup lists the issues rather than searching them,
# because the search index lags behind a create by seconds. The iteration is
# checked before anything is created.
create_issue() {
  local label="$1" iteration="$2" title="$3" body issues existing
  body="$(cat)"
  LAST_ISSUE_URL=""
  LAST_ISSUE_NUMBER=""
  if [ -n "$iteration" ]; then
    iteration_check "$iteration" || return 1
  fi
  issues="$(gh issue list --state all --limit 1000 --json number,title,url)" \
    || { echo "gh issue list failed: could not check whether '$title' exists."; return 1; }
  existing="$(jq -r --arg t "$title" \
    '[.[] | select(.title == $t)] | sort_by(.number) | first | .url // empty' <<<"$issues")" \
    || { echo "gh issue list answered something that is not a list of issues."; return 1; }
  if [ -n "$existing" ]; then
    LAST_ISSUE_URL="$existing"
    LAST_ISSUE_NUMBER="${existing##*/}"
    echo "exists   $existing   (same title; reused, not created again)"
  else
    new_issue "$GH_REPO" "$label" "$title" "$body" || return 1
  fi
  if [ -n "$iteration" ]; then set_iteration "$LAST_ISSUE_NUMBER" "$iteration" || return 1; fi
}

# --- iterations (iterations.md): an issue of the home repository with the label
# `iteration`. Its sub-issues are the work, in the order GitHub keeps. The home
# repository's iteration is meant in every helper, also when GH_REPO is a member.

home_repo() { project_repos | sed -n 1p; }

# issue_ref <number or owner/repo#number>: sets REF to owner/repo#number
REF=""
issue_ref() {
  REF="$1"
  if [[ "$REF" =~ ^#?[0-9]+$ ]]; then REF="$GH_REPO#${REF#\#}"; fi
  [[ "$REF" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+$ ]] \
    || { echo "'$1' is no issue: give its number, or owner/repo#number."; return 1; }
}

# read_issue <owner/repo#number>: sets ISSUE to what GitHub says about it
ISSUE=""
read_issue() {
  ISSUE="$(gh api "repos/${1%#*}/issues/${1##*#}")" \
    || { echo "gh api issue failed: $1 could not be read."; return 1; }
  jq -e '.id' <<<"$ISSUE" >/dev/null 2>&1 \
    || { echo "gh api issue answered something that is not an issue, for $1."; return 1; }
}
has_label() { jq -e --arg l "$1" 'any(.labels[]; .name == $l)' <<<"$ISSUE" >/dev/null; }   # of ISSUE
# parent_of_issue: owner/repo#number of the issue that ISSUE is a sub-issue of, or nothing
parent_of_issue() { jq -r '.parent_issue_url // "" | sub(".*/repos/"; "") | sub("/issues/"; "#")' <<<"$ISSUE"; }

# find_iteration <title>: sets FOUND to the iteration's owner/repo#number,
# FOUND_STATE to open or closed, and FOUND_ISSUE to what GitHub says; all empty when
# there is none. FOUND_ALL is the whole list, for a message. Fails only when gh does.
#
# The list by label lags behind a create by seconds: an iteration made two seconds
# earlier was not in it, and was created a second time. So one that is not there is
# looked for by its title as well, as create_issue does, in the list without a filter.
FOUND=""
FOUND_TITLE=""
FOUND_STATE=""
FOUND_ISSUE=""
FOUND_ALL="[]"
find_iteration() {
  local home issues
  home="$(home_repo)"
  if [ "$FOUND_TITLE" = "$1" ] && [ "${FOUND%#*}" = "$home" ] && [ "$FOUND_STATE" = "open" ]; then return 0; fi
  FOUND=""
  FOUND_TITLE=""
  FOUND_STATE=""
  FOUND_ISSUE=""
  FOUND_ALL="$(gh api --paginate "repos/$home/issues?labels=iteration&state=all&per_page=100")" \
    || { echo "gh api iterations failed for $home."; return 1; }
  # Every page of a list is a list. An open one is taken before a closed one.
  FOUND_ALL="$(jq -se 'add | map(select(.pull_request == null))' <<<"$FOUND_ALL" 2>/dev/null)" \
    || { echo "gh api iterations answered something that is not a list, for $home."; return 1; }
  FOUND_ISSUE="$(jq -c --arg t "$1" 'map(select(.title == $t)) | (map(select(.state == "open")) + .) | first // empty' <<<"$FOUND_ALL")"
  if [ -z "$FOUND_ISSUE" ]; then
    issues="$(GH_REPO="$home" gh issue list --state all --limit 1000 --json number,title,state,labels)" \
      || { echo "gh issue list failed: could not check whether the iteration '$1' exists."; return 1; }
    FOUND_ISSUE="$(jq -c --arg t "$1" 'map(select(.title == $t and any(.labels[]; .name == "iteration")) | .state |= ascii_downcase)
      | (map(select(.state == "open")) + .) | first // empty' <<<"$issues")" \
      || { echo "gh issue list answered something that is not a list of issues."; return 1; }
    [ -n "$FOUND_ISSUE" ] || return 0
  fi
  FOUND="$home#$(jq -r .number <<<"$FOUND_ISSUE")"
  FOUND_TITLE="$1"
  FOUND_STATE="$(jq -r .state <<<"$FOUND_ISSUE")"
}

# iteration_check <title>: find_iteration, and it has to be open; otherwise says why
# not and lists the open ones there are.
iteration_check() {
  find_iteration "$1" || return 1
  case "$FOUND_STATE" in
    open) return 0 ;;
    closed) echo "The iteration '$1' ($FOUND) is closed." ;;
    *)
      echo "No iteration '$1' in $(home_repo). Its open ones:"
      jq -r '.[] | select(.state == "open") | "    \(.title)"' <<<"$FOUND_ALL"
      ;;
  esac
  return 1
}

# work_of <owner/repo#number of an iteration>: sets WORK_LIST to its sub-issues in
# their order
WORK_LIST=""
work_of() {
  WORK_LIST="$(gh api --paginate "repos/${1%#*}/issues/${1##*#}/sub_issues?per_page=100")" \
    || { echo "gh api sub_issues failed for $1."; return 1; }
  WORK_LIST="$(jq -se 'add | map({id, retro: any(.labels[]; .name == "retro")})' <<<"$WORK_LIST" 2>/dev/null)" \
    || { echo "gh api sub_issues answered something that is not a list, for $1."; return 1; }
}

# move_issue <iteration> <id> <before_id|after_id> <id of the neighbour>
move_issue() {
  gh api -X PATCH "repos/${1%#*}/issues/${1##*#}/sub_issues/priority" -F sub_issue_id="$2" -F "$3=$4" >/dev/null \
    || { echo "gh api order failed: the order in $1 was not changed."; return 1; }
}

# set_iteration <issue> <iteration title, or "">: puts an existing issue into an
# iteration, which is what makes a refined issue ready; also out of another one,
# because an issue has one parent. It goes to the end, before the retro. With ""
# it is taken out of its iteration. The issue is a number, or owner/repo#number.
set_iteration() {
  local ref id parent retro
  [ "$#" -eq 2 ] || { echo "set_iteration needs an issue and the title of an iteration, or \"\" for none."; return 1; }
  issue_ref "$1" || return 1
  ref="$REF"
  if [ -n "$2" ]; then iteration_check "$2" || return 1; fi
  read_issue "$ref" || return 1
  id="$(jq -r .id <<<"$ISSUE")"
  parent="$(parent_of_issue)"

  if [ -z "$2" ]; then
    if [ -z "$parent" ]; then echo "exists   $ref is in no iteration"; return 0; fi
    gh api -X DELETE "repos/${parent%#*}/issues/${parent##*#}/sub_issue" -F sub_issue_id="$id" >/dev/null \
      || { echo "gh api remove sub-issue failed: $ref is still in $parent."; return 1; }
    echo "moved    $ref out of $parent, into no iteration"
    return 0
  fi

  if has_label iteration; then echo "$ref is an iteration itself, and goes into none."; return 1; fi
  work_of "$FOUND" || return 1
  retro="$(jq -r --argjson id "$id" 'first(.[] | select(.retro and .id != $id) | .id) // empty' <<<"$WORK_LIST")"
  if has_label retro && [ -n "$retro" ]; then echo "'$2' has a retro already; $ref was not put into it."; return 1; fi

  if jq -e --argjson id "$id" 'any(.[]; .id == $id)' <<<"$WORK_LIST" >/dev/null; then
    # Behind the retro it was left by a run that failed between the two calls below.
    if [ -n "$retro" ] && jq -e --argjson id "$id" --argjson retro "$retro" \
        'map(.id) | index($id) > index($retro)' <<<"$WORK_LIST" >/dev/null; then
      move_issue "$FOUND" "$id" before_id "$retro" || return 1
      echo "moved    $ref before the retro of '$2'"
    else
      echo "exists   $ref in the iteration '$2'"
    fi
    return 0
  fi

  if [ -n "$parent" ]; then
    gh api -X POST "repos/${FOUND%#*}/issues/${FOUND##*#}/sub_issues" -F sub_issue_id="$id" -F replace_parent=true >/dev/null
  else
    gh api -X POST "repos/${FOUND%#*}/issues/${FOUND##*#}/sub_issues" -F sub_issue_id="$id" >/dev/null
  fi || { echo "gh api add sub-issue failed: $ref was not put into '$2'."; return 1; }
  # GitHub puts it at the very end, behind the retro.
  if [ -n "$retro" ]; then move_issue "$FOUND" "$id" before_id "$retro" || return 1; fi
  echo "         $ref iteration = $2${parent:+, moved from $parent}"
}

# order_issue <issue> before|after <issue>, or first|last: moves one issue to
# another place in its iteration and touches no other. `last` is before the retro,
# and nothing can be placed behind the retro.
order_issue() {
  local ref neighbour="" iteration id place="${2:-}" move other=null usage
  usage="order_issue needs an issue and its place: before <issue>, after <issue>, first or last."
  case "$#:$place" in 3:before|3:after|2:first|2:last) ;; *) echo "$usage"; return 1 ;; esac
  issue_ref "$1" || return 1
  ref="$REF"
  if [ "$#" -eq 3 ]; then
    issue_ref "$3" || return 1
    neighbour="$REF"
    read_issue "$neighbour" || return 1
    other="$(jq .id <<<"$ISSUE")"
  fi
  read_issue "$ref" || return 1
  id="$(jq .id <<<"$ISSUE")"
  iteration="$(parent_of_issue)"
  [ -n "$iteration" ] || { echo "$ref is in no iteration, so it has no place in one (set_iteration)."; return 1; }
  read_issue "$iteration" || return 1
  has_label iteration || { echo "$ref belongs to $iteration, which is no iteration."; return 1; }
  [ "$(jq -r .state <<<"$ISSUE")" = "open" ] || { echo "$ref is in $iteration, which is closed."; return 1; }
  work_of "$iteration" || return 1

  # Answers "before_id <id>", "after_id <id>", "exists", or "! <why not>"
  move="$(jq -r --argjson id "$id" --argjson other "$other" --arg place "$place" '
    def at($x): map(.id) | index($x);
    . as $now
    | map(select(.id != $id)) as $rest
    | ($rest | map(select(.retro)) | first | .id) as $retro
    | (any(.[]; .id == $id and .retro)) as $is_retro
    | if $other == $id then "! an issue has no place before or after itself"
      elif $other != null and ($rest | at($other)) == null then "! it is not in the same iteration"
      elif ($rest | length) == 0 then "exists"
      elif $is_retro and $place != "last" then "! the retro is the last one"
      elif $retro != null and $place == "after" and ($rest | at($other) >= at($retro)) then "! nothing comes after the retro"
      elif $retro != null and $place == "before" and ($rest | at($other) > at($retro)) then "! it is behind the retro itself; set_iteration puts it before"
      else
        (if $place == "first" then ["before_id", $rest[0].id]
         elif $place == "last" and $retro != null then ["before_id", $retro]
         elif $place == "last" then ["after_id", $rest[-1].id]
         else [$place + "_id", $other] end) as $to
        | ($rest | at($to[1]) + (if $to[0] == "after_id" then 1 else 0 end)) as $i
        | if $now | at($id) == $i then "exists" else "\($to[0]) \($to[1])" end
      end' <<<"$WORK_LIST")" || { echo "jq failed: the order in $iteration was not changed."; return 1; }
  case "$move" in
    exists) echo "exists   $ref $place${neighbour:+ $neighbour}" ;;
    '! '*) echo "$ref was not moved $place${neighbour:+ $neighbour}: ${move#! }."; return 1 ;;
    *)
      move_issue "$iteration" "$id" "${move% *}" "${move#* }" || return 1
      echo "moved    $ref $place${neighbour:+ $neighbour}"
      ;;
  esac
}

# ensure_iteration <title> <text>: an open iteration of this title in the home
# repository, and its retro as the last issue in it, each created where it is
# missing. The text starts with the goal, one sentence, and is used only for a new
# one: an iteration that exists keeps its own. One that is still an `idea` loses that
# label, because this is the moment it is planned. A closed one of the same title is
# an error, not something to reopen silently.
ensure_iteration() {
  local title="$1" text="${2:-}" home
  local LAST_ISSUE_URL="" LAST_ISSUE_NUMBER=""   # the caller's stay as they are
  [ -n "$title" ] && [ -n "$text" ] || { echo "ensure_iteration needs a title and the goal."; return 1; }
  home="$(home_repo)"
  find_iteration "$title" || return 1
  case "$FOUND_STATE" in
    open)
      echo "exists   the iteration '$title' ($FOUND)"
      if jq -e 'any(.labels[]; .name == "idea")' <<<"$FOUND_ISSUE" >/dev/null; then
        GH_REPO="$home" gh issue edit "${FOUND##*#}" --remove-label idea >/dev/null \
          || { echo "gh issue edit failed: '$title' is still an \`idea\`."; return 1; }
        FOUND_ISSUE="$(jq -c '.labels |= map(select(.name != "idea"))' <<<"$FOUND_ISSUE")"
        echo "         no \`idea\` any more"
      fi
      ;;
    closed)
      echo "The iteration '$title' ($FOUND) is closed: reopen it on GitHub, or choose another title."
      return 1
      ;;
    *)
      new_issue "$home" iteration "$title" "$text" || return 1
      FOUND="$home#$LAST_ISSUE_NUMBER"
      FOUND_TITLE="$title"
      FOUND_STATE="open"
      FOUND_ISSUE='{"labels": []}'
      ;;
  esac
  work_of "$FOUND" || return 1
  if jq -e 'any(.[]; .retro)' <<<"$WORK_LIST" >/dev/null; then
    echo "exists   its retro"
    return 0
  fi
  GH_REPO="$home" create_issue "type:chore,retro" "$title" "$title: retro" <<RETRO || return 1
The last issue of the iteration: what shipped against its goal, what moved on, and
what the process learns from it. Made with \`/ai-dev-process:close-iteration\`, when
the goal is reached. The iteration closes after it.

Acceptance criteria:

- The retro is in \`docs/iterations/\`, each learning in it is marked, and every
  follow-up it names is an issue.
- \`docs/roadmap.md\` was checked, and the retro says what changed, or that nothing did.
- No other issue of the iteration is open: each is closed, or went to the iteration
  whose goal it serves, or to none.

Needs: none.

Docs: a new retro in \`docs/iterations/\` with its row in the README, and \`docs/roadmap.md\`.
RETRO
}

# link_issues <owner/repo#n> <owner/repo#n> ...: writes into each of these
# issues a section that lists the others, for work that spans repositories
# (repositories.md). Run again, it replaces its own section and leaves the rest
# of the body as it is, also what was written below the section.
#
# It writes numbers only, never a title: a title from a private repository
# would reach a public one. Everything is read before anything is written.
link_issues() {
  local ref other issue current new i
  local -a refs bodies
  for ref in "$@"; do
    [[ "$ref" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+$ ]] \
      || { echo "'$ref' is not owner/repo#number; no issue was linked."; return 1; }
    case " ${refs[*]:-} " in *" $ref "*) ;; *) refs+=("$ref") ;; esac
  done
  [ "${#refs[@]}" -ge 2 ] || { echo "link_issues needs at least two issues; none was linked."; return 1; }

  for ref in "${refs[@]}"; do
    issue="$(gh api "repos/${ref%#*}/issues/${ref##*#}")" \
      || { echo "gh api issue failed: $ref could not be read; no issue was linked."; return 1; }
    current="$(jq '.body // ""' <<<"$issue")" \
      || { echo "gh api issue answered something that is not an issue, for $ref; no issue was linked."; return 1; }
    bodies+=("$current")               # as a JSON string, so nothing is trimmed
  done

  i=0
  for ref in "${refs[@]}"; do
    current="${bodies[$i]}"
    i=$((i + 1))
    new="$(for other in "${refs[@]}"; do [ "$other" = "$ref" ] || echo "- $other"; done \
      | jq -Rs --argjson body "$current" '
        ("<!-- linked issues -->\n## In the other repositories\n\n" + rtrimstr("\n")) as $section
        | "<!-- linked issues -->\r?\n## In the other repositories\r?\n(?:\r?\n- [^\\s/]+/[^\\s#]+#[0-9]+(?=\r?\n|\\z))*" as $old
        | if ($body | test($old)) then $body | sub($old; $section)
          else ($body | sub("\\s+\\z"; "") | if . == "" then "" else . + "\n\n" end) + $section end')" \
      || { echo "jq failed: the links for $ref were not written."; return 1; }
    if [ "$new" = "$current" ]; then
      echo "exists   the links in $ref"
      continue
    fi
    jq '{body: .}' <<<"$new" | gh api -X PATCH "repos/${ref%#*}/issues/${ref##*#}" --input - >/dev/null \
      || { echo "gh api edit issue failed: the links in $ref were not written."; return 1; }
    echo "linked   $ref"
  done
}

# show_on_board: brings the project's board up to date, and says nothing where none is
# configured. A board that is behind stops nothing, so it never fails.
show_on_board() {
  local script
  script="$(git rev-parse --show-toplevel 2>/dev/null)/scripts/process/sync-board.sh"
  if [ -n "$(conf_get board_owner)" ] && [ -n "$(conf_get board_number)" ] && [ -f "$script" ]; then
    bash "$script" || true
  fi
}

# handover_done <file> ...: the last line of a handover script. Removes the
# files it read and the script itself from the project folder, so only what
# has not run yet is left there. Then it shows on the board what the script did.
# Whatever fails before this line leaves everything in place, and the script can be
# run again.
handover_done() {
  local file root
  for file in "$@"; do
    if [ -f "$file" ]; then
      rm "$file" || { echo "rm failed: $file was not removed."; return 1; }
      echo "removed  ${file##*/}"
    else
      echo "gone     ${file##*/}"
    fi
  done
  # $0 may be relative to where the script was started, and it has changed
  # directory since; it lives beside the repository.
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  file="$(dirname "$root")/${0##*/}"
  if [ -f "$file" ]; then
    rm "$file" || { echo "rm failed: $file was not removed."; return 1; }
    echo "removed  ${file##*/}"
  fi
  show_on_board
}
