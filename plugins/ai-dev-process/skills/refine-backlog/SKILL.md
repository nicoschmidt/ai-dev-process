---
name: refine-backlog
description: Run a refinement session that empties the idea inbox - close, merge, transfer or refine each open issue labelled idea until it meets the definition of ready, with every outcome handed over as one script. Use for "refinement", "Backlog aufräumen", "ideas durchgehen", or when ideas have piled up.
---

# Refinement session

Turns `idea` issues into ready work, or closes them. The rules are in
`.claude/rules/process/workflow.md` (definition of ready) and `handover.md`;
where this skill and a rule disagree, the rule wins.

## 1. Get the inbox

- **Claude Code:** read it yourself (read-only), for every repository named
  in `.ai-dev-process.conf` — the home repository and each member:

  ```bash
  for repo in <home_repo> <member_repos>; do
    echo "== $repo"
    gh issue list --repo "$repo" --label idea --state open --limit 100 --json number,title,body,labels,createdAt
  done
  ```

- **A session that cannot run `gh`** (a plain chat): hand over the command
  above and ask the maintainer to paste its output, or to paste issue links.

Leave `process` ideas for the retro unless the maintainer wants one now.

## 2. Propose an outcome per idea

Present them as a short table — number, title, proposed outcome, one-line
reason — and let the maintainer decide, row by row or all at once:

| Outcome | When |
| --- | --- |
| **close** (not planned) | It no longer matters, or never will. Most ideas end here, and that is fine. |
| **merge** | An existing issue already covers it: comment there, close this as duplicate. |
| **move** | It belongs in another repository of the project. `gh issue transfer` works between repositories of one owner, but never from a private repository to a public one: there, write a new public issue in public words and close the private one with a link. |
| **transfer** | It is about the process in general → the process repository from `CLAUDE.md`. |
| **refine** | It is worth doing. Continue with step 3. |

## 3. Refine

For each idea to refine, write the body to the matching template — feature,
bug or spike, the headings exactly as the issue forms render them
(`### What and for whom`, `### Acceptance criteria`, …). Then check it
against the definition of ready:

- acceptance criteria are checkable statements ("the export contains one row per
  entry, with a header"), not intentions ("make exporting better")
- small enough for one pull request; if it is larger, cut it into several
  issues now and refine those instead
- what it needs is named, issues and ADRs (`Needs: #12, ADR-0003`), or
  "none"; if an ADR is missing, the first issue is the ADR
- the documents it changes are named from the index `docs/README.md`, with a
  line each (`Docs: runtime.md — the turn can be cancelled`), or `Docs: none`
- the milestone is chosen: the current one, a later one, or none yet. Without
  a milestone the issue is refined but not ready, and that is fine

Ask about anything you would otherwise have to guess. A wrong acceptance
criterion costs more than a question.

## 4. Hand over one script

Write every body to a file in the project folder (`issue-<n>-body.md`)
and one script `refine-<YYYY-MM-DD>.sh` there that applies all outcomes in
order. Real numbers, no placeholders. In a project of several repositories,
every `gh` call names its `--repo`, and the body files carry the repository
in their name:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/<repository>"
source scripts/process/gh-issues.sh
issues_connect

# close
gh issue close 41 --reason "not planned" --comment "Superseded by #23."

# merge
gh issue comment 30 --body "Also from #42: include the totals row."
gh issue close 42 --reason "not planned" --comment "Duplicate of #30."

# transfer
gh issue transfer 43 nicoschmidt/ai-dev-process

# refine
gh issue edit 44 --title "Export the report as CSV" \
  --body-file "../issue-44-body.md" --remove-label idea --add-label type:feature
set_milestone 44 "003 Export" || exit 1

handover_done ../issue-44-body.md
```

Before handing it over, run it once against a stand-in: a `gh` shell function
that records its arguments instead of calling GitHub and answers the
milestone lookup, and `bash -n` on the file. Show the maintainer the recorded calls. Then hand over, to run in the
project folder:

```bash
bash refine-<YYYY-MM-DD>.sh
```

The milestones in that script are the maintainer's decision that those issues
are ready; the maintainer reads them before running it. Putting several issues
into a milestone at once is that decision for each of them, under the
definition of ready as it reads now: list every one with its milestone, and
check each before it goes in. An order known from elsewhere becomes `Needs:`
lines.
The last line removes the body files and the script: they were content, and
the issues now hold it. Name every body file there. If the script stops
before it, everything is still in place.
