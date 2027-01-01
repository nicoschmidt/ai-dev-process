#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# What after-merge.sh (one branch) and clean-up.sh (the whole project) share:
# when a branch may be deleted is decided here and nowhere else, and so is
# what is said about what the pull requests left open, and when an iteration is
# closed. Sourced after gh-issues.sh and issue-state.sh, not run on its own.
# update_main and clean_branch work in the repository of the current directory,
# name the step that failed, and return non-zero then.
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

# close_iterations: closes each open iteration whose issues are all closed, the retro
# among them, and says so where only the retro is left. It looks at all of them, not
# only at that of a branch: the last issue may have had none, and a call that failed
# after the branch was deleted is made up for by the next cleanup. It leaves one open,
# and says why, when it has no retro or when this session may not read all its issues.
#
# What fails here is said and changes nothing else: the cleanup is done by then.
# issue-state.sh ends the script where GitHub gives no answer, so it is used in a
# subshell, and each iteration has its own.
close_iterations() {
  local dir number
  dir="$(mktemp -d)"
  if ( WORK="$dir"; project; iterations
       jq -r 'map(select(.pull_request == null and .state == "open" and all(.labels[]; .name != "idea"))) | sort_by(.number) | .[].number' \
         "$ITERATIONS" > "$WORK/open" ); then
    while IFS= read -r number; do
      ( WORK="$dir"; project; iterations; close_iteration "$number" ) || true
    done < "$dir/open"
  fi
  rm -rf "$dir"
}

close_iteration() {    # close_iteration <number>: one of them
  local title name left
  sub_issues "$1"
  title="$(jq -r --argjson n "$1" '.[] | select(.number == $n) | .title' "$ITERATIONS")"
  name="the iteration '$title' ($(ref "$HOME_REPO" "$1"))"
  left="$(jq -r 'def retro: any(.labels[]; .name == "retro");
    if length == 0 then "nothing"
    elif any(.[]; .state == "open" and (retro | not)) then "work"
    elif any(.[]; retro) | not then "no retro"
    elif all(.[]; retro) and any(.[]; .state == "open") then "nothing"
    elif any(.[]; .state == "open") then "retro" else "closed" end' "$SUB_ISSUES")" || left=""
  case "$left" in
    nothing|work) ;;                   # not planned yet, or under way
    retro) echo "finished $name has only its retro left: /ai-dev-process:close-iteration" ;;
    "no retro") echo "open     $name has no open issue left, and no retro, so it stays open: /ai-dev-process:close-iteration" ;;
    closed)
      if gh api -X PATCH "repos/$HOME_REPO/issues/$1" -f state=closed -f state_reason=completed > /dev/null; then
        echo "closed   $name: all its issues are closed"
      else
        echo "unknown  gh api edit issue failed: $name is finished and was not closed; the next cleanup tries again"
      fi
      ;;
    *) echo "unknown  the issues of $name could not be read" ;;
  esac
}
