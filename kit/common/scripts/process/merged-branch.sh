#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# What after-merge.sh (one branch) and clean-up.sh (the whole project) share:
# when a branch may be deleted is decided here and nowhere else, and so is
# what is said about what the pull requests left open and about the milestones
# of their issues. Sourced after
# gh-issues.sh, not run on its own. update_main and clean_branch work in the
# repository of the current directory, name the step that failed, and return
# non-zero then.
#
# Why not `git branch -d`: a rebase or squash merge rewrites the commits, so
# git calls the branch "not fully merged" although its content is on main,
# and the usual answer, `git branch -D`, throws away whatever was not pushed.
# The pull request's head commit is exact under every merge method.

# update_main: switch to main and fast-forward it to origin/main
update_main() {
  git fetch -q --prune origin || { echo "git fetch failed: could not update from origin" >&2; return 1; }
  git switch -q main || { echo "git switch failed: could not switch to main" >&2; return 1; }
  git merge -q --ff-only origin/main >/dev/null \
    || { echo "git merge --ff-only failed: main could not be fast-forwarded to origin/main" >&2; return 1; }
}

# clean_branch <owner/repo> <branch>: deletes the branch, locally and on the
# remote, only where it is at the last commit of its merged pull request.
# Whatever stays is named with the reason. Expects update_main to have run.
# Sets MERGED_PR to the number of the merged pull request and MERGED_PULL to
# what GitHub says about it, or both to nothing.
MERGED_PR=""
MERGED_PULL=""
clean_branch() {
  local repo="$1" branch="$2" query prs pr head other local_sha remote remote_sha worktree ahead
  MERGED_PR=""
  MERGED_PULL=""
  query="$(jq -rn --arg h "${repo%%/*}:$branch" '$h | @uri')"
  prs="$(gh api "repos/$repo/pulls?state=all&head=$query&per_page=100")" \
    || { echo "gh api pulls failed: could not ask GitHub whether $branch was merged" >&2; return 1; }
  prs="$(jq --arg b "$branch" 'map(select(.head.ref == $b))' <<<"$prs")" \
    || { echo "gh api pulls failed: its answer is not a list of pull requests" >&2; return 1; }
  pr="$(jq -r 'map(select(.merged_at != null)) | sort_by(.merged_at) | last | .number // empty' <<<"$prs")"
  head="$(jq -r 'map(select(.merged_at != null)) | sort_by(.merged_at) | last | .head.sha // empty' <<<"$prs")"

  if [ -z "$pr" ]; then
    other="$(jq -r 'sort_by(.number) | (map(select(.state == "open")) | last) // last
      | if . == null then "GitHub has no merged pull request for it, and no open one"
        elif .state == "open" then "pull request #\(.number) is open"
        else "pull request #\(.number) was closed without merge" end' <<<"$prs")"
    ahead=0
    if git rev-parse -q --verify "refs/heads/$branch" >/dev/null; then
      ahead="$(git rev-list --count "refs/heads/$branch" --not --remotes=origin)"
    fi
    [ "$ahead" -eq 0 ] || other="$other; commits not pushed: $ahead"
    echo "kept     $branch: $other"
    return 0
  fi

  MERGED_PR="$pr"
  MERGED_PULL="$(jq 'map(select(.merged_at != null)) | sort_by(.merged_at) | last' <<<"$prs")"

  # The local branch
  if local_sha="$(git rev-parse -q --verify "refs/heads/$branch")"; then
    worktree="$(git for-each-ref --format='%(worktreepath)' "refs/heads/$branch")"
    if [ "$local_sha" != "$head" ]; then
      echo "kept     $branch (local): it is at ${local_sha:0:7}, pull request #$pr ended at ${head:0:7};"
      echo "         look at what is not merged: git log --oneline $head..$branch"
    elif [ -n "$worktree" ]; then
      echo "kept     $branch (local), merged as #$pr: it is checked out in $worktree"
    else
      git branch -D "$branch" >/dev/null || { echo "git branch -D failed: could not delete $branch" >&2; return 1; }
      echo "deleted  $branch (local), merged as #$pr"
    fi
  else
    echo "gone     $branch (local)"
  fi

  # The remote branch
  remote="$(git ls-remote --heads origin "refs/heads/$branch")" \
    || { echo "git ls-remote failed: could not read the branches on origin" >&2; return 1; }
  remote_sha="${remote%%[[:space:]]*}"
  if [ -z "$remote" ]; then
    echo "gone     $branch (remote)"
  elif [ "$remote_sha" = "$head" ]; then
    git push origin --delete "$branch" >/dev/null 2>&1 \
      || { echo "git push --delete failed: could not delete $branch on origin" >&2; return 1; }
    git fetch --prune origin >/dev/null 2>&1 || true
    echo "deleted  $branch (remote)"
  else
    echo "kept     $branch (remote): it has commits pull request #$pr did not merge"
  fi
}

# report_left_open: names what the text of the merged pull request left open:
# boxes that are not ticked, and lines with the placeholder of workflow.md for
# what only the maintainer can check. Nothing in a comment or a code block
# counts. The pull request can still be edited, so its link is given.
report_left_open() {
  local open
  open="$(jq -r '.body // ""' <<<"$MERGED_PULL" | awk '
    function trimmed(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    { sub(/\r$/, "") }
    fence != "" { if (substr(trimmed($0), 1, 3) == fence) fence = ""; next }
    {
      line = $0; text = ""
      while (line != "") {
        if (comment) {
          i = index(line, "-->"); if (!i) break
          line = substr(line, i + 3); comment = 0
        } else {
          i = index(line, "<!--"); if (!i) { text = text line; break }
          text = text substr(line, 1, i - 1); line = substr(line, i + 4); comment = 1
        }
      }
      text = trimmed(text)
      if (text ~ /^(```|~~~)/) { fence = substr(text, 1, 3); next }
      item = text; sub(/^([-*+]|[0-9]+[.)])[ \t]+/, "", item)
      if (item != text && item ~ /^\[ \]([ \t]|$)/) { print item; next }
      plain = text; gsub(/`[^`]*`/, "", plain)      # a text about the placeholder is none
      if (tolower(plain) ~ /_to be filled in by the maintainer_/) print item
    }')" || { echo "unknown  the text of pull request #$MERGED_PR could not be read"; return 0; }
  [ -n "$open" ] || return 0
  echo "open     pull request #$MERGED_PR was merged with this left open; it can still be filled in:"
  echo "         $(jq -r '.html_url // empty' <<<"$MERGED_PULL")"
  sed 's/^/           /' <<<"$open"
}

# issue_of <branch>: the number of its issue, or nothing
issue_of() { sed -n 's|^[a-z]*/\([0-9][0-9]*\)-.*|\1|p' <<<"$1"; }

# note_milestone <owner/repo> <branch>: remembers the milestone of the merged
# branch's issue for report_milestones. A failure is said and changes nothing
# else: the cleanup is done by then.
MERGED_MILESTONES=""                   # lines of "<owner/repo> <title>"
note_milestone() {
  local number issue title
  number="$(issue_of "$2")"
  [ -n "$number" ] || return 0
  if ! issue="$(gh api "repos/$1/issues/$number")" \
    || ! title="$(jq -r '.milestone.title // empty' <<<"$issue")"; then
    echo "unknown  gh api issue failed: the milestone of #$number in $1 could not be read"
    return 0
  fi
  [ -n "$title" ] || return 0
  grep -qxF "$1 $title" <<<"$MERGED_MILESTONES" || MERGED_MILESTONES="$MERGED_MILESTONES$1 $title
"
}

# open_issues <title> <owner/repo>: sets OPEN_ISSUES to how many issues are
# open in the repository's open milestone of that title, and to nothing when it
# has none. The milestone's own count includes pull requests, so it only says
# whether there is something to count. Fails when gh does.
OPEN_ISSUES=""
open_issues() {
  local milestone issues
  OPEN_ISSUES=""
  milestone_state "$1" "$2" || return 1
  [ "$MILESTONE_STATE" = "open" ] || return 0
  milestone="$(jq -r --arg t "$1" 'first(.[] | select(.title == $t)) | "\(.number) \(.open_issues)"' <<<"$MILESTONES")" || return 1
  if [ "${milestone#* }" = "0" ]; then OPEN_ISSUES=0; return 0; fi
  issues="$(gh api "repos/$2/issues?milestone=${milestone% *}&state=open&per_page=100")" \
    || { echo "gh api issues failed for $2."; return 1; }
  OPEN_ISSUES="$(jq 'map(select(.pull_request == null)) | length' <<<"$issues")" \
    || { echo "gh api issues answered something that is not a list, for $2."; return 1; }
}

# report_milestones: one line for each remembered milestone that has no open
# issue left where a branch was cleaned up, and nothing for the others. It
# closes nothing: close-iteration writes the retro first.
report_milestones() {
  local title repo empty elsewhere unread closed
  while IFS= read -r title; do
    [ -n "$title" ] || continue
    empty="" elsewhere="" unread="" closed=""
    while IFS= read -r repo; do
      if ! open_issues "$title" "$repo"; then
        unread="$unread, $repo"
      elif [ "$MILESTONE_STATE" = "closed" ]; then
        closed="$closed, $repo"
      elif [ "${OPEN_ISSUES:-0}" -gt 0 ]; then
        elsewhere="$elsewhere, $repo ($OPEN_ISSUES)"
      elif [ -n "$OPEN_ISSUES" ] && grep -qxF "$repo $title" <<<"$MERGED_MILESTONES"; then
        empty="$empty, $repo"
      fi
    done < <(project_repos)
    [ -n "$empty" ] || continue
    if [ -n "$elsewhere" ]; then
      echo "empty    milestone '$title' has no open issue left in ${empty#, }; still open in ${elsewhere#, }"
    elif [ -n "$closed" ]; then          # the retro is written; this one was forgotten
      echo "empty    milestone '$title' has no open issue left in ${empty#, }, and is closed already in ${closed#, }: it was forgotten when the iteration was closed"
    elif [ -z "$unread" ]; then
      echo "finished milestone '$title' has no open issue left in any repository; its retro is due: /ai-dev-process:close-iteration"
    fi
    [ -z "$unread" ] \
      || echo "unknown  milestone '$title' has no open issue left in ${empty#, }; not known for ${unread#, }"
  done < <(sed 's/^[^ ]* //' <<<"$MERGED_MILESTONES" | sort -u)
}
