<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Process

How work moves through this project, written for the maintainer: first the whole
on one page, then the details.

The rules are in `.claude/rules/process/` and in `CLAUDE.md`, and they are
binding. **Where this document and the rules disagree, the rules win** — and
that is a defect to fix, not a choice to make.

## The process on one page

```mermaid
%%{init: {"flowchart": {"rankSpacing": 28, "nodeSpacing": 30, "wrappingWidth": 280}}}%%
flowchart TD
  idea["Capture an idea"] --> refine["Work out the issue"]
  refine -. "hard to reverse" .-> adr["Write the ADR first"]
  adr -.-> iteration
  refine --> iteration["Plan the iteration"]
  iteration --> ready{{"Issue ready?"}}
  ready -- "not yet" --> refine
  ready -- "yes: it is in the iteration" --> start["Start the issue: read, plan"]
  start --> plan{{"Plan approved?"}}
  plan -- no --> start
  plan -- yes --> build["Build, test, hand over"]
  build --> review{{"Review and merge?"}}
  review -- correction --> build
  review -- merged --> clean["Clean up"]
  clean --> goal{"Goal reached?"}
  goal -- "no: next issue" --> ready
  goal -- yes --> retro["Close the iteration: retro"]
  retro --> roadmap{{"Roadmap still right?"}}
  roadmap -- "keep or change it" --> iteration
  classDef gate stroke-width:4px
  class ready,plan,review,roadmap gate
```

The four boxes with a thick border are the maintainer's decisions; nothing goes
on without them. In between, the assistant works and hands over.

**What to type, and where.** *Chat* is a claude.ai or Cowork session with the
project's repositories attached, which it offers at its start; what each kind of session can do is in
`.claude/rules/process/environments.md`. Where both work, the better place comes
first, with the reason. A skill also starts when you say in your own words what
you want, except `clean-up`.

| Step | What happens | Type | Where | Result |
| --- | --- | --- | --- | --- |
| Come back to the project | where it stands, what is left | `/ai-dev-process:project-status` | Claude Code, or chat: it runs a script | one suggested next step |
| Capture an idea | a title, in seconds | `/ai-dev-process:capture-idea` | either, wherever it comes to mind | an `idea` issue |
| Work out one issue | what is wanted, and what is out | `/ai-dev-process:plan-issue 8` | chat, or Claude Code: it is about what and why | a ready issue |
| Go through all ideas | close, merge, move or work out each | `/ai-dev-process:refine-backlog` | chat, or Claude Code: the same reason | an empty inbox |
| Decide something hard to reverse | the options, the decision, before the code | `/ai-dev-process:write-adr` | chat, or Claude Code: options are argued there | an accepted ADR |
| Plan the iteration | the goal from the roadmap, the issues it needs | `/ai-dev-process:plan-iteration` | chat, or Claude Code: goals are what and why | an iteration: one issue with its sub-issues in order |
| Start an issue | the next one of the project: check, plan, build, test, documents | `/ai-dev-process:start-issue 12` | Claude Code only: it works on the code | a branch with its feature spec, and the pull request handed over |
| Hand over other work | the text and the command, ready to run | `/ai-dev-process:handover` | where the work was done, mostly Claude Code | an issue or a pull request |
| Review and merge | the maintainer alone | — | GitHub | the change on `main` |
| Clean up | merged branches, files handed over | `/ai-dev-process:clean-up` | Claude Code: it deletes on this machine | nothing left over |
| Close the iteration | the retro, then whether the roadmap still holds | `/ai-dev-process:close-iteration` | chat, or Claude Code: it is about goals | the retro, the roadmap, a closed iteration |
| Pass on a learning | what another project would hit too | `/ai-dev-process:upstream-learning` | either, mostly out of a retro | an issue in the process repository |
| Adopt or upgrade the process | install a release in every repository | `/ai-dev-process:adopt-process` | Claude Code, or chat: it compares and runs scripts | a pull request in each repository |

Without a number, `plan-issue` lists the open ideas and `start-issue` takes the
next ready issue. Without Claude, `bash scripts/process/project-status.sh` says
where the project stands.

## Not a step of the chart

