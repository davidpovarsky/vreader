# Changes

## 2026-12-27

### Asufot Hebrew PDF reading order, selection and search

- **Before** — Independently placed Hebrew words could arrive reversed, joined or broken across lines and columns. Native drags omitted words. A matching quote could pass navigation without a position check. Indexing and normalized searches processed the book on the main actor.
- **Now** — Word, column and footnote detection preserve native spacing on ambiguous pages, keep paired punctuation and years together, and isolate unreadable lines. Logical UTF-16 maps to native ranges and rectangles. Saved anchors recover boundary whitespace from the quote. Legacy quotes resolve on the original page before conversion. Live and indexed snippets respect section boundaries and indexed hits cannot cross them.
- **Now** — Search and interactive preparation reuse byte-budgeted geometry and text caches. PDFKit capture suspends between slices and revalidates the document. A worker assembles pages and processes searches. Drag preparation derives the stationary endpoint from the prior native selection. Added words/visual fixtures, generated layouts, mapping, cancellation and PDFKit regressions.
- **Why** — Text order, glyph bounds and find ranges can disagree. Touching boxes and repeated kerning alone do not disprove the native text. A verified quote alone cannot prove its position.
- **Do not break** — Preserve byte-identical good pages, blank page numbers, native multi-page actions, permissions, legacy highlight and note locations, uncapped search and independent paint. Ship the reader preparation, reflow mapping and handle wiring together. These view edits and iPad paint and latency verification remain pending.

## 2026-12-26

### Hanlin read delivery

- **Before** — Hanlin `71a49a32` needed a hand-pasted patch for the final read delivery check.
- **Now** — The locked SDK includes `HanlinApplicationReadDeliveryAuthority`.
- **Why** — A fresh checkout can build without editing SDK sources.
- **Do not break** — Keep `NavonReaderTools` conforming to the protocol and recheck access before delivering a read.

### GitHub build inputs

- **Before** — iTorahDiagnosticsKit came from `ssh://development-server`.
- **Now** — The project and lock use GitHub HTTPS at the same revision. The README explains setup and a test checks package sources and the Hanlin pin.
- **Why** — A fresh clone should build with GitHub access alone.
- **Do not break** — Keep package locations and pins in sync. The Hanlin pin needs the read delivery check, the main-queue save observer and the published document check. The installer needs Python 3.11. Fail the check if GitHub cannot verify the SDK.

### Asufot opening screen

- **Before** — The working branch had no Asufot opening.
- **Now** — The merged opening shows pages forming a book against the launch colour.
- **Why** — Give Asufot its own opening on a full launch.
- **Do not break** — Preserve direct document and link opening, second windows, Reduce Motion, permission texts, release signing and the libssh2 archive fix.
