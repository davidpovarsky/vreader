#if canImport(UIKit)
import SwiftUI

extension ReaderContainerView {
    /// Read from the live reader. A second tap cancels preparation or stops an
    /// active session; selected-text playback uses its exact captured string.
    @MainActor
    func startTTS() {
        if narrationStart.isPreparing { narrationStart.cancel(); return }
        if ttsService.state != .idle { narrationStart.cancel(); ttsService.stop(); return }
        let ai = resolvedAICoordinator
        if resolvedFingerprintFormat == .azw3 {
            let session = ai.documentSessionID
            // The toolbar is up before the book is. A tap then found neither a place nor any text,
            // and said there was nothing to read.
            narrationStart.startWhenReady(isReady: {
                guard let place = currentLocator, let provider = AIDocumentProviderRegistry.shared
                    .resolve(session: session) as? AILegacyDocumentProvider else { return false }
                return provider.deliveryLocator == place
            }, begin: {
                guard readerPresentationIsMounted, resolvedAICoordinator.documentSessionID == session else { return }
                startFoliateNarration(ai: ai)
            })
            return
        }
        let session = ai.documentSessionID
        guard let provider = AIDocumentProviderRegistry.shared.resolve(session: session) else {
            // The registry can attach just after the reader opens. Do not
            // fail a valid tap immediately; recover the exact live provider
            // first, or use the verified local TXT fallback.
            startNarrationWithoutAttachedProvider(session: session)
            return
        }
        let identity = ObjectIdentifier(provider)
        narrationStart.start(service: ttsService, isCurrent: {
            readerPresentationIsMounted && AIDocumentProviderRegistry.shared.resolve(session: session)
                .map { ObjectIdentifier($0) == identity } == true
        }, session: session, provider: provider) {
            try await ReadrNarrationSourceBuilder.build(provider: provider, title: book.title, toc: tocEntries)
        }
    }

