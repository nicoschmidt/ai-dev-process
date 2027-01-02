# Working agreements for AI assistants

This repository **is** the process. It follows its own rules, which here are
read from their source under `kit/common/` instead of from an installed copy:

@kit/common/.claude/rules/process/workflow.md
@kit/common/.claude/rules/process/handover.md
@kit/common/.claude/rules/process/decisions.md
@kit/common/.claude/rules/process/documentation.md
@kit/common/.claude/rules/process/feature-specs.md
@kit/common/.claude/rules/process/iterations.md
@kit/common/.claude/rules/process/discipline.md
@kit/common/.claude/rules/process/quality.md
@kit/common/.claude/rules/process/environments.md
@kit/common/.claude/rules/process/repositories.md

A chat session reads those files and this one before it starts work.

## What this repository is

The reusable way of working described in `README.md`: binding rules, the
procedures as a Claude plugin, and the mechanisms that back them, installed
into project repositories by `install.sh`. Its users are the maintainer's
projects and the sessions working in them.

## Hard rules

- **Nothing project-specific.** No domain words, no names of a project's
  components, no copied project content. Every rule must read true with the
  project's domain removed; the project-specific part goes into a parameter
  in the `CLAUDE.md` template instead.
- **Every rule carries its reason.** A rule added or changed without a
  reason in `docs/rationale.md` (or the rule's own text) is not done. A rule
  without a reason is weakened by the first session that cannot see why it
  exists.
- **Every change is a release concern.** A change under `kit/`, `templates/`
  or `plugins/` gets a `CHANGELOG.md` entry under `Unreleased`, with its
  reason and its origin (`from:<project>` issue, if any).
- **Kit, template, or plugin — decide deliberately.** Kit files are managed
  and overwrite the project's copy on every install. Template files are
  copied once and then belong to the project. Procedures belong in skills;
  rules that must hold in every session belong in the kit. See
  `docs/maintaining.md`.

## Process parameters

| Parameter | Value |
| --- | --- |
| Iteration done criterion | a tagged release that a project has upgraded to |
| Iteration box | scope |
| Repository language | English |
| Conversation language | German |
| Branch types | feat, fix, docs, chore |
| Process repository | this one |

## Definition of done additions

- `CHANGELOG.md` has an entry under `Unreleased` for every change under
  `kit/`, `templates/` or `plugins/`.
- `bash tests/run.sh` passes, which includes the kit's own script tests.

## Process deviations

- **An iteration is a release, and its issue is titled with the
  version** (`0.6.0`) instead of `NNN <short goal>`, because the done
  criterion is a tagged release; the goal is in the body as
  everywhere. The retro is the release's `CHANGELOG.md` section and the
  learnings issues it leaves, not a file in `docs/iterations/`, which this
  repository does not have. So the last sub-issue, labelled `retro`, is the release
  itself, made as `docs/maintaining.md` says and not with `close-iteration`.
  Releases up to 0.5.0 were milestones, which stay as they are. The name of a feature spec starts with the version
  (`0.5.0-47-2026-12-28-start-issue.md`). Its template is read from
  `kit/common/docs/feature-specs/`; `docs/feature-specs/` and its row in the
  index come with the first one.
- **There is no `docs/vision.md`, `docs/architecture.md` or
  `docs/roadmap.md`.** `README.md` says what this is and for whom, names the
  parts and what each folder holds, and is a row in the index
  `docs/README.md`. What a release after the open one holds is decided from
  the learnings the projects send, so nothing is ordered further ahead.
- **The changelog is `CHANGELOG.md` at the root, in its own format**, not
  `docs/changelog.md`. Its readers are upgrading projects, which need the
  reason and the origin of a change, not one line per issue.
- **`check-kit.sh` does not apply here.** The kit's files are the source, so
  there is no lock to check them against. `scripts` is a link to
  `kit/common/scripts`, so the commands in the rules and skills work here as they
  stand in a project.

## Commands

```bash
git config core.hooksPath kit/common/.githooks   # once per clone
bash tests/run.sh                         # every test, as CI runs them
```
