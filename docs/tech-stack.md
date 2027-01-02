# Tech Stack

What the installer, the scripts and the tests are built with. A tool a kit
script needs is one every project and every machine needs too, so the list is
kept short.

## Core

- **Bash** 3.2 or later: every script. macOS still ships 3.2, so nothing newer.
- **git**: the installer, the hook, the cleanup.
- **gh**: everything that reads or writes GitHub.
- **jq**: every answer of GitHub that is more than one value.
- **awk, sed, grep** in the forms that macOS and Linux share.

## Data

- **Markdown**: rules, skills, documents.
- **key=value** in `.ai-dev-process.conf` and a list of checksums in
  `.ai-dev-process.lock`: read by scripts, never sourced.

## Testing

- **Bash** scripts named `test-*.sh`, with real git repositories in a temporary
  directory and a stand-in for `gh`.
- **Python** 3, standard library only: `tests/test-plugin.sh`. Nothing a
  project receives needs it.

## Tooling

- **GitHub Actions**: `ubuntu-latest`, `actions/checkout`.
- **Claude Code plugin** and marketplace: how the skills reach a session.

## What We Are Not Using

- **A project board as a source of facts**: a chat or cloud session cannot read it, over
  GraphQL or REST (`rationale.md`, spikes #16 and #42). `sync-board.sh` only writes to
  one, over REST, with the scope `project`.
- **GraphQL in new scripts**, which includes `gh issue list` and `gh pr list`:
  a cloud session is refused it, so they use `gh api` (#44). `setup-board.sh` is the
  exception: only GraphQL creates views, and a board is reached only from the
  maintainer's machine anyway (#84).
