// Purpose: Feature #56 WI-13 — PDF bilingual host wiring. Owns the
// `BilingualReadingViewModel` lifecycle, the live PDF text provider
// + `ChapterTranslationPrefetcher` build, the first-enable setup
// sheet, the More-menu toggle observer, the retry / open-AI-tab
// observers, the position-driven prefetch trigger, and the
// `.safeAreaInset`-attached `PDFBilingualPanel`.
//
// Mirrors `TXTReaderContainerView+Bilingual.swift` /
// `MDReaderContainerView+Bilingual.swift` /
// `EPUBReaderContainerView+Bilingual.swift` structurally.
//
// Key decisions:
// - **VM + prefetcher held as `@State` on the container.** SwiftUI
//   owns their lifecycle; container teardown frees everything.
// - **Lazy construction**: VM only spins up after the PDF document
//   has loaded (`isDocumentLoaded` AND `totalPages > 0`). The
//   container threads `viewModel.totalPages` via `.onChange` so the
//   lazy init fires when the document opens.
// - **No interlinear injection** — PDF page glyphs are fixed-layout.
//   The panel below the page is the entire bilingual surface.
// - **`PDFReaderViewModel.bookFingerprint` was promoted to `let`** so
//   this extension can build the `PDFChapterTextProvider` (Gate-2 v5
//   round-1 M2).
// - **State derivation is synchronous + pure** via
//   `PDFBilingualPanelState.panelState(...)`. The host's
//   `.readerPositionDidChange` observer drives `handlePositionChange`
//   to warm the cache; the panel itself reads VM state indexed by its
//   own synchronous unit derivation (Gate-2 v5 round-1 H1).
//
// @coordinates-with: PDFReaderContainerView.swift,
//   PDFBilingualPanel.swift, PDFBilingualPanelState.swift,
//   PDFReaderViewModel.swift, PDFChapterTextProvider.swift,
//   BilingualReadingViewModel.swift,
//   BilingualReadingViewModel+Prefetch.swift,
//   ChapterTranslationPrefetcher.swift, ReaderNotifications.swift,
//   dev-docs/plans/20260519-feature-56-bilingual-reading.md (WI-13)

#if canImport(UIKit)
import SwiftUI

extension PDFReaderContainerView {

    /// Build the `ChapterPrefetching` adapter for the open PDF book.
    /// One per book; pins the `ChapterTranslationService` + active
    /// `AIService` for the book's lifetime in the reader. Mirrors
    /// `TXTReaderContainerView.makePrefetcher` exactly.
    static func makePrefetcher(
        bookFingerprintKey: String,
        textProvider: any ChapterTextProviding
    ) -> ChapterTranslationPrefetcher {
        let keychain = KeychainService()
        let aiService = AIService(
            featureFlags: FeatureFlags.shared,
            consentManager: AIConsentManager(),
            keychainService: keychain,
            profileStore: ProviderProfileStore.shared
        )
        let service = ChapterTranslationService(
            sender: aiService,
            store: ChapterTranslationStore.shared,
            promptVersion: TXTReaderContainerView.bilingualPromptVersion
        )
        return ChapterTranslationPrefetcher(
            bookFingerprintKey: bookFingerprintKey,
            textProvider: textProvider,
            translationService: service,
            aiService: aiService,
            style: .natural
        )
    }

    /// Bilingual translation may export text, so it requires actual copying
    /// permission. Accessibility-only extraction is reserved for Reading/Listen.
    static func makeTextProvider(
        viewModel: PDFReaderViewModel, connection: ReadrPDFViewConnection
    ) -> ReadrPDFLiveChapterTextProvider? {
        guard viewModel.isDocumentLoaded, viewModel.totalPages > 0,
              connection.capabilities.canSelectText else { return nil }
        let provider = ReadrPDFLiveChapterTextProvider(fingerprint: viewModel.bookFingerprint, connection: connection)
        return provider.isAvailable ? provider : nil
    }

    // MARK: - Lifecycle helpers

