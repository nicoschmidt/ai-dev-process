<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Definition of done and testing

## Definition of done

A change is done when all of these hold, plus every item `CLAUDE.md` lists
under **Definition of done additions**:

1. Tests covering the new behaviour exist and pass.
2. The full test suite passes.
3. Documentation affected by the change is updated in the same pull request
   (`documentation.md`).
4. If an architectural decision was made, an ADR exists and is accepted.
5. A feature or bug has its line in `docs/changelog.md` (`documentation.md`).

The pull request template carries the same list. Ticking it is a statement,
not a formality.

## Testing

- Domain logic is tested deterministically: no network, no clock, no
  randomness that is not seeded.
- Non-deterministic or expensive dependencies — a language model, a paid API,
  external services — sit behind an interface so they can be faked in tests.
- A failing test is never deleted or weakened to make a build pass. Fix the
  code, or change the test deliberately and say so in the commit message.
- The `main` ruleset requires one check, `CI passed`. A new CI job joins that
  job's `needs` list instead of the ruleset.

## Style

- Prefer boring, explicit solutions over clever ones.

## Ask or decide

An assistant that is unsure decides, and writes the decision down where the
maintainer reads it. It asks only when **all three** hold:

1. The issue, the documents, the ADRs and the code do not answer it.
2. The answers lead to noticeably different results.
3. A wrong guess is expensive, or the decision is the maintainer's: scope,
   visible behaviour, a new dependency, cost, privacy, or anything hard to
   reverse.

| When | It decides, and writes it | It asks |
| --- | --- | --- |
| before the plan | under *Decided while planning*, with the reason; the approval is where it is corrected | when the plan would be a different one depending on the answer |
| while building | under *Changes after approval* | when it changes what was approved: the scope, or a decision |
| at the handover | under *Notes for review* | nothing |

- Questions come in one round, with the session's tool for them where it has one
  (`AskUserQuestion` in Claude Code). Each stands on its own, says in a sentence
  what depends on it, and has the recommended answer first.
- While building, everything that does not depend on the answer is finished
  before the question is asked. If nobody answers, the session stops there and
  says what is open.
- What another rule reserves for the maintainer or tells the session to raise
  stays so, such as a gate, a new ADR or a document that disagrees with the
  code.
