---
name: start-issue
description: Take one issue from ready to handed over with one command - check that it may start, read what it touches, plan it in plan mode, and after the approval build, test and hand over the pull request. Without a number it takes the next issue of the current iteration, also in another repository of the project. Use for "starte issue 12", "weiter mit issue 12", "nächstes Issue", "implement issue 12", "plane die Implementierung von 12". Not for working out what an issue should say (plan-issue) or planning an iteration.
argument-hint: "[issue-number]"
---

# Start an issue

From a ready issue to a pull request handed over, with **one planned stop: the
approval of the plan**. A question is the exception, and `quality.md` (ask or
decide) says when there is one. The rules are in `.claude/rules/process/`:
`workflow.md`, `documentation.md`, `feature-specs.md`, `quality.md` and
`handover.md`.

This runs in Claude Code. In a chat session, say so; if the issue turns out not
to be ready, offer to refine it there (`plan-issue`).

## Before the plan

1. **Name the repository and the issue.** The repository is the one of the
   checkout the session works in. In a project of several, ask when the number
   could mean more than one. Without a number, the script below finds the next
   issue of the whole project.
2. **Check**, in that repository:

   ```bash
   bash scripts/process/issue-ready.sh 44      # without a number: the next one
   ```

   Exit code 1: stop, and say which item is missing and what supplies it.
   - *`idea` label, no type, in no iteration, no `Needs:`*: it is not refined.
     Offer `/ai-dev-process:plan-issue <n>`.
   - *An iteration*: it is never built itself. Offer its next issue, which the
     script finds without a number.
   - *The retro, while other issues are open*: name them, and offer the next one.
   - *No issue yet, or no open iteration*: `/ai-dev-process:plan-iteration`.
   - *No `Docs:` line*, as in issues refined before 0.5.0: propose the line from
     the index `docs/README.md`. Write the issue's body with it to
     `issue-<n>-body.md` in the project folder, and hand over
     `gh issue edit <n> --body-file … && rm …` (`handover`).
   - *A need still open*: name it, and offer the next issue instead.
   - *Already started*: say where. Go on with that work only if the maintainer
     says so.
   - *Uncommitted changes*: show them. Never stash or discard them.

   Exit code 3: it is ready, and it is **the maintainer's step**, one that changes
   no file. Go to *A step of the maintainer*, below. Nothing of what follows here
   applies.

   Exit code 4: **the next issue is in another repository of the project**, and the
   last line is the command to go on with. Say which repository and which issue, then
   go on there:
   - *It is checked out*: change to that directory, read its `CLAUDE.md` and its
     `docs/README.md`, and run the command. From here on that is the repository of the
     session: its branch, its tests, its documents.
   - *It is not*: stop, and hand over the command that clones it, to run in the
     project folder. Never clone it yourself, nor work on it without a checkout.

   Exit code 5: it has everything it needs, and it is **the retro** of the iteration.
   Go on with `/ai-dev-process:close-iteration`. Nothing of what follows here
   applies.

   Exit code 2 is no answer: say what could not be read, and take no other issue
   instead. When GitHub counts more issues than it lists, this session may not read a
   repository of the project: name the ones the message names. If the script is not
   there, the project runs a release before 0.5.0: go through the definition of
   ready by hand. Where the project's own rules still call an iteration a milestone,
   they win, and its script reads milestones.

   **Then judge what no script can**: every criterion can be checked, and the
   issue fits one pull request. If not, stop and say what to change.
3. **Bring `main` up to date**:

   ```bash
   git fetch --prune origin && git switch main && git merge --ff-only origin/main
   ```

   If it cannot be fast-forwarded, stop: something was committed on `main`.
4. **Read before planning** (`documentation.md`): the issue with its comments,
   the index and every document whose row matches what will be touched,
   `docs/tech-stack.md`, the ADRs the issue names or the work affects, and
   earlier feature specs about the same part. Then the code. Name what was read.
   A document that disagrees with the code is raised now.

   **The visual reference** behind `Visual:` is read as well. If it cannot be
   opened and the issue does not state its substance, ask for it: somebody has
   approved a look, and a guess is built twice.