| What the maintainer wants | What to do next |
| --- | --- |
| Something matters more right now | Write it as an issue and put it where it belongs in the order of the current iteration, or in a new iteration before it. It is never built without an issue. |
| Work was prepared in a chat session | Read the local branch diff, push it, open the pull request. |
| A step changes no file, such as a setting or a trial with users | Write it as an issue too, with the label `maintainer`. As a sentence somewhere it is forgotten. |
| Something feels too big | Cut it into issues that each fit one pull request, before it enters an iteration. An issue has one parent, the iteration, so the parts stand beside each other in it. |
| The process itself gets in the way | Capture a `process` idea. The retro will find it. |

For a branch that is behind, a commit on `main` and the like, see
[When something goes wrong](#when-something-goes-wrong).

## Capture

An idea is captured where it occurs, in whichever way is nearest:

- **Phone or browser:** New issue → **Idea**. The title is enough.
- **Terminal:**
  `bash scripts/process/capture-idea.sh "<title>"` — add `--process` for the
  way of working. For an idea about the whole project, from a member
  repository: `GH_REPO=<home repository> bash scripts/process/capture-idea.sh "<title>"`.
- **A chat session:** say "Idee: …". The assistant writes the title and a
  prefilled link to the Idea form; one tap submits it.
- **Claude Code:** say "capture: …". It creates the issue directly — the one
  step on issues it may take itself.

Ideas are never worked on as they are. Ideas about the process stay in this
repository with the `process` label until the retro decides whether they are
`[project]` or `[generic]`.

## Refinement

`plan-issue` reads one idea with the documents it touches, asks what only you can
answer, shows the finished text, and hands over one script. `refine-backlog` goes
through the whole inbox. For each open `idea` issue, one outcome:

- **close** it as not planned, with one line why — most ideas deserve this,
  and that is fine
- **merge** it into an existing issue, and close it as a duplicate
- **transfer** it to the process repository when it is clearly generic
- **refine** it: rewrite it to a template, checkable acceptance criteria, what
  it needs, and an iteration — until it meets the definition of ready in
  `.claude/rules/process/workflow.md`

Putting an issue into an iteration is the decision that it is ready.

## An iteration on GitHub

An iteration is one issue in the home repository, with the label `iteration`, the
title `NNN <short goal>` and the goal as its first sentence. Open it to see the whole
plan: its sub-issues are the work of all repositories, in the order in which it is
done, with a tick at each that is closed. The last one is the retro, and the cleanup
after its merge closes the iteration. To change the order on the page, drag a sub-issue
to its place.

**On a board**, where the project has one (`board_owner` and `board_number` in
`.ai-dev-process.conf`), every issue of all repositories stands under its status:

| Status | What it means |
| --- | --- |
| Backlog | an idea, not refined yet; also an iteration that is not planned |
| Ready | it can be started, once what it needs is closed; an iteration that is planned |
| In progress | it has a branch; an iteration with an issue that is started or closed |
| In review | its pull request is open |
| Done | it is closed |

A script calculates this from the issues, at every step that changes something, so there
is no card to move. One that was moved is put back by the next run, with two exceptions.
In *Done*, GitHub's own rule closes the issue, and the script does not open it again.
*In progress* stays when no branch is seen, because the branch may be on another
machine; the script names such an issue. Nothing reads the board, so one that is behind
does no harm.

To get one, now or later: `bash scripts/process/setup-board.sh --create "<project>"` on your
own machine. It says what goes into `.ai-dev-process.conf`, and what is left to set on the
page.

## What the maintainer gets handed, and what they do

The maintainer owns every step that reaches GitHub, and composes none of them.
For each step the assistant hands over the finished artefact and the command:
the issue text, the pull request body, the exact `git`/`gh` invocation with
real numbers and paths. Label and iteration arrive set; no status is kept by
hand, not on a board either.

Drafted bodies live beside the repository, in the project folder
(`pr-<n>-body.md`, `create-*.sh`), and are never committed. Every command
handed over runs in the project folder and names no absolute path. The tooling
they use lives under `scripts/process/`.

So the maintainer's part is: read it, judge it, paste it. A command with a
placeholder still in it, or a step that arrives as an instruction rather than
a command, is a defect — say so.

## One issue, from ready to merged

1. **Issue.** From refinement, or written directly from a template: feature, bug or
   spike. → *Handed over:* the body and a block that creates the issue with its
   label, in its iteration.
2. **Ready.** It is a sub-issue of an open iteration, with a `type:` label and no
   `idea`. → *The maintainer's decision, made by putting it there.* `start-issue`
   takes it from here to step 5. It checks first and stops if the issue is not ready,
   waits for another or was started already. When the next issue is in another
   repository, it goes on there, or hands over the command that clones it.
3. **Plan and branch.** Claude Code plans a feature or bug in plan mode, in the
   form of `docs/feature-specs/TEMPLATE.md`. → *The maintainer's decision:* read
   the plan, change it if needed, approve it. This is the one planned stop; it asks
   in between only when a wrong guess would be expensive. The approved text is the
   first commit on the branch `<type>/<issue>-<slug>`, which stays local until
   step 5.
4. **Work.** The session changes the documents that match the work together with the
   code.
5. **Pull request.** → *Handed over:* `../pr-<n>-body.md`, plus `git push` and
   `gh pr create --body-file …` with the values filled in. Read the body first;
   the block removes it once the pull request exists.
6. **Review.** Tick the checklist for real, and fill in the lines that say
   `_to be filled in by the maintainer_`; both can still be done after the
   merge. Line-level changes as review suggestions; questions about the goal on the issue; "is this even right" in
   a chat session. Something that should be different before the merge goes
   back to the session: it commits the correction to the same branch, with
   the amended criterion in the feature spec, says whether it looks like an
   extension instead, and hands over the push. → *The maintainer's alone.*
7. **Merge.** → *The maintainer's alone.* The assistant never merges.
8. **After.** `clean-up` cleans up the whole project: every merged branch in every
   repository, and the handed-over files that are left. For one branch → *handed over,* with its name filled in:

   ```bash
   cd <repository>
   bash scripts/process/after-merge.sh <branch>
   cd ..
   ```

   Both delete a branch only where it is at the merged pull request's last
   commit, under any merge method, and keep it with the reason otherwise. They
   close an iteration once all its issues are closed, which is after the merge of its
   retro, and say so when only the retro is left. They also name what the pull request left open.
   `gh repo edit --delete-branch-on-merge` saves it the remote half.

**An issue labelled `maintainer`** is a step that changes no file: a setting, editing
issues, trying the result with its users. It is ready like any other, and
`start-issue` prepares it, but there is no branch and no pull request. → *Handed
over:* what can be prepared, a file for what came out, and the block that closes the
issue with it.

## Several repositories

A project may be one repository or several; `.ai-dev-process.conf` names the
home repository and the members, and `.claude/rules/process/repositories.md`
says what lives where. In short:

- vision, roadmap, ADRs and retros are in the home repository; code and data,
  with their own issues, in the members
- all repositories are checked out in the project folder; a member's
  `CLAUDE.md` imports the home repository's
- an iteration is one issue in the home repository, and the issues of all
  repositories are its sub-issues; work that spans several repositories is one issue and one
  pull request per repository, in the same iteration
- nothing from a private repository reaches a public one

## When something goes wrong

**Branch has fallen behind `main`**, or it started before the previous pull
request was merged:

```bash
git fetch origin
git switch <branch> && git rebase origin/main
git push --force-with-lease      # only if the branch was pushed already
```

**Committed on `main` by accident** — do not push. The pre-commit hook should
have stopped it; check `git config core.hooksPath` says `.githooks`. Then:

```bash
git branch <rescue-branch>          # keeps the commits
git reset --hard origin/main        # main back to the remote state
git switch <rescue-branch>
```

**Two pieces of work want the same file.** Put them on one branch and say so
in the pull request, or finish the first and rebase the second.

**An iteration keeps growing.** Check that every addition is a sub-issue of it. When
the goal is met, move the rest on and close it with its retro.

**A script says that GitHub counts more issues than it lists.** The iteration has an
issue this session may not read, mostly in a private repository. In a chat, attach
every repository of the project; in the terminal, check `gh auth status`.

**The board is behind**, after an idea from the phone for instance, or a step done on
GitHub's pages. Bring it up to date in any repository of the project, on your own
machine; it prints what it changed:

```bash
bash scripts/process/sync-board.sh
```

If it says that the board cannot be reached, the token lacks the scope:
`gh auth refresh -s project`. An issue it names with *stays* is *In progress* there
without a branch. When nobody works on it, move the card to *Ready* yourself.

**A decision was made without an ADR.** Stop, write it, then continue.

**CI says a managed file changed.** It was edited here. Restore it, and put
the change where it belongs — upstream, or as a deviation in `CLAUDE.md`:

```bash
bash scripts/process/check-kit.sh
```
