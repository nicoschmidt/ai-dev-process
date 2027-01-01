<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Feature specs

The plan the maintainer approves before a feature or bug is built is its
**feature spec**, and is kept in the repository. It is one text: there is no
second document and no second approval. It says what was decided between the
issue and the pull request, which neither of them shows.

- **Required for features and bugs.** Chores, documentation and spikes need
  none.
- **Place and name**, in the repository of the issue, in one flat folder:

  `docs/feature-specs/<iteration>-<issue>-<yyyy-mm-dd>-<short-name>.md`

  for example `003-44-2026-12-28-export-csv.md`. The iteration is the number in
  the iteration's title (`002b` is one), the date the day of the approval.

## Before the approval

- **The plan has the sections of `docs/feature-specs/TEMPLATE.md`**: what is
  included and what is not, the constraints, the task groups, how each
  acceptance criterion is shown to hold, and the documents read and to change.
  More sections are allowed. None is left out: "none" is an answer, a missing
  heading is not. For a bug, a line per section may be enough.
- **A feature that changes what the users see and has no visual reference**
  (`workflow.md`) says under *Included*, in a few sentences, what it will look
  like: which elements, where they sit. So the look is approved before it is built.
- It is written in the repository language from the start, because the approved
  text is the one committed.
- **A new ADR stops the plan.** When *Constraints* says that one is needed, it
  is written and accepted first (`decisions.md`), and the plan is made after.
- In a public repository the feature spec is published with the code. It says
  nothing that came from a private one (`repositories.md`).

## After the approval

- **The approved text is copied word for word**, from the file plan mode saved
  it in or from the text as it was approved. It is not written again from
  memory: the maintainer may have edited the plan before approving it.
- It is the **first commit on the branch**.
- **From then on it is a record.** Its sections are not rewritten, and nothing
  is ticked off in it; the commits show the progress.
- **What turns out differently is a dated line under *Changes after
  approval***, in the commit that makes the change: a departure found while
  building, or a refinement asked for in review (`workflow.md`).
- After the merge the file is not changed any more. What holds now is in the
  topic documents (`documentation.md`).

`scripts/process/check-docs.sh` checks the name and the sections in CI. It
cannot see that a feature has no feature spec at all; that is noticed in review,
where the pull request links it.
