#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# What issue-ready.sh (one issue) and project-status.sh (the whole project)
# share: what an issue still lacks, what it waits for, whether somebody has
# started it, and which milestone is the current one. Read here and nowhere
# else, so both always say the same. Sourced after gh-issues.sh, not run on its
# own. Over REST (`gh api`) only.
#
# The script that sources it sets WORK to a temporary directory. What GitHub
# answered is kept there, so nothing is asked twice.

ok() { echo "ok       $1"; }
# On stderr, and exit code 2: no answer must never be read as an answer.
unknown() { echo "unknown  $1" >&2; exit 2; }

lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
key() { tr '/#' '__' <<<"$1"; }        # key <owner/repo…>: as part of a file name

# refused <path> <file with the error>: stops, and says why GitHub did not answer
refused() {
  local remedy
  if remedy="$(not_attached "$1" "$2")"; then unknown "$remedy"; fi
  unknown "gh api $1 failed: $(tail -n 1 "$2")"
}

# get <file> <path>: one answer of GitHub, all pages of a list as one list.
# Never called in a command substitution, where `exit` would end only that.
get() {
  gh api --paginate "$2" > "$1.pages" 2> "$1.err" || refused "$2" "$1.err"
  jq -se 'if length == 0 then error("empty") elif all(.[]; type == "array") then add
    elif length == 1 and (.[0] | type) == "object" then .[0] else error("unexpected") end' \
    < "$1.pages" > "$1.part" 2> "$1.err" || unknown "gh api $2 answered something unexpected"
  mv "$1.part" "$1"
}

# The lists of a repository, asked for once: MILESTONES_OF, BRANCHES_OF and
# PULLS_OF are the files. project-status.sh puts all pull requests there, not
# only the open ones, so whoever reads them looks at the state.
milestones_of() { MILESTONES_OF="$WORK/milestones.$(key "$1")"; [ -f "$MILESTONES_OF" ] || get "$MILESTONES_OF" "repos/$1/milestones?state=all&per_page=100"; }
branches_of() { BRANCHES_OF="$WORK/branches.$(key "$1")"; [ -f "$BRANCHES_OF" ] || get "$BRANCHES_OF" "repos/$1/branches?per_page=100"; }
pulls_of() { PULLS_OF="$WORK/pulls.$(key "$1")"; [ -f "$PULLS_OF" ] || get "$PULLS_OF" "repos/$1/pulls?state=open&per_page=100"; }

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
# Read up to the end of the first sentence, without what is in parentheses.
read_needs() {
  NEEDS_TEXT="$(line_of Needs "$1" | sed -E 's/\([^)]*\)//g; s/\.( .*)?$/./')"
  NEEDS=""
  NEEDS_GIVEN=1
  if grep -qiE '^none([^a-z]|$)' <<<"$NEEDS_TEXT"; then return 0; fi
  NEEDS="$(grep -oE '([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#[0-9]+|ADR-[0-9]+' <<<"$NEEDS_TEXT" | tr '\n' ' ')" || NEEDS=""
  [ -n "$NEEDS" ] || NEEDS_GIVEN=""
}

# complete <issue file>: the items of the definition of ready (workflow.md) that
# a script can read from the issue alone. Prints a line for each that holds, and
# fails at the first that does not, with MISSING saying which.
MISSING=""
complete() {
  local labels type milestone docs visual
  labels="$(jq -r '.labels[].name' "$1")"
  if grep -qx idea <<<"$labels"; then MISSING="label: it is still an \`idea\`; it has to be refined first"; return 1; fi
  ok "label: no \`idea\`"
  type="$(grep '^type:' <<<"$labels" | tr '\n' ' ')" || { MISSING="type: it has no \`type:\` label"; return 1; }
  ok "type: ${type% }"
  milestone="$(jq -r '.milestone.title // empty' "$1")"
  [ -n "$milestone" ] || { MISSING="milestone: it is in none, so nobody has decided that it is ready"; return 1; }
  [ "$(jq -r .milestone.state "$1")" = "open" ] || { MISSING="milestone: $milestone is closed"; return 1; }
  ok "milestone: $milestone"
  docs="$(line_of Docs "$1")"
  [ -n "$docs" ] || { MISSING="documents: it has no \`Docs:\` line that says which ones it changes, or \`none\`"; return 1; }
  ok "documents: $docs"
  visual="$(line_of Visual "$1")"              # shown, never missing
  [ -z "$visual" ] || ok "visual: $visual"
  read_needs "$1"
  [ -n "$NEEDS_TEXT" ] || { MISSING="needs: it has no \`Needs:\` line that names issues and ADRs, or \`none\`"; return 1; }
  [ -n "$NEEDS_GIVEN" ] || { MISSING="needs: \"$NEEDS_TEXT\" names no issue, no ADR, and not \`none\`"; return 1; }
  [ -n "$NEEDS" ] || ok "needs: none"
}

