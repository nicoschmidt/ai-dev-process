<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Iterations

An iteration is a unit of work with one goal. The **done criterion** — what
"the goal is reached" means in this project, such as "playable at the table" —
and the **iteration box** are process parameters in `CLAUDE.md`.

## An iteration is an issue, and its sub-issues are the work

- Each iteration is one issue in the **home repository**, with the label
  **`iteration`** and the title `NNN <short goal>`. Its body starts with the goal,
  one sentence. It is the one place where the iteration is planned.
- **Its scope is its sub-issues**, from every repository of the project. The body
  has no list of them: a second list drifts apart from the first.
- **The order of the sub-issues is the order of the work.** GitHub keeps it, and it
  can be changed at any time.
- **The last sub-issue is the retro**, an issue of the home repository with the label
  `retro`, created when the iteration is planned. It is next only when every other
  one is closed, not while one is still started or waiting. Nothing comes after it.
- **The iteration closes with its last issue.** Nobody closes it by hand:
  `clean-up.sh` and `after-merge.sh` do, when all its sub-issues are closed and a
  retro is among them. So it closes after the retro's merge, and not without one.
- The goal names something the project's users can do afterwards that they
  could not do before.
- Iterations are cut small: one goal, a few issues. The **current iteration**
  is the open one with the lowest number in its title that is not an `idea`. One that
  still is an `idea` is not planned yet.
- **An iteration issue is never built itself.** It has no branch and no pull request.
- An issue has one parent, and here that is its iteration. So an issue that is too
  large is not split into sub-issues of its own, but cut into several of the
  iteration.
- Nobody keeps status by hand. An issue's state, its pull request and its
  iteration show where the work is, to every session that can read the project's
  repositories. **One that may not read all of them has no answer**: GitHub leaves out
  what it may not show, without a word. The scripts compare the list with GitHub's
  count and say `unknown` when they differ.

## What comes after it is the roadmap

- `docs/roadmap.md` in the home repository holds the **goals and the order** of
  the coming iterations, a few sentences each. The iteration's issue holds the scope
  and the status. So the roadmap has no issue numbers, no checkboxes and no
  status: a list kept in both places drifts apart.
- **The next iteration is made from the first section that has no issue.** The section
  `Iteration 003 — Export` becomes the iteration `003 Export`; short goal and
  goal are taken over word for word.
- Sections without an issue may be renumbered, reordered, changed or
  dropped at any time; that is what an earlier iteration teaches. One that has an
  issue keeps its number, and a new one in between takes the number before it
  with a letter, `003a`.
- **An MVP**, the first state after which the users would choose to use the
  result, is not an iteration. It is a mark in the roadmap, between the
  iteration that reaches it and the next.
- The file changes at two moments: when an iteration is planned, and when one
  closes. Then its section becomes a line under *Done*, with a link to the
  retro.
- In a project of several repositories it is the one place that shows the
  order of the whole.

## Scope

- **When the box is scope** (the default): the iteration ends when its goal
  meets the done criterion, not when a date arrives.
- **Scope may be added at any time**: to the current iteration, or as a new
  iteration that comes before it, when the maintainer wants something now.
  Before it is built, it is a sub-issue of that iteration. Nothing is built that
  no iteration shows.
- **When the goal is met, the iteration ends**, even with issues still open.
  Each goes where its goal is, which the look at the roadmap decides (below),
  before the retro is merged. Small iterations and this move replace a cut order planned ahead.
- **When the box is time**: the iteration's issue names the day it ends, in the line
  below the goal. It ends then, and what is open moves on in the same way.
- **An upgrade of ai-dev-process** happens between iterations, so it is the
  first issue of the next iteration. It needs no iteration of its
  own; what it teaches goes into that iteration's retro.

## Every iteration ends with a retro and a look at the roadmap

The retro is a file in `docs/iterations/` of the home repository,
`NNN-<short-goal>.md` from `docs/iterations/TEMPLATE.md`, written when the
iteration ends, on a branch and in a pull request of the retro's issue: what shipped against the goal, what moved on, and the process
learnings. The folder holds retros only, no plans. A retro's input is not
memory; `scripts/process/iteration-evidence.sh "<NNN short goal>"` gathers it:

- the open and closed issues labelled `process` since the iteration started,
  in every repository of the project
- the issues of the iteration, and the pull requests merged for them, with
  what their reviews had to correct: the review comments, and the commits
  with their authors, where a correction is a commit of its own
  (`workflow.md`, corrections in review)
- the issues that moved on, and why

**Then the roadmap is checked, before any open issue moves**: is each coming goal
still right, is the order, is something missing or no longer needed, is the MVP
mark in the right place? The maintainer decides; that nothing changes is a valid
answer. What changed and why is in the retro, under *Re-planning*, and the roadmap
changes in the same pull request. After that, and before the merge, each open issue
goes to the iteration whose goal it serves, to none if that is still a section of the
roadmap, or is closed. One issue is moved at a time, and the order of the others stays.

**Every follow-up the retro names is an issue**, also one that changes no file
(`workflow.md`, a step that changes no file). "Needs no issue" is how a follow-up
gets lost: nobody reads an old retro before starting work.

Each process learning is marked:

- `[project]` — true for this project only. It becomes a change to
  `CLAUDE.md` (a parameter, a hard rule, or a deviation), through an issue.
- `[generic]` — would be true for another project too. It goes to the process
  repository named in `CLAUDE.md`: the `process` issue is transferred there, or
  a new one is drafted. It is not patched into the files managed by
  ai-dev-process here.
