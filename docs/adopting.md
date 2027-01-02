# Adopting ai-dev-process

For the maintainer. A project of one repository, a project of several, an
existing repository, and an upgrade. In a session,
`/ai-dev-process:adopt-process` walks through the same steps and hands over
every command with the values filled in; this page is what it follows.

## The project folder

Every project has a folder of its own, also a project of one repository. Its
repositories are subfolders under their repository names, and what is handed
over beside them (issue and pull request bodies, one-off scripts) lives there
too. Where the project folder lives is up to you; nothing in the process names
it. **Every block on this page starts and ends in the project folder**; where
it works inside a repository, it says so with `cd <repo>` and returns with
`cd ..`.

## Once per machine and account

No checkout of ai-dev-process is needed, and no extra `gh` scope: the installer is taken from the
release itself, fresh each time, into a temporary directory. In the terminal
the setup runs in, pick the newest release and fetch it:

```bash
git ls-remote --tags --refs https://github.com/nicoschmidt/ai-dev-process | sed 's|.*/||' | sort -V | tail -3
AIDP="$(mktemp -d)" && git -c advice.detachedHead=false clone -q --depth 1 \
  --branch v<version> https://github.com/nicoschmidt/ai-dev-process "$AIDP"
```

`$AIDP` lasts as long as that terminal; in a new one, fetch again.

The plugin, once per claude.ai account: *Customize → Plugins → Add → Add
marketplace* → `nicoschmidt/ai-dev-process` → add **ai-dev-process** → turn
on *Sync automatically*. Claude Code picks it up at its next start through the
same account. Without claude.ai, in Claude Code only:

```bash
claude plugin marketplace add nicoschmidt/ai-dev-process
claude plugin install ai-dev-process@ai-dev-process
```

## Roles

Every repository is installed with a role, recorded in `.ai-dev-process.lock`:

| Role | When | What it receives beyond the shared kit |
| --- | --- | --- |
| `single` | the project is this one repository (the default) | ADR and iteration templates, vision, roadmap, ADR-0001, the project `CLAUDE.md` |
| `home` | the project's home among several repositories | the same as `single` |
| `member` | another repository of the project | a `CLAUDE.md` that imports the home one, a standalone `docs/architecture.md` |

Every role receives `.ai-dev-process.conf`, which names the home repository
and the members, the same in every repository of the project. What
lives where is in `.claude/rules/process/repositories.md`.

## The documents

What a project is and how it is built is in documents under `docs/`, which every
session reads and keeps up to date. The rules are in
`.claude/rules/process/documentation.md`. The installer creates these, with
fixed headings; one that exists is kept:

| Document | Role | At the start |
| --- | --- | --- |
| `README.md`, the index | every | has a row for each document below |
| `vision.md` | `single`, `home` | fill in first: what, for whom, what success is, what is out |
| `tech-stack.md` | every | fill in second: what it is built with, what was decided against |
| `roadmap.md` | `single`, `home` | fill in third: the goals of the first two or three iterations, and the MVP |
| `architecture.md` | every | one sentence is enough; it grows with the ADRs |
| `changelog.md` | every | stays empty until the first feature |
| `adr/`, `iterations/` | `single`, `home` | ADR-0001 gets its date |
| `feature-specs/` | every | nothing: the first approved plan goes here |

In a session this is one conversation, a document at a time, in that order,
because each answers a question of the next. A repository without code says so in
one sentence in `tech-stack.md` and `changelog.md`. Other documents, such as
`runtime.md` or `data.md`, are added when there is something to say, each with
its row in the index.

### A project that has documents already

This holds for adopting the process in an existing repository, and for an upgrade
from before 0.5.0. The pull request makes every document findable, and does not
rewrite them:

1. **Every document gets a row** in `docs/README.md`, a folder whose files belong
   together gets one, and `.github/workflows/ci.yml` gets the step that runs
   `scripts/process/check-docs.sh`.
2. **The new documents are filled in**: the tech stack from the manifests and the
   ADRs. The changelog starts now; the past is not reconstructed.
3. **Plans move into the roadmap**, whether they are in `docs/iterations/`, in a
   chapter of another document or in the MVP section of the vision. Links to a
   plan's file are corrected; a chapter keeps its heading and says where the
   plan is now.
