#!/usr/bin/env bash
# Managed by ai-dev-process.
#
# What after-merge.sh (one branch) and clean-up.sh (the whole project) share:
# when a branch may be deleted is decided here and nowhere else. Sourced, not
# run on its own. Both functions work in the repository of the current
# directory, name the step that failed, and return non-zero then.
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
clean_branch() {
  local repo="$1" branch="$2" query prs pr head other local_sha remote remote_sha worktree ahead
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
