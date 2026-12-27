// Purpose: Sheets, deferred setup, and chrome overlay for ReaderContainerView.
// Also hosts the Feature #60 WI-6c More-menu popover composition
// (`readerMorePopoverOverlay`) and its row-action router
// (`handleMoreMenuAction`).
//
// @coordinates-with: ReaderContainerView.swift, ReaderTopChrome.swift,
//   ReaderMorePopover.swift, ShareSheet.swift, SearchView.swift,
//   AIReaderPanel.swift, ReaderAICoordinator.swift,
//   ReaderSearchCoordinator.swift, BookContentCache.swift

import SwiftUI

extension ReaderContainerView {

    // MARK: - Deferred Setup (bug #64)

    func ensureAIReady() {
        resolvedAICoordinator.controls = .init(settings: settingsStore, speech: ttsService, preparation: narrationStart)
        resolvedAICoordinator.setupIfNeeded()
    }

    /// Triggers full search setup (indexing) when search sheet opens.
    /// prepareService() may have already created the service; setup() handles that.
    func ensureSearchReady() {
        Task { await setUpSearch() }
    }

    private func setUpSearch() async {
        guard let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) else { return }
        if fingerprint.format == .pdf {
            await searchCoordinator.setupPDF(fingerprint: fingerprint, connection: pdfConnection)
            return
        }
        await searchCoordinator.setup(
            fingerprint: fingerprint,
            fileURL: resolvedFileURL,
            format: book.format.lowercased()
        )
    }

    /// The words come from the search index, which a book does not have until its first search.
    func bookmarkExcerpt(at locator: Locator) async -> String? {
        if let text = await searchCoordinator.excerpt(at: locator) { return text }
        await setUpSearch()
        if let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey), fingerprint.format != .pdf {
            await searchCoordinator.waitUntilIndexed(fingerprint)
        }
        return await searchCoordinator.excerpt(at: locator)
    }

    /// Lazily builds TOC entries. Idempotent — early-returns when
    /// entries are already present. Feature #62: flips `tocDidLoad` once
    /// the build resolves so `TOCSheet` can tell "this book ships no
    /// TOC" apart from "the TOC is still loading".
    func ensureTOCReady() {
        if resolvedFingerprintFormat == .pdf {
            refreshPDFPanelSources()
            return
        }
        guard tocEntries.isEmpty else {
            // TOC already built (e.g. by an earlier call) — the load is
            // logically complete; mark it so `TOCSheet` won't withhold
            // a genuine empty state.
            tocDidLoad = true
            return
        }
        guard let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) else { return }
        Task {
            let built = await ReaderTOCFactory.buildTOCDetailed(
                format: book.format.lowercased(),
                fileURL: resolvedFileURL,
                fingerprint: fingerprint
            )
            // An online book's reader may have sent its contents while this was built.
            guard !built.entries.isEmpty || tocEntries.isEmpty else { tocDidLoad = true; return }
            tocEntries = built.entries
            // Bug #313 r2: the spine order rides along so the TOC sheet can
            // resolve entry-less spine items to the preceding entry.
            tocSpineHrefs = built.spineHrefs
            tocDidLoad = true
            // Feature #86 WI-1: sync the freshly-built TOC to the AI coordinator
            // + refresh, so a late TOC upgrades the chat context to chapter scope.
            resolvedAICoordinator.tocEntries = tocEntries
        }
    }

    // MARK: - Sheets & Placeholders

    /// Mutually exclusive bindings for the two native presentation
    /// owners. A dismissal from the inactive owner cannot close the
    /// active search. SearchView still dismisses through showSearch.
    var readrToolbarSearchBinding: Binding<Bool> {
        Binding(
            get: { showSearch && !readrSearchUsesReaderSheet },
            set: { value in
                if !value && !readrSearchUsesReaderSheet { showSearch = false }
            }
        )
    }

    var readrReaderSearchBinding: Binding<Bool> {
        Binding(
            get: { showSearch && readrSearchUsesReaderSheet },
            set: { value in
                if !value && readrSearchUsesReaderSheet { showSearch = false }
            }
        )
    }

    /// Search sheet — uses SearchView when search pipeline is ready.
    @ViewBuilder
    var searchSheet: some View {
        if let searchViewModel = searchCoordinator.searchViewModel {
            SearchView(
                viewModel: searchViewModel,
                theme: settingsStore.theme,
                onNavigate: { locator in
                    postReaderNavigation(locator)
                    showSearch = false
                },
                onDismiss: {
                    showSearch = false
                },
                bookTitle: book.title,
                onNavigateResult: { result in
                    postReaderSearchNavigation(result)
                    showSearch = false
                },
                onRetrySource: resolvedFingerprintFormat == .pdf ? { ensureSearchReady() } : nil,
                scopeNote: resolvedFingerprintFormat == .txt && OnlineBookIdentity(fileURL: resolvedFileURL) != nil
                    ? sourcesText("Searches only the chapters downloaded so far.") : nil,
                sectionTitle: { ReaderChapterLookup.title(of: $0, in: tocEntries, spineHrefs: tocSpineHrefs) }
            )
            .accessibilityIdentifier("searchSheet")
        } else {
            NavigationStack {
                ProgressView("Preparing search\u{2026}")
                    .navigationTitle("Search")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Done") {
                                showSearch = false
                            }
                        }
                    }
                    .toolbarColorScheme(settingsStore.theme.interfaceColorScheme, for: .navigationBar)
            }
            .readrReaderScheme(settingsStore.theme)
            .accessibilityIdentifier("searchSheet")
        }
    }

    /// Feature #61 WI-3: the reader Book Details sheet content,
    /// presented by `ReaderContainerView`'s
    /// `.sheet(isPresented: $showBookDetails)`. Held here so the host
    /// body's `.sheet` closure stays trivial — the same pattern as
    /// `searchSheet` / `aiSheet`. The sheet dismisses via swipe-down
    /// (its title bar carries a Share button, not a close button —
    /// design `vreader-book-details.jsx`).
    /// The book's bilingual-reading language when the user chose one, else the app's language.
    var bookTranslationLanguage: String {
        BookTranslationLanguage.target(chosen: PerBookSettingsStore.settings(
            for: book.fingerprintKey, baseURL: Self.perBookSettingsBaseURL)?.bilingualTargetLanguage)
    }

    var bookDetailsSheet: some View {
        BookDetailsSheet(
            book: book,
            theme: settingsStore.theme,
            coverPickCoordinator: coverPickCoordinator,
            onExportAnnotations: {
                // Reuse the existing export surface — the annotations
                // panel's Highlights tab carries the export action, the
                // same destination the More-menu's Export row uses.
                // Book Details + the panel share `ReaderContainerView`'s
                // presenter, so the panel is opened from Book Details'
                // `.sheet(onDismiss:)` once this sheet has dismissed —
                // not in the same update (which can drop the panel).
                exportAnnotationsAfterBookDetailsDismiss = true
                showBookDetails = false
            },
            // Feature #56 WI-14 — reader-side Book Details translate
            // entry point. The VM is owned by ReaderContainerView so the
            // confirm-alert / status-sheet handoff survives Book Details
            // dismiss. When the host hasn't yet received the per-format
            // text provider (`.readerBookTranslationTextProviderAvailable`),
            // the BookDetailsSheet's nil-VM guard hides the row entirely
            // rather than presenting a broken affordance.
            translateBookViewModel: translateBookVM,
            translateBookTextProvider: translateBookTextProvider,
            translateBookTargetLanguage: bookTranslationLanguage,
            // Feature #101 WI-2b — the Reading time group's inputs: the
            // persisted stats fetched at present-time + the live session
            // display mirrored off the lifecycle helper's bus post.
            readingTimeStats: bookDetailsReadingStats,
            liveSessionDisplay: currentSessionDisplay
        )
    }

    /// Feature #101 WI-2b: bundles the Reading time data wiring —
    /// (a) mirrors `.readerSessionTimeDidChange` (posted ~1/min by the
    /// lifecycle helper) into `currentSessionDisplay` when the payload is
    /// keyed to THIS book; (b) fetches the per-book stats record +
    /// earliest session date when Book details presents. One modifier so
    /// `ReaderContainerView.body` gains a single chain link (it is near
    /// the type-checker's expression-complexity ceiling).
    var bookDetailsReadingTimeMirror: some ViewModifier {
        BookDetailsReadingTimeMirror(
            bookFingerprintKey: book.fingerprintKey,
            persistence: persistenceActor,
            showBookDetails: showBookDetails,
            currentSessionDisplay: Binding(
                get: { currentSessionDisplay },
                set: { currentSessionDisplay = $0 }),
            readingStats: Binding(
                get: { bookDetailsReadingStats },
                set: { bookDetailsReadingStats = $0 })
        )
    }

    // MARK: - Custom Chrome Overlay (bug #62 v3, Feature #60 WI-6b/WI-6c)

    func leaveReader() {
        cancelReadrMorePresentation()
        openSearchAfterAnnotationsDismiss = false
        dismiss()
    }

    func appearancePanel(nativePagingAvailable: Bool?) -> ReaderSettingsPanel {
        ReaderSettingsPanel(
        store: settingsStore,
        bookFingerprintKey: book.fingerprintKey,
        perBookBaseURL: Self.perBookSettingsBaseURL,
        formatCapabilities: readrFormatCapabilities,
        bookFormat: resolvedFingerprintFormat,
        nativePagingAvailable: nativePagingAvailable,
        narrationService: ttsService,
        pdfReadingViewActive: readrPDFReadingViewActive,
        pdfCapabilities: readrPDFCapabilities
    )
    }

    /// Readr native toolbar groups, adapting every original VReader action.
    /// The original callbacks below are retained; only their view composition
    /// and native popover anchor changed. ReaderBottomChrome keeps progress.
    var readerChromeOverlay: ReaderTopChrome {
        // Read here and not inside `appearancePanel`: a value read only in that closure does not
        // refresh this view, so a panel opened right after a text book offered no single page.
        let nativePagingAvailable = resolvedFingerprintFormat == .txt ? nativeTextPagingAvailable : nil
        return ReaderTopChrome(
            theme: settingsStore.theme,
            title: book.title,
            bookmarked: currentLocator.map { here in
                bookmarkedPlaces.contains { ReaderBookmarks.marks($0, here) }
            } ?? false,
            moreActive: $showMorePopover,
            morePresentationGeneration: $readrMorePresentationGeneration,
            appearanceActive: $showSettings,
            searchActive: readrToolbarSearchBinding,
            contentsRoute: readrContentsSheetRoute,
            // The highlights column narrows the page, and the bar must not move to the bottom then.
            isWide: chromeSizeClassIsRegular && (readerChromeIsWide || readrHighlightsRoute != nil || showAIPanel),
            isPDF: DocumentFingerprint(canonicalKey: book.fingerprintKey)?.format == .pdf,
            pdfShowsOriginalPages: !readrPDFReadingViewActive,
            showsPDFThumbnails: $readerChromeShowsPDFThumbnails,
            canListen: readrShowsNarrationControl,
            isListening: ttsService.state != .idle || narrationStart.isPreparing,
            // Feature #56 WI-10: thread the bilingual VM's `isEnabled` +
            // `targetLanguage` mirror through to the chrome so the
            // `BilingualPill` renders when bilingual is on for this
            // book. Mirror is updated by the `.readerBilingualDidChange`
            // observer attached on `ReaderContainerView` itself.
            bilingualActive: bilingualActive,
            bilingualLanguage: bilingualLanguage,
            // Feature #99: the pill is the secondary re-entry to the
            // translation settings — same keyed notification as the
            // More-menu row (one channel, host observers filter).
            onBilingualPillTap: {
                NotificationCenter.default.post(
                    name: .readerMoreTranslationSettings, object: nil,
                    userInfo: ReadrReaderEventTarget.userInfo(
                        readerToken: resolvedAICoordinator.readerToken, merging: [
                        "fingerprintKey": book.fingerprintKey,
                        "bookTitle": book.title,
                    ]))
            },
            onCatalogSave: CatalogTransientStore.isMarked(book.fingerprintKey)
                ? {
                    CatalogTransientStore.unmark(book.fingerprintKey)
                    NotificationCenter.default.post(
                        name: .catalogBookSavedToLibrary,
                        object: nil,
                        userInfo: ["fingerprintKey": book.fingerprintKey]
                    )
                }
                : nil,
            onBack: leaveReader,
            onSearch: { presentReadrSearch() },
            onBookmark: {
                guard let here = currentLocator, let store = persistenceActor else { return }
                Task { await ReaderBookmarks.toggle(at: here, bookKey: book.fingerprintKey, store: store) }
            },
            onMore: {
                let willOpen = !showMorePopover
                if willOpen { cancelReadrMorePresentation() }
                withAnimation(.easeInOut(duration: 0.15)) {
                    showMorePopover.toggle()
                }
                providerDisplayName = nil
            },
            onListen: { startTTS() },
            moreMenu: { readerMorePopoverOverlay(presentationGeneration: $0) },
            appearancePanel: { appearancePanel(nativePagingAvailable: nativePagingAvailable) },
            searchPanel: { AnyView(searchSheet) },
            contentsPanel: { AnyView(annotationsSheet(for: $0)) },
            onContentsDismiss: finishReadrContentsDismissal,
            onMoreDismiss: finishReadrMoreDismissal
        )
    }

    /// Feature #99 WI-3: the More-menu bilingual cluster's display
    /// context — language (registry-resolved), granularity label, and
    /// the resolved provider name (nil segment while unresolved). nil
    /// when bilingual is off (the settings row is gated out anyway).
    var moreMenuBilingualContext: ReaderMoreMenuBilingualContext? {
        guard bilingualActive else { return nil }
        let languageKey = bilingualLanguage
            ?? BilingualReadingViewModel.defaultTargetLanguage
        let granularity = TranslationGranularity(
            rawValue: bilingualGranularity ?? "") ?? .paragraph
        return ReaderMoreMenuBilingualContext(
            languageDisplay: BilingualLanguage.findOrDefault(key: languageKey).displayName,
            granularityDisplay: granularity.label,
            providerDisplay: providerDisplayName
        )
    }

    // MARK: - More-menu Popover (Feature #60 WI-6c)

    /// The anchored More-menu popover, floating above the chrome.
    /// Presented while `showMorePopover` is set; the host's
    /// `.readerMoreMenuActionObservers` modifier handles row taps.
    func readerMorePopoverOverlay(presentationGeneration: UInt64) -> ReaderMorePopover {
        ReaderMorePopover(
            theme: settingsStore.theme,
            ttsPlaying: ttsService.state != .idle || narrationStart.isPreparing,
            autoTurnOn: settingsStore.autoPageTurn,
            autoTurnInterval: settingsStore.autoPageTurnInterval,
            formatCapabilities: readrMenuCapabilities,
            // Feature #56 WI-10: the bilingual row's 3-way presentation
            // and the conditional re-translate row both depend on the
            // open book's bilingual state. The mirror `bilingualActive`
            // + `bilingualLanguage` is the source — once we add
            // AI-provider availability gating (WI-15), this resolves
            // into `.unavailable` for unconfigured providers. Until
            // then it's `.on(...)` / `.off`. The language fallback
            // tracks `BilingualReadingViewModel.defaultTargetLanguage`
            // so a freshly-enabled book with no override still paints
            // the right target.
            bilingualState: bilingualActive
                ? .on(targetLanguage: bilingualLanguage
                      ?? BilingualReadingViewModel.defaultTargetLanguage)
                : .off,
            // Feature #99: the settings row's display context + the
            // fingerprint key every row post carries (keyed observers).
            bilingualContext: moreMenuBilingualContext,
            bookFingerprintKey: book.fingerprintKey,
            bookTitle: book.title,
            readerToken: resolvedAICoordinator.readerToken,
            // The design anchors the popover just below the top chrome.
            // Chrome height = the Dynamic-Island inset + the ~52pt
            // button row; add a small gap so the notch tucks under the
            // `⋯` button. The prototype's fixed `top: 92` is the
            // equivalent for its fixed-height chrome.
            topInset: 0,
            isNativePresentation: true,
            isPDF: DocumentFingerprint(canonicalKey: book.fingerprintKey)?.format == .pdf,
            onSelectNotification: { notification in
                queueReadrMoreNotification(notification, generation: presentationGeneration)
            },
            onClose: {
                guard presentationGeneration == readrMorePresentationGeneration else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    showMorePopover = false
                }
            }
        )
    }

    /// Routes a tapped More-menu row to the matching reader action.
    /// The popover already posted `row.notification` and dismissed
    /// itself; this is the host-side effect.
    ///
    /// The row → effect decision is `ReaderMoreMenuEffect`, a pure type
    /// pinned by `BookDetailsRouteTests`; this method applies the
    /// `@State` mutation each effect maps to. Feature #61 WI-3 routes
    /// `.bookDetails` to the dedicated Book Details sheet (the
    /// feature-#60 WI-6c interim opened the reader settings panel).
    ///
    /// `.presentAnnotationsExport` opens `HighlightsSheet` on the
    /// Highlights filter, whose trailing slot carries the designed
    /// export action — there is no separate export-picker sheet.
    func handleMoreMenuAction(_ row: ReaderMoreMenuRow) {
        let effect = ReaderMoreMenuEffect(row: row)
        switch effect {
        case .toggleReadAloud:
            startTTS()
        case .toggleAutoPageTurn:
            // An unsupported PDF must not change the shared setting for other readers.
            guard resolvedFingerprintFormat != .pdf || readrFormatCapabilities.contains(.autoPageTurn) else { return }
            settingsStore.autoPageTurn.toggle()
        case .toggleBilingual:
            // Feature #56 WI-8: the popover posts
            // `.readerMoreBilingual`; the actual
            // `BilingualReadingViewModel.setEnabled(...)` wiring lives
            // in the per-format containers (WI-10..13). The
            // `.unavailable` state's routing to AI Settings also lives
            // there — the host VM is the source of truth for AI
            // availability. This switch is intentionally a no-op so
            // the popover dismisses cleanly while the row's
            // notification reaches the per-format observer.
            break
        case .presentTranslationSettings:
            // Feature #99: the popover posts the keyed
            // `.readerMoreTranslationSettings`; the edit-framed sheet
            // presentation lives in the per-format hosts (WI-4). No-op
            // here for the same reason as `.toggleBilingual`.
            break
        case .presentReTranslatePicker:
            // Feature #56 WI-8: the popover posts
            // `.readerMoreReTranslateChapter`; the `ReTranslatePickerSheet`
            // presentation lives in the per-format containers
            // (WI-15). This switch is a no-op for the same reason as
            // `.toggleBilingual`.
            break
        case .presentBookDetails:
            // Feature #101 WI-2b (Gate-4 r2): clear the previous present's
            // Reading time rows BEFORE the flip so the sheet's first render
            // is built from nil-cleared state — `.onChange(of:
            // showBookDetails)` fires after the flip and is not guaranteed
            // to precede that first render. The mirror's onChange then
            // starts the fresh fetch.
            bookDetailsReadingStats = nil
            showBookDetails = true
        case .presentShareSheet:
            showShareSheet = true
        case .presentAnnotationsExport:
            // Feature #62: route to `HighlightsSheet` (Highlights
            // filter) via the pure routing helper.
            annotationsRoute = AnnotationsSheetRoute.route(forMoreMenuEffect: effect)
        }
    }

    // MARK: - Annotations sheet (feature #62)

    /// Builds the annotations sheet for a route — `TOCSheet` for a
    /// `.toc` route, `HighlightsSheet` for a `.highlights` route. Held
    /// here so `ReaderContainerView`'s `.sheet(item:)` closure stays
    /// trivial (the `searchSheet` / `bookDetailsSheet` pattern).
    @ViewBuilder
    func annotationsSheet(for route: AnnotationsSheetRoute) -> some View {
        switch route {
        case .toc(let initialTab):
            if resolvedFingerprintFormat == .pdf {
                readrPDFContents(initialTab: initialTab)
            } else {
            TOCSheet(
                bookTitle: book.title,
                bookFingerprintKey: book.fingerprintKey,
                modelContainer: modelContext.container,
                tocEntries: tocEntries,
                tocDidLoad: tocDidLoad,
                currentLocator: currentLocator,
                spineHrefs: tocSpineHrefs,
                theme: settingsStore.theme,
                initialTab: initialTab,
                onNavigate: { locator in
                    postReaderNavigation(locator)
                },
                onOpenSearch: {
                    // Both native presentation forms drain this request from
                    // completed dismissal, never from the route becoming nil.
                    openSearchAfterAnnotationsDismiss = true
                },
                onDismiss: { annotationsRoute = nil },
                excerpt: { await bookmarkExcerpt(at: $0) }
            )
            }
        case .highlights(let initialFilter):
            HighlightsSheet(
                bookFingerprintKey: book.fingerprintKey,
                modelContainer: modelContext.container,
                tocEntries: tocEntries,
                theme: settingsStore.theme,
                initialFilter: initialFilter,
                onNavigate: { locator in
                    postReaderNavigation(locator)
                },
                onDismiss: { annotationsRoute = nil },
                showsCloseButton: !chromeSizeClassIsRegular || UIDevice.current.userInterfaceIdiom == .phone,
                readerToken: resolvedAICoordinator.documentSessionID.readerToken,
                onNavigateHighlight: { record in
                    postReaderHighlightNavigation(record)
                },
                isReaderInspector: true,
                onCreateArticle: { draft in openReadrAsk(draft: draft) },
                readerBookTitle: book.title,
                onAsk: UIDevice.current.userInterfaceIdiom == .phone ? nil : { openReadrAsk() }
            )
        }
    }

    // MARK: - AI Sheet

    /// What `aiSheet` is built from, apart from its bindings: see `assistantPanel`.
    var aiSheetInputs: [AnyHashable?] {
        [resolvedAICoordinator.documentSessionID, pendingNavonSelection?.requestID, navonSourceRequestPending,
         resolvedFingerprintFormat, readrPDFCapabilities.aiTextExtractionUnavailableReason]
    }

    var aiSheet: some View {
        let session = resolvedAICoordinator.documentSessionID
        // A stack of its own, as in the library: the assistant's pages have a bar.
        return NavigationStack { NavonConversationDestination(
            conversation: $navonConversation, reader: resolvedAICoordinator,
            selection: Binding(get: { pendingNavonSelection }, set: {
                pendingNavonSelection = $0
                // The passage is in the composer now, so the reader's tools may answer again.
                if $0 == nil { navonSourceRequestPending = false }
            }),
            allowsRead: {
                !navonSourceRequestPending && pendingNavonSelection == nil &&
                (resolvedFingerprintFormat != .pdf || readrPDFCapabilities.aiTextExtractionUnavailableReason == nil)
            }, validate: {
            guard readerPresentationIsMounted, showAIPanel,
                  resolvedAICoordinator.documentSessionID == session else {
                throw NavonBoundary.staleSource
            }
        }) }
        .id(session)
        .tint(ReadrDesign.ink)
    }
}
