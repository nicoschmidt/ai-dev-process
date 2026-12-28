<!-- Managed by ai-dev-process. Do not edit in a project: change it upstream, or record a deviation in CLAUDE.md. -->

# Documentation

What the product does and how it is built, as agreed now, is a set of topic
documents under `docs/` with one index. Together they are the specification.
A session reads the ones its work touches, and no others.

## The index

`docs/README.md` holds a table with one row per document:

| Document | Answers | Read and update it when you touch |
| --- | --- | --- |
| `runtime.md` | what happens when it runs, step by step | `src/session/**` |

- The last column names paths where the topic has some, in backticks and
  relative to the top of the repository, and words where it has none.
- A folder whose files belong together, such as records of one kind (`adr/`,
  `iterations/`, `feature-specs/`), has one row, `adr/`, for all of them.
- `scripts/process/check-docs.sh` fails in CI when a document has no row or a
  row names no document.

## Which documents

- `architecture.md` is always there. The others are the project's choice, such
  as `runtime.md`, `data.md`, `events.md` or a document of the domain, and are
  added when there is something to say.
- One document answers one question. One that answers two, or grows past about
  5,000 words, is split. A large one may stay whole where its section numbers
  are cited from elsewhere.
- **Every repository has its own index** for its own topics. The vision, the
  roadmap, the ADRs and the retros are in the home repository only; a member's
  index says where they are and copies nothing.

## What belongs where

| It is… | It goes to |
| --- | --- |
| what holds now | a topic document |
| why a choice was made | an ADR (`decisions.md`) |
| the plan of one change | its feature spec |
| not decided yet | an issue |

Where the code declares something itself, such as a schema or a contract, the
document says that this is authoritative, and does not repeat it.

## Read before, update with

1. **Before planning or implementing**, a session reads the index, then every
   document whose row matches what it will touch, and names the ones it read.
2. **A document that disagrees with the code is raised**, not worked around:
   one of the two is wrong, and the maintainer says which.
3. **The documents change in the same pull request as the code**, while the
   work is done and not after it, so `main` never has the two disagreeing.
   Before the handover, `scripts/process/check-docs.sh --changed` lists the
   documents whose paths the branch touched without changing them. Each is
   then updated, or still holds. It knows paths only; rows in words are the
   session's to judge.
