---
name: plan-iteration
description: Plan the next iteration from the first section of the roadmap that has no iteration yet - one small iteration issue with a one-sentence goal that meets the project's done criterion, the ready issues of every repository in it in the order of the work, and the retro as the last one - and hand it over as one script. Use for "nächste Iteration planen", "plan iteration", or when the previous retro is written.
---

# Plan an iteration

The rules are `.claude/rules/process/iterations.md`; the done criterion and
the iteration box are in `CLAUDE.md` under **Process parameters**. The plan is
one issue in the home repository with the label `iteration`: its text starts with the
goal, its sub-issues are the scope, and their order is the order of the work. Goal
and order of the iterations come from `docs/roadmap.md`; there is no other plan file.
The retro is the last sub-issue, and is there from the start (`close-iteration`).

**Where the project's rules still call an iteration a milestone**, it runs a release
before 0.6.0: say so and suggest the upgrade (`adopt-process`). Until then its own rules
and helpers win over what is written here.

## Before planning

- The previous iteration is closed and has its retro. If not, that comes
  first (`close-iteration`).
- Check whether a newer ai-dev-process release exists than the one in
  `.ai-dev-process.lock`. If one does, suggest the upgrade: it becomes the
  first issue of the iteration being planned (`adopt-process`, upgrade
  mode), and the maintainer decides.
- Read `docs/roadmap.md`, `docs/vision.md`, the iterations in the home
  repository, and the refined issues that are in none yet, in every repository of
  the project:

  ```bash
  gh api --paginate "repos/<home_repo>/issues?labels=iteration&state=all&per_page=100" \
    --jq '.[] | "\(.title)  [\(.state), \(.sub_issues_summary | .total - .completed) open]  \(.body // "" | split("\n") | first)"'
  gh api --paginate "repos/<owner>/<repo>/issues?state=open&per_page=100" \
    --jq '.[] | select(.pull_request == null and .parent_issue_url == null
        and all(.labels[]; .name != "idea" and .name != "iteration"))
      | "#\(.number)  \(.title)  [\([.labels[].name] | join(", "))]"'
  ```

  **In a chat, the project's repositories are attached first**, every one in
  `.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
  to attach them, and go on when the maintainer has agreed. A private one needs read
  access; a public one is attached only with push access, which is not used. Only where
  attaching is not possible, hand the command over and read the output the maintainer
  pastes. The web page is no substitute: it leaves out what is private, without a word.

## Steps

1. **Start from the roadmap**: the first section without an iteration is the
   proposal. Show it. Whether it still holds was decided when the last iteration
   closed (*Re-planning* in its retro), so ask again only if that section is
   missing or something has happened since. If there is no roadmap, or it has no
   such section, work out the goal with the maintainer and write the section first.
2. **Goal, one sentence**, naming what the users can do afterwards that they
   could not do before, and meeting the done criterion. If it needs "and"
   twice, it is two iterations. Cut small: a handful of issues. The MVP, a mark
   in the roadmap, is reached by several iterations, not by one large one.
3. **Title**: `NNN <short goal>`, from the section `Iteration NNN — <short
   goal>`. Title and goal are the same words in the iteration and in the
   roadmap. There is one iteration for all repositories.
4. **Why this slice, and what is out of scope**: said in the conversation;
   what is worth keeping goes into the iteration's text below the goal
   sentence, in a line or two. The issues are not listed there.
5. **Scope**: the issues it needs, from the section's rough scope. Missing ones
   are written now, ready by the definition of ready: `type:` label, checkable
   criteria, `Needs:`, `Docs:`, and `Visual:` in a feature.
   **A step that changes no file is an issue too**, such as a setting on GitHub or
   trying the result with its users: `create_issue "type:chore,maintainer" …`
   (`workflow.md`). It never stands as a sentence in the iteration's text,
   where nobody can see whether it is done.
6. **Order**: the order in which the work is best done, over all repositories, ADRs
   and spikes first. `start-issue` takes the first one that can start. An issue that
   cannot be built before another one says so in `Needs:` as well: the order is a
   preference, `Needs:` is a condition.
7. **The roadmap changes only if planning changed it**: another goal, order or
   cut, or a new section. Then commit the change on a local branch
   `docs/roadmap-NNN` in the home repository. Its issue, `docs: roadmap after
   planning NNN`, does not exist yet: the script of the next step creates it in
   the iteration, puts it first, renames the branch to carry its number, pushes it
   and opens the pull request. The issues of the iteration are not listed in the
   roadmap.
8. **Hand over one script** in the project folder, exercised against the
   stand-in `scripts/process/stand-in-gh.sh` and `bash -n` first (`handover.md`):

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cd "$(dirname "$0")/<home repository>"
   source scripts/process/gh-issues.sh
   issues_connect

   ensure_iteration "003 Export" "Users can take the report into a spreadsheet." || exit 1
   create_issue "type:feature" "003 Export" "Export the report as CSV" \
     < ../issue-export-csv-body.md || exit 1
   set_iteration 41 "003 Export" || exit 1      # refined earlier, now planned
   order_issue 41 first || exit 1               # or: before 44, after <owner>/<member>#15, last

   handover_done ../issue-export-csv-body.md    # the last line, with every body file
   ```

   `ensure_iteration` creates the iteration in the home repository, and its retro
   with it. Its second argument is the whole text; a longer one comes from a file,
   `"$(cat ../issue-iteration-003-body.md)"`. Each issue goes to the end, before the
   retro, so a script that creates them in the order of the work needs `order_issue`
   only for what was there before. An issue of a member repository is created with
   `GH_REPO=<owner>/<member>`, and an existing one is named `<owner>/<member>#15`.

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

Putting an issue into the iteration is the maintainer's decision that it is
ready. The script names every one, so it is read before it is run.

## A sound plan

- one goal, one sentence, meeting the done criterion
- the same goal and short goal in the roadmap and in the iteration
- small: a handful of issues
- every issue in it is ready, or an ADR or spike that comes first
- the order is that of the work, and the retro is the last one
