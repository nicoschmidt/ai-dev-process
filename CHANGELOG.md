# Changelog

Every change to `kit/`, `templates/` or `plugins/` is listed here with its
reason and, where it came from a project, its origin. Projects read the
entries between their version and the new one before upgrading.

Versions follow `MAJOR.MINOR.PATCH`:

- **MAJOR** — an upgrade needs the project to change something: a new
  required parameter, a rule that reverses an old one, a moved path.
- **MINOR** — a new rule, skill, template or mechanism that works without
  project changes.
- **PATCH** — wording, a fixed script, a clarified reason.

Before 1.0.0 a MINOR may also break; the entry says so.

## Unreleased

## 0.6.0 — 2027-01-02

An iteration is planned in one place for all repositories of a project: it is one issue
in the home repository, and its sub-issues, from every repository, are the work in
order. Planning and closing write it, and it closes by itself after its retro. Whoever
wants to see where every issue stands gets a board, on which a script calculates each
status.

**Breaking:** iterations are no longer milestones, and the helpers that wrote those are
gone. An upgrade from 0.5.0 does the following, in this order; `adopt-process` in upgrade
mode walks through it, and `docs/adopting.md` has it in full (*From milestones*). From an
older version, the steps of the releases in between come as well, in the same upgrade.

1. Before anything else, run the handover scripts that are still in the project folder, or
   have them written again after the upgrade. Then look at what becomes of the open milestones:
   `bash "$AIDP/milestones-to-iterations.sh" --show <home>`.
2. Install the release on the upgrade's branch in every repository, and correct the
   project's own files that call an iteration a milestone.
3. The upgrade's script creates the labels `iteration` and `retro`, turns the milestones
   into iteration issues, and opens the pull requests. Merge them soon after: until then the
   scripts on `main` find no iteration.
4. Whoever wants a board: `scripts/process/setup-board.sh`, and its two keys in
   `.ai-dev-process.conf`.

### Changed

