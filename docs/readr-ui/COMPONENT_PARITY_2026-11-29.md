# Readr component reconstruction — 29 November 2026

The complete 30 November source inventory and living-master extension are in
[`COMPONENT_CATALOG_2026-11-30.md`](COMPONENT_CATALOG_2026-11-30.md) and
[`MASTER_EXECUTION_2026-11-30.md`](MASTER_EXECUTION_2026-11-30.md). This document
preserves the original corrective checkpoint and its historical evidence;
its candidate identifiers are not the current integrated build identity.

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
| `App/Views/Library/HomeView.swift` | 24pt semibold serif Home header; 36pt inset on phone and iPad; 17pt section headings; horizontal shelves; 150pt cards with24pt gaps; Continue pill. | Home uses existing `lastOpenedAt`/`lastReadAt` and unchanged finished/progress state; Recently Added uses actual `addedAt`. Book taps retain `openBook` and its local-file/download gate. Home gutters differ from the compact20pt All Books/Results grid. |
| `App/Views/Library/LibrarySupport.swift` | Gear13pt; Import12pt semibold,13pt horizontal/6pt vertical padding,8pt border radius; two-line reserved title13pt serif and one-line author11pt;2pt progress hairline. | In-content `LibraryNavBar`, `ReadrBookCaption`, `ReadrBookProgress`. Original Settings/Import callbacks remain direct. Extra VReader commands use a native overflow with existing identifiers and actions. Hit targets remain44pt. |
| `App/Views/Library/LibraryGridView.swift` | Header24pt; grid min140/max200 compact, min158/max220 regular;20/26pt horizontal gaps;30pt row gap;20/36pt horizontal inset. | Grid uses the same sizing with an accessibility-size adaptation. VReader sort enum/persistence, list view/native swipe delete, Info/Share/Set Cover/Remove Cover/Add to Collection/Delete remain. |
| `App/Views/BookCoverView.swift` + `App/Design/Theme.swift` | One flat jacket:26×2 top rule,15.5pt top-leading serif title, uppercase9.5pt author/tracking1.24,14pt inset. Six FNV-1a title-keyed colors. Real art retains aspect ratio in bottom-aligned2:3 slots;6pt radius; shadow black.16/radius10/y6. | `BookCoverArtView`, `ReadrCoverPlaceholder`; no decorative style variants in library/catalog fallback. CustomCoverStore, cover picker, book identity and stored legacy style types remain unchanged. Tiny thumbnail optical scaling is presentation-only. |
| `App/Views/Notes/LibraryNotesView.swift` | Actual annotated-book picker plus per-book review; wide side picker / compact horizontal strip. | `ReadrLibraryNotesView` reads existing highlight/annotation APIs and reuses per-book `HighlightsSheet`. Default-preserving edit callbacks open the existing editors directly; awaited save retains drafts on failure. The lazy badge invalidates on actual annotation/book deletion events. Bookmarks remain in their existing Contents route. |
| `App/Views/ReaderView.swift` toolbar | Native leading Back/Contents/Bookmark and trailing Find/Aa/Listen/Ask/Highlights groups when the actual detail is regular and >=700pt. Compact adaptations use native bottom tools. | `ReaderTopChrome: ToolbarContent`. VReader Search/Display/AI/Notes/More/Bookmark notifications and callbacks are retained. Extra catalog-save and bilingual actions stay available. The system owns toolbar anchoring/window-control avoidance. |
| `ReaderView.scrollFooter` and progress track | Slim progress line and quiet position/time, separate from action groups. | `ReaderBottomChrome` and `ReaderScrubber` retain each format's progress binding, snapping, onSeek and persisted metrics readout. Normal text uses a horizontal progress strip; accessibility sizes stack it. Native bottom-bar separation must be confirmed at runtime. |
| `App/Views/Reader/AppearancePopover.swift` | Anchored Aa popover,320pt iPad width, adaptive iPhone sheet;17pt serif title; A/A,18pt theme dots/24pt selected rings, bordered font menu. | Same `ReaderSettingsPanel` store/per-book/capability inputs presented from the native Display button. `ReadrAppearanceControls` / `TypefacePillToggle` implement those actual components while retaining all five VReader themes, original font limits/sliders, spacing/layout/background/CJK/Chinese/per-book controls. Additional controls scroll in the iPad panel and phone medium/large sheet. |
| `App/Views/Reader/ContentsPopover.swift` | Native toolbar-anchored popover;300pt width, measured content height capped420; small tracked heading,14.5pt serif rows,14pt indentation per hierarchy level. | `ReadrContentsPanelPresentation` / `TOCSheet.readrPanel`: original initial tab, counts, pinned filter/current chapter, bookmarks, metadata and locators stay available. A420pt scrolling panel accommodates VReader's extra controls; accessibility sizes enlarge the panel. Compact layouts retain medium/large native sheets. |
| `App/Views/Reader/ReaderSearchPopover.swift` | Native Find-button popover; minimum320/ideal360pt width, minimum320/ideal400pt height; paper8-radius field,10.5pt context labels,12.5pt serif snippets, flat rows and hairlines. | `ReadrSearchPanelPresentation` and the existing Search views. Same query/FTS5/debounce/grouping/result order/match renderer/pagination/errors. Original Clear/Cancel and44pt actions remain; groups render without rounded cards or decorative chevrons. |
| Reader Highlights / Ask inspector | Single inspector, min280/ideal340/max480; tab strip; regular trailing column, compact system adaptation. | `ReaderContainerView+ReadrInspector` adapts existing annotation and AI route state. Original AI models/context/consent/providers/Summary/Translate/Chat are retained. Contents keeps its deferred-search dismissal contract. AI close/reopen and initial translation reset require runtime checks. |
| `App/Settings/ProviderSettingsView.swift` | One navigation container, uppercase section labels,20pt inset,560pt max column,15pt card padding,12pt radius/border, paper fields and quiet pill actions. | `SettingsView`, `ReadrSettingsCard`, provider list/editor and unboxed Settings glyphs. No outer duplicate header. Existing provider editor draft/test/save/activate/delete callbacks and all original settings destinations remain. |
| `App/Design/SheetHeader.swift` | Principal iris star + caption2 semibold uppercase heading,tracking1.5; native Done. | `AIReaderPanel` owns one `NavigationStack`; provider row stays beneath its toolbar so it cannot displace Done. Original three tab bodies, share route, lifecycle and debug context are retained. |
| `App/Ask/AskPanelView.swift` inspector body | Slim leading AI caption header with a lower hairline; sheet-only native principal title. | `AIReaderPanel.isEmbeddedInInspector` hides only its own native bar and adds a slim header with the original working Close action. One stable stack/body keeps selected mode, chat draft and provider state through width changes; all three VReader modes remain. |
| `App/Views/Notes/AnnotationListView.swift` card body | Quotation first; continuous3pt colored spine; optional note; locator and explicit underlined Show in book below. | `HighlightCardV3`, `StandaloneNoteCard`, `ReadrAnnotationCardFooter`. Existing locator/date/color/kind and action menus move to the footer. The new visible jump affordance calls the existing guarded action, is disabled during guarded states and omitted for delete/error body overrides. Original taps/edit/recolor/delete state remain. |
| VReader-only catalog source navigation | Native split sidebar remains present while a source reader is open. | Optional browser callbacks move only the completed-open presentation into a stable `ReadrCatalogReaderRoute` on the original root NavigationPath. The destination is the unchanged `CatalogTransientReaderView`, preserving Save-to-Library and unsaved-close cleanup. Standalone browser callers retain their default local route. |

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
- Both Contents-to-Search escape actions on phone and iPad: a real no-TOC book
  and a real filtered no-match state, followed by a successful document search.
  The compact sheet uses `onDismiss`; the regular popover observer waits for
  real disappearance and UIKit transition completion. Reader unmount cancels
  late presentation, and the pending request is consumed before showing Search.

