---
name: adopt-process
description: Install ai-dev-process in a new or existing project of one or several repositories, or upgrade a project to a newer release - roles, issue, branch, install.sh, process parameters, .ai-dev-process.conf, labels, the first iteration, the board, ruleset and claude.ai project instructions. Use for "neues Projekt aufsetzen", "Prozess übernehmen", "adopt the process", "upgrade ai-dev-process".
---

# Adopt or upgrade ai-dev-process

The installer is `install.sh` of `nicoschmidt/ai-dev-process`, taken from a
fresh clone of the release tag in a temporary directory. That installs
exactly the release, needs no path to a checkout of the process, and leaves
the maintainer's own checkout alone. The full human-facing guide is
`docs/adopting.md` there; this skill is the assistant's side of it. Adopting is work like any other: issue, branch, pull request — in
each repository.

## Decide first

- **The project folder**: its name (by default the project's name, as in the
  claude.ai project) and the repositories in it, under their repository
  names. Settle it before anything is written that names a repository's
  directory. Every command below runs in the project folder; none names an
  absolute path, because where that folder lives is the maintainer's
  (`repositories.md`).
- **Mode**: **new** (the repository is empty or nearly so), **existing** (it
  has code, data or its own process files), or **upgrade**
  (`.ai-dev-process.lock` names an older version).
- **Repositories**: one, or several. With several, which one is the **home**
  (vision, ADRs, iterations — `.claude/rules/process/repositories.md`)
  and which are **members**. A home repository may be one created only for
  that purpose. Ask; this is the maintainer's decision, and the first ADR in
  the home repository records it.
- **Visibility**: which repositories are public and which private. If both
  exist, the project's hard rules say what may never move from private to
  public, and a check in the public repository's CI enforces what it can.

## Common first steps

1. Pick the release, and fetch it into a temporary directory, in the
   terminal the rest of the handover runs in:

   ```bash
   git ls-remote --tags --refs https://github.com/nicoschmidt/ai-dev-process | sed 's|.*/||' | sort -V | tail -3
   AIDP="$(mktemp -d)" && git -c advice.detachedHead=false clone -q --depth 1 \
     --branch v<version> https://github.com/nicoschmidt/ai-dev-process "$AIDP"
   ```

2. **Per repository, hand over one command** to run in the project folder
   (home first), with real values:

   ```bash
   bash "$AIDP/setup-repository.sh" --role <single|home|member> <owner>/<repo>
   ```

   Add `--create public` or `--create private` for a repository that does not
   exist yet. The script clones the repository into the project folder, creates
   the labels, the iteration `000 Setting up` with its retro in the home repository, the
   adoption issue in it and the branch carrying the issue's number, and installs the
   release. A member finds the home repository in the project folder, so home comes first.
   When it joins after that iteration is over, its issue is in none: ask which iteration it
   belongs to, and add `set_iteration` for it (`handover`). Every
   step checks what exists, so a failed run is run again. It stops before any
   commit and lists the placeholders left. Do not compose these steps by hand;
   the script is tested, and `docs/adopting.md` explains what it does.

## Fill in

With the maintainer — ask, do not guess:

- **`.ai-dev-process.conf`**, identical in every repository: `home_repo`,
  `member_repos`.
- **The home repository's `CLAUDE.md`** (or the single one's): the
  Repositories section, what the project is, hard rules, process parameters,
  definition-of-done additions. Mirror the additions into
  `.github/pull_request_template.md`.
- **Each member's `CLAUDE.md`**: the import line pointing at the home
  repository's directory beside it, what this repository is, its own hard
  rules and definition-of-done additions.
- **The documents** (`documentation.md`), in one conversation and in this order,
  because each answers a question of the next. Show each one before writing it;
  an honest placeholder is better than invented text.
  1. **`docs/vision.md`**, home repository: what we do, for whom, what success
     is, what is out. Purpose and scope are the maintainer's, so ask.
  2. **`docs/tech-stack.md`**, every repository with code: what it is built with,
     and what was decided against and why. In an existing project read it from
     the manifests and the ADRs, and ask about the rest. A choice that is
     expensive to reverse becomes an ADR first (`write-adr`). A repository
     without code says so there and in `docs/changelog.md`, in one sentence.
  3. **`docs/roadmap.md`**, home repository: the goals of the first two or three
     iterations in order, a sentence each, and where the MVP is reached. No issue
     list.

  `docs/architecture.md` says what is decided so far, which may be one sentence.
