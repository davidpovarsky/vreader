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
    @State var showArticleGuidance = false

    // `@State` kept `internal` so the `+Export` / `+Support` extensions
    // can read it (the `+Sheets.swift` cross-file pattern).
    @State var activeFilter: HighlightsSheetFilter
    @State var presentingFilter = false
    @State var highlightVM: HighlightListViewModel?
    @State var annotationVM: AnnotationListViewModel?
    @State var didLoad = false
    /// Bug #249 — the single per-row interaction state for the delete
    /// affordance. SHEET-owned so at most one row is non-default at a time
    /// (the `vreader-notes-delete.jsx` `HighlightsSheetV4` invariant).
    @State var rowState: NotesRowState = .resting
    // Export flow state — driven by `HighlightsSheet+Export.swift`.
    struct ExportFile: Identifiable {
        let url: URL
        var id: URL { url }
    }
    @State var exportFile: ExportFile?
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
        readerBookTitle: String? = nil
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
        self._activeFilter = State(initialValue: initialFilter)
    }

    func navigateHighlight(_ record: HighlightRecord) {
        if let onNavigateHighlight { onNavigateHighlight(record) }
        else { onNavigate(record.locator) }
    }

    // MARK: - Body

    var body: some View {
        Group {
            if isReaderInspector {
                readrNotesPanel
            } else {
                ReaderSheetChrome(
                    theme: theme,
                    title: String(localized: "Annotations"),
                    onClose: showsCloseButton ? onDismiss : nil,
                    trailing: { exportButton }
                ) {
                    VStack(spacing: 0) {
                        filterChipRow
                        scrollableStream
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("highlightsSheet")
            }
        }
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

    // MARK: - Export button (the sole trailing affordance)

    /// The designed Share/export button — `HighlightsSheetV3`'s trailing
    /// slot is exactly one Share button (round-2 finding 2). The import
    /// affordance is deferred to needs-design #963.
    ///
    /// The label is sized to a 44×44pt tap target via `.frame` +
    /// `.contentShape` — the designed 16pt icon stays visually
    /// unchanged, only the hit area meets the HIG / accessibility-audit
    /// minimum (the bare 16pt glyph is otherwise an undersized target).
    @ViewBuilder
    private var exportButton: some View {
        Button {
            Task { await exportAnnotations() }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Share annotations")
        .accessibilityIdentifier("annotationsExportButton")
    }

    // MARK: - Filter chips

    @ViewBuilder
    private var filterChipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(HighlightsSheetFilter.allCases) { filter in
                    filterChip(filter)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private func filterChip(_ filter: HighlightsSheetFilter) -> some View {
        let isActive = filter == activeFilter
        Button {
            activeFilter = filter
        } label: {
            HStack(spacing: 6) {
                Text(LocalizedStringKey(filter.rawValue))
                    .readrSans(12, weight: .medium, relativeTo: .caption)
                Text("\(filterCounts[filter] ?? 0)")
                    .font(.system(size: 10.5))
                    .opacity(0.7)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(
                            isActive
                                ? Color.black.opacity(theme.isDark ? 0.18 : 0.0)
                                : Color.clear
                        )
                    )
            }
            .foregroundStyle(chipForeground(isActive: isActive))
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 8).fill(chipBackground(isActive: isActive))
            )
            .overlay(alignment: .bottom) {
                if isActive { ReadrPalette(theme: theme).ink.frame(height: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("highlightsSheetFilter\(filter.rawValue)")
    }

    private func chipForeground(isActive: Bool) -> Color {
        isActive ? ReadrPalette(theme: theme).ink : ReadrPalette(theme: theme).muted
    }

    private func chipBackground(isActive: Bool) -> Color {
        isActive ? ReadrPalette(theme: theme).elevated : .clear
    }

    // MARK: - Card stream body

    var scrollableStream: some View {
        ScrollView { streamBody }
            .overlayPreferenceValue(NotesActionMenuAnchorKey.self) { anchor in
                if let anchor, rowState.phase == .menuOpen, let id = rowState.activeRowId,
                   let item = currentStream.first(where: { $0.id == id }) {
                    GeometryReader { proxy in
                        let source = proxy[anchor]
                        let visibleSource = source.intersection(CGRect(origin: .zero, size: proxy.size))
                        if !visibleSource.isEmpty {
                            NotesActionMenuPlacement(source: visibleSource) {
                                NotesActionMenu(theme: theme, kind: actionKind(for: item),
                                    onEdit: { edit(item) }, onCopy: { copy(item) },
                                    onDelete: { beginDeleteConfirmation(for: item.id) })
                            }
                        }
                    }
                }
            }
    }

    @ViewBuilder
    var streamBody: some View {
        let stream = currentStream
        if !stream.isEmpty {
            LazyVStack(spacing: 12) {
                ForEach(stream) { item in
                    card(for: item)
                }
            }
            // The inspector panel already supplies its own side margins.
            .padding(.horizontal, isReaderInspector ? 0 : 18)
            .padding(.top, 12)
            .padding(.bottom, 24)
        } else if didLoad {
            AnnotationsEmptyStateView(
                theme: theme,
                accessibilityIdentifier: emptyStateIdentifier,
                art: AnyView(EmptyHighlightsArt(theme: theme)),
                title: emptyTitle(activeFilter),
                body: emptyBody(activeFilter)
            )
        } else {
            Color.clear.frame(height: 1)
        }
    }

    /// One stream row, wrapped in its delete-affordance chrome
    /// (`NotesDeleteRow`). The card-building helpers live in
    /// `HighlightsSheet+Delete.swift`.
    @ViewBuilder
    func card(for item: AnnotationStreamItem) -> some View {
        let phase = rowState.phase(for: item.id)
        NotesDeleteRow(
            theme: theme,
            phase: phase,
            onEdit: { edit(item) },
            onDelete: { beginDeleteConfirmation(for: item.id) },
            onRevealSwipe: { revealSwipe(for: item.id) },
            onDismiss: { dismissRowState() }
        ) {
            cardContent(for: item, phase: phase)
        }
    }
}
