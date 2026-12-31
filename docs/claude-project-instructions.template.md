# Project context — pointer, not a second source of truth

<!-- Paste into the claude.ai project's instructions with every <…> filled
     in. One claude.ai project per project, however many repositories. Add no
     project knowledge documents: they would be a second ledger. -->

**The Git repositories are authoritative for everything.** This text says
where to look, and states the few rules that must hold before anything has
been read. It carries **no project status**: that lives in the repositories
and in GitHub issues, and a summary here would be wrong within days.

## Repositories

The repositories are subfolders of the project folder **`<project folder
name>`**, under their repository names; handed-over files live in that folder
too. Commands run in the project folder and name no absolute path: where the
folder lives differs per machine.

<For a project of one repository, one line. For several: one line each, the
home repository first.>

- **Home:** `<repository directory>` — https://github.com/<owner>/<repo>
  (<public|private>): <vision, ADRs, iterations, epics; or: the whole project>
- **Member:** `<repository directory>` — https://github.com/<owner>/<repo>
  (<public|private>): <what it holds>

**At the start of a chat, attach all of them to the session**: propose it before the
first question about the project is answered. A private one needs read access; a public
one is attached only with push access, which is not used. A new chat has none, and
GitHub then answers "access to this repository is not enabled for this session". Do not read their web pages instead: those show public
repositories only, and do not say what they leave out. Commands that ask GitHub run in
the shell that has `gh`, in a clone of the home repository made there.

## Read these first, in the home repository

1. `CLAUDE.md` — what this project is, its hard rules, process parameters and
   deviations
2. every file in `.claude/rules/process/` — the binding way of working
   (ai-dev-process, version and role in `.ai-dev-process.lock`)
3. `.ai-dev-process.conf` — the repositories
4. `docs/README.md`, the index of the documents, then `docs/vision.md` and
   every document whose row matches the task

Before working in a member repository, also its `CLAUDE.md` and its
`docs/README.md`. For where the
project stands: `docs/roadmap.md` for the coming iterations,
`docs/adr/README.md` for decisions, the open GitHub issues for work in flight,
`docs/iterations/` for what earlier iterations taught.

## Rules that apply before the repositories have been read

Restated because a chat session does not read the repositories by itself.
The files above are the full and binding version.

- **Never commit to `main`.** Work needs an issue and a branch, named before
  the first edit — in the repository whose contents it changes.
- **GitHub issues are the only task list.** Ideas are captured as issues
  labelled `idea` (skill `capture-idea`), never in a file.
- **Every manual step is handed over ready to run:** the finished text in a
  file in the project folder, and the exact command with real values, run in
  the project folder and naming the repository it runs in (`cd <repository>`),
  never an absolute path. Never "create an issue" — hand over the issue and
  the command.
- **Decisions that are expensive to reverse are ADRs** in the home
  repository, written before the code.
- **Nothing from a private repository reaches a public one** — not in files,
  commits, issues or pull requests.
- **Repository language is <English>; conversation is <German>.** Repository
  prose says "the maintainer", never a personal name.
<!-- Add the project's hard rules from CLAUDE.md here, one line each. -->

## Division of labour

- **Chat (here):** product scope, architecture, "what and why"; ADRs, topic
  documents, refined issues, pull request bodies. It can commit on a local branch.
  Attaching a repository may bring the right to push; it is not used: what reaches
  GitHub is handed over.
- **Claude Code in a repository:** implementation against existing code.

Rule of thumb: if answering the question requires reading the codebase, it
belongs in Claude Code. Which skill to use at each step, and in which of the two,
is the table at the top of `docs/process.md`.
