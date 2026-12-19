// Purpose: Navigation container that dispatches to format-specific reader views.
// Determines reader type from book format and provides shared chrome.
//
// Key decisions:
// - Dispatches to a format-specific reader host by `ReaderEngine.resolve(format:)`
//   — an internal per-format engine selector (feature #54). There is no
//   user-visible reading-mode toggle.
// - File URL resolved from fingerprintKey using the sandbox import convention.
// - DocumentFingerprint parsed from the canonical key string.
// - Format host views (TXTReaderHost, etc.) extracted to ReaderFormatHosts.swift (WI-004).
// - Annotations sheets: feature #62 split the unified panel into
//   `TOCSheet` (Contents/Bookmarks) + `HighlightsSheet` (review),
//   routed via `AnnotationsSheetRoute`.
// - Native Readr toolbar groups surround the unchanged format hosts.
// - TOC entries computed per format: EPUB from spine items, PDF from outline tree, TXT from Legado rules.
// - Search sheet wired with SearchService, SearchViewModel, and SearchView.
// - Book content is indexed for search on first open using format-specific extractors.
// - AI button conditionally shown when feature flag is ON and API key exists (WI-010).
// - AIReaderPanel presented as sheet for summarization, translation, and chat (WI-010, WI-012).
// - AITranslationViewModel created alongside AIAssistantViewModel for bilingual translation.
// - AIChatViewModel created with book fingerprint and book content context.
// - Book text loaded for AI; AIContextExtractor extracts ~2500 chars around current position.
// - EPUB text extracted via EPUBParser + EPUBTextExtractor.stripHTML (not raw ZIP read).
// - AI panel locator uses live reader position via .readerPositionDidChange notification.
//
// - ThemeBackgroundView shown behind reader content when useCustomBackground is ON.
//
// @coordinates-with: ReaderTopChrome.swift, ReaderBottomChrome.swift, ReaderFormatHosts.swift,
//   TOCSheet.swift, HighlightsSheet.swift, AnnotationsSheetRoute.swift,
//   ReaderSettingsStore.swift, ReaderSettingsPanel.swift,
//   DocumentFingerprint.swift, SearchView.swift, ThemeBackgroundView.swift,
//   ReaderAICoordinator.swift, ReaderSearchCoordinator.swift,
//   ReaderUnifiedCoordinator.swift, ReaderTOCBuilder.swift

import SwiftUI
import SwiftData
import os

/// Non-observable reference cache retained by the reader's SwiftUI state.
/// It keeps the lazy environment-dependent coordinator stable without
/// publishing changes while SwiftUI is evaluating the reader hierarchy.
@MainActor
private final class ReaderAICoordinatorStorage {
    var value: ReaderAICoordinator?
}

/// Container view that dispatches to the correct format-specific reader.
struct ReaderContainerView: View {

    let book: LibraryBookItem

    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var modelContext
    /// Feature #86 WI-4: persistence for the AI Chat sources cache (the
    /// `PersistenceActor`, which conforms to the three annotation-persisting
    /// protocols). Nil in previews / no-store contexts → sources simply stay empty.
    // `internal` (not `private`): the feature #101 WI-2b reading-time
    // mirror in `+Sheets.swift` fetches per-book stats through it.
    @Environment(\.persistenceActor) var persistenceActor
    @State var settingsStore = ReaderSettingsStore()
    @State var showSettings = false
    /// Feature #61 WI-3: whether the reader Book Details sheet is
    /// presented — driven by the More-menu's "Book details" row,
    /// replacing the feature-#60 WI-6c settings-panel interim.
    /// `internal` (not `private`) because the More-menu router and the
    /// `bookDetailsSheet` content both live in the `+Sheets.swift`
    /// extension — same reason as the sibling `showSettings` /
    /// `showShareSheet` flags.
    @State var showBookDetails = false
    /// Feature #101 WI-2b: the live session display for THIS book,
    /// mirrored off `.readerSessionTimeDidChange` (~1 post/min from the
    /// lifecycle helper) so Book details' "This session" row has the
    /// latest value the moment the sheet opens — the same mirror pattern
    /// as `.readerBilingualDidChange` → chrome state. nil = no live
    /// session yet (the row shows "—").
    @State var currentSessionDisplay: String?
    /// Feature #101 WI-2b: the Reading time group's persisted inputs
    /// (per-book stats record + earliest session date), fetched when the
    /// Book details sheet presents. nil hides the section while in flight.
    @State var bookDetailsReadingStats: BookReadingTimeStats?
    /// Feature #61 WI-4: set by the Book Details "Export annotations…"
    /// row. The annotations panel and Book Details are sibling sheets
    /// on this view, so the panel is opened from Book Details'
    /// `.sheet(onDismiss:)` once it has fully dismissed — presenting
    /// both in one state update can drop the second sheet.
    @State var exportAnnotationsAfterBookDetailsDismiss = false
    /// The Contents "Open Search" CTA is deferred until its native panel has
    /// fully dismissed. Compact sheets use onDismiss; the regular popover
    /// observes completed UIKit disappearance through the toolbar adapter.
    @State var openSearchAfterAnnotationsDismiss = false
    /// Presentation-only lifetime guard for a deferred Contents → Search handoff.
    @State var readerPresentationIsMounted = false
    /// Feature #62: which annotations sheet the reader presents — `nil`
    /// when none is up. Replaces the feature-#60 WI-6b
    /// `showAnnotationsPanel` + `annotationsPanelInitialTab` pair: the
    /// `TOCSheet` and `HighlightsSheet` are mutually exclusive, so one
    /// optional route makes that a type invariant and carries the
    /// initial tab/filter inline. Kept `internal` (not `private`) so the
    /// More-menu router in `+Sheets.swift` can write it.
    @State var annotationsRoute: AnnotationsSheetRoute?
    @State var showSearch = false
    // A search requested with chrome hidden must not present a popover
    // from the removed system toolbar item. Freeze the owner at request
    // time; both routes reuse the same SearchView and coordinator.
    @State var readrSearchUsesReaderSheet = false
    /// Feature #60 WI-6c: whether the reader More-menu popover is
    /// presented. The `⋯` button in `ReaderTopChrome` toggles it; the
    /// popover floats in the chrome overlay anchored to that button.
    @State var showMorePopover = false
    /// Native More owns one selection until its exact presentation dismisses.
    @State var readrMorePresentationGeneration: UInt64 = 0
    @State var pendingReadrMoreNotification: (generation: UInt64, notification: Notification)?
    /// Feature #60 WI-6c: whether the system share sheet for the book
    /// file is presented — driven by the More-menu's "Share book" row.
    @State var showShareSheet = false
    @State var showAIPanel = false
    /// Bug #308 (Feature #82): the in-reader AI readiness sheet, presented from
    /// the bottom-bar AI button when AI is unconfigured (instead of a no-op).
    @State var showAIReadiness = false
    /// Bug #308: when readiness completes, open the AI panel — but only AFTER
    /// the readiness sheet fully dismisses (sibling-sheet handoff; opening both
    /// in one update drops the panel). Set on ready, consumed in `onDismiss`.
    @State var pendingOpenAIPanelAfterReadiness = false
    @State private var readinessSelectionRequestToken: UUID?
    @State var aiInitialTab: AIReaderTab = .summarize
    /// Feature #78 (Ask-AI on selection): the selected text awaiting seed into
    /// the AI Chat input. When AI is configured it's seeded immediately; when
    /// unconfigured it's parked here so it SURVIVES the readiness handoff and is
    /// drained when the AI panel actually opens. Cleared on a non-handoff
    /// readiness dismissal (abandoned) so a stale selection can't leak into a
    /// later AI open.
    @State var pendingAskAIText: String?
    /// Bug #314: the text-selection awaiting the Translate tab. Set by the
    /// `.readerTranslateRequested` consumer; applied (or cleared) on the AI
    /// panel open in `onChange(of: showAIPanel)` so a COLD open never inherits a
    /// stale `hasExplicitSelection` from a prior selection-translate (the
    /// translation VM is reused across opens). A selection survives AI readiness
    /// setup, but is discarded when setup is abandoned or Ask AI supersedes it.
    @State var pendingTranslateSelection: String?
    #if DEBUG
    /// Bug #256 — the AI sheet's active detent, bound to its
    /// `presentationDetents(_:selection:)`. DEBUG-only: only the DebugBridge
    /// `present?sheet=ai&detent=large` command drives it (to reveal the
    /// below-`.medium`-fold Translate result card CU-free). Defaults to
    /// `.medium`, so absent the command the sheet presents exactly as the
    /// Release build does. The binding is created lazily in `aiSheet`; the
    /// observer resets it to `.medium` on each fresh open so a prior
    /// `detent=large` doesn't leak into a later default open.
    @State var aiPanelDetent: PresentationDetent = .medium
    #endif
    /// Feature #56 WI-14 — the host-owned translate-entire-book view
    /// model + the resolved per-format text provider published by the
    /// active reader container. Set lazily on the first Book Details
    /// open. Lifetime tied to `ReaderContainerView` so a confirm-alert
    /// → status-sheet → cancel handoff survives Book Details dismiss.
    @State var translateBookVM: BookTranslationViewModel?
    /// Feature #56 WI-15 — the per-chapter re-translation view model + the
    /// list of `ProviderProfile`s the picker offers. The VM is constructed
    /// lazily on the first `.readerMoreReTranslateChapter` notification and
    /// held for the reader's lifetime so a picker → progress → complete →
    /// re-open cycle reuses the same selection state. The profile list is
    /// loaded fresh at picker-open time (Codex Gate-4-pattern from WI-14:
    /// the active profile may have changed between opens).
    @State var reTranslateVM: ChapterReTranslateViewModel?
    @State var reTranslateProviderProfiles: [ProviderProfile] = []

