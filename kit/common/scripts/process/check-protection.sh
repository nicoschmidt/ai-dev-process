#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# Ask GitHub whether `main` is protected in every repository of the project
# (.ai-dev-process.conf; without one, the repository this runs in).
# Read-only, over REST.
#
#   bash scripts/process/check-protection.sh
#
# Protected means that the rules that apply to `main` require a pull request,
# require the check `CI passed`, and block force pushes. The rules come from
# rulesets; classic branch protection is not read.
#
# GitHub does not offer rulesets for a private repository on every plan. Then
# the gap is a process deviation, and this prints its text. The deviation is
# recorded in the CLAUDE.md of the home repository, which every session of the
# project loads, and is recognised there by its first sentence.
#
# Exits zero when every repository is protected or has its deviation recorded.

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel)"
cd "$ROOT"
# shellcheck source=gh-issues.sh
source "$HERE/gh-issues.sh"
issues_connect || exit 1

ERR="$(mktemp)"
trap 'rm -f "$ERR"' EXIT

fail() { echo "$1 failed for $2: $(cat "$ERR")" >&2; exit 1; }

# The CLAUDE.md that holds the project's deviations.
home="$(conf_get home_repo)"
home="${home:-$GH_REPO}"
claude="CLAUDE.md"
if grep -qx 'role member' .ai-dev-process.lock 2>/dev/null; then
  claude="../${home##*/}/CLAUDE.md"
fi
deviations=""
if [ -f "$claude" ]; then
  deviations="$(tr -s '[:space:]' ' ' < "$claude")"   # the sentence may be wrapped
else
  echo "note: no $claude here, so no recorded deviation can be read"
fi

sentence() { printf '`main` of `%s` is not protected on GitHub' "$1"; }
recorded() { case "$deviations" in *"$(sentence "$1")"*) return 0 ;; *) return 1 ;; esac; }

open=0
unavailable=""

# report <repository> <finding>: the line for a repository without protection
report() {
  if recorded "$1"; then
    echo "$1: $2; recorded as a deviation"
  else
    echo "$1: $2"
    open=$((open + 1))
  fi
}

while IFS= read -r repo; do
  if ! rules="$(gh api "repos/$repo/rules/branches/main?per_page=100" 2>"$ERR")"; then
    # A rate limit is a 403 too, so the status alone does not say it is the plan.
    if grep -q 'HTTP 403' "$ERR" && grep -q 'Upgrade to GitHub' "$ERR"; then
      report "$repo" "not possible on this plan (403); the pre-commit hook and the maintainer's merge hold instead"
      recorded "$repo" || unavailable="$unavailable $repo"
      continue
    fi
    fail "gh api rules" "$repo"
  fi
  missing="$(jq -r '
    if type != "array" then error("not a list of rules") else . end
    | [ (if any(.[]; .type == "pull_request") then empty
         else "require a pull request" end),
        (if any(.[]; .type == "required_status_checks"
                and any(.parameters.required_status_checks[]?; .context == "CI passed")) then empty
         else "require the check CI passed" end),
        (if any(.[]; .type == "non_fast_forward") then empty
         else "block force pushes" end) ]
    | join(", ")' <<<"$rules" 2>"$ERR")" || fail "reading the rules" "$repo"
  if [ -z "$missing" ]; then
    echo "$repo: protected"
    continue
  fi

  finding="not protected; missing: $missing"
  if [ "$(jq 'length' <<<"$rules")" -eq 0 ]; then finding="not protected; no rules apply to main"; fi
  rulesets="$(gh api "repos/$repo/rulesets?per_page=100" 2>"$ERR")" || fail "gh api rulesets" "$repo"
  inactive="$(jq -r '
    [ .[] | select(.target == "branch" and .enforcement != "active")
      | "the ruleset \"\(.name)\" is " + (if .enforcement == "disabled" then "disabled" else "not active" end) ]
    | join(", ")' <<<"$rulesets" 2>"$ERR")" || fail "reading the rulesets" "$repo"
  report "$repo" "$finding${inactive:+; $inactive}"
done < <(project_repos)

if [ "$open" -eq 0 ]; then exit 0; fi

if [ -n "$unavailable" ]; then
  echo
  echo "Where a ruleset is not possible, copy this to 'Process deviations' in the"
  echo "CLAUDE.md of $home, its first sentence unchanged:"
  for repo in $unavailable; do
    echo
    echo "- **$(sentence "$repo").**"
    echo "  The plan offers no ruleset for this repository. Instead, the pre-commit hook"
    echo "  refuses commits on \`main\` in every clone that has \`core.hooksPath\` set, and"
    echo "  the maintainer merges only when \`CI passed\` is green."
  done
fi
if [ "$open" -gt "$(wc -w <<<"$unavailable")" ]; then
  echo
  echo "To protect main: Settings → Rules → Rulesets, as docs/adopting.md of ai-dev-process says."
fi
exit 1