    /// Lazily constructs the bilingual VM + prefetcher once the PDF
    /// document is loaded and has pages. Idempotent.
    ///
    /// Gate-4 round-1 H1: if the persisted state is `isEnabled ==
    /// true` AND the user does not navigate (book opens on page 0
    /// and stays), the `.onChange(of: currentPageIndexNonce)`
    /// observer never fires, so the bilingual panel would stay in
    /// `.loading` forever. After construction, if the VM is enabled
    /// AND the setup sheet is NOT needed (it's a re-open, not a
    /// first-enable), kick the initial `handlePositionChange` to warm
    /// the cache for the open page.
    func ensureBilingualViewModel() {
        guard viewModel.isDocumentLoaded, viewModel.totalPages > 0 else {
            stopPDFBilingualSource()
            return
        }
        let vm: BilingualReadingViewModel
        if let existing = bilingualViewModel { vm = existing }
        else {
            vm = BilingualReadingViewModel(
                bookFingerprintKey: viewModel.bookFingerprintKey,
                perBookBaseURL: ReaderContainerView.perBookSettingsBaseURL
            )
            bilingualViewModel = vm
            Task { await vm.refreshAIConfigured() }
            vm.postDidChange()
        }
        guard ReadrPDFLiveChapterTextProvider.unavailableReason(connection: pdfViewConnection) == nil else {
            // A temporary lock/permission/source change never rewrites the
            // persisted bilingual choice. It cancels tasks and hides old text.
            stopPDFBilingualSource()
            return
        }
        if bilingualPDFDocumentIdentity != pdfViewConnection.documentIdentity
            || bilingualPDFTextProvider?.isAvailable != true {
            stopPDFBilingualSource()
            guard let provider = Self.makeTextProvider(viewModel: viewModel, connection: pdfViewConnection) else { return }
            bilingualPDFTextProvider = provider
            bilingualPDFDocumentIdentity = pdfViewConnection.documentIdentity
            vm.attachProvider(provider)
            vm.attachPrefetcher(Self.makePrefetcher(
                bookFingerprintKey: viewModel.bookFingerprintKey, textProvider: provider))
            NotificationCenter.default.post(name: .readerBookTranslationTextProviderAvailable,
                object: provider, userInfo: ReadrPDFBilingualEventTarget.userInfo(
                    readerToken: readerToken, fingerprintKey: viewModel.bookFingerprintKey))
        }
        if let message = pdfBilingualSourceMessage, pdfReadingSession.status == message {
            pdfReadingSession.setStatus(nil)
        }
        pdfBilingualSourceMessage = nil
        if vm.isEnabled && !vm.needsSetupSheet && didRestorePDFPosition {
            triggerBilingualPositionChange()
        }
    }

    func stopPDFBilingualSource() {
        let hadProvider = bilingualPDFTextProvider != nil
        bilingualPDFTextProvider?.invalidate()
        bilingualPDFTextProvider = nil
        bilingualPDFDocumentIdentity = nil
        if let vm = bilingualViewModel {
            // A pending unit-resolution call also needs invalidation; this
            // teardown deliberately keeps the persisted enabled preference.
            vm.triggerRequestSeq &+= 1
            vm.resetTriggerState()
            vm.textProvider = nil
            vm.prefetcher = nil
        }
        if hadProvider {
            var info = ReadrPDFBilingualEventTarget.userInfo(readerToken: readerToken,
                fingerprintKey: viewModel.bookFingerprintKey)
            info["sourceUnavailable"] = true
            NotificationCenter.default.post(name: .readerBookTranslationTextProviderAvailable,
                object: nil, userInfo: info)
        }
    }

    @discardableResult
    func requirePDFBilingualSource() -> Bool {
        if bilingualPDFTextProvider?.isAvailable == true { return true }
        let reason = ReadrPDFLiveChapterTextProvider.unavailableReason(connection: pdfViewConnection)
            ?? String(localized: "Open this PDF to use bilingual reading.")
        pdfBilingualSourceMessage = reason
        pdfReadingSession.setStatus(reason)
        return false
    }

    /// Handle a `.readerMoreBilingual` notification — toggle the
    /// bilingual VM's `isEnabled` state. Construct the VM lazily.
    func handleMoreBilingualToggle() {
        ensureBilingualViewModel()
        guard let vm = bilingualViewModel else { _ = requirePDFBilingualSource(); return }
        let nextEnabled = !vm.isEnabled
        guard !nextEnabled || requirePDFBilingualSource() else { return }
        vm.requestEnabled(nextEnabled)
        if !nextEnabled {
            // Disabling clears the panel via state derivation (.off);
            // no JS to clear (no interlinear injection in PDF).
            return
        }
        if vm.needsSetupSheet {
            bilingualSetupState = BilingualSetupSheetState(
                languageKey: vm.targetLanguage,
                granularity: vm.granularity
            )
            showBilingualSetupSheet = true
        } else {
            // Subsequent enables (already-configured): immediately
            // trigger a position-change to warm the cache for the
            // current unit.
            triggerBilingualPositionChange()
        }
    }