    /// Latest text provider published by the active reader container.
    /// TXT / EPUB / MD / Foliate containers post
    /// `.readerBookTranslationTextProviderAvailable` with their provider
    /// the moment it's ready (chapter index built, EPUB spine parsed,
    /// etc.); the host caches it here. The provider config snapshot is
    /// NOT cached — it's resolved fresh at confirm time so profile/model
    /// changes between Book Details open and translate tap are picked
    /// up (Codex Gate-4 medium finding).
    @State var translateBookTextProvider: (any ChapterTextProviding)?
    @State private var showDictionary = false
    @State private var dictionaryWord: String = ""
    /// Controls whether the navigation bar chrome is visible. Tap content to toggle.
    @State private var isChromeVisible = true
    @Environment(\.horizontalSizeClass) private var chromeSizeClass
    /// Actual detail width, not device width: a visible sidebar reduces the toolbar proposal.
    @State var readerChromeIsWide = false
    @AppStorage(ReadrPDFPreferences.thumbnailsKey) var readerChromeShowsPDFThumbnails = false
    // Retain only within this reader's live presentation, never on disk.
    @State var readerChatDraft = ""
    var chromeSizeClassIsRegular: Bool { chromeSizeClass == .regular }
    /// Computed TOC entries for the current book (format-specific).
    @State var tocEntries: [TOCEntry] = []
    /// Bug #313 r2: EPUB spine href order (empty for other formats) — feeds
    /// TOCSheet's preceding-entry fallback for entry-less spine items.
    @State var tocSpineHrefs: [String] = []
    /// Feature #62: true once the eager `ensureTOCReady()` build has
    /// completed. Passed into `TOCSheet` so its Contents tab does not
    /// flash a false "No table of contents" empty state when the
    /// Contents chrome button is tapped before the build resolves —
    /// the same load-vs-emptiness distinction `TOCSheet` already makes
    /// for bookmarks (`bookmarksDidLoad`).
    @State var tocDidLoad = false
    @State var nativeTextPagingAvailable = false
    @State var pdfConnection: ReadrPDFViewConnection?
    @AppStorage(ReadrPDFPreferences.readingModeKey)
    var readrPDFModeRaw = ReadrPDFReadingMode.originalPages.rawValue
    /// TTS service for read-aloud feature (WI-B03).
    @State var ttsService = TTSService(preferences: .standard, enableRemoteControls: true)
    @State var narrationStart = ReadrNarrationStartCoordinator()
    @State var foliateNarrationText: String?
    @State var lastNarrationNavigation: Locator?
    /// Current reading position for TOC scroll-to-current.
    @State var currentLocator: Locator?

    // MARK: - Coordinators

    @State private var aiCoordinatorStorage = ReaderAICoordinatorStorage()
    @State var searchCoordinator = ReaderSearchCoordinator()
    /// Feature #61 WI-4: drives the Book Details sheet's cover-replace
    /// PhotosPicker flow. Owned here (not inside `BookDetailsSheet`) so
    /// the pick survives the sheet's dismiss / re-present and its
    /// `coverVersion` bump re-renders the cover.
    @State var coverPickCoordinator = CoverPickCoordinator()

    /// Shared content cache — loads book text once, shared across AI/search/TTS.
    @State var contentCache = BookContentCache()

    /// Bug #142: per-reader instance token. Generated once per
    /// ReaderContainerView mount and threaded into both EPUB and Foliate
    /// bridges so the DebugBridge registry can disambiguate same-book
    /// reopens (a late didFinish from an outgoing webview cannot match
    /// the new reader's token even if the fingerprintKey matches).
    /// Used by the DEBUG-only registry API; the field itself is plain
    /// state with no Release-build cost beyond a UUID.
    @State private var readerToken: UUID = UUID()

    // MARK: - Feature #56 WI-10: bilingual reading parent state
    //
    // The bilingual VM lives in the per-format host (EPUB / Foliate /
    // TXT / MD / PDF), but the chrome (pill, More popover bilingual
    // row state) lives on the parent container. The host posts
    // `.readerBilingualDidChange` whenever its state changes; the
    // parent mirrors `isEnabled` + `targetLanguage` here so the
    // chrome can render without crossing the host boundary.

    /// Whether bilingual mode is active for the open book — mirrors
    /// the per-format host's VM state via `.readerBilingualDidChange`.
    /// Drives the `BilingualPill` render path in `ReaderTopChrome`.
    @State var bilingualActive: Bool = false

    /// The bilingual target language key (one of `BilingualLanguage.all`).
    /// Mirrored alongside `bilingualActive`; the pill resolves the
    /// glyph from this key via the registry's fallback.
    @State var bilingualLanguage: String?
    /// Feature #99 WI-3: the granularity mirror (rawValue) — rides the
    /// extended `.readerBilingualDidChange` payload; feeds the More-menu
    /// settings sub-line ("Chinese · Paragraph · Claude").
    @State var bilingualGranularity: String?
    /// Feature #99 WI-3: the active AI provider's display name, resolved
    /// from the `ProviderProfileStore` actor each time the More popover
    /// opens (generation-stamped — a superseded open's completion is
    /// dropped). nil drops the provider segment from the sub-line.
    @State var providerDisplayName: String?
    @State var providerNameFetchGeneration = 0

    /// Feature #57: handle to the live `FoliateSpikeView.Coordinator`
    /// for AZW3/MOBI books, populated by the spike's `makeCoordinator()`.
    /// The TTS path (`startTTS()`) calls the Coordinator's
    /// `extractPlainText()` through this box once the book has rendered.
    /// Holds the Coordinator `weak`, so this `@State` does not leak the
    /// reader. `internal` (not `private`) because narration lives
    /// in the `+Narration.swift` extension — same reason as the sibling
    /// `showSettings` / `showShareSheet` flags.
    @State var foliateCoordinatorBox = FoliateCoordinatorBox()

