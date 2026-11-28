# Readr interface for VReader

Branch: `chatgpt/readr-interface`.

This is a presentation refresh of the existing VReader app, based on Readr's
implemented Marginalia design. It keeps VReader's reading engines, library,
storage, AI tools, semantic search, OCR, MCP, translation, speech, sources,
permissions and backup paths.

## Design and preservation

- [Design catalog](DESIGN_CATALOG.md): source-backed colors, typography,
  geometry, components, states, responsive behavior and VReader adaptations.
- [Preservation matrix](PRESERVATION_MATRIX.md): existing feature/action
  inventory, protected implementation boundaries and verification checklist.
- [Independent source audit](SOURCE_AUDIT_2026-11-29.md): comparison of all
  954 app Swift files, retained actions/bindings and exact build-only patches.
- [Readr attribution](READR_NOTICE.md): pinned reference and MIT notice.
- [Validation record](VALIDATION.md): evidence, actual results and blockers.

## Scope

The library gains adaptive book grids and an additional sidebar in wide iPad
windows. The original source menu, toolbar actions, native list swipe actions,
collections, tags, series, HebrewBooks, OPDS and book context menus remain.
Reader tools and settings keep their complete options. The AI and translation
surfaces adopt the same paper-and-ink language, with Iris reserved for AI.

All five reading themes and all stored typography/background choices remain.
The refreshed interface adapts around them; there is no data/schema migration.

This remains an isolated interface preview on `chatgpt/readr-interface`; the
default branch has not been merged or changed. The validation record separates
compiled builds, executed tests, visual inspection and unconfigured external
services, with exact source revisions for the evidence.
