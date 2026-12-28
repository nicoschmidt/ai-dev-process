---
name: close-iteration
description: Close an iteration with a retro built from evidence rather than memory - the milestone's issues, the process issues captured during it, the merged pull requests with their reviews and commits, what was added and what moves on - with every learning marked [project] or [generic], the milestone closed and the retro handed over. Use for "Retro", "Iteration abschließen", "close iteration", when an iteration's goal is reached, or when its milestone has no open issues left.
---

# Close an iteration

The rules are `.claude/rules/process/iterations.md`. The iteration is a
milestone; the retro is a file in `docs/iterations/` of the home repository,
from `TEMPLATE.md`, written now.

## 1. Gather the evidence

Memory is not an input; the repository is. One script reads it, for every
repository of the project, and writes one text into the project folder:

```bash
cd <home>
bash scripts/process/iteration-evidence.sh "<NNN title>" > ../evidence-NNN.md
cd ..
```

It only reads, over REST, so a cloud session runs it too; a session without
`gh` hands it over and asks for the file. If a call fails, it names the call
and the file stays empty: run it again rather than fill the gap from memory.
The file can quote private repositories. It is never committed, and goes once
the retro is merged (step 4). What to look for in it:

- **What reviews corrected**: the review comments, and the commits on each
  merged pull request with their authors and messages. A correction made in
  review is a commit of its own, often by the maintainer, or one whose
  reasoning says it was asked for in review.
- **What was added while it ran**: issues put into the milestone after the
  start, marked `added after the start`. An issue without the mark can still
  be an addition in an iteration that ran for an evening: its date is there.
- **What moves on**: the milestone's open issues, under *Still open*.

## 2. Write the result

What shipped against the goal, what was added and why, what moves on and
where to, and whether the goal meets the done criterion. If it does not and
issues remain, the iteration is not over: say so instead of writing a retro.
If the goal is met with issues still open, it is over; they move on.

## 3. Write the process learnings

One line each: what happened, what follows. Mark each:

- `[project]`: only true here. It becomes an issue in this repository that
  changes `CLAUDE.md`: a parameter, a hard rule, or a process deviation.
- `[generic]`: another project would hit it too. It goes upstream
  (`upstream-learning`). Test: does it still make sense with every domain
  word removed?

Also note what worked and should stay. A rule that was never needed is a
candidate for removal, and that is a learning too.

## 4. Close it

Write `docs/iterations/NNN-<short-goal>.md` from `TEMPLATE.md` and its row in
the README's table on a local branch `docs/retro-NNN` in the home repository.
On the same branch, the iteration's section in `docs/roadmap.md` becomes a line
under *Done*; without a section, only the line is added:
`- NNN <short goal> — [retro](iterations/NNN-<short-goal>.md)`.
Its issue does not exist yet, so the handover script, in the project folder,
does the rest in this order:

1. `create_issue "type:chore" "<NNN title>" "docs: retro of <NNN title>"`,
   then rename the branch to `docs/<number>-retro-NNN` with the number it
   read
2. each open issue of the milestone to the next milestone
   (`set_milestone <n> "<next>"`) or back to refinement
   (`gh issue edit <n> --remove-milestone`)
3. close the milestone in every repository:
   `gh api -X PATCH "repos/<owner>/<repo>/milestones/<number>" -f state=closed`
4. the `[project]` issues, and the upstream transfers or drafts
5. push the branch and open the pull request, `Closes #<retro issue>`
6. `handover_done` with every body file it read, which removes them and the
   script

`evidence-NNN.md` stays until the retro is reviewed. The block for after the
merge removes it, and it is named there:

```bash
cd <home>
bash scripts/process/after-merge.sh docs/<number>-retro-NNN && rm ../evidence-NNN.md
cd ..
```

Exercise it against a stand-in first. Captured `process` issues that became
learnings are closed with a link to the retro, or transferred; none stays open
unanswered.