    #if DEBUG
    /// DebugBridge probe (feature #44). Registers on appear, unregisters on
    /// disappear. Holds a closure that the registry queries for the current
    /// position; v1 will wire per-format settle/eval hooks here.
    @State private var debugProbe: DebugReaderProbeAdapter?

    /// Bug #238 — in-flight bridge-search task. A new
    /// `.debugBridgeSearchCommand` URL cancels the previous task before
    /// spawning a new one; `.onDisappear` also cancels so a late completion
    /// can never fire `.readerNavigateToLocator` after the reader closes.
    /// `internal` (not `private`) for the +DebugBridgeSearch extension.
    @State var debugBridgeSearchTask: Task<Void, Never>?
    #endif

    var body: some View {
        ZStack {
            if settingsStore.useCustomBackground {
                ThemeBackgroundView(settingsStore: settingsStore)
            }

            Group {
                if let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) {
                    // Route by ReaderEngine (feature #54). Tap handling lives
                    // in each UIKit bridge (UITapGestureRecognizer with
                    // shouldRecognizeSimultaneously). Do NOT add a SwiftUI
                    // overlay — it blocks scroll gestures. (bug #70)
                    engineReaderView(fingerprint: fingerprint)
                } else {
                    fingerprintErrorView
                }
            }
            .accessibilityHidden(showMorePopover && isChromeVisible)

            // Feature #56 WI-14: reader-side translate-entire-book
            // banner — appears when a global translate job is in flight
            // for the open book. Tapping the banner body opens the
            // status sheet; the trailing close pill presents the cancel
            // confirmation. Anchored under the chrome.
            if let vm = translateBookVM, vm.progress.isRunning {
                VStack {
                    Spacer().frame(height: 88)
                    ReaderTranslateBanner(
                        progress: vm.progress,
                        targetLanguageLabel: "Chinese",
                        theme: settingsStore.theme,
                        onOpen: { vm.openStatusSheet() },
                        onCancel: { vm.requestCancel() })
                        .padding(.horizontal, 14)
                    Spacer()
                }
                .transition(.opacity)
                .allowsHitTesting(true)
            }
        }
        // Reader-specific appearance belongs to the document subtree.
        // Do not feed changing traits into the native navigation/toolbar
        // preference bridge or its inspector presentation host.
        .tint(ReadrPalette(theme: settingsStore.theme).ink)
        .environment(\.colorScheme, settingsStore.theme.preferredColorScheme)
        .environment(\.readrNativeChromeOwnsSafeArea, true)
        .modifier(narrationPresentation)
        .modifier(pdfPanelSourceObserver)
        .onReceive(NotificationCenter.default.publisher(for: .readerContentTapped)) { _ in
            // A content tap toggles the chrome. If the More popover is
            // open, the tap should dismiss it rather than (also)
            // flipping the chrome out from under it.
            if showMorePopover {
                showMorePopover = false
            } else {
                toggleChrome()
            }
        }
        // Feature #60 WI-6b: the shared `ReaderBottomChrome` toolbar
        // posts these instead of threading handler closures through
        // every per-format host view. Contents/Notes open the
        // annotations panel on the matching tab; Display opens reader
        // settings; AI opens the assistant when configured. Bundled
        // into one modifier so `body` stays inside the type-checker's
        // complexity budget.
        .readerToolbarActionObservers(
            onContents: {
                // Feature #62: Contents opens `TOCSheet`; Notes opens
                // `HighlightsSheet` on the All filter — the design's
                // bottom-chrome routing.
                annotationsRoute = AnnotationsSheetRoute.route(forChromeButton: .contents)
            },
            onNotes: {
                if readrHighlightsRoute != nil && !showAIPanel {
                    annotationsRoute = nil
                } else {
                    showAIPanel = false
                    annotationsRoute = AnnotationsSheetRoute.route(forChromeButton: .notes)
                }
            },
            onDisplay: { showSettings = true },
            onAI: {
                if resolvedAICoordinator.isAIAvailable {
                    showAIPanel = true
                } else {
                    // Bug #308 (Feature #82): instead of a silent no-op, route the
                    // unconfigured tap to the in-reader AI readiness sheet so the
                    // user can enable AI + grant consent + add a provider in place.
                    showAIReadiness = true
                }
            }
        )
        // Feature #60 WI-6c: the More-menu popover posts the five
        // `.readerMore*` notifications; each maps 1:1 from a
        // `ReaderMoreMenuRow`. Bundled into one modifier so `body`
        // stays inside the type-checker's complexity budget (same
        // reason as the WI-6b toolbar observers above). Action
        // semantics live in `handleMoreMenuAction(_:)`.
        .readerMoreMenuActionObservers(readerToken: resolvedAICoordinator.readerToken) { row in
            handleMoreMenuAction(row)
        }
        // Page turn from tap zones — handled by unified renderer directly.
        // Native mode bridges handle taps internally (center=chrome toggle).
        // Left/right zones only functional in unified paged mode. (bug #81)
        .accessibilityAction(named: isChromeVisible ? "Hide toolbar" : "Show toolbar") {
            toggleChrome()
        }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width >= 700
        } action: { readerChromeIsWide = $0 }
        .navigationTitle(book.title)
        .toolbar { readerChromeOverlay }
        .toolbar(isChromeVisible ? .visible : .hidden, for: .navigationBar)
        .toolbar(isChromeVisible ? .visible : .hidden, for: .bottomBar)
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .statusBarHidden(!isChromeVisible)
        .modifier(readrInspectorPresentation)
        .sheet(isPresented: readrReaderSearchBinding) {
            searchSheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(ReadrPalette(theme: settingsStore.theme).elevated)
        }
        .onChange(of: annotationsRoute) { _, route in
            // One native inspector column, exactly as in Readr. A request
            // for Notes changes presentation, never the underlying AI VM.
            if let route, case .highlights = route { showAIPanel = false }
        }
        // Bug #308 (Feature #82): the readiness sheet for the unconfigured
        // AI-button tap. On the ready transition it dismisses + opens the AI
        // panel — the availability gate now mirrors the active-provider
        // per-profile key, so the panel actually opens (no loop back).
        .sheet(isPresented: $showAIReadiness, onDismiss: finishAIReadiness) {
            ReaderAIReadinessSheet(
                theme: settingsStore.theme,
                onReady: {
                    guard showAIReadiness, readerPresentationIsMounted,
                          resolvedAICoordinator.isAIAvailable else { return }
                    pendingOpenAIPanelAfterReadiness = true
                    showAIReadiness = false
                }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerDefineRequested)) { notification in
            guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return }
            guard let info = notification.object as? TextSelectionInfo else { return }
            if let word = DictionaryLookup.extractWord(from: info.selectedText) {
                dictionaryWord = word
                showDictionary = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerTranslateRequested)) { notification in
            guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return }
            guard let info = notification.object as? TextSelectionInfo else { return }
            let text = info.selectedText
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            // Keep the native text verbatim while the existing setup flow
            // satisfies AI/consent/provider gates. The unavailable branch
            // neither initializes AI nor sends the selection to a provider.
            pendingAskAIText = nil
            pendingTranslateSelection = text
            aiInitialTab = .translate // bug #95
            guard resolvedAICoordinator.isAIAvailable else {
                showReadinessForSelection(requestToken: notification.userInfo?["selectionRequestToken"] as? UUID)
                return
            }
            ensureAIReady()
            // Bug #314 (re-fix): if the panel is ALREADY open, `onChange(of:
            // showAIPanel)` will NOT fire (no state change), so apply the selection
            // NOW — otherwise a selection-translate-while-open dropped to the cold
            // context path (front-matter). For a closed panel, opening it triggers
            // onChange, which calls the same `applyPendingTranslateSelection()`.
            if showAIReadiness || pendingOpenAIPanelAfterReadiness {
                // A newer available selection can supersede a setup request;
                // retain the same sibling-sheet dismissal boundary.
                pendingOpenAIPanelAfterReadiness = true
                showAIReadiness = false
            } else if showAIPanel {
                applyPendingTranslateSelection()
            } else {
                showAIPanel = true
            }
        }
        // Feature #78: "Ask AI" / "Read" on a selection. Extracted to a
        // ViewModifier so the body stays under SwiftUI's type-inference budget
        // (mirrors `ReaderOpenAITranslateObserver`). Ask-AI shares one seed drain
        // between the already-open request and onChange(of: showAIPanel).
        // Both fetch the current chat VM AFTER ensureAIReady.
        .modifier(ReaderAskAIReadObserver(
            isAIAvailable: resolvedAICoordinator.isAIAvailable,
            readerToken: readerToken,
            setPendingAskAIText: {
                pendingTranslateSelection = nil
                pendingAskAIText = $0
            },
            setInitialTab: { aiInitialTab = $0 },
            setShowAIPanel: {
                ReaderAskAIPanelPresentation.setPresented(
                    $0, panel: $showAIPanel, readiness: $showAIReadiness,
                    pendingReadinessHandoff: $pendingOpenAIPanelAfterReadiness,
                    pendingSelection: $pendingAskAIText,
                    prepare: { ensureAIReady() },
                    chatViewModel: {
                        let ai = resolvedAICoordinator
                        guard !Task.isCancelled, readerPresentationIsMounted, showAIPanel,
                              ai.isAIAvailable, ai.documentSessionID.readerToken == readerToken,
                              ai.documentSessionID.fingerprintKey == book.fingerprintKey,
                              let model = ai.chatViewModel, model.documentSessionID == ai.documentSessionID
                        else { return nil }
                        return model
                    }
                )
            },
            showReadinessForSelection: showReadinessForSelection,
            speakSelection: { speakNarrationSelection($0) },
            listenFromPDFPosition: { listenFromPDFPosition($0) }
        ))
        .sheet(isPresented: $showDictionary) {
            DictionarySheet(word: dictionaryWord)
        }
        // Feature #56 WI-13: PDF below-page bilingual panel's
        // offline-state "Open AI tab" button posts
        // `.readerOpenAITranslate` to open the AI sheet on the
        // `.translate` tab without a selection. Routed through a
        // dedicated `ViewModifier` so the body stays under SwiftUI's
        // type-inference budget after WI-14's additions.
        .modifier(ReaderOpenAITranslateObserver(
            isAIAvailable: resolvedAICoordinator.isAIAvailable,
            readerToken: resolvedAICoordinator.readerToken,
            translationViewModel: resolvedAICoordinator.translationViewModel,
            ensureAIReady: { ensureAIReady() },
            setInitialTab: { aiInitialTab = $0 },
            setShowAIPanel: { showAIPanel = $0 }
        ))
        // AI setup + text loading deferred until AI/TTS is invoked (bug #64)
        .onChange(of: showAIPanel) { _, isShowing in
            if isShowing {
                if readrHighlightsRoute != nil { annotationsRoute = nil }
                ensureAIReady()
                // Feature #78: drain a parked Ask-AI seed now that the panel is
                // opening and `ensureAIReady()` has created the chat VM (fetched
                // AFTER ensureAIReady — avoids the cold-first-tap nil-VM drop).
                // Unifies the seed path for both the AI-available open and the
                // post-readiness handoff open.
                ReaderAskAIPanelPresentation.applyPendingSelection(
                    $pendingAskAIText, to: resolvedAICoordinator.chatViewModel
                )
                // Bug #314: apply (or clear) the explicit translate-selection on
                // EVERY open — a cold open (toolbar / readiness / Ask-AI) parks no
                // selection, so `hasExplicitSelection` is cleared and the Translate
                // tab falls back to the context window; a selection-translate parked
                // one, so it's translated verbatim. Whitespace-only → cleared.
                // (Shared with the already-open path in the `.readerTranslateRequested`
                // handler — see `applyPendingTranslateSelection()`.)
                applyPendingTranslateSelection()
            } else {
                // Closing before AIChatView consumes the selection must not replay it.
                resolvedAICoordinator.chatViewModel?.clearSeed()
                readerChatDraft = ""
            }
        }
        .modifier(ReadrBilingualHostObservers(
            onBilingualChange: handleBilingualChromeChange,
            onProviderAvailable: handleBookTranslationProviderAvailable
        ))
        // Bug #262 / GH #1136: the live AZW3/MOBI Contents source. Folded
        // into a dedicated `ViewModifier` (not an inline `.onReceive`)
        // because the body expression is already at SwiftUI's type-inference
        // ceiling — an inline observer trips "unable to type-check in
        // reasonable time" (the same constraint the `ReaderReTranslateObserver`
        // modifier below already works around).
        .modifier(FoliateTOCAvailableObserver(
            bookFingerprintKey: book.fingerprintKey,
            onEntries: { entries in
                tocEntries = entries
                tocDidLoad = true
                // Feature #86 WI-1: sync the TOC to the AI coordinator + refresh,
                // so a TOC that lands AFTER text upgrades the chat to chapter scope.
                resolvedAICoordinator.tocEntries = entries
                resolvedAICoordinator.refreshChatContext()
            }
        ))
        .modifier(AIPendingBookNavigationObserver(
            fingerprintKey: book.fingerprintKey,
            readerToken: readerToken
        ))
        .onReceive(NotificationCenter.default.publisher(for: .readerPositionDidChange)) { notification in
            guard ReadrReaderEventTarget.acceptsPosition(notification,
                session: resolvedAICoordinator.documentSessionID) else { return }
            guard let locator = notification.object as? Locator else { return }
            currentLocator = locator
            resolvedAICoordinator.currentLocator = locator
            // Feature #86 WI-1: re-resolve the chapter on every relocate via the
            // funnel — never a section snapshot that a scroll would freeze in.
            resolvedAICoordinator.refreshChatContext()
            #if DEBUG
            // Bug #257: surface the live reading position into the DebugBridge
            // probe so `snapshot.position` reflects where the reader actually
            // is — including after an `open?position=N` seek. The string shape
            // mirrors the `open?position=` URL grammar per format so a
            // round-trip (seek then snapshot) is symmetric for TXT / MD.
            debugProbe?.livePositionString = Self.debugPositionString(for: locator)
            #endif
        }
        // Feature #56 WI-15: per-chapter re-translation picker. The
        // observer fires on `.readerMoreReTranslateChapter`, resolves the
        // current unit, builds the VM lazily, and raises the sheet.
        // Factored into `ReaderReTranslateObserver` so the body stays under
        // SwiftUI's type-inference budget (WI-13 / WI-14 precedent).
        .modifier(ReaderReTranslateObserver(
            readerToken: resolvedAICoordinator.readerToken,
            isPresented: reTranslatePickerBinding,
            sheetContent: { reTranslateSheetContent },
            onTrigger: { handleReTranslateChapterRequested() }
        ))
        #if DEBUG
        // Bug #144: pull bridge-driven theme changes into the live store.
        // `RealDebugBridgeContext.theme(_:_:)` writes UserDefaults via a
        // short-lived `ReaderSettingsStore`; this observer mirrors the
        // change into the @State-owned store so an open reader re-themes
        // without an app relaunch.
        //
        // Bug #145: respect per-book override semantics. The bridge
        // command writes the GLOBAL default. When the active book has
        // a per-book override that explicitly sets a field
        // (`themeName != nil` / `fontSize != nil`), per-book wins for
        // that field — skip applying the bridge's value to keep
        // session state consistent with what reopen would re-apply.
        // Fields the per-book override leaves nil still inherit from
        // global, so the bridge change does take effect there.
        .onReceive(NotificationCenter.default.publisher(for: .debugBridgeThemeChanged)) { notification in
            guard let userInfo = notification.userInfo else { return }
            let perBook = PerBookSettingsStore.settings(
                for: book.fingerprintKey,
                baseURL: Self.perBookSettingsBaseURL
            )
            // Theme: skip when per-book themeName is explicitly set.
            // Feature #60 WI-11: decode the bridge's `mode` string via
            // `ReaderThemeV2(recognized:)` — it accepts both the new
            // rawValues the bridge now posts (`paper` / `dark`) and a
            // legacy `light` from any older notification, and yields
            // nil for an unrecognized string (no clobber).
            if perBook?.themeName == nil,
               let modeRaw = userInfo["mode"] as? String,
               let theme = ReaderThemeV2(recognized: modeRaw),
               settingsStore.theme != theme {
                settingsStore.theme = theme
            }
            // Font size: skip when per-book fontSize is explicitly set.
            if perBook?.fontSize == nil,
               let fontSize = userInfo["fontSize"] as? Int {
                var typography = settingsStore.typography
                let newSize = Double(fontSize)
                if typography.fontSize != newSize {
                    typography.fontSize = newSize
                    settingsStore.typography = typography
                }
            }
        }
        // Feature #45 WI-4c-b: drive TTS from outside the play-button tap.
        // XCUITest's gesture path cannot reliably activate AVSpeechSynthesizer's
        // audio session under iOS 26.5, so verification tests fire
        // `vreader-debug://tts?action=start` after opening a book.
        // Reuses startTTS() so the audio-session activation path is identical
        // to a real user tap — that's the property we need spike-0 to verify.
        .onReceive(NotificationCenter.default.publisher(for: .debugBridgeTTSCommand)) { notification in
            guard let action = notification.userInfo?["action"] as? String else { return }
            switch action {
            case "start":
                if ttsService.state == .idle {
                    startTTS()
                }
            case "stop":
                if ttsService.state != .idle {
                    ttsService.stop()
                }
            default:
                break
            }
        }
        // Bug #238 — drive the in-reader search sheet from outside the
        // chrome. Factored into a dedicated `ViewModifier` (same precedent
        // as `ReaderOpenAITranslateObserver`) so adding the new observer
        // doesn't push `body` over SwiftUI's type-inference budget.
        .modifier(ReaderDebugBridgeSearchObserver(
            onCommand: { query, index in
                handleDebugBridgeSearchCommand(query: query, index: index)
            }
        ))
        // Bug #253 — present a reader sheet from outside the chrome so the
        // sheet's rendered content becomes CU-free verifiable via `snapshot`
        // + `eval`. Factored into a dedicated `ViewModifier` (same precedent
        // as the search observer above) so adding it doesn't push `body` over
        // SwiftUI's type-inference budget. The handler sets the SAME `@State`
        // / `annotationsRoute` the chrome buttons set — no parallel logic.
        .modifier(ReaderDebugBridgePresentObserver(
            onCommand: { sheet, tab, detent in
                handleDebugBridgePresentSheet(sheet: sheet, tab: tab, detent: detent)
            }
        ))
        // Bug #1218 — surface the active TXT reader's rendered (post-Simp→Trad)
        // text into the DebugBridge probe so the `txt-content` command can read
        // it CU-free. iOS 26 SwiftUI flattens the chunked TXT reader's inner
        // cells into the container, whose accessibility VALUE is the
        // load-bearing `restoredOffset:…` state probe, so XCUITest cannot read
        // the rendered content directly. `TXTReaderContainerView` posts the
        // converted display text on `.debugBridgeRenderedTextChanged`; this
        // observer writes it onto the SAME `debugProbe` instance registered in
        // `.onAppear` (mirrors the bug #257 `livePositionString` wiring), gated
        // on a matching `fingerprintKey` (guards a stale post from an outgoing
        // reader). Factored into a dedicated `ViewModifier` (same precedent as
        // the search / present observers above) so it doesn't push `body` over
        // SwiftUI's type-inference budget. Only meaningful for TXT; harmless
        // for other formats (they never post it).
        .modifier(ReaderDebugBridgeRenderedTextObserver(
            onText: { fingerprintKey, text in
                guard fingerprintKey == book.fingerprintKey else { return }
                debugProbe?.renderedText = text
            }
        ))
        // Feature #74 — surface the active TXT/MD reader's persisted locate-bloom
        // counters into the DebugBridge probe so a post-settle `snapshot` proves
        // the bloom fired (the ~1.5s sub-second visual can't be screenshot /
        // video-captured on the Screen-Sharing virtual display).
        // `HighlightableTextView` posts `(count, peakIntensity)` on each play +
        // tick; this caches the latest tuple onto the active probe's
        // `landingBloomProbe` closure (which the snapshot reads). Same dedicated-
        // ViewModifier precedent as the rendered-text observer above so it
        // doesn't push `body` over SwiftUI's type-inference budget.
        .modifier(ReaderDebugBridgeLandingBloomObserver(
            onBloom: { count, peakIntensity in
                debugProbe?.landingBloomProbe = { (count: count, peakIntensity: peakIntensity) }
            }
        ))
        // Feature #75 — CU-free EPUB layout switch (paged/scroll). Lives HERE at
        // the dispatcher (not inside the EPUB host) so it sets the shared
        // `settingsStore.epubLayout` that BOTH engines read reactively — the
        // legacy `EPUBReaderContainerView` (.onChange) AND the Readium
        // `ReadiumEPUBHost` (.onChange → re-renders the navigator with the new
        // `EPUBPreferences(scroll:)`). The earlier host-scoped observer only
        // reached the legacy engine; moving it up unblocks verifying paged
        // vertical-rl / RTL page nav on the now-default Readium engine.
        .modifier(ReaderDebugBridgeSetLayoutObserver { layout in
            // Codex audit: this observer now mounts for EVERY format, so guard on
            // EPUB — `epubLayout` is EPUB-specific and TXT/MD/Foliate/PDF also
            // read it, so a `set-layout` fired while a non-EPUB reader is open
            // must NOT mutate it (preserves the prior EPUB-only behavior). Both
            // EPUB engines (legacy + Readium) are `.epub`, so the goal — reaching
            // the Readium host — is unaffected.
            guard DocumentFingerprint(canonicalKey: book.fingerprintKey)?.format == .epub else { return }
            settingsStore.epubLayout = layout
        })
        // Bug #237 — DebugBridge highlight-driver observer lives in the
        // TXT and MD format hosts, NOT here. Format hosts have the source
        // text + chapter index they need to build canonical Locators via
        // `LocatorFactory`, and they own a `HighlightCoordinator`. Wiring
        // the observer here would mean any EPUB/PDF/AZW3 reader receiving
        // a stray `vreader-debug://highlight` URL would persist a
        // TXT-shaped highlight against its own book — invisible because
        // EPUB/PDF require an anchor, and a dedupe mismatch (canonicalHash
        // includes textQuote/context). See TXTReaderContainerView and
        // MDReaderContainerView for the per-format observer wiring.
        #endif
        // PERF: Single deferred .task for all non-critical setup.
        // Per-book settings + TOC prep deferred to avoid contending with the
        // format host's file-open .task.
        .task {
            // Per-book settings (bug #84) — fast file read, do first
            let perBook = PerBookSettingsStore.settings(
                for: book.fingerprintKey,
                baseURL: Self.perBookSettingsBaseURL
            )
            settingsStore.applyPerBookOverrides(perBook)
            // Feature #62: build the TOC eagerly on reader load — for
            // TXT it feeds the chapter progress bar (bug #31), and for
            // every format it gets `tocEntries` populated before the
            // user can reach the Contents chrome button. The eager
            // build alone is best-effort (the build is async); the
            // hard guarantee that `TOCSheet`'s "No table of contents"
            // empty state means "this book ships no TOC" rather than
            // "still loading" is the `tocDidLoad` flag passed into the
            // sheet — it withholds the empty state until the build
            // resolves. `ensureTOCReady()` is idempotent.
            ensureTOCReady()
            // Bug #79 (REOPENED): eagerly prepare the search pipeline on reader
            // open so the FIRST search of a session shows the real search field
            // immediately instead of the "Preparing search…" placeholder. The
            // eager call was removed in fd12ab0e because the cold SQLite open
            // ran on the MainActor (bug #89 stall); `prepareEagerly` now builds
            // the store OFF the MainActor, so reader open is not blocked.
            if let fp = DocumentFingerprint(canonicalKey: book.fingerprintKey) {
                await searchCoordinator.prepareEagerly(fingerprint: fp)
            }
        }
        // Contents and Search are presented from their actual native toolbar
        // anchors. Their original routes, coordinators and callbacks remain.
        // Feature #60 WI-6c: the More-menu "Share book" row presents
        // the system share sheet for the book file. Reuses the
        // library's `ShareSheet` (book-file `UIActivityViewController`).
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(book: book)
        }
        // Feature #61 WI-3: the More-menu "Book details" row presents
        // the reader Book Details sheet. Content composed in
        // `bookDetailsSheet` (ReaderContainerView+Sheets.swift) so the
        // body stays inside the type-checker's complexity budget.
        .sheet(isPresented: $showBookDetails, onDismiss: {
            // Feature #61 WI-4 / #62: the "Export annotations…" row
            // routes to `HighlightsSheet` (Highlights filter) — opened
            // here, after Book Details has fully dismissed, because the
            // two are sibling sheets sharing this view's presenter.
            if exportAnnotationsAfterBookDetailsDismiss {
                exportAnnotationsAfterBookDetailsDismiss = false
                annotationsRoute = .highlights(initialFilter: .highlights)
            }
        }) {
            // Design `vreader-book-details.jsx` sizes the stacked sheet
            // at 660pt — a tall partial sheet, not full-height; `.large`
            // is offered so the user can expand it.
            bookDetailsSheet
                .presentationDetents([.height(660), .large])
                .presentationDragIndicator(.visible)
        }
        // Feature #101 WI-2b: mirror the live session display + fetch the
        // Reading time stats when Book details presents. Bundled into one
        // modifier (ReaderContainerView+Sheets) — this body is near the
        // type-checker's expression-complexity ceiling.
        .modifier(bookDetailsReadingTimeMirror)
        // Feature #99 WI-4: the re-translate confirmation banner (one
        // self-contained chain link — observer + overlay + auto-dismiss).
        .modifier(BilingualRetranslateBannerHost(
            theme: settingsStore.theme,
            bookFingerprintKey: book.fingerprintKey))
        // Search setup deferred until search sheet opens (bug #64)
        .onChange(of: showSearch) { _, isShowing in
            if isShowing { ensureSearchReady() }
        }
        // Feature #62: the bug-#64 `.onChange(of: showAnnotationsPanel)`
        // deferred-TOC call is dropped — `ensureTOCReady()` is now an
        // eager preload in the reader-load `.task` above, so the TOC is
        // ready before the Contents chrome button is reachable.
        // Cancel source preparation and narration when the reader closes.
        // The source coordinator also checks generation and playback intent.
        // Bug #238 (DEBUG-only): same posture for the bridge-search
        // task — kill it so a late result tap can never post
        // `.readerNavigateToLocator` after the reader closes.
        .onAppear { readerPresentationIsMounted = true }
        .onDisappear {
            readerPresentationIsMounted = false
            readinessSelectionRequestToken = nil
            pendingOpenAIPanelAfterReadiness = false
            pendingAskAIText = nil
            pendingTranslateSelection = nil
            aiInitialTab = .summarize
            narrationStart.cancel()
            ttsService.stop()
            cancelReadrMorePresentation()
            openSearchAfterAnnotationsDismiss = false
            #if DEBUG
            debugBridgeSearchTask?.cancel()
            debugBridgeSearchTask = nil
            #endif
        }
        #if DEBUG
        .onAppear {
            registerDebugProbe()
        }
        .onDisappear {
            unregisterDebugProbe()
        }
        #endif
        .environment(\.readrAnnotationTheme, settingsStore.theme)
    }

    #if DEBUG
    @MainActor
    private func registerDebugProbe() {
        let probe = DebugReaderProbeAdapter(
            fingerprintKey: book.fingerprintKey,
            format: book.format
        )
        let key = book.fingerprintKey
        let token = readerToken

        switch resolvedFingerprintFormat {
        case .epub:
            configureEPUBDebugProbe(probe, key: key, token: token)
        case .azw3:
            configureFoliateDebugProbe(
                probe,
                key: key,
                token: token,
                format: book.format
            )
        default:
            break
        }

        let service = ttsService
        probe.ttsProbe = { @MainActor in
            let state = service.state
            let offset: Int?
            if state == .idle {
                offset = nil
            } else {
                offset = service.currentOffsetUTF16
            }
            return (state: state.publicName, offsetUTF16: offset)
        }
        debugProbe = probe
        DebugReaderRegistry.shared.setExpectedReaderToken(token)
        DebugReaderRegistry.shared.register(probe)
    }

    @MainActor
    private func configureEPUBDebugProbe(
        _ probe: DebugReaderProbeAdapter,
        key: String,
        token: UUID
    ) {
        let store = settingsStore
        probe.jsEvaluator = { @MainActor script in
            if Self.epubEvalUsesReadiumEngine(store: store) {
                guard let navigator = DebugReaderRegistry.shared.readiumNavigator(
                    for: key,
                    token: token
                ) else {
                    throw DebugReaderProbeError.evalUnsupported(format: "epub")
                }
                return try await navigator.evaluateJavaScriptValue(script)
            }
            guard let webView = DebugReaderRegistry.shared.epubWebView(
                for: key,
                token: token
            ) else {
                throw DebugReaderProbeError.evalUnsupported(format: "epub")
            }
            let raw = try await webView.evaluateJavaScript(script)
            let normalized: Any = raw ?? NSNull()
            return try JSONSerialization.data(
                withJSONObject: normalized,
                options: [.fragmentsAllowed]
            )
        }
        probe.settleStrategy = { @MainActor timeout in
            try await DebugReaderRegistry.shared.awaitReaderSettled(
                for: key,
                token: token,
                timeout: timeout
            )
        }
    }

    @MainActor
    private func configureFoliateDebugProbe(
        _ probe: DebugReaderProbeAdapter,
        key: String,
        token: UUID,
        format: String
    ) {
        probe.jsEvaluator = { @MainActor script in
            guard let webView = DebugReaderRegistry.shared.foliateWebView(
                for: key,
                token: token
            ) else {
                throw DebugReaderProbeError.evalUnsupported(format: format)
            }
            let raw = try await webView.evaluateJavaScript(script)
            let normalized: Any = raw ?? NSNull()
            return try JSONSerialization.data(
                withJSONObject: normalized,
                options: [.fragmentsAllowed]
            )
        }
        probe.settleStrategy = { @MainActor timeout in
            try await DebugReaderRegistry.shared.awaitReaderSettled(
                for: key,
                token: token,
                timeout: timeout
            )
        }
    }

    @MainActor
    private func unregisterDebugProbe() {
        guard let probe = debugProbe else { return }
        DebugReaderRegistry.shared.unregister(probe)
        debugProbe = nil
    }
    #endif

    // MARK: - Resolved Helpers

    /// The resolved book format enum value.
    var resolvedBookFormat: BookFormat {
        BookFormat(rawValue: book.format.lowercased()) ?? .txt
    }

    /// Feature #42 WI-5 (Codex Med-3): the canonical book format parsed from
    /// `book.fingerprintKey` (the structural primary key), falling back to the
    /// `book.format` String column only when the key is unparseable. The DEBUG
    /// eval-gate routes on THIS, not `resolvedBookFormat` — bug #246 / GH #1072
    /// hardened `engineReaderView` to dispatch on `fingerprint.format`, and the
    /// eval wiring must agree, or a stale `book.format` column (a SwiftData
    /// migration / restore edit that updated one column but not the other)
    /// could wire the wrong engine's eval bridge while the reader renders the
    /// engine the fingerprint dictates.
    var resolvedFingerprintFormat: BookFormat {
        DocumentFingerprint(canonicalKey: book.fingerprintKey)?.format ?? resolvedBookFormat
    }

    /// Feature #86 WI-4: the annotation stores for the AI sources cache — the
    /// `PersistenceActor` (which conforms to all three persisting protocols), or
    /// nil when no store is injected.
    private var aiAnnotationStores: (any AnnotationPersisting & HighlightPersisting & BookmarkPersisting)? {
        persistenceActor
    }

    /// Lazily creates the AI coordinator on first access.
    var resolvedAICoordinator: ReaderAICoordinator {
        if let existing = aiCoordinatorStorage.value { return existing }
        let coordinator = ReaderAICoordinator(
            fallbackTitle: book.title,
            bookFormat: resolvedBookFormat,
            fingerprintKey: book.fingerprintKey,
            readerToken: readerToken,
            annotationStores: aiAnnotationStores,   // Feature #86 WI-4 (nil when no persistence)
            chatSessionStore: persistenceActor       // Feature #88 (nil when no persistence)
        )
        // Reference-only memoization: do not enqueue a SwiftUI state write
        // from each access during layout. All observers share one coordinator.
        aiCoordinatorStorage.value = coordinator
        return coordinator
    }

    // MARK: - Chrome Toggle (bug #62 v3)

    /// Toggles chrome overlay visibility. Content is pixel-stable because we use
    /// a custom overlay (ReaderTopChrome) instead of the system nav bar.
    ///
    /// Feature #60 WI-6c: hiding the chrome also clears `showMorePopover`.
    /// The popover only renders while the chrome does, so without this
    /// a chrome-hide that bypasses the content-tap path (e.g. the
    /// "Hide toolbar" accessibility action) would leave `showMorePopover`
    /// set and resurrect the popover when the chrome reappears.
    /// A direct toolbar action retains Readr's native anchored popover.
    /// A request from another native presentation, or when the toolbar
    /// is hidden, has no stable source item of its own. Use the reader
    /// sheet instead of reusing a grouped toolbar presentation controller.
    func presentReadrSearch(fromDismissedContents: Bool = false) {
        guard !showSearch else { return }
        readrSearchUsesReaderSheet = fromDismissedContents || !isChromeVisible
        showSearch = true
    }

    private func toggleChrome() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isChromeVisible.toggle()
            if !isChromeVisible {
                showMorePopover = false
            }
        }
    }

    // MARK: - File URL Resolution

    /// Resolves the sandbox file URL using the same convention as BookImporter.
    var resolvedFileURL: URL {
        let booksDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ImportedBooks", isDirectory: true)
        let safeName = book.fingerprintKey.replacingOccurrences(of: ":", with: "_")
        let bookFormat = BookFormat(rawValue: book.format.lowercased())
        let ext = bookFormat?.fileExtensions.first ?? book.format.lowercased()
        return booksDir
            .appendingPathComponent(safeName)
            .appendingPathExtension(ext)
    }

    // MARK: - Per-Book Settings Base URL (A05)

    /// Directory where per-book settings JSON files are stored.
    static let perBookSettingsBaseURL: URL = {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PerBookSettings", isDirectory: true)
    }()

    // MARK: - Device ID

    /// Stable device identifier for reading position and session tracking.
    static let deviceId: String = {
        #if canImport(UIKit)
        return UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        #else
        return UUID().uuidString
        #endif
    }()

    // MARK: - Engine Dispatch

    /// Dispatches to the format-specific reader host, selecting the host by
    /// `ReaderEngine.resolve(format:)` (feature #54).
    ///
    /// Bug #246 / GH #1072: the dispatch reads `fingerprint.format` — the
    /// canonical `BookFormat` already parsed from `book.fingerprintKey` by
    /// the `body`'s `DocumentFingerprint(canonicalKey:)` guard — instead of
    /// re-deriving the format from `book.format` (the parallel String
    /// `@Model` column). `book.format` is set once at `Book.init` from
    /// `fingerprint.format.rawValue` and never re-synced, so a SwiftData
    /// migration / restore-path edit / direct-write that changes one
    /// without the other can leave the column stale while the canonical
    /// fingerprint key stays correct. Routing off the canonical key
    /// (the structural primary key) makes the dispatch drift-proof
    /// without depending on every future writer to keep the two in sync.
    /// Note: the `unsupportedFormatView` helper is retained for future
    /// surfaces and pinned by `ReaderContainerViewEngineDispatchTests`;
    /// `fingerprint.format` is already a typed `BookFormat` so this
    /// dispatch reaches every case unconditionally.
    /// Feature #85 WI-1: whether EPUB eval should target the Readium navigator
    /// (paged) vs the legacy keyed WebView (scroll → the #71 stitch), by the
    /// SAME flag+layout decision the dispatcher uses. Extracted so the
    /// type-heavy DebugBridge-probe setup function stays inside the compiler's
    /// type-check budget.
    static func epubEvalUsesReadiumEngine(store: ReaderSettingsStore) -> Bool {
        ReaderEngine.routeEPUB(
            readiumFlagEnabled: FeatureFlags.shared.isEnabled(.readiumEPUBEngine),
            layout: store.epubLayout) == .epubReadium
    }

    @ViewBuilder
    func engineReaderView(fingerprint: DocumentFingerprint) -> some View {
        switch ReaderEngine.resolve(format: fingerprint.format) {
        case .epubWKWebView:
            // Feature #42: route EPUB to the Readium engine when the
            // `readiumEPUBEngine` flag is ON (default ON since the WI-14 G2 flip
            // 2026-06-01 → Readium is the default; a persisted override OFF
            // reverts to `EPUBReaderHost`). The flag read lives here in the
            // dispatcher, not in the pure `ReaderEngine.resolve`. `if`/`else`
            // (not an inner `switch`) so the EPUB dispatch keeps a single
            // `case` label — the source-level dispatch guard slices on case
            // boundaries.
            if ReaderEngine.routeEPUB(
                readiumFlagEnabled: FeatureFlags.shared.isEnabled(.readiumEPUBEngine),
                layout: settingsStore.epubLayout
            ) == .epubReadium {
                ReadiumEPUBHost(
                    fileURL: resolvedFileURL,
                    fingerprint: fingerprint,
                    modelContainer: modelContext.container,
                    settingsStore: settingsStore,
                    readerToken: readerToken,
                    ttsService: ttsService,
                    isChromeVisible: isChromeVisible
                )
            } else {
                EPUBReaderHost(
                    fileURL: resolvedFileURL,
                    fingerprint: fingerprint,
                    modelContainer: modelContext.container,
                    settingsStore: settingsStore,
                    ttsService: ttsService,
                    readerToken: readerToken,
                    isNavigationChromeVisible: isChromeVisible
                )
            }
        case .epubReadium:
            // `resolve(format:)` never returns this (the Readium choice is made
            // by `routeEPUB` above); handled for switch totality.
            ReadiumEPUBHost(
                fileURL: resolvedFileURL,
                fingerprint: fingerprint,
                modelContainer: modelContext.container,
                settingsStore: settingsStore,
                readerToken: readerToken,
                ttsService: ttsService,
                isChromeVisible: isChromeVisible
            )
        case .pdfKit:
            PDFReaderHost(
                fileURL: resolvedFileURL,
                fingerprint: fingerprint,
                modelContainer: modelContext.container,
                ttsService: ttsService,
                readerToken: readerToken,
                onPDFConnectionChange: { connection in
                    pdfConnection = connection
                    refreshPDFPanelSources()
                },
                settingsStore: settingsStore,
                isChromeVisible: isChromeVisible
            )
        case .textNative:
            TXTReaderHost(
                fileURL: resolvedFileURL,
                fingerprint: fingerprint,
                modelContainer: modelContext.container,
                settingsStore: settingsStore,
                ttsService: ttsService,
                tocEntries: tocEntries,
                readerToken: readerToken,
                onNativePagingCapabilityChange: { nativeTextPagingAvailable = $0 }
            )
        case .markdownNative:
            MDReaderHost(
                fileURL: resolvedFileURL,
                fingerprint: fingerprint,
                modelContainer: modelContext.container,
                settingsStore: settingsStore,
                ttsService: ttsService,
                readerToken: readerToken
            )
        case .foliateWeb:
            // Feature #56 WI-11: wraps the live AZW3/MOBI spike
            // in the bilingual container. Bug #260: `ttsService` is
            // threaded so the bottom chrome hides while TTS plays
            // (it would otherwise stack over the TTS control bar).
            FoliateBilingualContainerView(
                bookURL: resolvedFileURL,
                fingerprintKey: book.fingerprintKey,
                readerToken: readerToken,
                settingsStore: settingsStore,
                coordinatorBox: foliateCoordinatorBox,
                ttsService: ttsService
            )
        }
    }

    // MARK: - Error / Unsupported Views

    /// Shown when the book's `fingerprintKey` cannot be parsed into a
    /// `DocumentFingerprint`.
    var fingerprintErrorView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Unable to open this book.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("fingerprintErrorView")
    }

    /// Shown when the book's format string maps to no known `BookFormat`.
    func unsupportedFormatView(format: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.questionmark")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("\(format) reader coming soon")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("unsupportedFormatView")
    }
}