- **An iteration is one issue in the home repository, and its sub-issues are the work**
  (breaking; `iterations.md`, `workflow.md`, `repositories.md`). It has the label
  `iteration`, its sub-issues come from every repository of the project, and their
  order is the order of the work. Until now it was a milestone of the same title in
  each repository. An issue is ready when it is a sub-issue of an open iteration that
  is not an `idea`. The next issue is the first in the order, not the lowest number,
  and `start-issue` goes on in its repository when it is another one. The last is the
  retro, with the label `retro`. `issue-ready.sh` has the new exit codes 4, the next
  issue is in another repository, and 5, it is the retro. It and `project-status.sh`
  answer `unknown` when GitHub counts more sub-issues than it lists. **On upgrade**,
  each open milestone becomes an iteration issue, by the script below, and each repository
  creates the two labels with `scripts/process/setup-labels.sh`. Why: in a project of several
  repositories the plan was in several places, none showed the whole, and a milestone
  has no order a script can read (#42, #81).
- **Planning and closing write the iteration issue** (breaking, together with the entry
  above). In `gh-issues.sh`, `ensure_iteration` creates an iteration in the home
  repository with its retro as the last issue, `set_iteration` puts an issue into one,
  moves it from another, or takes it out with `""`, and `order_issue` moves one issue
  `before` or `after` another, `first` or `last`. `create_issue` takes the title of an
  iteration as its second argument. `ensure_milestone`, `set_milestone` and
  `milestone_check` are gone; a handover script that was written before the upgrade and
  not run yet has to be written again. `plan-iteration`, `plan-issue`, `refine-backlog`
  and `handover` use them. Why: what a helper cannot do, the maintainer clicks by hand
  (#82).
- **An iteration closes by itself after its retro** (`iterations.md`, `close-iteration`,
  `clean-up`). The retro is an issue from the start, worked on with a branch and a pull
  request. Before its merge, what is still open moves on. `clean-up.sh` and
  `after-merge.sh` close an iteration when all its issues are closed, and leave it open
  with the reason when it has no retro or when its list is not complete. Why: a retro
  that is an issue cannot be forgotten, and after it there is nothing left to decide
  (#82).
- **`iteration-evidence.sh "<title>"` reads the iteration's sub-issues**, each
  repository's in the order of the work. It fails when GitHub counts more than it lists,
  and a call that fails now ends it with exit code 2 (#82).
- **A new project starts with an iteration issue** (`setup-repository.sh`,
  `finish-setup.sh`, the templates). `000 Setting up` is created in the home repository with
  its retro, and the adoption issue of each repository goes into it. So the home repository
  is set up first; a member finds it in the project folder. Why: the first iteration was the
  last one that still was a milestone (#84).
- **A project from before 0.3.0 goes straight to iteration issues** (`adopt-process`,
  `docs/adopting.md`). It is known by the version in its lock and no longer by
  `board_number`, which names a view now. Its old board can go on as that view (#84).

### Added

- **`milestones-to-iterations.sh`**, at the top of the release, carries the open milestones of
  a project over: the iteration issue with the milestone's text, the issues of all
  repositories in the order of its list, the retro, and a link in the closed milestones.
  `--show` says what it would do. What only a private repository has is not copied into a
  public one. Closed milestones stay as they are. Why: a project under way must not lose its
  plan, and closed iterations are history that nothing reads (#84).
- **`scripts/process/setup-board.sh`** creates a private board or takes one that is there,
  adds the statuses that are missing and two views, puts every issue on it, and lists the few
  settings that only GitHub's page has. Why: a guide with every setting is followed once and
  then not again (#84).
- **A board can show where every issue stands**, and a script keeps it right:
  `scripts/process/sync-board.sh` (`workflow.md`, `handover.md`, `environments.md`).
  It calculates *Backlog, Ready, In progress, In review* and *Done* from the labels,
  branches and pull requests of every repository, adds issues that are missing, and
  corrects what is wrong. It runs at the end of each handed-over script, of the block
  that opens a pull request and of the cleanup, and `start-issue` runs it after creating
  the branch. Nothing reads the board. The project names it with the new, optional keys
  `board_owner` and `board_number` in `.ai-dev-process.conf`; without them nothing
  changes. The token needs the scope `project` (`gh auth refresh -s project`). Why: with
  several repositories no page showed all issues with their status. Boards were given up
  in 0.3.0 because a person had to set the status and a session had to read it; now
  neither is the case (#42, #83).
- **`scripts/process/stand-in-gh.sh`**, a stand-in for `gh` that keeps issues, iterations
  and their order in a file, so that a handover script can be run before it is handed
  over (`handover.md`). Why: each session wrote its own, and one that only records calls
  does not show what a script leaves behind (#82).

## 0.5.0 — 2026-12-31

Every step from an idea to the end of an iteration has one command:
`plan-issue`, `start-issue`, `clean-up`, `project-status`, and `docs/process.md`
shows them on one page. What a project knows about itself is in documents with an
index, which are read before work and updated with it. A chat reads the issues of
every repository of the project, private ones too, once they are attached.

**Breaking:** the MVP and the plans of coming iterations move to
`docs/roadmap.md`, and a project fills in documents it did not have. An upgrade
from 0.4.0 does the following; `adopt-process` in upgrade mode walks through it, and
`docs/adopting.md` describes it (*An upgrade*):

1. every document gets a row in `docs/README.md`, and `ci.yml` the step that runs
   `check-docs.sh`
2. `docs/tech-stack.md` is filled in; `docs/changelog.md` starts now
3. the MVP and the plans kept in `docs/iterations/` or elsewhere move to
   `docs/roadmap.md`
4. the pull request template, which is the project's own, gets the comments, the line
   `Feature spec:`, the section *Documents* and the item about the changelog
5. each repository creates the label `maintainer`, with `setup-labels.sh`
6. `check-protection.sh` says whether `main` is protected in every repository
7. after the merge, the instructions of the claude.ai project are renewed

Open issues need no change. One refined before the upgrade has no `Docs:` line and
gets it when it is started.

### Added

- **`scripts/process/check-protection.sh`** asks GitHub for the rules that
  apply to `main` in every repository of the project and prints one line each:
  protected; not protected, with what is missing or that the ruleset is
  disabled; or not possible on this plan, with the text of the process
  deviation to record in the home repository's `CLAUDE.md`. It passes when
  every repository is protected or has its deviation recorded. It is the last
  step of a setup and of an upgrade, in `docs/adopting.md`, `adopt-process`
  and the closing line of `finish-setup.sh`. An upgrading project may learn
  that a repository is unprotected; nothing breaks. Why: GitHub does not offer
  rulesets for private repositories on every plan, and a ruleset that was
  left out or switched off went unnoticed, so sessions assumed a protection
  that was not there. *From compliance-traceability* (#43).

- **`scripts/process/iteration-evidence.sh "<milestone>"`** gathers the
  evidence for a retro in every repository of the project, as one Markdown
  text: the milestone's issues and which were added after the start (put into
  it more than an hour after it was created), the `process` issues, and the
  merged pull requests with their commits, reviews and comments. It uses
  `gh api` only, with paging, and prints nothing when a call fails.
  *From compliance-traceability* (#44).

- **`link_issues <owner/repo#n> <owner/repo#n> …`** in `gh-issues.sh` writes
  into each of these issues a section that lists the others, by number only.
  Run again, it replaces its section and leaves the rest of the body alone.
  `repositories.md` and `plan-iteration` name it for work that spans
  repositories. Why: the rule that such issues name each other had no
  mechanism, and was met only when a session noticed. *From
  compliance-traceability* (#45).

- **The documents of a project have an index, read before work and updated
  with it.** The new rule `documentation.md` says that what holds now is a set
  of topic documents under `docs/`, with one row each in `docs/README.md`:
  what it answers, and the paths it is about. A session reads the documents
  that match its work before it plans, raises one that disagrees with the
  code, and changes them in the same pull request. `docs/README.md` is a new
  template for every role. `scripts/process/check-docs.sh` fails in CI when a
  document has no row or a row no document; with `--changed` it lists the
  documents a branch left behind. **On upgrade**, a project adds a row for each
  document it has and the check to its `ci.yml` (`adopt-process`). Why: one
  large specification is read whole or guessed at, and a folder without an
  index leaves a session to know which document matters. *From
  compliance-traceability and dnd-ai-dungeon-master* (#46).

- **`/ai-dev-process:clean-up`** and `scripts/process/clean-up.sh` clean up the
  whole project after merges: in every repository of the project folder,
  `main` is brought up to date and every merged branch is deleted, locally and
  on the remote, on the same condition as in `after-merge.sh`. What stays is
  named with the reason, and a repository with uncommitted changes is left
  alone. Handed-over files whose issue is closed are removed; the others are
  listed, and removed only after a yes (`--content`). Why: it took one call per
  branch, by name, in every repository. (#50)

- **`handover_done <file> …`** in `gh-issues.sh` is the last line of a handover
  script: it removes the bodies it read and the script itself. (#50)

- **`after-merge.sh` and `clean-up` say when the milestone of a merged issue
  has no open issue left**: that the retro is due, when that holds in every
  repository of the project, or which repositories still have open issues in
  it. They close nothing. Why: an empty milestone stayed open for nine days,
  through five merges. *From dnd-ai-dungeon-master* (#52).

- **`after-merge.sh` and `clean-up` name what a merged pull request left
  open**, with its link: unticked boxes, and lines that still say
  `_to be filled in by the maintainer_`. Why: three pull requests were merged
  with the place for the maintainer's result empty. *From
  dnd-ai-dungeon-master* (#53).

- **`docs/tech-stack.md` and `docs/changelog.md`**, templates for every role,
  with fixed headings. The tech stack names what a repository is built with and
  what was rejected and why; nothing outside it is introduced without the
  maintainer's agreement (`documentation.md`), and an accepted ADR about
  technology updates it in the same commit (`decisions.md`). The changelog has
  one line per feature and bug, written in its pull request, which is a new item
  of the definition of done (`quality.md`); `check-docs.sh` checks its format.
  **On upgrade**, fill in the tech stack; the changelog starts with the upgrade;
  add the item to the project's pull request template. Why: a session could not
  look up what it may use, and what was built when was only in closed issues.
  (#54)

- **`docs/roadmap.md`** in the home repository holds the goals and the order of
  the coming iterations, without issue numbers or status (`iterations.md`).
  `plan-iteration` makes the next milestone from its first section that has
  none, title and goal word for word, and hands over a change of the roadmap
  when planning changed it; when an iteration closes, its section becomes a line
  under *Done*. Why: what comes after the next iteration had no place, and in a
  project of several repositories nothing showed the order of the whole. *From
  compliance-traceability and dnd-ai-dungeon-master* (#55).

- **The approved plan of a feature or bug is its feature spec**, kept in
  `docs/feature-specs/<iteration>-<issue>-<yyyy-mm-dd>-<short-name>.md`. The new
  rule `feature-specs.md` says that the plan has the sections of
  `docs/feature-specs/TEMPLATE.md`, is copied word for word after the approval
  as the first commit on the branch, and is a record from then on: what turns
  out differently is a dated line under *Changes after approval*.
  `check-docs.sh` checks the name and the sections, and the pull request template
  links the file. **On upgrade**, copy the line `Feature spec:` into the
  project's pull request template; nothing is written for earlier features. Why:
  what was decided between the issue and the pull request stayed on one machine,
  and what a plan contained differed from session to session. (#56)

- **`/ai-dev-process:start-issue [<n>]`** takes an issue from ready to handed
  over with one planned stop, the approval of the plan: check, read, plan in plan mode,
  commit the approved plan, build, validate, hand over. Without a number it
  takes the next issue. Why: the same sequence was typed out every time, and a
  forgotten step was noticed at the end or not at all. (#47)

- **`scripts/process/issue-ready.sh [<n>]`** checks whether work on an issue may
  start: what the definition of ready asks for and a script can read, every need
  closed or accepted, no branch, no open pull request, nothing uncommitted. It
  prints one line per check, stops at the first that fails, and uses `gh api`
  only. Without a number it finds the next issue and names the ones it passes
  over. **On upgrade**, an issue refined before 0.5.0 has no `Docs:` line and
  does not pass; the skill proposes the line. *From schulplaner* (#14, #47).

- **`/ai-dev-process:project-status`** says where the project stands, what is
  left, and suggests one next step with its command. It is the way to start a
  session or to come back after a break. `scripts/process/project-status.sh`
  gathers the facts from every repository over `gh api`: the current iteration
  with what holds up each open issue, later milestones and the roadmap, pull
  requests and branches, the inbox, and signals such as a retro that is due.
  Both only read. Why: a session answered from whatever it happened to read, and
  nothing showed an iteration across repositories. (#48)

- **`/ai-dev-process:plan-issue [<n>]`** works out one idea into a ready issue: it
  reads the idea with the documents it touches, says whether it is worth doing,
  asks what is open in one round, shows the finished text, and hands over one
  script that updates the issue with its label and milestone. Without a number it
  lists the open ideas; a text instead of a number becomes a new issue. An issue
  that `start-issue` stops at gets what is missing. Why: refining was a step in a
  session about the whole inbox, so a single idea was put off. (#57)

- **`docs/process.md` starts with the process on one page**: a flow chart with the
  maintainer's four decisions marked, and a table with one row per step that says
  what to type, where, in chat or in Claude Code, and what comes out. The sections
  below are shorter. `environments.md` and the claude.ai project instructions point
  to the table. **On upgrade**, copy that sentence, the last one of the template,
  into the project's instructions. Why: which skill helps at which step, and where,
  was spread over the rules, the skills and the maintainer's memory. (#59)

- **A feature says where its visual reference is**, `Visual: <where>` or
  `Visual: none`: a field in the feature form, filled in with `none`, and an item of
  the definition of ready (`workflow.md`). `issue-ready.sh` shows the line and never
  stops because of it. `plan-issue` asks for the reference; `start-issue` reads it, or
  says in the plan what the change will look like. **On upgrade**, open issues need no
  change: a missing line reads as `none`. Why: a screen was built twice, because the
  issue did not say that its approved mockup existed. *From dnd-ai-dungeon-master*
  (#8).

- **Every step is an issue, also one that changes no file** (`workflow.md`,
  `iterations.md`). Editing issues, a setting on GitHub or trying the result with its
  users gets an issue with the new label `maintainer` beside its `type:` label. It is
  ready like any other, but has no branch, no feature spec and no pull request; the
  maintainer closes it with a comment that says what came out. `issue-ready.sh` ends
  with the new exit code 3 for it, `project-status.sh` marks it, `start-issue`
  prepares it and hands over the block that closes it, and `plan-issue`,
  `plan-iteration` and `close-iteration` write such steps as issues. **On upgrade**,
  each repository creates the label with `scripts/process/setup-labels.sh`. Why: a
  follow-up in a retro that "needed no issue" was never done, and nobody noticed for
  an iteration. *From dnd-ai-dungeon-master* (#51).

- **A pull request says what happened to the documents**: a new section
  *Documents* in the template names each one that changed, and each one
  `check-docs.sh --changed` lists that still holds, with the reason. `handover`
  runs the check, has what is behind updated first, and links the feature spec.
  **On upgrade**, copy the section into the project's pull request template; until
  then the skill adds it to the body. Why: a document that was forgotten and one
  that still holds looked the same. (#49)

### Changed

- **A chat attaches the project's repositories first** (`environments.md`), and then
  reads issues with `gh api`, private repositories included. `plan-issue`,
  `refine-backlog`, `plan-iteration`, `close-iteration` and `project-status` say so in
  the same words. `issue-ready.sh`, `project-status.sh` and `iteration-evidence.sh`
  name a repository that is not attached, and what to do. A public repository is
  attached only with push access, a private one with read access. The rules therefore no
  longer call the missing credential the gate in chat; as in Claude Code, pushing is
  handed over. **On upgrade**, renew the instructions of the claude.ai project from
  `docs/claude-project-instructions.template.md`, for which `adopt-process` hands over
  the text, and check that `main` is protected. Why: a new chat has `gh` but no
  repository, and GitHub's refusal does not say what to do (#42, #80).

- **An iteration ends with a retro and a look at the roadmap** (`iterations.md`).
  `close-iteration` has a new step after the learnings, *re-planning*: whether
  each coming goal, the order and the MVP mark are still right, as a table the
  maintainer decides. Only then does each open issue go to the milestone whose goal
  it serves, to none, or is closed. The retro template has a section *Re-planning*,
  and `iteration-evidence.sh` also lists the ideas captured since the start.
  `plan-iteration` no longer asks the same question again. An iteration that has a
  milestone keeps its number; a new one in between gets a letter. Why: the plan
  ahead was never looked at again, and the next milestone was where leftovers
  went. *From dnd-ai-dungeon-master* (#58).

- **`refine-backlog` goes through all ideas and follows `plan-issue` for each it
  refines**, so the steps are written down once. `start-issue`, `project-status`,
  `workflow.md` and `docs/process.md` name `plan-issue` where one issue is meant.
  (#57)

- **`write-adr` names the documents a decision affects.** Accepting it updates, in
  one commit, `architecture.md`, `tech-stack.md` for a choice of technology, with
  the options not taken, and every other document that says something else. What
  becomes true only with the code goes into the `Docs:` line of its issue. Why:
  only the architecture was named, and the others kept saying the old thing.
  (#49)

- **`adopt-process` fills in the documents in one conversation**, vision, tech
  stack, roadmap, and treats a project that has documents the same way when it
  adopts or upgrades: a row for each in the index, plans into the roadmap, and one
  issue per repository for sorting the rest, in no milestone. The example script
  of the upgrade creates that issue where a body was drafted. `docs/adopting.md`
  describes both. Why: the steps were spread over four places, and a chapter or a
  link that a moved plan leaves behind was not mentioned. *Tried on copies of
  compliance-traceability and dnd-ai-dungeon-master* (#49).

- **The next issue is one that nobody has started** (`workflow.md`): an issue
  with a branch or an open pull request is passed over. Why: otherwise the one
  just handed over is the next again until it is merged. (#47)

- **`plan-iteration` no longer answers "what's next"**; `project-status` does,
  and leads to it when an iteration has to be planned. (#48)

- **An assistant asks only when a wrong guess is expensive** (`quality.md`, ask
  or decide). It replaces "when uncertain, ask rather than guess": what the
  issue, the documents or the code answer is not asked, and what makes little
  difference is decided and written into the plan, where the approval corrects
  it. Why: every uncertainty as a question interrupts the maintainer for things
  a sentence in the plan settles. (#47)

- **A refinement in review is noted in the feature spec**, under *Changes after
  approval*, in the commit that makes it, instead of in a comment on the issue
  (`workflow.md`, `handover`). An issue without a feature spec still gets the
  comment. Why: one step and one file less to hand over. (#56)

- **The MVP moves from `docs/vision.md` to `docs/roadmap.md`** (breaking), as a
  mark between two iterations. **On upgrade**, `adopt-process` moves it there,
  together with plans kept in `docs/iterations/`, which holds retros only from
  now on, or in a chapter of another document. Why: the MVP is a point on the
  way, not part of the purpose. *From compliance-traceability and
  dnd-ai-dungeon-master* (#55).

- **The template of `docs/vision.md` has new headings**: What We Do, Who We
  Serve, Target Audience, What Success Looks Like, Non-Goals, Constraints.
  An existing vision is kept; giving it these headings is an issue in that
  project. Why: the sections differed from project to project, and who it is
  for was missing. (#54)

- **An item of the definition of done that does not apply is written
  `- n/a: <item>`, without a box** (`workflow.md`, `handover`, the pull request
  template), so an empty box means something is open. A criterion only the
  maintainer can check gets a line with the placeholder above. **On upgrade**,
  the pull request template is the project's own: copy the two comments into
  it. *From dnd-ai-dungeon-master* (#53).

- **Every handover removes its files when it succeeded** (`handover.md`), and
  every example in the skills does. Why: what had run and what had not looked
  the same in the project folder. (#50)

- **`after-merge.sh` asks GitHub over REST** instead of `gh pr list`, so it
  runs in a cloud session too. For a branch that is not merged it says whether
  its pull request is open or was closed, and how many commits are not pushed;
  a branch checked out in another worktree is kept. (#50)

- **A ready issue names the documents it changes**, `Docs: …` or `Docs: none`
  (`workflow.md`); the feature and bug forms ask for it. Issues refined before
  the upgrade get the line when they are started. (#46)

### Fixed

- **The upgrade script in `adopt-process` works in two passes**: the issue in
  every repository, linked to each other, then the branches and pull requests.
  Why: going repository by repository, no issue could name one that did not
  exist yet. *From compliance-traceability* (#45).

- **`close-iteration` gathers its evidence with `iteration-evidence.sh`**
  instead of `gh issue list` and `gh pr list`, and `environments.md` says that in a cloud
  session REST means `gh api`. Why: the command for the pull requests asked
  GraphQL for more nodes than it allows and failed in every repository, and a
  cloud session is refused GraphQL altogether. *From compliance-traceability*
  (#44).

- **`plan-iteration` and `refine-backlog` read issues with `gh api`** instead of
  `gh issue list`, and `tests/test-plugin.sh` fails when a skill tells a session to
  read with a command that uses GraphQL. Why: both are meant for a chat first, which
  is refused GraphQL, so they failed where they are used most (#62).

## 0.4.0 — 2026-11-14

Setting up a repository, upgrading a project and cleaning up after a merge
are each handed over as tested scripts. No project has to change anything to
upgrade from 0.3.0; its next upgrade is simply the first issue of its next
milestone.

### Added

- **`setup-repository.sh` and `finish-setup.sh`**, beside `install.sh`, run
  from the fresh clone of the release in the project folder. The first sets
  up one repository: clone (or `--create public|private`), labels, the
  milestone `000 Setting up`, the adoption issue in it, the branch with the
  number read from GitHub, and the install with its role; it stops before any
  commit. The second refuses while `CLAUDE.md` or `.ai-dev-process.conf`
  holds a placeholder, then checks, commits, pushes and opens the pull
  request. Both reuse what exists, so a failed run is run again.
  `adopt-process` hands over these two commands instead of composing the
  steps, and `docs/adopting.md` explains what they do. Why: the steps depend
  on numbers only GitHub knows, and composing them by hand was the
  error-prone part of every setup; as two scripts they ran on the first
  attempt. *From schulplaner* (#11).

- **`scripts/process/after-merge.sh <branch>`** cleans up after a merge:
  switches to `main` and fast-forwards it to `origin/main`, deletes the
  branch locally and on the remote only where it is at the merged pull
  request's last commit (keeping it with the reason otherwise), and removes
  `../pr-<issue>-body.md`. The handover skill and `process.md` hand it over
  after every merge; `test-after-merge.sh` runs it against real repositories
  and a stand-in `gh`. Why: after a rebase or squash merge `git branch -d`
  refuses a merged branch, and `git branch -D` throws away whatever was not
  pushed. *From dnd-ai-dungeon-master* (#10).

### Changed

- **A branch that started before the previous merge is rebased onto `main`
  after it** (`workflow.md`), pushed with `--force-with-lease` if it was
  pushed already. Why: that holds for every merge method, so no merge-method
  parameter is needed. (#10)

- **An upgrade is the first issue of the next iteration's milestone**
  (`iterations.md`), with no iteration or retro of its own. `adopt-process`
  (upgrade mode) commits on a provisional branch and hands over one script
  that creates the issue in the milestone, renames the branch to carry its
  number, pushes it and opens the pull request, per repository;
  `docs/adopting.md` says the same, and `plan-iteration` plans the upgrade
  first when a newer release exists. `refine-backlog`: putting several
  issues into a milestone at once is the readiness decision for each, checked
  one by one. Why: an upgrade prepared in a session had no issue number for
  its branch and no milestone that fit, and one project gave it an iteration
  of its own. *From dnd-ai-dungeon-master* (#34, #36).

## 0.3.0 — 2026-11-14

Iterations are milestones, readiness is read from the issue, and nothing a
session needs is kept on a project board. Every project has a folder, and
handovers name no absolute path. Corrections found in review go into the
same pull request.

**Breaking:** iterations are milestones, and nothing is kept on a project
board. A project whose `.ai-dev-process.conf` names `board_number` carries
the board over before it installs (`docs/adopting.md`, *From a board*;
`adopt-process` in upgrade mode walks through it):

1. read the board's open items once, on the maintainer's machine
2. each iteration with open items becomes a milestone of the same title in
   every repository with items in it, its goal in the description; its open
   issues go into it, and its epic is closed with a link
3. items without an iteration get no milestone; draft items become `idea`
   issues or are dropped; an MVP epic becomes the MVP section of
   `docs/vision.md`
4. in the upgrade's pull request, every repository: `board_owner` and
   `board_number` leave `.ai-dev-process.conf`, the board fields row and any
   board deviation leave `CLAUDE.md`; the claude.ai instructions name the
   conf as "the repositories"
5. the board may stay as a view, or be closed

A project without a board has nothing to carry over. Handover scripts that
sourced `gh-board.sh` are one-offs; new ones use `gh-issues.sh`.

### Changed

- **Iterations are milestones, and readiness is read from the issue.**
  `iterations.md`: an iteration is a milestone titled `NNN <short goal>`, its
  goal in the description, the same title in every repository with issues in
  it; iterations are cut small; scope may be added at any time, as an issue
  in a milestone before it is built; when the goal is met the iteration ends
  and what is open moves on, which replaces the cut order; the iteration file
  is the retro; an MVP is a named state in `docs/vision.md`. `workflow.md`:
  definition of ready item 5 is "in a milestone", `Needs:` names issues and
  ADRs, the next issue is the lowest-numbered ready one in the current
  milestone, there is no `Ready` click, ideas are never board drafts.
  `discipline.md`: stop before implementing an issue that is not ready; raise
  work no issue shows, and a milestone that is empty or whose goal is met.
  `handover.md`: label and milestone arrive set, nothing on a board.
  `environments.md`: what each kind of session can read. `repositories.md`:
  a milestone title instead of one board, no epics. The templates
  (`.ai-dev-process.conf` without `board_owner` and `board_number`, the
  `CLAUDE.md` parameters without board fields, the iterations README,
  `TEMPLATE.md` and `000-setting-up.md`, an MVP section in the vision) and
  `process.md` follow. Size is no longer recorded. Why: a board is readable
  only over GraphQL with the `project` scope, which chat and cloud sessions
  lack, so its `Ready` gate could not hold where it mattered; its states
  repeated what issues and pull requests show; and scope added to running
  iterations went unseen. *From spike #16; dnd-ai-dungeon-master (#4, #7,
  #9) and schulplaner (#9, #14).*

- **`scripts/process/gh-issues.sh` replaces `gh-board.sh`**: `create_issue
  <label> <milestone> <title>` (body on stdin; an empty milestone for none)
  checks the milestone before anything is created, reuses an issue with the
  same title and puts it into the milestone, and stops with the failing step
  named, as since #5 and #13; `set_milestone <issue> <milestone>` makes a
  refined issue ready; `ensure_milestone <title> <description> [repo …]`
  creates an iteration's milestone in every repository of the project,
  reusing an open one and refusing a closed one. A milestone that does not
  exist is reported with the open ones the repository has. Nothing needs
  the `project` scope. `test-gh-issues.sh` replaces `test-gh-board.sh`.
  Why: the board is gone (#16), and what handovers still need is an issue
  with its label and milestone, and a milestone in each repository. *From
  spike #16* (#23).

- **The skills plan, refine and close iterations with milestones.**
  `plan-iteration`: the plan is a milestone in every repository with issues
  in it, its goal in the description, handed over as one script with
  `ensure_milestone`, `create_issue` and `set_milestone`; no plan file, no
  epic, no board option, no cut order. `refine-backlog`: refining chooses a
  milestone, or none yet; `set_milestone` replaces `set_issue_fields`.
  `close-iteration`: the evidence is the milestone's issues, the process
  issues, and the merged pull requests with their reviews, commits and
  authors, plus what was added while it ran; open issues move on, the
  milestone is closed in every repository, and the retro's issue is created
  by the handover, which then renames the branch. `handover`: examples with
  `gh-issues.sh`, no `project` scope. `adopt-process` and `docs/adopting.md`:
  the first milestone, `000 Setting up`, instead of a board. `capture-idea`:
  no size. Why: skills follow the rules of #22 and the helpers of #23.
  *From spike #16* (#24).

- **The upgrade from a board** in `adopt-process` (upgrade mode) and
  `docs/adopting.md`, *From a board*: read the open items once, propose the
  mapping, hand over one idempotent script, and clean the conf and
  `CLAUDE.md` in the upgrade's pull request. Why: without a written path,
  each project would migrate by hand and differently, and a planned
  iteration would lose its scope on the way. *From spike #16* (#25).

- **Corrections in review go into the same pull request** (`workflow.md`):
  a refinement of the issue is a commit of its own on the same branch, its
  reasoning starting "At the maintainer's request in review:", with the
  amended criterion commented on the issue; an extension is its own issue;
  the maintainer decides which. The retro reads the merged pull requests'
  commits and authors as well as their review comments (`iterations.md`).
  The handover skill hands such a correction over; `process.md` says what to
  do in review. Why: in a project of one maintainer the reviews carry no
  comments, so their corrections left no trace, while commits that said they
  were asked for in review let the retro find every one. *From
  dnd-ai-dungeon-master and schulplaner* (#6).

- **Every project has a folder, and handovers name no absolute path.**
  `repositories.md`: a project's repositories are subfolders of its project
  folder, which also holds what is handed over beside them; where the folder
  lives is named nowhere. `handover.md`: a block starts with
  `cd <repository>` from the project folder and ends with `cd ..`, a script
  finds the folder from its own location. `adopt-process` settles the
  project folder first and, like `docs/adopting.md`, takes the installer from a fresh clone of the
  release tag, so no path to a process checkout is needed. The claude.ai
  instructions template names the project folder and its repositories, not
  paths. Why: a checkout that moved after setup left stale absolute paths in
  the instructions and the handover files, and the documented
  `~/coding/<repository>` matched none of the maintainer's projects.
  *From schulplaner* (#12).

### Removed

- **`gh-board.sh`, `test-gh-board.sh`, `show-board.sh` and
  `set-issue-fields.sh`.** The installer removes them on upgrade where they
  are unchanged. A project's own handover scripts that source `gh-board.sh`
  are one-offs and are written anew against `gh-issues.sh`. (#23)

## 0.2.1 — 2026-11-14

The board helpers stop when `gh` fails, and a handover script can be run
again without duplicating issues. No project has to change anything to
upgrade from 0.2.0, except that a project's own stand-in for `gh` in a
handover script has to answer `gh issue list` (with `[]`).

### Fixed

- **`create_issue` reuses an issue with exactly the same title**, open or
  closed, instead of creating it again; it says so, and still sets the
  issue's board fields. A handover script that failed halfway can be run
  again as it is. The lookup lists the issues rather than searching them,
  because the search index lags behind a create by seconds. A stand-in `gh`
  in a project's own handover script now has to answer `gh issue list`
  (with `[]`). Why: run twice, a handover script created every issue twice.
  *From dnd-ai-dungeon-master* (#5).

- **`gh-board.sh` stops when `gh` fails**, also when a handover calls it as
  `create_issue … || exit 1`. Each helper checks every `gh` call itself, and
  an issue url or a board item that names nothing counts as a failure; the
  message names the step that failed. `test-gh-board.sh` gains a stand-in that
  fails on demand at each step and asserts that the caller stops. Why: under
  `||`, `&&`, `if` and `!` bash suspends `set -e` inside the function, so a
  failed `gh issue create` was followed by a board item with an empty issue
  number, fields set on it, and a reported success. *From schulplaner* (#13).

## 0.2.0 — 2026-10-25

Projects of several repositories, and the board named instead of guessed.
No project has to change anything to upgrade from 0.1.0: a 0.1.0 lock is read
as role `single`, the new `.ai-dev-process.conf` is created from its template,
and the board helpers behave as before until it is filled in.

### Added

- **Roles** `single`, `home` and `member`, chosen with
  `install.sh --role` and recorded in `.ai-dev-process.lock`; an upgrade keeps
  the role. Why: a project of a public and a private repository needs one
  place for its vision, ADRs and iterations, and the other repositories must
  not grow their own. *From compliance-traceability.*
- **`.claude/rules/process/repositories.md`**: what lives in the home
  repository and what in a member, one board for all, one issue and pull
  request per repository under an epic in the home repository, repositories
  checked out side by side, and nothing from a private repository reaching a
  public one. Why: those are the decisions every project of several
  repositories would otherwise make again, and the private-to-public channels
  are where leaks happen.
- **`.ai-dev-process.conf`**, project-owned and the same in every repository
  of a project: `board_owner`, `board_number`, `home_repo`, `member_repos`.
  `gh-board.sh` reads the board from it; `PROJECT_OWNER` and `PROJECT_NUMBER`
  still override it for one run. Why: with a second board, the helpers could
  no longer find the board on their own, and an environment variable to set
  before every run would be forgotten.
- **Member templates**: a `CLAUDE.md` that imports the home repository's
  from the checkout beside it, and a `docs/architecture.md` that stands on its
  own. Why: a copy of the project's parameters in every repository drifts, and
  a reader of a public member may never see the home repository.
- **`setup-labels.sh --update`** for deliberately updating existing labels.

### Changed

- **`setup-labels.sh` leaves existing labels alone** by default. Why: with
  `--force` it recoloured a project's own labels. *From
  dnd-ai-dungeon-master, adopting 0.1.0.*
- **The kit and the templates are split by role**: `kit/common/` and
  `kit/home/`; `templates/all/`, `templates/home/` and `templates/member/`.
  The paths installed in a project are unchanged. In a clone of this
  repository the hook path is now `kit/common/.githooks`.
- **Rules** `workflow`, `decisions`, `iterations`, `handover`, `discipline`
  and `environments` name the home repository where it matters; a handover
  block names the repository it runs in.
- **Skills** `capture-idea`, `refine-backlog`, `handover`, `write-adr`,
  `plan-iteration`, `close-iteration` and `adopt-process` work across the
  repositories in `.ai-dev-process.conf`. `refine-backlog` gains a *move*
  outcome, which never transfers from a private repository to a public one.
- **`docs/adopting.md`** covers roles, projects of several repositories, and
  existing repositories with code but no process; the claude.ai instructions
  template lists every repository.

## 0.1.0 — 2026-10-18

Extracted from dnd-ai-dungeon-master, where the process was developed over
its setup and first iteration. Where a rule there was already generic, its
wording is kept; where it named the project, it now names a parameter.

### Added

- **Rules** in `kit/.claude/rules/process/`: workflow, handover, decisions,
  iterations, discipline, quality, environments. Split by topic so that a
  project's `CLAUDE.md` holds only what is particular to the project.
- **Process parameters and deviations** in the `CLAUDE.md` template: the
  iteration done criterion, the iteration box, languages, branch types, board
  fields, and definition-of-done additions. Why: in the original these were
  written into the rules ("playable", "spare time"), which made the rules
  untrue for any other project.
- **Idea capture** *(new, not in the original)*: the `idea` label and issue
  form, `capture-idea.sh`, the `capture-idea` skill, and a definition of ready
  that an idea has to pass before work starts. Why: observations made between
  sessions were forgotten before the retro. An issue is where every other work
  item already lives, it can be created from a phone in seconds, and it keeps
  the rule that GitHub issues are the only task list.
- **Dictated ideas may be created directly** by an assistant with
  credentials *(new)*. Why: capture has to cost seconds, and an idea commits
  nobody to anything; every other GitHub step stays with the maintainer.
- **Retro from evidence** *(new)*: the retro reads the `process` issues, the
  merged pull requests' reviews and what was cut, and marks each learning
  `[project]` or `[generic]`. Why: a retro from memory finds what was
  annoying last week, not what was costly.
- **Managed files and `.ai-dev-process.lock`**, `install.sh` and
  `check-kit.sh` *(new)*. Why: a rule edited locally in one project silently
  forks the process; the lock makes that visible in CI, and upgrades refuse to
  overwrite such an edit.
- **Pre-commit hook** refusing commits on `main` *(new)*. Why: in the original,
  three commits reached `main` under a rule alone; a git hook holds for every
  session that commits, including chat sessions that do not load Claude Code
  hooks.
- **Plugin** with the skills `capture-idea`, `refine-backlog`, `handover`,
  `write-adr`, `plan-iteration`, `close-iteration`, `upstream-learning`,
  `adopt-process`. Why: procedures are needed at a moment, not in every
  session, and a plugin reaches chat, Cowork and Claude Code from one install.
- **Board helpers** `gh-board.sh`, `show-board.sh`, `set-issue-fields.sh` and
  their stand-in test, moved from `scripts/` to `scripts/process/`, and
  `setup-labels.sh` *(new)*.
- **Templates**: `CLAUDE.md`, pull request template, CI with the `CI passed`
  gate, vision, architecture, ADR index and ADR-0001, iterations README and
  000-setting-up.
