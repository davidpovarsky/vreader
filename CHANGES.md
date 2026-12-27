# Changes

## 2026-12-27

### Asufot Hebrew PDF reading order, selection and search

- **Before** — Independently placed Hebrew words could arrive reversed, joined or broken across lines and columns. Native drags omitted words. A matching quote could pass navigation without a position check. Indexing and normalized searches processed the book on the main actor.
- **Now** — A page model maps logical UTF-16 to verified native grapheme selections and rectangles. Search, snippets, reading, narration and annotation lookup use it. The point-based snapshot supplies one column’s excerpt and geometry to existing actions. Reader gesture and reflow-paint wiring remain pending. A worker handles document scans, normalization, digests and results. Added the words/visual generator and geometry, scheduling and PDFKit regressions.
- **Why** — PDFKit’s text order, character bounds and find ranges can disagree on the same page. Physical selection bounds provide a separate position check. The observed iPad paint error still needs native verification.
- **Do not break** — Keep correct page text, blank page numbers, native multi-page selections, legacy highlight anchors, permission and cancellation checks, uncapped results and the separation of search paint from editable selections. Keep live PDFKit objects on the main actor.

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