private extension ReaderContainerView {
    func showReadinessForSelection(requestToken: UUID?) {
        readinessSelectionRequestToken = requestToken
        pendingOpenAIPanelAfterReadiness = false
        showAIPanel = false
        showAIReadiness = true
    }

    func finishAIReadiness() {
        let selectionRequestToken = readinessSelectionRequestToken
        readinessSelectionRequestToken = nil
        if pendingOpenAIPanelAfterReadiness,
           readerPresentationIsMounted, resolvedAICoordinator.isAIAvailable {
            pendingOpenAIPanelAfterReadiness = false
            showAIPanel = true
            return
        }
        pendingOpenAIPanelAfterReadiness = false
        pendingAskAIText = nil
        pendingTranslateSelection = nil
        aiInitialTab = .summarize
        if readerPresentationIsMounted, let selectionRequestToken {
            SelectionPopoverRequest.readinessWasCancelled(requestToken: selectionRequestToken)
        }
    }
}

/// Feature #56 WI-13: dedicated `ViewModifier` for the
/// `.readerOpenAITranslate` notification. The PDF below-page bilingual
/// panel's offline-state "Open AI tab" button posts this; the
/// container resets stale Translate-tab state and opens the AI sheet
/// on the `.translate` tab without a selection. Factored out of
/// `ReaderContainerView.body` so the body stays under SwiftUI's
/// type-inference budget after WI-14's translate-book additions.
private struct ReaderOpenAITranslateObserver: ViewModifier {
    let isAIAvailable: Bool
    let readerToken: UUID
    let translationViewModel: AITranslationViewModel?
    let ensureAIReady: () -> Void
    let setInitialTab: (AIReaderTab) -> Void
    let setShowAIPanel: (Bool) -> Void