    /// Commit the setup-sheet's chosen language + granularity to the
    /// VM and dismiss the sheet.
        /// Feature #99 WI-4: keyed `.readerMoreTranslationSettings` → present
    /// the edit-framed settings sheet prefilled with the book's current
    /// language/granularity; the cached-language badges land async
    /// (generation-stamped — a dismissed presentation's result is dropped).
    func handleTranslationSettingsRequest(bookTitle: String) {
        ensureBilingualViewModel()
        guard requirePDFBilingualSource(), let vm = bilingualViewModel, vm.isEnabled else { return }
        bilingualSetupState = BilingualSettingsEditRouter.prefillState(vm: vm)
        bilingualSetupMode = .edit(bookTitle: bookTitle)
        bilingualCachedLanguages = []
        showBilingualSetupSheet = true
        bilingualCachedLanguagesFetcher.fetch(bookFingerprintKey: viewModel.bookFingerprintKey) {
            bilingualCachedLanguages = $0
        }
    }

    func confirmBilingualSetup() {
        guard requirePDFBilingualSource(), let vm = bilingualViewModel else { return }
        // Feature #99 WI-4: the edit frame routes through the shared
        // router (dirty BEFORE apply; banner only for a new language);
        // it never touches needsSetupSheet/setEnabled.
        if case .edit = bilingualSetupMode {
            let dirty = BilingualSettingsEditRouter.confirmEdit(
                vm: vm, draft: bilingualSetupState,
                cachedLanguages: bilingualCachedLanguages)
            showBilingualSetupSheet = false
            bilingualSetupMode = .firstEnable
            bilingualCachedLanguagesFetcher.invalidate()
            if dirty != .none {
                triggerBilingualPositionChange()
            }
            return
        }
        vm.confirmInitialSetup(language: bilingualSetupState.languageKey,
                               granularity: bilingualSetupState.granularity)
        showBilingualSetupSheet = false
        triggerBilingualPositionChange()
    }

    /// Dismiss the setup sheet without persisting changes and turn
    /// bilingual mode back off — the user opted out of first-enable.
        /// Feature #99 WI-4 (Gate-4 r1 High): EVERY dismissal path — incl.
    /// swipe-down, which never reaches Confirm/Cancel — funnels here via
    /// the sheet's `onDismiss`. Idempotent: confirm/cancel run their
    /// teardown first (mode already reset, `needsSetupSheet` cleared), so
    /// this no-ops after them; a swipe-down arrives with the state still
    /// dirty and gets the matching teardown.
    func handleBilingualSheetDismiss() {
        if case .edit = bilingualSetupMode {
            // Edit swipe-down = Cancel: keep bilingual on, persist
            // nothing, drop any in-flight cached-languages fetch.
            bilingualSetupMode = .firstEnable
            bilingualCachedLanguagesFetcher.invalidate()
            return
        }
        // First-enable swipe-down = the existing Cancel semantics (the
        // user never committed a configuration): turn bilingual back off.
        if let vm = bilingualViewModel, vm.needsSetupSheet {
            vm.cancelInitialSetup()
        }
    }

    func cancelBilingualSetup() {
        // Feature #99 WI-4: edit-frame cancel just dismisses — bilingual
        // stays ON and nothing persists (the first-enable path below
        // disables, which would be wrong for an edit).
        if case .edit = bilingualSetupMode {
            showBilingualSetupSheet = false
            bilingualSetupMode = .firstEnable
            bilingualCachedLanguagesFetcher.invalidate()
            return
        }
        guard let vm = bilingualViewModel else { return }
        vm.cancelInitialSetup()
        showBilingualSetupSheet = false
    }

    /// Drive a one-shot prefetch for the current page. Used after
    /// enable / setup-sheet confirm / receiving
    /// `.readerPositionDidChange` (the panel itself doesn't observe
    /// the notification — the host does, to keep observation
    /// concentrated).
    func triggerBilingualPositionChange() {
        guard didRestorePDFPosition, bilingualPDFTextProvider?.isAvailable == true,
              let vm = bilingualViewModel, vm.isEnabled else { return }
        let locator = viewModel.makeCurrentLocator()
        Task { await vm.handlePositionChange(locator) }
    }

