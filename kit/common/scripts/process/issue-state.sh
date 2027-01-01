#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# What issue-ready.sh (one issue) and project-status.sh (the whole project)
# share: what an issue still lacks, what it waits for, whether somebody has
# started it, and which iteration is the current one, with its issues in order. Read
# here and nowhere else, so both always say the same. Sourced after gh-issues.sh, not
# run on its own. Over REST (`gh api`) only.
#
# The script that sources it sets WORK to a temporary directory, and calls
# issues_connect and project first. What GitHub answered is kept in WORK, so nothing
# is asked twice.

ok() { echo "ok       $1"; }
# On stderr, and exit code 2: no answer must never be read as an answer.
unknown() { echo "unknown  $1" >&2; exit 2; }

lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
key() { tr '/#' '__' <<<"$1"; }        # key <owner/repo…>: as part of a file name

# project: sets REPOS to the repositories of the project, and HOME_REPO
REPOS=()
HOME_REPO=""
project() {
  local repo
  REPOS=()
  while IFS= read -r repo; do REPOS+=("$repo"); done < <(project_repos)
  HOME_REPO="${REPOS[0]}"
}

# ref <owner/repo> <number>: how an issue is named; short in a project of one
ref() { if [ "${#REPOS[@]}" -eq 1 ] && [ "$1" = "$HOME_REPO" ]; then echo "#$2"; else echo "$1#$2"; fi; }

# checkout_of <owner/repo>: its directory, this one or beside it in the project
# folder, or nothing
checkout_of() {
  local root dir
  root="$(git rev-parse --show-toplevel)"
  for dir in "$root" "$(dirname "$root")/${1##*/}"; do
    [ -e "$dir/.git" ] || continue
    if [ "$(cd "$dir" && lower "$(repo_from_remote)")" = "$(lower "$1")" ]; then echo "$dir"; return 0; fi
  done
}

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

# together <function> <argument>…: runs it for every argument at the same time
# and stops when one of them failed, which has said why. What several say alike,
# such as that a repository is not attached, is printed once.
together() {
  local run="$1" arg pid failed=""
  local -a pids
  shift
  : > "$WORK/messages"
  for arg in "$@"; do ( "$run" "$arg" 2>> "$WORK/messages" ) & pids+=("$!"); done
  for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
  awk '!seen[$0]++' "$WORK/messages" >&2
  [ -z "$failed" ] || exit 2
}

# The lists of a repository, asked for once: BRANCHES_OF and PULLS_OF are the
# files. project-status.sh puts all pull requests there, not
# only the open ones, so whoever reads them looks at the state.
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

