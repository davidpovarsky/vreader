// Purpose: SwiftUI container for the PDF reader. Composes the PDFViewBridge
// with loading/error/password overlays, reading progress bar, session chrome,
// and PDF text selection / highlight annotation pipeline.
//
// Key decisions:
// - Owns PDFReaderViewModel lifecycle (close on disappear).
// - Bridge calls ViewModel directly (no delegate protocol needed).
// - Bridge is always mounted; loading/password/error are overlays.
// - Shows password prompt overlay for encrypted PDFs.
// - ReadingProgressBar wired via PDFProgressHelper for page-level scrubbing.
// - Page indicator and session time overlay at bottom.
// - Captures settled native PDF selections with per-page annotation geometry.
// - Uses the shared compact Readr selection menu with reader-scoped tokens.
// - "Add Note" opens a TextEditor sheet and persists highlight with note text.
// - Highlights stored in SwiftData (non-destructive — not written into the PDF file).
// - After persisting a highlight, passes anchor to bridge for visible annotation creation.
// - On document open, fetches saved highlights and passes to bridge for restoration.
// - Posts .readerPositionDidChange notification for AI panel live locator.
//
// @coordinates-with: PDFReaderViewModel.swift, PDFViewBridge.swift,
//   PDFPasswordPromptView.swift, ReadingProgressBar.swift, PDFProgressHelper.swift,
//   PDFAnnotationBridge.swift, HighlightPersisting.swift, PDFPageNavigator.swift

#if canImport(UIKit)
import SwiftUI
import SwiftData
import PDFKit
import UIKit

/// Container view for the PDF reader screen.
struct PDFReaderContainerView: View {
    let fileURL: URL
    let viewModel: PDFReaderViewModel
    var readerToken: UUID? = nil
    var onPDFConnectionChange: ((ReadrPDFViewConnection?) -> Void)? = nil
    var modelContainer: ModelContainer?
    var ttsService: TTSService?
    /// Bug #198: settings store threaded so the PDFView gutter background can
    /// flip to match the current reader theme (Feature #60 WI-11: the
    /// 5-theme `ReaderThemeV2` — Paper / Sepia / Dark / OLED / Photo).
    /// Optional to preserve source-compatibility for existing callers; nil
    /// means the bridge falls back to PDFKit's default gutter color.
    var settingsStore: ReaderSettingsStore?

    @State var password: String = ""
    @State var submittedPassword: String?
    @State var passwordAttemptId: Int = 0
    @State var restoredPage: Int?
    @State var readingProgress: Double = 0
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// Mirrors ReaderContainerView's chrome toggle so the bottom overlay hides with the nav bar.
    @State var isChromeVisible = true
    @State var pdfViewConnection = ReadrPDFViewConnection()
    @AppStorage(ReadrPDFPreferences.thumbnailsKey) var showsPDFThumbnails = false
    @AppStorage(ReadrPDFPreferences.progressKey) var showsPDFProgress = false
    @State var selectionTokenCache = ReadrPDFSelectionCache()
    /// First source-page event for a note draft and the existing debug harness.
    @State var pendingSelectionEvent: ReaderSelectionEvent?
    @State var pendingNoteEvents: [ReaderSelectionEvent] = []
    @State var isSavingPDFNote = false
    @State var noteSaveError: String?
    @State var isSavingPDFHighlight = false
    @State var failedHighlightEvents: [ReaderSelectionEvent] = []
    @State var failedHighlightColor = "yellow"
    @State var showHighlightSaveError = false
    /// Saved highlights to restore as visible annotations when the document loads.
    @State var savedHighlightRecords: [HighlightRecord]?
    /// Pending highlight to create as a visible annotation after persist.
    @State var pendingHighlightPayload: PDFHighlightNotificationPayload?
    /// Incremented each time a new highlight is persisted, triggers updateUIView.
    @State var pendingHighlightId: Int = 0
    /// Whether the note input sheet is visible.
    @State var showNoteSheet = false
    /// Phase R4: highlight renderer and coordinator.
    ///
    /// Internal (not `private`) so the DEBUG-only `pdf-highlight` verification
    /// observer in `PDFReaderContainerView+DebugBridgePDFHighlight.swift` can
    /// read the renderer's `document` — the live, already-unlocked
    /// `PDFDocument` the reader is showing — to derive the selected text under
    /// a rect (Codex Gate-4 round-2 MEDIUM 1) instead of reloading from URL.
    @State var highlightRenderer = PDFHighlightRenderer()
    @State var highlightCoordinator: HighlightCoordinator?
    /// Text input for the note being added.
    @State var noteText = ""
    /// Temporary search highlight text quote for navigating to search results (bug #43).
    /// Set when receiving .readerNavigateToLocator with textQuote, cleared after display.
    @State var searchHighlightText: String?
    /// Page navigator for tap zone integration (WI-B09).
    @State private var pageNavigator = PDFPageNavigator()