    func body(content: Content) -> some View {
        content.onReceive(
            NotificationCenter.default.publisher(for: .readerOpenAITranslate)
        ) { notification in
            // Gated on AI availability (matches the
            // `.readerTranslateRequested` defense-in-depth precedent).
            guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken),
                  isAIAvailable else { return }
            ensureAIReady()
            // Gate-4 round-1 M1: clear stale Translate-tab state
            // before opening cold — `.readerTranslateRequested`
            // overwrites `originalText` with a fresh selection, but
            // the no-selection path here would leave the prior
            // selection's text + result visible. Reset the
            // translation VM to its idle state.
            translationViewModel?.reset()
            setInitialTab(.translate)
            setShowAIPanel(true)
        }
    }
}

/// Feature #78: dedicated `ViewModifier` for the selection-popover "Ask AI"
/// (`.readerAskAIRequested`) and "Read" (`.readerReadAloudRequested`) actions.
/// Factored out of `ReaderContainerView.body` so the body stays under SwiftUI's
/// type-inference budget. Ask-AI parks the selected text + targets the Chat tab,
/// then opens the panel (AI available) or routes to readiness (Feature #82 — the
/// seed survives the handoff; the host's `onChange(of: showAIPanel)` drain seeds
/// the chat AFTER `ensureAIReady`, so the chat VM is never captured stale).
/// "Read" speaks the selection via TTS (preempts the book session, no resume).
private struct ReaderAskAIReadObserver: ViewModifier {
    let isAIAvailable: Bool
    let readerToken: UUID
    let setPendingAskAIText: (String?) -> Void
    let setInitialTab: (AIReaderTab) -> Void
    let setShowAIPanel: (Bool) -> Void
    let showReadinessForSelection: (UUID?) -> Void
    let speakSelection: (TextSelectionInfo) -> Void
    let listenFromPDFPosition: (Notification) -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .readerAskAIRequested)) { notification in
                guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return }
                guard let info = notification.object as? TextSelectionInfo else { return }
                let text = info.selectedText
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                setPendingAskAIText(text)
                setInitialTab(.chat)
                if isAIAvailable {
                    setShowAIPanel(true)
                } else {
                    showReadinessForSelection(notification.userInfo?["selectionRequestToken"] as? UUID)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerReadAloudRequested)) { notification in
                guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return }
                guard let info = notification.object as? TextSelectionInfo else { return }
                let text = info.selectedText
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                speakSelection(info)
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerPDFListenFromHereResolved)) { notification in
                guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return }
                listenFromPDFPosition(notification)
            }
    }
}


