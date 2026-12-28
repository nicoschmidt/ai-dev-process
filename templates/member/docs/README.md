# Documents

What this repository holds and how it is built, as agreed now. Before planning
or implementing, read every document whose last column matches what you will
touch, and change it in the same pull request. The rules are in
`.claude/rules/process/documentation.md`; `scripts/process/check-docs.sh`
checks this table.

The vision, the roadmap, the ADRs and the retros of the project are in its home
repository, which `.ai-dev-process.conf` names. They are not copied here.

| Document | Answers | Read and update it when you touch |
| --- | --- | --- |
| [architecture.md](architecture.md) | the parts, their boundaries, the contracts with the other repositories | a component boundary or a shared contract |
| [tech-stack.md](tech-stack.md) | what we build with, and what we decided against | a dependency, or a choice of technology |
| [changelog.md](changelog.md) | what is different for the users, by iteration | every feature and bug |
| [feature-specs/](feature-specs/) | what was planned and approved for each feature and bug, and what came out differently | a feature or bug: earlier plans for the same part |
| [process.md](process.md) | how work moves through this project | nothing: managed by ai-dev-process |

<!-- Add a row with each topic document, for example:
| [data.md](data.md) | what is stored, in which shape | `src/store/**`, `schemas/**` |
Paths go in backticks, relative to the top of the repository. -->