- **Date ADR-0001.** ADR-0002 records the repository layout when there are
  several.
- **A board**, if the maintainer wants one: *The board*, below. Ask once; a project works
  the same without it.

Then hand over, per repository, in the project folder:

```bash
bash "$AIDP/finish-setup.sh" <repository>
```

It refuses while `CLAUDE.md` or `.ai-dev-process.conf` holds a `<…>`
placeholder, then runs `check-kit.sh`, commits, pushes and opens the pull
request that closes the adoption issue. If the terminal was closed since
step 1, fetch the release again first. The repository settings (ruleset,
delete branch on merge) follow `docs/adopting.md`.

**The last step of a setup** is the check that `main` is protected, handed
over once, for the home repository, when every repository has its settings:

```bash
cd <home>
bash scripts/process/check-protection.sh
cd ..
```

GitHub does not offer rulesets for a private repository on every plan. The
check says so and prints a deviation; commit it, first sentence unchanged,
under **Process deviations** in the home repository's `CLAUDE.md`, on the
adoption's branch while its pull request is open. A ruleset that is missing or
disabled is set in the browser (*Settings → Rules → Rulesets*), and the check
run again. The setup is done when it passes.

## existing

Before `setup-repository.sh`, take inventory — its install overwrites any
file at a managed path:

1. For each managed path
   (`git -C "$AIDP" ls-files kit | sed 's|^kit/[a-z]*/||'`)
   that exists in the repository, diff it against the kit.
