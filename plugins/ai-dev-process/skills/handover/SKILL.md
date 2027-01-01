---
name: handover
description: Hand a GitHub-facing step to the maintainer ready to run - a new issue with its label and iteration set, a pull request after work on a branch, or the cleanup after a merge. Use whenever work needs to reach GitHub, before saying "create an issue" or "open a PR", which are never acceptable on their own.
---

# Handover

The contract is `.claude/rules/process/handover.md`: the maintainer reads,
judges and pastes; the assistant composes everything. A handover is
**content in a file beside the repository** plus **one copy-paste block with
real values**. Never an instruction.

**Where the project's rules still call an iteration a milestone**, it runs a release
before 0.6.0: say so and suggest the upgrade (`adopt-process`). Until then its own rules
and helpers win over what is written here.

Before writing any command, check the facts it depends on instead of
remembering them: the remote (`git remote get-url origin`), the current branch,
the issue number, the titles of the open iterations
(`gh api "repos/<home_repo>/issues?labels=iteration&per_page=100" --jq '.[].title'`),
the repositories in `.ai-dev-process.conf`.

**Every handover removes what it brought**, once it succeeded. A script ends
with `handover_done <file> …`, which removes the bodies it read and the script
itself, and brings the project's board up to date where there is one; a block removes
a file behind the command that used it (`… && rm …`).
A file that has to stay for a later step is named, with the step that removes
it. A project on a release before 0.5.0 has no `handover_done`: end the script
with `rm` of the same files there.

Every block runs in the project folder and names no absolute path: it starts
with `cd <repository>` (the repository's directory in the project folder) and
ends with `cd ..`, so the next block starts there again; a `gh` call aimed at
another repository carries `--repo`. A script lives in
the project folder and starts with `cd "$(dirname "$0")/<repository>"`, so it
runs from anywhere. An issue in another repository of the project is created
with `GH_REPO=<owner>/<repo>` in front of the script.

## A new issue

1. Write the body to `issue-<slug>-body.md` in the project folder, following
   the issue form's headings. Acceptance criteria must be checkable.
2. Write `create-<slug>.sh` in the project folder:

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cd "$(dirname "$0")/<repository>"
   source scripts/process/gh-issues.sh
   issues_connect
   create_issue "type:feature" "003 Export" "Export the report as CSV" \
     < ../issue-export-csv-body.md || exit 1
   echo "issue: #$LAST_ISSUE_NUMBER"
   handover_done ../issue-export-csv-body.md
   ```

   Several issues go in one script, in dependency order. `create_issue`
   reuses an issue whose title is exactly the same, open or closed, so a
   script that failed halfway is run again as it is.
   The iteration is checked before anything is created. An idea, or an issue
   not planned yet, gets `""` instead of an iteration.

   The issue goes to the end of the iteration, before the retro. Where another place
   is right, a line behind it says so: `order_issue "$LAST_ISSUE_NUMBER" before 41 ||
   exit 1`, or `after 41`, `first`. An existing issue is put into an iteration, or
   moved to another one, with `set_iteration 44 "003 Export" || exit 1`; with `""` it
   is taken out.
3. Exercise it against the stand-in and with `bash -n` before handing it over:
   `scripts/process/stand-in-gh.sh` is a `gh` that keeps issues and iterations in a
   file, and its first lines say how to use it.
4. Hand over, to run in the project folder:

   ```bash
   bash create-export-csv.sh
   ```

The iteration is the maintainer's decision that the issue is ready. Say which
iteration each issue goes into, and where, so it is read before it is run.

## A pull request

The branch exists and carries the commits. The pull request number is
unknown until it exists, so the body file is named after the issue.

1. **Look at the documents first** (`documentation.md`):

   ```bash
   bash scripts/process/check-docs.sh --changed
   ```

   It lists the documents whose paths the branch touches and that did not
   change. Update each one that is behind, on the branch. Rows of the index that
   say in words when to read a document are not in the list: go through them too.
2. Write `pr-<issue>-body.md` in the project folder from
   `.github/pull_request_template.md`:
   what changes and why in one paragraph, `Closes #<issue>`, how it was
   verified (which tests, what was checked by hand), the documents, the
   definition of done with only the true items ticked, and what deserves a close
   look.
   - **Feature spec**, for a feature or bug: its path as a full link at the
     branch's last commit (`git rev-parse HEAD`),
     `https://github.com/<owner>/<repo>/blob/<commit>/docs/feature-specs/<file>`.
   - **Documents**: *Changed* names each document that changed, and what in it.
     *Still holds* names each one the script listed, with the reason why it is
     still true. A line without a reason is not an answer. If the script listed
     none, its one sentence is enough. A template without this section gets it in
     the body anyway.
   - An item that does not apply is written `- n/a: <item>`, without a box,
     with the reason if it is not obvious. An empty box means it is open.
   - Every criterion only the maintainer can check gets a line of its own under
     *How it was verified*:
     `<criterion>: _to be filled in by the maintainer_`. Say in the message that
     it is there, and what to try.
3. Hand over, in this order, to run in the project folder:

   ```bash
   cd <repository>
   git push -u origin feat/44-export-csv
   gh pr create --base main --head feat/44-export-csv \
     --title "feat: export the report as CSV" \
     --body-file "../pr-44-body.md" && rm "../pr-44-body.md"
   bash scripts/process/sync-board.sh
   cd ..
   ```

   `sync-board.sh` shows the issue as *In review* on the project's board. Leave the line
   out where `.ai-dev-process.conf` names no board (`board_number`).

4. Tell the maintainer what to look at first — the one place you are least
   sure of.

## A correction in review

The pull request is open and the maintainer asks for a change
(`workflow.md`, corrections in review). If it looks like an extension rather
than a refinement, say so once, and do as the maintainer decides.

1. Commit the correction on the same branch. Its reasoning starts with
   "At the maintainer's request in review:" and says what changed and why. The
   same commit adds the amended criterion to the issue's feature spec, as a
   dated line under *Changes after approval* (`feature-specs.md`).
2. Hand over, to run in the project folder:

   ```bash
   cd <repository>
   git push
   cd ..
   ```

   A plain `git push`: the commit is added on top, nothing is rewritten.
3. **An issue without a feature spec** (a chore, documentation, a spike) gets the
   amended criterion as a comment instead. Write it to
   `comment-<issue>-review.md` in the project folder, and hand over:

   ```bash
   cd <repository>
   git push
   gh issue comment 44 --body-file ../comment-44-review.md && rm ../comment-44-review.md
   cd ..
   ```

## After the merge

The maintainer types `/ai-dev-process:clean-up` in Claude Code, which cleans
up every merged branch of the project (`clean-up`). For one branch, or without
Claude Code, hand over:

```bash
cd <repository>
bash scripts/process/after-merge.sh feat/44-export-csv
cd ..
```

It switches to `main` and fast-forwards it, and deletes the branch locally
and on the remote only where it is at the merged pull request's last commit.
Whatever it keeps, it says why. It names the boxes and placeholders the
merged pull request left open, with its link: fill them in there. After the last
issue of an iteration, its retro, it closes the iteration. Then it brings the board up
to date, where there is one. It works under every merge method; `git branch -d` does
not after a rebase or squash merge.

## Where a command is impossible

A review, a merge, a repository setting: name the exact path through the
interface — for example *Settings → Rules → Rulesets → New branch ruleset*.
