# Readr component reconstruction — 29 November 2026

**Status: IMPLEMENTATION IN PROGRESS. Runtime comparison pending.**

This corrective work addresses the rejected layout/navigation interpretation.
The previous theme/token delivery is historical; its test passes did not prove
component parity with Readr. The reference source is `readr-ai/readr` at
`acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`; VReader starts at
`6ed653de8c05f3a8f97424c7d7726f2c3555c8d4` in a separate clean worktree.

## Supplied originals actually inspected

| Original filename | Application | Visible evidence |
| --- | --- | --- |
| `IMG_0910.png` | VReader | HebrewBooks behind nested Settings / AI Providers chrome and a large blank provider sheet. |
| `IMG_0911.jpeg` | Readr | Native source-list sidebar retained beside reader; grouped top controls, centered small title and slim progress footer. |
| `IMG_0912.jpeg` | Readr | Home heading with gear/Import; Continue Reading and Recently Added horizontal shelves; simple flat jackets. |
| `IMG_0913.jpeg` | VReader | Empty Library with separate broad toolbar and heading, no visible source-list sidebar. |
| `IMG_0914.jpeg` | VReader | HebrewBooks grid with several decorative cover families and no Home/source-list structure. |
| `IMG_0915.jpeg` | VReader | PDF with broad custom top row and four-action bottom bar. |

These are filename references to the supplied local originals, not newly
published images. Only 0911 and 0912 are Readr references.

## Source-to-adapter map

| Readr source component | Exact source structure | VReader presentation adapter / preserved contract |
| --- | --- | --- |
| `App/Views/Library/LibraryShellView.swift` | Native `NavigationSplitView`; iOS `List(selection:)`; selection starts Home; reader pushes inside the detail `NavigationStack`. | `LibraryView`, `ReadrLibrarySidebar`: one original `NavigationPath` and `LibraryBookItem` destination. `LibraryViewObservers` and `LibraryViewSheets` stay on a stable ancestor. Resizing/sidebar selection must not recreate the reader or cached general-chat VM. |
| Same sidebar | Home; Library: All Books, Ebooks, PDFs, Finished; Highlights; provider footer. iOS uses tagged labels, not the macOS custom button list. | Home; All Books, Books, PDFs, Finished; Highlights & Notes. Existing HebrewBooks, OPDS catalogs, collections, tags/series management and AI remain reachable as native source-list extensions. |
| `App/Views/Library/HomeView.swift` | 24pt semibold serif Home header; 36pt regular inset; 17pt section headings; horizontal shelves; 150pt cards with24pt gaps; Continue pill. | Home uses existing `lastOpenedAt`/`lastReadAt` and unchanged finished/progress state; Recently Added uses actual `addedAt`. Book taps retain `openBook` and its local-file/download gate. |
| `App/Views/Library/LibrarySupport.swift` | Gear13pt; Import12pt semibold,13pt horizontal/6pt vertical padding,8pt border radius; two-line reserved title13pt serif and one-line author11pt;2pt progress hairline. | In-content `LibraryNavBar`, `ReadrBookCaption`, `ReadrBookProgress`. Original Settings/Import callbacks remain direct. Extra VReader commands use a native overflow with existing identifiers and actions. Hit targets remain44pt. |
| `App/Views/Library/LibraryGridView.swift` | Header24pt; grid min140/max200 compact, min158/max220 regular;20/26pt horizontal gaps;30pt row gap;20/36pt horizontal inset. | Grid uses the same sizing with an accessibility-size adaptation. VReader sort enum/persistence, list view/native swipe delete, Info/Share/Set Cover/Remove Cover/Add to Collection/Delete remain. |
| `App/Views/BookCoverView.swift` + `App/Design/Theme.swift` | One flat jacket:26×2 top rule,15.5pt top-leading serif title, uppercase9.5pt author/tracking1.24,14pt inset. Six FNV-1a title-keyed colors. Real art retains aspect ratio in bottom-aligned2:3 slots;6pt radius; shadow black.16/radius10/y6. | `BookCoverArtView`, `ReadrCoverPlaceholder`; no decorative style variants in library/catalog fallback. CustomCoverStore, cover picker, book identity and stored legacy style types remain unchanged. Tiny thumbnail optical scaling is presentation-only. |
| `App/Views/Notes/LibraryNotesView.swift` | Actual annotated-book picker plus per-book review; wide side picker / compact horizontal strip. | `ReadrLibraryNotesView` will read existing highlight/annotation APIs and reuse existing per-book `HighlightsSheet` actions; no fabricated count, empty placeholder pretending to be notes, or new persistence engine. |
| Reader controls | Native toolbar groups, centered title, sidebar available while reading; slim progress/footer. | Root-owned reader presentation. Original ReaderContainer initializer, engine contracts and tested own-window safe-area handling remain. |

## Version differences and explicit decisions

The pinned source says **Ebooks**, **Highlights**, and **Not started yet**.
The supplied Readr screenshots say **Books**, **Highlights & Notes**, and
**Recently Added**. This implementation uses the screenshot labels as directed,
with Recently Added ordered by existing import timestamps. This distinction is
not hidden as an exact textual match to the newer upstream commit.

Additional VReader-only features extend the same native sidebar or overflow;
they are not removed to make a screenshot look simpler. The library remains
VReader-branded, and supports all existing formats rather than Readr's format set.

## Required actual comparison states

- iPad Home with sidebar visible, Continue Reading after a real open/back,
  Recently Added, plain jacket, custom jacket and provider footer.
- iPhone Home, native source-list collapse/back, All Books grid/list, query,
  every original overflow action and per-book context/swipe action.
- Wide/portrait/narrow/resized library and reader; sidebar remains available
  beside the reader where space permits; source state survives push/back.
- HebrewBooks and an existing OPDS source with unchanged open/save/download
  behavior and the shared flat covers/captions.
- Real Highlights & Notes with annotated book selection and existing edit,
  delete, export and navigation behavior.
- Actual Dark, Hebrew/RTL, XXXL and AX5, including native sidebar/header controls.
- Reader top groups/slim footer, Settings/provider surfaces and all formats,
  as coordinated with their owners.

No current runtime pass or visual-completion claim is made by this document.
