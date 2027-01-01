<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Environments and division of labour

Two kinds of session work in this repository, with different capabilities.

| | Chat / Cowork | Claude Code | Maintainer |
| --- | --- | --- | --- |
| Read the repository | yes | yes | yes |
| Commit on a local branch | yes | yes | yes |
| Push, open issues and pull requests | technically yes, once a repository is attached; hands over instead | technically yes; hands over instead | yes |
| Merge | never | never | only the maintainer |

- **Chat / Cowork** — product scope, architecture, "what and why". Output is
  an ADR, a topic document under `docs/` (`documentation.md`), refined issues,
  drafted pull request bodies.
  A public repository is attached only with push access; for a private one read
  access is enough, and no more is asked for. **The right to push is not used**: what
  reaches GitHub is handed over (`handover.md`). The gates are the ruleset on `main`
  and the merge, which is the maintainer's.
- **Claude Code** — implementation planning (plan mode) and execution against
  existing code, "how exactly, here". Output is a feature spec
  (`feature-specs.md`), a branch, commits and a pull request body.
- Rule of thumb: if answering the question requires reading the codebase, it
  belongs in Claude Code. The table at the top of `docs/process.md` applies this
  to each step and names its skill.
- Work prepared in a chat session is handed over as a local branch. A local
  commit is not delivered until the maintainer pushes it.

## What a session can read

| Session | Issues, iterations, pull requests | A project board |
| --- | --- | --- |
| Claude Code on the maintainer's machine, with their token | yes | yes, with the scope `project` |
| A chat in the Claude app, or Claude Code in the cloud, **with the project's repositories attached** | yes, private ones too, with `gh api` | no |
| The same chat before that, as every new one starts | no: "GitHub access to this repository is not enabled for this session" | no |
| A session without a shell | no; it hands the command over | no |

Tested in the Claude app on 2026-12-31.

- **A chat attaches the project's repositories first**, every one in
  `.ai-dev-process.conf`, when the maintainer agrees. With one missing, GitHub refuses
  some calls, but from other answers it leaves out what is in that repository without
  a word.
- **A public repository needs push access to be attached.** Asked for with read
  access, it can be cloned, but nothing is attached and `gh api` is still refused.
- **The web page is no substitute.** It shows public repositories only, and does not
  say what it leaves out.
- **In a cloud session, REST means `gh api`**: `gh issue list`, `gh pr list` and
  other `gh` commands use GraphQL and are refused there. `gh auth status` calls the
  token invalid although `gh api` works, so it is no test.
- **The scripts run in the shell that has `gh`**, in a clone of the home repository
  made there. What is handed over goes into the project folder on the maintainer's
  machine.

So whatever a session needs in order to work — whether an issue is ready,
which iteration it belongs to, what comes next — lives in issues. Nothing a session
needs lives only on a board, and no session reads one.

A project may have a board as the maintainer's view, grouped by parent issue, which is
the iteration. `scripts/process/sync-board.sh` writes it, never a person: on the
maintainer's machine, run by Claude Code after it created a branch, and by what the
maintainer runs (`handover.md`). In a chat or a cloud session it says in one line that the
board cannot be reached, and that is no failure.

## Where the process lives

- `.claude/rules/process/` — these rules, managed by ai-dev-process at the
  version and in the role in `.ai-dev-process.lock`. Changed upstream, never
  here.
- `.ai-dev-process.conf` — the home repository and the member repositories. Project-owned, the same in every repository of the project.
- `CLAUDE.md` — what this project is, its hard rules, its process parameters
  and deviations. In a member repository: the home repository's, imported,
  plus what holds for this repository only.
- The `ai-dev-process` plugin — the procedures: capturing ideas, refinement,
  starting an issue, project status, handover, ADRs, iteration planning and
  retro. Its skills follow these rules; where a skill and a rule disagree, the
  rule wins and the skill has a defect.

## Language

The repository language and the conversation language are process parameters
in `CLAUDE.md`. Repository prose refers to "the maintainer", never to a
personal name.
