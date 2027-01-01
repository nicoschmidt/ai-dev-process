#!/usr/bin/env bash
# Run the commands with which plan-iteration and refine-backlog tell a session to
# read issues, as they stand in the skills, with a stand-in for gh. It refuses
# everything but `gh api`, as a cloud session is refused it, and returns pull
# requests among the issues, as GitHub does. Asks GitHub nothing.
#
#   bash tests/test-read-commands.sh

set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
FAILURES=0

# The stand-in: filters $WORK/<owner>_<repo>.json by the query, two entries a page,
# and only the first page without --paginate. --jq runs once for each page.
mkdir -p "$WORK/bin"
export STATE="$WORK"
cat > "$WORK/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
[ "$1" = "api" ] || { echo "GraphQL is refused here: gh $*" >&2; exit 1; }
shift
all=""; path=""; filter="."
while [ $# -gt 0 ]; do
  case "$1" in --paginate) all=1 ;; --jq) filter="$2"; shift ;; *) path="$1" ;; esac
  shift
done
repo="$(cut -d/ -f2,3 <<<"${path%%\?*}" | tr / _)"
what="$(cut -d/ -f4 <<<"${path%%\?*}")"
q="&${path#*\?}&"
[ "$what" = issues ] || { echo "unexpected path: $path" >&2; exit 2; }
jq -c --arg q "$q" '.
    | map(select(($q | contains("&state=open&") | not) or .state == "open"))
    | map(select(($q | contains("&labels=idea&") | not) or any(.labels[]; .name == "idea")))
    | map(select(($q | contains("&labels=iteration&") | not) or any(.labels[]; .name == "iteration")))
  | if length == 0 then [] else range(0; length; 2) as $i | .[$i:$i + 2] end' "$STATE/$repo.json" \
  | { if [ -n "$all" ]; then cat; else head -n 1; fi; } | jq -rc "$filter"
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

# project <owner_repo> <first number>: one of each kind; a pull request has labels
# like an issue. A planned one names its parent, the others have no such field.
project() {
  jq -n --argjson n "$2" '
    def issue($i; $t; $labels; $parent): {number: ($n + $i), title: $t, body: "Text of \($t).", state: "open",
      created_at: "2026-03-01T10:00:00Z", labels: ($labels | map({name: .}))}
      + (if $parent then {parent_issue_url: "https://api.github.com/repos/o/home/issues/3"} else {} end);
    def iteration($i; $t; $state; $done): issue($i; $t; ["iteration"]; null)
      + {state: $state, body: "Goal of \($t).\n\nMore.", sub_issues_summary: {total: 4, completed: $done}};
    "a parent" as $m
    | [iteration(20; "001 First"; "closed"; 4), iteration(21; "002 Import"; "closed"; 4), iteration(22; "003 Export"; "open"; 1),
        issue(0; "Dark mode"; ["idea"]; null), issue(1; "Blocks too long"; ["idea", "process"]; null),
        issue(2; "Sort the list"; ["type:feature"]; null), issue(3; "Planned"; ["type:bug"]; $m),
        (issue(4; "feat: pull request"; []; null) | .pull_request = {}),
        (issue(5; "feat: labelled pull request"; ["idea"]; null) | .pull_request = {}),
        issue(6; "An idea in the iteration"; ["idea"]; $m), issue(7; "Print"; ["type:feature", "process"]; null),
        (issue(8; "Closed idea"; ["idea"]; null) | .state = "closed"),
        (issue(9; "Closed"; ["type:bug"]; null) | .state = "closed")]' > "$WORK/$1.json"
}
project o_home 10
project o_app 40

# block <skill>: its first block of commands that reads issues
block() {
  awk '/^ *```bash$/ { block = ""; on = 1; next }
       /^ *```$/ { if (on && !done && block ~ /gh (api|issue list)/) { printf "%s", block; done = 1 } on = 0; next }
       on { block = block $0 "\n" }' "$SRC/plugins/ai-dev-process/skills/$1/SKILL.md"
}

echo "plan-iteration: the refined issues without an iteration"
block plan-iteration | sed 's|<owner>/<repo>|o/home|g; s|<home_repo>|o/home|g' > "$WORK/plan.sh"
out="$(bash "$WORK/plan.sh" 2>&1)"; code=$?
check "runs with gh api alone" "0" "$code"
check "names them all, without ideas, pull requests, iterations and planned ones" \
  "#12  Sort the list  [type:feature] #17  Print  [type:feature, process]" "$(grep '^#' <<<"$out" | tr '\n' ' ' | sed 's/ $//')"
check "and every iteration with its goal, on the second page too" \
  "001 First  [closed, 0 open]  Goal of 001 First./002 Import  [closed, 0 open]  Goal of 002 Import./003 Export  [open, 3 open]  Goal of 003 Export./" \
  "$(grep -E '^00[123] ' <<<"$out" | tr '\n' '/')"

echo "refine-backlog: the ideas of every repository"
block refine-backlog | sed 's|<home_repo> <member_repos>|o/home o/app|' > "$WORK/refine.sh"
out="$(bash "$WORK/refine.sh" 2>&1)"; code=$?
check "runs with gh api alone" "0" "$code"
check "names them all, without pull requests and closed ones" "== o/home 10 11 16 == o/app 40 41 46" \
  "$(jq -Rr 'if startswith("==") then . else fromjson | .number end' <<<"$out" | tr '\n' ' ' | sed 's/ $//')"
check "with what refining needs" \
  '{"number":11,"title":"Blocks too long","body":"Text of Blocks too long.","labels":["idea","process"],"created_at":"2026-03-01T10:00:00Z"}' \
  "$(grep '"number":11,' <<<"$out")"

rm -rf "$WORK"
echo
if [ "$FAILURES" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$FAILURES check(s) failed"
  exit 1
fi
