# VReader Architecture

## Overview

VReader is an iOS e-book reader built with SwiftUI + SwiftData. It supports TXT, EPUB, AZW3/MOBI, PDF, and Markdown formats, each rendered by a format-specific native host (UIKit/WebView bridges) selected internally by `ReaderEngine` (feature #54). AZW3/MOBI is rendered via Foliate-js inside a WKWebView. **Feature #42 Phase 2 (`kindleConvertOnImport`, default ON since the G2 flip 2026-06-02):** NEW AZW3/MOBI/KF8/PRC imports are converted to a first-class EPUB at import time (via the vendored libmobi MOBI→EPUB converter) and render via the default Readium EPUB engine; already-imported native `.azw3` books are unchanged and keep rendering via Foliate, and a user can revert via the persisted `kindleConvertOnImport` override OFF. The `UnifiedTextRenderer` (TextKit 2 reflow) stack is retained in the codebase but no longer wired into the reader dispatch.

## System Diagram

```
┌──────────────────────────────────────────────────────┐
│                    VReaderApp                         │
│  SwiftData SchemaV10 · PersistenceActor · BookImporter│
└─────────────────────┬────────────────────────────────┘
                      │
          ┌───────────┴───────────┐
          │                       │
    ┌─────▼──────────┐    ┌──────▼──────────────────┐
    │  LibraryView    │    │  ReaderContainerView     │
    │  LibraryViewModel│   │  (format dispatcher)     │
    │  PreferenceStore │   │  ReaderTopChrome (native toolbar)│
    └─────────────────┘   └──────┬───────────────────┘
                                 │
        ┌────────┬───────────┬───┴────┬─────────┐
        │        │           │        │         │
    ┌───▼──┐ ┌──▼───┐  ┌───▼──┐ ┌──▼───┐ ┌────▼─────┐
    │ TXT  │ │ EPUB │  │ PDF  │ │  MD  │ │  AZW3 /  │
    │Bridge│ │Bridge│  │Bridge│ │Bridge│ │  MOBI    │
    └──────┘ └──────┘  └──────┘ └──────┘ └──────────┘
    UITextView WKWebView PDFKit  UITextView WKWebView
                                            (Foliate-js)
```

## Layers

### Search normalization cache version (1 December 2026)

Search keys explicitly remove Hebrew nonspacing vowel/cantillation marks while
raw source text and UTF-16 token spans remain unchanged. `normalization_version`
in the derived search metadata is independent of the existing TXT-only
`decode_version`. Reader setup refreshes obsolete normalization for every book
format. AI library/current-book search eligibility rejects obsolete normalized
indexes until that refresh; the existing TXT/MD offset and decode gates remain.
No library, annotation, book fingerprint or source-document schema changes.

### Readr interface correction (`chatgpt/readr-component-correction`, 2026-11-29)

The interface branch reconstructs Readr's implemented component hierarchy while
retaining the existing VReader application and its reader/service/persistence
contracts. The original theme-only interpretation was rejected; its functional
results are historical. The corrective source-to-component mapping is in
[`readr-ui/COMPONENT_PARITY_2026-11-29.md`](readr-ui/COMPONENT_PARITY_2026-11-29.md).

- `LibraryView` owns the native split view and one reader path. Its sidebar and
  [Yuedu tabs](third-party/Yuedu-root-tabs.md) use the same destination. Only
  the active library detail binds that path. The tab bar hides during reading.
  Sources opens live catalogs and Nook's article workspace. Settings and
  Search use the existing VReader settings stack and library query.
  Files presentation belongs to the outer shell across size-class changes.
  Existing library sheet/observer adapters, downloads and source selections
  remain the behavioral owners. Home adds presentation shelves over the same
  existing book records; no persisted schema or sort preference is replaced.
- `ReadrCoverPlaceholder` and book captions adapt Readr's flat jacket and shelf
  typography. Custom covers, cover replacement and book identity are retained.
- `ReaderTopChrome` is native `ToolbarContent`: wide detail columns carry
  navigation and tools above; columns below700pt use Readr's compact arrangement.
  All original identifiers and notification routes remain. The More view is
  presented by the actual native toolbar anchor and retains all capability-gated
  actions, bilingual controls and existing state owners.
- `ReaderBottomChrome` remains inside each format host with the same seek,
  position-label and per-book metrics bindings. It now renders a slim progress
  footer; action buttons moved to the native toolbar, rather than being removed.
  The presentation-only `readrNativeBottomBarVisible` environment value uses
  the same visibility predicate as the native bottom bar. It suppresses only
  duplicated home-indicator padding when that bar already owns the safe area;
  the standalone/wide footer keeps its existing window inset fallback.
- The PDF host passes the reader's toolbar visibility to the native thumbnail
  strip. Content taps, More dismissal, and accessibility actions share the
  same visibility state.
- `ReadrReaderPanelPresentation` attaches the unchanged Search and Contents
  views to their actual toolbar buttons. Regular layouts use native popovers;
  compact layouts retain native sheets and their real `onDismiss` callback.
  `AnnotationsSheetRoute` still owns the Contents initial tab. Search keeps
  its existing coordinator, indexing, FTS5 results and locator callbacks.
  `TOCSheet.PresentationStyle.readrPanel` changes only the compact panel chrome.
- Contents-to-Search handoff stays in stable reader presentation state. The
  native popover uses `ReadrPopoverDismissalObserver`, a small noninteractive
  UIKit child controller which observes actual disappearance and transition
  completion without taking over the presentation delegate. Its once-only
  callback drains the pending request only while the reader remains mounted.
  No guessed animation duration or binding-change-only completion is used.
- Notes and AI share a single native inspector with the existing route state
  and coordinator. Switching inspector tabs does not replace the chat model.
  The AI side is the original Hanlin conversation, or Hanlin's own provider
  panel while no model is ready. Annotation cards move metadata/actions beneath the
  content; the explicit Show in book affordance calls the same guarded locator
  callback and cannot navigate during a delete/error body override.
  Catalog-opened readers use the original `CatalogTransientReaderView` on a
  stable root navigation route, preserving save and unsaved-close cleanup.
- Appearance uses Readr's serif size stepper, theme dots and typeface menu while
  keeping all five themes, the original slider ranges and advanced controls.
  Settings owns a single native navigation stack and Readr's content/card layout.
- `ReadrDesign`, `ReadrPalette` and scaled typography continue to adapt interface
  colors without changing renderer page colors, stored preferences or theme IDs.
  Data models, engine dispatch and service logic are unchanged by this correction.
- Build/regression evidence and visual comparison are separate acceptance gates.
  The Mac validation lane owns simulators exclusively and captures the pinned
  reference and candidate independently before the new IPA can be delivered.
  The opt-in `--seed-readr-annotations` DEBUG fixture creates genuine records
  through the existing persistence APIs for UI editing/export/deletion checks.
  Release validation excludes its flag and synthetic text. The two DEBUG-only
  seeder changes do not alter ordinary seeding or the application entry point.

The corrected source is currently built privately through the user's Oracle
host and `mac-builder` SSH connection. The public interface branch remains at
its documentation checkpoint until destination-specific publication approval.

Older visual-identity-v2 descriptions below document the retained components
and contracts; this section and the Readr catalog supersede their appearance
values on this preview branch.

### Readr living master additions (`chatgpt/readr-master-20261130`, 2026-11-30)

The living master extends the component correction with reader behavior. Its
complete source inventory is
[`COMPONENT_CATALOG_2026-11-30.md`](readr-ui/COMPONENT_CATALOG_2026-11-30.md):
59 App Swift files and 78 ReadrKit Swift files at the same pinned reference.
The per-file hashes and explicit adaptation/retention decisions are recorded
separately from runtime acceptance in the accompanying JSON inventory. The
execution ledger records source identity, compiler adapters and actual tests;
an implemented row is not an accepted visual comparison.

- **Live PDF boundary.** `ReadrPDFViewConnection` retains the existing bridge's
  view and document weakly. A generation and document identity invalidate
  stale panels without opening another `PDFDocument`. `ReadrPDFCapabilities`
  distinguishes unlocking, copying, accessibility reading and commenting.
  Native thumbnails are a horizontal 44 pt `PDFThumbnailView` on a floating
  glass capsule (decision 0003); their stored toggle, the page number
  capsule below the top bar and the original optional metrics share
  the same canonical page and native zoom.
- **PDF text and navigation.** `ReadrPDFPageGeometry` samples literal PDFKit
  selection bounds on the main actor. `ReadrPDFReadingOrder` groups graphemes
  by baseline, recurring gutter and word gaps. `ReadrPDFPageAssembly` keeps the
  original string unless Hebrew runs contradict their physical order, a native
  break splits one baseline or other word gaps corroborate missing spacing.
  Damaged lines keep their native text and physical column. `ReadrPDFPageText`
  tracks logical UTF-16, native ranges and rectangles independently of text
  equality. Section starts travel with page text even when newlines stay native.
  `ReadrPDFPageSource` retains the prepared model for the active projection
  and hashes the logical text. Navigation checks the quote,
  digest, page, range and selection position before returning a PDFSelection.
  Saved annotations retain normalized anchors. Geometry and quote together
  restore whitespace at the selection edges. Legacy quote and context lookup
  runs on native text before mapping the identified occurrence. A missing
  glyph in any saved native fragment vetoes conversion of the entire anchor.
  Native outline targets also retain document identity, destination point and zoom. Displayed actionable
  native links retain their touch before the reader's tap-zone recognizer begins,
  so PDFKit navigation cannot also dispatch a reader page turn.
  `ReadrPDFReadingSession`
  uses the existing TextKit bridge and paginator with page-local source anchors;
  original PDF page locators, bookmarks and persisted highlights keep their
  existing owners. A device-local resume sidecar stores only fingerprint/page/
  digest/offset and is subordinate to the canonical saved page. Blank/scanned
  pages stay in the sequence and offer Original pages without starting OCR.
  Saved PDF highlight navigation carries the unchanged record's fingerprint,
  page, normalized geometry and full literal quote. The live document must
  validate all of them before an actual native range supplies the destination;
  repeated quotes never select an arbitrary occurrence. Invalid attempted
  geometry produces an explicit page-level result. Notes without saved geometry
  keep the existing unique-quote fallback, and other formats keep Locator-only
  navigation. A DEBUG-only, noninteractive accessibility witness reads the live
  view/document identity, page, scale, window frame and link rectangles for
  native acceptance; it cannot mutate the reader or create another PDF view.
- **PDF panels and indexing.** `ReadrPDFSearchIndexSession` extracts from the
  connected permission-checked document and serializes persistent FTS index
  replacement. `ReadrPDFPageScan` owns the page loop, ordering, hashing,
  matching and snippets. Only value data crosses the actor boundary. Native
  extraction yields after 64 graphemes or a 3 ms slice and rechecks access
  on resumption. The model and text caches use estimated byte budgets of 12
  and 8 MiB respectively. Interactive callers use `ReadrPDFPreparation` before
  synchronous resolution. Drag preparation also slices native range assembly.
  `ReadrPDFInteractionState` checks pending selection ranges, producer tokens
  and page turns during activation. The live search digest includes UTF-16
  section starts. SQLite stores these in `source_texts.section_breaks` beside
  the unchanged source text. A null value on an old PDF requests reindexing.
  Tokenization, live matching and snippet windows respect those boundaries.
  Literal search retains PDFKit find ownership and scans logical text for
  phrases that span disordered runs. Existing FTS pagination remains; there is no 200-result cap.
  PDF search debounces 250 ms, Return submits the current field, and cancellation
  invalidates outstanding results. Other formats keep their prior behavior.
  `ReadrPDFContentsPanel` combines real outline destinations with the existing
  bookmarks view model, counts, current-entry filters, retry and navigation.
  Regular PDF Search uses a 360×420 native popover, enlarged for accessibility.
- **Selection and note ownership.** The shared create/edit components retain
  VReader's Copy/Note/Ask/Listen/colors/Translate/Define, metadata, share and
  removal actions. Text, PDF and EPUB adapters keep native source ranges,
  PDF geometry or CFI; selection request tokens revoke obsolete cards and
  asynchronous actions. `ReadrReaderEventTarget` routes selection/highlight
  reader actions by the originating reader token. More/Bilingual commands and
  translation-settings/retranslate handoffs also require their original session. Position broadcasts require
  both that token and the document fingerprint. Bound readers reject unscoped
  actions; nil/nil remains only for isolated legacy/test callers. The
  `readrAnnotationTheme` environment value and `ReadrNoteEditorSurface` share
  presentation across the existing note drafts, validation and persistence.
  `ReadrNoteDraftSession` captures the original source, locator, anchor and
  presentation identity. A failed save keeps the literal draft and its error;
  retry reuses any committed annotation/highlight identity. Obsolete asynchronous
  completions cannot close a newer sheet or repaint a replaced reader. Existing
  highlight cards similarly retain their UIKit presentation and note draft while
  a mutation is pending or fails, with disabled duplicate actions and an inline
  error; the existing mutation outcome remains the sole persistence result.
- **Reflow and facing pages.** `ReadrReadingLayout` adapts the existing scroll/
  paged preference plus an additive facing preference. The native TextKit
  navigator keeps an independent exact source anchor across column-count,
  font, size and layout changes. Readium uses its public column preference;
  unsupported or narrow hosts retain the preference while showing one column.
  Large chunked TXT remains on its actual supported scrolling source.
- **Narration.** The existing `TTSService` keeps System and HTTP synthesizers.
  `ReadrNarrationSourceBuilder` reads the registered live document source,
  preserving literal Unicode and truthful PDF/EPUB/TXT/MD provenance. The
  session/provider lease cancels preparation and stops playback when that
  source detaches or is replaced. `ReadrNarrationController` and the owned
  MediaPlayer adapter provide sentence/chapter transport, sleep, interruption
  handling and available voice/rate controls; reader closure stops its session.
  A selection-relative position never becomes a fabricated document offset.
  Kokoro and physical Hebrew/energy results remain an explicit assessment.
  **PDF Listen from here candidate — uncompiled, unrun, not accepted.**
  The Readr action sends a transient, reader-scoped request. The PDF host
  validates its live selection token/snapshot or the saved highlight's matching
  record, quote and anchor, producing a page-local `ReadrPDFTextTarget`.
  The mounted parent checks reader/book ownership, cancels prior preparation
  and playback, then validates document identity and the session's attached
  PDF provider. `ReadrNarrationSourceBuilder.buildPDF` rechecks the page-text
  digest, literal range and exact UTF-16/Character round trip before continuing
  from that position through subsequent pages. Missing/stale position evidence
  in an owned request uses the existing Read aloud error; no repeated-quote
  guess, fabricated global offset or silent excerpt fallback is used.
  Saved-highlight PDF classification comes from its record format even when a
  legacy anchor is missing. More → Read selected text keeps
  `.read`/`.readerReadAloudRequested` and the existing excerpt path. System/HTTP
  engines, permissions and source leases, persisted locators/annotations/settings,
  and other formats are unchanged.
- **Per-book appearance.** The five optional appearance fields, rather than
  JSON-file presence, determine whether appearance is local. Edits stay out of
  global UserDefaults for that reader session. Disabling clears only those five
  fields and restores globals; bilingual and metrics choices share the same
  existing file and survive. CJK spacing round-trips through letterSpacing.
  Failed writes keep the old scope and expose the persistence error.
- **Bilingual and AI boundaries.** Initial bilingual setup stages edits without
  enabling translation, persistence or prefetch until confirmation. Cancel
  restores the prior settings. PDF bilingual/retranslation text comes from the
  already-open, copying-permitted document, and detaching/replacing it revokes
  the source without rewriting the enabled preference. Accessibility-only PDF
  text can serve Reading/Listen, while AI snapshot/chunks/manifests reject it
  before and after awaited extraction. The native AI panel explains the actual
  permission reason and does not offer extraction actions. The semantic library
  indexer checks actual PDF copying rights before cache reuse, removes denied
  derived indexes, and blocks OCR/embedding without changing other formats. Existing AI
  providers, tools, PCC/consent gates,
  MCP/OAuth and migrations are retained. The pinned Hanlin/Article Studio work
  is a separate adapter assessment with rollout/rollback gates, not a linked
  replacement SDK or an already implemented Article Studio feature.

### 1. App Layer (`vreader/App/`)

- `VReaderApp.swift` — SwiftData `ModelContainer` init (SchemaV10), migration plan (V1→…→V9→V10, all lightweight; V9→V10 adds the additive `Book.sourceCanonicalKey: String?` for feature #108's converted-Kindle cross-platform identity). Also runs the feature #109 one-shot `LocatorKeyBackfillMigration` synchronously at launch (flag-gated; recomputes derived locator keys under NFC canonicalization + repairs non-finite locators — a launch backfill, NOT a migration stage, since the transform changes no entity shape). Plus test seeding, error handling. Injects the live `PersistenceActor` into the SwiftUI environment via `\.persistenceActor` so settings sub-screens can construct backup providers without rewriting every parent's signature. Adopts `@UIApplicationDelegateAdaptor(VReaderAppDelegate.self)` for background-URLSession completion-handler delivery (feature #47).
- `VReaderAppDelegate.swift` — `UIApplicationDelegate` adapter that captures `application(_:handleEventsForBackgroundURLSession:completionHandler:)` into a MainActor-isolated static dictionary keyed by URLSession identifier. The lazy-download coordinator retrieves and invokes the handler from `LazyDownloadDelegate.urlSessionDidFinishEvents` so iOS releases the app's background-launch grace period.

### 2. Library Layer (`vreader/Views/LibraryView.swift`, `vreader/ViewModels/LibraryViewModel.swift`)

The authenticated Count Library Books shortcut uses the same
`LibraryStatsReading.countLibraryBooks()` query as the profile header.
`VReaderApp` supplies its live persistence actor after initialization.
If the library is unavailable, the shortcut throws instead of reporting zero.
Only the count leaves the host.

- Grid/list view with sort (persisted via `PreferenceStore`)
- Context menu: Info, Share, Set Cover, Add to Collection, Delete
- Collections sidebar, OPDS catalog, AI chat entry points
- Cover art (`BookCoverArtView`) renders a custom image when one exists, otherwise a generative typographic cover (Feature #60 WI-10 — `GenerativeCoverView`). The cover's style family + colour palette are deterministically derived from the book's `fingerprintKey` (FNV-1a hash → one of 5 style families × 12 design palettes in `GenerativeCoverStyle.swift`), so a given book always shows the same generated cover.

### 3. Reader Layer (`vreader/Views/Reader/`)

#### Dispatcher

`ReaderContainerView.swift` routes to format-specific readers via
`engineReaderView(fingerprint:)`, which switches on
`ReaderEngine.resolve(format: fingerprint.format)` — an internal per-format
engine selector (feature #54). Bug #246 / GH #1072 hardened the dispatch
to route off `fingerprint.format` (the typed `BookFormat` already parsed
from the canonical `book.fingerprintKey` by the body's
`DocumentFingerprint(canonicalKey:)` guard) instead of `book.format` (a
parallel String `@Model` column set once at `Book.init` and never re-synced).
Routing off the structural primary key makes the dispatch drift-proof against
any future writer that updates one without the other (SwiftData migration,
direct context write, restore-path edit, CloudKit sync). The dispatch no
longer consults a reading-mode preference, and the reader-settings Reading
Mode picker UI is gone. The `readerReadingMode` UserDefaults key and the
`ReadingMode` enum have been removed; `ReadingModeMigration` (run
synchronously at launch from `VReaderApp`) clears the retired key from
UserDefaults and strips the `readingMode` field from per-book override
JSON files.

- `.textNative` → `TXTReaderHost`, `.markdownNative` → `MDReaderHost`,
  `.epubWKWebView` → `EPUBReaderHost`, `.pdfKit` → `PDFReaderHost`,
  `.foliateWeb` → `FoliateBilingualContainerView` (AZW3/MOBI; the
  bilingual wrapper from feature #56 WI-11 sits between the dispatcher
  and `FoliateSpikeView`, adding the bilingual VM / orchestrator / setup-
  sheet wiring without modifying the spike itself).
- `resolve(format:)` maps `.epub` to `.epubWKWebView` unconditionally (it
  stays the pure format→default-engine map). Feature #42 routes EPUB to the
  Readium Swift Toolkit engine (`ReadiumEPUBHost`) via
  `FeatureFlags.readiumEPUBEngine`, which is **default ON since the WI-14
  human-gated G2 flip (2026-06-01)** — Readium is now the default reflowable EPUB
  engine; a persisted user/debug override OFF reverts to the legacy
  `EPUBReaderHost`. The flag read lives in the dispatcher
  (`ReaderContainerView.engineReaderView` → `ReaderEngine.routeEPUB`), not in
  `resolve`, so a flag-unaware caller still gets the legacy `EPUBReaderHost`. The
  `.epubReadium` engine case exists for switch totality; `resolve` never returns
  it. **Feature #85 (approach C) makes the routing layout-aware**:
  `routeEPUB(readiumFlagEnabled:layout:)` sends EPUB **scroll** mode to the
  legacy `EPUBReaderHost` (which activates the seamless feature-#71
  continuous-scroll stitch) even when the Readium flag is ON — Readium's
  per-resource paginator has an inherent chapter-boundary seam in scroll mode —
  while **paged** mode keeps Readium. Because the SAME book is then rendered by
  two engines depending on mode, a reading-mode toggle SWAPS hosts; an in-memory
  `ReaderPositionHandoff` (a `@MainActor` per-book cache both hosts write
  synchronously on every location change + read on open before persistence)
  carries the position across the swap without loss, and a Readium open with no
  `.readium` envelope (a scroll session cleared it) restores the legacy locator
  post-open via `publication.readingOrder` + a one-shot `navCommander.navigate`.
  `EPUBScrollAnchorResolver` tolerates the container- vs OPF-relative href forms
  the two engines persist.

#### Chrome

Reader chrome (Feature #60 WI-6b — visual-identity-v2) is two custom overlays, floating on top of content with no safe-area impact:

- `ReaderTopChrome.swift` — top bar: `← Library | Title | Search Bookmark More`. Composed once in `ReaderContainerView`, format-agnostic. The `⋯` More button toggles `ReaderMorePopover`.
- `ReaderBottomChrome.swift` — bottom bar: progress scrubber + position labels + a Contents/Notes/Display/AI toolbar. Composed per format inside each container, each passing its own seek closure; the toolbar posts `.readerOpen*` notifications that `ReaderContainerView` observes. The four native containers (TXT/MD/EPUB/PDF) mount it in their `bottomOverlay`; Bug #260 added the Foliate (AZW3/MOBI) mount via `FoliateBilingualContainerView+BottomChrome.swift` — scrubber fed by the relocate `fraction`, seek via `.foliateRequestSeekFraction` → `readerAPI.goToFraction`, position labels via pure `FoliateBottomChromeLabels`. (Each container owns its own `isChromeVisible`; chrome visibility is not yet hoisted to the shared level — see Bug #262 for the cross-format desync follow-up.)
- `ReaderMorePopover.swift` — anchored More-menu popover (Feature #60 WI-6c), composed in `ReaderContainerView`'s chrome overlay. Five rows (Read aloud / Auto-turn | Book details / Share / Export); each posts a `.readerMore*` notification that `ReaderContainerView` observes. The design's sixth row (Bilingual) is deferred — GH #790.

Slot/button identity lives in `ReaderChromeButton.swift` (`ReaderTopChromeSlot` / `ReaderBottomChromeButton`); More-menu row identity lives in `ReaderMoreMenuRow.swift`.

#### Sheets (Feature #60 WI-10 — visual-identity-v2)

The app sheets share `ReaderSheetChrome.swift` — a reusable wrapper matching the design's `Sheet` component: a theme-tinted surface (`ReaderThemeV2.sheetSurfaceColor`), an optional centred Source Serif 4 title bar with 50pt leading/trailing slots (a default circular close button fills the trailing slot when an `onClose` is given and no custom trailing view is), and a scrollable body. The slide-up animation + drag grabber come from SwiftUI's own `.sheet` + `.presentationDragIndicator(.visible)`; `ReaderSheetChrome` supplies only the title bar + surface tint. It wraps the Display sheet (`ReaderSettingsPanel`), the two annotations sheets (`TOCSheet` + `HighlightsSheet`, feature #62 — see below), the reader Book Details sheet (`BookDetailsSheet`, feature #61 — opened from More → Book details, with a trailing Share button in place of the default close), and the AI sheet (`AIReaderPanel`, `title: nil` + a custom sparkle header). `SettingsView` (App Settings) keeps an inner `NavigationStack` for its `NavigationLink` push destinations, with `ReaderSheetChrome` above it. The per-sheet section contract is pinned in `SheetSectionContract.swift` (`ReaderSheetKind`). Reader sheets pass the book's `ReaderThemeV2`; the App Settings sheet uses `.paper` (the Library is not theme-switchable).

**Annotations sheets (feature #62 — annotations-panel split).** The pre-#62 unified 4-tab `AnnotationsPanelView` (Contents / Bookmarks / Highlights / Notes) is split into two job-focused sheets, each with one honest title: `TOCSheet` (book-titled — Contents + Bookmarks navigation tabs) and `HighlightsSheet` (titled "Annotations" — All / Highlights / Notes / Bookmarks review filters + a Share/export button). `ReaderContainerView` presents them via a single `.sheet(item: $annotationsRoute)` over the `AnnotationsSheetRoute` enum (`.toc(initialTab:)` / `.highlights(initialFilter:)`) — the Contents bottom-chrome button and the Notes button each map to one route; the two sheets are mutually exclusive by that optional. `HighlightsSheet`'s unified card stream interleaves highlight + standalone-note cards via `AnnotationStreamBuilder`. Both sheets' designed empty states use the shared `AnnotationsEmptyStateView` (custom SVG art). The legacy `HighlightListView` / `AnnotationListView` / `TOCListView` / `BookmarkListView` list views were removed by feature #62. Each card carries a per-row **delete affordance** (Bug #249 — a trailing `⋯` `NotesActionMenu` of Edit · Copy · Delete + an inline `NotesDeleteConfirm` strip mirroring the in-reader `HighlightPopoverDeleteConfirm`, plus a left-swipe `NotesSwipeActions` drawer); the per-row interaction phase is held on the sheet by the SHEET-owned pure `NotesRowState` (at most one row non-default at a time), and Delete routes through `HighlightListViewModel.removeHighlight` / `AnnotationListViewModel.removeAnnotation`. The container stays `LazyVStack` (not a `List`), so the swipe is a custom `DragGesture` translate rather than `.swipeActions` (which requires a `List` host).

`ReaderContainerView` hosts `ReaderWindowAppearance` (`ReaderViewportGeometry.swift`), which sets the window's interface style from the reader theme while a reader is on screen and restores it on exit, so the status bar tints to match the theme — `.dark` for the Dark / OLED / Photo families, `.light` for Paper / Sepia.

#### Format Hosts (`ReaderFormatHosts.swift`)

Each host owns its ViewModel lifecycle via `@State`:

- `TXTReaderHost` → `TXTReaderContainerView` → `TXTTextViewBridge` (small single-chapter / Paged) or `TXTChunkedReaderBridge` (>500K UTF-16, **and** chaptered TXT in Scroll layout — bug #180). Chaptered TXT in Scroll layout renders as one continuous `UITableView` surface fed the whole book: `TXTContinuousChunkBuilder` splits the decoded book into document-global-offset chunks, `TXTChapterOffsetIndex` layers chapter awareness so `currentChapterIdx` is *derived* from scroll offset (no per-chapter render unit, no chapter-swap).
- `EPUBReaderHost` → `EPUBReaderContainerView` → `EPUBWebViewBridge` (WKWebView + JS injection). **Paged** EPUB loads one spine item per `loadFileURL`. **Continuous scroll** (feature #71, the DEFAULT for EPUB scroll layout since the terminal-WI flag flip on 2026-05-28 — `FeatureFlags.epubContinuousScroll` defaults ON; a persisted user/debug override can still disable it) instead loads a single bootstrap document and stitches a lazy ±1-chapter window into it: `EPUBContinuousScrollCoordinator` owns an `EPUBSpineWindow` `[lo…hi]` anchored on the reading chapter and, on the section-aware scroll observer's boundary signals, materializes the adjacent chapter (`EPUBContinuousChapterProvider` → `EPUBChapterBodyRewriter` → `EPUBContinuousScrollJS.append/prependChapterSectionJS`) and evicts the far side (`maxSpan`) to bound memory. Per-section highlight restore hangs off a `sectionMaterialized` lifecycle message (appended sections never fire `didFinish`); saved-position restore + TOC/bookmark/search navigation drive the coordinator (`navigate(toSpineIndex:fraction:)` — scroll within the window, or rebuild around an out-of-window target). The evaluator reaches the live `WKWebView` through a late-binding `EPUBWebViewEvaluatorHandle` the bridge binds in `makeUIView`.
- `ReadiumEPUBHost` (feature #42 Phase 1, WI-5) → `ReadiumNavigatorRepresentable` → Readium Swift Toolkit `EPUBNavigatorViewController`. Selected by the dispatcher in place of `EPUBReaderHost` when `FeatureFlags.readiumEPUBEngine` is ON (**default ON since the WI-14 G2 flip 2026-06-01**; a persisted override OFF reverts to the legacy `EPUBReaderHost`). Opens the publication off-main via `ReadiumEPUBReaderViewModel` (`AssetRetriever` → `PublicationOpener`), then mounts the navigator; `EPUBPreferences(scroll:)` is mapped from `ReaderSettingsStore.epubLayout`. The `ReadiumReaderCoordinator` is the `EPUBNavigatorDelegate` + (DEBUG) `ReadiumNavigatorEvaluating` seam — it registers the active navigator with `DebugReaderRegistry.setActiveReadiumNavigator` and `markReaderSettled` on `locationDidChange`, and tears that registration down on `dismantleUIViewController` via `detach()` → `clearActiveReadiumNavigator` (the host registers no `DebugReaderProbe`, so it owns its own registry teardown). Reading-position save/restore landed in WI-6: the coordinator forwards `locationDidChange` to the VM's debounced save, which maps the Readium `Locator` → a `VReaderLocator` envelope (engine `.readium`, authoritative `readiumLocatorJSON` + a lossy legacy `Locator` leg) and dual-writes it through `PersistenceActor`'s `VReaderLocatorPersisting` conformance — `saveVReaderLocator` writes both the envelope blob into the SchemaV8 `ReadingPosition.vreaderLocatorData` column AND the legacy `locator`; legacy `savePosition` clears the envelope so a flag-OFF write can't be shadowed by a stale Readium position. On open, the host loads the saved envelope (`restoredReadiumLocator()`) before the navigator mounts and passes it as `initialLocation`. Theme/font landed in WI-7: the host body reads `ReaderSettingsStore.theme` + `.typography` + `.epubLayout` (tracked `@Observable` deps) and recomputes a full `EPUBPreferences` on any Display-settings change, which `updateUIViewController` re-submits live (`submitPreferences`). `ReadiumEPUBReaderViewModel+Mapping` translates the 5 `ReaderThemeV2` themes → Readium's 3 base `Theme`s + explicit `backgroundColor`/`textColor` (which win via `effectiveBackgroundColor`); font size from the per-format-calibrated `.epub` size (`FontSizeCalibrator`) → Readium's multiplier; `lineHeight` from `lineSpacing`; `fontFamily` (system→sansSerif, serif/sourceSerif4→serif, monospace→monospace, inter→sansSerif — custom-font registration deferred); `publisherStyles=false`. The WI-7 photo/custom-background refinement composites the decorative image behind the navigator: `ReadiumEPUBHost+Background.swift` layers the existing `ThemeBackgroundView` under the navigator in a `ZStack` (only when `useCustomBackground` + an image exists for the theme), and `ReadiumReaderCoordinator+Transparency` makes the navigator render through — `epubPreferences(..., transparentBackground:)` emits `backgroundColor: nil` (so ReadiumCSS injects no body bg rule), the representable forces `navigator.view`/spine `WKWebView`s `.clear`/`isOpaque=false`, and a read-only self-gating user script clears the opaque `html:root` ReadiumCSS paints (transparency state is authored into `localStorage` by Swift on each `locationDidChange`/toggle). Normal opaque themes are unchanged. Highlights landed in WI-8: `ReadiumDecorationHighlightAdapter` (a `HighlightRenderer`, the Readium counterpart of `EPUBHighlightRenderer`) renders stored highlights as Readium **Decorations** via `EPUBNavigatorViewController.apply(decorations:in:"highlights")` (declarative — the adapter holds the active set and re-submits the whole group on each apply/remove/restore). Re-anchoring is **text-quote** based (WI-8a migration spike): each `HighlightRecord` → `Decoration(locator: Locator(href:, text: .Text(highlight: selectedText, before/after: context)), style: .highlight(tint:))` — Readium re-finds the quote, so the legacy XPath `serializedRange` is never consulted or mutated (flag-OFF returns to legacy XPath rendering losslessly). The host owns the adapter + a `HighlightCoordinator(renderer: adapter)`, calls `restoreAll()` on open, and observes `.readerHighlightRemoved`/`.readerHighlightsDidImport`. The WI-8 new-highlight refinement adds CREATE from a live Readium selection: `ReadiumReaderCoordinator` conforms to `SelectableNavigatorDelegate` and `navigator(_:shouldShowMenuForSelection:)` forwards the finalized `Selection` to the host then returns `false` (suppressing Readium's native menu so the designed `SelectionPopoverView` is the sole selection surface — rule 51). `ReadiumEPUBHost+Highlights` stashes the `Selection` in a generic `ReadiumSelectionTokenCache<Selection>` under a token, presents the popover; on a color tap (`.readerHighlightRequested`) it resolves the token and `ReadiumSelectionHighlightBuilder` maps the `Selection`'s text-quote (highlight/before/after) + container-relative href → `HighlightRecord` inputs → `HighlightCoordinator.create` → the same `ReadiumDecorationHighlightAdapter` renders it immediately; `navCommander.clearSelection()` dismisses the selection. Navigation landed in WI-9a: the host observes the shared reader nav bus — `.readerNextPage`/`.readerPreviousPage` → the coordinator's `goForward`/`goBackward`, and `.readerNavigateToLocator` (TOC/bookmark/search-result tap, object = a vreader `Locator`) → `go(to:)` after mapping the vreader Locator → Readium Locator (`readiumLocator(fromVReader:spineHrefs:)`, reusing the WI-8 legacy→spine href resolution). Host→coordinator dispatch goes through a host-owned `ReadiumNavCommander` (`@State`, bound on `attach`/cleared on `detach`, mirrors the WI-8 adapter ownership). WI-9a also split the host into `ReadiumEPUBHost.swift` (View) + `ReadiumNavigatorRepresentable.swift` + `ReadiumReaderCoordinator.swift`. Footnotes (#138, WI-9b) remain. Search result-list extraction still uses the existing FTS/`SearchViewModel` stack — WI-9a maps only result *navigation*. **Bilingual landed in WI-11 (paged) and WI-12 (scroll parity): interlinear bilingual works under the flag by driving the enumerate→prefetch→inject loop through Readium's one-way `evaluateJavaScript(_:) async -> Result<Any,Error>` channel — NOT a script-message handler (the navigator owns its content controller, exposing no app-side message channel; this is why the WI-11a `ReadiumBilingualEvalAdapter` RETURNS the `[{bid,text}]` array rather than posting it). A host-owned `ReadiumBilingualCommander` (`@State`, the bilingual counterpart of `ReadiumNavCommander`) holds an evaluator closure the coordinator binds on `attach` (the production non-DEBUG `ReadiumReaderCoordinator.evaluateForBilingual`, returning Readium's raw `Result<Any,Error>?`) and clears on `detach`; `enumerate()` runs `ReadiumBilingualEvalAdapter.enumerateJS()` and parses the return value via `EPUBBilingualPipeline.parseEnumerateMessage`, `inject(_:)`/`clear()` run the engine-agnostic inject/clear builders. The host reuses the feature-#56 `EPUBBilingualOrchestrator` (paged `-1` bucket via `updateBlocks(_:)`) + `BilingualReadingViewModel` + the designed `BilingualSetupSheet` (rule 51 — no new UI). Source text comes from vreader's own `EPUBParser` (opened alongside the Readium open — Readium does not expose raw spine HTML), so the `EPUBChapterTextProvider` is keyed on OPF-relative spine hrefs; the Readium-produced vreader `Locator` carries Readium's CONTAINER-relative href, so `ReadiumBilingualCommander.normalizedLocator(_:toSpineHrefs:)` rewrites it onto the OPF spine via the shared `ReadiumDecorationHighlightAdapter.resolveHref` tolerance before `vm.handlePositionChange(...)` (the WI-8 href-consistency finding class — without it `unit(containing:)` returns nil and nothing translates). Chapter-change detection composes onto the existing `onLocationChange` (WI-6 position save still runs): a fresh enumerate runs only when the spine href changes, deduped intra-chapter by a reference-type `ReadiumBilingualChapterTracker`. WI-12 lifted the WI-11 paged-only gate (`isBilingualSupported` is true for both layouts) so bilingual works in scroll too — but PER-SPINE only: Readium scroll mode is per-resource (it emits `locationDidChange` at spine boundaries, driving the same per-spine enumerate the paged path uses), and Readium has no multi-spine-stitch API, so off-screen chapters enumerate when scrolled into view rather than eagerly. This is a documented behavior delta vs legacy #71 — the flag-OFF `EPUBWebViewBridge` engine keeps its full stitched cross-chapter continuous bilingual; the Readium engine does not reproduce it. A paged↔scroll layout change re-renders the spine (discarding the `data-vreader-bid` stamps + decorations), so the layout-change handler re-enumerates the current spine in both directions.** TTS (WI-10): read-aloud already works under the Readium engine with NO Readium-specific code — `ReaderContainerView.startTTS()` → `ReaderAICoordinator.loadBookTextContent(format: "epub")` extracts spine text from the **file** via `EPUBParser` (renderer-agnostic, independent of which engine renders), then feeds the shared `TTSService` pipeline. Device-verified under `readiumEPUBEngine` ON (speaking, `ttsOffsetUTF16` advancing 42→115, stop→idle). The speaking-position **follow** landed in WI-10b: as TTS speaks, the navigator auto-advances so the spoken text stays on screen. `ReadiumEPUBHost` observes the shared `TTSService.currentOffsetUTF16` (threaded in like `EPUBReaderHost`); a pure value-type `ReadiumTTSFollowMapper` maps the flat UTF-16 offset → (spine href, intra-spine fraction). CRITICAL alignment: the per-spine offset table is built from the SAME spine text the TTS engine reads — `EPUBTextExtractor.stripHTML` + trim, skip empties, join `"\n\n"` (the `ReaderAICoordinator.loadBookTextContent` recipe) — extracted off-main from the host's already-open `bilingualParser` (so the index matches the engine's offsets; the block-preserving bilingual stripper is deliberately NOT used here). `ReadiumEPUBHost+TTSFollow` throttles: it navigates on any spine-href change or an intra-spine fraction drift > 0.08 (so the navigator tracks ~chapter-eighth granularity, not every `willSpeakRange` word), maps the target → a vreader `Locator` → Readium `Locator` via the WI-9a `readiumLocator(fromVReader:spineHrefs:)` resolution, and drives the existing `navCommander.navigate(to:)` → `navigator.go(to:)`. Follow runs only while TTS state == `.speaking`; the cursor resets on each play start and on pause/stop. This unblocks the WI-14 default-ON flip.
- `PDFReaderHost` → `PDFReaderContainerView` → `PDFViewBridge` (PDFKit)
- `MDReaderHost` → `MDReaderContainerView` → reuses `TXTTextViewBridge` with NSAttributedString
- AZW3/MOBI is dispatched directly to `FoliateSpikeView` (the AZW3 spike landed before the host abstraction; convergence is deferred). `FoliateReaderHost` / `FoliateReaderContainerView` exist but are not currently wired into `ReaderContainerView`. **Feature #73 added a windowed multi-section continuous-scroll surface inside the vendored Foliate-js `paginator.js`** (default ON for horizontal-writing scroll mode, gated behind the renderer's `#windowedScroll`). Instead of the per-section view-swap — whose `scrollToAnchor(0)` offset reset + blank-flash on `#createView` destroy/async-load + post-swap reflow were the three stacked discontinuities of the Bug #283 chapter-boundary jump — a K=3 window of adjacent sections is mounted into the single scrolling `#container` and recycled on scroll: `#ensureWindow` mounts neighbours (firing the same `load`/`create-overlayer` lifecycle so each neighbour doc is wired for selection/overlays), `#evictOutsideWindow` unmounts + unloads the far side with `scrollTop` compensation, `#promoteCurrentView` tracks the current section by scroll position (a pointer swap, no DOM move), and `#windowedResolve` emits the intra-section relocate fraction (`progress.js`/`SectionProgress` still owns whole-book conversion, preserving Bug #265 position restore). A `#windowGeneration` token aborts stale async mounts across navigation. Vertical writing + paged mode keep the single-`#view` swap path. The pure windowing math (window clamp, offset↔section mapping, intra-section fraction, evict adjustment, anchor translation) is mirrored + unit-tested in `FoliateScrolledWindowMath.swift`; flag-on behavior was device-verified and the JS diff passed a 2-round independent Codex audit.

#### Foliate-js Bridge (`vreader/Views/Reader/`, `vreader/Services/Foliate/`)

`FoliateViewBridge` (UIViewRepresentable) hosts a WKWebView and uses `loadHTMLString` with the IIFE-bundled `foliate-bundle.js` inlined; books are handed to JS as base64 (no scheme handler in the live load path — `FoliateURLSchemeHandler` exists in the codebase but isn't wired into the active bridge today). `FoliateViewCoordinator` (WKScriptMessageHandler + WKNavigationDelegate) receives JS messages, parses via `FoliateMessageParser`, and routes to typed callbacks. `FoliateHighlightRenderer` generates JS strings for SVG overlay annotations — but it is **not** plugged in as a `HighlightRenderer` adapter today; AZW3 highlight create has a TODO for persistence/JS injection and overlay restore is a no-op placeholder (`FoliateReaderContainerView+Highlights.swift`). `FoliateJSEscaper` provides shared sanitization for all JS/CSS string interpolation across the bridge. `FoliateReaderViewModel` maps bridge events to `Locator` for position persistence.

The Foliate JS bundle is built from sources under `vreader/Services/Foliate/JS/` via `build-bundle.sh`, which calls a locally-pinned esbuild (`package.json` + `package-lock.json`, currently `esbuild@0.28.0`; bootstrapped via `npm ci` — node ≥18). `paginator.js` is the source of truth; `foliate-bundle.js` is checked in and must be rebuilt whenever the source changes (a parity check in `FoliatePaginatorScrollBoundaryTests` enforces this for the scroll-mode boundary-detect helper that resolved Bug #235).

#### Unified Engine (retained, not dispatched)

`ReaderUnifiedCoordinator` loads text + applies transforms (replacement rules, simp/trad); `UnifiedTextRenderer` displays with TextKit 2 pagination or scroll. Feature #54 removed the unified path from the reader dispatch and the reader-settings Reading Mode picker, so this stack is **no longer reachable from reader dispatch** — it is retained (a follow-up may consume it for bilingual reading, or delete it once provably orphaned). Content replacement rules and Chinese conversion that previously required Unified mode now run in the native readers directly: `MDFileLoader.load` composes `ReplacementTransform` + `SimpTradTransform` over the decoded source text before parsing (feature #54 WI-7); **native EPUB applies replacement rules via `EPUBReplacementJS` (feature #54 Phase D-1)** — a CFI-safe per-text-node JS injection that runs on both EPUB engines (Readium per-spine via `ReadiumReaderCoordinator+Replacement`; the legacy #71 WKWebView stitch on `didFinish` via `EPUBWebViewBridgeCoordinator`, plus a scroll-root `MutationObserver` for appended chapters), keyed by `MDReplacementRuleFetcher`; native TXT has Chinese conversion only — TXT replacement rules are deferred (they need a source↔display offset map). Replacement rules apply at chapter/document open; a mid-read rules edit takes effect on next open (v1 scope).

### 4. Coordinator Layer (`vreader/Views/Reader/`)

Cross-format coordinators that compose with multiple readers:

| Coordinator                | Responsibility                                                      | Setup Timing                                                          |
| -------------------------- | ------------------------------------------------------------------- | --------------------------------------------------------------------- |
| `ReaderAICoordinator`      | AI ViewModels, text loading, context extraction                     | On AI/TTS invoke                                                      |
| `ReaderSearchCoordinator`  | Search service, indexing, FTS5                                      | Service+VM eagerly via `prepareEagerly()` on reader open (bug #79; cold SQLite open is `nonisolated`, off-MainActor); indexing still deferred to `setup()` on first sheet open |
| `ReaderUnifiedCoordinator` | Unified renderer state, text transforms — retained but no longer dispatched (feature #54) | n/a (no dispatch path)                                     |
| `HighlightCoordinator`     | Persists via `HighlightPersisting`, dispatches to `HighlightRenderer` adapters | On reader open per format (TXT/MD/PDF/EPUB)                          |

Bridge-internal coordinators (`EPUBWebViewBridgeCoordinator`, `FoliateViewCoordinator`, `TXTTextViewBridgeCoordinator`) handle delegate / WKScriptMessageHandler plumbing for one bridge each; they're not cross-cutting and aren't enumerated here.

### 5. Services Layer (`vreader/Services/`)

| Service                              | Backing                    | Purpose                                                                   |
| ------------------------------------ | -------------------------- | ------------------------------------------------------------------------- |
| `PersistenceActor`                   | SwiftData (actor-isolated) | All DB writes serialized                                                  |
| `SearchService` + `SearchIndexStore` | SQLite FTS5                | Full-text search with persistent index                                    |
| `NavonTextService` (`Features/Navon/`) | `HanlinApplicationContext.prepareModelForHost` | One text request on a model configured in Hanlin, with no conversation, tools or key in the app. Resolves the model by ID, or the one Hanlin would give a new chat. Used by bilingual reading, re-translation and whole-book translation; `MockTranslator` replaces it under the DEBUG flag `--mock-ai`. |
| `NavonReaderTools` + `NavonAppAction` + `NavonToolRunner` (`Features/Navon/`) | Hanlin host tools API + the tool executors | The app's own tools offered to the Hanlin conversation. Hanlin owns the model loop, the approval prompt, the remembered permissions and MCP. Each call is bound to the mounted conversation, the exact book, the `agenticTools` choice (on by default) and the permission revision. Changes return a committed, refused or uncertain receipt; a deletion's approval scope names the record, so every deletion asks. Executors stay in `Features/AIAgent/Tools` and `Services/AI/Tools`. |
| `AssistantPresenter` + `AssistantPresentation` (`Features/Navon/`) | `HanlinChatPresentation` | Hosts the Hanlin chat of the library and of the open book at the app root, in the SDK's own sheet or side panel. See `docs/decisions/0002-hanlin-only-assistant.md`. |
| `ArticleModel` (`Vendor/NookKit`) | `NavonTextService`, installed at launch | The articles module's only language model: translation, summaries and categories. The module holds no provider, endpoint or key. Without a model the reader opens the system translation sheet. |
| `PersistentSearchIndex` (`Services/Search/`) | `SearchIndexCore` + `SearchIndexStore` | The single Services-layer source of truth for the on-disk FTS index location (`Application Support/SearchIndex/search.sqlite3`) + persistent-store construction (`makeStore()`, in-memory fallback). `ReaderSearchCoordinator` delegates to it; Feature #91's agentic search tools open the SAME persisted index through it |
| `TTSService`                         | `SpeechSynthesizing` seam | `@MainActor @Observable` read-aloud state machine (idle/speaking/paused + UTF-16 progress offset). Speaks through an injected `SpeechSynthesizing` and wires its `AVSpeechSynthesizerDelegate` callbacks generically via the protocol's `delegateTarget` (feature #72 WI-0), so any backend — on-device, XCUITest mock, or the cloud adapter — drives progress without type-casing. `defaultSynthesizer(configStore:)` picks the backend: XCUITest mock (DEBUG override) > `HTTPSpeechSynthesizer` when a valid `HTTPTTSConfig` is persisted (feature #72 WI-3) > `SystemSpeechSynthesizer` (on-device) |
| `HTTPSpeechSynthesizer`              | `HTTPTTSProvider` + `HTTPTTSChunkPlayer` | Feature #72 WI-3 cloud-TTS adapter: the `SpeechSynthesizing` impl that finally wires the orphaned `HTTPTTSProvider` (bug #270) into live read-aloud. Per `speak`, chunks the utterance (`HTTPTTSProvider.chunkText`), synthesizes each chunk over HTTP, streams the audio blobs into `HTTPTTSChunkPlayer`, and emulates the `AVSpeechSynthesizerDelegate` callbacks `TTSService` consumes (chunk-range `willSpeakRange`, `didFinish`, `didCancel`). Conforms to the non-isolated protocol via `@unchecked Sendable` + `MainActor.assumeIsolated` wrappers over `@MainActor` impls; `TTSService` (its only caller) is `@MainActor`. Audio session stays owned by `TTSService` |
| `HTTPTTSChunkPlayer`                 | `AVAudioPlayer` (behind `SpeechAudioPlaying` seam) | Feature #72 WI-2 sequential audio-chunk playback queue for the cloud path. Plays streamed `Data` chunks back-to-back, fires `onChunkStarted(index)` as each begins and `onFinished` once the LAST chunk of a COMPLETE input drains (drain ≠ complete — `markInputComplete()` gates the finish). Generation token ignores late finishes from stopped/replaced players. Does NOT manage `AVAudioSession` |
| `HTTPTTSConfigStore`                 | `UserDefaults` + `KeychainService` | Feature #72 WI-1 loader: decodes the persisted `HTTPTTSConfig` from UserDefaults and splices the API key from Keychain; `loadValidConfig()` returns the config only when it passes `validate()`. Consumed by `TTSService.defaultSynthesizer` to decide whether the cloud path is active |
| `BookContentCache`                   | In-memory                  | Text cache for AI context loading (TXT/MD only)                           |
| `PreferenceStore`                    | UserDefaults               | Sort order, view mode persistence                                         |
| `ReadingStatsAggregator`             | SwiftData (actor-isolated) | Reading-stats dashboard aggregator (feature #58). Sweeps `ReadingSession` + `Book` rows in one `ModelContext` pass and returns a `ReadingDashboardSnapshot` — per-window totals (today / 7d / 30d / 90d / 180d / 365d / all) + per-book breakdown. Derives every number from session rows, never from `ReadingStats`, so a stale stats cache cannot desync the dashboard. Holds a `@Sendable () -> Calendar` provider so window boundaries follow timezone/DST changes. **WI-6b**: `snapshot(window:sort:now:customRange:)` accepts an optional user-picked `ReadingStatsCustomRange` (calendar-day-inclusive `[start, end]`); when non-nil, the snapshot's `perBook` + `customRangeBreakdown` reflect that range while the seven enum totals stay populated for the pill bar |
| `CustomCoverStore`                   | JPEG files                 | Custom book cover images                                                  |
| `WebDAVClient`                       | HTTP                       | Low-level WebDAV transport (PROPFIND/PUT/GET/DELETE/MKCOL/MOVE)           |
| `WebDAVProvider`                     | `WebDAVClient`             | `BackupProvider` impl — backup/restore/list/delete over a WebDAV server   |
| `WebDAVProviderFactory`              | `WebDAVServerProfileStore`  | Assembles a `WebDAVProvider` from the active WebDAV profile (feature #52 WI-3 + WI-5). `make(persistence:profileStore:)` is the sole production path — the pre-#52 `make(keychain:)` flat-keychain variants were removed in WI-5 |
| `WebDAVServerProfileStore`           | `UserDefaults` / `KeychainService` | Actor-isolated list of saved WebDAV server profiles with one active selection (feature #52 WI-1). Profiles + active-id persist as `UserDefaults` JSON; per-profile passwords persist in Keychain. Atomic `loadSnapshot`, `upsert` / `remove` / `setActiveProfileID`, single-hop `updateIfExists`. Mirrors `ProviderProfileStore` (feature #50) for the AI multi-profile precedent |
| `WebDAVProfileMigrator`              | `KeychainService` / `WebDAVServerProfileStore` | One-shot migrator that lifts pre-#52 flat-keychain credentials (`com.vreader.webdav.{serverURL,username,password}`) into a `"Default"` profile and sets it active. Idempotent on both axes (marker key + non-empty store). Feature #52 WI-2 |
| `ReadingModeMigration`               | `UserDefaults` / per-book JSON files | One-shot **synchronous** launch migration retiring the Native/Unified reading mode (feature #54). Removes the `readerReadingMode` UserDefaults key and strips the `readingMode` field from per-book override JSON files (edited as raw `JSONSerialization` objects so other keys are semantically preserved). Synchronous-before-setup — the per-book JSON store has no actor, so a detached migration could race a panel save/restore. Idempotent |
| `BackupDataCollector`                | `PersistenceActor`         | Serializes 8 versioned JSON sections (annotations, positions, settings, library-manifest, …) |
| `BackupDataRestorer`                 | `PersistenceActor`         | Decodes + dedupes by UUID/profileKey; rejects future schema versions      |
| `BlobPath`                           | —                          | Pure utility: `(format, sha256, byteCount)` ↔ `Asufot/books/<format>/<sha>_<bytes>.<ext>` (feature #46); the old `VReader/books/` stays readable (ADR 0004) |
| `BackupBlobStore` (protocol pair)    | —                          | Transport-neutral read (`BackupBlobReading`) + write (`BackupBlobWriting`) blob API |
| `WebDAVBlobStore`                    | `WebDAVTransport`          | Adapter that owns the temp+MOVE atomic-publication algorithm (feature #46) |
| `BookFileMaterializer`               | `BackupBlobReading` + `BookImporting` | Restore-side: download + size/SHA-256 verify + import via `BookImporter`. Preflight-rehashes existing local files to catch corrupt content (feature #46). Refactored in feature #47 WI-4a to delegate verify + import + fingerprint match to `BookFileImportFinalizer`. |
| `BookFileImportFinalizer`            | `BookImporting`            | Shared verify + import + fingerprint pipeline used by both `BookFileMaterializer` (restore-all path) and the lazy-download coordinator (feature #47 WI-4b). Streaming SHA-256 so very-large blobs don't spike memory. Caller owns temp-file lifetime. |
| `RemoteBookCatalog`                  | —                          | Pure decoder: extracts `library-manifest.json` from a backup ZIP via `ZIPWriter.extractEntry(named:from:)` and returns `[BackupLibraryEntry]`. Surfaces `manifestMissing` (older backups) / `manifestUndecodable` / `manifestSchemaVersionTooNew` as typed errors. Feature #47 WI-4a. |
| `SelectiveRestoreCoordinator`        | `BookFileMaterializer` + `PersistenceActor` + `BackupDataRestoring` | 3-phase orchestrator for the picker-driven restore: (1) preplant unselected entries as `.remoteOnly` rows, (2) materialize selected entries via `BookFileMaterializer`, (3) apply metadata sections so positions/annotations reattach to BOTH `.local` and `.remoteOnly` rows by fingerprintKey. Phase-weighted progress 0.10/0.75/0.15. Feature #47 WI-4b. |
| `LazyDownloadCoordinator`            | `BackgroundDownloadSessioning` + `PersistenceActor` | `@MainActor @Observable`. Receives forwarded events from a non-isolated `LazyDownloadDelegate` and exposes per-fingerprintKey progress + outcome state to library rows. Reattaches in-flight tasks at init via `URLSession.getAllTasks(...)` and reconciles orphaned `.downloading` rows (no live task) to `.failed`. Race-safe sticky `terminalKeys` guard outlives `clearOutcome(for:)`. Feature #47 WI-3. |
| `LazyDownloadDelegate`               | URLSessionDownloadDelegate | Nonisolated delegate that hops to MainActor via `Task` to forward `didWriteData` / `didFinishDownloadingTo` / `didCompleteWithError` / `urlSessionDidFinishEvents` events to the coordinator. Cancels orphaned tasks (missing/invalid `taskDescription`) and validates SHA/extension shape before staging. Feature #47 WI-3. |
| `LazyDownloadTaskMeta`               | —                          | `Codable Sendable` payload encoded into `URLSessionDownloadTask.taskDescription` so identity (`fingerprintKey`, `blobPath`, `expectedSHA256`, `expectedByteCount`, `originalExtension`) survives crash + relaunch. `schemaVersion` gate (`1...currentSchemaVersion`) rejects future formats. Feature #47 WI-3. |
| `BackgroundDownloadSessioning`       | `URLSession.background(...)` (production) / mock (tests) | Test seam for the background URLSession's `getAllTasks` enumeration. Production wrapper (`URLSessionBackgroundSession`) holds the live session; tests synthesize `LazyDownloadTaskDescriptor` values. Feature #47 WI-3b. |
| `WebDAVNetworkPolicy`                | `NWPathMonitor`            | `@MainActor @Observable` Wi-Fi-only gate. UserDefault `com.vreader.webdav.wifiOnly` (default true) + `currentInterface: .unknown / .none / .cellular / .wifi`. `shouldStart() -> Bool` consulted by the lazy-download enqueue path (#47 WI-4 follow-up) and "Restore all" guards. URLSession's `allowsCellularAccess = false` cancels rather than pauses, so we keep cellular allowed and gate at enqueue. Feature #47 WI-3c. |
| `FoliateURLSchemeHandler`            | WKURLSchemeHandler         | Scheme-handler implementation (not on the live load path; see Foliate-js Bridge note) |
| `FoliateMessageParser`               | Pure functions             | Parses raw JS message bodies into typed Swift events                      |
| `FoliateJSEscaper`                   | Pure functions             | Escapes/sanitizes strings for safe JS/CSS interpolation in Foliate bridge |
| `ReaderSettingsStore`                | UserDefaults               | Global reader UI prefs: theme, typography, EPUB layout, auto-page-turn, page-turn animation, Chinese conversion, custom background |
| `PerBookSettingsStore`               | Per-book JSON files        | Per-book overrides on top of `ReaderSettingsStore` (font/theme/spacing) |
| `FontSizeCalibrator`                 | Pure value type            | Maps the stored unified font-size value to a per-renderer concrete value via `FontSizeCalibrationProfile` multipliers (`txt`/`md`/`epub`/`foliate`), so the same slider number renders at a consistent perceived size across reflow formats. TXT is the `1.0` anchor; result re-clamped to each renderer's legal band (`12...64` text, `8...72` Foliate). PDF is intentionally not a target. Feature #70 |
| `KeychainService`                    | Keychain                   | Secure credential storage (used by `WebDAVProviderFactory`)               |
| `BookSourcePipeline`                 | Actor + HTTP / rule engine | Search → BookInfo → TOC → Content scraping for Legado-style web novels    |
| `SyncService`                        | CloudKit (feature-flagged) | Coordinates sync with `SyncConflictResolver`, tombstones, change tokens   |
| `DebugBridge`                        | URL handler (DEBUG-only)   | `vreader-debug://` reset/seed/open/settle/snapshot/eval/tts/search/highlight/provider/present/ai/seed-sessions/seek/scroll-sheet/navigate/scroll-boundary/locate?highlight=N; feature #49 added position-aware open + DebugSnapshot schema v2 (TTS state, render phase, settings provenance); feature #74 added `locate?highlight=<N>` to drive `.readerNavigateToLocator` for the active TXT/MD reader CU-free so the locate "bloom" (highlight/note landing) fires on the real render path, plus DebugSnapshot schema v3 (`landingBloomCount` / `landingBloomPeakIntensity`) read back from `HighlightableTextView`'s persisted bloom counters — the ~1.5s sub-second bloom visual can't be screenshot/video-captured on the virtual display, so the snapshot proves it fired; feature #45 WI-4c-b added `tts?action=start\|stop` to bypass XCUITest's audio-session block; bug #238 added `search?query=...[&index=N]` to drive search-result-tap repros (Bug #182 / GH #621) CU-free; bug #237 added `highlight?start=...&end=...[&color=...]` for TXT/MD highlight creation CU-free; bug #243 added `provider?action=add\|remove\|clear` for AI provider configuration without driving Settings → AI through CU (unlocks Feature #56 b/d / Feature #65 / Feature #69 / Bug #93 autonomous AI verification); bug #253 added `present?sheet=...[&tab=...]` + bug #255 added `ai?action=summarize\|chat\|translate` for CU-free reader-sheet + AI-response-card verification; bug #263 added `seed-sessions?book=<key>[&seconds=<n>]` to seed a deterministic `ReadingSession` spread (one per dashboard window band) so the reading-stats dashboard (Feature #58) renders non-zero per-window totals CU-free; bug #267 added `seek?fraction=<0...1>` to drive the active Foliate (AZW3/MOBI) reader to a fractional position CU-free; bug #271 added `scroll-sheet?to=top\|bottom` to scroll the active presented sheet's content (today `TranslationResultCard`) so the accent translation card below the tall ORIGINAL card — beyond even the `detent=large` fold (Bug #256) — becomes screenshot-capturable, unblocking Feature #65 row 11; bug #273 added `navigate?spine=<N>[&fraction=<F>]` to drive `.readerNavigateToLocator` for the active EPUB reader CU-free (the `search` driver doesn't navigate in continuous mode), posting DEBUG-only `.debugBridgeNavigateCommand` → `EPUBReaderContainerView` resolves spine → href → `Locator` → re-posts `.readerNavigateToLocator` — unblocking feature #71 WI-8 continuous-mode navigation verification (paired with the `multi-chapter-epub` 4-tall-chapter fixture for the out-of-window rebuild branch); a follow-up added `scroll-boundary?spine=<N>&near=top\|bottom` to post a DEBUG-only `.debugBridgeScrollBoundaryCommand` → `EPUBReaderContainerView` builds an `EPUBScrollBoundarySignal` and calls `EPUBContinuousScrollCoordinator.handleBoundarySignal` directly — bypassing the rAF-throttled `continuousScrollObserverJS` (unverifiable CU-free on a virtual display) so feature #71's scroll-driven extend/evict RESPONSE can be device-verified. **Host-vs-runner driving constraint (bug #242 / GH #1054)**: bridge URLs MUST be invoked from the host (`xcrun simctl openurl` outside any iOS sandbox) — invoking them from inside an XCUITest binary fails with NSPOSIX 61 because the runner sandbox blocks the CoreSimulatorService XPC endpoint. In-runner verification flows use `XCTSkipUnless(bridgeReachable())` (PR #1053) when they cannot move the bridge-dependent assertion to a host-side driver. See `docs/subsystems/debug-bridge.md` § "Driving the bridge from a verification flow". |
| `DebugPositionResolver`              | —                          | Pure parser: `?position=<value>` string → typed `DebugPosition` per BookFormat (TXT/MD UTF-16 offset, EPUB CFI, AZW3 Foliate-CFI, PDF page). Every format takes its native seek path (feature #54 retired the Native/Unified mode + its position-unsupported guard). Feature #49 WI-7a. |
| `DebugReaderRegistry.awaitReader`    | DebugReaderRegistry singleton | Token-based keyed waiter that resumes when a reader matching `fingerprintKey` registers. Concurrent waiters with different timeouts each get their own continuation (UUID-token ownership). Feature #49 WI-7a. |
| `DebugReaderRegistry.awaitReaderSettled` | DebugReaderRegistry singleton (`+Settle` extension) | Bug #141: render-settled signal keyed by `(fingerprintKey, token)`. Hosts call `markReaderSettled` on real render-complete — EPUB from `webView(_:didFinish:)`, AZW3/MOBI from the Foliate `relocate` message. `ReaderContainerView` wires `probe.settleStrategy` so `vreader-debug://settle` blocks until that signal (or `settleTimeout`) instead of the 100ms placeholder. TXT/MD/PDF keep the placeholder. Same UUID-token waiter machinery + stale-write guard as `awaitReader`. |
| `ImportJobQueue`                     | Actor                      | Serializes book imports (avoids parallel `BookImporter` writes)           |
| `FileURLImportRouter`                | `BookImporting` (protocol) | `@MainActor` dispatcher for incoming `file://` URLs from iOS Share Sheet / "Open in vreader" (Feature #59 WI-2). Wired by `VReaderApp`'s production `.onOpenURL`. Returns `false` for non-file URLs (Debug-bridge handler intercepts those upstream). Unsupported extensions reported via injected closure (App layer wires the user-facing alert; current production wiring is a no-op). Supported extensions kick off `bookImporter.importFile(at:source:.shareSheet)` in a fire-and-forget Task. Security-scope handling owned by `BookImporter`, not the router. |
| `LibraryRefreshService`              | NotificationCenter         | Coalesces library refresh requests across views                           |
| `FeatureFlags`                       | Static                     | Compile/runtime flag resolution (`SyncService` and others gate on it). Feature #91 added `agenticTools` (default OFF, persisted) — gates the AI chat's agentic tool-calling loop |
| `DictionaryLookup`                   | UIKit                      | System dictionary + AI-translate hooks for selected text                  |
| `DiagnosticsLogStore` + `OSLogDiagnosticsSource` + `DiagnosticsRedactor` (`Services/Diagnostics/`) | `OSLogStore` (current-process) | **Feature #96 — in-app runtime diagnostics.** `DiagnosticsLogStore` (`@MainActor @Observable`) reads the current session's `com.vreader.app` `Logger` entries back via the `DiagnosticsLogSource` seam (`OSLogDiagnosticsSource` runs the blocking `OSLogStore` enumeration off-main), holds them bounded, filters by level/category, and produces a `DiagnosticsRedactor`-scrubbed export string. `DiagnosticsRedactor` is a pure, context-driven secret/path scrubber (Authorization, keyed secrets, `sk-`/JWT keys, URL creds, container paths) — the defense-in-depth second line over OSLog's `.private` barrier for anything leaving the app (export file + Copy-entry). WI-2 added the Settings → Support → Diagnostics viewer (`Views/Settings/Diagnostics/`) binding to the store |
| `ChapterTranslationStore`            | SwiftData (actor-isolated) | Persistent disk cache for feature #56 bilingual reading. Wraps its own `ModelContext` over the `ChapterTranslation` `@Model` (SchemaV7) — a separate actor from `PersistenceActor` so bulk translation writes during a global-translate run never block library reads. App-scoped `.shared` single instance (the `the Hanlin model catalog.shared` precedent); idempotent `upsert` fetches by `lookupKey` and updates in place, never relying on the unique constraint to throw. Returns the value-type `ChapterTranslationRecord` DTO, never the `@Model`. Bug #342: lazily migrates pre-#342 5-field keys (profile UUID baked in) to the canonical 4-field key on first access, deduping to the newest row. The cache is derived, re-fetchable data — excluded from WebDAV backup |
| `ChapterTranslationService`          | `ChapterTranslationStore` + `NavonTextService` | Translates one chapter unit for feature #56 bilingual reading. Pipeline: cache lookup → (on miss) `ChapterSegmenter` → `ChapterTranslationChunker` → one `AIService.sendRequest(_:using:)` per chunk → strict `TranslationChunkContract` JSON-array decode → per-segment fallback on any decode/count/element mismatch → recombine → cache-write. Reaches the AI side through the `TranslationRequestSending` boundary protocol (tests inject a mock). `Task.checkCancellation()` between chunks so a cancelled prefetch stops promptly |
| `ChapterTextProviding` (`Services/Reader/`) | per-format reader services | Feature #56 WI-2.5 boundary protocol — supplies a book's translation units (`translationUnits()`), per-unit plain source text (`sourceText(for:)`), and the `Locator → unit` resolution (`unit(containing:)` / `unit(after:)`) the bilingual prefetch trigger needs. The translation *unit* is the format's natural rendering segment, not the logical TOC chapter (plan Decision 2.7). Four concrete `Sendable` `struct` adapters: `EPUBChapterTextProvider` (spine documents, HTML-stripped via `EPUBTextExtractor`), `TXTChapterTextProvider` (`TXTChapterIndex` chapters, UTF-16 slicing), `MDChapterTextProvider` (`MDHeading`-bounded chapters), `PDFChapterTextProvider` (page ranges via PDFKit). The AZW3/MOBI `FoliateChapterTextProvider` (an `actor`, bridges the `@MainActor` Foliate coordinator via the `FoliateSectionExtracting` facade) lands in WI-11. `ChapterTranslationService` / `BookTranslationCoordinator` consume this boundary, never a format-specific extractor |
| `FoliateChapterTextProvider` (`Services/Reader/`) | `FoliateSectionExtracting` | Feature #56 WI-11 — AZW3/MOBI `ChapterTextProviding` adapter. The odd one out: an `actor` (not a `struct`) because the live Foliate seam (`FoliateSpikeView.Coordinator` + `WKWebView`) is `@MainActor`. Stores an `any FoliateSectionExtracting` and reaches it via `await`; an `actor` is `Sendable` by construction so it satisfies `ChapterTextProviding: Sendable` without `nonisolated(unsafe)`. Caches the ordered section-id list on the first `translationUnits()` call; a book reopen rebuilds the provider from scratch so the cache never goes stale within one open book |
| `FoliateSectionExtracting` (`Services/Reader/`) | `FoliateSpikeView.Coordinator` (extension) | Feature #56 WI-11 — `@MainActor protocol` bridging the live Foliate per-section text extraction seam (the `readerAPI.bilingualSectionIDs` / `readerAPI.bilingualSectionText` JS calls) into the `Sendable` `ChapterTextProviding` boundary. Class-bound + `Sendable` + `@MainActor` means a `@MainActor`-isolated `AnyObject` existential is safely `Sendable` (members are main-actor-isolated), so the `FoliateChapterTextProvider` actor can hold a single live reference without an unsafe escape hatch |
| `ChapterPrefetching` (`Services/AI/`) | `BilingualReadingViewModel` | Feature #56 WI-7b seam — `translatedSegments(for:targetLanguage:granularity:)`, the single-method translation-prefetch boundary `BilingualReadingViewModel`'s unit-aware prefetch trigger depends on. Decouples the view model from provider resolution / the disk cache / chunking; production wires a thin adapter over `ChapterTranslationService` + `AIService`, tests inject a deterministic mock |
| `ChapterTranslationPrefetcher` (`Services/AI/`) | `ChapterTranslationService` + `NavonTextService` + `ChapterTextProviding` | Feature #56 WI-10 production `ChapterPrefetching` adapter. `Sendable` `struct` per open book. Each `translatedSegments(...)` call consults the disk cache FIRST (profile-free — Bugs #306/#342: a cached chapter renders with no/any provider), then resolves the active provider config once — a profile flip during a chapter prefetch does not split chunks across providers. Pulls per-unit source text from the injected `ChapterTextProviding` and routes the request through `ChapterTranslationService.translate(...)`. Default style is `.natural`; the re-translate picker (WI-15) is the only path that overrides it |
| `BackgroundExecutionToken` (`Services/`) | `UIApplication` (via `BackgroundTaskRequesting`) | Feature #98 grace-window handle over `beginBackgroundTask`/`endBackgroundTask` behind the `BackgroundTaskRequesting` protocol seam (production = `UIApplication`, tests = recorder). `@MainActor` class; explicit `end()` is the contract (idempotent; `deinit` only DEBUG-logs leaks); the expiration handler strongly captures a shared end-state so even a leaked token self-ends at expiry; `.invalid` (iOS denied time) degrades to a no-op. Ships with `BackgroundExpiryLatch` — a lock-backed one-way latch the `@MainActor` expiry handler sets synchronously and the whole-book job loop reads between units. Consumers: `ChapterReTranslateViewModel.submit()` (one token per re-translate) and `BookTranslationCoordinator` (token renewed per translated unit; expiry → clean between-units stop with the `.failed` phase, completed units cached as the resume checkpoint) |
| `BookTranslationCoordinator` (`Services/AI/`) | `ChapterTranslationService` + `ChapterTranslationStore` + `ChapterTextProviding` | Feature #56 WI-14 actor driving the "translate entire book" flow. App-scoped `.shared` instance (configured at `VReaderApp.init`). `start(...)` spawns a background task that iterates `ChapterTextProviding.translationUnits()`, skips units already covered in `ChapterTranslationStore.cachedUnits(...)`, hands each remaining unit to `ChapterTranslationService.translate(...)`, and emits monotonic `BookTranslationProgress` snapshots through an `AsyncStream` (`progressUpdates(forBookWithKey:)`). At most one running job per book — a second `start` for the same book is a silent no-op. `cancel(_:)` stops between units; `cancelAndPurge(_:)` additionally wipes the book's cache rows for the user-delete-book path (plan edge case (g)). Posts `.readerBookTranslationProgressDidChange` on every snapshot so a reader open on the book drives its `ReaderTranslateBanner`. Feature #98: renews a `BackgroundExecutionToken` per translated unit; on OS expiry stops cleanly BETWEEN units (`.failed` phase = the designed PAUSED rendering) and persists an `InterruptedTranslationJob` descriptor (`{v, bookKey, targetLanguage, style, providerProfileID}` in UserDefaults via `InterruptedTranslationJobStore`); `resumeInterruptedJob(bookFingerprintKey:textProvider:)` — triggered by the reader container's provider-arrival handler — re-resolves the PERSISTED profile through the `ProviderConfigResolving` seam (`NavonTextService` conforms) and re-enters `start` (cached units skip = resume); descriptor cleared on completion / user cancel / book delete, retained on provider failure |
| `BookTranslationViewModel` (`ViewModels/`) | `BookTranslationCoordinator` | Feature #56 WI-14 `@MainActor @Observable` UI-facing state for the translate-entire-book flow. Drives the confirm alert (`presentConfirm` loads `estimate` + shows alert), the status sheet (`startObserving` subscribes to the coordinator's progress stream and mirrors snapshots into `progress`), and the cancel alert (`requestCancel` opens the confirmation, `confirmCancel` propagates to the coordinator). One per surface (Book Details, library card, reader chrome); multiple VMs for the same book observe the same coordinator job |
| `ChapterReTranslateViewModel` (`ViewModels/`) | `NavonTextService` + `ChapterTranslationService` + `ChapterTranslationStore` | Feature #56 WI-15 `@MainActor @Observable` UI-facing state for the per-chapter re-translation flow. `presentPicker(...)` opens `ReTranslatePickerSheet` with the chosen unit + title + target language; `updateSelection(_:)` mutates the picker's `(providerProfileID, model, style, keepGlossary)` selection; `submit()` resolves the picker's `NavonTextModel` through the `RetranslateProviderResolving` boundary (`NavonTextService` conforms), runs the translation through `ChapterReTranslating` (`ChapterTranslationService` conforms, with the cache READ bypassed so a fresh row can't no-op the re-translate — Bug #341 atomic swap + Bug #342 canonical key: the cache-write replaces the ONE `book|unit|lang|prompt` row in place, the original translation survives every failure/cancel path, and an override re-translation is readable by bilingual mode on reopen), and fires `onTranslationApplied` so the host posts `.readerBilingualReTranslateApplied`. Picker override never mutates `the Hanlin model catalog` (acceptance criterion (f)) |
| `EPUBBilingualPipeline` (`Views/Reader/Bilingual/`) | `EPUBBilingualJS` + `EPUBBilingualOrchestrator` | Feature #56 WI-10 pure glue between the EPUB WKWebView's `bilingualEnumerate` message payload and the `BilingualReadingViewModel`'s `translationsByUnit` cache. `parseEnumeratePayload(_:)` decodes the raw `Any` body into an `EPUBBilingualEnumeratePayload` (`{requestedSectionIndex, blocks}`) — accepting BOTH the paged bare-array shape (`[{bid,text}]`, no section identity) and the continuous-scroll envelope (`{sectionIndex, blocks}`); the envelope preserves the section identity on an EMPTY result so the container clears ONLY that section's bucket instead of every bucket (Feature #71 WI-7 Gate-4 round-3 MEDIUM 1). `parseEnumerateMessage(_:)` is the flat-`[BilingualBlock]` convenience over it; `translationsByBid(blocks:translatedSegments:)` maps the VM's ordered segment array onto a `[bid: text]` lookup by position. No `@MainActor` — pure value transforms |
| `EPUBBilingualOrchestrator` (`Views/Reader/Bilingual/`) | `EPUBBilingualJS` + `EPUBBilingualPipeline` | Feature #56 WI-10 host-side `@MainActor @Observable` controller, one per open EPUB. Holds the current chapter's `[BilingualBlock]` list; emits enumerate / inject / clear JS for the bridge to evaluate. Stateless beyond the block list — the container drives transitions via `enumerateJS()` on `didFinish`, `updateBlocks(_:)` on the enumerate callback, `buildInjectJS(translatedSegments:)` when the VM's prefetch lands, and `clearJS()` on disable / chapter swap |
| `FoliateBilingualPipeline` (`Views/Reader/Bilingual/`) | `FoliateBilingualJS` + `FoliateBilingualOrchestrator` | Feature #56 WI-11 — AZW3/MOBI sibling of `EPUBBilingualPipeline`. Same two static functions (`parseEnumerateMessage(_:)`, `translationsByBid(blocks:translatedSegments:)`) with the same shapes; reuses the `BilingualBlock` value type so the enumerate → translate → inject contract is byte-identical across formats. Independent file so format-specific test invariants don't cross-contaminate |
| `FoliateBilingualOrchestrator` (`Views/Reader/Bilingual/`) | `FoliateBilingualJS` + `FoliateBilingualPipeline` | Feature #56 WI-11 — AZW3/MOBI sibling of `EPUBBilingualOrchestrator`. `@MainActor @Observable` controller, one per open AZW3/MOBI book. Owned by `FoliateBilingualContainerView`; emits enumerate / inject / clear JS that the container posts through `.foliateRequestBilingualEvalJS` for the live `FoliateSpikeView.Coordinator` to evaluate against its `WKWebView` |
| `FoliateBilingualContainerView` (`Views/Reader/`) | `FoliateSpikeView` + `FoliateBilingualOrchestrator` + `BilingualReadingViewModel` + `FoliateChapterTextProvider` | Feature #56 WI-11 — AZW3/MOBI host wrapper that adds the bilingual VM / orchestrator / setup-sheet wiring around the unchanged `FoliateSpikeView`. Owns the bilingual `@State`, the first-enable `BilingualSetupSheet`, and the notification plumbing (`.readerMoreBilingual` → toggle, `.foliateSectionLoaded` → enumerate, `.foliateBilingualBlocksEnumerated` → cache + prefetch, `.readerBilingualDidChange` → inject) that mirrors `EPUBReaderContainerView+Bilingual` for the live Foliate path |
| `BilingualDisplaySegmentMap` (`Services/Reader/`) | `BilingualTextRenderer`, `TXTReaderContainerView`, `MDReaderContainerView` | Feature #56 WI-12a pure `Sendable` value type — the TXT/MD source↔display UTF-16 offset map. Records ordered display segments tagged `.source(sourceRange:displayRange:)` or `.synthetic(displayRange:)`. `sourceOffset(forDisplayOffset:)` returns `nil` for synthetic ranges or out-of-bounds offsets; `displayOffset(forSourceOffset:)` clamps a past-end source position to display end. `identity(sourceLength:)` builds the 1:1 pass-through used when bilingual is off. WI-12b consumes the map in TXT/MD container offset-routing |
| `BilingualTextRenderer` (`Views/Reader/Bilingual/`) | `BilingualDisplaySegmentMap` | Feature #56 WI-12a pure interlinear builder for TXT/MD. `render(sourceText:sourceParagraphRanges:translatedSegments:)` returns the rendered `NSAttributedString` (source paragraphs interleaved with synthetic translation runs, each carrying the `decorationAttributeKey` attribute) plus the matching `BilingualDisplaySegmentMap`. Nil or empty translations fall back to source + identity map. Partial translations inject the prefix and leave the tail source-only (plan Decision 2's silent-source-fallback). WI-12b wires the renderer's output into the live TXT/MD UITextView |
| `BilingualParagraphRanges` (`Services/Reader/`) | `BilingualTextRenderer`, `BilingualDisplayPipeline` | Feature #56 WI-12b — pure paragraph-range scanner that splits a TXT/MD chapter's source text into UTF-16 paragraph ranges. Blank-line-separated content lines fuse into one paragraph (matches reflow conventions); blank lines + leading/trailing whitespace are excluded from ranges. Feeds the interlinear renderer's `sourceParagraphRanges` argument. Pure O(N) UTF-16 single-pass — covers CRLF / CJK / interspersed-blank-line edge cases |
| `BilingualAttributedStringComposer` (`Views/Reader/Bilingual/`) | `BilingualDisplaySegmentMap`, `BilingualTextRenderer` | Feature #56 WI-12b — typography-preserving interlinear composer. `compose(sourceAttributed:sourceParagraphRanges:translatedSegments:)` takes an already-typographed source `NSAttributedString` (font, line spacing, drop-cap, heading restyle) and interleaves synthetic translation runs at paragraph boundaries. Synthetic runs inherit the prior source paragraph's attrs + carry the `decorationAttributeKey`. Used by TXT's chapter-paged path so the chapter-start drop-cap + heading restyle survive the bilingual interleave |
| `BilingualDisplayPipeline` (`Views/Reader/Bilingual/`) | `BilingualTextRenderer`, `BilingualAttributedStringComposer`, `BilingualReadingViewModel` | Feature #56 WI-12b — `@MainActor` bridge between the bilingual VM state and the renderer/composer. `makeDisplay(...)` builds a fresh attrString from a plain `String` source; `compose(sourceAttributed:...)` preserves an upstream typographed attrString. Both off-path (no VM / disabled / no unit / no cached translation) returns the source + identity map — the byte-identical pass-through that gates the R-TXT-offsets risk |
| `BilingualOffsetRouter` (`Views/Reader/Bilingual/`) | `BilingualDisplaySegmentMap` | Feature #56 WI-12b — pure source↔display offset router for the TXT/MD container's bilingual surfaces. Helpers: `displayOffset(forSourceOffset:map:)`, `sourceOffset(forDisplayOffset:map:)`, `displayRange(forSourceRange:map:)` (segment-union projection — a source range that crosses an intervening synthetic block produces a spanning display range), `displayNSRange(forSourceNSRange:map:)`, `isSynthetic(displayOffset:map:)`. Identity-map mode is byte-identical to today's offset code |
| `BilingualTXTBridgeDelegateAdapter` (`Views/Reader/Bilingual/`) | `BilingualDisplaySegmentMap`, `TXTTextViewBridge` | Feature #56 WI-12b — `@MainActor` delegate wrapper that maps display-domain offsets the bridge reports (selection range, top-visible-char scroll offset) back to source-domain offsets via `BilingualOffsetRouter`, so the TXT VM keeps persisting positions in document source coordinates with bilingual on. A selection that starts inside a synthetic translation run is dropped; a scroll-into-synthetic projects to the end of the preceding source segment. Identity map (bilingual off) is a transparent pass-through |
| `TXTLoaderBackedChapterTextProvider` (`Services/Reader/`) | `ChapterTextProviding`, `TXTChapterContentLoader` | Feature #56 WI-12b — chapter-paged-mode `ChapterTextProviding` adapter that reads each chapter on demand via the live reader's `TXTChapterContentLoader` actor. Sibling to `TXTChapterTextProvider` (full-book-slicing). Re-enables bilingual mode for chapter-paged TXT, the mode WI-12a's `makeTextProvider` explicitly disabled because the VM's `textContent` is chapter-local in that mode |
| `PDFBilingualPanel` (`Views/Reader/Bilingual/`) | `PDFBilingualPanelState`, `BilingualLanguage`, `ReaderThemeV2` | Feature #56 WI-13 — PDF below-page bilingual translation panel. Stateless SwiftUI sub-view rendering the design's split-layout A1..A8: header (lang-glyph chip + page label + status suffix + chevron) + body switched on `PDFBilingualPanelState` (5 states: `.off` / `.loading` / `.translated([String])` / `.offline` / `.empty`). PDF is fixed-layout so the paragraph-interlinear renderer used by EPUB/Foliate/TXT/MD doesn't apply; the panel below the page is the entire user-visible bilingual surface for PDF. 260pt expanded / 38pt collapsed; attached to `PDFViewBridge` via SwiftUI's `.safeAreaInset(edge: .bottom)` so PDFKit's `autoScales` reflows the page rendering automatically |
| `PDFBilingualPanelState` (`Views/Reader/Bilingual/`) | `BilingualReadingViewModel`, `PDFChapterTextProvider` | Feature #56 WI-13 — pure synchronous derivation of the panel's 5-state matrix from the bilingual VM + the PDF's `(currentPage, pagesPerUnit, totalPages)` triple. Computes the current `TranslationUnitID` synchronously (mirrors `PDFChapterTextProvider.pageRanges` arithmetic) instead of reading the VM's async-updated `lastTriggerUnit`, so page-turn-in-flight doesn't flash stale translations (Gate-2 v5 round-1 H1). `.empty` keyed on "translated segments empty after fetch" OR "totalPages <= 0", NOT `unit == nil` (which would never fire for a real PDF — Gate-2 v5 round-1 M1) |
| `PDFReaderContainerView+Bilingual` (`Views/Reader/`) | `BilingualReadingViewModel`, `PDFChapterTextProvider`, `PDFBilingualPanel`, `PDFBilingualPanelState` | Feature #56 WI-13 — PDF host extension owning the bilingual VM lifecycle (lazy construction gated on `viewModel.isDocumentLoaded` + `totalPages > 0`), the `PDFChapterTextProvider` build, the prefetcher build (mirrors TXT/EPUB `makePrefetcher`), the first-enable setup sheet, the More-menu toggle observer, the retry observer (`.readerBilingualRetry`), and the `.safeAreaInset`-attached panel. On reopen of an already-enabled book, `ensureBilingualViewModel` kicks the initial `handlePositionChange` so the panel doesn't stick in `.loading` for the open page (Gate-4 round-1 H1). Mirrors `TXTReaderContainerView+Bilingual` / `MDReaderContainerView+Bilingual` / `EPUBReaderContainerView+Bilingual` structurally |

#### AI structured-document providers (`Features/AIAgent/Document/`)

Feature #177 WI-3 maps each mounted reader into `AIDocumentChunk` and
`AIDocumentSnapshot` values without flattening away source identity. TXT uses
document-global UTF-16 ranges from the same `UTF16TextSegmenter` as search;
Markdown receives the reader's canonical rendered text; PDF keeps one unit per
zero-based page (including empty pages); Readium keeps one unit per exact
reading-order href; and legacy Foliate exposes only bounded current-section
data with explicit exact/approximate precision. `AIDocumentProviderRegistry`
is main-actor isolated and keys registrations by `(fingerprint, readerToken)`;
generation-bearing detach tokens prevent an outgoing reader from clearing a
new mount. The live Foliate container creates its bounded legacy registration
on the first authoritative relocation, reads only that section through the
existing coordinator facade, refreshes the locator on every relocation, and
detaches during the host's existing teardown. PDFKit `PDFDocument` and Readium
`Publication` references remain
inside narrow main-actor facades; only strings, locators, and other Sendable
DTOs cross the provider boundary. PDF and Readium hosts attach after their live
document is unlocked/open and unregister deterministically on teardown.

Feature #177 WI-4 makes those structured values the production location
authority for reader AI. `ReaderAICoordinator` resolves the exact
`AIDocumentSessionID(fingerprintKey:readerToken:)`, listens for an exact-session
registry attach, and guards async refreshes with a generation token so a stale
snapshot cannot replace a newer relocation or reader. TXT and Markdown install
live registrations from their displayed text coordinate spaces (Markdown uses
`renderedText`); PDF, Readium EPUB, and legacy Foliate reuse their already-open
WI-3 providers and are never reopened for AI context. The shared
`AIDocumentContextResolver` implements Section, Chapter, and spoiler-safe
Book-so-far selection before applying scope-specific UTF-16 budgets. Section
preserves the established 2,500-unit current-passage window inside the exact
structured source unit. TXT/Markdown Chapter and EPUB's exact-resource
Chapter-equivalent use the larger 12,000-unit budget; PDF and legacy Foliate,
which have no exact structured chapter mapping, degrade completely to their
current-page/current-section semantics and the 2,500-unit Section budget.
Book-so-far keeps 12,000 units and remains recency-biased. An oversized
TXT/Markdown Chapter is centered on the reader's exact document-global UTF-16
position. Chat and Summarize both consume the resolved context; explicit
selection translation remains on the existing selection path.

Whole-book AI obtains an `AIWholeBookSourceManifest` from that same exact
provider session and reduces ordered structured chunks. The manifest retains
the identity of inaccessible units and whether enumeration has an unknown
remainder, allowing `WholeBookReducer` / `WholeBookRetrievalViewModel` to keep
their armed/reading/ready/partial phases while reporting overflow,
cancellation, and missing-source coverage honestly. Any virtual UTF-16 spans
shown by whole-book coverage describe only the transient reduction stream;
they are not navigation or document-location truth. Legacy Foliate therefore
remains partial unless it can enumerate the complete book.

#### AI-agent permissions (`Features/AIAgent/Permissions/`)

Feature #177 WI-5 adds an actor-isolated `AIAgentPreferencesStore` over the
existing `PreferenceStoring` seam. Its tolerant JSON model persists Allow / Ask
/ Deny decisions for semantic tool categories plus the independent read-ahead
mode, whose default is Never read ahead. `AIToolAuthorizationPolicy` is the one
typed decision point for category policy and delegates all location ordering to
the existing `AIReadingBoundaryPolicy`; it never reconstructs a flattened
position. A whole-book mode relaxes only that spoiler boundary, while the
operation's own permission remains in force. Destructive/remove-data actions
can be denied but can never be immediately allowed or remembered as Always
Allow.

`AIActionConfirmationBroker` owns pending checked continuations inside an
actor, publishes UI-neutral pending-request snapshots through `AsyncStream`,
and removes a request before resolving it. Request identity isolates concurrent
tool calls; task/turn cancellation, invalidation, and teardown resume pending
work as cancelled, while duplicate or late responses are harmless. The
`AIReadAheadAuthorizationBridge` withholds the structured chunk itself until
the boundary/category decision allows it or the matching confirmation resolves
successfully. WI-5 intentionally adds no settings or confirmation UI and does
not route the existing tools yet.

Feature #177 WI-6 routes every agent tool through
`AIAgentToolExecutionGate`, which composes the WI-5 preference, policy, and
confirmation seams. Production has no confirmation surface yet, so Ask fails
closed; tests can connect the broker directly to prove allow, deny, and
cancellation behavior. Existing library search/list/content tools now authorize
before touching their backends, and current-book content never falls back to a
closed-book flattened extractor.

`AILiveReaderToolContext` resolves only the exact WI-3 document session
`(fingerprint, readerToken)`. `AICurrentBookRetrievalBoundary` is the shared
spoiler boundary for current search, context/chapter/TOC, and annotation reads:
exact TXT/Markdown overlaps are clipped in structured UTF-16 coordinates,
page/resource candidates are atomic, unknown ordering fails closed, and
whole-book permission is the only boundary bypass. Read-only annotation tools
consume `AnnotationPersisting`, `HighlightPersisting`, and
`BookmarkPersisting`; they expose no mutation seam.

The reader registry additionally exposes `get_current_location`,
`get_current_context`, `get_current_chapter`, `get_table_of_contents`,
`search_annotations`, `get_annotations`, `open_location`, and `open_book`.
Navigation uses structured `Locator` values through
`AIReaderNavigationRouting`. Current-reader navigation includes the reader
token in the existing notification route so another mounted reader cannot
consume it; book opening goes through the normal library navigation path and a
one-shot pending-locator store claimed by the newly-created reader token and
released only after that exact session's document provider attaches. All tool outputs remain bounded and all async
paths check task cancellation before releasing content or navigation effects.

### 6. Data Layer (`vreader/Models/`)

SwiftData SchemaV10 entities (V9→V10 adds the additive optional `Book.sourceCanonicalKey: String?` — feature #108's converted-Kindle cross-platform identity, carried in the backup manifest; feature #109's NFC locator-key recompute runs as the launch-time `LocatorKeyBackfillMigration`, not a schema migration — see the App Layer note above):

- `Book` (fingerprintKey unique; gains `originalExtension: String?` in SchemaV5 for backup blob extension preservation; gains `fileState: String` and `blobPath: String?` in SchemaV6 for feature #47's lazy-load row state; gains `sourceCanonicalKey: String?` in SchemaV10 — feature #108's converted-Kindle source-bytes cross-platform identity, while the converted-EPUB `fingerprintKey` stays the local primary) → `ReadingPosition` (gains `vreaderLocatorData: Data?` in SchemaV8 — feature #42's engine-agnostic `VReaderLocator` envelope, stored as raw JSON `Data?` mirroring `Highlight.anchorData`; additive/optional → lightweight migration, no stage), `Highlight`, `Bookmark`, `AnnotationNote`, `BookCollection`, `ChatSession` (SchemaV9 cascade child)
- `ReadingSession`, `ReadingStats`
- `BookSource`, `ContentReplacementRule` (added in SchemaV4)
- `ChapterTranslation` (added in SchemaV7 — feature #56 bilingual-reading persistent translation cache; independent entity, no `@Relationship` to `Book`; `lookupKey: String` is the `@Attribute(.unique)` dedupe key joined from `bookFingerprintKey` + `unitStorageKey` + `targetLanguage` + `promptVersion` — Bug #342 dropped `providerProfileID` from the key (now provenance metadata only; one canonical translation shared by bilingual reading + re-translate), with a lazy in-store migration for pre-#342 rows)
- `ChatSession` (added in SchemaV9 — feature #88 AI conversation sessions; a `Book.chatSessions` cascade child, one row per persisted chat thread keyed by `bookFingerprintKey`. The conversation is stored as a `ChatSessionPayload` Codable envelope encoded to a `payloadData: Data?` blob — decoupled from the non-Codable runtime `ChatMessage`/`ChatCitation` types; encode-never-wipes + version-gated decode. Carries `title` + `lastMessageSnippet` + `messageCount` + `createdAt`/`updatedAt` for the session list. `PersistenceActor+ChatSessions` is the CRUD seam; `AIChatViewModel`'s session lifecycle (load / lazy-create-on-first-turn / settled-turn save / switch·new·rename·delete transitions) runs every session-mutating op through one serialized async lane so they cannot interleave across `await`s — feature #88 WI-3. The UI is a Chat-tab `ChatSessionBar` (active title + chevron + "New", WI-4) whose chevron opens a `ConversationsSheet` (WI-5 — the New-conversation row + the session list with switch / inline-rename / delete + a first-chat empty state); both are book-chat-only) The app no longer opens these conversations: chats belong to Hanlin. Rows, their backup and restore are kept unchanged.

`PersistenceActor.fetchAllBooksForBackup() -> [BackupBookProjection]` (in `PersistenceActor+Backup.swift`) returns a Sendable value-type view of every book — used by feature #46's WebDAV backup to emit `library-manifest.json` without leaking `@Model` instances across the actor boundary. Legacy V4 rows (no `originalExtension`) coalesce to the canonical extension for their format.

**Feature #47 — Selective picker + lazy-load (data layer)**: backend complete (WI-3 + WI-4 + WI-5 partial); UI picker + WebDAVProvider integration in WI-6; final acceptance + Docker-test follow-ups in WI-7. `Book.fileState` enum mirrors `BookFileState`: `.local` (bytes present, default), `.remoteOnly` (row exists, blob on server, no local bytes), `.downloading` (lazy fetch in flight), `.failed` (lazy fetch errored — retryable), `.missingRemote` (server lost the blob — needs re-upload, not re-download). `LibraryBookItem` carries the projection so row UI branches on `isReadable` / `needsDownload` / `canShare`. `PersistenceActor+RemoteOnly.swift` adds the bulk insert + state mutation helpers the lazy-download coordinator + `SelectiveRestoreCoordinator` use. The lazy-download coordinator's `bookFileStateDidChange` notification refreshes library rows after reconcile flips an orphaned `.downloading` row to `.failed`.

**Feature #46 — WebDAV materializing restore (data layer)**: backup ZIPs now carry an additional `library-manifest.json` section (one `BackupLibraryEntry` per book, including content-addressed `blobPath`). On `backup`, `WebDAVProvider` uploads each missing book blob atomically — `WebDAVBlobStore` PUTs to `Asufot/uploads/tmp/<uuid>.part`, PROPFIND-verifies the size, then `MOVE`s into the canonical `VReader/books/<format>/<sha256>_<byteCount>.<ext>` path. Repeat backups skip already-published blobs via PROPFIND-by-size dedupe. On `restore`, when the manifest is present and a `BookImporter` is wired in (production: via `\.bookImporter` SwiftUI Environment), `BookFileMaterializer` downloads + verifies + imports each missing blob before metadata sections apply. v1-format backups (no manifest) restore as before — books silently skipped if missing locally. The 412 response from `MOVE Overwrite: F` is treated as "blob already converged" (content-addressing). 501 from `MOVE` raises `BackupBlobStoreError.serverCapabilityMissing` — no silent atomicity loss.

**Feature #89 — AI conversations backup (data layer)**: backup ZIPs carry an
additive `ai-conversations.json` section (`BackupAIConversationsEnvelope` +
`BackupChatSession` in `vreader/Services/Backup/BackupAIConversations.swift`)
that round-trips the #88 `ChatSession` rows so AI history survives device loss.
`BackupDataCollector.collectAIConversations` emits every session via
`PersistenceActor.fetchAllChatSessionsForBackup()` (a Sendable value-type
projection — the raw `ChatSessionPayload` message blob is carried byte-exact as
`messagesPayloadData: Data?`, never a lossy String transcode); `BackupDataRestorer`
ingests via `decodeAndValidate` → `PersistenceActor.restoreAIConversations(_:)`
(both new methods in `PersistenceActor+ChatSessionsBackup.swift`). Restore UPSERTs
by the unique `sessionId`, always re-keys `bookFingerprintKey` to the backup
("backup value wins"), re-associates `row.book` when the book is present locally
and clears it (`row.book = nil`) when absent (the session stays queryable by key),
and honors the #88 `ChatSessionPayloadMapper.isReadable` never-clobber so a
future-version blob is preserved. Additive + version-tolerant, the #58
reading-history precedent.

Backup section JSONs (`vreader/Services/Backup/BackupSectionDTOs.swift`) are
versioned via the `BackupVersionedEnvelope` protocol. The global
`kBackupCurrentSchemaVersion` is **3** (v2 added reading-history #58, v3 added
ai-conversations #89); `decodeAndValidate` accepts
`kBackupAcceptedSchemaVersions = [1, 2, 3]` and raises
`BackupRestoreError.unsupportedSchemaVersion` for any newer (v4+) section, so a
future archive can't silently half-apply on an older client. The additive
sections are forward-compatible: an older archive simply lacks the newer JSON
entry and the restore loop `try?`-skips it.

Within schema 3, iOS adds optional `anchor` on highlights and `vreaderLocator`
on positions. Both keep plain `locatorJSON` for older readers and Android.
Restore reserves UUID and exact anchor matches before trying a unique
profile and selected-text match for a missing anchor. It checks both engine
and embedded position fields against the plain locator and updates the
position and last-opened date in one context. The
[backup contract](../contracts/identity/backup-format.md) describes fallback rules.

Key types:

- `DocumentFingerprint` — `{format}:{SHA256}:{byteCount}` deterministic identity
- `Locator` — universal position: href+progression+CFI (EPUB/AZW3), page (PDF), UTF-16 offset (TXT/MD)
- `AnnotationAnchor` — format-agnostic location encoding for highlights/bookmarks
- `FormatCapabilities` — per-`BookFormat` capability matrix (selection, highlights, search, TTS, native pagination, unified reflow, TOC, annotations) consulted by the dispatcher and feature gates

## Notification Bus (`vreader/Views/Reader/ReaderNotifications.swift`)

All cross-component communication uses NotificationCenter:

| Notification                   | Payload              | Direction                                               |
| ------------------------------ | -------------------- | ------------------------------------------------------- |
| `.readerContentTapped`         | nil                  | Bridge → Container (toggle chrome)                      |
| `.readerPositionDidChange`     | `Locator`            | Format container → ReaderContainerView → AI coordinator |
| `.readerNavigateToLocator`     | `Locator`            | Container → Format container                            |
| `.readerTextSelected`          | `TextSelectionInfo`  | Bridge → Container (active selection state)            |
| `.readerHighlightRequested`    | `TextSelectionInfo`  | Bridge → Container                                      |
| `.readerSelectionPopoverRequested` | `TextSelectionInfo` (object) | Bridge → `SelectionPopoverPresenterModifier` (Feature #60 WI-7c1). Bridges that have swapped to the popover suppress their legacy `UIMenu` and post this instead; the presenter mounts `SelectionPopoverView` (WI-7a) as a sheet and routes taps through `SelectionPopoverActionRouter` (WI-7b). |
| `.readerHighlightRemoved`      | UUID string          | HighlightListVM → Container                             |
| `.readerHighlightsDidImport`   | fingerprintKey       | Importer → format containers (refresh persisted highlights) |
| `.readerAnnotationsDidChange`  | nil                  | `PersistenceActor` (after a successful highlight/bookmark/annotation add·remove·update save) → AI Chat `ChatAnnotationCache` (Feature #86 WI-2). The single **mutation-complete** bus — posted from the actor chokepoints so it covers every caller (rule 50), unlike the request-time `.reader*Requested` notifications which fire before persistence lands. Observers register on `.main` and refetch by book key. |
| `.readerDidClose`              | fingerprintKey       | ViewModel → LibraryView                                 |
| `.readerAnnotationRequested`   | `TextSelectionInfo`  | Bridge → Container                                      |
| `.readerDefineRequested`       | `TextSelectionInfo`  | Bridge → Container (dictionary)                         |
| `.readerTranslateRequested`    | `TextSelectionInfo`  | Bridge → Container (AI translate)                       |
| `.searchHighlightClear`        | nil                  | SearchViewModel → Bridges                               |
| `.readerPreviousPage`          | nil                  | `ReaderTapZoneRouter` (left-zone tap in `.paged` layout) → format container's `onReceive` consumer. Bug #239 / GH #988 restored this producer after feature #54 WI-3 unmounted the legacy `TapZoneOverlay` overlay; native bridges' tap recognizers / WKWebView JS handlers now route through the router. |
| `.readerNextPage`              | nil                  | `ReaderTapZoneRouter` (right-zone tap in `.paged` layout) → format container's `onReceive` consumer. Mirror of `.readerPreviousPage`. Foliate (AZW3/MOBI) additionally observes on the spike coordinator and evaluates `readerAPI.next();` against the live WKWebView. |
| `.readerOpenContents`          | nil                  | `ReaderBottomChrome` toolbar → ReaderContainerView (Feature #62 — opens `TOCSheet` on the Contents tab) |
| `.readerOpenNotes`             | nil                  | `ReaderBottomChrome` toolbar → ReaderContainerView (Feature #62 — opens `HighlightsSheet` on the All filter) |
| `.readerOpenDisplay`           | nil                  | `ReaderBottomChrome` toolbar → ReaderContainerView (Feature #60 WI-6b — opens reader settings) |
| `.readerOpenAI`                | nil                  | `ReaderBottomChrome` toolbar → ReaderContainerView (Feature #60 WI-6b — opens the AI assistant when configured) |
| `.readerMoreReadAloud`         | nil                  | `ReaderMorePopover` → ReaderContainerView (Feature #60 WI-6c — starts read-aloud / TTS) |
| `.readerMoreToggleAutoTurn`    | nil                  | `ReaderMorePopover` → ReaderContainerView (Feature #60 WI-6c — flips `ReaderSettingsStore.autoPageTurn`) |
| `.readerMoreBookDetails`       | nil                  | `ReaderMorePopover` → ReaderContainerView (opens the `BookDetailsSheet`, feature #61) |
| `.readerMoreShareBook`         | nil                  | `ReaderMorePopover` → ReaderContainerView (Feature #60 WI-6c — presents the system share sheet for the book file) |
| `.readerMoreExportAnnotations` | nil                  | `ReaderMorePopover` → ReaderContainerView (Feature #62 — opens `HighlightsSheet` on the Highlights filter, which carries the export button) |
| `.readerMoreBilingual`         | nil                  | `ReaderMorePopover` → format containers (Feature #56 WI-8 — tap the bilingual row; per-format containers route to `BilingualReadingViewModel.setEnabled(...)`, or to AI Settings when bilingual is `.unavailable`) |
| `.readerMoreReTranslateChapter` | nil                 | `ReaderMorePopover` → `ReaderContainerView` (Feature #56 WI-8/WI-15 — tap the conditional re-translate row; `ReaderContainerView+ReTranslate` constructs the `ChapterReTranslateViewModel`, refreshes the provider-profile list, and raises `ReTranslatePickerSheet`) |
| `.readerBilingualReTranslateApplied` | `["fingerprintKey": String, "unit": TranslationUnitID, "segments": [String]]` | `ChapterReTranslateViewModel` → per-format reader containers (Feature #56 WI-15 — a re-translation succeeded; the active container updates its `BilingualReadingViewModel.applyReTranslateResult(_, for:)` so the open chapter re-renders with the fresh segments) |
| `.readerBilingualDidChange`    | `["fingerprintKey": String, "isEnabled": Bool, "targetLanguage": String, "granularity": String]` | `BilingualReadingViewModel` → format renderers + parent reader chrome (Feature #56 WI-7b/WI-10/WI-11 — bilingual toggled on/off, language changed, or a unit's translation became available; renderers re-inject or clear the interlinear translation, the parent `ReaderContainerView` mirrors `isEnabled` + `targetLanguage` into `bilingualActive` / `bilingualLanguage` so the `BilingualPill` and More-menu row paint without crossing the host boundary) |
| `.readerSessionTimeDidChange`  | `["fingerprintKey": String, "display": String]` | `ReaderLifecycleHelper.updateTimeDisplays` → `ReaderContainerView` (Feature #101 WI-2b — the ~1-post/min live session display, mirrored into book-keyed `currentSessionDisplay` so Book details' "This session" row has the latest value at sheet-open; `""` while the session formatter returns nil) |
| `.readerMoreTranslationSettings` | `["fingerprintKey": String, "bookTitle": String]` | More-menu settings row + bilingual pill → per-format bilingual hosts (Feature #99 — keyed re-entry; the host presents the edit-framed `BilingualSetupSheet`. Every More-menu row post now carries `fingerprintKey`; only this one REQUIRES filtering) |
| `.readerBilingualRetranslateStarted` | `["fingerprintKey": String, "language": String, "previousLanguage": String]` | Host edit-confirm → `ReaderContainerView` (Feature #99 — a NEW target language was applied; the container floats the transient `BilingualRetranslateBanner` under the top chrome, ~4s) |
| `.readerBilingualPrefetchDidChange` | `["fingerprintKey": String, "inFlightUnits": Set<TranslationUnitID>]` | `BilingualReadingViewModel.setInFlight(_:)` → format renderers (Feature #77 WI-1 — the single funnel for EVERY `inFlightUnits` mutation posts the FULL current in-flight set so a renderer can authoritatively draw or clear the inline loading shimmer. The full-set (not delta) payload is deliberate: a cancel/retry that removes a unit OUTSIDE the start/finish path would otherwise leak a stale shimmer) |
| `.readerBilingualRetry`        | nil | PDF below-page bilingual panel offline-state Retry button → `PDFReaderContainerView+Bilingual` (Feature #56 WI-13 — host calls `BilingualReadingViewModel.retryUnit(currentUnit)`, scoped to the current page's unit, NOT the whole-book `resetTriggerState()`) |
| `.readerBilingualSectionMaterialized` | `["fingerprintKey": String, "spineIndex": Int]` | `EPUBContinuousScrollCoordinator` (via `EPUBContinuousScrollConfig.onSectionMaterialized`) → `EPUBReaderContainerView+ContinuousBilingual` (Feature #71 WI-7 — a stitched chapter section materialized in EPUB continuous-scroll mode; the modifier drives a SECTION-SCOPED enumerate `bilingualEnumerateJS(spineIndex:)` through the live evaluator, then prefetches + injects THAT section's own unit. Posted with no View capture from the long-lived config closure) |
| `.readerBilingualSectionEvicted` | `["fingerprintKey": String, "spineIndex": Int]` | `EPUBContinuousScrollCoordinator` (via `EPUBContinuousScrollConfig.onSectionEvicted`, fired only on a successful far-side remove eval) → `EPUBReaderContainerView+ContinuousBilingual` (Feature #71 WI-7 — a stitched chapter section was evicted from the continuous-scroll DOM; the modifier drops that section's `EPUBBilingualOrchestrator.blocksBySection` bucket so per-section caches don't accumulate) |
| `.readerOpenAITranslate`       | nil | PDF below-page bilingual panel offline-state "Open AI tab" button → ReaderContainerView (Feature #56 WI-13 — gated on `resolvedAICoordinator.isAIAvailable`; resets `translationViewModel` then sets `aiInitialTab = .translate` + `showAIPanel = true` to open the AI Translate tab cold without a selection) |
| `.readerAskAIRequested`        | `TextSelectionInfo` (`userInfo` may carry `selectionRequestToken`) | `SelectionPopoverActionRouter` ("Ask AI") → ReaderContainerView (Feature #78 — parks the selection in `pendingAskAIText`, targets `aiInitialTab = .chat`, then opens the AI panel (available) or routes to the #82 readiness sheet (unconfigured — seed survives the handoff); the `onChange(showAIPanel)` drain seeds the chat input AFTER `ensureAIReady`. Observed via `ReaderAskAIReadObserver`) |
| `.readerReadAloudRequested`    | `TextSelectionInfo` | `SelectionPopoverActionRouter` ("Read") → ReaderContainerView (Feature #78 — `ttsService.startSpeaking(text:fromOffset:)`, preempts any active book-reading session, no resume) |
| `.readerPDFListenFromHereRequested` | `TextSelectionInfo`; `userInfo`: `readerToken`, `selectionRequestToken` or `highlightID` with optional `highlightAnchor` | PDF position candidate (see Narration): `SelectionPopoverActionRouter` or the saved-highlight dismissal handoff → `PDFReaderContainerView.handlePDFListenFromHereRequest`; resolves the live native selection or revalidated saved anchor without inventing TXT offsets. |
| `.readerPDFListenFromHereResolved` | `ReadrPDFTextTarget?` (nil when unavailable); `userInfo`: `readerToken`, `fingerprintKey`, optional `pdfDocumentIdentity` | PDF position candidate: PDF host → `ReaderAskAIReadObserver` → `ReaderContainerView.listenFromPDFPosition`; reader/book ownership precedes cancellation of the old intent, then document/provider validation and continued narration or explicit unavailable feedback. |
| `.foliateBilingualBlocksEnumerated` | `["blocks": [BilingualBlock], "fingerprintKey": String]` | `FoliateSpikeView.Coordinator` → `FoliateBilingualContainerView` (Feature #56 WI-11 — AZW3/MOBI live `bilingualEnumerate` JS message parsed into `[BilingualBlock]`; the container caches blocks on the orchestrator and asks the bilingual VM to prefetch translations for the current unit) |
| `.foliateRequestBilingualEvalJS` | `["js": String, "fingerprintKey": String]` | `FoliateBilingualContainerView` → `FoliateSpikeView.Coordinator` (Feature #56 WI-11 — request the live Foliate WKWebView to evaluate an enumerate / inject / clear JS payload; mirrors the `.foliateRequestAnnotationJSCreate` / `.foliateRequestAnnotationJSDelete` seam) |
| `.foliateRequestSeekFraction`  | `["fraction": Double, "fingerprintKey": String]` | `FoliateBilingualContainerView` (bottom-chrome scrubber) → `FoliateSpikeView.Coordinator` (Bug #260 — the AZW3/MOBI reading-progress scrubber seek; the Coordinator evaluates `readerAPI.goToFraction(<clamped>)`, JS built by pure `FoliateBottomChromeSeek`; dedicated channel mirroring the Bug #239 `.readerNextPage` / `.readerPreviousPage` precedent) |
| `.foliateBookReadyTOC`         | `["toc": [FoliateTOCItem], "fingerprintKey": String]` | `FoliateSpikeView.Coordinator` → `FoliateBilingualContainerView` (Bug #262 — the live AZW3/MOBI TOC source; `book-ready` already carries the parsed `toc`, posted here when non-empty so the container can build Contents. `ReaderTOCFactory.buildTOC` has no Foliate file parser, so this is the only AZW3/MOBI TOC source) |
| `.foliateTOCAvailable`         | `["entries": [TOCEntry], "fingerprintKey": String]` | `FoliateBilingualContainerView` → `ReaderContainerView` (Bug #262 — the `.foliateBookReadyTOC` tree converted via `FoliateTOCConverter` into flat `[TOCEntry]`; the host sets `tocEntries` so the Bug #260 bottom-chrome Contents button lists chapters) |
| `.foliateRequestSeekTarget`    | `["target": String, "fingerprintKey": String]` | `FoliateBilingualContainerView` → `FoliateSpikeView.Coordinator` (Bug #262 — a shared TOC/Notes/Highlight row tap relayed from `.readerNavigateToLocator`; `target` is the locator's CFI (preferred) or EPUB-style href, resolved by pure `FoliateNavSeek.navigationTarget`; the Coordinator evaluates `readerAPI.goTo('<escaped>')`. Mirrors the `.foliateRequestSeekFraction` channel) |
| `.foliateSectionLoaded`        | `["sectionIndex": Int, "fingerprintKey": String]` | `FoliateSpikeView.Coordinator` → `FoliateBilingualContainerView` (Feature #56 WI-11 — Foliate-js `section-load` event surfaced so the bilingual container refreshes its enumerate payload against the freshly-rendered section) |
| `.readerBookTranslationProgressDidChange` | `["fingerprintKey": String, "completed": Int, "total": Int, "phase": String]` | `BookTranslationCoordinator` → reader / library (Feature #56 WI-14 producer — every `BookTranslationProgress` snapshot fires this; the `ReaderTranslateBanner` and `LibraryCardTranslateBadge` observe it filtered by `fingerprintKey`) |
| `.readerBookTranslationTextProviderAvailable` | `["fingerprintKey": String]`, `object: any ChapterTextProviding` | per-format reader containers (TXT/MD/EPUB/Foliate via `ensureBilingualViewModel`) → `ReaderContainerView` (Feature #56 WI-14 — published once the format's `ChapterTextProviding` adapter is built; the host caches it so the Book Details "Translate entire book…" entry point can hand it to `BookTranslationViewModel` without bubbling per-format internals upwards) |
| `.epubFootnoteDetected`        | footnote ref         | EPUB bridge → Container (footnote popup)                |
| `.bookFileStateDidChange`      | `["fingerprintKey","state"]` | LazyDownloadCoordinator (reconcile) → LibraryView (refresh row, feature #47) |
| `.libraryRowTappedWhileNotLocal` | `["fingerprintKey","fileState"]` | LibraryView → BookDownloadSheet (future, #47 WI-6) |
| `.bookDidImport`               | `["fingerprintKey"]`         | BookImporter (after persist, new + duplicate paths) → LibraryView (force-refresh; bug #197) |
| `.openReadingStatsRequested`   | nil                          | `SettingsView` profile-card Stats pill → `SettingsView` itself (feature #67 WI-4 — Settings sheet hosts both the post site and the observer; the observer presents `ReadingDashboardView` as a sheet over the `.modelContext` container's aggregator). Lives in `vreader/Services/SettingsNotifications.swift` (the file is app-shell scoped, not reader-bridge scoped — `ReaderNotifications.swift` is documented as reader coordination only). |

## Shared Reader UI State (Phase R3)

`TextReaderUIState` (`@Observable`) holds UI state shared between TXT and MD containers:

- Highlight/annotation state: `scrollToOffset`, `highlightRange`, `highlightIsTemporary`, `persistedHighlightRanges`, `pendingAnnotationInfo`, `annotationNoteText`
- Pagination state: `pageNavigator`, `pagedCurrentPage`, `autoPageTurner`
- Reading progress: `readingProgress`
- Helper methods: `syncPagedState()`, `updatePagination()`, `updateAutoPageTurner()`, `refreshPersistedHighlights()`

Conforms to `ReaderNotificationHandlerStateProtocol` so `ReaderNotificationModifier` mutates it directly. Note: TXT extraction is partial — `TXTReaderContainerView` still holds some legacy `@State` alongside `uiState` and a follow-up pass would consolidate it.

Format-specific state remains in each container:

- TXT: chunking, chunk offsets, attributed string building, large-file detection
- MD: rendered attributed string (from `MDReaderViewModel`)

## Highlight System (Phase R4a/R4b)

`HighlightRenderer` protocol defines format-agnostic visual operations: `apply(record:)`, `remove(id:)`, `restore(records:)`.

| Adapter                 | Format    | Mechanism                                                                           |
| ----------------------- | --------- | ----------------------------------------------------------------------------------- |
| `TextHighlightRenderer` | TXT, MD   | Mutates `TextReaderUIState.persistedHighlightRanges`                                |
| `EPUBHighlightRenderer` | EPUB      | Generates CSS Highlight API JS via `onInjectJS` callback                            |
| `PDFHighlightRenderer`  | PDF       | Creates/removes `PDFAnnotation` objects; tracks `highlightId → [PDFAnnotation]` map |
| _(none yet)_            | AZW3/MOBI | Selection capture + CFI anchoring landed; `FoliateHighlightRenderer` exists for SVG-overlay JS but is not yet wired as a `HighlightRenderer` adapter. AZW3 highlight create/restore are TODO/no-op placeholders today. |

`HighlightCoordinator` orchestrates the highlight lifecycle:

- `create()` — persists via `HighlightPersisting`, then calls `renderer.apply()`
- `handleRemoval()` — calls `renderer.remove()`, re-fetches, calls `renderer.restore()`
- `restoreAll()` — fetches from persistence, calls `renderer.restore()`

Each container creates its format-specific renderer and coordinator:

- TXT/MD: via `ReaderNotificationModifier` (handles `readerHighlightRequested` / `readerHighlightRemoved`)
- EPUB: coordinator for persistence, renderer for JS injection
- PDF: coordinator + renderer with annotation map (fixes bug #87: highlight deletion)

## Key Design Patterns

1. **Bridge** — UIKit views (UITextView, WKWebView, PDFView) wrapped in `UIViewRepresentable` with Coordinator for delegate/gesture handling
2. **Coordinator** — Complex multi-subsystem flows managed by dedicated coordinator objects (AI, Search, Unified, Highlight)
3. **Protocol injection** — `LibraryPersisting`, `BookImporting`, `PreferenceStoring`, `TTSProviderProtocol`, `HighlightRenderer` enable testing
4. **Actor isolation** — `PersistenceActor` serializes all SwiftData writes; `TXTService` is actor-isolated
5. **Deferred setup** — AI is wired on first AI/TTS invoke. The search service+VM are prepared eagerly on reader open (`ReaderSearchCoordinator.prepareEagerly()`, bug #79) so the first search shows the real field immediately rather than a "Preparing search…" placeholder; the cold SQLite open is `nonisolated` and runs off the MainActor (a detached task) so eager prep never stalls reader open (bug #89). Background full-text *indexing* is still deferred to `setup()` (fired by `ensureSearchReady()` when the search sheet first opens). TXT TOC is also eager on reader open so the chapter progress bar has data in legacy mode.
6. **Observer** — NotificationCenter decouples format-specific readers from chrome and coordinators
7. **Shared state extraction** — `TextReaderUIState` eliminates duplicated `@State` between TXT/MD containers (Phase R3)
8. **Format adapters** — `HighlightRenderer` protocol with per-format adapters decouples highlight lifecycle from rendering mechanism (Phase R4a)
9. **Extension splitting** — Container views and bridges decomposed into `+Highlights`, `+Navigation`, `+Overlays`, `+Helpers` extensions. Core wiring stays in the main file; subviews and action methods live in extensions (Phase R5a/R5b)
10. **Lifecycle composition** — `ReaderLifecycleHelper` owns session tracking, periodic flush, time display, and close/background/foreground sequences. Each format VM composes one instance and delegates shared lifecycle calls (Phase R6)

## Performance Optimizations

| Optimization                      | Target                                      |
| --------------------------------- | ------------------------------------------- |
| Sample-based encoding (8KB)       | Fast TXT open for non-UTF-8 files           |
| Chunked reader (UITableView)      | Large TXT files (>500K UTF-16)              |
| Deferred coordinator setup        | AI wired on invoke; search service+VM prepared eagerly on reader open (off-MainActor cold open, bug #79/#89), indexing deferred to first sheet open. TXT TOC stays eager for the chapter progress bar |
| Persistent FTS5 index             | Skip re-indexing on subsequent opens        |
| Off-main-thread attributed string | Non-blocking TXT/MD rendering               |
| PaginationCache                   | Avoid redundant TextKit layout passes       |
| Non-contiguous layout             | TextKit 1 performance for large documents   |

## File Organization

```
vreader/
├── App/                    # VReaderApp, ContentView
├── Models/                 # SwiftData models, DocumentFingerprint, Locator
├── ViewModels/             # LibraryViewModel, format ViewModels
├── Views/
│   ├── LibraryView.swift   # Library grid/list
│   ├── Reader/             # Reader container, format containers, bridges
│   │   └── Annotations/    # TOCSheet, HighlightsSheet, AnnotationsSheetRoute (feature #62)
│   ├── Annotations/        # AddNoteSheet, AnnotationEditSheet
│   ├── Settings/           # SettingsView, ReaderSettingsPanel
│   └── Stats/              # ReadingDashboardView, StatsTimeWindowBar, StatsPerBookTable (feature #58 WI-6a); StatsCustomRangePicker + state (WI-6b)
├── Services/
│   ├── PersistenceActor.swift
│   ├── TXT/                # TXTService, TXTFileLoader
│   ├── EPUB/               # EPUBParser, EPUBTypes
│   ├── Search/             # SearchService, FTS5, extractors
│   ├── AI/                 # Translation pipeline, app tools for Hanlin
│   ├── TTS/                # TTSService, providers
│   ├── Backup/             # WebDAV, BackupProvider
│   ├── Import/             # BookImporter
│   ├── Export/             # AnnotationExporter
│   ├── Locator/            # LocatorFactory, position resolution
│   ├── OPDS/               # OPDSClient, OPDSParser
│   ├── Sync/               # SyncService, SyncStatusMonitor
│   ├── AZW3/              # MOBICoverExtractor (native PDB/MOBI header parsing)
│   ├── Foliate/            # FoliateURLSchemeHandler, FoliateMessageParser, FoliateTypes, JS/
│   ├── Unified/            # PaginationCache, TextKit2 helpers
│   └── TextMapping/        # Transforms, offset mapping
└── (no Plugins/ directory — BookSource views are in Views/BookSource/)
```

## Verification Harness (`vreaderUITests/Verification/`)

DEBUG-only XCUITest harness that exercises 13 features' UI surfaces end-to-end
on iPhone 17 Pro Simulator for autonomous device verification. Shipped as
feature #45 in WI-1 (PR #581) → WI-2 (PR #584) → WI-3 (PR #587) → WI-4
(this WI).

```
vreaderUITests/Verification/
├── Helpers/
│   ├── VerificationDebugBridgeHelper.swift    # Wraps vreader-debug:// commands
│   └── VerificationSettingsHelper.swift       # Reader settings panel navigation
├── Feature11EPUBHighlightVerificationTests.swift
├── Feature21PaginatedModeVerificationTests.swift
├── Feature23TXTTocVerificationTests.swift
├── Feature27ReplacementRulesVerificationTests.swift
├── Feature28ChineseConversionVerificationTests.swift
├── Feature29WebDAVVerificationTests.swift
├── Feature31AutoPageTurnVerificationTests.swift
├── Feature34CollectionsVerificationTests.swift
├── Feature35AnnotationsExportVerificationTests.swift
├── Feature36OPDSVerificationTests.swift
├── Feature37PerBookSettingsVerificationTests.swift
├── Feature40TTSSentenceHighlightVerificationTests.swift
└── Feature41TTSAutoScrollVerificationTests.swift
```

### Conventions

- **`test_verify_` method prefix** — XCTest discovers methods starting
  with `test`; the `_verify_` infix preserves the descriptive feature
  slug for grep-friendly mapping (`test_verify_feature_<NN>_<scenario>`).
  The verification harness runs on its own cadence by `-only-testing:
  vreaderUITests/<Class>` invocations or by the named `Verification`
  test plan: `xcodebuild test -scheme vreader -testPlan Verification`
  (Feature #45 WI-6). The plan lives at `TestPlans/Verification.xctestplan`
  and selects exactly 25 `test_verify_*` per-method identifiers across
  the 13 classes listed below; the default plan
  `TestPlans/All.xctestplan` runs the full `vreaderTests` + `vreaderUITests`
  suites on no-flag `xcodebuild test` / `Cmd+U`. Bug #192 (GH #686, 2026-05-15) fixed an earlier
  shape where these methods used a plain `verify_` prefix — they were
  XCTest-invisible and the entire 13-class verification suite had
  been silently no-opping (`Executed 0 tests` + `TEST SUCCEEDED` =
  vacuous pass). The rename to `test_verify_*` made them discoverable.
- **Feature #177 core contract lane** — the standalone XcodeGen spec
  `Feature177Core.project.yml` defines a `Feature177CoreTests` logic-test target
  that compiles the production files under
  `vreader/Features/AIAgent/Core/` plus their small value-type dependencies
  directly, with no host app or package dependencies. The dedicated
  `Feature177Core` scheme therefore exercises the same source used by the app
  without even loading the main project's package graph, and without building
  `vreader`, `vreaderUITests`, Readium, or MLX. The focused CI
  path uses a five-minute execution watchdog and disables automatic Xcode test
  diagnostics; broader `vreader` test workflows remain independently
  configurable through `scripts/run-tests.sh` environment variables.
- **Feature #177 mapping lane** — `Feature177Mapping.project.yml` is a second
  package-free logic-test project for WI-3's framework-independent mapping,
  cancellation, precision, and live-registry decisions. It deliberately omits
  the PDFKit/Readium facade implementations; those compile in the real-app gate.
  This keeps `Feature177Core.project.yml` unchanged and preserves its fast
  two-suite contract lane. The workflow's separate WI-3 regression input builds
  the generated app project once and runs only the affected TXT/Markdown search,
  PDF locator/bridge, and Readium navigation/host suites.
- **`@MainActor final class XCTestCase`** — verification tests touch
  the SwiftUI element tree which is main-actor-isolated.
- **Seed via `launchApp(seed:)`** — `.warAndPeace` / `.mdTOC` for tests
  that need real content; `.books` for UI-surface-only tests.
- **`XCTSkip` for capability gates** — features gated by
  `FormatCapabilities` (e.g., autoPageTurn on TXT) skip gracefully
  rather than fail.
- **`XCTSkip` for env-var-gated live tests** — WebDAV/OPDS live-server
  tests skip unless `CI_WEBDAV_URL` / `CI_OPDS_URL` are set.
- **RED-proof catalog** at `dev-docs/verification-red-checks.md`
  records evidence that each `test_verify_` method correctly fails when
  its production seam is broken.

### Why no auto-discovery

vreader's default `xcodebuild test` gate runs `vreaderTests/` only
(skipping UITests via `-only-testing:vreaderTests`). The verification
harness is heavier (each test launches the app + drives gestures) and
runs on its own cadence via the verify cron. Auto-discovery from the
default scheme would slow every dev unit-test run by minutes for no
incremental signal.


## Android App (`android/` — feature #106 foundation bar)

vreader's Android app is a **second, independently-shippable native app**
(Kotlin + Jetpack Compose), NOT a cross-platform rewrite (ADR-0001). It
shares the identity / locator / cache-key / backup **contracts**
(`contracts/`) with iOS so a book is identified, a position located, and a
translation keyed identically on both platforms. Build topology is a
self-contained Gradle project under `android/` (the iOS app uses
xcodegen/`project.yml` at the repo root; the two builds never overlap).

> **Foundation-bar status.** The non-UI **plumbing** of #106 has shipped
> (`android/v0.1.0`–`v0.1.4`): the Gradle app shell, the shared `:identity`
> module, Room persistence, EPUB import, and the resume bridge. The
> **user-visible surfaces** — the Library list (#1744) and the EPUB reader
> host (#1745) — are design-gated under rule 51 (UI from `claude.ai/design`
> only) and resume once their design bundles land; the Readium publication
> opener (WI-5) rides with the reader host (its verification is inseparable
> from the navigator).

### Modules

| Module | Kind | Purpose |
| --- | --- | --- |
| `:app` | Android application | Compose UI shell + the Room data layer + reader plumbing. `com.vreader.app`. |
| `:identity` | pure Kotlin/JVM (no Android deps) | The shared canonical contracts — `Identity` (fingerprint canonical key), `CanonicalLocator` (engine-neutral canonical JSON), `DocumentFingerprint` (streaming SHA-256 + format detection), and the `Locator` / `VReaderLocator` / `ReaderLocatorEngine` value types. **Both `:app` AND the `contracts/conformance` lane depend on this one module**, so the golden-vector conformance test proves the SAME code the app runs. |

### Bilingual interlinear (feature #131 — `com.vreader.app.bilingual`)

Per-book bilingual reader mode renders each source paragraph followed by an
AI-backed translation, cached to disk. It is user-reachable via the reader
top-chrome `BilingualPill` (`vreader-reader.jsx`) + the More-menu Bilingual
Toggle / non-interactive "Configure AI provider first" Disabled row
(`vreader-more.jsx`); the setup sheet's "Set up"/"Change…" pushes the Variant-A
`ReaderAiProvidersSheet` (reuses the #118 `AiProviderEditSheet` + a
reader-scoped list over `AiSettingsViewModel`). The pipeline
(`chapter_translations` Room table added at DB v9, `AiProviderStore` +
`BilingualServices` in `AppContainer`, `ChapterTranslationStore` / `Service` /
`Prefetcher`, `PerBookBilingualStore`, `BilingualViewModel`) caches per
unit+lang+promptVersion. **TXT/MD** render interlinear `Text` children inside
each chunk's `Column` (`TxtReaderActivity`, one lazy item per chunk so
lazy-index == chunk-index holds); **EPUB** injects translation nodes into the
live Readium WebView DOM via `EpubBilingualController` (session-token-guarded
single writer, main-thread `evaluateJavascript`, clear-before-apply mid-book
language reconcile).

### Data layer (`com.vreader.app.data`) — the iOS `PersistenceActor` analog

- **Room** is the SwiftData analog. `VReaderDatabase` (`@Database` **v10**,
  `exportSchema` with every `N.json` committed under `android/app/schemas/`,
  schema-versioned `MIGRATION_1_2` … `MIGRATION_9_10` in `ALL_MIGRATIONS`)
  with `BookEntity` + `ReadingPositionEntity`
  + `DailyReadingEntity` (feature #122 — per-day/per-book minutes, composite
  PK `(date, bookKey)` + `bookKey` index) + the feature #123 annotation tables
  `HighlightEntity` / `AnnotationNoteEntity` / `BookmarkEntity` (each FK→`books`
  ON DELETE CASCADE; `highlights` has a unique `(profileKey, anchorKey)` dedupe
  index — `anchorKey` is the non-null `anchorHash ?: "__nil_anchor__"` sentinel so
  SQLite NULL-distinctness can't bypass dedupe), exposed via `AnnotationDao`
  (transactional INSERT-OR-IGNORE + UPDATE dedupe). An annotation's `locatorJSON`
  is the canonical `Locator.canonicalJson()` (the #113 backup contract); the
  engine-precise anchor (Readium CFI / TXT range) lives in `anchorJSON`. The
  reading position stores the
  **whole serialized `VReaderLocator` envelope** in one `vreaderLocatorJSON`
  column (not flattened columns), so the envelope evolves independently of
  the Room schema.
- **Cover state (feature #152 WI-2, DB v10)** — `books` carries the nullable pair
  `coverPath` (TEXT) + `coverExtractorVersion` (INTEGER), a deliberate tri-state:
  `null/null` = never looked, `version + null` = **looked, this book has no art**,
  `version + path` = have art. The second column is what stops the backfill
  re-parsing every art-less book on **every app start** — a 6.3 MB AZW3 re-read
  forever, for nothing. It mirrors `search_index_state.indexerVersion`.
  `coverPath` exists for reactivity: the library grid repaints off
  `BookDao.observeAll()`, so a freshly extracted cover has to land in a column.
  **Both columns are excluded from `BookDao.updateImportedColumns`**, joining
  `author` and `lastOpenedAt`, so a duplicate SAF import cannot null-clobber a
  cover — and `BookDao.upsert` is deliberately **no longer** a Room `@Upsert`:
  it is `@Transaction` insert-if-absent plus a column-scoped
  `updateAllColumnsExceptCoverState`, because the whole-row seam could erase
  cover state even with the exclusion in place. Writes go through three named
  transitions (`setCoverArt`, `setCoverAbsent`, `clearCoverState`) that return
  rows-written, so a staleness-guard rejection is observable rather than silent.
- DAOs use `@Upsert` (insert-or-UPDATE — never `REPLACE`, which would
  delete-then-insert and fire the `reading_positions` `ON DELETE CASCADE`,
  wiping a saved position on re-import).
- `LibraryRepository` returns value-type DTOs (`Book`, `VReaderLocator`),
  never Room entities, across the boundary (the rule-50 §2 analog).
- `BookImporter` copies a SAF byte stream into app-private storage and
  fingerprints the **LOCAL artifact** (exact-match, converter-independent
  identity), keeping the source URI only as metadata; atomic promote
  (`Files.move` ATOMIC_MOVE/REPLACE_EXISTING) on an injected IO dispatcher.
- `BookImporter.importStream` takes an optional trailing `format: BookFormat?`
  that **replaces** extension-derived detection when non-null (feature #155
  WI-1) — an inbound `content://` URI carries no reliable filename. `null`
  is behaviour-identical to extension detection, including its
  `UnsupportedFormat` throw, so identity is the same down both paths.

### Diagnostics (`com.vreader.app.diagnostics`) — feature #164

- **`VLog`** is the app's logging seam; `VReaderApp.onCreate` installs `AppContainer.diagnosticsRing`
  as its sink, so every deliberate log call is recorded **in-process** even where the platform
  refuses an app its own logcat. `scripts/__tests__/check-android-log-containment.sh` enforces that
  no production source outside `VLog.kt` references `android.util.Log`.
- **`CompositeDiagnosticsSource`** merges the platform log (primary — it retains entries across
  process launches, the pre-crash trail a ring cannot have) with the ring (secondary floor).
  `SourceResult.Available` carries a defaulted `degradedReason`, so "logcat denied, ring healthy"
  is reported as *degraded* rather than collapsing into a flat `Available` — the export header must
  never claim `logcat + breadcrumbs` while the platform log is dead.
- **`DiagnosticsExportWriter`** promotes the single redacted export into `filesDir/diagnostics`
  (`.part` + atomic rename, clock-derived filename with no caller-supplied parameter, pruned to at
  most one file). Every payload goes through `DiagnosticsRedactor` regardless of renderer.
- **`DiagnosticsFileProvider`** — authority `${applicationId}.diagnosticsprovider`,
  `exported=false`, `grantUriPermissions=true`, backed by `@xml/diagnostics_paths`
  (`filesDir/diagnostics` **only**). A **second** provider alongside `BookFileProvider`
  (`${applicationId}.fileprovider`, `@xml/file_paths`, `filesDir/books` only): each grants exactly
  one directory, so **neither feature can widen the other's scope** — asserted by a negative
  connected test, not assumed.
- **Redaction is at every egress**: the export payload *and* the row's "Copy entry" clipboard write
  (iOS parity, `DiagnosticsLogView.swift:173`). On-device *display* is deliberately unredacted —
  display is not egress, and redacting it would make the viewer useless.

### Inbound documents (`com.vreader.app.imports`) — feature #155

`ImportActivity` is the app's **only exported activity besides the launcher**,
and the target of "Open with VReader" / "Share to VReader". It is deliberately
NOT a filter on `MainActivity`: every activity is launchMode `standard`, so a
`VIEW` filter there would stack a second `MainActivity` over an open reader.

- **Four SEPARATE `<intent-filter>` elements**, because `<data>` elements merge
  into a cross-product *within* one filter — MIME matching and `pathPattern`
  matching must never share a filter. **A** `VIEW` + `DEFAULT`/`BROWSABLE`,
  schemes `content`+`file`, 12 book MIME types (incl. `application/octet-stream`);
  **B** `VIEW` typeless, `content` only + `host="*"` (a `file://` URI has an
  empty authority, so `host="*"` can never match it), 54 `pathPattern`s = 9
  extensions × lower/UPPER × 1/2/3 `.*\.` repeats (`PATTERN_SIMPLE_GLOB` is not
  a regex and has no reliable backtracking); **C** `SEND` and **D**
  `SEND_MULTIPLE`, the same 12 types, type-only and never `BROWSABLE`.
  `pathSuffix`/`pathAdvancedPattern` are API 31+ and would be silently IGNORED
  on API 26–30, widening the filter — not used.
- **Task/theme model**: `taskAffinity=""` + `noHistory` + `excludeFromRecents`
  keep it out of VReader's task and out of Recents. `Theme.VReader.Import`
  (`res/values/themes.xml`) is **translucent, never `Theme.NoDisplay`** — a
  no-display activity must finish before it would become visible, but this one
  must stay alive long enough to open every incoming stream while its
  `FLAG_GRANT_READ_URI_PERMISSION` grant is still valid. It declares no label,
  so the chooser shows the app label.
- **`ImportActivity.urisFrom(intent)`** is the pure payload boundary: `VIEW`
  takes `intent.data`; `SEND`/`SEND_MULTIPLE` take `EXTRA_STREAM`, falling back
  to `ClipData`. It NEVER throws (an exported entry point must survive any
  malformed extra) and is bounded twice — `MAX_BATCH` = 20 collected URIs,
  `MAX_SCANNED_ITEMS` = 200 inspected entries, so neither a dense nor a sparse
  hostile payload is unbounded work.
- Filter behaviour is proven against the **real** device `PackageManager`
  (`ImportFilterResolutionConnectedTest`), not Robolectric's shadow resolver,
  whose `PatternMatcher` need not reproduce platform `pathPattern` semantics.

### Reader plumbing (`com.vreader.app.reader`)

- `ReadiumLocatorBridge` maps Readium's documented Locator JSON ↔ the
  `VReaderLocator` envelope (no Readium dependency — consumes the JSON shape
  only): keeps the verbatim JSON for precise restore AND derives a canonical
  fallback `Locator`.
- `ResumeResolver` encodes the cross-platform resume rule
  (`contracts/identity/locator.md`): precise-first / canonical-fallback,
  with `ResumeTarget.Precise` carrying the canonical fallback so the host can
  degrade if the Readium anchor won't reapply.
- `reader.nav.TxtMdTocProvider` (feature #139) is the `TocProvider`
  implementation for TXT/MD — the auto-generated Contents source beside
  `ReadiumTocProvider` (EPUB) and `EmptyTocProvider` (PDF). It runs the
  ported iOS heuristics over the
  already-decoded document on an **injected** dispatcher it hops onto itself
  (`TxtTocRuleEngine` = the 25 Legado-derived regex rules with the ICU→Java
  `\d`/`\s` repairs, ≥2-match confidence threshold, for `.txt`; `MdTocScanner`
  = ATX/fence/setext/YAML-front-matter line walk for `.md`), and emits
  `TocEntry` rows whose `canonicalLocator` is built by the same
  `txtBookmarkLocator` a #135 bookmark uses, so a chapter row and a bookmark at
  one source offset are one position. Detection policy is exactly iOS's: no
  density or saturation guard, plus a `MAX_TOC_ENTRIES = 50_000` backstop that
  **rejects rather than truncates**. Nothing is persisted — the TOC is derived
  per reader session, so a display-settings reflow cannot invalidate it.
- `reader.nav.FoliateTocProvider` (feature #140) is the `TocProvider` for the
  foliate-hosted Kindle formats (AZW3/MOBI/KF8) — the third Contents source
  beside `ReadiumTocProvider` (EPUB) and `TxtMdTocProvider` (TXT/MD), leaving
  `EmptyTocProvider` for **PDF alone** — TXT/MD (#139), EPUB (Readium) and
  AZW3/MOBI/KF8 (#140) all have real providers now. **The AZW3 host wiring is
  live** (#140 WI-6): `Azw3Document` carries the tree out on
  `Azw3DocState.Loaded`, `Azw3ReaderActivity` hoists it via `onToc` and flattens
  it on an injected dispatcher, and the bottom chrome renders the designed
  Contents slot — so a Kindle book whose file carries an NCX now shows Contents,
  with the current chapter highlighted from `relocate.tocHref` via
  `foliateTocIndexFor`. A book with no usable TOC yields an empty list, which is
  the scaffold's hide-the-control signal. It flattens the `{label, href, subitems}`
  tree the SHA-pinned foliate-js bundle already posts on every `book-ready`
  (parsed by `FoliateTocParser`, bounded at `MAX_TOC_DEPTH = 12` /
  `MAX_TOC_ENTRIES = 10_000`) depth-first with iOS #38's semantics: parent
  before children, one `depth` increment per nesting level, labels trimmed, and
  a blank label or blank href **skipping the row while still walking its
  subitems** (iOS bug #262 — an unlabelled container must not lose its
  chapters; the skipped node still counts as a nesting level, so its children
  keep the author's indentation). Each row's `canonicalLocator` carries the book
  identity triple plus the href and **no progression** — a deliberate divergence
  from iOS's `0.0`, which is dead on iOS (`FoliateNavSeek.navigationTarget` has
  no progression leg) but would make Android's `FoliateGoToTarget.from` resolve
  every chapter tap to `Fraction(0.0)` and jump to the start of the book. It is
  the second of **two independent defenses**, the first being that resolver's
  `cfi → href → progression` precedence. Hrefs are **opaque and preserved
  byte-for-byte** (KF8 `kindle:pos:fid:…:off:…`, MOBI6 `filepos:NNNN`,
  `decodeURI`'d EPUB-relative paths with fragments/queries/non-ASCII), because
  both the goTo leg and the current-chapter match are byte-exact. `pageLabel` is
  null (this host has no page model) and `epubReadiumLocator` is null
  (non-Readium host); the provider owns its **injected**-dispatcher hop and the
  walk is cancellation-cooperative. Nothing is persisted — the tree is derived
  from a message already in flight at book-open.

### In-book search (`com.vreader.app.search`) — feature #133

A per-reader-session `InBookSearchViewModel` + `InBookSearchRepository` unify
two position engines behind one format-neutral seam: **TXT/MD** use the #128
FTS index (`SearchDao` book-scoped chunk pages → `RawOffsetMatcher` raw UTF-16
occurrences → `TxtMdInBookHitResolver` canonical `Locator`); **EPUB** uses
Readium 3.3.0's own `SearchService` over the live `Publication`
(`EpubInBookSearchEngine` wraps `publication.search` behind a mockable
`PublicationSearchSource` seam, returning navigable Readium `Locator`s — the
FTS index is NOT consulted for EPUB). An `IndexStateGate` maps the #128 index
state (missing / indexing / indexed / skipped / failed) to a UI state so a
held TXT/MD query re-runs once indexing settles; EPUB bypasses it. Reachable
from the #132 reader top-bar Search icon across TXT/MD/EPUB; the
`InBookSearchSheet` (designed `vreader-search.jsx` "This book" scope, rule 51)
renders over the host, hits grouped by chapter/section; a tapped hit jumps via
the host chunk-scroll seam (`chunkForOffset(charOffsetUTF16)`, TXT/MD) or
`Locator.fromJSON(readiumLocatorJson)` → `navigator.go` (EPUB). PDF/AZW3 have
no in-book search (the Search icon is hidden via the gate's `Unsupported`
state). The EPUB path holds ONE live Readium `SearchIterator` per session,
disposed via `closeAllEpubCursors()` on sheet dismiss and reader `onDestroy`
before `publication.close()`.

### Backup/restore backend (`com.vreader.app.backup`) — feature #116

The WebDAV backup/restore backend, byte-for-byte the iOS materializing-restore
layout (`Asufot/backups/<ts>_<id>.vreader.zip` = `metadata.json` + the #113
section JSONs + `library-manifest.json`, NO book bytes; `Asufot/books/<format>/
<sha>_<bytes>.<canonicalExt>` = content-addressed blob store), so an Android
backup restores on iOS and vice-versa. No production user entry yet (the #114
UI is the seam; its production wiring is design-gated).

| Type | Depends on | Purpose |
| --- | --- | --- |
| `net.WebDavClient` (impl of `net.WebDavTransport`) | `HttpURLConnection` | PROPFIND(Depth:1, namespace-aware SAX, **fail-closed DOCTYPE ban + UTF-8 Reader** XXE hardening) / MKCOL / PUT / `putFile` (streaming) / GET / `getStream` (streaming) / MOVE / DELETE, Basic auth, typed `WebDavErrorKind`, manual non-GET redirect follow + reflective WebDAV-verb fallback (the JDK validator rejects PROPFIND/MKCOL). The `WebDavTransport` interface lets the service unit-test against an in-memory fake. |
| `net.WebDavServerStore` | DataStore + `net.SecretCipher` | Saved server profiles (URL/user/name/wifiOnly as a JSON list); the password kept only as a `SecretCipher` token. |
| `net.SecretCipher` / `KeystoreSecretCipher` | AndroidKeyStore | AES-256-GCM (fresh IV, non-exportable key) for the password at rest — the EncryptedSharedPreferences replacement. |
| `archive.BlobPath` | `:identity` `BookFormat` | `(format, sha, bytes)` ↔ the iOS `Asufot/books/...` blob path. |
| `archive.BackupArchive` (Writer/Reader) | #113 `BackupJson`/DTOs | The `*.vreader.zip` container (NO book bytes); ZIP-bomb-bounded reader, dup/malformed/missing-metadata rejected, unknown-section tolerant. |
| `BackupCollector` | `LibraryRepository`, `CollectionDao`? | Room library + positions → the #113 manifest (`BlobPath` per book) + positions section + the `BlobUpload` list; loud-fails on a missing local file or a positionless-Readium envelope. With a `CollectionDao` (feature #127 WI-6) also emits a deterministic `collections.json` (`BackupCollectionsEnvelope`, sorted by `nameKey`, keys filtered-to-backed-up + sorted → byte-stable). |
| `RestoreImporter` | `BookImporter`, `LibraryRepository`, `CollectionDao`? | Streams each blob → `BookImporter.importStream(expectedKey=…)` (verify-before-mutate) → restore manifest metadata → restore position (book-first FK). Per-book failure isolation, idempotent. With a `CollectionDao` (#127 WI-6) restores `collections.json` AFTER books (FK holds): merge by `nameKey` (keep existing `createdAt`), union membership for existing books only. |
| `WebDavBackupService` (impl of the #114 `BackupService`) | the above + a `WebDavTransport` factory | The real service: `listBackups` / `startBackup` (atomic `PUT .tmp`→`MOVE`, PROPFIND-dedupe) / `loadManifest` / `restore` (streaming `channelFlow`) / `retryBook` / `testConnection`. `backupId` = opaque `serverId/zipPath`. |

Verified by `scripts/run-webdav-roundtrip.sh` — a live `rclone serve webdav`
round-trip (import → backup → wipe → restore) on the emulator
(`WebDavRoundTripConnectedTest`).

### OPDS catalog backend (`com.vreader.app.opds`) — feature #117

The non-UI OPDS slice (the browse/add UI is design-gated, #1799). Mirrors the iOS
`OPDSParser`/`OPDSModels`/`OPDSClient`.

| Type | Purpose |
| --- | --- |
| `OpdsModels` | OPDS 1.2 `OpdsFeed`/`OpdsEntry`/`OpdsLink` value types. `AcquisitionKind` — only `generic`+`open-access` auto-import (buy/borrow/sample/subscribe/unknown are non-importable); MIME→`formatExtension`; relative + query/fragment href resolution. `OpdsError` sealed type. |
| `OpdsParser` | Namespace-aware SAX Atom→feed parse via `xml.SafeXml` (the shared XXE-hardened parser — fail-closed DOCTYPE ban + fixed-UTF-8 Reader, the #116 WI-6 lesson). |
| `OpdsClient` | `HttpURLConnection` feed-fetch + blob-download: manual redirect, bounded reads, `Accept-Encoding: identity`, typed `OpdsError`; baseUrl = the post-redirect final URL. |
| `OpdsAcquisitionService` | Pick an auto-importable acquisition (EPUB>PDF>AZW3) → content-type + magic-byte validate (no HTML imports as a book) → `BookImporter.importStream`. |
| `xml.SafeXml` | Reusable hardened SAX-parse for untrusted external XML (OPDS feeds; the WebDAV-multistatus precedent). |

Verified by `scripts/run-opds-roundtrip.sh` — a live local HTTP OPDS feed + EPUB,
fetch→download→import on the emulator (`OpdsRoundTripConnectedTest`).

### AI provider + chat (`com.vreader.app.ai`) — feature #118

Implements the "VReader AI Provider & Chat" design (`vreader-ai-android.jsx`). One
user-configured provider credential drives chat + summaries (bilingual interlinear is
the follow-on #119). Mirrors iOS `ProviderKind`/`AIProvider`/`AIChatViewModel`.

| Type | Purpose |
| --- | --- |
| `AiProviderKind` | `openAiCompatible` / `anthropicNative` + default base URL/model + appended endpoint path (`@SerialName` = iOS raw values). |
| `AiProviderStore` | DataStore JSON list of provider profiles + an active-id; API key kept ONLY as a `KeystoreSecretCipher` token. Snapshot-consistent `apiKey(profile)`. |
| `AiClient` / `BaseHttpAiClient` | `streamChat` (Flow) / `chat` / `testConnection` over `HttpURLConnection`: bounded SSE streaming, prompt-cancel disconnect, https-or-loopback-only key guard, path-dedup (Bug #185), typed `AiError`. |
| `SseEventReader` | Shared bounded SSE framer (blank-line boundaries, `:` comments, multi-`data:`, `event:`). |
| `OpenAiCompatibleProvider` / `AnthropicProvider` | `choices[].delta.content`/`[DONE]` (Bearer) · `content_block_delta`/`message_stop`/`error` (`x-api-key`+`anthropic-version`, `system` top-level). |
| `AiSettingsViewModel` + `AiProviderListScreen`/`AiProviderEditSheet` | The provider gate + the `EditorSheet` (test-connection against the live form). |
| `AiChatViewModel` + `AiChatPanel` + `AiMarkdownRenderer` | Streamed chat answers + per-chapter summary (SHA-256-keyed cache) + the unconfigured gate; multi-line markdown wraps the #112 single-line renderer. |

Verified by `scripts/run-ai-roundtrip.sh` — a live OpenAI-compatible SSE stub,
test-connection + streamed chat on the emulator (`AiRoundTripConnectedTest`).

### Annotations (`com.vreader.app.annotations`) — feature #123 (EPUB highlights & notes)

Select text in an EPUB → a 5-color highlight / note / copy / share, persisted to the WI-1 Room tables
and re-rendered as Readium decorations on reopen. The selection gesture is the entry point (no reader
chrome). TXT/MD highlighting (#124) and the annotations review sheet + bookmark creation (item F) are
follow-ons; the bookmark table/repo ship here unused-by-UI.

| Type | Purpose |
| --- | --- |
| `AnnotationColor` | The 5 design colors (yellow/green/blue/pink/red — design parity; iOS has 4, `red` is Android-only). |
| `AnnotationAnchor` | Sealed `Text`(sourceUnitId/UTF-16 range) / `Epub`(href/cfi/serializedRange + the verbatim Readium locator JSON for lossless re-apply); SHA-256 `anchorHash` = the dedupe discriminant. |
| `AnnotationsRepository` | DTO boundary over `AnnotationDao`: CRUD + Flow reads; `addHighlight` dedupes via the transactional upsert and returns the PERSISTED row; rejects a locator whose `fingerprintKey` ≠ the book. Process-singleton in `AppContainer`. |
| `EpubAnnotationMapper` | Readium `Selection` → (canonical `Locator` + `AnnotationAnchor.Epub` + text); a stored highlight → a Readium `Locator` (via `Locator.fromJSON`) for `applyDecorations`. |
| `Azw3AnnotationMapper` | foliate-js `selection` → (canonical `Locator` + `AnnotationAnchor.Epub` + text); a stored highlight → the CFI for `readerAPI.addAnnotation`, and a tapped CFI → its highlight id. Both resolve **anchor, else `locator.cfi`** — the backup wire carries no anchor, so `restoreAnnotations` inserts `anchor = null`; without the fallback a restored highlight would be unpaintable, and without it in the *tap* path it would be visible but untappable. |
| `SelectionPopover` + `SelectionPopoverViewModel` | The designed floating popover (color row + select/edit/note modes); a plain `StateFlow` holder, the Activity performs the side effects. |
| `reader.ReaderHighlightController` | Wraps Readium's `SelectableNavigator`/`DecorableNavigator`: `applyHighlights` (builds `Decoration.Style.Highlight`), `currentSelectionLocator`, `clearSelection`, `observeActivations` (decoration taps → WI-4 edit/remove). |

`ReaderActivity` configures the `EpubNavigatorFragment` with a `selectionActionModeCallback` that
captures the live selection and shows the popover over a `ComposeView` overlay; stored highlights are
re-applied as decorations via an `observeHighlights` Flow on open. Verified on the emulator
(`ReaderActivityTest.seededHighlight_appliesAsDecoration_onLiveNavigator` drives the real WebView).

**TXT highlighting (feature #124)** reuses the same domain on the `TxtReaderActivity` side via a
**custom Compose selection engine** (`TxtSelectionController`): the chunked `TxtBody` registers each
visible chunk's `TextLayoutResult` + `LayoutCoordinates`; one `awaitEachGesture` distinguishes a tap
(edit an existing highlight) from a long-press-drag (new word selection), converting the pointer
→ window → chunk-local → SOURCE UTF-16 offset (`TxtSourceOffsets`). Stored highlights render as washes
via `drawBehind` + `getPathForRange` (`TxtWashMapper`/`drawWashes`); a tap hit-tests via
`TxtHighlightHitTester`. **Feature #125 extended this to MD** (the same `TxtReaderActivity` hosts both):
a format-aware `ChunkTextMapper` — `IdentityChunkTextMapper` for TXT, `MarkdownChunkTextMapper` for MD
over `MarkdownRenderer.renderWithMap`'s per-rendered-char source spans (`MarkdownOffsetMap`) — threads
through the controller + wash + `TxtBody`, so a chunk's RENDERED offsets (the `TextLayoutResult` speaks
rendered coords) map to/from the SOURCE UTF-16 coords highlights persist in, with markers stripped (a
marker-only slice washes nothing). The old `BookFormat.txt` gate is gone — `TxtReaderActivity` builds the
mapper from `book.originalFormat` and stores `selectedText` = visible text / `locator.textQuote` = source
/ `locator.format` = `originalFormat.name`. The selection gesture is verifiable via the Compose test
harness (`TxtReaderActivityTest` long-press/tap E2E), unlike the EPUB WebView gesture.

### Reading-stats (`com.vreader.app.stats`) — feature #122

Reading-time tracking + the dashboard (design #1800). Mirrors the iOS feature
#58 dashboard at the data layer; the iOS `ReadingSession`-row model is replaced
by a pre-aggregated `daily_reading` table (per-day/per-book minutes) so a window
query is a single indexed scan, not a session sweep.

| Type | Purpose |
| --- | --- |
| `ReadingStatsDao` | `@Transaction addMinutes` = INSERT-OR-IGNORE a zero row + `UPDATE … += delta` (the minSdk-26-safe upsert-increment — NOT SQLite `UPSERT`/`@Upsert`); window/streak/per-book observe + read queries. |
| `clock.ElapsedClock` / `clock.DateClock` | The two-clock split: a **monotonic** `SystemClock.elapsedRealtime` clock for durations (immune to wall-clock changes) + a calendar `DateClock` for local-date buckets (`splitByLocalDate` for midnight-crossing sessions). |
| `ReadingTimeTracker` | Idempotent session state machine (process-singleton): `start`/`flush`/`stop(bookKey?)` bank whole minutes with a per-local-date sub-minute carry, clamp an idle gap to 0, never replay a recovered clock. The durable bank runs under `withContext(NonCancellable)` so a reader teardown can't drop minutes. |
| `ReadingStatsRepository` | Combines `daily_reading` rows + the library → `DashboardData` (window totals · window-independent current streak · 14-day chart · per-book join omitting orphans). Future-dated rows excluded. |
| `ReadingStatsViewModel` + `StatsDashboard` / `InReaderSessionPill` | The window-bar · hero · 14-day chart · per-book table sheet + the auto-fading in-reader session pill. Reuses the backup `AppSheet`/`SettingsCard`/`BackupTokens` vocab. |

The TXT reader (`TxtReaderActivity`) brackets a session from the Activity
lifecycle (`ON_RESUME` start / `ON_STOP` keyed stop, both on the process-lifetime
`appScope`, skipped on a config-change rotation); the ticker + periodic flush run
under `repeatOnLifecycle(RESUMED)`. Verified on the emulator by
`ReadingStatsConnectedTest` (real tracker→repo→Room + a `LifecycleRegistry` bracket).

### Build / test / version

- Toolchain (Spike-B-verified, pinned): Readium-Kotlin 3.3.0, AGP 8.13.2,
  Kotlin 2.3.20, Gradle 8.14.4, JDK 17, compileSdk/targetSdk 36, minSdk 26,
  mandatory core-library desugaring; Room 2.8.4 + KSP 2.3.9.
- Unit tests run on the JVM via Robolectric through
  **`scripts/run-android-tests.sh`** (`ANDROID_CMD="cd android && ./gradlew
  :app:testDebugUnitTest"`); the emulator verify lane is
  `scripts/run-android-verify.sh` (rule 49/52/53 watchdogs).
- Version lives in `android/version.properties` (`versionName`/`versionCode`);
  releases tag `android/vX.Y.Z` (iOS keeps plain `vX.Y.Z` — rule 40).


### Readr preservation follow-up — 2026-12-07

The iOS reader preserves PDFKit, FTS5, semantic and OCR/AI search,
Readium, Foliate, TextKit, existing locators, providers, and persisted library
and annotation contracts. In-book PDF Find now has native literal substring,
diacritic-insensitive source-text, and existing indexed-word modes.
Native results are paged without the Readr reference's 200-result cap;
they carry validated original page, UTF-16 range, original quote, and
source hash when native range evidence is available. PDF source generation
and permission checks remain binding; native literal find is synchronous
within PDFKit, and stale results are rejected before publication.

Readr-style compact PDF results share the existing search presentation;
non-PDF grouped results are retained. A single-page selection snapshot uses
PDFKit's original selected string rather than reconstructing text through
complex-script glyph ranges. Native selection geometry, multi-page anchors
and stale action tokens remain unchanged. Source extraction can itself
insert spaces in Hebrew pointed words; no heuristic removes real word
boundaries, and this remains a separately recorded reproduction gap.

BookCoverPreviewStore owns disposable generated artwork, distinct from
manual CustomCoverStore data: local PDF first-page rendering and existing
EPUB/MOBI cover extraction, bounded memory/disk cache, and HebrewBooks
cover generation after a normal successful PDF download. Unopened remote
HebrewBooks records without a supported thumbnail remain placeholders;
no hidden bulk downloads or unsupported endpoints are added. OPDS artwork
is preserved.

Narration keeps the current engine/provider and session lease; a bounded
attachment retry can use the exact live provider, or a local TXT fallback
only after fingerprint/byte-count/SHA-256 validation and with a current
native locator. There is no raw fallback for protected PDF or rendered
EPUB/Markdown offsets. Existing distribution crypto exclusions are
intentional and unchanged.


### Readr preservation follow-up — 2026-12-07 (wave 2)

The existing native literal, strict diacritic-insensitive and indexed-word modes
remain separate. An explicitly selected Hebrew PDF spacing mode additionally
recovers candidates where a single ASCII space separates two pointed Hebrew
graphemes in the extracted text. These candidates are visibly labelled possible
matches, ordered after strict matches, and retain the actual original UTF-16
range including the space. No joining of unmarked word boundaries or newlines;
no change to stored source text or FTS normalization.

HebrewBooks catalog cards use the provider's documented title-page PNG link
(https://github.com/hebrewbooks/developers.hebrewbooks.org/blob/main/docs/linking/books.md).
Only a visible card can request its image. The ephemeral transport allows HTTPS
redirects within the official provider hosts, caps bytes and decoded dimensions,
and rejects non-PNG/invalid responses. Two concurrent requests, single-flight
per ID, bounded cache and failure cooldown protect the provider. A successful
normal PDF download still supplies a local preview; existing custom-cover
precedence is unchanged. No full PDF download is made just for a cover.


### Native PDF viewport and result context — 2026-12-08

The existing PDF bridge instantiates `ReadrPDFViewportView`, a PDFKit subclass
that keeps the same coordinator, selection observers, document and gesture
routes. A weak `ReadrPDFViewConnection` scopes synchronous frame/bounds changes
and native thumbnail attachment to the same document. A values-only manual
geometry snapshot records a page point and its measured position in PDFView.
After layout, public point conversion through the native documentView ancestry
corrects the scroll offset within adjusted-inset bounds; PDFKit retains
centering on axes where the content fits. PDFDestination navigation is not
used to restore geometry. The separate `ReadrPDFNativeViewport` used for
ReadingSession navigation retains its existing contract.
Only a mounted, visible, manually zoomed view without active scrolling,
scroll animation or pinching can restore that point. Dismantling revokes the
connection; no delayed restoration can overwrite a later page turn or search.
PDFKit still owns automatic fit. Native testing must measure the actual
within-page annotation rectangle, as equal page and zoom alone can conceal
a content displacement. Memory evidence must include the concrete subclass
as well as PDFKit's base classes.

The page number is a separate glass capsule below the top bar (decision 0003).
Returning to Original Pages clears only the two Reading View position notices.
Annotation-permission, bilingual-provider and unresolved-quote messages keep
their existing owners, and native fallback branches can publish a fresh notice.

Search snippets trim partial whitespace-delimited words at the edges of their
bounded context window. Native literal results use this same presentation
helper only when their original page-text range is validated; the PDFKit
selection fallback remains. Literal text, grapheme boundaries, match ranges,
certainty, pagination, fingerprints, locators and stored source text retain
their existing contracts.


Fixed More-menu copy uses explicit localization keys at the presentation
boundary. Row-qualified On/Off subtitles have contextual keys; provider and
language values remain verbatim. Menu action identifiers, notification routes
and persisted settings are unchanged. Hebrew layout requires native visual
verification independently from successful string-catalog compilation.

## PDF thumbnail restoration diagnostic phase — source-only addendum

The closed native viewport case on whole application `82d34acc…` failed after restoring the thumbnail strip. Hiding the strip preserved the measured source-page link exactly. Restoring it moved that link by **−246.5 points horizontally and +203 points vertically** while document, PDFView identity, page 16, manual scale, and final view bounds remained unchanged. The actual outcome remains **0/1**, with one separately unresolved Publishing warning. This evidence establishes a visible position regression; it does not identify which native layout callback caused it.

The existing five geometry methods passed on this product, but their thumbnail-recreation method created a strip without attaching it to a window. A new additive method mounts the actual `PDFThumbnailView` in the fixture's `UIWindow`, checks the measured source-page rectangle through removal and recreation, and then checks that deliberate later native PDF navigation remains authoritative. The original five geometry methods, three ownership methods, and all of their assertions remain byte-preserved. This three-page fixture is narrower than the real forty-page, gesture-driven UI case.

The optional diagnostic source records a bounded scalar lifecycle ring only in DEBUG when the app has `--uitesting` and `READR_PDF_VIEWPORT_TRACE=1`. The app flag must be transported through `UITargetAppEnvironmentVariables` in a separately bound test plan. Records cover the existing PDF view geometry/settle path, native thumbnail attachment and layout, and the already-existing native-state witness. The ring stores no strong view/document ownership and adds no PDFKit coordinate/destination getter, forced layout, offset write, delayed restore, or navigation operation. The shared ReadingSession/locator viewport contract remains unchanged.

An enabled run is **instrumented diagnostic evidence**. Additional UIKit reads, DEBUG subclass callbacks, allocation and witness payload may perturb timing; a successful diagnostic run alone cannot qualify an uninstrumented fix. The original UI selector and assertion order remain unchanged, including the first failing restored-position assertion. A valid trace must contain nonempty `viewportDiagnostics.events`; absence is not a clean diagnostic result.

Neither addition is a product fix, a causal warning diagnosis, a resolved memory-retention result, or native acceptance. Root owns compilation and execution. Preserve the original failed cases and all original weak-lifetime assertions. If a concrete lifecycle cause is established, any behavior correction must preserve deliberate thumbnail navigation, document/connection identity, manual-scale and active-interaction guards, and must not queue an obsolete anchor restore.

DEBUG UI-test launch seeding now schedules and waits for the existing asynchronous seed work only when one of its actual seed-work flags is enabled. Plain UI-test launches retain the synchronous preference, locale, AI, TTS and layout overrides without creating an empty worker/semaphore wait. The eleven book branches, replacement-rule seed and existing five-second seed deadline remain unchanged. This narrowly addresses the no-seed launch QoS warning path; it does not resolve the separate SwiftUI Publishing warning.

The existing six-close PDF UI test also has an opt-in, failure-only teardown observer. With READR_PDF_CAPTURE_ALL_BOOKS_FAILURE=1 in the UI runner EnvironmentVariables, a navigation assertion failure first saves the actual screen and then requests one accessibility hierarchy. The original five-second assertion, six-close body and navigation helper remain unchanged; it performs no retry, reactivation, reset or success-path query. A stalled accessibility request remains subject to the existing outer watchdog. This observer provides evidence only and cannot convert the failed assertion into acceptance.


## PDF offset-change call stacks — diagnostic continuation, 2026-12-08

The closed whole6fd application trace preserves a real change between sequence437
(thumbnail layout exit) and438 (the next same-size geometry begin): the native
scroll offset changes from (247, 28964.5) to (493.5, 28010) in1.282833ms while
document/PDF geometry and manual zoom remain unchanged. The previous synchronous
settles requested zero delta. This establishes the observation boundary, not an
initiating native API or a causal stack.

Under the existing DEBUG + --uitesting + READR_PDF_VIEWPORT_TRACE=1 gate, the
read-only diagnostic now retains bounded call-stack strings when consecutive
records for the same cached native scroll view observe an offset change.
Attachment scopes rearm a four-stack per-phase budget, with twelve retained
stacks total and32 symbols of at most512 characters each. Stack metadata records
both event sequences, phase, timestamps and measured old/new offsets; dropped
changes are explicit. The separate value-only array survives the128-event ring.
It adds no KVO token, delegate, strong view/document reference, navigation,
offset correction or deferred restoration. A witness-entry record uses the
connection's existing weak attached view before the witness's validating
connection/document/currentPage getters, without adding a PDFKit getter.
An observation stack may still follow the setter and must not be labelled the
causal stack without runtime evidence. Symbolication and allocation perturb
timing; this opt-in run is diagnostic, not uninstrumented acceptance.

The original mounted-strip test remains unchanged and failed four Y expectations
in one invocation (absolute error32points) in the closed34/35-method,45/46-invocation
run. The original viewport UI also remains0/1; rotation was not reached.
Its fresh attached link displacement (-246.5,+954.5) is separate from the older
whole82d (-246.5,+203) result. The six-reader-close whole6fd UI independently
passed1/1, with seven process witnesses matching PID72387 and a graph captured
after the sixth close; offline retained-object analysis is pending and the
Publishing warning remains. Prior broad/combined weak-lifetime failures remain.


### Native thumbnail initial frame — unverified product candidate

The native Readr thumbnail factory now passes a finite, positive live PDFView
width and the original116-point strip height to PDFThumbnailView(frame:) before
assigning its pdfView. The previous factory connected a zero-size native view
and only later received its real frame/window. This small candidate tests whether
that initial ordering contributes to deferred native selection/layout changes;
it is not a claim that PDFKit documents such causality. A missing or unsized live
view retains the original zero-frame fallback. Final frame ownership stays with
SwiftUI/the caller; no width is pinned after creation, no component is replaced,
and synchronization/disconnection/manual-viewport guards remain unchanged.
The DEBUG diagnostic subclass receives the same initial frame.

The already-failed mounted recreation method and original viewport UI are
unchanged acceptance oracles. Initial attachment, remount, resizing, deliberate
thumbnail/page navigation, automatic fitting and weak ownership still require
the new product's affected native results. The retained-branch alternative
remains unapplied. Observation stacks are diagnostic and cannot qualify a fix
without a normal, uninstrumented UI pass.


## Native PDF offset prior/change diagnostic — 2026-12-08

The whole1a9 build from commit8981 did not resolve thumbnail remount drift:
34/35 unit methods and45/46 invocations passed, and the original viewport UI
failed0/1 before rotation. The mounted production-factory test still reports
an absolute32-point Y error. In the actual UI trace, native offset changes
from (247,28964.5) to (493.5,28010) between thumbnail.layout.exit560 and
same-size geometry.begin561,1.420791668ms apart. The initial positive native
thumbnail frame is therefore insufficient; the existing observation stack
does not establish which operation changed the offset. Original tests remain
unchanged, and all earlier combined/isolated outcomes retain their scope.

A separate ReadrPDFNativeOffsetObserver now adds DEBUG-only KVO prior/change
evidence under the existing --uitesting plus READR_PDF_VIEWPORT_TRACE=1 gate.
It observes the already-discovered public documentView ancestor UIScrollView,
keeps the view weakly, and invalidates its token on replacement, explicit
viewport teardown and deinit. The callback records only delivered finite
values, presence/finite flags, identities, scalar context and bounded stack
strings. It reads no PDFKit or scrolling geometry, writes no offset, installs
no delegate or swizzle, and enqueues no work. Synchronous main-thread delivery
is required; off-main notices are ignored and this policy is explicit.

Prior capture arms after thumbnail.layout.exit in each attachment phase.
At most4 prior stacks per phase and12 overall, each32 frames/512 characters,
produce at most24 paired records. No-op setters after arming can consume the
budget; omitted, unpaired, reentrant and capped evidence stays inconclusive.
The separate nativeOffsetKVO schema does not relabel the existing observation
stacks as setter proof. Actual KVO delivery, compilation and trace-on lifetime
still require native evidence. This source checkpoint is diagnostic only;
ordinary uninstrumented acceptance remains pending a justified correction.


## Native thumbnail structural layout coordination — candidate, 2026-12-08

The actual facf/e265 diagnostic UI run remains 0/1 with one Publishing warning;
rotation was not reached. Delivered KVO prior/change pair11→12 records the
native thumbnail child layout/scrubber calling PDFView page navigation and
UIScrollView scrolling, changing (247,28964.5) to (493.5,28010). It begins about
144.9ms after the outer thumbnail layout exit. Three later captured pairs have
zero delta. Earlier scheduling frames and pre-arm changes remain outside this
bounded observation; the KVO code itself writes no offset. Closed KVO report:
68ae9644145a14eec553535f8757bb2f0aff5a77773b2b046a07517fce7b8d0e.

The next candidate retains Readr's actual PDFThumbnailView, layout, dimensions,
and conditional presentation. Its native subclass completes pending subtree
layout through public layoutIfNeeded inside the existing synchronous window-
attachment viewport scope, with a local reentrancy guard. It does not wrap
ordinary thumbnail layout or selection in a position-preservation transaction.
The current PDFView keeps a weak reference only to the known associated native
thumbnail. A PDF geometry settle flushes that same thumbnail's pending layout
before measuring its existing page/view anchor, requiring the same nonnil
window and matching pdfView identity. Connection replacement, disconnect and
viewport invalidation clear this weak association without clearing a newer
strip's registration. No engine, stored locator, document identity or reading
session semantics change; no position survives beyond the synchronous scope.

Public layoutIfNeeded drains currently pending layout, not arbitrary work
scheduled in a future turn. This is therefore an unverified product candidate
until the original mounted-strip test and gesture UI oracle pass on its exact
binary, including deliberate later navigation and ordinary uninstrumented UI.
The existing c3d mounted test and75ee UI source remain byte-identical. All
previous failures remain recorded. Native class-based lifetime audits must
include ReadrPDFNativeThumbnailView as well as PDFThumbnailView.


## PDF portrait offset diagnostic phase — 2026-12-08

The source4f7/whole67a structural-layout candidate passed the original focused
18 methods/20 invocations, including the mounted native strip's unchanged
32-point assertions. The original uninstrumented viewport UI passed strip
collapse and restoration, with byte-identical anchor/restored screenshots,
but failed portrait by (-292.5,+954.5) points. The original diagnostic UI
reproduced that same failure; neither reached the return-to-landscape gate.
Both failed cases and the Publishing warning remain recorded. Their teardown
was finalized by an exact-owned Xcode interrupt after observed stagnation;
neither is reported as an uninterrupted passing run.

Closed scalar report0ccd7d90 shows a valid manual anchor at612 and an unclamped
zero-delta settle at616: native offset(247,28964.5) is still correct after the
PDF becomes500x958. The thumbnail's500x116 layout exits at618 with that offset.
The next same-size PDF geometry begin619 observes(539.5,28010),0.6813ms later;
the subsequent904-point height change captures the already displaced anchor.
This locates the failure after the first completed geometry transaction but
does not identify the intervening native setter. The earlier captured native
scrubber KVO stack belongs to the successfully corrected remount, not portrait.

The DEBUG-only diagnostic now starts a fresh bounded phase for an actual outer
positive finite PDF size change, as well as the existing attachment boundary.
A same-size, origin-only, nested or preserving callback does not start a phase.
The unchanged observer disarms at the phase change and re-arms only after the
existing thumbnail.layout.exit, keeping capture/getter notices out of that
phase's prior-stack budget. Existing limits remain4 prior stacks per phase,
12 globally,128 scalar events and32 symbols/512 characters per stack. The
closed portrait phase had exhausted4/4 with only4/12 globally used; three more
prior/change pairs were therefore unrecorded. Missing/capped evidence remains
inconclusive, and a future instrumented result cannot replace ordinary UI
acceptance. There is no new viewport correction, native getter, strong owner,
queued anchor, delegate or navigation change, and the entire diagnostic file
is excluded from Release. Closed-file extractor successors recognize exactly
the same scalar phase predicate and bind the new witness source; old reports
and their original extractors remain unchanged.

One additive native regression keeps the production strip mounted while the
PDF and strip widths change860→500→860 in both sibling update orders. Fixed
598/116 heights isolate width ordering. It checks the same live link rectangle,
page midpoint, manual scale, identities and later deliberate navigation,
immediately and across the existing three yielded layout opportunities. All
original method bodies/assertions recover byte-for-byte by removing only the
addition; the geometry test file itself has changed. The new method is not a
portrait/physical-thumbnail-tap oracle and has not run at this source intake.
Original75ee UI source, runtime observer302666, all reader engines and persisted
identity/locator/annotation contracts remain unchanged. Release acceptance and
build1067 remain blocked pending a justified fix and actual native results.

## PDF portrait follow-up — thumbnail size-scope experiment (2026-12-08)

The d5932042 / source158cea / whole-a05f native19 run is a real failure:
18/19 methods and 20/21 invocations passed. The one added mounted-width method
reported 64 failed coordinate expectations. All original 18 methods and their
20 invocations passed. The complete issue order supports failures in both
sibling orders at both widths, immediately and after three yielded layouts;
the unit records absolute differences and no initiating setter stack.
Native19 audit a49129a3 / manifest4d0dbb3d preserves this distinction and the
empty official runtime-warning list without clearing raw UIKit/PDFKit notices.

Root's actual portrait prior/change capture now identifies a native caller,
separately from the older successful-remount attribution. Phase28 prior23
to change24 moves contentOffset (247, 28964.5) to (539.5, 28010), while the
same PDF view/document, source page16 and manual scale remain. The setter
stack runs through PDFIconsView.layoutSubviews, its scrubber update,
PDFView._goToPage:animated:withBackgroundUpdate: / _reflectNewPageOn,
and UIScrollView.scrollRectToVisible, beneath adaptive split-column layout.
The prior occurs 46.066ms after scalar624's thumbnail500x116 layout exit.
Earlier scalar617 changes PDF860x598 to500x958; settlement622 needs zero
correction. Same-size625 already sees displacement, and height change627
can only capture that already changed position. This records the actual
root-read caller evidence; final closed extraction/physical-closure receipts
must remain separately bound at intake, rather than inferred here.

Candidate56c4255b / patch6faeae9c is a minimal native experiment, not a verified
repair. It adds preservation only around a real positive finite frame/bounds
size transition of the registered thumbnail and live PDF in the same window.
The existing preservingManualViewport captures before the native super setter;
a local Bool suppresses nested frame/bounds snapshots through synchronous
settlement. The same PDF/strip/window relation is checked again before the
explicit pending-strip-layout flush. Existing document/manual-scale/interaction
guards and native offset correction remain in viewportbf404, unchanged.
No ordinary-layout wrapper, delayed anchor, private child lookup, navigation
cancellation, fixed delta or extra stored object is added.

This scope can drain work already pending during its setter. It does not
guarantee coverage of a later independent native child-layout pass such as
the reported adaptive transition. Original75ee UI, all705b assertions,
both sibling orders and subsequent deliberate navigation stay unchanged.
Required acceptance remains the actual native19 selection, original portrait
and return-wide UI, and real later thumbnail navigation; none is credited
from this source candidate. Historical broad1357/1360, weak-lifetime, Publishing,
and earlier UI failures remain retained. No release/build1067 acceptance.

## PDF common native surface candidate (2026-12-08)

The ef5ef306 / sourcec498 product passed the actual native19 selection:
19 methods, 21 invocations, no failures or skips. Its unchanged trace-OFF UI
and separate same-binary diagnostic UI both failed the portrait comparison,
0/1 each; neither failure is replaced by the unit pass. Closed trace RUNeab027,
worker closurefc9133 and causal findings361fe preserve the observed sequence.
The new size scope correctly restored the first displacement (scalar625),
but a second adaptive PDFKit child-layout call repeated it 17.660ms later.
The next height transition then captured the already displaced location.

The next bounded candidate places the same ReadrPDFViewportView and original
native PDFThumbnailView under ReadrPDFNativeSurfaceView, in the existing
ReadrPDFThumbnailStrip.swift source file. The owned parent disables automatic
child resizing and captures a synchronous structural scope before changing
PDF or thumbnail frames. It drains the known native children during that
scope. Same-size layout retains no anchor and does not override deliberate
navigation. Hiding disconnects/removes the strip; showing remounts through the
unchanged native factory. No private PDFKit-class interception, queued restore,
new renderer, or replacement document is introduced.

PDFViewBridge forwards into the unchanged update/loading/coordinator/cleanup
bodies. SwiftUI retains the PDF-only overlays and independent bilingual footer;
its measured reserve remains between PDF content and the 116-point strip.
The original chrome predicate and whole-native Reading View visibility,
hit-testing and accessibility gates remain. The source patch is b2e4b04f,
candidate manifest7977cdbc, independent review2a27457d. Four existing product
files change. Two production-host methods are appended to the existing test
source; all 19 original method bodies and 21 declared invocations remain exact.
The proposed native selection is 21 methods / 23 invocations, not a test result.

This owner does not by itself prove coverage of every later descendant-only
adaptive layout. Actual native21, original75ee trace-OFF portrait/return-wide,
real post-resize thumbnail touch, wrapper accessibility, bilingual/TTS geometry
and teardown/memory acceptance remain required. Programmatic go(to:) in the
new tests is not a thumbnail touch. Original75ee and83e UI sources, viewport
bf404, observer302666, witness675151, every engine and persistence/identity
contract remain unchanged. Approved crypto removal remains intact. Historical
1357/1360 broad results and Publishing/lifetime failures stay open. MASTER stays
open; no build1067 or TestFlight acceptance is claimed by this source candidate.

## PDF annotation packet completeness

ReadrPDFSelectionSnapshot keeps the frozen native selection and verbatim text
for Copy, Ask AI and Listen. The point-based overload freezes the logical
excerpt, line rectangles and narration target together. It requires both
endpoints from the caller. Native-only and multi-page captures still use
PDFKit's verbatim string. Its annotation events form one complete capture
packet: a selected page with native ranges that cannot be reconstructed, or
nonempty selected text without finite positive line geometry, makes the packet
unavailable. Pages with no selected native ranges and successfully reconstructed
whitespace-only selections contribute no annotation event.

UIKit draws a PDF selection as one continuous native range. For a corrected
selection ReadrPDFSelectionPainter wraps the views of the active
UITextSelectionDisplayInteraction and supplies the lines and handle positions
from ReadrPDFSelectionPaint. A gesture of its own drags those handles.

PDFReaderContainerView rejects an unavailable packet through its existing status
path before clearing selection handles or saving a highlight/note. Canonical
per-page locators, the existing writer and retry suffix remain unchanged. This
capture rule does not make later database writes atomic. The bounded real-PDFKit
regressions and original tests still require compilation and native execution.


### Selection Translate readiness and pending-text ownership

The Readr selection menu continues to route Translate through
`readerTranslateRequested` with the existing reader token and native
`TextSelectionInfo`. `ReaderContainerView` rejects other reader identities and
empty selections before changing presentation. A valid selection is retained
verbatim while the existing AI readiness sheet supplies the AI and
provider setup controls. AI is always on (ADR 0002), so this branch is a fallback. The unavailable branch does not call `ensureAIReady`
or submit a translation request.

Readiness completion opens the existing AI panel only after sheet dismissal
and a fresh availability/mounted-reader check. The original Translate apply
path then consumes the parked text; the already-open panel path remains
supported. Ask AI and Translate supersede each other's pending text.
Abandoning readiness or leaving the reader clears both pending values and the
handoff flag. No selected text, provider, fingerprint, locator or
annotation data is persisted by this presentation routing.

## Nook article presentation foundation (2026-12-14, WI1)

`NookKit.ReaderPresentationSession` is the transient presentation owner intended
for one mounted library/window. It uses the original `Article` and
`ReaderViewMode`, retains one current Article snapshot and an ordered queue of
Article IDs, and keeps temporary browser state separate from shared domain data.
It does not create a Store, database, parser, translation session or persistent
document/window identity. `ReaderStore` and `ReaderArticleSession` stay unchanged.

Opening captures the actual source order, removes duplicate IDs in first-seen
order, and uses a singleton if that source does not contain the opened article.
An active route does not silently adopt a different window's source/filter order.
Live matching article lookup wins; unavailable current data may use the captured
snapshot. Confirmed deletion and mismatched IDs never use that fallback. Only
confirmed removed neighbours may be skipped; unavailable neighbours stop
traversal. Preview and advance share the same ordered lookup.

MainActor-isolated request tokens qualify one owner and revision. A new request,
route/presentation change or relevant removal invalidates prior completions.
Success and error completion consume the current token once. Reentrant lookup
and browser-preference callbacks cannot commit a stale step over a newer route.
Explicit close clears the route; suspension keeps it and dismisses the browser.

This change is the tested foundation only. Existing SwiftUI callers have not
been rewired, so it does not yet repair the running article UI. The follow-up
must preserve the original reader/list/browser components, distinguish stale
nil bindings during resize from explicit Back, qualify each sheet presentation
and saved-link side effect, reset browser content by article identity, and use
the real Store/offline/deletion lookup. Shared filters, persisted window/scroll
restoration, text selection, Notes, Hanlin and TTS remain separate work.

`ReaderPresentationSessionTests` contains 36 focused Swift Testing cases.
The actual component plus unchanged original model/mode files compiled and ran
in a bounded macOS Foundation proof; original resources supplied the generated
SwiftPM `Bundle.module` accessor. The initial missing-type compile-RED is TDD
evidence, not a native UI reproducer. Full Nook package/app compilation and native
navigation acceptance remain required in the coordinated integration lane.
