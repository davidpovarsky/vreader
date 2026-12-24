// Purpose: Feature #62 WI-4 — the review half of the annotations-panel
// split: the All / Highlights / Notes / Bookmarks unified card stream.
//
// `HighlightsSheet` is the "revisit reading" sheet. It wraps the shared
// `ReaderSheetChrome` with `title: "Annotations"` and a single designed
// Share/export button in the trailing slot (the #860 `HighlightsSheetV3`
// design — see the import-deferral note below). A horizontally-scrolling
// filter-chip row with per-filter count badges sits over a unified card
// stream rendering `HighlightCardV3` / `StandaloneNoteCard` per
// `AnnotationStreamItem`.
//
// **Import-deferral (Gate-2 round-2 finding 2 / needs-design #963)**:
// the committed design has NO import affordance, so `HighlightsSheet`
// ships ONLY the designed export button. The `AnnotationImporter`
// engine + the import flow are RETAINED (compiled, tested) in
// `HighlightsSheet+Export.swift` as `private` reachable-once-#963-lands
// code — no `.fileImporter` UI, no import button. Import being briefly
// UI-unreachable is a tracked regression (#963), not a silent drop.
//
// The export flow lives in `HighlightsSheet+Export.swift`; the
// count/stream helpers + DEBUG hooks in `HighlightsSheet+Support.swift`.
// Bug #249 / GH #1080 — the per-card delete affordance (the trailing ⋯ menu,
// the inline confirm strip, the left-swipe drawer) is driven by the
// SHEET-owned `rowState` (`NotesRowState`); its actions + card composition
// live in `HighlightsSheet+Delete.swift`.
//
// @coordinates-with: HighlightsSheet+Export.swift, HighlightsSheet+Support.swift,
//   HighlightsSheet+Delete.swift, HighlightAnnotationCard.swift,
//   StandaloneNoteCard.swift, NotesRowState.swift, NotesActionMenu.swift,
//   NotesDeleteConfirm.swift, NotesDeleteRow.swift, AnnotationStreamBuilder.swift,
//   AnnotationsEmptyStateView.swift, ReaderSheetChrome.swift,
//   HighlightListViewModel.swift, AnnotationListViewModel.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`

import SwiftUI
import SwiftData

/// The review annotations sheet — All / Highlights / Notes / Bookmarks.
struct HighlightsSheet: View {
    let bookFingerprintKey: String
    let modelContainer: ModelContainer
    /// The book's TOC — used to resolve each card's chapter label.
    /// Empty for books that ship no TOC; the card meta then degrades to
    /// the page (or nothing) per the design's graceful fallback.
    let tocEntries: [TOCEntry]
    let theme: ReaderThemeV2
    let onNavigate: (Locator) -> Void
    let onDismiss: () -> Void
    /// Library review can edit through the existing editors without assuming
    /// a reader notification subscriber is already mounted. Nil keeps the
    /// original in-reader navigation/edit handoff unchanged.
    let onEdit: ((AnnotationStreamItem) -> Void)?
    /// Full-window library review is not a dismissible sheet.
    let showsCloseButton: Bool
    let readerToken: UUID?
    /// PDF review can retain its saved geometry and exact quote. Other readers
    /// keep the original Locator-only callback unless they opt into this seam.
    let onNavigateHighlight: ((HighlightRecord) -> Void)?
    let isReaderInspector: Bool
    let onCreateArticle: ((String) -> Void)?
    let readerBookTitle: String?
    let onAsk: (() -> Void)?
    @State var showArticleGuidance = false
    @Environment(\.isReaderColumn) var isReaderColumn

    // `@State` kept `internal` so the `+Export` / `+Support` extensions
    // can read it (the `+Sheets.swift` cross-file pattern).
    @State var activeFilter: HighlightsSheetFilter
    @State var highlightVM: HighlightListViewModel?
    @State var annotationVM: AnnotationListViewModel?
    @State var didLoad = false
    // Export flow state — driven by `HighlightsSheet+Export.swift`.
    @State var exportFile: AnnotationExportFile?
    @State var exportMessage: String?

    init(
        bookFingerprintKey: String,
        modelContainer: ModelContainer,
        tocEntries: [TOCEntry] = [],
        theme: ReaderThemeV2,
        initialFilter: HighlightsSheetFilter = .all,
        onNavigate: @escaping (Locator) -> Void,
        onDismiss: @escaping () -> Void,
        onEdit: ((AnnotationStreamItem) -> Void)? = nil,
        showsCloseButton: Bool = true,
        readerToken: UUID? = nil,
        onNavigateHighlight: ((HighlightRecord) -> Void)? = nil,
        isReaderInspector: Bool = false,
        onCreateArticle: ((String) -> Void)? = nil,
        readerBookTitle: String? = nil,
        onAsk: (() -> Void)? = nil
    ) {
        self.bookFingerprintKey = bookFingerprintKey
        self.modelContainer = modelContainer
        self.tocEntries = tocEntries
        self.theme = theme
        self.onNavigate = onNavigate
        self.onDismiss = onDismiss
        self.onEdit = onEdit
        self.showsCloseButton = showsCloseButton
        self.readerToken = readerToken
        self.onNavigateHighlight = onNavigateHighlight
        self.isReaderInspector = isReaderInspector
        self.onCreateArticle = onCreateArticle
        self.readerBookTitle = readerBookTitle
        self.onAsk = onAsk
        self._activeFilter = State(initialValue: initialFilter)
    }

    func navigateHighlight(_ record: HighlightRecord) {
        if let onNavigateHighlight { onNavigateHighlight(record) }
        else { onNavigate(record.locator) }
    }

    // MARK: - Body

    var body: some View {
        notesPanel
        .alert("Create Article", isPresented: $showArticleGuidance) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Highlight a passage first, then create an article from your highlights.")
        }
        .task {
            guard highlightVM == nil else { return }
            let persistence = PersistenceActor(modelContainer: modelContainer)
            let hVM = HighlightListViewModel(
                bookFingerprintKey: bookFingerprintKey,
                store: persistence,
                totalTextLengthUTF16: nil
            )
            let aVM = AnnotationListViewModel(
                bookFingerprintKey: bookFingerprintKey,
                store: persistence
            )
            await hVM.loadHighlights()
            await aVM.loadAnnotations()
            highlightVM = hVM
            annotationVM = aVM
            didLoad = true
        }
        .sheet(item: $exportFile) { file in
            ShareActivityView(activityItems: [file.url])
                .ignoresSafeArea()
        }
        .alert(
            "Export",
            isPresented: Binding(
                get: { exportMessage != nil },
                set: { if !$0 { exportMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { exportMessage = nil }
        } message: {
            Text(exportMessage ?? "")
        }
    }
}