    // MARK: - Feature #56 WI-13: bilingual reading state
    //
    // The PDF below-page bilingual translation panel — the entire
    // user-visible bilingual surface for PDF (PDF can't reflow page
    // glyphs, so the interlinear renderer used by EPUB/Foliate/TXT/MD
    // doesn't apply). State threading mirrors TXT/MD/EPUB containers.
    //
    // The actual lifecycle, helpers, and `.safeAreaInset` panel
    // composition live in `PDFReaderContainerView+Bilingual.swift`.

    @State var bilingualViewModel: BilingualReadingViewModel?
    @State var showBilingualSetupSheet: Bool = false
    @State var bilingualSetupState: BilingualSetupSheetState = .defaultValue
    /// Feature #99 WI-4: the setup sheet's frame (first-enable vs
    /// edit) + the edit frame's cached-language inputs + the
    /// generation-stamped fetch (a superseded presentation's completion
    /// is dropped).
    @State var bilingualSetupMode: BilingualSetupSheetMode = .firstEnable
    @State var bilingualCachedLanguages: Set<String> = []
    @State var bilingualCachedLanguagesFetcher = BilingualCachedLanguagesFetcher()
    /// Per-session collapsed presentation of the panel — false means
    /// the body is visible. Resets on book re-open (not persisted).
    @State var bilingualPanelCollapsed: Bool = false

    // Separate concrete view expressions keep the native compiler within its
    // type-check budget without changing modifier order or bridge identity.
    private var pdfContent: some View {
        VStack(spacing: 0) {
            pdfSurface
            if showsPDFThumbnails && isChromeVisible && viewModel.isDocumentLoaded {
                ReadrPDFThumbnailStrip(pdfView: pdfViewConnection.pdfView)
                    .frame(height: 116)
                    .background(ReadrPalette(theme: settingsStore?.theme ?? .paper).elevated)
                    .overlay(alignment: .top) {
                        ReadrPalette(theme: settingsStore?.theme ?? .paper).line.frame(height: 0.5)
                    }
            }
        }
        .selectionPopoverPresenter(
            theme: settingsStore?.theme ?? .paper,
            onDismiss: { selectionTokenCache.clear() }
        )
        // Feature #64 WI-7: a tap on a persisted PDF highlight annotation
        // opens the unified cross-format highlight-action popover (color /
        // note / copy / share / delete) — superseding feature #55's note
        // preview and feature #53's long-press delete `UIMenu`. `mutating`
        // is the PDF `HighlightCoordinator`.
        .unifiedHighlightPopoverPresenterIfAvailable(
            modelContainer: modelContainer,
            bookFingerprintKey: viewModel.bookFingerprintKey,
            mutating: highlightCoordinator,
            theme: settingsStore?.theme ?? .paper
        )
    }