2. Classify every difference, and every piece of the repository's own process
   text outside managed paths (an old `CLAUDE.md`, `docs/process.md`,
   scripts): **generic** (→ upstream issue), **project** (→ `CLAUDE.md` or a
   member's `CLAUDE.md`), or **obsolete**.
3. Documents that are really iteration notes, specs or decisions — checkpoint
   files, planning notes — belong in the home repository. Moving them is its
   own issue; in a public repository, check first that they hold nothing
   private.
4. Find references to paths that move (`grep -rn "<old path>" .`) and
   update them in the same pull request.

Rehearse the whole install against a fresh clone of `main` with a stand-in
`gh` before handing it over, and give the handover a precondition on the
commit it was prepared against. The aim of that pull request is no change in
behaviour; say so in its body, and list everything whose meaning changed.

A repository that has documents goes on with the next section, in the same pull
request.

## The documents a project already has

For *existing*, and for an upgrade from before 0.5.0. The rules are in
`documentation.md`. The pull request makes every document findable; it does not
rewrite any. In each repository:

1. **The index.** `docs/README.md` comes with a row for each document the
   templates ship; one that existed was kept and gets the table. Add a row for
   every other document under `docs/`, with the question it answers and the paths
   it is about, and one row for a folder whose files belong together, examples
   and prompts included. Then `check-docs.sh` passes. Add the step that runs it
   to `.github/workflows/ci.yml`, as in the release's template.
2. **What is new is filled in from what is there.** For `docs/tech-stack.md` the
   manifests say what is used, and the options not taken in the ADRs say what was
   rejected; ask about the rest. The ADRs are in the home repository: a public
   member gives the reason in its own words, nothing from a private ADR
   (`repositories.md`). `docs/changelog.md` starts now; the past is not
   reconstructed.
3. **The roadmap**, in the home repository, because the next iteration is planned
   from it. Move into it what the project has planned ahead: a file in
   `docs/iterations/` whose iteration has not run, a roadmap inside another
   document, the MVP section of `docs/vision.md`. A plan becomes a section of a
   few sentences; its issue lists and open questions become issues, or are in
   issues already. Finished iterations become lines under *Done*. An iteration
   that exists on GitHub already, running or not, gets its section with the same
   title and goal. Show the maintainer the roadmap before committing
   it. What the plans leave behind:
   - A plan's file is removed. Find what links to it
     (`git grep -n "<file name>"`, in every repository) and point it to the
     roadmap, the retros too. Text that says plans are kept there is corrected.
   - A chapter of another document keeps its heading, because its number may be
     cited, and says in one sentence where the plan is now. If that document is
     in a member, its pull request is merged after the home repository's.
4. **The rest is one issue, for sorting**, drafted now and worked on later. Draft
   it only where a document would change. Its body goes to
   `issue-documents-<repository>-body.md` in the project folder:

   ```markdown
   ## What and for whom

   Whoever looks for a topic finds it in one document, by the index.

   ## What there is

   | Document | Covers | What happens to it |
   | --- | --- | --- |
   | `docs/specification.md`, 15,000 words | the method, the data model | stays whole, its section numbers are cited; *Technology* moves to `tech-stack.md`, its heading stays |
   | `docs/vision.md` | purpose, scope | gets the fixed headings |
   | `docs/notes.md` | storage, and how it runs | is split into `data.md` and `runtime.md` |

   ## Acceptance criteria

   - [ ] Every row above is done, and the index says so.
   - [ ] No text is lost: what moved is in its new place, word for word or shorter.
   - [ ] A heading that is cited from elsewhere stays, with a pointer.
   - [ ] `check-docs.sh` passes, and no link leads nowhere.

   Docs: specification.md, tech-stack.md, vision.md, notes.md, data.md, runtime.md

   Needs: none
   ```

   - Look for: a document that answers two questions, one past about 5,000 words,
     a chapter with a fixed place now (technology, vision), two
     documents about the same thing, a vision with other headings, a list of the
     documents outside the index, as in a README. A document's own version
     history is not the product's changelog and stays where it is.
   - Look for citations before proposing to split:
     `git grep -nE "§ ?[0-9]|[Ss]ection [0-9]"` in each of the project's
     repositories, not only in the one that holds the document.
   - It goes into no iteration. Which one it belongs to is the maintainer's
     decision, and it is cut then if it is too large for one pull request.

## upgrade

Upgrade between iterations, not in the middle of one, and all repositories of
a project to the same version.

1. Fetch the new release (step 1 above), read `"$AIDP/CHANGELOG.md"` between
   the two versions, and say what each change means for this project.
2. **The iteration**: the upgrade is the first issue of the next iteration
   (`iterations.md`). If that one is not planned yet, plan it
   first (`plan-iteration`), or ask the maintainer which one. In a project from before
   0.6.0 the rules in place would plan a milestone: there the script of step 5 creates
   the iteration, with a line `ensure_iteration "<NNN short goal>" "<goal>" || exit 1`
   before the first issue, title and goal from the first open section of the roadmap.
3. **The provisional branch**: the upgrade's issue does not exist yet, so
   commit on `chore/ai-dev-process-<version>` in each repository. Install
   there; the role comes from the lock. The installer refuses if a managed
   file was edited; resolve that first (upstream issue or deviation), never
   by forcing.
4. A change that needs a new parameter, a new key in `.ai-dev-process.conf`,
   or makes a deviation obsolete is made on the same branch.
   - **From before 0.5.0, the documents**: follow *The documents a project already
     has*, above, in each repository.
   - **From before 0.5.0, the pull request template**, which is the project's own.
     Copy from the release's: the comments, the line `Feature spec:`, the section
     *Documents* and the item about `docs/changelog.md`. Features and bugs started
     after the upgrade have a feature spec (`feature-specs.md`); nothing is
     written for earlier ones, because a plan written afterwards is not the one
     that was approved.
   - **New labels**: after the installation, the script of the next step runs
     `bash scripts/process/setup-labels.sh` in each repository, before it creates an
     issue. Labels that exist stay as they are. 0.5.0 adds `maintainer`, 0.6.0
     `iteration` and `retro`.
   - **From before 0.6.0, the milestones** become iteration issues: *From milestones*,
     below.
   - **From before 0.6.0, a board**, if the maintainer wants one: *The board*, below. Add
     `board_owner` and `board_number` to `.ai-dev-process.conf`; the installer keeps the
     project's own file, so the new keys are not in it.
   - Issues refined before the upgrade have no `Docs:` line. It is added when
     the issue is started.
5. **Hand over one script** in the project folder that works in passes
   (home first in each): it creates the issue in the iteration in every
   repository, puts them first and links them to each other, then renames each branch to carry
   its issue's number, pushes it and opens the pull request. An issue can name
   the others only once they all exist. At the end it creates the sorting issues,
   in no iteration. The helpers come from the branch, which
   already holds the new release. Run it against a stand-in first; it must be
   safe to run twice:

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   PROJECT="$(cd "$(dirname "$0")" && pwd)"
   VERSION=0.6.0
   ITERATION="004 Session journal"
   REPOS="<home> <member>"

   # 0. from before 0.6.0: every open milestone becomes an iteration issue
   bodies=()
   if [ -f "$PROJECT/milestones-to-iterations.sh" ]; then
     cd "$PROJECT"
     bash milestones-to-iterations.sh "${REPOS%% *}" || exit 1
     bodies+=("$PROJECT/milestones-to-iterations.sh")
   fi

   # 1. the issue in every repository, each naming the others
   issues=()
   for repo in $REPOS; do
     cd "$PROJECT/$repo"
     source scripts/process/gh-issues.sh
     GH_REPO=""; issues_connect
     bash scripts/process/setup-labels.sh || exit 1
     create_issue "type:chore" "$ITERATION" "chore: upgrade ai-dev-process to $VERSION" \
       < "$PROJECT/issue-upgrade-$VERSION-body.md" || exit 1
     issues+=("$GH_REPO#$LAST_ISSUE_NUMBER")
   done
   if [ "${#issues[@]}" -gt 1 ]; then link_issues "${issues[@]}" || exit 1; fi
   place=first
   for issue in "${issues[@]}"; do
     order_issue "$issue" $place || exit 1
     place="after $issue"
   done

   # 2. the branch and the pull request in every repository
   i=0
   for repo in $REPOS; do
     cd "$PROJECT/$repo"
     export GH_REPO="${issues[$i]%#*}"
     number="${issues[$i]##*#}"
     i=$((i + 1))
     branch="chore/$number-ai-dev-process-$VERSION"
     if git rev-parse -q --verify "refs/heads/chore/ai-dev-process-$VERSION" >/dev/null; then
       git branch -m "chore/ai-dev-process-$VERSION" "$branch"
     fi
     git push -u origin "$branch"
     if [ -z "$(gh pr list --head "$branch" --state open --json number --jq '.[].number')" ]; then
       sed "s/#ISSUE_NUMBER/#$number/" "$PROJECT/pr-upgrade-$VERSION-body.md" \
         | gh pr create --base main --head "$branch" \
             --title "chore: upgrade ai-dev-process to $VERSION" --body-file -
     fi
   done

   # 3. the issue that sorts the documents, where a body was drafted for it
   bodies+=("$PROJECT/issue-upgrade-$VERSION-body.md" "$PROJECT/pr-upgrade-$VERSION-body.md")
   for repo in $REPOS; do
     body="$PROJECT/issue-documents-$repo-body.md"
     [ -f "$body" ] || continue
     cd "$PROJECT/$repo"
     GH_REPO=""; issues_connect
     create_issue "type:chore" "" "docs: sort the documents" < "$body" || exit 1
     bodies+=("$body")
   done
   handover_done "${bodies[@]}"
   ```

   The pull request body says `Closes #ISSUE_NUMBER`; the script fills in the
   number. Merge order: the home repository first.
6. **The last step before the merge** is the check that `main` is protected, as at the end of
   a setup (*Fill in*, above): hand it over with the script, to run after it
   in the home repository, whose checkout is then on the upgrade's branch. A
   deviation it prints is committed on that branch, before the merge.
   From the script to the merge, the scripts on `main` of a project from before 0.6.0
   find no iteration, because its milestones are closed. So nothing else is started in
   between; say so.
7. **After the merge, the claude.ai project's instructions.** When the template
   changed between the two versions, as it did in 0.5.0, hand over the new text, as
   in *The claude.ai project*, below, in a file in the project folder that the
   maintainer pastes and then removes. Ask for the present text first and keep what
   the project added. No pull request reaches it, so a chat would go on with the old one.

### From milestones (a lock before 0.6.0)

Until 0.5.0 an iteration was a milestone of the same title in each repository. Now it is
one issue in the home repository, and its sub-issues are the work. A script of the
release carries the plan over; nothing is deleted.

**First, the handover scripts still in the project folder**, which have not run
(`handover.md`): name them, and have them run before the upgrade. They call helpers for
milestones that are gone with the release. One that should not run yet is written again
after the merge.

1. **Look at what would become of it**, once the release is installed on the provisional
   branch. This only reads, so run it yourself, in the project folder:

   ```bash
   bash "$AIDP/milestones-to-iterations.sh" --show <home>
   ```

   Show the maintainer each title with its issues in order, and ask in one round what
   the script cannot know:
   - *Every issue is closed*: is the iteration over, with its retro written? Then it gets
     `--over "<title>"`, which only closes its milestones. Otherwise it becomes an
     iteration whose retro is due.
   - *Named in the order, but in no milestone of this title*: it is not added. If it
     belongs there, a `set_iteration` in the script does it.
   - *Only in a private repository, and the home repository is public*: it stays open.
     Propose a title and a goal that may be public, and add `ensure_iteration` with the
     same title before the script runs; with another title, `set_iteration` for its issues.
   - *A sub-issue of another issue now*: it moves to the iteration, because an issue has one
     parent.
2. **Copy the script** beside the upgrade's (step 5), which runs it first and removes it:
   `cp "$AIDP/milestones-to-iterations.sh" .` Add the options the answers need.
3. **The project's own files** that call an iteration a milestone are corrected on the same
   branch: `git grep -n -i milestone`, in every repository. Mostly `CLAUDE.md`,
   `docs/roadmap.md`, `docs/iterations/README.md` and a comment in `docs/changelog.md`; the
   release's `templates/` have the new words. Finished retros stay as they are.

### From a board of before 0.3.0

Go by the version in the lock. `board_number` in the conf says nothing: since 0.6.0 a
project may have a board again, as a view that a script fills. In a project from before
0.3.0 the board holds the plan, so carry it over before anything else. It goes straight to
iteration issues; there are no milestones in between.

1. **Read the board once**, on the maintainer's machine, the only place where it can be
   reached. Hand over, in the project folder, with the values from
   `.ai-dev-process.conf`:

   ```bash
   gh auth refresh -s project            # a board needs it, once
   gh project item-list <board_number> --owner <board_owner> --format json --limit 500 \
     --jq '.items[] | select(.status != "Done") | [.content.repository // "-", (.content.number // "draft" | tostring), .status // "-", .iteration // "-", .title] | @tsv' \
     > board-open-items.tsv
   ```

   Ask the maintainer to paste the file, or read it from the project folder.
2. **Propose the mapping**, one line per item, and let the maintainer decide:
   - each iteration with open items becomes an iteration issue of the same title; its text
     is the goal sentence from the iteration's epic or iteration file
   - its open issues go into it, in the order of the board; an epic is closed with a link
     to the iteration
   - items without an iteration go into none, which now means refined but
     not ready, or still an idea
   - an MVP epic becomes the MVP mark in `docs/roadmap.md`, in the upgrade's
     pull request, and is closed with a link to it
   - a draft item becomes an `idea` issue, or is dropped
3. **Put it into the upgrade's script**, before its first issue, with the helpers it
   sources: `ensure_iteration`, `set_iteration`, `gh issue close <epic> --comment …`, and
   `board-open-items.tsv` among the files that `handover_done` removes. Exercise it
   against the stand-in; it must be safe to run twice.
4. **In the upgrade's pull request**: remove the board fields row from the process
   parameters in `CLAUDE.md`, and any deviation that names the board. An iteration file
   written as a plan moves into `docs/roadmap.md`, as above.
5. **The old board** can go on as the view: `board_owner` and `board_number` stay in the
   conf, and *The board*, below, brings it into shape. Otherwise both keys leave the conf,
   and the maintainer closes the board (`gh project close <number> --owner <owner>`).
6. The claude.ai project instructions name `.ai-dev-process.conf` as "the
   board and the repositories": update that line to "the repositories".

## The board

For a maintainer who wants one page with every issue of all repositories under its
status. It is a view: a script fills it, and nothing reads it (`workflow.md`). One per
project, private. Everything here runs on the maintainer's machine.

1. **A new one, or one that is there.** Ask. For a new one hand over, in the project folder,
   once the release is installed:

   ```bash
   gh auth refresh -s project            # a board needs it, once
   cd <home>
   bash scripts/process/setup-board.sh --create "<project>"
   cd ..
   ```

   It prints the board's number.
2. **Write `board_owner` and `board_number`** into `.ai-dev-process.conf`, the same in every
   repository, on the branch of the setup or the upgrade.
3. **Bring it into shape and fill it**: hand over the same block with
   `bash scripts/process/setup-board.sh`, without an option. In an upgrade it runs after the
   script of step 5, which makes the iterations.
4. **Go through what it lists**: the few settings that only GitHub's page has, each with its
   address. It names only what is still to do, so it is run again to check.

From then on nobody has to think of it (`handover.md`).

## The claude.ai project

One claude.ai project per project, however many repositories. Hand over
`docs/claude-project-instructions.template.md` from the release with every
value filled in: the project folder's name, every repository in it, and which
one is home. No absolute path. No
project knowledge documents: the repositories are the source.