    /// Handle a `.readerBilingualRetry` notification posted by the
    /// panel's offline-state Retry button — re-fetches the current
    /// unit only (NOT the whole-book cache).
    func handleBilingualRetry() {
        ensureBilingualViewModel()
        guard requirePDFBilingualSource(), let vm = bilingualViewModel, vm.isEnabled else { return }
        let unit = currentBilingualUnit()
        vm.retryUnit(unit)
    }

    /// Resolve the current synchronously-derived unit (matches the
    /// panel's own derivation contract).
    func currentBilingualUnit() -> TranslationUnitID {
        let page = max(0, viewModel.currentPageIndex)
        return PDFBilingualPanelState.unitID(
            currentPage: page,
            pagesPerUnit: 1,
            totalPages: viewModel.totalPages
        )
    }

    // MARK: - Panel composition

    /// The view rendered into the bridge's `.safeAreaInset(edge: .bottom)`.
    /// `EmptyView` when bilingual is off (the inset reserves no space).
    @ViewBuilder
    var bilingualPanelInset: some View {
        let totalPages = viewModel.totalPages
        let page = max(0, viewModel.currentPageIndex)
        let state = PDFBilingualPanelState.panelState(
            viewModel: bilingualViewModel,
            currentPage: page,
            pagesPerUnit: 1,
            totalPages: totalPages
        )
        if bilingualViewModel?.isEnabled == true,
           let reason = ReadrPDFLiveChapterTextProvider.unavailableReason(connection: pdfViewConnection) {
            VStack(alignment: .leading, spacing: 6) {
                Text(reason).readrSans(12, relativeTo: .body)
                    .accessibilityIdentifier("pdfBilingualSourceUnavailable")
                Button("Retry") { postPDFBilingualCommand(.readerBilingualRetry) }
                    .frame(minHeight: 44).accessibilityIdentifier("pdfBilingualSourceRetry")
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .foregroundStyle(ReadrPalette(theme: settingsStore?.theme ?? .paper).ink)
            .background(ReadrPalette(theme: settingsStore?.theme ?? .paper).elevated)
        } else if state != .off {
            PDFBilingualPanel(
                state: state,
                theme: settingsStore?.theme ?? .paper,
                targetLanguage: bilingualViewModel?.targetLanguage
                    ?? BilingualReadingViewModel.defaultTargetLanguage,
                pageLabel: PDFBilingualPanelState.pageLabel(
                    currentPage: page,
                    pagesPerUnit: 1,
                    totalPages: totalPages
                ),
                isCollapsed: bilingualPanelCollapsed,
                onToggleCollapsed: { bilingualPanelCollapsed.toggle() },
                onRetry: { postPDFBilingualCommand(.readerBilingualRetry) },
                onOpenAITab: {
                    guard requirePDFBilingualSource() else { return }
                    postPDFBilingualCommand(.readerOpenAITranslate)
                }
            )
            .frame(
                height: bilingualPanelCollapsed
                    ? PDFBilingualPanel.collapsedHeight
                    : PDFBilingualPanel.expandedHeight
            )
            .animation(.easeInOut(duration: 0.22), value: bilingualPanelCollapsed)
        } else {
            EmptyView()
        }
    }

    private func postPDFBilingualCommand(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil,
            userInfo: ReadrPDFBilingualEventTarget.userInfo(readerToken: readerToken,
                fingerprintKey: viewModel.bookFingerprintKey))
    }

    // MARK: - SwiftUI modifier bundle

    /// SwiftUI modifier bundling all PDF bilingual reading event
    /// hooks (lazy init, More-menu toggle, position-change prefetch,
    /// retry observer, setup sheet, bilingual-did-change re-paint
    /// trigger, `.readerOpenAITranslate` observer for the AI sheet).
    var bilingualSurfacesModifier: some ViewModifier {
        PDFBilingualSurfacesModifier(
            bookFingerprintKey: viewModel.bookFingerprintKey,
            totalPagesNonce: viewModel.totalPages,
            currentPageIndexNonce: viewModel.currentPageIndex,
            ensureViewModel: { ensureBilingualViewModel() },
            onMoreBilingualToggle: { handleMoreBilingualToggle() },
            onPositionChanged: { triggerBilingualPositionChange() },
            onRetry: { handleBilingualRetry() },
            onReTranslateApplied: { unit, segments in
                guard bilingualPDFTextProvider?.isAvailable == true else { return }
                bilingualViewModel?.applyReTranslateResult(segments, for: unit)
            },
            showSetupSheet: $showBilingualSetupSheet,
            sheetView: { AnyView(bilingualSetupSheetView) },
            onSheetDismiss: { handleBilingualSheetDismiss() },
            readerToken: readerToken,
            onTranslationSettings: { handleTranslationSettingsRequest(bookTitle: $0) }
        )
    }

