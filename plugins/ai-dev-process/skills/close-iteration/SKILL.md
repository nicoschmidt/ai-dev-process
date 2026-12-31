---
name: close-iteration
description: Close an iteration with a retro built from evidence rather than memory - the milestone's issues, the process issues captured during it, the merged pull requests with their reviews and commits, what was added and what is still open - with every learning marked [project] or [generic], a look at whether the roadmap still holds (re-planning) before any open issue moves, the milestone closed and the retro handed over. Use for "Retro", "Iteration abschließen", "close iteration", "re-planning", "stimmt die Roadmap noch", when an iteration's goal is reached, or when its milestone has no open issues left.
---

# Close an iteration

First back, then ahead: the result, the learnings, re-planning, and only then
moving and closing. An open issue can be sent to the right place only when it is
clear what the coming iterations are for.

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

It only reads, over REST, so a chat or cloud session runs it too. If a call fails,
it names the call and the file stays empty: run it again rather than fill the gap
from memory.

**In a chat, the project's repositories are attached first**, every one in
`.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
to attach them, and go on when the maintainer has agreed. A private one needs read
access; a public one is attached only with push access, which is not used. Only where
attaching is not possible, hand the command over and read the output the maintainer
pastes. The web page is no substitute: it leaves out what is private, without a word.

The file can quote private repositories. It is never committed, and goes once
the retro is merged (step 5). What to look for in it:

- **What reviews corrected**: the review comments, and the commits on each
  merged pull request with their authors and messages. A correction made in
  review is a commit of its own, often by the maintainer, or one whose
  reasoning says it was asked for in review.
- **What was added while it ran**: issues put into the milestone after the
  start, marked `added after the start`. An issue without the mark can still
  be an addition in an iteration that ran for an evening: its date is there.
- **What is still open** in the milestone, under *Still open*. Where it goes is
  decided in step 4.
- **What the maintainer's steps found out**: the closing comment of each issue labelled
  `maintainer`, such as what its users said. The script does not read it:
  `gh api --paginate "repos/<owner>/<repo>/issues/<n>/comments?per_page=100" --jq '.[].body'`
- **The ideas captured since the start**, by title. They are for step 4 too.

## 2. Write the result

What shipped against the goal, what was added and why, what is still open, and
whether the goal meets the done criterion. If it does not and issues remain, the
iteration is not over: say so instead of writing a retro. If the goal is met with
issues still open, it is over.

## 3. Write the process learnings

One line each: what happened, what follows. Mark each:

- `[project]`: only true here. It becomes an issue in this repository that
  changes `CLAUDE.md`: a parameter, a hard rule, or a process deviation.
- `[generic]`: another project would hit it too. It goes upstream
  (`upstream-learning`). Test: does it still make sense with every domain
  word removed?

**Every follow-up is an issue**, also one that changes no file, such as completing the
issues of the next iteration: with the labels `type:chore` and `maintainer`
(`workflow.md`). Never write that one "needs no issue": nobody reads this retro again
before the next one.

Also note what worked and should stay. A rule that was never needed is a
candidate for removal, and that is a learning too.

## 4. Look ahead: does the roadmap still hold?

Read `docs/roadmap.md` and `docs/vision.md`, the open milestones with their goals
and issues, the result and the learnings just written, the issues still open, and
the ideas that could matter for a coming iteration. Without a roadmap, the open
milestones are the coming iterations; propose to write one.

For each coming iteration ask:

- Is the goal still right, after what this one showed? Is a part of it done?
- Is the order? What would teach the most, or is needed first?
- Is something missing between here and the MVP? Is something no longer needed?
- Is the MVP mark still in the right place?
- What did this iteration not show, and which one will? A doubt that moves from
  retro to retro needs a goal that settles it.

And once for the whole: does the vision or the tech stack need a change?

**Show the proposal as a table, and stop.** Goals and order are the maintainer's.

| Iteration | | Why |
| --- | --- | --- |
| 004 Session journal | keep | nothing in 003 touched it |
| 003a Totals in the export | new, before 004 | the first users asked for them at once |
| 005 Print view | drop | the export replaced it |

One line each, *keep*, *change*, *drop* or *new*, and the new goal under the table
where it changes. **"Nothing changes" is a valid result**: say it, with the reason,
instead of looking for a change. An iteration whose goal stays, but whose
milestone lists needs that are met by now, is a *keep* with that remark.

When the maintainer has decided:

- **Each open issue gets its place**, by the goal it serves: the milestone of that
  iteration; no milestone, if the iteration is so far only a section of the
  roadmap, since `plan-iteration` looks there; or closed as not planned. "The
  next one" is not a reason.
- **An iteration that has a milestone keeps its number**, because links, branches
  and feature specs carry it. A new one in between takes the number before it with
  the next free letter, `003a`. Sections without a milestone are renumbered freely.
- **The vision** is changed in the retro's pull request. **A change of technology**
  is an issue for an ADR (`write-adr`).

Planning the next iteration in detail is not part of this: `plan-iteration` does
it afterwards.

## 5. Close it

Write `docs/iterations/NNN-<short-goal>.md` from `TEMPLATE.md` and its row in
the README's table on a local branch `docs/retro-NNN` in the home repository. Its
section *Re-planning* says what changed and why, or that nothing did. On the same
branch, in `docs/roadmap.md`:

- the iteration's section becomes a line under *Done*; without a section, only the
  line is added: `- NNN <short goal> — [retro](iterations/NNN-<short-goal>.md)`
- the sections and the MVP mark change as decided

The retro's issue does not exist yet, so the handover script, in the project
folder, does the rest in this order:

1. `create_issue "type:chore" "<NNN title>" "docs: retro of <NNN title>"`,
   then rename the branch to `docs/<number>-retro-NNN` with the number it
   read
2. the descriptions that no longer hold in iterations that have a milestone, in
   every repository that has it: the goal, or a line below it about something built
   or moved since. GitHub replaces the whole description, so the file holds all of
   it, and every line that still holds stays, such as an order of the issues:
   `gh api -X PATCH "repos/<owner>/<repo>/milestones/<number>" -F description=@../milestone-NNN-description.md`,
   and `-f title="<NNN title>"` if the short goal changed. A milestone for a new
   iteration is created here only when an open issue moves into it
   (`ensure_milestone`)
3. each open issue to its place: `set_milestone <n> "<title>"`,
   `gh issue edit <n> --remove-milestone`, or
   `gh issue close <n> --reason "not planned" --comment "<why>"`
4. close the milestone in every repository, and that of a dropped iteration, whose
   issues have moved by now:
   `gh api -X PATCH "repos/<owner>/<repo>/milestones/<number>" -f state=closed`
5. the `[project]` issues and the other follow-ups, those that change no file with
   `create_issue "type:chore,maintainer" …`, and the upstream transfers or drafts
6. push the branch and open the pull request, `Closes #<retro issue>`
7. `handover_done` with every file it read, which removes them and the script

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

The next step, once the retro is merged, is `/ai-dev-process:plan-iteration`, or
`/ai-dev-process:start-issue` where the next milestone is planned already.