# complete <issue file> [<its iteration>]: the items of the definition of ready
# (workflow.md) that a script can read from the issue and its iteration. Prints a line
# for each that holds, and fails at the first that does not, with MISSING saying
# which. Whoever found the issue in an iteration gives the title, and it is not
# looked up again.
MISSING=""
complete() {
  local labels type docs visual
  labels="$(jq -r '.labels[].name' "$1")"
  if grep -qx idea <<<"$labels"; then MISSING="label: it is still an \`idea\`; it has to be refined first"; return 1; fi
  ok "label: no \`idea\`"
  type="$(grep '^type:' <<<"$labels" | tr '\n' ' ')" || { MISSING="type: it has no \`type:\` label"; return 1; }
  ok "type: ${type% }"
  if [ -n "${2:-}" ]; then ITS_ITERATION="$2"; else iteration_of "$1" || return 1; fi
  ok "iteration: $ITS_ITERATION"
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
  local ref="$2" repo name status file code=0
  repo="${ref%#*}"
  repo="${repo:-$1}"
  case "$ref" in ADR-*) file="$WORK/need.$ref" ;; *) file="$WORK/need.$(key "$repo#${ref##*#}")" ;; esac
  if [ ! -f "$file.is" ]; then
    case "$ref" in
      ADR-*)
        [ -f "$WORK/adrs" ] || get "$WORK/adrs" "repos/$HOME_REPO/contents/docs/adr"
        name="$(jq -r --arg n "${ref#ADR-}-" 'first(.[] | .name | select(startswith($n))) // empty' "$WORK/adrs")"
        if [ -z "$name" ]; then
          echo "not in docs/adr/ of $HOME_REPO" > "$file.is"
        else
          get "$file" "repos/$HOME_REPO/contents/docs/adr/$name"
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

# started <owner/repo> <number>: succeeds when somebody works on the issue. WHY
# says how. Local branches count in the repository's checkout in the project folder,
# whichever repository this runs in; without one they are not known.
started() {
  local n="$2" found dir
  branches_of "$1"
  found="$(jq -r --arg n "$n" 'first(.[] | .name | select(test("/" + $n + "(-|$)"))) // empty' "$BRANCHES_OF")"
  if [ -n "$found" ]; then WHY="branch $found exists on the remote"; return 0; fi
  dir="$(checkout_of "$1")"
  if [ -n "$dir" ]; then
    found="$(git -C "$dir" for-each-ref --format='%(refname:short)' refs/heads | { grep -E "/$n(-|\$)" || true; } | head -n 1)"
    if [ -n "$found" ]; then WHY="branch $found exists on this machine"; return 0; fi
  fi
  if pull_for "$1" "$n"; then WHY="pull request #$PULL is open for it"; return 0; fi
  return 1
}

# By the numbers in a title: 002, 002b, 003, and 0.9.0 before 0.10.0
BY_TITLE='def by_title: [scan("[0-9]+|[^0-9]+") | (tonumber? // .)];'

# --- iterations (iterations.md): issues of the home repository with the label
# `iteration`. Their sub-issues are the work, in order.

is_iteration() { jq -e 'any(.labels[]; .name == "iteration")' "$1" > /dev/null; }   # <issue file>
is_retro() { jq -e 'any(.labels[]; .name == "retro")' "$1" > /dev/null; }           # <issue file>

# iterations: sets ITERATIONS to the file with all of them, open and closed
iterations() {
  ITERATIONS="$WORK/iterations"
  [ -f "$ITERATIONS" ] || get "$ITERATIONS" "repos/$HOME_REPO/issues?labels=iteration&state=all&per_page=100"
}

# current_iteration: sets ITERATION to the title of the current one and
# ITERATION_NUMBER to its number: open, not an `idea`, the lowest number in the
# title. Both are empty when there is none.
ITERATION=""
ITERATION_NUMBER=""
current_iteration() {
  local found
  iterations
  found="$(jq -r "$BY_TITLE"'map(select(.pull_request == null and .state == "open" and all(.labels[]; .name != "idea")))
    | sort_by(.title | by_title) | first | if . == null then empty else "\(.number) \(.title)" end' "$ITERATIONS")"
  ITERATION_NUMBER="${found%% *}"
  ITERATION="${found#* }"
}

# sub_issues <number of an iteration>: sets SUB_ISSUES to the file with its
# issues, in the order GitHub keeps, which is the order of the work. Each has its
# repository as .repo. GitHub leaves out what this session may not read, without a
# word, but counts it: a list that is not complete is no answer.
sub_issues() {
  local total count
  SUB_ISSUES="$WORK/sub-issues.$1"
  [ ! -f "$SUB_ISSUES" ] || return 0
  iterations
  get "$SUB_ISSUES.all" "repos/$HOME_REPO/issues/$1/sub_issues?per_page=100"
  total="$(jq --argjson n "$1" 'first(.[] | select(.number == $n)) | .sub_issues_summary.total // 0' "$ITERATIONS")"
  count="$(jq length "$SUB_ISSUES.all")"
  [ "$total" = "$count" ] || unknown "GitHub counts $total issues in the iteration $(ref "$HOME_REPO" "$1") and lists $count, so this session may not read all of them. It needs every repository of the project: ${REPOS[*]}"
  # The spelling of .ai-dev-process.conf, so that a repository has one name here.
  jq --arg repos "${REPOS[*]}" '($repos | split(" ")) as $known
    | map((.repository_url | sub(".*/repos/"; "")) as $r
      | . + {repo: (first($known[] | select(ascii_downcase == ($r | ascii_downcase))) // $r)})' "$SUB_ISSUES.all" > "$SUB_ISSUES"
}

# iteration_of <issue file>: sets ITS_ITERATION and ITS_NUMBER to the planned, open
# iteration the issue is in. Fails when there is none, with MISSING saying why.
ITS_ITERATION=""
ITS_NUMBER=""
iteration_of() {
  local url repo title
  ITS_ITERATION=""
  # First, because a parent in a repository nobody can read here looks like none.
  iterations
  url="$(jq -r '.parent_issue_url // empty' "$1")"
  [ -n "$url" ] || { MISSING="iteration: it is in none, so nobody has decided that it is ready"; return 1; }
  ITS_NUMBER="${url##*/}"
  repo="${url#*/repos/}"
  repo="${repo%/issues/*}"
  jq --argjson n "$ITS_NUMBER" 'first(.[] | select(.number == $n)) // empty' "$ITERATIONS" > "$WORK/parent"
  if [ "$(lower "$repo")" != "$(lower "$HOME_REPO")" ] || [ ! -s "$WORK/parent" ]; then
    MISSING="iteration: it belongs to $(ref "$repo" "$ITS_NUMBER"), which is no iteration"
    return 1
  fi
  title="$(jq -r .title "$WORK/parent")"
  [ "$(jq -r .state "$WORK/parent")" = "open" ] || { MISSING="iteration: $title is closed"; return 1; }
  if jq -e 'any(.labels[]; .name == "idea")' "$WORK/parent" > /dev/null; then
    MISSING="iteration: $title is still an \`idea\`, so it is not planned"
    return 1
  fi
  ITS_ITERATION="$title"
}