/// The existing Ask-AI presentation boundary, shared with its focused tests.
/// First opens keep the host's onChange drain; an already-open inspector must
/// apply the new selection without relying on a true-to-true state change.
@MainActor
enum ReaderAskAIPanelPresentation {
    static func setPresented(
        _ presented: Bool,
        panel: Binding<Bool>,
        readiness: Binding<Bool>,
        pendingReadinessHandoff: Binding<Bool>,
        pendingSelection: Binding<String?>,
        prepare: () -> Void,
        chatViewModel: () -> AIChatViewModel?
    ) {
        if presented && (readiness.wrappedValue || pendingReadinessHandoff.wrappedValue) {
            pendingReadinessHandoff.wrappedValue = true
            readiness.wrappedValue = false
        } else if presented && panel.wrappedValue {
            prepare()
            applyPendingSelection(pendingSelection, to: chatViewModel())
        } else {
            panel.wrappedValue = presented
        }
    }

    /// Preserve the existing clear-then-optional-seed contract. No asynchronous
    /// retry or replacement of an already typed composer draft is introduced.
    static func applyPendingSelection(_ pending: Binding<String?>, to model: AIChatViewModel?) {
        if let text = pending.wrappedValue {
            pending.wrappedValue = nil
            model?.seedInput(text)
        }
    }
}
