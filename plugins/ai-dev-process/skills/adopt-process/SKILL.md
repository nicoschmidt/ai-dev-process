---
name: adopt-process
description: Install ai-dev-process in a new or existing project of one or several repositories, or upgrade a project to a newer release - roles, issue, branch, install.sh, process parameters, .ai-dev-process.conf, labels, the first milestone, ruleset and claude.ai project instructions. Use for "neues Projekt aufsetzen", "Prozess übernehmen", "adopt the process", "upgrade ai-dev-process".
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
   the labels, the milestone `000 Setting up`, the adoption issue in it and
   the branch carrying the issue's number, and installs the release. Every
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
   that has a milestone already, running or not, gets its section with the
   milestone's title and goal. Show the maintainer the roadmap before committing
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
   - It goes into no milestone. Which iteration it belongs to is the maintainer's
     decision, and it is cut then if it is too large for one pull request.

## upgrade

Upgrade between iterations, not in the middle of one, and all repositories of
a project to the same version.

1. Fetch the new release (step 1 above), read `"$AIDP/CHANGELOG.md"` between
   the two versions, and say what each change means for this project.
2. **The iteration**: the upgrade is the first issue of the next iteration
   (`iterations.md`). If that one is not planned yet, plan it
   first (`plan-iteration`), or ask the maintainer which one.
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
     issue. Labels that exist stay as they are. 0.5.0 adds `maintainer`.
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
   VERSION=0.5.0
   ITERATION="004 Session journal"
   REPOS="<home> <member>"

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
   bodies=("$PROJECT/issue-upgrade-$VERSION-body.md" "$PROJECT/pr-upgrade-$VERSION-body.md")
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
7. **After the merge, the claude.ai project's instructions.** When the template
   changed between the two versions, as it did in 0.5.0, hand over the new text, as
   in *The claude.ai project*, below, in a file in the project folder that the
   maintainer pastes and then removes. Ask for the present text first and keep what
   the project added. No pull request reaches it, so a chat would go on with the old one.

### From a board (a lock before 0.3.0, `board_number` in the conf)

Since 0.3.0 an iteration is a milestone and nothing a session needs is kept
on a board. Before installing, carry what the board holds over:

1. **Read the board once**, on the maintainer's machine, the only place with
   GraphQL. Hand over, in the project folder, with the values from
   `.ai-dev-process.conf`:

   ```bash
   gh auth refresh -s read:project       # reading a board needs it, once
   gh project item-list <board_number> --owner <board_owner> --format json --limit 500 \
     --jq '.items[] | select(.status != "Done") | [.content.repository // "-", (.content.number // "draft" | tostring), .status // "-", .iteration // "-", .title] | @tsv' \
     > board-open-items.tsv
   ```

   Ask the maintainer to paste the file, or read it from the project folder.
2. **Propose the mapping**, one line per item, and let the maintainer decide:
   - each iteration with open items becomes a milestone of the same title, in
     every repository with items in it; its description is the goal sentence
     from the iteration's epic or iteration file
   - its open issues go into it; an epic is closed with a link to the
     milestone instead
   - items without an iteration get no milestone, which now means refined but
     not ready, or still an idea
   - an MVP epic becomes the MVP mark in `docs/roadmap.md`, in the upgrade's
     pull request, and is closed with a link to it
   - a draft item becomes an `idea` issue, or is dropped
3. **Hand over one script** in the project folder that applies it with the
   new release's helpers (`source "$AIDP/kit/common/scripts/process/gh-issues.sh"`):
   `ensure_milestone`, `set_milestone`, `gh issue close <epic> --comment …`,
   and `handover_done board-open-items.tsv`, with every other file it read, as
   its last line, run in one of the repositories.
   Exercise it against a stand-in first; it must be safe to run twice.
4. **In the upgrade's pull request**, in every repository: remove
   `board_owner` and `board_number` from `.ai-dev-process.conf`, the board
   fields row from the process parameters in `CLAUDE.md`, and any deviation
   that names the board. An iteration file written as a plan moves into
   `docs/roadmap.md`, as above.
5. **The board** may stay as the maintainer's view, grouped by milestone, or
   be closed (`gh project close <number> --owner <owner>`). The maintainer
   decides; no session relies on it.
6. The claude.ai project instructions name `.ai-dev-process.conf` as "the
   board and the repositories": update that line to "the repositories".

## The claude.ai project

One claude.ai project per project, however many repositories. Hand over
`docs/claude-project-instructions.template.md` from the release with every
value filled in: the project folder's name, every repository in it, and which
one is home. No absolute path. No
project knowledge documents: the repositories are the source.