    @MainActor
    private func startNarrationWithoutAttachedProvider(session: AIDocumentSessionID) {
        guard readerPresentationIsMounted else { return }
        let file = resolvedFileURL
        let locator = currentLocator
        let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey)
        let title = book.title
        let toc = tocEntries
        let coordinator = narrationStart
        let service = ttsService
        narrationStart.start(service: service, isCurrent: {
            readerPresentationIsMounted && resolvedAICoordinator.documentSessionID == session
        }) {
            // An online book has no whole text to attach; its reader offers the chapter it shows.
            if let chapter = OnlineNarrationChapters.chapter(for: session.readerToken) {
                return try ReadrNarrationSourceBuilder.onlineChapter(chapter, bookKey: book.fingerprintKey, title: title)
            }
            // Give the native document provider time to attach. Every lookup
            // is scoped to this window/session, never a fingerprint-only match.
            for attempt in 0..<12 {
                try Task.checkCancellation()
                guard readerPresentationIsMounted,
                      resolvedAICoordinator.documentSessionID == session else { throw CancellationError() }
                if let provider = AIDocumentProviderRegistry.shared.resolve(session: session) {
                    guard coordinator.retainSource(session: session, provider: provider,
                        service: service) else { throw ReadrNarrationSourceError.documentUnavailable }
                    return try await ReadrNarrationSourceBuilder.build(provider: provider, title: title, toc: toc)
                }
                if attempt < 11 { try await Task.sleep(for: .milliseconds(100)) }
            }
            // PDF/EPUB/Markdown still require their live source and rendered
            // coordinates. Never bypass PDF copy/accessibility permissions or
            // substitute raw Markdown offsets for rendered ones.
            guard let fingerprint, fingerprint.format == .txt, let locator else {
                throw ReadrNarrationSourceError.documentUnavailable
            }
            return try await ReadrNarrationSourceBuilder.verifiedTXTFile(
                url: file, fingerprint: fingerprint, locator: locator, title: title, toc: toc)
        }
    }

    @MainActor
    func speakNarrationSelection(_ selection: TextSelectionInfo) {
        guard readerPresentationIsMounted else { return }
        narrationStart.cancel()
        let session = resolvedAICoordinator.documentSessionID
        if let provider = AIDocumentProviderRegistry.shared.resolve(session: session) {
            guard narrationStart.retainSource(session: session, provider: provider,
                service: ttsService) else { return }
        } else if resolvedFingerprintFormat != .azw3 {
            ttsService.stop()
            narrationStart.errorMessage = ReadrNarrationSourceError.documentUnavailable.localizedDescription
            return
        }
        let plan = ReadrNarrationSourceBuilder.selection(selection, format: resolvedFingerprintFormat,
            bookKey: book.fingerprintKey, title: book.title)
        ttsService.startSpeaking(text: plan.text, fromOffset: plan.fromOffset, context: plan.context)
    }


    /// Consume only this reader's resolved native PDF position. The registry lease
    /// and original coordinator still own preparation, cancellation, and playback.
    @MainActor
    func listenFromPDFPosition(_ notification: Notification) {
        guard readerPresentationIsMounted, resolvedFingerprintFormat == .pdf,
              notification.userInfo?["fingerprintKey"] as? String == book.fingerprintKey else { return }
        // An owned replacement intent wins even when its position is unavailable.
        narrationStart.cancel()
        ttsService.stop()
        guard let target = notification.object as? ReadrPDFTextTarget,
              let documentIdentity = notification.userInfo?["pdfDocumentIdentity"] as? UUID,
              let connection = pdfConnection, connection.documentIdentity == documentIdentity,
              let document = connection.pdfView?.document else {
            narrationStart.errorMessage = ReadrNarrationSourceError.pdfSelectionPositionUnavailable.localizedDescription
            return
        }
        let session = resolvedAICoordinator.documentSessionID
        guard let provider = AIDocumentProviderRegistry.shared.resolve(session: session) as? AIPDFDocumentProvider,
              let facade = provider.facade as? AIPDFKitDocumentFacade,
              facade.isAttached(to: document) else {
            narrationStart.errorMessage = ReadrNarrationSourceError.documentUnavailable.localizedDescription
            return
        }
        let identity = ObjectIdentifier(provider)
        narrationStart.start(service: ttsService, isCurrent: {
            guard readerPresentationIsMounted, resolvedAICoordinator.documentSessionID == session,
                  pdfConnection === connection, connection.documentIdentity == documentIdentity,
                  let current = connection.pdfView?.document, facade.isAttached(to: current),
                  current.allowsCopying || current.allowsContentAccessibility else { return false }
            return AIDocumentProviderRegistry.shared.resolve(session: session)
                .map { ObjectIdentifier($0) == identity } == true
        }, session: session, provider: provider) {
            try await ReadrNarrationSourceBuilder.buildPDF(provider: provider, from: target,
                                                           title: book.title, toc: tocEntries)
        }
    }

    /// Use the current registered Foliate section without inventing a CFI or
    /// book-global UTF16 conversion. Before the first live location arrives,
    /// preserve the original explicitly labelled whole-book fallback.
    @MainActor
    private func startFoliateNarration(ai: ReaderAICoordinator) {
        let session = ai.documentSessionID
        let provider = AIDocumentProviderRegistry.shared.resolve(session: session)
        let coordinator = foliateCoordinatorBox.coordinator
        let locator = currentLocator
        let isCurrent: @MainActor () -> Bool = {
            guard readerPresentationIsMounted,
                  resolvedAICoordinator.documentSessionID == session,
                  currentLocator == locator,
                  foliateCoordinatorBox.coordinator === coordinator else { return false }
            if let coordinator {
                guard coordinator.fingerprintKey == session.fingerprintKey,
                      coordinator.readerToken == session.readerToken else { return false }
            }
            if let provider {
                return AIDocumentProviderRegistry.shared.resolve(session: session)
                    .map { ObjectIdentifier($0) == ObjectIdentifier(provider) } == true
            }
            return true
        }
        narrationStart.start(service: ttsService, isCurrent: isCurrent,
            session: provider == nil ? nil : session, provider: provider) {
            try Task.checkCancellation()
            guard isCurrent() else { throw CancellationError() }
            if let locator {
                guard let coordinator, let legacy = provider as? AILegacyDocumentProvider else {
                    throw ReadrNarrationSourceError.documentUnavailable
                }
                return try await ReadrNarrationSourceBuilder.foliateSource(
                    provider: legacy, sections: FoliateChapterTextProvider(extractor: coordinator),
                    current: locator, bookKey: book.fingerprintKey, title: book.title)
            }
            let text: String
            if let cached = foliateNarrationText { text = cached }
            else {
                guard let coordinator,
                      let extracted = await coordinator.extractPlainText(),
                      !extracted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ReadrNarrationSourceError.noRemainingText
                }
                try Task.checkCancellation()
                guard isCurrent() else { throw CancellationError() }
                text = extracted
                foliateNarrationText = text
            }
            return .init(text: text, fromOffset: 0, context: .init(bookKey: book.fingerprintKey,
                title: book.title, positionNotice: String(localized: "Reading from the beginning of this book")))
        }
    }

    var narrationPresentation: some ViewModifier {
        ReadrNarrationPresentation(service: ttsService, preparation: narrationStart,
            settingsStore: settingsStore, onFollow: followNarrationLocation,
            onReset: { lastNarrationNavigation = nil })
    }

    @MainActor
    private func followNarrationLocation(_ locator: Locator?) {
        guard readerPresentationIsMounted, ttsService.state == .speaking,
              ttsService.sourceContext.bookKey == book.fingerprintKey,
              let locator, locator.bookFingerprint.canonicalKey == book.fingerprintKey,
              locator != lastNarrationNavigation else { return }
        lastNarrationNavigation = locator
        // PDF follows real page boundaries. Legacy EPUB follows real resource
        // boundaries, without resetting an approximate intra-resource start.
        let visible = currentLocator ?? ttsService.sourceContext.initialLocator
        if let page = locator.page, page == visible?.page { return }
        if locator.textQuote == nil, let href = locator.href, href == visible?.href { return }
        NotificationCenter.default.post(name: .readerNavigateToLocator, object: locator,
            userInfo: ["readerToken": resolvedAICoordinator.documentSessionID.readerToken])
    }
}

