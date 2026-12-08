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
- 2026-11-29: Readr's iOS component hierarchy uses native split navigation,
  toolbar groups and anchored popovers; its macOS custom sidebar is not an iOS
  implementation template. Source labels can differ from the user's supplied
  screenshots. The evidence priority and explicit adaptations are recorded in
  `docs/readr-ui/COMPONENT_PARITY_2026-11-29.md`.

- 2026-12-08: A stable PDFView identity, page and zoom do not prove a stable
  within-page viewport. Native acceptance compares a real source-page link
  rectangle through thumbnail and size changes. Memory diagnostics must count
  the production `ReadrPDFViewportView` subclass as well as exact PDFKit classes.
  See the native viewport section in `docs/architecture.md`.

- 2026-12-08: PDFDestination page-space values alone did not preserve a
  measured link position across a native resize. Use separate page/view
  geometry anchors; retain ReadingSession navigation semantics. The first
  matched verification keeps the original geometry and UI test bytes, because
  adding diagnostic coordinate getters can itself request PDFKit layout.
  Source6ca native failures remain recorded: 51/53 methods, 66/68 invocations,
  and the actual viewport UI 0/1. The coordinate correction is pending native
  acceptance, and the weak-lifetime failure remains independently open.

## Experiments / Investigations

Things worth testing or researching before deciding whether to implement them.

## Open Questions

Important unresolved questions or uncertainties.

- Corrective Readr UI acceptance is still pending. Historical512-test results
  belong to the rejected layout. Use fresh source-linked builds, native UI
  interaction results and directly reviewed screenshots for the correction.

## Planned / Todo

Concrete work that is worth doing but is not part of the current task.

Use Markdown checkboxes where useful:

- [ ] Example item

## Done

Completed items that are still useful to retain because they document an important decision, discovery, or implementation.

- [x] Mac build access recovered through the authorized Oracle host's existing
  `mac-builder` SSH connection; a separate Mac connector inventory entry is
  unnecessary. One agent owns builds and each simulator, preventing test/UI
  contention. Private Git bundles support the same lane while public source
  publication awaits destination-specific approval.

Example:

- [x] Example improvement
  - Implemented: YYYY-MM-DD
  - Commit/PR: ...
  - Notes: ...

## Archive

Older completed/superseded items that still have historical value.

## PDF strip restoration — diagnostic follow-up

- Closed whole82d viewport UI remains **0/1**. Strip collapse retained the link point; restoration displaced it by (−246.5, +203). Same PDFView/document/page/scale/bounds do not establish preservation of the within-page position.
- Additive mounted native strip unit: source frozen, **not compiled or run at this packet's cutoff**. Existing geometry and ownership assertions are preserved.
- Optional DEBUG trace v003: source frozen, **not compiled or run at this packet's cutoff**. Use the unchanged viewport UI selector with the explicit app environment flag; report any result as instrumented.
- Next evidence needed: ordered layout/assignment/offset records spanning restoration, actual link/page assertions, and a separate uninstrumented acceptance after any justified product correction. Native thumbnail tap behavior remains covered by its existing dedicated lifecycle UI gate.
- Three isolated old53e ownership controls, combined82d weak failure, original 1357/1360 and 19/21 results remain separate. No prior failure is converted to a pass.
- The newly closed six-close82d case was reported by root as **0/1 before graph capture**, with an All Books navigation failure and one Publishing warning; this addendum has not independently read that case and grants no memory acceptance.
