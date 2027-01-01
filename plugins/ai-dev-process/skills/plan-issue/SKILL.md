---
name: plan-issue
description: Work out one idea into a ready issue - read it with the documents it touches, say whether it is worth doing, ask what is open in one round, write checkable acceptance criteria, propose its iteration and its place there, and hand over one script that updates the issue. Without a number it lists the open ideas. Use for "Issue 8 ausgestalten", "plan issue 8", "Idee ausarbeiten", "refine issue 8", "mach aus der Idee ein Issue". Not for noting an idea in passing (capture-idea), going through all of them (refine-backlog), planning how a ready issue is built (start-issue) or planning an iteration (plan-iteration).
argument-hint: "[issue-number or idea]"
---

# Work out one issue

Turns **one** idea into an issue that meets the definition of ready. It settles
*what* is wanted and why; *how* it is built is planned by `start-issue`. The rules
are in `.claude/rules/process/`: `workflow.md` (definition of ready),
`documentation.md` and `handover.md`; where this skill and a rule disagree, the
rule wins. It works in a chat session and in Claude Code. Nothing is built here.

**Where the project's rules still call an iteration a milestone**, it runs a release
before 0.6.0: say so and suggest the upgrade (`adopt-process`). Until then its own rules
and helpers win over what is written here.

**In a chat, the project's repositories are attached first**, every one in
`.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
to attach them, and go on when the maintainer has agreed. A private one needs read
access; a public one is attached only with push access, which is not used. Only where
attaching is not possible, hand the command over and read the output the maintainer
pastes. The web page is no substitute: it leaves out what is private, without a word.

## 1. Which one

- **A number**: that issue, in the repository of the checkout. In a project of
  several, ask when the number could mean more than one.

  ```bash
  gh api repos/<owner>/<repo>/issues/44
  gh api --paginate "repos/<owner>/<repo>/issues/44/comments?per_page=100"
  ```

  - *Closed*, or *started* (a branch or an open pull request carries its
    number): say so and stop. A change to work under way is a correction or an
    extension (`workflow.md`).
  - *No `idea` label*: it was refined before. Fill in only what is missing, such
    as the `Docs:` line or the iteration, and leave the rest as it is. If nothing
    is missing, say so and name `/ai-dev-process:start-issue 44`.
- **No number**: list the open ideas of every repository in
  `.ai-dev-process.conf`, the oldest first, and ask which one:

  ```bash
  gh api --paginate "repos/<owner>/<repo>/issues?labels=idea&state=open&direction=asc&per_page=100" \
    --jq '.[] | "#\(.number)  \(.title)  [\([.labels[].name] | join(", "))]"'
  ```

- **A text**: an idea that is not an issue yet. Pick the repository as
  `capture-idea` does, and look through the titles of its open issues for one that
  covers it. If there is one, go on with that.

## 2. Read

The index `docs/README.md` and the documents whose rows match; `docs/vision.md`
and `docs/roadmap.md` where there are any, in a member those of the home
repository; the ADRs that apply. The code only as far as it answers what the
product does today. Name what was read.

**An idea may be older than what it is about.** Look at the state of the issues it
names, and compare what it observes with today. What has been built since falls
away or changes the proposal; say so.

## 3. Is it worth doing

Say in a sentence or two what the idea seems to mean, and recommend one outcome.
The maintainer decides.

- **refine**: go on with step 4
- **close, merge, move or transfer**: as in the table of `refine-backlog`. Look
  for this first: an existing issue or a document covers it already, or it is
  among the vision's non-goals.

Where the answer is plainly *refine*, do not wait for it: put it together with
the questions of the next step.

## 4. Ask what is open

What is wanted is the maintainer's to say, so asking is the normal case here:
**scope, behaviour at the edges, and what is out**. A wrong acceptance criterion
costs more than a question.

- One round, with the session's tool for it where it has one, a few questions,
  the recommended answer first. A second round only when an answer opens
  something new.
- Questions the idea itself leaves open, or that a comment asks, come first.
- A feature that changes what the users see: is there a mockup, a sketch or a
  screenshot, and where? "No" is a normal answer.
- Not asked: what the issue, the documents or the code answer, and how it will be
  built. What is obvious is decided, and named with the draft.

## 5. Write it

- **The form** that matches: feature, bug or spike, with the headings as the issue
  forms in `.github/ISSUE_TEMPLATE/` render them (`### What and for whom`,
  `### Acceptance criteria`, …), in the repository language. If the repository has
  forms of its own, those.
