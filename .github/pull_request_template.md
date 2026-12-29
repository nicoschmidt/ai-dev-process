## What this changes

<!-- One paragraph. What is different after this pull request, and why? -->

Closes #

Feature spec: <!-- For a feature or bug: its path under docs/feature-specs/, as a
     full link at the branch's last commit, which works when the branch is gone.
     Otherwise delete this line. -->

## How it was verified

<!-- Which tests cover this? What did you check by hand?
     What only the maintainer can check gets a line of its own:
     <criterion>: _to be filled in by the maintainer_ -->

## Documents

<!-- From the index, docs/README.md. "Still holds" names every document that
     `bash kit/common/scripts/process/check-docs.sh --changed` lists, with the
     reason why it did not have to change. -->

Changed:

Still holds:

## Definition of done

<!-- A box that stays empty means something is open. An item that does not
     apply loses its box: "- n/a: <item>". -->

- [ ] `bash tests/run.sh` passes
- [ ] Every changed rule carries its reason (in the rule or `docs/rationale.md`)
- [ ] `CHANGELOG.md` has an entry under `Unreleased` for changes under `kit/`, `templates/` or `plugins/`
- [ ] Nothing project-specific: every rule reads true with the domain removed
- [ ] Affected documentation is updated in this pull request

## Upgrade impact

<!-- MAJOR, MINOR or PATCH, and what a project has to do when it upgrades. -->

## Notes for review
