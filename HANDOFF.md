# Handoff: Hebrew PDF text (2026-12-27)

**Do not merge this branch.** It exists only to pass on unfinished work. Its product code is `codex/asufot-pdf-text-20261227` at `e448a42435521e02000c3cca64a7eaf4b8b1af5e`, unchanged. Only this file and `handoff/` are added.

## Files

- `handoff/ui.patch`: view edits in nine files. Fits `e448a424`. **Unfinished**, see step 1. The branch must not ship without it.
- `handoff/ui-handoff.md`: what each view edit does and why.
- `handoff/dump-glyphs.swift`: `swift dump-glyphs.swift <file.pdf> <page from 1> <new-output.json>`. It masks the letters unless `--with-text` is given. Never commit a dump that holds text from a real book.

## State

- 168 Linux tests pass (112 geometry, 56 search and index), including two dumps from macOS PDFKit.
- Nothing here was compiled with the Apple SDK. iOS PDFKit, painting on the iPad and real book pages are unchecked.
- The last independent review was of `59c0d84e` and proved four regressions: letter-spaced words split, contents pages separated from their page numbers, unequal columns mixed, unrelated separators changed. `e448a424` fixes them according to its author. **That fix has not been reviewed independently.**
- The cause of one wrong highlight reported on page 22 of a book is not proven.

## Remaining, in order

1. Fix the comparison in `ReadrPDFSelectionObserver` inside `ui.patch`. The mapped range is kept only if `selection === expected`, where `expected` is a weak reference. If `PDFView.currentSelection` returns a new object on each read, this always fails and the menu silently uses PDFKit's original text. PDFKit can also change one selection object in place, which identity does not notice. This was found by reading, not by running.
   - Remember a `ReadrPDFInteractionState.NativeSelection` (page and ranges) when the wait starts, and compare it by value with the current selection afterwards.
   - Log it when a mapped range existed but the original text was used.
   - Keep the comparison in the model file, so that it can be tested on Linux.
   - The other identity checks in the patch compare documents, views and pages. `native.pages.first === page` and `page === view.page(for:nearest:)` need a check on the simulator.
2. Independent review of `e448a424` and the new patch.
3. Compile and test with the Apple SDK, apply the patch, then drag, copy, search and highlight on an iPad simulator.
4. Merge only with the owner's approval.