- **Acceptance criteria** are statements somebody can check: "the export contains
  one row per entry, with a header", not "make exporting better".
- **Two lines of their own**, because a script reads them:
  `Needs: #12, ADR-0003` or `Needs: none`, and
  `Docs: runtime.md — the turn can be cancelled` or `Docs: none`.
- **A feature has a third**: `Visual: docs/design/export.png` or `Visual: none`.
  If not every session can read the reference, its substance goes into the issue
  (`workflow.md`, visual reference).
- **A step that changes no file**, such as editing issues, a setting on GitHub or
  trying the result with its users, is an issue of its own with the labels
  `type:chore` and `maintainer` (`workflow.md`), `Docs: none`, and criteria that say
  what is done or known afterwards. Where the idea contains one beside work on files,
  it is cut off, and what builds on it names it in `Needs:`.
- **Too large for one pull request**: propose the cut. The idea becomes the first
  part and keeps its number; each other part is an issue of its own, with `Needs:`
  where it depends on one.
- **A decision is missing** that is expensive to reverse: the first issue is the
  ADR (`write-adr`), and this one needs it.
- **The idea's own text stays**, at the end, because editing the issue replaces
  it:

  ```bash
  { printf '\n<details><summary>Original idea</summary>\n\n'
    gh api repos/<owner>/<repo>/issues/44 --jq .body | sed 's/^/> /'
    printf '\n</details>\n'; } >> issue-44-body.md
  ```

## 6. Check it

Go through the definition of ready in `workflow.md`, item by item, and say what
holds. Propose the iteration: the current one, a later one, or none yet. Without
one the issue is refined but not ready, and that is fine. It goes to the end, before
the retro; propose another place when it matters earlier, and say why.

**Show the finished text in the conversation**, with the title, the iteration and
what was decided without asking. Write the script when the maintainer agrees.

## 7. Hand over one script

The bodies go to `issue-<n>-body.md` in the project folder, and
`plan-issue-<n>.sh` beside them. For an idea that is not an issue yet, a short
name takes the place of the number, and the script only creates.

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/<repository>"
source scripts/process/gh-issues.sh
issues_connect
iteration_check "003 Export" || exit 1       # before anything is changed

gh issue edit 44 --title "Export the report as CSV" --body-file ../issue-44-body.md \
  --remove-label idea --add-label type:feature
set_iteration 44 "003 Export" || exit 1
order_issue 44 before 41 || exit 1           # only where the end is not the place

# the second part of the cut
create_issue "type:feature" "003 Export" "Choose the columns of the export" \
  < ../issue-export-columns-body.md || exit 1

# a step that changes no file
create_issue "type:chore,maintainer" "003 Export" "Try the export with two users" \
  < ../issue-try-export-body.md || exit 1

handover_done ../issue-44-body.md ../issue-export-columns-body.md ../issue-try-export-body.md
```

- Real numbers and titles, no placeholder. Without an iteration, the lines with
  `iteration` and `order_issue` go, and `create_issue` gets `""`.
- Other labels, such as `process` or `from:…`, stay.
- Run it once against the stand-in `scripts/process/stand-in-gh.sh` before handing it
  over (`handover.md`).
- The iteration is the maintainer's decision that the issue is ready. Say which
  one the script sets, and the place.

To run in the project folder:

```bash
bash plan-issue-44.sh
```

Then name the next step: `/ai-dev-process:start-issue 44`, or what the issue still
waits for.
