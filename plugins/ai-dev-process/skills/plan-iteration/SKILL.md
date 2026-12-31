---
name: plan-iteration
description: Plan the next iteration from the first section of the roadmap that has no milestone - a small milestone with a one-sentence goal that meets the project's done criterion, in every repository with issues in it, and the ready issues in it - and hand it over as one script. Use for "nächste Iteration planen", "plan iteration", or when the previous retro is written.
---

# Plan an iteration

The rules are `.claude/rules/process/iterations.md`; the done criterion and
the iteration box are in `CLAUDE.md` under **Process parameters**. The plan is
the milestone: its goal in the description, its scope the issues in it. Goal
and order come from `docs/roadmap.md`; there is no other plan file and no epic.
The retro is written when the milestone closes (`close-iteration`).

## Before planning

- The previous milestone is closed and has its retro. If not, that comes
  first (`close-iteration`).
- Check whether a newer ai-dev-process release exists than the one in
  `.ai-dev-process.lock`. If one does, suggest the upgrade: it becomes the
  first issue of the milestone being planned (`adopt-process`, upgrade
  mode), and the maintainer decides.
- Read `docs/roadmap.md`, `docs/vision.md`, the open milestones, and the
  refined issues that are in none yet, in every repository of the project:

  ```bash
  gh api --paginate "repos/<owner>/<repo>/milestones?state=all&per_page=100" \
    --jq '.[] | "\(.title)  [\(.state), \(.open_issues) open]  \(.description)"'
  gh api --paginate "repos/<owner>/<repo>/issues?milestone=none&state=open&per_page=100" \
    --jq '.[] | select(.pull_request == null and all(.labels[]; .name != "idea"))
      | "#\(.number)  \(.title)  [\([.labels[].name] | join(", "))]"'
  ```

  **In a chat, the project's repositories are attached first**, every one in
  `.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
  to attach them, and go on when the maintainer has agreed. A private one needs read
  access; a public one is attached only with push access, which is not used. Only where
  attaching is not possible, hand the command over and read the output the maintainer
  pastes. The web page is no substitute: it leaves out what is private, without a word.

## Steps

1. **Start from the roadmap**: the first section without a milestone is the
   proposal. Show it. Whether it still holds was decided when the last iteration
   closed (*Re-planning* in its retro), so ask again only if that section is
   missing or something has happened since. If there is no roadmap, or it has no
   such section, work out the goal with the maintainer and write the section first.
2. **Goal, one sentence**, naming what the users can do afterwards that they
   could not do before, and meeting the done criterion. If it needs "and"
   twice, it is two iterations. Cut small: a handful of issues. The MVP, a mark
   in the roadmap, is reached by several iterations, not by one large one.
3. **Title**: `NNN <short goal>`, from the section `Iteration NNN — <short
   goal>`. Title and goal are the same words in the milestone and in the
   roadmap. The same title in every repository that gets issues in it.
4. **Why this slice, and what is out of scope**: said in the conversation;
   what is worth keeping goes into the milestone's description after the goal
   sentence, in a line or two.
5. **Scope**: the issues it needs, from the section's rough scope. Missing ones
   are written now, ready by the definition of ready: `type:` label, checkable
   criteria, `Needs:`, `Docs:`, and `Visual:` in a feature. ADRs and spikes come
   first: they get the lower numbers, or the others name them in `Needs:`.
   **A step that changes no file is an issue too**, such as a setting on GitHub or
   trying the result with its users: `create_issue "type:chore,maintainer" …`
   (`workflow.md`). It never stands as a sentence in the milestone's description,
   where nobody can see whether it is done.
6. **The roadmap changes only if planning changed it**: another goal, order or
   cut, or a new section. Then commit the change on a local branch
   `docs/roadmap-NNN` in the home repository. Its issue, `docs: roadmap after
   planning NNN`, does not exist yet: the script of the next step creates it in
   the milestone, renames the branch to carry its number, pushes it and opens
   the pull request, as `close-iteration` does for the retro. The issues of the
   milestone are not listed in the roadmap.
7. **Hand over one script** in the project folder, exercised against a
   stand-in `gh` and `bash -n` first:

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cd "$(dirname "$0")/<home repository>"
   source scripts/process/gh-issues.sh
   issues_connect

   ensure_milestone "003 Export" "Users can take the report into a spreadsheet." || exit 1
   create_issue "type:feature" "003 Export" "Export the report as CSV" \
     < ../issue-export-csv-body.md || exit 1
   set_milestone 41 "003 Export" || exit 1      # refined earlier, now planned

   handover_done ../issue-export-csv-body.md    # the last line, with every body file
   ```

   `ensure_milestone` creates the milestone in the home repository and every
   member from `.ai-dev-process.conf`; name the repositories after the
   description to limit it to those with issues in it. Issues of a member
   repository follow `GH_REPO=<owner>/<member>` in the script.

   **Work that spans repositories** is one issue in each, naming the others
   (`repositories.md`). Create all of them first, then link them; the numbers
   exist only then:

   ```bash
   create_issue "type:feature" "003 Export" "Export the report as CSV" \
     < ../issue-export-csv-body.md || exit 1
   first="<owner>/<home>#$LAST_ISSUE_NUMBER"
   GH_REPO=<owner>/<member> create_issue "type:feature" "003 Export" "Totals in the report data" \
     < ../issue-totals-body.md || exit 1
   link_issues "$first" "<owner>/<member>#$LAST_ISSUE_NUMBER" || exit 1

   handover_done ../issue-export-csv-body.md ../issue-totals-body.md
   ```

   Hand over:

   ```bash
   bash plan-003.sh
   ```

Putting an issue into the milestone is the maintainer's decision that it is
ready. The script names every one, so it is read before it is run.

## A sound plan

- one goal, one sentence, meeting the done criterion
- the same goal and short goal in the roadmap and in the milestone
- small: a handful of issues
- every issue in it is ready, or an ADR or spike that comes first
- the milestone exists in every repository with issues in it