# maintainers_step <issue file>: succeeds when it is a step that changes no file and
# that the maintainer does (workflow.md). The only place that knows the label.
maintainers_step() { jq -e 'any(.labels[]; .name == "maintainer")' "$1" > /dev/null; }

# need_met <owner/repo> <reference>: succeeds when the issue is closed or the ADR
# accepted. WHY says what it is in either case. The repository is the one of the
# issue that names the reference.
WHY=""
need_met() {
  local ref="$2" repo home name status file code=0
  repo="${ref%#*}"
  repo="${repo:-$1}"
  case "$ref" in ADR-*) file="$WORK/need.$ref" ;; *) file="$WORK/need.$(key "$repo#${ref##*#}")" ;; esac
  if [ ! -f "$file.is" ]; then
    case "$ref" in
      ADR-*)
        home="$(conf_get home_repo)"
        home="${home:-$1}"
        [ -f "$WORK/adrs" ] || get "$WORK/adrs" "repos/$home/contents/docs/adr"
        name="$(jq -r --arg n "${ref#ADR-}-" 'first(.[] | .name | select(startswith($n))) // empty' "$WORK/adrs")"
        if [ -z "$name" ]; then
          echo "not in docs/adr/ of $home" > "$file.is"
        else
          get "$file" "repos/$home/contents/docs/adr/$name"
          status="$(jq -r '.content // "" | gsub("\\s"; "") | @base64d' "$file" \
            | sed -n 's/^[-* ]*Status:[* ]*//p' | head -n 1 | sed 's/[[:space:]]*$//')" || status=""
          echo "${status:-without a status}" > "$file.is"
        fi
        ;;
      *)
        get "$file" "repos/$repo/issues/${ref##*#}"
        jq -r '.state + (if .state_reason == "not_planned" then " as not planned" else "" end)' "$file" > "$file.is"
        ;;
    esac
  fi
  status="$(cat "$file.is")"
  WHY="$ref, which is $status"
  case "$ref" in
    ADR-*) [ "$(lower "$status")" = "accepted" ] || code=1 ;;
    *) case "$status" in closed*) ;; *) code=1 ;; esac ;;
  esac
  return "$code"
}

# pull_for <owner/repo> <number>: sets PULL to the open pull request for an
# issue, by its branch or by what it closes. Fails when there is none.
PULL=""
pull_for() {
  pulls_of "$1"
  PULL="$(jq -r --arg n "$2" 'first(.[] | select(.state != "closed") | select((.head.ref | test("/" + $n + "(-|$)"))
    or ((.body // "") | test("\\b(close[sd]?|fix(e[sd])?|resolve[sd]?):?\\s+#" + $n + "\\b"; "i"))) | .number) // empty' "$PULLS_OF")"
  [ -n "$PULL" ]
}

# started <owner/repo> <number> [<its checkout>]: succeeds when somebody works on
# the issue. WHY says how. Without a checkout, local branches are not known.
started() {
  local n="$2" found
  branches_of "$1"
  found="$(jq -r --arg n "$n" 'first(.[] | .name | select(test("/" + $n + "(-|$)"))) // empty' "$BRANCHES_OF")"
  if [ -n "$found" ]; then WHY="branch $found exists on the remote"; return 0; fi
  if [ -n "${3:-}" ]; then
    found="$(git -C "$3" for-each-ref --format='%(refname:short)' refs/heads | { grep -E "/$n(-|\$)" || true; } | head -n 1)"
    if [ -n "$found" ]; then WHY="branch $found exists in this checkout"; return 0; fi
  fi
  if pull_for "$1" "$n"; then WHY="pull request #$PULL is open for it"; return 0; fi
  return 1
}

# first_first: the order in which the issues of a milestone are taken, and the
# only place that says so. Reads and writes a list of issues.
first_first() { jq 'map(select(.pull_request == null)) | sort_by(.number)'; }

# By the numbers in a title: 002, 002b, 003, and 0.9.0 before 0.10.0
BY_TITLE='def by_title: [scan("[0-9]+|[^0-9]+") | (tonumber? // .)];'

# current_milestone <owner/repo>…: sets MILESTONE to the title of the current
# iteration, the open milestone with the lowest number in any of them, or to
# nothing; and MILESTONE_CLOSED to how many of its issues are closed.
MILESTONE=""
MILESTONE_CLOSED=0
current_milestone() {
  local repo
  local -a files
  for repo in "$@"; do milestones_of "$repo"; files+=("$MILESTONES_OF"); done
  MILESTONE="$(jq -rs "$BY_TITLE"'add | map(select(.state == "open") | .title) | unique | sort_by(by_title) | first // empty' "${files[@]}")"
  MILESTONE_CLOSED="$(jq -s --arg t "$MILESTONE" 'add | map(select(.title == $t) | .closed_issues // 0) | add // 0' "${files[@]}")"
}
