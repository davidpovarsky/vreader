# Project Board

This is a living working-memory document for this repository.
It is intentionally lightweight. Humans and coding agents should update it when useful discoveries, ideas, plans, optimizations, problems, or follow-up work arise during normal development.
Do not turn this into a duplicate issue tracker or a dump of temporary thoughts.

## Inbox

Quick captures that still need classification.

## Ideas & Opportunities

Potential improvements, features, optimizations, or architectural ideas.

## Discoveries & Tips

Useful technical discoveries, undocumented behavior, shortcuts, implementation tricks, platform behavior, or reusable knowledge discovered while working.

- 2026-11-27: The Readr interface branch can restyle VReader through existing
  library/chrome/sheet components. `ReadrDesign` and `ReadrPalette` isolate
  appearance from the five persisted reading themes and engine mappings.
  See `docs/readr-ui/` for the reference catalog and preservation audit.

## Experiments / Investigations

Things worth testing or researching before deciding whether to implement them.

## Open Questions

Important unresolved questions or uncertainties.

- Readr interface runtime gate: GitHub Actions is disabled on this fork and
  the new Mac build server is not visible in the connected host inventory.
  Re-enable Actions or connect the actual Mac, then run the prepared branch
  verification. Source review does not substitute for rendered UI checks.

## Planned / Todo

Concrete work that is worth doing but is not part of the current task.

Use Markdown checkboxes where useful:

- [ ] Example item

## Done

Completed items that are still useful to retain because they document an important decision, discovery, or implementation.

Example:

- [x] Example improvement
  - Implemented: YYYY-MM-DD
  - Commit/PR: ...
  - Notes: ...

## Archive

Older completed/superseded items that still have historical value.
