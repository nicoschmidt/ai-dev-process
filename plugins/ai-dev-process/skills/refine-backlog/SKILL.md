---
name: refine-backlog
description: Run a refinement session that goes through all open ideas and empties the inbox - close, merge, transfer or refine each open issue labelled idea until it meets the definition of ready, with every outcome handed over as one script. Use for "refinement", "Backlog aufräumen", "ideas durchgehen", or when ideas have piled up. Not for working out a single idea (plan-issue).
---

# Refinement session

Turns every `idea` issue into ready work, or closes it. For one idea there is
`plan-issue`. The rules are in
`.claude/rules/process/workflow.md` (definition of ready) and `handover.md`;
where this skill and a rule disagree, the rule wins.

**Where the project's rules still call an iteration a milestone**, it runs a release
before 0.6.0: say so and suggest the upgrade (`adopt-process`). Until then its own rules
and helpers win over what is written here.

## 1. Get the inbox

Read it (read-only), for every repository named in `.ai-dev-process.conf` — the
home repository and each member:

```bash
for repo in <home_repo> <member_repos>; do
  echo "== $repo"
  gh api --paginate "repos/$repo/issues?labels=idea&state=open&per_page=100" \
    --jq '.[] | select(.pull_request == null)
      | {number, title, body, labels: [.labels[].name], created_at}'
done
```

**In a chat, the project's repositories are attached first**, every one in
`.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
to attach them, and go on when the maintainer has agreed. A private one needs read
access; a public one is attached only with push access, which is not used. Only where
attaching is not possible, hand the command over and read the output the maintainer
pastes. The web page is no substitute: it leaves out what is private, without a word.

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

Each idea to refine is worked out as in `plan-issue`: its steps 2 and 4 to 6,
reading, asking, writing and checking. What differs in a session about several:

- The questions about all of them come together, in as few rounds as possible,
  each naming its idea.
- The bodies and iterations go into the one script below, not one per idea.
- An idea that needs more than its share of the session is left in the inbox, for
  `/ai-dev-process:plan-issue <n>` on another day.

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
set_iteration 44 "003 Export" || exit 1
order_issue 44 after 30 || exit 1            # only where the end is not the place

handover_done ../issue-44-body.md
```

Before handing it over, run it once against the stand-in
`scripts/process/stand-in-gh.sh` (`handover.md`), and `bash -n` on the file. Show the
maintainer the recorded calls. Then hand over, to run in the project folder:

```bash
bash refine-<YYYY-MM-DD>.sh
```

The iterations in that script are the maintainer's decision that those issues
are ready; the maintainer reads them before running it. Putting several issues
into an iteration at once is that decision for each of them, under the
definition of ready as it reads now: list every one with its iteration and its
place, and check each before it goes in. An order known from elsewhere becomes the
order in the iteration, and `Needs:` only where one cannot be built before the other.
The last line removes the body files and the script: they were content, and
the issues now hold it. Name every body file there. If the script stops
before it, everything is still in place.