No current runtime pass or visual-completion claim is made by this document.

## Candidate and publication status

The first component candidate is local commit `7a4478f6e20b603db918e86594604a22fd55f2a7`,
tree `a9405305e9ab08ede30d489fd88333e95381fe95`, version3.67.8(1050).
Its52 changed files are confined to UI/tests plus the two version values.
The source owners and independent reviewer found no Models/Services/ViewModels/App changes.
Follow-up source-navigation, empty-state and badge fixes are tracked separately.

Public GitHub publication was rejected by automatic approval review even after
account ownership and the exact UI-only payload were verified. It remains
blocked pending explicit authorization for that public destination. A61382-byte
Git bundle, SHA256 `926f14037227ff46c164a4368ccc8321de7cb83c820f7a2f2ddcdc63ee67e97c`,
was successfully transferred to the user's explicitly authorized private Oracle
host for SSH delivery to the Mac. No alternative public upload is used.

The original pinned Readr build passed its original screenshot walk once on
iPhone17Pro and once on iPadAir11(M3), runtime27.2, with15 and14 named PNGs
respectively. Required Home/reader/Appearance/Notes/AI/Settings attachments exist.
These reference results do not constitute VReader candidate acceptance.

Follow-up `f3c1a1d7` fixes stable catalog navigation, Home gutters/script-aware
cover authors and the native Settings title. It also adds a three-line opt-in
hook plus one fully DEBUG-only annotation fixture helper, through existing
persistence APIs. Models, Services, ViewModels and `VReaderApp.swift` remain
byte-identical to the corrective baseline. Follow-up `148dda33` fixes the
appearance stepper's `CGFloat` binding and duplicated footer inset, and includes
the reviewed real-record Notes/export test harness. These are private build
candidates, not accepted runtime releases.

Reference landscape attempt02 completed its test but produced cropped images;
attempt03 completed UI execution but failed to save its xcresult under disk
pressure. Both are retained diagnostics and excluded from visual acceptance.
The29 verified portrait originals remain usable comparison evidence. A passing
test count alone never certifies that a named attachment shows its intended UI.
