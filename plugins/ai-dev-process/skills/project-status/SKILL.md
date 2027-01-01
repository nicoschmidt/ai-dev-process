---
name: project-status
description: Say where the project stands and what comes next, across all its repositories - the current iteration and its goal, what is done, in review, open or blocked, and exactly one suggested next step with its command. Reads only. Use to start a session or to come back after a break, for "wo stehen wir", "was steht als nächstes an", "Session starten", "Projektstatus", "what's next", "where are we". Not for planning an iteration or starting an issue.
---

# Project status

The state of a project lives in its iterations, issues, pull requests and
branches; nobody keeps it by hand (`.claude/rules/process/iterations.md`). This
reads it the same way every time and changes nothing.

## 1. Gather

In any repository of the project:

```bash
bash scripts/process/project-status.sh
```

- It covers every repository in `.ai-dev-process.conf`, over REST, so a chat or
  cloud session runs it too, in a clone of the home repository.
- If it says that GitHub counts more issues than it lists, this session may not read
  every repository of the project. Name the ones in the message; in a chat, attach them.
- If it stops with `unknown` for another reason than these, say which call
  failed. Do not fill the gap from memory or from an earlier status.
- If it is not there, the project runs a release before 0.5.0, where an iteration is
  a milestone in every repository: read the open milestones, their issues and the open
  pull requests with `gh api`, and say that this is less.

**In a chat, the project's repositories are attached first**, every one in
`.ai-dev-process.conf`. When GitHub answers "not enabled for this session", offer
to attach them, and go on when the maintainer has agreed. A private one needs read
access; a public one is attached only with push access, which is not used. Only where
attaching is not possible, hand the command over and read the output the maintainer
pastes. The web page is no substitute: it leaves out what is private, without a word.

The output can quote private repositories. It stays in the conversation.

## 2. Answer

In the conversation language, short, in three parts. The summary is the
source, not the answer: do not repeat its lists.

1. **Where the project stands**: the current iteration, its goal in a sentence,
   how much of it is done, what is in review, what is started.
2. **What is left**: what can start, what waits and for what, what is not ready
   and what it lacks. Then the iteration that comes after, from *After it*. A signal that needs a decision is named here.
3. **One next step**, with its command, and a sentence on why this one.

## 3. The one next step

Take the first that applies. What is nearly finished comes before what is new.

| When | Next step |
| --- | --- |
| a pull request is open and not a draft | review it, the oldest first: its link |
| merged branches are not cleaned up | `/ai-dev-process:clean-up` |
| only the retro is left, nothing is open and there is no retro, or the goal is met | `/ai-dev-process:close-iteration` |
| every issue is closed, the retro too, and the iteration is open | close it: hand over the command |
| the iteration has no issue yet | `/ai-dev-process:plan-iteration` |
| an issue is started and has no pull request | go on with it: its branch, and what is still open |
| the first issue that can start is marked `(maintainer's step)` | that step: say what it is. `/ai-dev-process:start-issue <n>` prepares it and hands over the command that closes it |
| an issue can start | `/ai-dev-process:start-issue <n>`, in its repository |
| open issues, none of which can start | what would unblock the first: the issue it needs, or `/ai-dev-process:plan-issue <n>` for one that is not ready |
| no iteration is open | `/ai-dev-process:plan-iteration` |

- **Whether the goal is met is a judgement**: compare the goal's sentence with
  what is closed. If it seems met while issues are open, say so and why; the
  maintainer decides.
- **Which issue can start next**: the first under *Can start*. The list is in the order
  of the iteration, across the repositories.
- **An iteration without a retro among its issues** is named as a signal. It stops
  nothing until the other issues are closed.
- Suggest one step, not a menu. Do not start it before the maintainer says so.
