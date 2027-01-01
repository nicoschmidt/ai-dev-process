<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Workflow

Binding for every assistant working in this repository. Project-specific
values — languages, the iteration's done criterion, extra rules — are in
`CLAUDE.md` under **Process parameters** (in a member repository, the home
repository's `CLAUDE.md`, which it imports). Where `CLAUDE.md` records a
**Process deviation**, the deviation wins. Which repositories belong to the
project, and where each kind of work lives, is in `repositories.md`.

## Issues are the only task list

- GitHub issues are the single source of truth for work items. No TODO files,
  no backlog in markdown, no list in a branch.
- An issue lives in the repository whose contents it changes; work for the
  whole project lives in the home repository.
- **No work without an issue.** Before the first edit, name the issue and the
  branch. If no issue exists, write one first — or, where the environment
  cannot create it, draft it and hand it over (see `handover.md`).

## Ideas are captured at once, and refined later

An idea noticed in passing is worth seconds now and is gone by the next
session. So capturing it is cheap and refining it is a separate step.

- **Capture** is an issue with the label `idea`: a title, and a line or two if
  they come for free. Nothing else is required — no acceptance criteria, no
  size. The `Idea` issue template is exactly that.
- Observations about the *way of working* rather than the product carry the
  label `process` as well. The retro reads them; see `iterations.md`.
- When the maintainer mentions an idea in passing ("we should…", "at some
  point…"), offer to capture it — one sentence, not a discussion.
- Creating an `idea` issue that the maintainer has dictated is the one step on
  issues, branches or pull requests on GitHub that an assistant with credentials may
  take directly. An idea commits nobody to anything, and capture must cost seconds.
  Everything else in `handover.md` still applies.
- **Ideas are issues, never draft items on a board.** A draft carries no
  labels and is invisible to every session that reads issues, and so to the
  retro.
- **A board is a view that a script fills**, where the project has one.
  `scripts/process/sync-board.sh` calculates every status from the issues, branches and
  pull requests. Nobody sets one by hand, and no rule, script or session reads one:
  what stands there can be behind, the issues cannot.
- **An `idea` issue is never worked on.** It leaves the inbox only through
  refinement (below).

## Definition of ready

Refinement turns an idea into work, or closes it:
`/ai-dev-process:plan-issue <n>` works out one, `/ai-dev-process:refine-backlog`
goes through all of them. An issue is ready when:

1. it uses one of the templates — feature, bug or spike — and carries the
   matching `type:` label instead of `idea`
2. its acceptance criteria are checkable statements, not intentions
3. it is small enough for one pull request; anything larger is cut first
4. it names what it needs: the issues and ADRs it depends on
   (`Needs: #12, ADR-0003`), or "none"
5. it names the documents it will change, with a line each
   (`Docs: runtime.md — the turn can be cancelled`), or `Docs: none`; see
   `documentation.md`
6. a feature says where its visual reference is
   (`Visual: docs/design/export.png`), or `Visual: none`; see below
7. it is a sub-issue of an open iteration that is not an `idea` (`iterations.md`)

Every item can be read from the issue and its iteration, by every session that can
read the project's repositories. Putting the issue into the iteration is the
maintainer's judgement that it is ready, made in refinement; there is no separate
click.

**A visual reference** is a mockup, a sketch or a screenshot of what the users
will see. `none` is valid for every feature, also for one that changes what they
see, and a missing line reads as `none`: the line stops nothing, it shows that
there is no reference. Where there is one that not every session can read, the
issue states its substance: which elements there are, where they sit, colours,
type and spacing.

## A step that changes no file

**Every step is an issue, whether or not it changes a file.** Editing issues, a
setting on GitHub, or trying the result with its users is an issue with the label
**`maintainer`** beside its `type:` label, normally `type:chore`. Written as a
sentence in a retro or an iteration's goal, it has no state: nothing can wait for it, and
nobody notices that it is missing.

- It is in the repository whose settings or issues it is about, otherwise in the
  home repository.
- It meets the definition of ready like any other, with `Docs: none`. Its criteria
  say what is done or known afterwards. That it fits one pull request does not
  apply.
- It has no branch, no feature spec and no pull request. An assistant prepares what
  can be prepared and builds nothing.
- **The maintainer closes it, with a comment that says what was done or what came
  out.** The retro reads that comment.
- A step that turns out to change a file loses the label and is planned like any
  other issue.

## Which issue next

The next issue is the first one in the order of the current iteration that is open,
whose needs are all closed and that nobody has started, unless the maintainer
names another. An issue is started when it has a branch or an open pull
request; the ones that are passed over are named. When the next one is the
maintainer's step, it is not passed over: what comes after it may build on what it
finds out. The retro is next only when every other issue is closed.

**It may be in another repository of the project.** Then the session goes on there: it
names the repository, changes to its checkout in the project folder, reads its
`CLAUDE.md` and checks the issue in it. Where it is not checked out, the session
stops and hands over the command that clones it.

**`/ai-dev-process:start-issue [<n>]` is the way to start**: it takes an issue
from the check to the handover. Before the first edit,
`scripts/process/issue-ready.sh [<n>]` checks the definition of ready, the
needs, and that nobody has started it; without a number it finds the project's next
issue. The session itself judges items 2 and 3, which no script can. If
something is missing, the session stops and says which item.

A feature or bug is then planned, and nothing is built before the maintainer
has approved the plan. The approved plan is the first commit on the branch, as
the issue's feature spec; `feature-specs.md` says what it contains.

## Branches, commits, pull requests

- **Never commit to `main`.** Not for documentation, not for a one-line fix,
  not because the change is obviously correct. There is no threshold below
  which this stops applying. The `.githooks/pre-commit` hook refuses such a
  commit; it is a backstop, not the rule.
- Branch name: `<type>/<issue>-<slug>`, for example
  `feat/42-export-csv`. Branch types are listed in `CLAUDE.md`.
  Every branch has an issue, so every branch carries its number.
- GitHub numbers issues and pull requests in one sequence. Read the number
  from GitHub; never predict it.
- One pull request per issue, apart from those labelled `maintainer`, which have
  none. The body references the issue (`Closes #n`) and
  fills in the template rather than restating the commits.
- **What is open in a pull request can be seen in it.** A criterion only the
  maintainer can check gets a line of its own,
  `<criterion>: _to be filled in by the maintainer_`, with exactly these words
  in every language. An unticked box means that something is open; an item
  that does not apply is written `- n/a: <item>`, without a box. The cleanup
  after the merge names both kinds that are still there.
- A branch starts from `main` after the previous pull request is merged. One
  that had to start earlier is rebased onto `main` after that merge, and
  pushed with `--force-with-lease` if it was pushed already. That holds under
  every merge method, so the process does not need to know which one the
  maintainer uses.
- After the merge, `scripts/process/after-merge.sh <branch>` cleans up, or
  `scripts/process/clean-up.sh` for every branch of the project. They delete a
  branch only where it is at the merged pull request's last commit, and say
  when the iteration of the merged issue has no open issue left.
- **Never merge your own pull request.** The maintainer reviews and merges.
- Commits use Conventional Commits: `feat:`, `fix:`, `docs:`, `test:`,
  `refactor:`, `chore:`. The message carries the reasoning — a chat window
  does not survive, a commit message does.

## Corrections in review

What the maintainer notices in review or while testing a pull request is
either a refinement of its issue or an extension of it.

- **A refinement** changes how the issue's goal is met: a criterion was
  imprecise, or the assistant assumed something the maintainer did not. It goes
  into the same branch and pull request, as a commit of its own whose reasoning
  starts with "At the maintainer's request in review:". The amended criterion
  is a line under *Changes after approval* in the feature spec, in the same
  commit. An issue without a feature spec gets it as a comment. So what was
  built can be read beside what was asked. Merging code that misses the goal,
  only to change it again under another issue, is the worse path.
- **An extension** adds something the issue's goal did not contain. It is an
  issue of its own (`iterations.md`, adding scope).
- The maintainer decides which it is. When a request looks like an
  extension, the assistant says so once, then does as decided.
