// Native PDF panels share the document already mounted by PDFReaderHost.
// Canonical locators, persisted bookmarks and the FTS store keep their owners.
import SwiftUI

extension ReaderContainerView {
    var readrPDFCapabilities: ReadrPDFCapabilities { pdfConnection?.capabilities ?? .unavailable }
    var readrPDFReadingViewActive: Bool {
        resolvedFingerprintFormat == .pdf && readrPDFCapabilities.canReadText
            && ReadrPDFReadingMode(rawValue: readrPDFModeRaw) == .readingView
    }

    var readrFormatCapabilities: FormatCapabilities {
        ReadrReaderCapabilities.resolve(for: resolvedFingerprintFormat, pdf: readrPDFCapabilities)
    }

    var readrShowsNarrationControl: Bool {
        ReadrReaderCapabilities.showsNarrationControl(capabilities: readrFormatCapabilities,
            isPreparing: narrationStart.isPreparing, isActive: ttsService.state != .idle)
    }

    var readrMenuCapabilities: FormatCapabilities {
        var capabilities = readrFormatCapabilities
        if readrShowsNarrationControl { capabilities.insert(.tts) }
        return capabilities
    }

    var pdfPanelSourceObserver: some ViewModifier {
        ReadrPDFPanelSourceObserver(connection: pdfConnection, onChange: refreshPDFPanelSources)
    }

    func refreshPDFPanelSources() {
        guard resolvedFingerprintFormat == .pdf,
              let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) else { return }
        if let pdfConnection {
            tocEntries = ReadrPDFOutlineSnapshot.items(in: pdfConnection).enumerated().compactMap { index, item in
                guard let page = item.pageIndex else { return nil }
                return TOCEntry(title: item.title, level: item.depth,
                    locator: Locator(bookFingerprint: fingerprint, page: page), sequenceIndex: index)
            }
            tocDidLoad = pdfConnection.capabilities.isAvailable && !pdfConnection.capabilities.isLocked
        } else {
            tocEntries = []
            tocDidLoad = false
        }
        resolvedAICoordinator.tocEntries = tocEntries
        if readrPDFCapabilities.aiTextExtractionUnavailableReason != nil {
            resolvedAICoordinator.invalidateStructuredContext()
        }
        if showSearch { ensureSearchReady() }
    }

    @ViewBuilder
    func readrPDFContents(initialTab: TOCSheetTab) -> some View {
        if let pdfConnection, let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey) {
            ReadrPDFContentsPanel(connection: pdfConnection, fingerprint: fingerprint,
                modelContainer: modelContext.container, currentLocator: currentLocator,
                theme: settingsStore.theme, initialTab: initialTab, bookTitle: book.title,
                excerpt: { await bookmarkExcerpt(at: $0) },
                onNavigate: { locator, destination in
                    if let destination {
                        NotificationCenter.default.post(name: .readerNavigateToLocator, object: locator,
                            userInfo: ReadrPDFNavigationRequest.userInfo(target: destination,
                                readerToken: resolvedAICoordinator.documentSessionID.readerToken))
                    } else { postReaderNavigation(locator) }
                }, onDismiss: { annotationsRoute = nil },
                onOpenSearch: { openSearchAfterAnnotationsDismiss = true })
        } else {
            VStack(spacing: 16) {
                ProgressView("Opening PDF…")
                Button("Done") { annotationsRoute = nil }.frame(minWidth: 44, minHeight: 44)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tocSheet")
        }
    }

    func postReaderNavigation(_ locator: Locator) {
        guard locator.bookFingerprint.canonicalKey == book.fingerprintKey else { return }
        NotificationCenter.default.post(name: .readerNavigateToLocator, object: locator,
            userInfo: ["readerToken": resolvedAICoordinator.documentSessionID.readerToken])
    }

    func postReaderHighlightNavigation(_ record: HighlightRecord) {
        guard record.locator.bookFingerprint.canonicalKey == book.fingerprintKey else { return }
        guard resolvedFingerprintFormat == .pdf else {
            postReaderNavigation(record.locator)
            return
        }
        NotificationCenter.default.post(name: .readerNavigateToLocator, object: record.locator,
            userInfo: ReadrPDFNavigationRequest.userInfo(annotation: record,
                readerToken: resolvedAICoordinator.documentSessionID.readerToken))
    }

    func postReaderSearchNavigation(_ result: SearchResult) {
        guard readerPresentationIsMounted, showSearch,
              result.locator.bookFingerprint.canonicalKey == book.fingerprintKey else { return }
        NotificationCenter.default.post(name: .readerNavigateToLocator, object: result.locator,
            userInfo: ReadrPDFNavigationRequest.userInfo(target: result.pdfTextTarget,
                readerToken: resolvedAICoordinator.documentSessionID.readerToken)
                .merging([ReadrPDFNavigationRequest.searchHitKey: true]) { _, new in new })
    }
}

private struct ReadrPDFPanelSourceObserver: ViewModifier {
    let connection: ReadrPDFViewConnection?
    let onChange: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: connection?.generation) { _, _ in onChange() }
    }
}