private struct ReadrNarrationPresentation: ViewModifier {
    let service: TTSService
    @Bindable var preparation: ReadrNarrationStartCoordinator
    let settingsStore: ReaderSettingsStore
    let onFollow: (Locator?) -> Void
    let onReset: () -> Void

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if service.state != .idle {
                    TTSControlBar(ttsService: service, settingsStore: settingsStore)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if preparation.isPreparing {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Preparing read aloud…")
                        Spacer()
                        Button("Cancel") { preparation.cancel() }.frame(minWidth: 44, minHeight: 44)
                    }
                    .padding(.horizontal, 16)
                    .readrSans(13, relativeTo: .callout)
                    .foregroundStyle(ReadrPalette(theme: settingsStore.theme).ink)
                    .background(ReadrPalette(theme: settingsStore.theme).elevated)
                    .accessibilityIdentifier("ttsPreparingSource")
                }
            }
            .onChange(of: service.narrationNavigationLocator) { _, locator in onFollow(locator) }
            .onChange(of: service.state) { _, state in
                if state == .speaking { onFollow(service.narrationNavigationLocator) }
                else if state == .idle { onReset() }
            }
            .onChange(of: service.audioSessionError) { _, message in
                if let message { preparation.errorMessage = message }
            }
            .alert("Read aloud", isPresented: Binding(
                get: { preparation.errorMessage != nil },
                set: { if !$0 { preparation.errorMessage = nil } }
            )) {
                Button("OK") { preparation.errorMessage = nil }
            } message: { Text(preparation.errorMessage ?? "") }
    }
}
#endif