5. **Decide what is still open, or ask** (`quality.md`, ask or decide). The
   normal case is a decision under *Decided while planning*, with its reason:
   reading a sentence there costs the maintainer less than a question. Ask, in
   one round, only when the plan would be a different one depending on the
   answer. If something looks like an extension of the issue's goal, say so
   once.

## A step of the maintainer

An issue labelled `maintainer` (`workflow.md`, a step that changes no file) gets no
branch, no plan and no pull request.

1. Read the issue with its comments, and what it names. Say in a few sentences what
   is to be done, and why now.
2. **Prepare what can be prepared**, by the rules of `handover.md`: a script for what
   `gh` can do, the exact path through the page for a setting, a short list of what
   to try and what to look at.
3. **Hand over the command that closes the issue**, with what came out as its
   comment.
   - *A script does the whole step*: it closes the issue as its last command before
     `handover_done`, with a comment that says what was done.
   - *Otherwise* write `issue-<n>-result.md` in the project folder: for each
     criterion `<criterion>: _to be filled in by the maintainer_`, with exactly these
     words. The maintainer fills it in, or says here what came out and the session
     does. This block, to run in the project folder, closes nothing before that:

     ```bash
     if [ ! -s issue-44-result.md ] || grep -n "_to be filled in by the maintainer_" issue-44-result.md; then
       echo "#44 stays open: fill in issue-44-result.md first"
     else
       gh issue close 44 --repo <owner>/<repo> --comment "$(cat issue-44-result.md)" && rm issue-44-result.md
     fi
     ```

     Where `.ai-dev-process.conf` names a board, a last line follows:
     `bash <repository>/scripts/process/sync-board.sh`. In a script, `handover_done`
     does that.
4. If it turns out that a file has to change, say so: the label goes, and the issue is
   refined and planned like any other.
5. Name the issue that comes after it, and stop. It may build on what this one finds
   out, so it is started only when the maintainer says so.

## The plan

6. **Plan in plan mode**, in the repository language, with the sections of
   `docs/feature-specs/TEMPLATE.md`. The plan shown for approval *is* the
   feature spec.
   - **Getting there**: switch with the session's own tool for it. Where there
     is none, ask the maintainer to press Shift+Tab until plan mode is shown,
     and wait. Where there is no plan mode at all, show the whole plan in the
     conversation and build nothing before a clear yes.
   - Plan mode may ask for sections of its own, such as *Context*. They stand
     before the ones of the template and replace none.
   - **`Visual: none`, or no such line, and the users will see a change**: say
     under *Included* what it will look like (`feature-specs.md`).
   - **A new ADR is needed**: stop, and go to `write-adr`. The plan is made once
     it is accepted.
   - Say in the message what in the plan goes beyond the issue.

   A chore, documentation or a spike is planned and approved the same way, in
   whatever form fits. Its plan is not committed.

## After the approval

7. **Branch and first commit.** Create `<type>/<n>-<slug>` from `main`. Where
   `.ai-dev-process.conf` names a board (`board_number`), run
   `bash scripts/process/sync-board.sh`, which shows the issue there as *In progress*.
   You run it yourself (`handover.md`). Whatever it answers, go on, and name a failure
   once.

   For a feature or bug, copy the file plan mode saved the plan in, with today's date:

   ```bash
   cp "<plan file>" docs/feature-specs/003-44-2026-12-28-export-csv.md
   ```

   Copy it, do not write it: the maintainer may have edited it before approving.
   Read the copy, and build what *it* says. Commit it before anything else.
8. **Build one task group after the other**, each with its tests and the
   documents it changes, each as a commit. Where the work departs from the plan,
   the same commit adds a dated line under *Changes after approval*. Ask only
   when it changes what the maintainer approved, the scope or a decision, and
   first finish what does not depend on the answer.
9. **Validate** as the plan says: every criterion with its test, the full test
   suite, `bash scripts/process/check-docs.sh`, the same with `--changed`, the
   line in `docs/changelog.md`, and the definition of done with the additions in
   `CLAUDE.md`. A test that fails is fixed or reported, never left out.
10. **Hand over** the pull request and the cleanup for after the merge
    (`handover`). List what only the maintainer can check, and say what to try.
    Name the issue that comes next, with its repository; do not start it.