4. **Sorting the rest is one issue per repository**, "docs: sort the documents",
   only where there is something to sort. It lists what exists, what it covers and
   what happens to it: stays, is split, moves, or gets the fixed headings. A large
   document whose section numbers are cited may stay whole. The issue is in no
   iteration; you put it into the one where it fits.

## A project of one repository

1. **Set up the repository**, with the release fetched above:

   ```bash
   bash "$AIDP/setup-repository.sh" --create public <owner>/<repo>
   ```

   Without `--create` for a repository that exists on GitHub already;
   `--create private` for a private one. The script does these steps, each
   only where it is not done yet, so a run that failed is simply run again:

   - **the repository**, cloned into the project folder under its name;
     created with a README first, so `main` has a commit
   - **the labels** the issue forms need; existing labels are left as they are
   - **the first iteration**, `000 Setting up`: an issue whose sub-issues are its work,
     with its retro as the last one. When the adoption is merged, the retro is next
     (`/ai-dev-process:close-iteration`), and then `001` is planned
   - **the adoption issue**, "chore: adopt ai-dev-process v<version>", in it
   - **the branch** `chore/<number>-ai-dev-process-<version>`, with the number
     read from GitHub
   - **the install** of the release

   It stops before anything is committed and lists the placeholders left.

2. **Fill in** `.ai-dev-process.conf` (this repository as `home_repo`),
   `CLAUDE.md` and [the documents](#the-documents) — best in a session, which
   asks for each process parameter instead of guessing.

3. **Finish**: check, commit, push and open the pull request that closes the
   adoption issue.

   ```bash
   bash "$AIDP/finish-setup.sh" <repo>
   ```

   It refuses while `CLAUDE.md` or `.ai-dev-process.conf` still holds a `<…>`
   placeholder.

   Whoever wants [a board](#a-board) sets it up before this step, because its number
   is in `.ai-dev-process.conf`.

4. **Repository settings**, once CI has run on the pull request:
   - `gh repo edit <owner>/<repo> --delete-branch-on-merge`
   - *Settings → Rules → Rulesets → New branch ruleset*: name `main`,
     enforcement *Active*, target *Include default branch*; enable *Require a
     pull request before merging*, *Require status checks to pass* with
     `CI passed`, and *Block force pushes*.

   **A private repository may not be able to have a ruleset**: GitHub does not
   offer them there on every plan. Skip the ruleset then; the last step says
   what to record instead.

5. **The claude.ai project.** Paste
   [claude-project-instructions.template.md](claude-project-instructions.template.md)
   into its instructions with the values filled in (the project folder's name
   and its repositories, no absolute path), and add **no** project knowledge
   documents.

6. **Every further clone** runs `git -C <repo> config core.hooksPath .githooks`
   once.

7. **Check the protection of `main`**, the last step:

   ```bash
   cd <repo>
   bash scripts/process/check-protection.sh
   cd ..
   ```

   It asks GitHub which rules apply to `main` and names what is missing, or
   that the ruleset is disabled. Where a ruleset is not possible on the plan,
   it prints a process deviation: copy it to *Process deviations* in
   `CLAUDE.md`, its first sentence unchanged, because the check recognises it
   by that. It goes into the adoption's pull request while that is open, and
   into an issue and pull request of its own afterwards. The check passes when
   `main` is protected or the deviation is recorded.

## A project of several repositories

The same steps, with these differences:

- **Check them out in the project folder**, under their repository names. A
  member's `CLAUDE.md` imports `../<home>/CLAUDE.md`.
- **Per repository**, one run of each script, with its role, the home repository
  first. The iteration `000 Setting up` is there; each repository gets its own
  adoption issue in it, its branch, its pull request and its ruleset. For a
  repository that joins later, when that iteration is over, the script says that you
  choose the iteration.

  ```bash
  bash "$AIDP/setup-repository.sh" --role home   <owner>/<home>
  bash "$AIDP/setup-repository.sh" --role member <owner>/<member>
  ```

- **The check of the protection** runs once, in the home repository, when
  every repository has its settings. It covers all of them, and a deviation
  for any of them is recorded in the home repository's `CLAUDE.md`.
- **`.ai-dev-process.conf` is identical** in every repository: `home_repo`,
  `member_repos`, and the two keys of a board.
- **The home repository** gets the project's `CLAUDE.md`, vision, roadmap, ADRs
  and iterations. Its ADR-0002 records the repository layout: which repository
  holds what, which are public, and what may never move from private to public.
- **A member's `CLAUDE.md`** names the home directory in its import line and
  says what this repository is. Claude Code asks once to allow that import,
  because it lies outside the repository.
- **Merge order**: the home repository's adoption first, then the members.
  Their `CLAUDE.md` refers to it.
- **The claude.ai project** is one for the whole project. Its instructions
  list every repository and say which one is home.

A home repository may be created only for that purpose — a private one, for
instance, when the project's decisions and plans touch material the public
repositories must not show.

## A board

One page on GitHub that shows every issue of all repositories under its status:
*Backlog, Ready, In progress, In review, Done*. A project does not need one. A script
calculates every status and nothing reads them, so there is nothing to keep up
(`docs/process.md`, *An iteration on GitHub*). One per project, and private.

1. **Once per machine**: `gh auth refresh -s project`.
2. **A new board**, in the project folder, when the release is installed:

   ```bash
   cd <home>
   bash scripts/process/setup-board.sh --create "<project>"
   cd ..
   ```

   A board you have already does as well, also one that nobody kept up: no card is lost,
   and every status is corrected.
3. **Its owner and number**, which the script prints, go into `.ai-dev-process.conf` in
   every repository, as `board_owner` and `board_number`. The number of a board you have is in
   its address.
4. **Bring it into shape and fill it**:

   ```bash
   cd <home>
   bash scripts/process/setup-board.sh
   cd ..
   ```

   It adds the statuses that are missing and the views *By iteration* and *Iterations*,
   and puts every open issue on the board.
5. **What only the page can do** is listed at the end, with the address for each:
   - group *By iteration* by *Parent issue*. Then the iterations are headings, and what
     is in none stands under *No Parent issue*
   - the rule *Pull request linked to issue*, if it is on, sets *In review*. GitHub's rules
     write a moment after the script, and it has to correct another value each time
   - a rule *Auto-add to project* for each repository, as many as your plan allows. Then an
     idea noted on the phone arrives by itself; without it, with the next step of the work

   Run the script again to see what is left.

## An existing repository

The installer overwrites every file at a managed path, so the order matters:
take inventory first, install second. In a session:
`/ai-dev-process:adopt-process` in *existing* mode. It diffs the repository's
files against the kit, sorts every difference into generic (→ an upstream
issue), project-specific (→ `CLAUDE.md`) or obsolete, moves references to
files whose path changes, and only then installs. Documents that are really
iteration notes or decisions move to the home repository in an issue of their
own. For the others, see
[A project that has documents already](#a-project-that-has-documents-already).

A repository with code but no process files of its own is the simple case:
the inventory is short, and the pull request mostly adds.

The aim of that pull request is **no change in behaviour**. Anything that does
change meaning is listed in its body.

## An upgrade

Between iterations, and every repository of a project to the same version.
The upgrade is the first issue of the next iteration, so that iteration is
planned first. Fetch the new release as in
[Once per machine](#once-per-machine-and-account), and read
`"$AIDP/CHANGELOG.md"` from the project's version (in `.ai-dev-process.lock`)
to the new one. Then, with an issue in that iteration and its branch in each
repository, in the project folder:

```bash
bash "$AIDP/install.sh" <repository>
```

When a session prepares the upgrade, it commits on a provisional branch
`chore/ai-dev-process-<version>` and hands over one script that creates the
issue in the iteration, renames the branch to carry its number, pushes it and
opens the pull request, in each repository.

**From before 0.5.0**, the upgrade brings the index and the documents with fixed
headings: follow
[A project that has documents already](#a-project-that-has-documents-already) in
each repository. Features and bugs started after the upgrade have a feature spec
in `docs/feature-specs/`; earlier ones get none. The pull request template is the
project's own, so the comments, the line `Feature spec:`, the section *Documents*
and the item about `docs/changelog.md` are copied into it from the release's.

**From before 0.6.0**, the open milestones become iteration issues: see
[From milestones](#from-milestones-to-060-or-later). A board is possible again, and is
set up as in [A board](#a-board), on the upgrade's branch.

**The labels** a release adds are created in each repository, in its folder:
`bash scripts/process/setup-labels.sh`. Labels that exist are left as they are.
0.5.0 adds `maintainer`, for steps that change no file; 0.6.0 adds `iteration` and
`retro`.

**The instructions of the claude.ai project** belong to the release too, and no pull
request reaches them. After the merge, renew them from the release's
[claude-project-instructions.template.md](claude-project-instructions.template.md),
with the values filled in and what the project added itself kept. From before 0.5.0
that is needed: they now begin with attaching the repositories to the chat.

The last step before the merge, once, in the home repository (or the single one), on the
upgrade's branch: `bash scripts/process/check-protection.sh`, as in
[a setup](#a-project-of-one-repository). A deviation it prints goes into the
upgrade's pull request.

The role is read from the lock; a lock from 0.1.0 is read as `single`. The
installer refuses if a managed file was edited in the repository. That edit is
either a generic learning (→ upstream issue) or a project matter
(→ *Process deviations* in `CLAUDE.md`); restore the file, then re-run.

### From milestones, to 0.6.0 or later

Until 0.5.0 an iteration was a milestone of the same title in each repository. Now it is
one issue in the home repository, and the issues of all repositories are its sub-issues.
A script of the release carries the plan over. In a session it is part of the upgrade's
one script; by hand, in the project folder, when the release is installed on the
upgrade's branch of the home repository:

```bash
bash "$AIDP/milestones-to-iterations.sh" --show <home>      # says what it would do
bash "$AIDP/milestones-to-iterations.sh" <home>
```

For each title that is open somewhere it creates the iteration with the milestone's text,
puts the issues in, closed ones too, adds the retro, and closes the milestones with a link.
It can be run again after a failure.

- **The order** is what the lines of a list in the milestone's text begin with: `1. #44,
  after #41` is #44. What is not named follows by number. The bare list goes from the text,
  because the sub-issues are the list now; lines that say more stay as remarks.
- **An iteration that is over**, with its retro written, is given with `--over "<title>"`:
  its milestones are only closed. Otherwise one without an open issue gets a retro that is
  due.
- **A milestone without an issue** becomes an iteration that is still an `idea`.
- **A milestone that only a private repository has** stays open when the home repository
  is public, since its title and goal would be read by everybody. Create the iteration
  with words that may be public, then run the script again.
- **Milestones that are closed already stay as they are.** They are the history, and
  nothing reads them.

**Before the upgrade, run the handover scripts that are still in the project folder.** They
call helpers for milestones that the release no longer has. One that should not run yet is
written again afterwards.

Merge the upgrade soon after: until then the scripts on `main` look for milestones and find
none. Files of the project that still call an iteration a milestone are corrected in the
same pull request (`git grep -n -i milestone`).

### From a board of before 0.3.0

Before 0.3.0 the board held the plan. The version in `.ai-dev-process.lock` says whether
that is the case, not `board_number` in the conf, which names a view since 0.6.0. Such a
project carries its board over in the upgrade, straight to iteration issues; in a session,
`/ai-dev-process:adopt-process` in upgrade mode walks through it.

1. **Read the board's open items** once, in the project folder:

   ```bash
   gh auth refresh -s project            # a board needs it, once
   gh project item-list <board_number> --owner <board_owner> --format json --limit 500 \
     --jq '.items[] | select(.status != "Done") | [.content.repository // "-", (.content.number // "draft" | tostring), .status // "-", .iteration // "-", .title] | @tsv' \
     > board-open-items.tsv
   ```

2. **Each iteration with open items becomes an iteration issue** of the same title, its
   goal as the text. Its open issues go into it; its epic is closed with a link to it.
3. **Items without an iteration go into none**: refined but not ready,
   or still ideas. Draft items become `idea` issues or are dropped.
4. **An MVP epic** becomes the MVP mark in `docs/roadmap.md` and is closed.
5. **In the upgrade's pull request**, in every repository: the board fields row leaves
   the process parameters in `CLAUDE.md`, and so does any deviation about the
   board. In the claude.ai project instructions, `.ai-dev-process.conf` is
   "the repositories", no longer "the board and the repositories".
6. **The old board** can go on as the view: keep both keys and go through
   [A board](#a-board). Otherwise they leave `.ai-dev-process.conf`, and you close the board.

Steps 2 to 4 are part of the upgrade's script, idempotent and rehearsed against a
stand-in before it reaches you.
