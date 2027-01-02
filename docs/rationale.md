# Rationale

Why each rule exists. A rule that travels to a project without its reason is
weakened by the first session that has not felt the cost it prevents. When a
rule changes, its entry here changes in the same pull request.

Each entry: the rule, why, and where it was learned.

## Work items

**GitHub issues are the only task list.** A second list — a TODO file, a
markdown backlog, a list in a branch — drifts from the first within days, and
then neither is trusted. *Origin: dnd-ai-dungeon-master, setup.*

**Ideas are captured as issues labelled `idea`, and refined separately.**
Observations made between sessions were gone by the retro. Capture in a file
beside the repository is invisible on the phone and to other sessions; a file
in a long-lived branch is a second task list and conflicts with everything.
An issue costs seconds and lives where the rest of the work does. *Origin:
dnd-ai-dungeon-master, after iteration 001.*

**An idea is never worked on as it is.** Without the definition of ready,
the inbox becomes a back door around refinement, and work starts on
acceptance criteria nobody wrote.

**One idea can be worked out on its own.** Refining was a step of a session
about the whole inbox, so somebody who wanted one idea now had to start that
session and narrow it down, or left it, and the inbox grew. One idea takes
minutes. The steps are written down once, in `plan-issue`, and the session about
all ideas follows them. Its command asks where others decide: what is wanted is
the one thing the maintainer knows and no document says. The idea's own text
stays at the end of the issue, because editing replaces it, and the observation
that started the work is what a later reader looks for. *Origin: the maintainer
(#57).*

**Ideas are issues, never board drafts.** Five ideas from one evening were
noted as draft items on a board. Drafts carry no labels and are not issues,
so no session that reads issues saw them, and neither did the retro, until
the board was exported by hand. *Origin: dnd-ai-dungeon-master, iteration
001 (#4).*

**Ready is read from the issue: its labels and its iteration.** The `Ready` status on
a board was the click that got forgotten: two issues were refined and
planned, still in Backlog, and work started on them anyway (#14). And the
board is readable only through GraphQL with the `project` scope, which a chat
session and a cloud session do not have, so the session that should have
stopped could not see why. Labels and the parent issue are readable by every
session that can read the project's repositories, and putting an issue into an
iteration is a deliberate act of the maintainer in refinement. *Origin: schulplaner,
iteration 001; spikes #16 and #42.*

**A step that changes no file is an issue too.** A retro named a follow-up, four
issues to be completed before the next iteration, and added that it needed no issue
because no file changed. None of the four was completed, and the next retro was the
first to notice. Later a trial with users stood as a sentence between the issues of an
iteration, and no script could tell whether it had happened. An issue has a state, so
others can wait for it. The label `maintainer` keeps a session from making a branch
for it, and the closing comment keeps what came out, which is often the reason for
the step. *Origin: dnd-ai-dungeon-master, iterations 001b and 002c (#51).*

**Whether an issue may start is checked by a script.** The definition of ready
is a gate only if it is checked before the first edit, every time. As a
sentence it is skipped on the day the session is in a hurry, which is how the
two issues above were started. The script says "could not be checked" apart
from "not ready", because a failed call read as an answer opens the gate. It
leaves two items to the session, which no script can judge, and says so.
*Origin: schulplaner, iteration 001 (#14, #47).*

**A feature says where its visual reference is, and "none" is always allowed.** A
screen was built from criteria about layout and behaviour, and then rebuilt: its
mockup had been approved before, outside the repository, and nothing in the issue
said that it existed. Words leave open what a picture settles. But a picture is
not always worth making, and a gate that asks for one would be met with a bad one.
So the line is filled in with `none` and stops nothing; it turns "nobody mentioned
it" into "there is none". The look is then described in the plan, where a sentence
corrects it before any code exists. *Origin: dnd-ai-dungeon-master, iteration 001a
(#8).*

**Starting an issue is one command that ends with the handover.** The sequence
was typed out every time, and the steps left out were the ones at the ends: the
check before, the documents and tests after. One command without a gap leaves
no moment in which they are "still to do". Its one planned stop is the approval
of the plan, the point at which the maintainer's judgement changes the most for
the least reading. *Origin: the maintainer (#47).*

**An assistant decides unless a wrong guess is expensive.** "When uncertain, ask
rather than guess" made every uncertainty a question, and each one interrupts
the maintainer and stops the work. Never asking is no better: a wrong
assumption about scope is found after it was built. A decision written into the
plan costs a sentence of reading and is corrected at the approval, before any
code exists. So a question is left for what the approval would come too late
for, or what would make it the wrong plan. The three conditions are there so
that the session can tell, instead of asking whenever it feels unsure. *Origin:
the maintainer, reviewing #47.*

**The state of the project is gathered by a script, and ends in one next
step.** Asked where the project stands, a session read what it happened to
read, repository by repository, with commands that partly fail in the cloud. In
a project of several repositories nothing showed the iteration as a whole. The
script asks the same questions every time, and prints nothing when one of them
fails, because half a status looks like a whole one. It shares its judgement of
an issue with the check before starting one, so the two cannot disagree. What to
do next is left to the session, by a fixed order: what is nearly finished before
what is new, since a pull request waiting for review holds up more than an issue
not begun. One step and not a list, because choosing from a list is the work the
question was meant to save. *Origin: the maintainer (#48); spike #42.*

**The process starts with one page.** Whoever comes back after days asks where
they are and what to type. The walkthrough answered in sections, in no order that
showed the whole, and did not say which steps are done in chat and which in Claude
Code; that was in the rules, the skills and the maintainer's memory. A chart
answers the first question, a table the second. A test compares the table with the
plugin's skills, both ways and without an exception, because a page like this is
right on the day it is written and wrong after the next skill. *Origin: the
maintainer (#59).*

**The next issue is one nobody has started.** Between the handover and the
merge the issue just finished is still open and has the lowest number, so the
rule by number alone named it again. *Origin: #47.*

**Size is not recorded.** The maintainer did not use it to choose work. What
it guarded, that nothing too large enters an iteration, is item 3 of the
definition of ready, a judgement made in refinement. *Origin: spike #16.*

## Branches and gates

**Never commit to `main`, without threshold.** The original rule was
conditional — "once the first feature branch exists" — and never took effect,
because no branch was created; three commits went to `main` under it. A rule
with a precondition is a rule whose escape hatch has already been written.
*Origin: dnd-ai-dungeon-master, before the process.*

**A missing credential is a stronger gate than a rule.** The chat session
could not push, so nothing reached GitHub without the maintainer acting. Where a
gate can be a mechanism — a credential, a hook, a ruleset — it should be. In chat
this one is gone: to read the issues, the repositories are attached, and a public
one is attached only with the right to push. What holds now is the rule that it
is handed over, and behind it two mechanisms, the ruleset on `main` and the merge.
*Origin: dnd-ai-dungeon-master, setup; spike #42 (#80).*

**Whether `main` is protected is asked, not assumed.** The ruleset is made by
hand in the browser, after everything else. On some plans GitHub refuses it
for a private repository, and nothing in the setup said so: a project with two
private repositories recorded no deviation, and only its retro found the gap.
In two public repositories the ruleset was missing or disabled, also
unnoticed. A session that reads the rules then assumes a protection that is
not there. So a script asks GitHub at the end of every setup and upgrade, and
where a ruleset is impossible the deviation says what holds instead. It is
recorded in the home repository's `CLAUDE.md`, because every session of the
project loads that file. *Origin: compliance-traceability, setup (#43).*

**Never merge your own pull request.** The review is the only point at which
a second judgement enters a one-person project.

## Handover

**Manual ownership is not manual composition.** Keeping GitHub steps manual
was right; expecting the maintainer to also write the issue and pull request
bodies was not. "Create an issue" is an instruction, not a deliverable.
*Origin: dnd-ai-dungeon-master, setup.*

**Facts arrive set, and the judgement is made where it can be seen.** The
label and the iteration arrive set in the block that creates the issue, so
the maintainer composes nothing. Whether an issue is ready is a judgement;
it used to be a status click kept apart from every command, so that a
handover would not make it for the maintainer. It is now the iteration,
set in a refinement command the maintainer reads before running it:
still the maintainer's act, and visible to every session afterwards.
*Origin: spike #16.*

**Names are read at run time.** Two broken handover scripts reached the
maintainer with board field names from memory. The same holds for the titles of
iterations and for labels. *Origin: dnd-ai-dungeon-master, iteration 001.*

**Scripts that write to GitHub are run against a stand-in first.** A session
without credentials has otherwise never run the script at all. The stand-in is part of
the kit and keeps issues and their order, because one that only records calls shows what
a script asked for, not what it leaves behind or what a second run does. *Origin:
dnd-ai-dungeon-master, iteration 001; #82.*

**Content beside the repository, tooling inside it.** Bodies inside the
repository would be a second task list. Tooling outside it drifts from the
rules it implements, cannot be tested in CI, and gets rewritten — with guessed
names — by the next session that does not find it. *Origin:
dnd-ai-dungeon-master, iteration 001.*

**Cleanup is checked against the pull request, not against `main`.** After
a rebase or squash merge, `git branch -d` refuses a branch whose content is on
`main`, and the usual way round it, `git branch -D`, throws away whatever was
not pushed. Comparing the branch with the merged pull request's last commit is
exact under every merge method. The same is why the process states a rule for
a branch that started early instead of a parameter for the merge method: the
rule holds for every method. *Origin: dnd-ai-dungeon-master, iteration 001a;
ai-dev-process, #17 and #18 (#10).*

**Cleaning up is one command for the whole project.** It took one call per
merged branch, by name and repository by repository, so branches piled up.
The condition for deleting one stays in a single place that both scripts use.
The command is typed by the maintainer, never started by a session: it
deletes branches on GitHub. *Origin: the maintainer, 2026-12-13 (#50).*

**The cleanup closes a finished iteration.** Nothing pointed at the end of one: in a
member repository a milestone stayed open for nine days after its only issue was
closed, through five merges. The cleanup runs after every merge, which is when an
iteration ends. It used to only report, because the retro comes first; now the retro is
an issue of the iteration, so when all are closed there is nothing left to wait for. It
looks at every open iteration and not only at that of the merged branch: the last issue
may be one without a branch, and when a call fails after the branch is deleted, the next
cleanup would otherwise never look again. *Origin: dnd-ai-dungeon-master (#52); #82.*

**The cleanup names what a pull request left open.** Three pull requests were
merged with the place for the maintainer's own result still empty; twice the
try had happened and only the result was not written down. A criterion that
needs a person is the one no check covers, and the merge is the last moment
anyone looks. For the report to mean something, an empty box has to mean that
something is open, so an item that does not apply has none. *Origin:
dnd-ai-dungeon-master, iterations 002a and 002b (#53).*

**A handover removes what it brought.** Files stayed because neither the
script nor the message said to delete them: one script and its seven texts were
still there fifteen days after it had run. What is left beside the repository
should be exactly what has not run yet; otherwise nobody can tell, and it is
the second task list again. A script removes its files last, so one that
fails can be run again. *Origin: the handover that created #50.*

**Every project has a folder, and nothing names an absolute path.** A
checkout moved a day after setup, and the claude.ai instructions and the
handover files still named the old path. The documented `~/coding/<repository>`
matched none of the maintainer's projects, which each live in a folder of
their own with the repositories inside; and where that folder lives is one
developer's habit, not a fact of the project. Commands relative to the
project folder, and scripts that find it from their own location, are true on
every machine. The project folder is also where content beside the repository
belongs, instead of loose between other projects. *Origin: schulplaner,
setup.*

**Numbers are read, not predicted.** GitHub numbers issues and pull requests
in one sequence, which broke a branch-naming assumption twice. *Origin:
dnd-ai-dungeon-master, setup.*

**A correction in review is a commit of its own, in the same pull request.**
In a project of one maintainer the reviews carried no comments: corrections
were asked for in the session before anything was pushed, so the retro input
"what reviews had to correct" was empty by construction. Where the maintainer
committed a correction to the branch, or a commit said it was asked for in
review, the retro found every correction from the commits alone. And merging
code that misses the goal to fix it under another issue costs a round trip
and hides that the issue was imprecise. *Origin: dnd-ai-dungeon-master,
iterations 001 and 001a; schulplaner, iteration 001 (#6).*

## Decisions

**ADRs before the code.** Written afterwards, the options not taken are
already forgotten, and those are the record's value.

**Immutability has a scope.** "An accepted ADR is immutable" would have
forbidden redacting a personal name from a heading. What is protected is the
decision, its reasoning and its consequences. *Origin: dnd-ai-dungeon-master,
setup.*

## Documentation

**The specification is topic documents with one index, not one file.** Two
projects tried the two ways. One specification of 15,000 words left a session
to read all of it or to guess which part mattered. A document per topic was
kept true as the code changed, but nothing said which one covered what, so a
session had to know. An agent should read everything it needs and nothing
else, and a person should find the one page that answers a question: the
index does both. *Origin: compliance-traceability and dnd-ai-dungeon-master
(#46).*

**The index names paths.** "Update the affected documentation" was a
judgement made at the end, when the work felt done. A row with paths makes it
a list that exists before the work starts, and that a script can compare with
the branch. The comparison only reports, because not every change of the code
alters what a document says, and a check that fails without cause is soon
answered with an empty edit.

**Vision, tech stack and changelog have a fixed place and fixed headings.** The
technology in use was spread over ADRs and manifests, so a session planning a
change could not look up what it may use; and what was rejected is asked again
in every project that does not write it down. "Respect the tech stack" can only
be asked of a session that can read it. The visions differed from project to
project, and none said who it is for. *Origin: the maintainer, 2026-12-28 (#54).*

**The changelog line is written with the change.** Then it costs a sentence;
written at the end it is an archaeology of commits. What was built, when, was
otherwise only in closed issues and merged pull requests. The format is checked,
because a list that everybody writes a little differently cannot be read by a
script or skimmed by a person. *Origin: compliance-traceability, which kept it
inside its specification, and dnd-ai-dungeon-master, which had none (#54).*

**The approved plan is the feature spec.** The plan is the one thing the
maintainer reads and approves before code exists, and it was gone afterwards:
Claude Code keeps it in a folder on that machine. The issue shows what was
asked and the pull request what came out; what was decided in between, and
why, was in neither, so the next session at the same code could not read it.
Keeping the same text costs nothing. A second document written afterwards would
be skipped, or would say something else than what was approved, which is also
why it is copied and not written again. *Origin: the maintainer, 2026-12-28
(#56); the sections follow the skill
[feature-spec](https://github.com/https-deeplearning-ai/sc-spec-driven-development-files/blob/main/skills/feature-spec/SKILL.md),
as one file instead of three.*

**A plan has fixed sections, and none is left out.** What a plan contained
differed from session to session, so a question nobody had asked could not be
seen. With "none" as an allowed answer and a missing heading as an error, it
can. A script checks that the headings are there; whether an answer is good is
what the approval is for.

**A feature spec is not kept up to date.** It says what was planned for one
change. Kept true afterwards, it would become a second description of the
product beside the topic documents, and the two would drift apart. What came out
differently is a dated line, so the plan as approved stays readable. That line
also replaces the comment on the issue for a refinement in review: one step and
one file less to hand over.

**A ready issue names the documents it changes.** Whoever refines it looks
into the index then, and finds a document that contradicts the issue before
the code is written instead of after.

**A pull request also names the documents that did not change.** One that was
forgotten and one that still holds look the same in a diff. The script can list
the candidates by path, but whether a text is still true takes reading it. The
reason beside each name shows the reader that somebody did, and the section in
the template shows it when nobody has. *Origin: the maintainer, 2026-12-28
(#49).*

**An accepted ADR changes every document that says otherwise, in its commit.**
Only the architecture was named, so a choice of technology left the tech stack
saying the old thing, and the options not taken were in the ADR alone. A
document that becomes true only with the code waits for it, because the
documents say what holds now. *Origin: the maintainer, 2026-12-28 (#49).*

**Sorting the documents is an issue of its own, in no iteration.** An adoption
or upgrade promises no change in behaviour and is read as such; splitting a
specification in the same pull request would hide both. The index alone already
makes everything findable, so sorting is not urgent, and when it is worth an
iteration's time is the maintainer's to say. The roadmap is the exception and
moves at once, because the next iteration is planned from it. Tried on copies of
two projects: a specification of 15,000 words is cited by section number from
four repositories, so it stays whole, and a plan that moves leaves links behind.
*Origin: compliance-traceability and dnd-ai-dungeon-master (#49).*

## Iterations

**An iteration is one issue, and its sub-issues are the work.** From 0.3.0 to 0.5.0
it was a milestone. A milestone belongs to one repository, so in a project of several
the plan was in as many places, each showing its own part, and they could drift apart.
It also has no order a script can read, so "the next issue" was the lowest number, or
a list in a description that nobody kept. An issue can have sub-issues from every
repository, private ones too, and GitHub keeps their order. *Origin: spike #42 (#81).*

**This is not the epic of before 0.3.0.** That was one of three places to keep in
step, beside an option in a board field and a planning file. It was dropped because
there were three, and because a session could not read the board; not because it was an
issue. Now the issue is the only place: the goal is in its body, the scope and the
order are its sub-issues, and the file is left with what only a file can hold, the
retro. *Origin: spikes #16 and #42 (#81).*

**A list that is not complete is no answer.** GitHub leaves out a sub-issue the session
may not read, without a word, but counts it. Read as complete, the list would name the
wrong next issue, or call an iteration finished while private work is open. So the
scripts compare the count with the list. *Origin: spike #42 (#81).*

**The retro comes last, and is found by its label.** It is an issue from the start so
that it cannot be forgotten, and it is not taken while another is still started or
waiting, because it would look back at something that is not over. Its label says what
it is, because a place in a list changes with one wrong drag. *Origin: spike #42 (#81).*

**The retro closes the iteration.** Before, the retro's issue was created while closing,
by the same script that closed the milestones, so an iteration could be closed without
one, or stay open because nobody started. Created with the iteration, it is worked on
like any other issue, and its merge is the end. An iteration without a retro is left
open, and the cleanup says why. *Origin: the maintainer, spike #42 (#82).*

**Milestones are carried over by a script, and closed ones are left alone.** A running
project must not lose its plan in an upgrade, and an order typed again by hand is an order
with mistakes. Only what is open is plan. Finished iterations are history that nothing
reads; made into issues they would fill every list with work that is done, and their retros
link to the milestones. The script reads the order only from what a list line begins with,
because the real lists name other issues in their remarks ("merged after #175"). It asks
where no script can know: whether an iteration without an open issue is over. *Origin: the
open milestones of two projects, looked at before writing it (#84).*

**An issue is moved alone.** A plan is written in a chat and run later by the
maintainer. A command that set the whole order would undo what was dragged on the page
in between, and would have to list every issue to move one. `order_issue` names one
issue and its neighbour, and a neighbour that is no longer there stops it. *Origin:
#82.*

**The next issue may be in another repository, and the session goes there.** With one
order for the whole project, "the next one of this repository" would jump over what
comes first. The session reads that repository's `CLAUDE.md` before it goes on, because
only there are the rules for its code. It does not clone one that is missing: what is on
the maintainer's machine is the maintainer's choice. *Origin: #81.*

**Scope is the box by default, and iterations are cut small.** In spare-time
work a time box only produces a recurring sense of having missed it. A scope
box has nothing else that stops growth; the first answer was a cut order
planned ahead, but iterations stayed large and felt rigid, and the
maintainer wanted to bring in what mattered more without the plan blocking
it. Small iterations make growth cheap to see, and an iteration that ends
when its goal is met, moving what is open, needs no cut order. A project
with real deadlines sets the box to time. *Origin: dnd-ai-dungeon-master,
iteration 001, which grew; spike #16.*

**Scope may be added at any time, but never invisibly.** Requirements were
added to running iterations several times, in two projects: once by hand in
three places, twice inside open pull requests where neither the issue nor
the iteration showed them. The retro found them only because commit messages
said so. Adding is allowed because priorities really change; the issue in the
iteration before the work is what keeps it visible. *Origin:
dnd-ai-dungeon-master, iteration 001a; schulplaner, iteration 001 (#9).*

**When the goal is met, the iteration ends.** A goal was reached at the table
several times while the iteration stayed open, because everyone looked at
its open issues rather than its done criterion. A point in `discipline.md`
makes the check happen; an iteration with only its retro left is the other signal. *Origin:
dnd-ai-dungeon-master, iteration 001 (#7).*

**An MVP is a state, not an iteration.** A large iteration that is the MVP
grows and blocks everything behind it. As a mark in the roadmap, the MVP stays
the aim while small iterations reach it. It used to be a section of the vision,
but it is a point on the way, not part of the purpose. *Origin: spike #16;
#55.*

**The roadmap holds goals and order, the iteration's issue scope and status.** A plan
further ahead than one iteration is needed to choose the next one, and it had
no place: one project kept it as a file in the folder for retros, another as a
chapter of its specification. A file fits
goals, because it is read as a whole and changed in a reviewed pull request;
status changes daily and by itself, which fits GitHub. Kept in both, it drifts
apart. *Origin: dnd-ai-dungeon-master
and compliance-traceability (#55).*

**The retro reads evidence.** Memory finds what was annoying last week, not
what was costly. The evidence is gathered by a script, over REST: the commands
the skill used to list went through GraphQL, which refused 100 pull requests
with their reviews and commits as too large a query, and which a cloud session
cannot use at all. The script prints nothing when a call fails, because a retro
built on half the evidence looks the same as one built on all of it. *Origin:
compliance-traceability, setup (#44).*

**The roadmap is checked before the open issues move.** A retro looked back, and
nothing asked whether the plan ahead was still right, at the moment when most is
known: one goal was written before three other iterations closed, and never looked
at again. Open issues went "to the next milestone", which made it the place for
leftovers, whatever its goal. Asked first, the question settles where each of them
belongs. The plan is decided by the maintainer in one table, and "nothing changes"
is an answer, because a step that always has to find something soon invents it.
*Origin: dnd-ai-dungeon-master, iterations 002 to 002b (#58).*

**An iteration that has an issue keeps its number.** Branches, feature specs,
retros and links carry it, so a renumbering would break what is already written.
A letter leaves room in between. *Origin: dnd-ai-dungeon-master (#58).*

**Learnings are marked `[project]` or `[generic]`.** Without the mark, a
project-specific lesson becomes a rule for every project, or a generic one
stays in one project's `CLAUDE.md` and is learned again elsewhere.

## Projects of several repositories

**One home repository for what belongs to the whole project.** Vision, ADRs
and iterations in two places become two ledgers within a week. A
project of one repository is its own home, so the rule costs it nothing.
*Origin: compliance-traceability, a public and a private repository with a
third, private one created as home.*

**Members import the home `CLAUDE.md` instead of copying it.** A copy of the
parameters in every repository drifts; an import is one file. The price is
that the repositories must be checked out beside each other, and a session
without the home checkout is told to stop rather than work without the hard
rules.

**Nothing flows from private to public.** In a project with licensed or
confidential material, a leak is rarely a file: it is a sentence in a commit
message, an issue title, a pull request summary. The rule names those
channels because they are where it happens.

**Issues of one piece of work name each other, by a helper.** The rule asked
for it, and the example script for an upgrade left it out: it finished one
repository before the next, when the later issues had no number yet. An
example is copied as it is, so the rule was met only when a session noticed.
Creating every issue first and linking them afterwards is the only order that
works. Only numbers are written, because a title from a private repository
would reach a public one. *Origin: compliance-traceability (#45).*

**A member's architecture stands on its own.** A reader of a public member
may never see the private home repository. A summary that only links to ADRs
there explains nothing to them.

## Facts scripts read

**Data a script needs is in a file the script reads.** When projects still
had boards, "the owner's only board" stopped being true the day a second
project got one, and an environment variable to set before every run is a
rule that will be forgotten. So `.ai-dev-process.conf`, committed with the
repository, names the project's repositories. *Origin: the second board, for
compliance-traceability.*

**What a session needs lives in issues.** A gate holds only if
the session that should stop can see it. Issues, their sub-issues and pull requests
are readable over REST by every session that can read the repository; a
board needs the `project` scope, which only a session on the maintainer's machine
has. A chat is refused it over REST as well. *Origin: spikes #16 and #42.*

**A board returns, as a view that a script calculates.** The one dropped in 0.3.0 was
where a status was decided: a person had to click it and forgot, and a session had to
read it and could not. Both are gone. The status follows from what is on GitHub
anyway, the label, the branch, the pull request and the closing, so nobody sets it, and
nothing reads it, so a board that is behind misleads no script. What is left is what
the maintainer missed without it: one page with every issue of all repositories.
*Origin: the maintainer, spike #42 (#83).*

**The script runs at the end of each step, and nobody starts it.** A command to
remember would be the forgotten click again. The same functions that check whether an
issue may start calculate the status, so the two cannot disagree. A session may run it
without asking, because it decides nothing and can be repeated. It never fails the step
it belongs to: the step did its work, and the next run catches up.
*Origin: #83.*

**A script sets the board up, and lists the clicks that are left.** A board that lacks a
status or is grouped by something else shows nonsense, and a guide with every setting is
followed once and then not again. The script can be run at any time and names only what is
still to do. Statuses keep their identity, so a board that somebody has used already loses
nothing. *Origin: spike #42 (#84).*

**It looks again after it wrote.** GitHub's own rules for boards write a moment later
and would win: an issue just added becomes *Backlog*. They also add the sub-issues of
an iteration while the script does, so "already there" is no failure; the trial on a
real board stopped at that. And it never sets *Done* on an
open issue, because a rule that is on by default would then close it.
*Origin: spike #42 and the trial of #83.*

**A chat attaches the project's repositories instead of reading the web.** What and
why is worked out in chat, so its commands have to run there. A new chat has `gh` and
no repository; the refusal does not say that one can be attached, so a session gave
up or read the public web page. That page lacks every private repository and does not
say so, and an answer built on it looks complete. For the same reason all of them are
attached and not only the one at hand: GitHub leaves an issue of a missing repository
out of some lists without a word. The message names the access as well: in the trial a
public repository was asked for with read access, nothing was attached, and "attach it"
alone would have left the chat stuck. *Origin: spike #42 (#80).*

**Existing labels are left as they are.** Creating labels with `--force`
silently recoloured a project's own labels. A setup step must not overwrite
what the project already decided; updating is an explicit option.
*Origin: dnd-ai-dungeon-master, adopting 0.1.0.*

## Distribution

**Rules are files in the project, not plugin content.** A plugin cannot carry
instructions that load in every session — only skills, which load when they
match. A rule that only exists in a skill holds only sometimes: the
conditional rule again. Files in the repository are also what a chat session
reads, and what a pull request reviews together with the scripts.

**Managed files are never edited in a project.** A local edit forks the
process silently; the next upgrade would either overwrite it or never happen.
The lock makes the fork visible, and the deviation section gives the project
a legitimate place to differ.

**Upgrades happen between iterations.** A rule that changes mid-iteration
changes the meaning of work already planned under the old one.

**An upgrade is the first issue of the next iteration.** Since every piece
of work needs an issue in an iteration, an upgrade needed one too, and nothing
said which: one project gave it an iteration of its own, with a retro for a
version bump. The start of the next iteration is where an upgrade between
iterations already happens. Its issue is created by the handover, which then
renames the branch the session committed on, because a session without
credentials cannot learn the number first. *Origin: dnd-ai-dungeon-master,
upgrade to 0.3.0 (#34).*
