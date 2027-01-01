---
name: clean-up
description: Clean up a project after merges with one command - delete the merged branches in every repository, bring main up to date, close an iteration whose last issue is done, bring the board up to date, and remove the handed-over files that are left in the project folder. Runs only when the maintainer asks for it with /ai-dev-process:clean-up.
disable-model-invocation: true
---

# Clean up

Typing the command is the maintainer's own act, like pasting a block
(`.claude/rules/process/handover.md`). So in Claude Code on the maintainer's
machine this skill runs the script itself. A session without `gh` or its token
hands over the one command of step 1 instead, to run in the project folder.

## Steps

1. **Run it** from the project folder, without an option:

   ```bash
   bash <repository>/scripts/process/clean-up.sh
   ```

   `<repository>` is any repository of the project; it finds the others through
   `.ai-dev-process.conf`. If the script is not there, the project runs a
   release before 0.5.0: say so, and hand over
   `scripts/process/after-merge.sh <branch>` for each merged branch.
2. **Report** what was removed, and what stays and why, as the script gives
   it: a branch with an open pull request or with commits nobody pushed, a
   repository with uncommitted changes. Change nothing about these. Do not
   delete a branch or a file by hand that the script kept.
3. **If it lists files that are left**, show the list with their age, say what
   each one was for where you can tell, and ask once whether they go. A script
   or a body that has not run yet is lost with them. Only after a yes:

   ```bash
   bash <repository>/scripts/process/clean-up.sh --content
   ```

   That removes every file on the list. When some are to stay, remove the
   others by name with `rm` instead.

4. **What it says about an iteration**:
   - *closed*: all its issues are, the retro among them. Suggest
     `/ai-dev-process:plan-iteration`, or `/ai-dev-process:start-issue` where the
     next one is planned already.
   - *only its retro left*, or *no retro*: suggest `/ai-dev-process:close-iteration`.
     Do not close the iteration by hand; the retro comes first.
   - *unknown*: say which repository or call it names. The iteration stays open, and
     the next cleanup looks again.
5. **What it says about the board**, where the project has one: the lines `added` and
   `set` are what it corrected, and need no action. `stays` names an issue that is *In
   progress* there while no branch or pull request of it is seen here: the branch may be
   on another machine. Ask only when nobody knows of one. A failure leaves the board
   behind, and nothing else; the next run goes on.

If a step fails, the script names it. Show the message, and run it again once
the cause is gone; it is safe to run twice.