    /// The first-enable `BilingualSetupSheet` view.
    @ViewBuilder
    var bilingualSetupSheetView: some View {
        BilingualSetupSheetContainer(
            theme: settingsStore?.theme ?? .paper,
            state: $bilingualSetupState,
            engineDescriptor: BilingualEngineDescriptor(
                configured: bilingualViewModel?.aiConfigured ?? false,
                providerName: nil,
                subtitle: nil
            ),
            onConfirm: { confirmBilingualSetup() },
            onCancel: { cancelBilingualSetup() },
            // Feature #81: "Set up" / "Change…" pushes the scoped AI Providers
            // list (handled inside the container); on configure it refreshes
            // this strip + pops back.
            onConfigured: { await bilingualViewModel?.refreshAIConfigured() },
            // Bug #344 (#1646 S-C): the PDF panel renders whole-unit text —
            // no per-sentence inject surface; the control dims.
            sentenceGranularityAvailable: false,
            mode: bilingualSetupMode,
            cachedLanguages: bilingualCachedLanguages,
            currentLanguageKey: bilingualViewModel?.targetLanguage,
            currentGranularity: bilingualViewModel?.granularity
        )
        // Bug #301: re-resolve live AI readiness each time the sheet
        // appears, so the engine strip is truthful even if AI settings
        // changed after the reader VM was first built (audit-Medium).
        .task { await bilingualViewModel?.refreshAIConfigured() }
    }
}

/// View modifier bundling PDF bilingual reading hooks. Encapsulates
/// the modifier graph so the container body stays under SwiftUI's
/// type-inference budget.
struct PDFBilingualSurfacesModifier: ViewModifier {
    let bookFingerprintKey: String
    let totalPagesNonce: Int
    let currentPageIndexNonce: Int
    let ensureViewModel: () -> Void
    let onMoreBilingualToggle: () -> Void
    let onPositionChanged: () -> Void
    let onRetry: () -> Void
    /// Feature #56 WI-15: routes a re-translate result to the format's
    /// bilingual VM so the open page re-renders without waiting for the
    /// next prefetch trigger.
    let onReTranslateApplied: (TranslationUnitID, [String]) -> Void
    @Binding var showSetupSheet: Bool
    let sheetView: () -> AnyView
    /// Feature #99 WI-4 (Gate-4 r1 High): every dismissal path — incl.
    /// swipe-down — funnels through the host's mode-aware teardown.
    let onSheetDismiss: () -> Void
    var readerToken: UUID? = nil
    var onTranslationSettings: ((String) -> Void)? = nil

    func body(content: Content) -> some View {
        content
            .onChange(of: totalPagesNonce) { _, _ in ensureViewModel() }
            .onChange(of: currentPageIndexNonce) { _, _ in onPositionChanged() }
            .onReceive(
                NotificationCenter.default.publisher(for: .readerMoreBilingual)
            ) { notification in
                guard accepts(notification) else { return }
                onMoreBilingualToggle()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .readerBilingualRetry)
            ) { notification in
                guard accepts(notification) else { return }
                onRetry()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .readerMoreTranslationSettings)
            ) { notification in
                guard accepts(notification) else { return }
                onTranslationSettings?(notification.userInfo?["bookTitle"] as? String ?? "")
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .readerBilingualReTranslateApplied)
            ) { notification in
                guard accepts(notification), let info = notification.userInfo,
                      let unit = info["unit"] as? TranslationUnitID,
                      let segments = info["segments"] as? [String]
                else { return }
                onReTranslateApplied(unit, segments)
            }
            .sheet(isPresented: $showSetupSheet,
                   onDismiss: onSheetDismiss) { sheetView() }
    }

    private func accepts(_ notification: Notification) -> Bool {
        ReadrPDFBilingualEventTarget.accepts(notification, readerToken: readerToken,
            fingerprintKey: bookFingerprintKey)
    }
}
#endif
