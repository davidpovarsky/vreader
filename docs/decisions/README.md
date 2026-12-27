# Architecture Decision Records (ADRs)

Durable, forward-looking decisions a future agent or contributor reads to
understand *why* the project is shaped the way it is — distinct from the live
trackers (`docs/bugs.md`, `docs/features.md`) and from `docs/architecture.md`
(which describes the *current* codebase, not future direction).

One file per decision, `NNNN-<slug>.md`, append-only (supersede with a new ADR
rather than rewriting history).

| ADR | Decision |
|---|---|
| [0001](0001-android-port-strategy.md) | Android port — native app, monorepo (`android/` sibling), shared-identity conformance lane |
| [0002](0002-hanlin-only-assistant.md) | Hanlin is the only assistant, in its own host, without a consent screen |
| [0003](0003-pdf-bars-float-over-the-page.md) | Reader bars float as glass over PDF pages and scrolling books |
| [0004](0004-backup-folder-asufot.md) | The WebDAV backup folder is `Asufot/`; `VReader/` stays readable and untouched |
| [0005](0005-two-reading-interfaces.md) | Two reading interfaces, Asufot and Yuedu, chosen in the settings |
| [0006](0006-the-opening.md) | The opening: a pile of pages that opens into a book, on a full launch only |
