---
name: close-iteration
description: Close an iteration with a retro built from evidence rather than memory - its issues, the process issues captured during it, the merged pull requests with their reviews and commits, what was added and what is still open - with every learning marked [project] or [generic], a look at whether the roadmap still holds (re-planning) before any open issue moves, and the retro handed over as the pull request of the iteration's last issue, after which the iteration closes by itself. Use for "Retro", "Iteration abschließen", "close iteration", "re-planning", "stimmt die Roadmap noch", when an iteration's goal is reached, or when only its retro issue is left.
---

# Close an iteration

First back, then ahead: the result, the learnings, re-planning, and only then
moving what is open. An open issue can be sent to the right place only when it is
clear what the coming iterations are for.

The rules are `.claude/rules/process/iterations.md`. The iteration is an issue in
the home repository, and the retro is its last sub-issue, with the label `retro`. It is
worked on like any other issue, with a branch and a pull request; what it makes is a
file in `docs/iterations/`, from `TEMPLATE.md`. **Nobody closes the iteration**: the
cleanup after the retro's merge does, once all its issues are closed.

**Where the project's rules still call an iteration a milestone**, it runs a release
before 0.6.0: say so and suggest the upgrade (`adopt-process`). Until then its own rules
and helpers win over what is written here.

## 1. Gather the evidence

Memory is not an input; the repository is. One script reads it, for every
repository of the project, and writes one text into the project folder:

```bash
cd <home>
bash scripts/process/iteration-evidence.sh "<NNN short goal>" > ../evidence-NNN.md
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
- **What was added while it ran**: issues put into the iteration after the
  start, marked `added after the start`. An issue without the mark can still
  be an addition in an iteration that ran for an evening: its date is there.
- **What is still open**, under *Still open*. Where it goes is decided in step 4. The
  retro is listed there too, as what it is: its number is the one for step 5. If there
  is none, hand over a script with
  `ensure_iteration "<NNN short goal>" "<goal>" || exit 1`, which creates it, and go
  on meanwhile.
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

Read `docs/roadmap.md` and `docs/vision.md`, the open iterations with their goals
and issues, the result and the learnings just written, the issues still open, and
the ideas that could matter for a coming iteration. Without a roadmap, the open
iterations are the coming ones; propose to write one.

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
text lists needs that are met by now, is a *keep* with that remark.

When the maintainer has decided:

- **Each open issue gets its place**, by the goal it serves: that iteration, and its
  place there; none, if the iteration is so far only a section of the
  roadmap, since `plan-iteration` looks there; or closed as not planned. "The
  next one" is not a reason.
- **An iteration that has an issue keeps its number**, because links, branches
  and feature specs carry it. A new one in between takes the number before it with
  the next free letter, `003a`. Sections without an issue are renumbered freely.
- **The vision** is changed in the retro's pull request. **A change of technology**
  is an issue for an ADR (`write-adr`).

Planning the next iteration in detail is not part of this: `plan-iteration` does
it afterwards.

## 5. Hand it over

Write `docs/iterations/NNN-<short-goal>.md` from `TEMPLATE.md` and its row in
the README's table, in the home repository, on the branch
`docs/<number of the retro's issue>-retro-NNN`. Its section *Re-planning* says what
changed and why, or that nothing did. On the same branch, in `docs/roadmap.md`:

- the iteration's section becomes a line under *Done*; without a section, only the
  line is added: `- NNN <short goal> — [retro](iterations/NNN-<short-goal>.md)`
- the sections and the MVP mark change as decided

One script, `plan-NNN-close.sh` in the project folder, does the rest, **before the
merge**: the iteration closes only when nothing in it is open any more.

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/<home repository>"
source scripts/process/gh-issues.sh
issues_connect

# 1. each open issue to its place
set_iteration 47 "004 Session journal" || exit 1
order_issue 47 first || exit 1                         # only where the end is not the place
set_iteration <owner>/<member>#15 "" || exit 1         # into none: so far a section of the roadmap
gh issue close 48 --reason "not planned" --comment "The export replaced it."

# 2. a coming iteration whose goal no longer holds as it stands there
gh issue edit 60 --body-file ../issue-60-body.md

# 3. the follow-ups, and the [project] learnings
create_issue "type:chore" "004 Session journal" "Name the export's columns in CLAUDE.md" \
  < ../issue-name-columns-body.md || exit 1

# 4. the retro
git push -u origin docs/45-retro-003
gh pr create --base main --head docs/45-retro-003 --title "docs: retro of 003 Export" \
  --body-file ../pr-45-body.md

handover_done ../issue-60-body.md ../issue-name-columns-body.md ../pr-45-body.md
```

- **The text of an iteration is replaced as a whole**, so the file holds all of it, and
  every line that still holds stays. A new short goal is `--title "<NNN short goal>"`.
- **A new iteration in between** is created here only when an open issue moves into it:
  `ensure_iteration "003a Totals" "<goal>" || exit 1`.
- **A dropped iteration**: its open issues move first, then its retro and the iteration
  itself are closed as not planned.
- **Follow-ups that change no file** have the labels `type:chore,maintainer`. Upstream
  learnings are transferred or drafted in the same script (`upstream-learning`).
- The pull request says `Closes #<retro's issue>`.

Exercise it against the stand-in first (`handover.md`). Captured `process` issues that
became learnings are closed with a link to the retro, or transferred; none stays open
unanswered.

`evidence-NNN.md` stays until the retro is reviewed. The block for after the
merge removes it, and it is named there. It also closes the iteration, as
`/ai-dev-process:clean-up` does:

```bash
cd <home>
bash scripts/process/after-merge.sh docs/<number>-retro-NNN && rm ../evidence-NNN.md
cd ..
```

If it does not say `closed`, it says why: an issue that is still open, or a repository
that could not be read.

The next step, once the retro is merged, is `/ai-dev-process:plan-iteration`, or
`/ai-dev-process:start-issue` where the next iteration is planned already.
