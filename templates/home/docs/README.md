# Documents

What this project is, does and is built like, as agreed now. Before planning
or implementing, read every document whose last column matches what you will
touch, and change it in the same pull request. The rules are in
`.claude/rules/process/documentation.md`; `scripts/process/check-docs.sh`
checks this table.

| Document | Answers | Read and update it when you touch |
| --- | --- | --- |
| [vision.md](vision.md) | what we build, for whom, and what not | the purpose or the scope |
| [roadmap.md](roadmap.md) | the goals and the order of the coming iterations, and where the MVP is | the plan of an iteration, or its end |
| [architecture.md](architecture.md) | the parts, their boundaries, the ADRs behind them | a component boundary, or accept an ADR |
| [tech-stack.md](tech-stack.md) | what we build with, and what we decided against | a dependency, or a choice of technology |
| [changelog.md](changelog.md) | what is different for the users, by iteration | every feature and bug |
| [adr/](adr/) | why each decision was made | a decision that is expensive to reverse |
| [iterations/](iterations/) | what each finished iteration shipped and taught | the end of an iteration |
| [feature-specs/](feature-specs/) | what was planned and approved for each feature and bug, and what came out differently | a feature or bug: earlier plans for the same part |
| [process.md](process.md) | how work moves through this project | nothing: managed by ai-dev-process |

<!-- Add a row with each topic document, for example:
| [runtime.md](runtime.md) | what happens when it runs, step by step | `src/session/**` |
Paths go in backticks, relative to the top of the repository. -->
