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
            startFoliateNarration(ai: ai)
            return
        }
        let session = ai.documentSessionID
        guard let provider = AIDocumentProviderRegistry.shared.resolve(session: session) else {
            narrationStart.errorMessage = ReadrNarrationSourceError.documentUnavailable.localizedDescription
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

    /// Preserve the Foliate whole-book path. It has no exact book-global CFI to
    /// UTF16 mapping, so its real start is labelled and never drives a fake 0.
    @MainActor
    private func startFoliateNarration(ai: ReaderAICoordinator) {
        let session = ai.documentSessionID
        let provider = AIDocumentProviderRegistry.shared.resolve(session: session)
        narrationStart.start(service: ttsService, isCurrent: { readerPresentationIsMounted },
            session: provider == nil ? nil : session, provider: provider) {
            let text: String
            if let cached = foliateNarrationText { text = cached }
            else {
                guard let coordinator = foliateCoordinatorBox.coordinator,
                      let extracted = await coordinator.extractPlainText(),
                      !extracted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ReadrNarrationSourceError.noRemainingText
                }
                try Task.checkCancellation()
                text = extracted
                foliateNarrationText = text
                ai.loadedTextContent = text
                ai.refreshChatContext()
            }
            return .init(text: text, fromOffset: 0, context: .init(bookKey: book.fingerprintKey,
                title: book.title, positionNotice: "Reading from the beginning of this book"))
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
            .alert("Read aloud", isPresented: Binding(
                get: { preparation.errorMessage != nil },
                set: { if !$0 { preparation.errorMessage = nil } }
            )) {
                Button("OK") { preparation.errorMessage = nil }
            } message: { Text(preparation.errorMessage ?? "") }
    }
}
#endif