    private var lifecycleContent: some View {
        pdfContent
        .onAppear { onPDFConnectionChange?(pdfViewConnection) }
        .task {
            viewModel.beginLoading()
        }
        .onDisappear {
            onPDFConnectionChange?(nil)
            invalidatePDFSelectionMenu()
            let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
            Task {
                await viewModel.close()
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background, .inactive:
                let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
                Task {
                    await viewModel.onBackground()
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                    }
                }
            case .active:
                viewModel.onForeground()
            @unknown default:
                break
            }
        }
        .task(id: viewModel.isDocumentLoaded) {
            if viewModel.isDocumentLoaded {
                // PERF: Restore position first (needed for display), defer the rest
                restoredPage = await viewModel.restorePosition()
                pageNavigator.totalPages = viewModel.totalPages
                if let page = restoredPage {
                    pageNavigator.syncCurrentPage(page)
                }
                // Defer: session, lastOpened, highlights — don't block content
                Task {
                    try? viewModel.startSession()
                    await viewModel.updateLastOpened()
                    if let container = modelContainer {
                        let persistence = PersistenceActor(modelContainer: container)
                        if highlightCoordinator == nil {
                            highlightCoordinator = HighlightCoordinator(
                                renderer: highlightRenderer,
                                persistence: persistence,
                                bookFingerprintKey: viewModel.bookFingerprintKey
                            )
                        }
                        let records = try? await persistence.fetchHighlights(
                            forBookWithKey: viewModel.bookFingerprintKey
                        )
                        if let records, !records.isEmpty {
                            savedHighlightRecords = records
                        }
                    }
                }
            }
        }
    }

    private var navigationContent: some View {
        lifecycleContent
        .onReceive(NotificationCenter.default.publisher(for: .readerBookmarkRequested)) { _ in
            guard let container = modelContainer, viewModel.isDocumentLoaded else { return }
            let persistence = PersistenceActor(modelContainer: container)
            let locator = viewModel.makeCurrentLocator()
            Task {
                do {
                    try await persistence.addBookmark(
                        locator: locator,
                        title: nil,
                        toBookWithKey: viewModel.bookFingerprintKey
                    )
                    HapticFeedbackProvider().triggerLightImpact()
                } catch {}
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerContentTapped)) { _ in
            isChromeVisible.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
            guard viewModel.isDocumentLoaded else { return }
            pageNavigator.nextPage()
            let page = pageNavigator.currentPage
            restoredPage = page
            viewModel.pageDidChange(to: page)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
            guard viewModel.isDocumentLoaded else { return }
            pageNavigator.previousPage()
            let page = pageNavigator.currentPage
            restoredPage = page
            viewModel.pageDidChange(to: page)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNavigateToLocator)) { notification in
            guard AIReaderNavigationTarget.accepts(
                notification, readerToken: readerToken
            ), let locator = notification.object as? Locator,
                  let page = locator.page else { return }
            restoredPage = page
            viewModel.pageDidChange(to: page)
            // Show search highlight at the match location (bug #43)
            if let textQuote = locator.textQuote,
               !textQuote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                searchHighlightText = textQuote
            }
        }
        .onChange(of: viewModel.currentPageIndex) { _, newPage in
            readingProgress = PDFProgressHelper.progressForPage(
                currentPageIndex: newPage,
                totalPages: viewModel.totalPages
            )
            // Keep page navigator in sync with PDFView scroll (WI-B09)
            pageNavigator.syncCurrentPage(newPage)
            // Notify ReaderContainerView of the live position for AI panel.
            let locator = viewModel.makeCurrentLocator()
            NotificationCenter.default.post(
                name: .readerPositionDidChange, object: locator
            )
        }
    }

    var body: some View {
        navigationContent
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRequested)) { notification in
            handlePDFHighlightRequest(notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) { notification in
            handlePDFNoteRequest(notification)
        }
        // Bug #88: re-render highlights after annotation import
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightsDidImport)) { _ in
            if let coordinator = highlightCoordinator {
                Task { await coordinator.restoreAll() }
            }
        }
        // Phase R4b: delegate highlight removal to coordinator (fixes bug #87)
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRemoved)) { notification in
            guard let idString = notification.object as? String,
                  let highlightId = UUID(uuidString: idString) else { return }
            if let coordinator = highlightCoordinator {
                Task { await coordinator.handleRemoval(highlightId: highlightId) }
            } else {
                // Fallback: direct renderer removal
                highlightRenderer.remove(id: highlightId)
            }
            savedHighlightRecords?.removeAll { $0.highlightId == highlightId }
        }
        .alert("Couldn't save highlights", isPresented: $showHighlightSaveError) {
            Button("Retry") {
                guard let container = modelContainer else { return }
                savePDFHighlightEvents(failedHighlightEvents, container: container, color: failedHighlightColor)
            }
            Button("Cancel", role: .cancel) { failedHighlightEvents = [] }
        } message: {
            Text("Some page highlights couldn't be saved. Retry saves only the remaining pages.")
        }
        .sheet(isPresented: $showNoteSheet, onDismiss: clearPDFNoteDraft) {
            pdfNoteInputSheet
        }
        // Feature #56 WI-13: lazy bilingual VM construction, More-menu
        // toggle observer, retry / open-AI-tab observers, setup-sheet
        // presentation. See `PDFReaderContainerView+Bilingual.swift`.
        .modifier(bilingualSurfacesModifier)
        // Feature #99 WI-4: keyed re-entry — present the edit-framed
        // translation-settings sheet.
        .bilingualTranslationSettingsObserver(
            bookFingerprintKey: viewModel.bookFingerprintKey
        ) { handleTranslationSettingsRequest(bookTitle: $0) }
        // Feature #17: DEBUG-only `pdf-highlight` verification-harness observer.
        // Release builds get an `EmptyModifier` stub (see
        // `PDFReaderContainerView+DebugBridgePDFHighlight.swift`).
        .modifier(debugBridgePDFHighlightObserverModifier)
    }

}
#endif
